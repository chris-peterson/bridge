import Foundation

/// One bridge.ai announcement: a line a plugin printed from a tool call, `codes.bridgeai.<plugin>/
/// <entity>.<event> {json}`, as Claude Code recorded it in the session's transcript. See
/// https://chris-peterson.github.io/claude-marketplace/spec/events.html.
struct BridgeEvent: Codable, Equatable {
    /// The tool call and the line's place in its output: stable across rescans.
    var id: String
    var key: String
    var publisher: String
    /// `<entity>.<event>`.
    var name: String
    /// The body as announced: one compact JSON object, `{}` when it carries nothing.
    var body: String
    var time: Date
    var sessionID: String
    var transcript: String
    var toolUseID: String
    var cwd: String?
    var branch: String?
    /// Announced by a subagent, whose transcript sits under its session's.
    var subagent: Bool
    var responses: [EventResponse] = []
}

/// A hook that answered the tool call carrying the event: what subscribers said back. A hook
/// that acts without printing anything leaves no trace in the transcript, so this is who
/// replied, not everyone who heard.
struct EventResponse: Codable, Equatable {
    var sessionID: String
    /// The hook's command, as configured: `bash "${CLAUDE_PLUGIN_ROOT}/hooks/react.sh"`.
    var command: String
    /// Claude Code's name for the hook point, `PostToolUse:Bash`.
    var hook: String
    /// success, blocking_error, non_blocking_error, cancelled, or system_message.
    var outcome: String
    var output: String
    var exitCode: Int?
    var durationMs: Int?
}

enum EventParser {
    static let prefix = "codes.bridgeai."
    private static let line = try! NSRegularExpression(
        pattern: #"^codes\.bridgeai\.([a-z0-9][a-z0-9-]*)/([a-z0-9]+\.[a-z0-9]+)(?: (\{.*\}))?[ \t\r]*$"#,
        options: [.anchorsMatchLines]
    )
    private static let isoFull: ISO8601DateFormatter = {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return formatter
    }()
    private static let isoPlain = ISO8601DateFormatter()

    /// The announcements in a tool's output: whole lines only, matched the way a subscriber
    /// matches them (the key anchored at the start of a line).
    static func announcements(in output: String) -> [(publisher: String, name: String, body: String)] {
        guard output.contains(prefix) else { return [] }
        let range = NSRange(output.startIndex..., in: output)
        return line.matches(in: output, range: range).compactMap { match in
            guard let publisher = Range(match.range(at: 1), in: output),
                  let name = Range(match.range(at: 2), in: output) else { return nil }
            let body = Range(match.range(at: 3), in: output).map { String(output[$0]) } ?? "{}"
            // The body is one JSON object; a line that only starts like a key, such as a
            // printed dict or a log, isn't an announcement.
            guard let data = body.data(using: .utf8), (try? JSONSerialization.jsonObject(with: data)) is [String: Any] else { return nil }
            return (String(output[publisher]), String(output[name]), body)
        }
    }

    /// The events a transcript line carries: tool results only, since that is what a
    /// PostToolUse subscriber sees.
    static func events(fromLine object: [String: Any], transcript: String) -> [BridgeEvent] {
        guard object["type"] as? String == "user",
              let message = object["message"] as? [String: Any],
              let content = message["content"] as? [[String: Any]] else { return [] }
        let session = (object["sessionId"] as? String) ?? URL(fileURLWithPath: transcript).deletingPathExtension().lastPathComponent
        let time = date(object["timestamp"] as? String) ?? Date()
        var events: [BridgeEvent] = []
        for item in content where item["type"] as? String == "tool_result" {
            guard let toolUseID = item["tool_use_id"] as? String else { continue }
            for (index, found) in announcements(in: text(of: item["content"])).enumerated() {
                events.append(BridgeEvent(
                    id: "\(toolUseID)#\(index)",
                    key: "\(prefix)\(found.publisher)/\(found.name)",
                    publisher: found.publisher,
                    name: found.name,
                    body: found.body,
                    time: time,
                    sessionID: session,
                    transcript: transcript,
                    toolUseID: toolUseID,
                    cwd: object["cwd"] as? String,
                    branch: (object["gitBranch"] as? String).flatMap { $0.isEmpty || $0 == "HEAD" ? nil : $0 },
                    subagent: transcript.contains("/subagents/")
                ))
            }
        }
        return events
    }

    /// A hook's reply to a tool call, from an attachment line. A PostToolUse hook that printed
    /// nothing records nothing; additional_context repeats what its hook_success already carries.
    static func response(fromLine object: [String: Any]) -> (toolUseID: String, response: EventResponse)? {
        guard object["type"] as? String == "attachment",
              let attachment = object["attachment"] as? [String: Any],
              let type = attachment["type"] as? String, type.hasPrefix("hook_"),
              type != "hook_additional_context",
              let toolUseID = attachment["toolUseID"] as? String else { return nil }
        let hook = (attachment["hookName"] as? String) ?? (attachment["hookEvent"] as? String) ?? ""
        guard hook.hasPrefix("PostToolUse") else { return nil }
        let raw = text(of: attachment["content"] ?? attachment["stdout"])
        let stderr = (attachment["stderr"] as? String) ?? ""
        let output = readable(hookOutput: raw.isEmpty ? stderr : raw)
        let outcome = String(type.dropFirst(5))
        if outcome == "success" && output.isEmpty { return nil }
        return (toolUseID, EventResponse(
            sessionID: (object["sessionId"] as? String) ?? "",
            command: (attachment["command"] as? String) ?? "",
            hook: hook,
            outcome: outcome,
            output: output,
            exitCode: attachment["exitCode"] as? Int,
            durationMs: attachment["durationMs"] as? Int
        ))
    }

    /// A hook prints either plain text or Claude Code's JSON reply; show what a person would
    /// read from the JSON: the context it added, or its message.
    static func readable(hookOutput: String) -> String {
        let trimmed = hookOutput.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.hasPrefix("{"), let data = trimmed.data(using: .utf8),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return trimmed }
        let specific = json["hookSpecificOutput"] as? [String: Any]
        let parts = [
            specific?["additionalContext"] as? String,
            json["systemMessage"] as? String,
            json["reason"] as? String,
            specific?["permissionDecisionReason"] as? String,
        ].compactMap { $0?.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
        return parts.isEmpty ? trimmed : parts.joined(separator: "\n\n")
    }

    static func text(of content: Any?) -> String {
        if let string = content as? String { return string }
        if let items = content as? [[String: Any]] {
            return items.compactMap { $0["text"] as? String }.joined(separator: "\n")
        }
        return ""
    }

    static func date(_ string: String?) -> Date? {
        guard let string else { return nil }
        return isoFull.date(from: string) ?? isoPlain.date(from: string)
    }
}

/// Reads Claude Code's transcripts for bridge.ai events and the hooks that answered them, then
/// keeps reading as sessions append. Transcripts are append-only JSON lines, so each file is
/// read from where the last pass stopped.
final class EventLog {
    static let shared = EventLog()

    /// How old an event may be (EVENTS-10).
    var horizon: TimeInterval = 24 * 3600
    var limit = 600
    let root: URL

    private let queue = DispatchQueue(label: "bridge.events", qos: .utility)
    private var offsets: [String: UInt64] = [:]
    private var pending: [String: [String]] = [:]   // tool use → event ids, per tool call
    private var events: [String: BridgeEvent] = [:]
    private var timer: DispatchSourceTimer?
    private var listeners: [UUID: ([BridgeEvent]) -> Void] = [:]
    private var started = false

    /// Claude Code keeps transcripts under `$CLAUDE_CONFIG_DIR/projects`, `~/.claude/projects` by default.
    static func projectsDir(environment env: [String: String] = ProcessInfo.processInfo.environment) -> URL {
        let config = env["CLAUDE_CONFIG_DIR"].flatMap { $0.isEmpty ? nil : URL(fileURLWithPath: ($0 as NSString).expandingTildeInPath) }
        return (config ?? FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".claude")).appendingPathComponent("projects")
    }

    init(root: URL = EventLog.projectsDir()) {
        self.root = root
    }

    /// Calls `listener` on the main queue with the newest events first, now and on every
    /// change, until the token is passed to `remove`.
    func observe(_ listener: @escaping ([BridgeEvent]) -> Void) -> UUID {
        let token = UUID()
        queue.async { [self] in
            self.listeners[token] = listener
            if !self.started {
                self.started = true
                self.poll()
                let timer = DispatchSource.makeTimerSource(queue: self.queue)
                timer.schedule(deadline: .now() + 1.5, repeating: 1.5)
                timer.setEventHandler { self.poll() }
                timer.resume()
                self.timer = timer
            }
            let snapshot = self.sorted()
            DispatchQueue.main.async { listener(snapshot) }
        }
        return token
    }

    func remove(_ token: UUID) {
        queue.async { self.listeners[token] = nil }
    }

    /// The command that announced an event, read from the transcript when someone asks.
    func command(for event: BridgeEvent, completion: @escaping (String?) -> Void) {
        queue.async {
            let found = Self.toolCommand(id: event.toolUseID, in: URL(fileURLWithPath: event.transcript))
            DispatchQueue.main.async { completion(found) }
        }
    }

    // MARK: Reading

    private func poll() {
        let cutoff = Date().addingTimeInterval(-horizon)
        var changed = false
        for (url, size, modified) in transcripts() {
            let path = url.path
            let start: UInt64
            if let known = offsets[path] {
                guard size > known else { continue }
                start = known
            } else {
                guard modified >= cutoff else { continue }
                start = 0
            }
            if read(url, from: start, size: size) { changed = true }
        }
        if trim(before: cutoff) { changed = true }
        guard changed else { return }
        let snapshot = sorted()
        let targets = Array(listeners.values)
        DispatchQueue.main.async { targets.forEach { $0(snapshot) } }
    }

    private func transcripts() -> [(URL, UInt64, Date)] {
        let fm = FileManager.default
        let keys: [URLResourceKey] = [.fileSizeKey, .contentModificationDateKey, .isRegularFileKey]
        guard let enumerator = fm.enumerator(at: root, includingPropertiesForKeys: keys, options: [.skipsHiddenFiles]) else { return [] }
        var found: [(URL, UInt64, Date)] = []
        for case let url as URL in enumerator {
            // projects/<dir>/<session>.jsonl and projects/<dir>/<session>/subagents/<agent>.jsonl.
            let depth = url.pathComponents.count - root.pathComponents.count
            if depth > 4 { enumerator.skipDescendants(); continue }
            guard url.pathExtension == "jsonl",
                  let values = try? url.resourceValues(forKeys: Set(keys)), values.isRegularFile == true else { continue }
            found.append((url, UInt64(values.fileSize ?? 0), values.contentModificationDate ?? .distantPast))
        }
        return found
    }

    /// Reads whole lines from `start`; a line still being written waits for the next pass.
    private func read(_ url: URL, from start: UInt64, size: UInt64) -> Bool {
        guard let handle = try? FileHandle(forReadingFrom: url) else { return false }
        defer { try? handle.close() }
        try? handle.seek(toOffset: start)
        guard let data = try? handle.read(upToCount: Int(size - start)), !data.isEmpty,
              let lastNewline = data.lastIndex(of: 0x0a) else { return false }
        offsets[url.path] = start + UInt64(lastNewline - data.startIndex + 1)
        let complete = data[data.startIndex...lastNewline]
        var changed = false
        for range in Self.interestingLines(in: complete) {
            guard let object = try? JSONSerialization.jsonObject(with: complete[range]) as? [String: Any] else { continue }
            for event in EventParser.events(fromLine: object, transcript: url.path) where events[event.id] == nil {
                events[event.id] = event
                pending[event.toolUseID, default: []].append(event.id)
                changed = true
            }
            if let (toolUseID, response) = EventParser.response(fromLine: object), let ids = pending[toolUseID] {
                for id in ids where events[id]?.responses.contains(response) == false {
                    events[id]?.responses.append(response)
                    changed = true
                }
            }
        }
        return changed
    }

    private static let eventMarker = Array(EventParser.prefix.utf8)
    private static let hookMarker = Array(#""type":"hook_"#.utf8)

    /// The lines worth parsing, in file order: those naming an event or a hook's reply. Most of
    /// a transcript is neither, and is skipped without decoding.
    static func interestingLines(in data: Data) -> [Range<Data.Index>] {
        var lines: [Range<Data.Index>] = []
        data.withUnsafeBytes { (buffer: UnsafeRawBufferPointer) in
            guard let base = buffer.baseAddress else { return }
            let count = buffer.count
            var starts = Set<Int>()
            for marker in [eventMarker, hookMarker] {
                var offset = 0
                while offset < count, let hit = marker.withUnsafeBytes({ needle in
                    memmem(base + offset, count - offset, needle.baseAddress, marker.count)
                }) {
                    let position = base.distance(to: hit)
                    var lineStart = position
                    while lineStart > 0, buffer[lineStart - 1] != 0x0a { lineStart -= 1 }
                    starts.insert(lineStart)
                    var lineEnd = position
                    while lineEnd < count, buffer[lineEnd] != 0x0a { lineEnd += 1 }
                    offset = lineEnd + 1
                }
            }
            for start in starts.sorted() {
                var end = start
                while end < count, buffer[end] != 0x0a { end += 1 }
                lines.append((data.startIndex + start)..<(data.startIndex + end))
            }
        }
        return lines
    }

    private static func toolCommand(id: String, in url: URL) -> String? {
        guard let data = try? Data(contentsOf: url, options: .alwaysMapped) else { return nil }
        let needle = Array("\"id\":\"\(id)\"".utf8)
        var found: String?
        data.withUnsafeBytes { (buffer: UnsafeRawBufferPointer) in
            guard let base = buffer.baseAddress,
                  let hit = needle.withUnsafeBytes({ memmem(base, buffer.count, $0.baseAddress, needle.count) }) else { return }
            let position = base.distance(to: hit)
            var start = position
            while start > 0, buffer[start - 1] != 0x0a { start -= 1 }
            var end = position
            while end < buffer.count, buffer[end] != 0x0a { end += 1 }
            let line = Data(bytes: base + start, count: end - start)
            guard let object = try? JSONSerialization.jsonObject(with: line) as? [String: Any],
                  let message = object["message"] as? [String: Any],
                  let content = message["content"] as? [[String: Any]],
                  let use = content.first(where: { $0["id"] as? String == id }),
                  let input = use["input"] as? [String: Any] else { return }
            found = (input["command"] as? String) ?? (input["skill"] as? String).map { "/\($0)" }
        }
        return found
    }

    /// Drops events older than `cutoff`, which a transcript still being written can hold, then
    /// all but the newest `limit`. True when any went.
    private func trim(before cutoff: Date) -> Bool {
        let count = events.count
        events = events.filter { $0.value.time >= cutoff }
        if events.count > limit {
            for event in sorted().dropFirst(limit) { events[event.id] = nil }
        }
        return events.count != count
    }

    private func sorted() -> [BridgeEvent] {
        events.values.sorted { $0.time != $1.time ? $0.time > $1.time : $0.id > $1.id }
    }
}

/// The events spec's registry: who announces each key, what its body holds, and who listens.
/// Bridge reads the copy the spec site publishes, cached in its state folder.
enum EventSpec {
    static let url = URL(string: "https://chris-peterson.github.io/claude-marketplace/events.json")!
    static var cache: URL { Paths.appSupport.appendingPathComponent("events-spec.json") }

    /// The cached registry now, then the published one once it arrives if the cache is an hour old.
    static func load(_ completion: @escaping (Data) -> Void) {
        let cached = try? Data(contentsOf: cache)
        if let cached { completion(cached) }
        let age = (try? cache.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate)
            .map { Date().timeIntervalSince($0) } ?? .infinity
        guard cached == nil || age > 3600 else { return }
        var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 15)
        request.setValue("Bridge", forHTTPHeaderField: "User-Agent")
        URLSession.shared.dataTask(with: request) { data, response, _ in
            guard let data, (response as? HTTPURLResponse)?.statusCode == 200,
                  (try? JSONSerialization.jsonObject(with: data)) != nil else { return }
            try? data.write(to: cache, options: .atomic)
            if data != cached { DispatchQueue.main.async { completion(data) } }
        }.resume()
    }
}

/// What the events panel says about a Claude Code session: beacon's name for it, and the Bridge
/// tab it runs in, when it runs in one.
struct SessionInfo: Codable, Equatable {
    var project: String?
    var task: String?
    /// beacon's logical color: idle, working, or blocked.
    var color: String?
    var workspace: String?
    var tab: String?
}

/// Finds beacon's record of a Claude Code session: beacon keeps each session's id in
/// `<hash>.claude_session_id` beside its last render, `<hash>.resolved`.
final class SessionDirectory: @unchecked Sendable {
    let stateDir: URL
    private var index: [String: String] = [:]
    private var indexed = Date.distantPast
    private let lock = NSLock()

    init(stateDir: URL) {
        self.stateDir = stateDir
    }

    /// beacon's view of each session; call off the main thread.
    func describe(_ ids: Set<String>) -> [String: SessionInfo] {
        lock.lock()
        defer { lock.unlock() }
        if ids.contains(where: { index[$0] == nil }), Date().timeIntervalSince(indexed) > 5 { reindex() }
        var result: [String: SessionInfo] = [:]
        for id in ids {
            guard let hash = index[id] else { continue }
            let resolved = stateDir.appendingPathComponent("\(hash).resolved")
            var info = SessionInfo()
            if let data = try? Data(contentsOf: resolved),
               let snapshot = BeaconParser.snapshot(fromResolved: data, updated: Date()) {
                info.project = snapshot.project.isEmpty ? nil : snapshot.project
                info.task = snapshot.line2.isEmpty ? nil : snapshot.line2
                info.color = snapshot.color.rawValue
            }
            if info.task == nil, let title = try? String(contentsOf: stateDir.appendingPathComponent("\(hash).cc.ai_title"), encoding: .utf8) {
                let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
                info.task = trimmed.isEmpty ? nil : trimmed
            }
            result[id] = info
        }
        return result
    }

    private func reindex() {
        indexed = Date()
        let fm = FileManager.default
        guard let names = try? fm.contentsOfDirectory(atPath: stateDir.path) else { return }
        var newest: [String: Date] = [:]
        for name in names where name.hasSuffix(".claude_session_id") {
            let url = stateDir.appendingPathComponent(name)
            guard let raw = try? String(contentsOf: url, encoding: .utf8) else { continue }
            let id = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            let modified = (try? fm.attributesOfItem(atPath: url.path)[.modificationDate] as? Date) ?? .distantPast
            if let seen = newest[id], seen >= modified { continue }
            newest[id] = modified
            index[id] = String(name.dropLast(".claude_session_id".count))
        }
    }
}
