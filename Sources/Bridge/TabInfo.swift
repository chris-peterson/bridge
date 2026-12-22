import Foundation

/// What rig loaded into an agent session, read from the environment rig launched it with:
/// the same facts rig's launch banner names (`rig: launched base + web`).
struct RigLoad: Encodable, Equatable {
    /// rig's slug for the tool: `claude`, `codex`, or `grok`.
    var tool: String?
    /// The rigs chosen, `base` left out since every launch has it.
    var rigs: [String]
    /// Plugins picked beyond the rigs, and plugins taken out of them.
    var added: [String]
    var removed: [String]
    /// Plugins loaded from a local checkout (pins).
    var pins: [String]
    /// Pins whose checkout the session runs in or above: it runs on the files it edits.
    var live: [String]
    /// True when the session was relaunched by a switch rather than launched.
    var switched: Bool
    /// rig's own label for the launch: `base + web + x@m - a@m`.
    var label: String

    /// Nil for a session rig didn't launch.
    static func from(environment env: [String: String]) -> RigLoad? {
        guard let current = env["RIG_CURRENT"] else { return nil }
        let words = { (value: String?) in (value ?? "").split(whereSeparator: \.isWhitespace).map(String.init) }
        let rigs = words(current).filter { $0 != "base" }
        var added: [String] = [], removed: [String] = [], pins: [String] = []
        if let data = env["RIG_PICKS"]?.data(using: .utf8),
           let picks = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] {
            added = (picks["added"] as? [String]) ?? []
            removed = (picks["removed"] as? [String]) ?? []
            pins = ((picks["loaded"] as? [[String: Any]]) ?? []).compactMap { $0["plugin"] as? String }
        }
        let label = (["base"] + rigs + added).joined(separator: " + ") + removed.map { " - \($0)" }.joined()
        return RigLoad(
            tool: env["RIG_TOOL"].flatMap { $0.isEmpty ? nil : $0 },
            rigs: rigs,
            added: added,
            removed: removed,
            pins: pins,
            live: words(env["RIG_LIVE"]),
            switched: !(env["RIG_SWITCHED"] ?? "").isEmpty,
            label: label
        )
    }
}

/// One agent process running in a tab's panes, as the process table and its environment show it.
struct TabAgent: Equatable {
    let pid: pid_t
    let tty: String
    let tool: String
    let rig: RigLoad?
}

/// The session page's content: the selected tab, and each agent session running in it.
struct TabInfoSnapshot: Encodable {
    struct Agent: Encodable {
        var tool: String
        var pid: Int32
        var tty: String
        var project: String?
        var task: String?
        var status: String?
        var sessionID: String?
        var rig: RigLoad?
    }

    var tabID: String
    var title: String
    /// The name and subtitle the user gave the tab, empty for none, and what shows without
    /// them, for the session page's fields (TAB-08).
    var name: String
    var ownTitle: String
    var subtitle: String
    var ownSubtitle: String
    var session: String
    var folder: String?
    var workspace: String
    var agents: [Agent]
}

extension ProcessInspector {
    /// The agents (Claude Code, Codex, Grok Build) whose panes belong to the tab: one per
    /// terminal, the earliest process on it, since an agent's helpers share its terminal.
    static func agents(tabID: String, session: String) -> [TabAgent] {
        var found: [TabAgent] = []
        for (tty, entries) in processesByTTY() {
            for entry in entries.filter(\.isAgent).sorted(by: { $0.pid < $1.pid }) {
                guard let env = environment(of: entry.pid),
                      env["BRIDGE_TAB_ID"] == tabID || env["ZELLIJ_SESSION_NAME"] == session else { continue }
                let rig = RigLoad.from(environment: env)
                found.append(TabAgent(pid: entry.pid, tty: tty, tool: rig?.tool ?? toolName(entry.command), rig: rig))
                break
            }
        }
        return found.sorted { $0.pid < $1.pid }
    }

    /// rig's slug for an agent started without rig, from its executable's name.
    static func toolName(_ command: String) -> String {
        let name = (command as NSString).lastPathComponent.lowercased()
        return ["claude", "codex", "grok"].first { name.contains($0) } ?? name
    }
}
