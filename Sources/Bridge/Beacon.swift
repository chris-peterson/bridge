import CoreServices
import Foundation

/// One Claude Code session's tab treatment, as beacon last rendered it.
struct BeaconSnapshot: Equatable {
    var project: String
    /// TITLE-06's lead: a block's kind glyph, the hourglass, a mode's glyph, or empty for dev.
    var lead: String
    /// TITLE-05's second line: the task, or a stood-down mode's note.
    var line2: String
    var color: BeaconColor
    var mode: String
    var note: String
    var updated: Date
}

/// What a tab shows when one or more beacon sessions run in it.
struct BeaconTabState: Equatable {
    var primary: BeaconSnapshot
    var sessionCount: Int
}

enum BeaconParser {
    static let blockLeads = ["question": "❓", "permission": "🔒", "review": "👀"]
    static let modeLeads = ["pause": "⏸", "release": "🚀", "retro": "📋", "done": "🏁"]

    /// Reads a `<hash>.resolved` snapshot. beacon writes one of two shapes (rich tabs carry
    /// `label` / `task_line`, plain ones `title_prefix` / `task_nl`); both carry the fields
    /// Bridge needs, and the lead is recomputed from the raw fields when neither says it.
    static func snapshot(fromResolved data: Data, updated: Date) -> BeaconSnapshot? {
        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return nil }
        let project = (json["project"] as? String) ?? ""
        let task = (json["task"] as? String) ?? ""
        let mode = (json["mode"] as? String) ?? "dev"
        let note = (json["note"] as? String) ?? ""
        let activity = (json["activity"] as? String) ?? "idle"
        let pending = (json["pending_attention"] as? Bool) ?? false
        let kind = json["kind"] as? String
        let color = BeaconColor(rawValue: (json["color_state"] as? String) ?? "") ?? .idle

        var lead: String?
        if let label = json["label"] as? String, !project.isEmpty, label.hasSuffix(project) {
            lead = String(label.dropLast(project.count))
        } else if let prefix = json["title_prefix"] as? String {
            lead = prefix
        }
        let resolvedLead = (lead ?? computedLead(mode: mode, activity: activity, pending: pending, kind: kind))
            .trimmingCharacters(in: .whitespaces)

        let line2 = (json["task_line"] as? String) ?? (json["task_nl"] as? String) ?? task
        return BeaconSnapshot(
            project: project,
            lead: resolvedLead,
            line2: line2.trimmingCharacters(in: .whitespacesAndNewlines),
            color: color,
            mode: mode,
            note: note,
            updated: updated
        )
    }

    /// TITLE-06 when the snapshot names no lead: a pending block of known kind first, then the
    /// hourglass for background work, then the declared mode's glyph.
    static func computedLead(mode: String, activity: String, pending: Bool, kind: String?) -> String {
        if pending, let kind, let glyph = blockLeads[kind] { return glyph }
        if mode == "dev" && activity == "background" { return "⏳" }
        return modeLeads[mode] ?? ""
    }

    /// A tab with several sessions (split panes) wears the most urgent one, newest first on a tie.
    static func aggregate(_ snapshots: [BeaconSnapshot]) -> BeaconTabState? {
        guard let primary = snapshots.max(by: { a, b in
            if a.color.urgency != b.color.urgency { return a.color.urgency < b.color.urgency }
            return a.updated < b.updated
        }) else { return nil }
        return BeaconTabState(primary: primary, sessionCount: snapshots.count)
    }
}

/// Watches beacon's state directory and reports which Bridge tab each live Claude Code session
/// runs in. beacon records each session's pane terminal (`<hash>.tty`, HOOK-15) and its last
/// render (`<hash>.resolved`); the process on that terminal carries the `BRIDGE_TAB_ID` its
/// zellij server inherited from the tab that started it.
final class BeaconMonitor {
    struct Match {
        let tabID: String?
        let zellijSession: String?
        /// The pane's terminal, which ties the session to its agent process (the session page).
        var tty: String = ""
        /// Claude Code's own id for the session, which its transcript and events carry.
        var claudeSessionID: String? = nil
        let snapshot: BeaconSnapshot
    }

    let stateDir: URL
    var onMatches: (([Match]) -> Void)?

    private let queue = DispatchQueue(label: "bridge.beacon", qos: .utility)
    private var stream: FSEventStreamRef?
    private var timer: DispatchSourceTimer?
    private var scheduled = false
    private var lastRun = Date.distantPast
    private static let minimumInterval: TimeInterval = 0.4

    init(stateDir: URL) {
        self.stateDir = stateDir
    }

    deinit { stop() }

    var isAvailable: Bool {
        var isDir: ObjCBool = false
        return FileManager.default.fileExists(atPath: stateDir.path, isDirectory: &isDir) && isDir.boolValue
    }

    func start() {
        guard isAvailable else {
            Log.info("beacon state not found at \(stateDir.path); tabs fall back to pane titles")
            return
        }
        var context = FSEventStreamContext(
            version: 0,
            info: Unmanaged.passUnretained(self).toOpaque(),
            retain: nil,
            release: nil,
            copyDescription: nil
        )
        let callback: FSEventStreamCallback = { _, info, _, _, _, _ in
            guard let info else { return }
            Unmanaged<BeaconMonitor>.fromOpaque(info).takeUnretainedValue().refresh()
        }
        let flags = FSEventStreamCreateFlags(kFSEventStreamCreateFlagNoDefer | kFSEventStreamCreateFlagFileEvents)
        if let stream = FSEventStreamCreate(
            nil,
            callback,
            &context,
            [stateDir.path] as CFArray,
            FSEventStreamEventId(kFSEventStreamEventIdSinceNow),
            0.15,
            flags
        ) {
            FSEventStreamSetDispatchQueue(stream, queue)
            FSEventStreamStart(stream)
            self.stream = stream
        }
        // Processes come and go without touching beacon's files (a pane closed, a claude
        // started before its first hook), so look again now and then regardless.
        let timer = DispatchSource.makeTimerSource(queue: queue)
        timer.schedule(deadline: .now() + 5, repeating: 5)
        timer.setEventHandler { [weak self] in self?.refresh() }
        timer.resume()
        self.timer = timer
        refresh()
    }

    func stop() {
        if let stream {
            FSEventStreamStop(stream)
            FSEventStreamInvalidate(stream)
            FSEventStreamRelease(stream)
        }
        stream = nil
        timer?.cancel()
        timer = nil
    }

    /// Coalesces bursts: a turn rewrites several state files in a row.
    func refresh() {
        queue.async { [weak self] in
            guard let self, !self.scheduled else { return }
            self.scheduled = true
            let wait = max(0, Self.minimumInterval - Date().timeIntervalSince(self.lastRun))
            self.queue.asyncAfter(deadline: .now() + wait) { [weak self] in
                guard let self else { return }
                self.scheduled = false
                self.lastRun = Date()
                let matches = self.scan()
                DispatchQueue.main.async { self.onMatches?(matches) }
            }
        }
    }

    private func scan() -> [Match] {
        let fm = FileManager.default
        guard let names = try? fm.contentsOfDirectory(atPath: stateDir.path) else { return [] }

        // One record per terminal: a terminal outlives the session that recorded it, so when
        // two sessions name the same one, the newer recording is the live one.
        var newestByTTY: [String: (hash: String, recorded: Date)] = [:]
        for name in names where name.hasSuffix(".tty") {
            let url = stateDir.appendingPathComponent(name)
            guard let raw = try? String(contentsOf: url, encoding: .utf8) else { continue }
            let tty = ProcessInspector.normalizeTTY(raw)
            guard !tty.isEmpty else { continue }
            let recorded = (try? fm.attributesOfItem(atPath: url.path)[.modificationDate] as? Date) ?? .distantPast
            let hash = String(name.dropLast(4))
            if let existing = newestByTTY[tty], existing.recorded >= recorded { continue }
            newestByTTY[tty] = (hash, recorded)
        }
        guard !newestByTTY.isEmpty else { return [] }

        let processes = ProcessInspector.processesByTTY()
        var matches: [Match] = []
        for (tty, record) in newestByTTY {
            // A session that died without SessionEnd leaves its record behind; only a terminal
            // still running a claude is that session's.
            guard let onTTY = processes[tty], let claude = onTTY.first(where: \.isClaude) else { continue }
            guard let env = ProcessInspector.environment(of: claude.pid) else { continue }
            let tabID = env["BRIDGE_TAB_ID"]
            let session = env["ZELLIJ_SESSION_NAME"]
            guard tabID != nil || (session.map { Zellij.isOwnSession($0) } ?? false) else { continue }

            let resolvedURL = stateDir.appendingPathComponent("\(record.hash).resolved")
            guard let data = try? Data(contentsOf: resolvedURL) else { continue }
            let updated = (try? fm.attributesOfItem(atPath: resolvedURL.path)[.modificationDate] as? Date) ?? record.recorded
            guard let snapshot = BeaconParser.snapshot(fromResolved: data, updated: updated) else { continue }
            let claudeSession = (try? String(contentsOf: stateDir.appendingPathComponent("\(record.hash).claude_session_id"), encoding: .utf8))?
                .trimmingCharacters(in: .whitespacesAndNewlines)
            matches.append(Match(tabID: tabID, zellijSession: session, tty: tty, claudeSessionID: claudeSession, snapshot: snapshot))
        }
        return matches
    }
}
