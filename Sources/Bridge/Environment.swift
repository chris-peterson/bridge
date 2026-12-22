import Foundation

enum Log {
    private static let queue = DispatchQueue(label: "bridge.log")
    private static let formatter: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return f
    }()

    static func info(_ message: String) {
        let line = "\(formatter.string(from: Date())) \(message)\n"
        queue.async {
            let url = Paths.log
            if let handle = try? FileHandle(forWritingTo: url) {
                handle.seekToEndOfFile()
                handle.write(Data(line.utf8))
                try? handle.close()
            } else {
                try? Data(line.utf8).write(to: url)
            }
        }
    }
}

/// Which Bridge this is. `just install` builds Bridge, the app you use. `just dev` builds Bridge
/// Dev, a second app with its own bundle id, state folder, and session names, so working on
/// Bridge never touches the tabs you're working in. A build run straight from SwiftPM is Dev.
enum Channel: String {
    case release, dev

    static let current: Channel = (Bundle.main.object(forInfoDictionaryKey: "BridgeChannel") as? String)
        .flatMap(Channel.init(rawValue:)) ?? .dev

    var appName: String { self == .release ? "Bridge" : "Bridge Dev" }
    var sessionPrefix: String { self == .release ? "bridge-" : "bridge-dev-" }
}

enum Paths {
    static let appSupport: URL = {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        let dir = base.appendingPathComponent(Channel.current.appName, isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }()

    static let state = appSupport.appendingPathComponent("state.kdl")
    static let config = appSupport.appendingPathComponent("config.kdl")
    static let log = appSupport.appendingPathComponent("bridge.log")

    /// beacon's state directory, computed the way beacon computes it (§6.2):
    /// `$BEACON_DATA_DIR`, else `$XDG_STATE_HOME/beacon`, else `~/.local/state/beacon`.
    static func beaconStateDir(environment env: [String: String]) -> URL {
        let home = FileManager.default.homeDirectoryForCurrentUser
        let data: URL
        if let dir = env["BEACON_DATA_DIR"], !dir.isEmpty {
            data = URL(fileURLWithPath: (dir as NSString).expandingTildeInPath)
        } else if let xdg = env["XDG_STATE_HOME"], !xdg.isEmpty {
            data = URL(fileURLWithPath: (xdg as NSString).expandingTildeInPath).appendingPathComponent("beacon")
        } else {
            data = home.appendingPathComponent(".local/state/beacon")
        }
        return data.appendingPathComponent("state", isDirectory: true)
    }

    /// The zellij Bridge drives: `$BRIDGE_ZELLIJ`, the copy bundled in the app (zellij's
    /// latest release when it was built), then the user's PATH.
    static func zellijBinary(environment env: [String: String]) -> String? {
        let fm = FileManager.default
        if let override = env["BRIDGE_ZELLIJ"], fm.isExecutableFile(atPath: override) {
            return override
        }
        if let bundled = Bundle.main.url(forAuxiliaryExecutable: "zellij")?.path,
           fm.isExecutableFile(atPath: bundled) {
            return bundled
        }
        return which("zellij", path: env["PATH"])
    }

    static func which(_ name: String, path: String?) -> String? {
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        var dirs = (path ?? "").split(separator: ":").map(String.init)
        dirs += ["\(home)/.local/bin", "\(home)/.cargo/bin", "/opt/homebrew/bin", "/usr/local/bin"]
        for dir in dirs {
            let candidate = (dir as NSString).appendingPathComponent(name)
            if FileManager.default.isExecutableFile(atPath: candidate) { return candidate }
        }
        return nil
    }
}

/// A Dock-launched app gets launchd's bare environment. Terminal users expect their login
/// shell's (PATH above all, which zellij hands to every pane), so read it from one.
enum LoginEnvironment {
    /// Variables that describe the shell or terminal that answered, not the user's setup.
    static let dropped: Set<String> = [
        "PWD", "OLDPWD", "SHLVL", "_", "TERM", "COLORTERM", "TERM_PROGRAM", "TERM_PROGRAM_VERSION",
        "TERM_SESSION_ID", "ITERM_SESSION_ID", "ITERM_PROFILE", "LC_TERMINAL", "LC_TERMINAL_VERSION",
        "TMUX", "TMUX_PANE", "STY", "WINDOWID", "COLUMNS", "LINES", "BRIDGE_TAB_ID",
    ]

    static func isDropped(_ key: String) -> Bool {
        dropped.contains(key) || key.hasPrefix("ZELLIJ") || key.hasPrefix("ITERM_") || key.hasPrefix("__CF")
            || key.hasPrefix("XPC_")
    }

    /// Also dropped from Bridge's own environment, but kept when the login shell sets them:
    /// they leak in when Bridge itself is started from inside a Claude Code session.
    static func isInherited(_ key: String) -> Bool {
        key.hasPrefix("CLAUDE") || key == "OTEL_RESOURCE_ATTRIBUTES"
    }

    static let marker = "__BRIDGE_ENV_7f3a__"

    /// Runs the user's login shell once and returns its environment merged over ours.
    static func capture(timeout: TimeInterval = 6) -> [String: String] {
        var result = ProcessInfo.processInfo.environment.filter { !isDropped($0.key) && !isInherited($0.key) }
        let shell = result["SHELL"].flatMap { $0.isEmpty ? nil : $0 } ?? "/bin/zsh"
        let process = Process()
        process.executableURL = URL(fileURLWithPath: shell)
        process.arguments = ["-l", "-i", "-c", "printf '\(marker)'; /usr/bin/env -0; printf '\(marker)'"]
        process.environment = result
        let out = Pipe()
        process.standardOutput = out
        process.standardError = FileHandle.nullDevice
        process.standardInput = FileHandle.nullDevice
        var data = Data()
        let lock = NSLock()
        out.fileHandleForReading.readabilityHandler = { handle in
            let chunk = handle.availableData
            lock.lock(); data.append(chunk); lock.unlock()
        }
        do {
            try process.run()
        } catch {
            Log.info("login shell \(shell) did not start: \(error)")
            return withDefaults(result)
        }
        let deadline = Date().addingTimeInterval(timeout)
        while process.isRunning && Date() < deadline {
            Thread.sleep(forTimeInterval: 0.02)
        }
        if process.isRunning {
            Log.info("login shell \(shell) took longer than \(timeout)s; using launchd's environment")
            process.terminate()
        }
        out.fileHandleForReading.readabilityHandler = nil
        lock.lock()
        data.append(out.fileHandleForReading.readDataToEndOfFile())
        let captured = data
        lock.unlock()
        for (key, value) in parse(captured) where !isDropped(key) {
            result[key] = value
        }
        return withDefaults(result)
    }

    /// Pulls the NUL-separated `env -0` block from between the markers; anything an rc file
    /// printed around it is ignored.
    static func parse(_ data: Data) -> [String: String] {
        guard let text = String(data: data, encoding: .utf8),
              let start = text.range(of: marker),
              let end = text.range(of: marker, range: start.upperBound..<text.endIndex)
        else { return [:] }
        var env: [String: String] = [:]
        for entry in text[start.upperBound..<end.lowerBound].split(separator: "\0") {
            guard let eq = entry.firstIndex(of: "=") else { continue }
            let key = String(entry[..<eq])
            guard !key.isEmpty, !key.contains("\n") else { continue }
            env[key] = String(entry[entry.index(after: eq)...])
        }
        return env
    }

    private static func withDefaults(_ env: [String: String]) -> [String: String] {
        var env = env
        if env["LANG"] == nil && env["LC_ALL"] == nil { env["LANG"] = "en_US.UTF-8" }
        if env["PATH"] == nil { env["PATH"] = "/usr/bin:/bin:/usr/sbin:/sbin" }
        return env
    }
}
