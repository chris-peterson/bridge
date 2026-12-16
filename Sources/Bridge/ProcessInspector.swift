import Darwin
import Foundation

struct ProcessEntry: Equatable {
    let pid: pid_t
    /// Device name without `/dev/`, e.g. `ttys003`; `??` for none.
    let tty: String
    let command: String

    var isClaude: Bool {
        let name = (command as NSString).lastPathComponent.lowercased()
        return name.contains("claude")
    }

    /// An agent rig launches (Claude Code, Codex, Grok Build), or one started by hand.
    var isAgent: Bool {
        let name = (command as NSString).lastPathComponent.lowercased()
        return ["claude", "codex", "grok"].contains { name.contains($0) }
    }
}

enum ProcessInspector {
    /// Every process with a terminal, grouped by that terminal.
    static func processesByTTY() -> [String: [ProcessEntry]] {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/ps")
        process.arguments = ["-axo", "pid=,tty=,comm="]
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = FileHandle.nullDevice
        guard (try? process.run()) != nil else { return [:] }
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        return group(parsePS(String(decoding: data, as: UTF8.self)))
    }

    static func parsePS(_ output: String) -> [ProcessEntry] {
        output.split(whereSeparator: \.isNewline).compactMap { line in
            let parts = line.split(separator: " ", maxSplits: 2, omittingEmptySubsequences: true)
            guard parts.count == 3, let pid = pid_t(parts[0]) else { return nil }
            let command = parts[2].trimmingCharacters(in: .whitespaces)
            return ProcessEntry(pid: pid, tty: String(parts[1]), command: command)
        }
    }

    static func group(_ entries: [ProcessEntry]) -> [String: [ProcessEntry]] {
        Dictionary(grouping: entries.filter { $0.tty != "??" && !$0.tty.isEmpty }, by: \.tty)
    }

    /// The Bridge tabs (`BRIDGE_TAB_ID`) with an agent running in them.
    static func tabsRunningAgents() -> Set<String> {
        var tabs: Set<String> = []
        for entry in processesByTTY().values.joined() where entry.isAgent {
            if let tab = environment(of: entry.pid)?["BRIDGE_TAB_ID"] { tabs.insert(tab) }
        }
        return tabs
    }

    static func normalizeTTY(_ path: String) -> String {
        let trimmed = path.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.hasPrefix("/dev/") ? String(trimmed.dropFirst(5)) : trimmed
    }

    /// A process's environment, read the way `ps -E` reads it (KERN_PROCARGS2). Works for the
    /// user's own processes.
    static func environment(of pid: pid_t) -> [String: String]? {
        var mib: [Int32] = [CTL_KERN, KERN_ARGMAX]
        var argmax: Int32 = 0
        var size = MemoryLayout<Int32>.size
        guard sysctl(&mib, 2, &argmax, &size, nil, 0) == 0, argmax > 0 else { return nil }
        var buffer = [UInt8](repeating: 0, count: Int(argmax))
        mib = [CTL_KERN, KERN_PROCARGS2, pid]
        size = buffer.count
        guard sysctl(&mib, 3, &buffer, &size, nil, 0) == 0 else { return nil }
        return parseProcArgs(Array(buffer[0..<size]))?.environment
    }

    /// KERN_PROCARGS2: a 32-bit argc, the exec path, NUL padding, argc arguments, then the
    /// environment, each NUL-terminated, ending at an empty string.
    static func parseProcArgs(_ bytes: [UInt8]) -> (arguments: [String], environment: [String: String])? {
        guard bytes.count >= 4 else { return nil }
        let argc = bytes.withUnsafeBytes { $0.load(as: Int32.self) }
        var index = 4
        while index < bytes.count && bytes[index] != 0 { index += 1 }  // exec path
        while index < bytes.count && bytes[index] == 0 { index += 1 }  // padding
        func nextString() -> String? {
            guard index < bytes.count else { return nil }
            let start = index
            while index < bytes.count && bytes[index] != 0 { index += 1 }
            let string = String(decoding: bytes[start..<index], as: UTF8.self)
            index += 1
            return string
        }
        var arguments: [String] = []
        for _ in 0..<max(0, Int(argc)) {
            guard let arg = nextString() else { break }
            arguments.append(arg)
        }
        var environment: [String: String] = [:]
        while let entry = nextString(), !entry.isEmpty {
            guard let eq = entry.firstIndex(of: "=") else { continue }
            environment[String(entry[..<eq])] = String(entry[entry.index(after: eq)...])
        }
        return (arguments, environment)
    }
}
