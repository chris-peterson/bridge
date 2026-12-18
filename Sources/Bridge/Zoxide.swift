import Foundation

/// The directories search offers (SEARCH-06), from zoxide's database: zoxide already keeps
/// where the user goes, ranks it by frecency, and matches words the way they expect, so
/// Bridge asks it rather than keeping a list of its own. The one write is `add`, what `z`
/// does on a jump (SEARCH-09).
struct Zoxide: Sendable {
    let binary: String
    let environment: [String: String]

    /// A query left running this long is dropped, and search goes on without directories.
    static let timeout: TimeInterval = 1

    init?(environment: [String: String]) {
        guard let binary = Paths.which("zoxide", path: environment["PATH"]) else { return nil }
        self.binary = binary
        self.environment = environment
    }

    /// zoxide's matches for `words`, best first: every word in order, ignoring case, the last
    /// in the path's last component. Empty when zoxide fails or runs past `timeout`.
    func query(_ words: [String]) async -> [String] {
        guard !words.isEmpty else { return [] }
        let output = await run(["query", "--list", "--"] + words)
        return Self.parse(output ?? "")
    }

    /// Counts a visit to `directory`, as `z` would.
    func add(_ directory: String) {
        let arguments = ["add", "--", directory]
        Task.detached { _ = await self.run(arguments) }
    }

    static func parse(_ output: String) -> [String] {
        output.split(separator: "\n").map { $0.trimmingCharacters(in: .whitespaces) }.filter { $0.hasPrefix("/") }
    }

    private func run(_ arguments: [String]) async -> String? {
        let binary = binary
        let environment = environment
        return await withCheckedContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
                let process = Process()
                process.executableURL = URL(fileURLWithPath: binary)
                process.arguments = arguments
                process.environment = environment
                // zoxide leaves out the directory it's run in; run from / so nothing is.
                process.currentDirectoryURL = URL(fileURLWithPath: "/")
                let pipe = Pipe()
                process.standardOutput = pipe
                process.standardError = FileHandle.nullDevice
                do { try process.run() } catch {
                    continuation.resume(returning: nil)
                    return
                }
                let timer = DispatchWorkItem { if process.isRunning { process.terminate() } }
                DispatchQueue.global().asyncAfter(deadline: .now() + Self.timeout, execute: timer)
                let data = pipe.fileHandleForReading.readDataToEndOfFile()
                process.waitUntilExit()
                timer.cancel()
                continuation.resume(returning: process.terminationStatus == 0 ? String(decoding: data, as: UTF8.self) : nil)
            }
        }
    }
}
