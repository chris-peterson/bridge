import AppKit

/// A path a program printed, as ⌘-click finds it in the terminal (TAB-13): `Sources/a.swift:12`
/// in a diff's title or a compiler's error.
struct PathLink: Equatable {
    let path: String
    var line: Int?
    var column: Int?

    /// Whether SwiftTerm found `link` as a path rather than a URL: a path has a slash ahead of
    /// any colon, where a URL's scheme (`https:`, `mailto:`) has none.
    static func isPath(_ link: String) -> Bool {
        link.prefix { $0 != ":" }.contains("/")
    }

    /// The file or folder `link` names, or nil when there is none, as for a slash command.
    /// SwiftTerm's match runs on through spaces, so words come off its end until one exists.
    static func resolve(_ link: String, from directory: String?) -> PathLink? {
        guard isPath(link) else { return nil }
        var text = Substring(link)
        while true {
            let trimmed = text.trimmingCharacters(in: .whitespaces)
            if let found = find(trimmed, from: directory) { return found }
            guard let space = text.lastIndex(of: " ") else { return nil }
            text = text[..<space]
        }
    }

    private static func find(_ text: String, from directory: String?) -> PathLink? {
        if let path = existing(text, from: directory) { return PathLink(path: path) }
        if let match = text.firstMatch(of: #/^(.+?):(\d+)(?::(\d+))?$/#), let path = existing(String(match.1), from: directory) {
            return PathLink(path: path, line: Int(match.2), column: match.3.flatMap { Int($0) })
        }
        // A sentence's own full stop.
        guard text.hasSuffix("."), text.count > 1 else { return nil }
        return find(String(text.dropLast()), from: directory)
    }

    private static func existing(_ text: String, from directory: String?) -> String? {
        let files = FileManager.default
        let path = (text as NSString).expandingTildeInPath
        var relative = path
        if path.hasPrefix("/") {
            if path != "/", files.fileExists(atPath: path) { return path }
            // A path shortened from the left (`…/templates/a.md`) is matched from its slash. Only
            // a file's name has a dot, which keeps `/docs` from opening a repository's docs folder.
            relative = String(path.drop { $0 == "/" })
            guard (relative as NSString).lastPathComponent.contains(".") else { return nil }
        }
        guard !relative.isEmpty, let directory else { return nil }
        for base in bases(from: directory) {
            let candidate = ((base as NSString).appendingPathComponent(relative) as NSString).standardizingPath
            if files.fileExists(atPath: candidate) { return candidate }
        }
        return nil
    }

    /// The folder, then those above it up to its repository's root, which git's paths start from.
    /// Outside a repository, only the folder itself.
    static func bases(from directory: String) -> [String] {
        var bases: [String] = []
        var folder = URL(fileURLWithPath: directory).standardizedFileURL
        while true {
            bases.append(folder.path)
            if FileManager.default.fileExists(atPath: folder.appendingPathComponent(".git").path) { return bases }
            guard folder.path != "/" else { return [bases[0]] }
            folder.deleteLastPathComponent()
        }
    }

    var isDirectory: Bool {
        var directory: ObjCBool = false
        return FileManager.default.fileExists(atPath: path, isDirectory: &directory) && directory.boolValue
    }

    /// `path:line:column`, as an editor's command takes it.
    var location: String {
        ([path] + [line, line == nil ? nil : column].compactMap { $0.map(String.init) }).joined(separator: ":")
    }
}

/// The editor a ⌘-clicked file opens in (SETTINGS-12): a command that takes `path:line:column`
/// as its last argument.
@MainActor
enum Editor {
    /// VS Code's own command, because a `vscode://file` URL asks for confirmation each time.
    nonisolated static let defaultCommand = "code --goto"
    /// As config.kdl sets it.
    static var command = defaultCommand

    /// Runs the command with the login shell's `environment`. `otherwise` gets the file when the
    /// command isn't there to run.
    static func open(_ link: PathLink, environment: [String: String], otherwise: @escaping @MainActor () -> Void) {
        let command = command
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/sh")
        process.arguments = arguments(command: command, location: link.location)
        process.environment = searching(environment)
        process.standardInput = FileHandle.nullDevice
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        process.terminationHandler = { process in
            let status = process.terminationStatus
            guard status != 0 else { return }
            Log.info("editor: \(command) exited \(status)")
            // What a shell exits with for a command it can't run, or can't find.
            if status == 126 || status == 127 { DispatchQueue.main.async { otherwise() } }
        }
        do {
            try process.run()
        } catch {
            Log.info("editor: \(error)")
            otherwise()
        }
    }

    /// The location is an argument of its own, so nothing in a file's name is read as shell.
    nonisolated static func arguments(command: String, location: String) -> [String] {
        ["-c", "\(command) \"$1\"", "sh", location]
    }

    /// `environment` with VS Code's own folder at the end of its PATH, so `code` is found
    /// without VS Code's "Install 'code' command in PATH".
    private static func searching(_ environment: [String: String]) -> [String: String] {
        guard let app = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.microsoft.VSCode") else { return environment }
        var environment = environment
        let bin = app.appendingPathComponent("Contents/Resources/app/bin").path
        environment["PATH"] = (environment["PATH"] ?? "/usr/bin:/bin") + ":" + bin
        return environment
    }
}
