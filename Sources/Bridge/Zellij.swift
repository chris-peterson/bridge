import Foundation

struct ZellijSessionInfo: Equatable {
    let name: String
    /// Ended, but serialized: attaching resurrects it.
    let exited: Bool
}

/// Every Bridge tab is one zellij session named `bridge-<id>`, so a tab survives Bridge
/// quitting exactly as a zellij session survives its client detaching.
struct Zellij {
    static let sessionPrefix = Channel.current.sessionPrefix
    static let idAlphabet = Set("abcdefghijkmnpqrstuvwxyz23456789")
    static let idLength = 6

    let binary: String
    let environment: [String: String]
    /// Bridge's keys preset, once written (ZELLIJ-07).
    var keys: String?

    static func sessionName(forTab id: String) -> String { sessionPrefix + id }

    static func newTabID() -> String {
        let alphabet = Array(idAlphabet)
        return String((0..<idLength).map { _ in alphabet[Int.random(in: 0..<alphabet.count)] })
    }

    /// True for a session this Bridge made: its prefix and a tab id, nothing more, so Bridge
    /// never adopts or discards Bridge Dev's `bridge-dev-<id>` sessions, nor Dev Bridge's.
    static func isOwnSession(_ name: String, prefix: String = sessionPrefix) -> Bool {
        guard name.hasPrefix(prefix) else { return false }
        let id = name.dropFirst(prefix.count)
        return id.count == idLength && id.allSatisfy(idAlphabet.contains)
    }

    /// Attach, resurrect, or create, whichever the session needs. `on_force_close detach`
    /// pins what a client that is killed does (Bridge quitting is one), whatever the user's
    /// config says: the session lives on. A new session starts with zellij's bars hidden:
    /// the sidebar already names the tab. Bridge offers no way to show them again: in zellij
    /// 0.46 a tab with split panes, resized while its bars are hidden, puts them back in the
    /// wrong place. zellij's hints are off as well, the mode's keys it would show in a corner
    /// and the help text that follows the pointer, since they drew the eye from the terminal.
    /// Pane frames are off too: a frame's title is whatever the pane's program sets, a shell's
    /// `user@host:~` on every pane, and a thin divider still marks the focused pane.
    /// With `keys`, Bridge's preset (`ZellijKeys`), a new session starts locked (ZELLIJ-07).
    static func attachArguments(session: String, keys: String? = nil) -> [String] {
        let locked = keys.map { ["--default-mode", "locked", "--keybinds-preset", $0] } ?? []
        return [
            "attach", "--create", session,
            "options",
            "--on-force-close", "detach",
            "--bars-hidden-on-start", "all",
            "--hidden-bars-notification", "false",
            "--pane-frames", "false",
            "--mode-hints-when-bars-hidden", "false",
            "--mouse-hover-tips", "false",
        ] + locked
    }

    enum SplitDirection: String {
        case right, down
    }

    /// Splits the focused pane of the session's active tab.
    func split(session: String, direction: SplitDirection, cwd: String?) {
        var arguments = ["--session", session, "action", "new-pane", "--direction", direction.rawValue]
        if let cwd { arguments += ["--cwd", cwd] }
        run(arguments)
    }

    static func focusPaneArguments(session: String, next: Bool) -> [String] {
        ["--session", session, "action", next ? "focus-next-pane" : "focus-previous-pane"]
    }

    /// Moves focus to the next or previous pane of the session's active tab, wrapping around.
    func focusPane(session: String, next: Bool) {
        run(Self.focusPaneArguments(session: session, next: next))
    }

    enum Direction: String, Equatable {
        case up, down, left, right
    }

    static func moveFocusArguments(session: String, direction: Direction) -> [String] {
        ["--session", session, "action", "move-focus", direction.rawValue]
    }

    /// ⌥⌘ arrows: the pane beside the focused one in `direction`, as in iTerm2.
    func moveFocus(session: String, direction: Direction) {
        run(Self.moveFocusArguments(session: session, direction: direction))
    }

    static func resizePaneArguments(session: String, direction: Direction) -> [String] {
        ["--session", session, "action", "resize", "increase", direction.rawValue]
    }

    /// ⌃⌘ arrows: moves the focused pane's divider a step in `direction`. zellij grows the pane
    /// that way, or where it has no neighbor there, moves its far divider the same way instead.
    func resizePane(session: String, direction: Direction) {
        run(Self.resizePaneArguments(session: session, direction: direction))
    }

    /// zellij takes away whichever color it isn't given.
    static func colorPaneArguments(session: String, pane: String, colors: PaneColors) -> [String] {
        let given = (colors.text.map { ["--fg", $0] } ?? []) + (colors.background.map { ["--bg", $0] } ?? [])
        return ["--session", session, "action", "set-pane-color", "--pane-id", pane] + (given.isEmpty ? ["--reset"] : given)
    }

    /// Gives a pane its own default colors, or the terminal's back (TAB-19).
    func colorPane(session: String, pane: String, colors: PaneColors) {
        run(Self.colorPaneArguments(session: session, pane: pane, colors: colors))
    }

    /// ⌘K: clears the focused pane's scrollback and screen, as zellij's `clear` action does,
    /// then sends Ctrl+L so the program in it draws itself again (a shell, its prompt).
    func clear(session: String) {
        run(["--session", session, "action", "clear"])
        run(["--session", session, "action", "write", "12"])
    }

    /// The focused pane's scrollback in the user's editor, from the Tab menu.
    func editScrollback(session: String) {
        run(["--session", session, "action", "edit-scrollback"])
    }

    /// Ends the session but keeps its resurrection data, so attaching brings back its panes and
    /// their folders (SHORTCUT-03's ⇧⌘T).
    func killSession(_ name: String) {
        // zellij saves a session only now and then, so a `cd` just before would be lost.
        run(["--session", name, "action", "save-session"], timeout: 3)
        run(["kill-session", name])
    }

    /// The environment a tab's client runs with. zellij's server inherits it when this client
    /// starts the session, and every pane inherits the server's, so `BRIDGE_TAB_ID` is how a
    /// process in a pane (a Claude Code session beacon tracks) is traced back to its tab.
    func clientEnvironment(tabID: String) -> [String] {
        var env = environment
        env["TERM"] = "xterm-256color"
        env["COLORTERM"] = "truecolor"
        env["TERM_PROGRAM"] = "Bridge"
        env["BRIDGE_TAB_ID"] = tabID
        return env.map { "\($0.key)=\($0.value)" }.sorted()
    }

    @discardableResult
    func run(_ arguments: [String], timeout: TimeInterval = 10) -> (status: Int32, output: String) {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: binary)
        process.arguments = arguments
        process.environment = environment
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = pipe
        process.standardInput = FileHandle.nullDevice
        do {
            try process.run()
        } catch {
            Log.info("zellij \(arguments.joined(separator: " ")) did not start: \(error)")
            return (-1, "")
        }
        var data = Data()
        let reader = DispatchQueue(label: "bridge.zellij.read")
        let done = DispatchSemaphore(value: 0)
        reader.async {
            data = pipe.fileHandleForReading.readDataToEndOfFile()
            done.signal()
        }
        let deadline = Date().addingTimeInterval(timeout)
        while process.isRunning && Date() < deadline {
            Thread.sleep(forTimeInterval: 0.01)
        }
        var timedOut = false
        if process.isRunning {
            timedOut = true
            Log.info("zellij \(arguments.joined(separator: " ")) timed out")
            Self.stop(process)
        }
        _ = done.wait(timeout: .now() + 1)
        // Foundation raises on reading the status of a process still running, which took the
        // whole app down when a probe timed out; `stop` waits for it to exit first.
        return (timedOut ? -1 : process.terminationStatus, String(decoding: data, as: UTF8.self))
    }

    /// Ends a process that ran past its timeout: SIGTERM, a moment to exit, then SIGKILL, and
    /// back only once it has exited.
    static func stop(_ process: Process, grace: TimeInterval = 0.5) {
        process.terminate()
        let deadline = Date().addingTimeInterval(grace)
        while process.isRunning && Date() < deadline {
            Thread.sleep(forTimeInterval: 0.01)
        }
        if process.isRunning { kill(process.processIdentifier, SIGKILL) }
        process.waitUntilExit()
    }

    func listSessions() -> [ZellijSessionInfo] {
        let result = run(["list-sessions", "--no-formatting"])
        return Self.parseSessions(result.output)
    }

    /// Kills the session if it is running and forgets its resurrection data.
    func deleteSession(_ name: String) {
        run(["delete-session", "--force", name])
    }

    static func parseSessions(_ output: String) -> [ZellijSessionInfo] {
        output.split(whereSeparator: \.isNewline).compactMap { line in
            let text = stripANSI(String(line)).trimmingCharacters(in: .whitespaces)
            guard let name = text.split(separator: " ").first.map(String.init), !name.isEmpty,
                  !text.hasPrefix("No active") else { return nil }
            return ZellijSessionInfo(name: name, exited: text.contains("EXITED"))
        }
    }

    static func stripANSI(_ text: String) -> String {
        text.replacingOccurrences(of: "\u{1b}\\[[0-9;?]*[A-Za-z]", with: "", options: .regularExpression)
    }

    /// zellij titles the outer terminal "Zellij (<session>) - <pane title>"; the session name
    /// is Bridge's own bookkeeping, so only the pane title is worth showing.
    /// zellij 0.47 writes "<session> | <pane title>", older releases "Zellij (<session>) - <title>".
    static func paneTitle(fromTerminalTitle title: String) -> String {
        let trimmed = title.trimmingCharacters(in: .whitespaces)
        for pattern in [#"^Zellij \([^)]*\)( - )?"#, #"^bridge-(dev-)?[a-z0-9]+( \| )?"#] {
            if let match = trimmed.range(of: pattern, options: .regularExpression) {
                return String(trimmed[match.upperBound...]).trimmingCharacters(in: .whitespaces)
            }
        }
        return trimmed
    }
}

/// What a tab with no beacon session shows: its focused pane's directory, whatever runs in it.
struct PaneInfo: Equatable {
    var cwd: String?
    var title: String

    /// The directory's name, the way a terminal tab usually reads.
    var headline: String? {
        guard let cwd, !cwd.isEmpty else { return title.isEmpty ? nil : title }
        if cwd == FileManager.default.homeDirectoryForCurrentUser.path { return "~" }
        return (cwd as NSString).lastPathComponent
    }

    /// The whole path, or nothing where it would repeat the headline.
    var detail: String {
        guard let cwd else { return "" }
        let path = (cwd as NSString).abbreviatingWithTildeInPath
        return path == headline ? "" : path
    }
}

extension Zellij {
    func focusedPane(session: String) -> PaneInfo? { panes(session: session)?.focused }

    /// The focused pane, and where each pane in view is. Naming the client's pane, where it's
    /// known, saves asking for it.
    func panes(session: String, client: String? = nil) -> (focused: PaneInfo?, layout: PaneLayout?)? {
        let clients = client.map { "CLIENT_ID ZELLIJ_PANE_ID\n1 \($0)" } ?? run(["--session", session, "action", "list-clients"], timeout: 3).output
        let panes = run(["--session", session, "action", "list-panes", "--all", "--json"], timeout: 3)
        guard panes.status == 0 else { return nil }
        return (Self.focusedPane(json: panes.output, preferring: Self.clientPaneID(clients)),
                PaneLayout(json: panes.output, client: PaneLayout.clientPane(clients)))
    }

    /// The first client's pane from `list-clients`, e.g. `terminal_3` → 3.
    static func clientPaneID(_ output: String) -> Int? {
        for line in output.split(whereSeparator: \.isNewline).dropFirst() {
            let columns = line.split(separator: " ", omittingEmptySubsequences: true)
            guard columns.count >= 2, columns[1].hasPrefix("terminal_") else { continue }
            return Int(columns[1].dropFirst("terminal_".count))
        }
        return nil
    }

    static func focusedPane(json: String, preferring id: Int?) -> PaneInfo? {
        guard let data = json.data(using: .utf8),
              let panes = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]] else { return nil }
        let terminals = panes.filter { ($0["is_plugin"] as? Bool) == false }
        let pane = terminals.first { id != nil && ($0["id"] as? Int) == id }
            ?? terminals.first { ($0["is_focused"] as? Bool) == true && ($0["is_suppressed"] as? Bool) != true }
            ?? terminals.first
        guard let pane else { return nil }
        let state = pane["command_state"] as? [String: Any]
        let reported = (state?["cwd"] as? [String: Any])?["path"] as? String
        return PaneInfo(
            cwd: reported ?? (pane["pane_cwd"] as? String),
            title: (pane["title"] as? String) ?? ""
        )
    }

    /// How many panes ⌘] and ⌘[ can move between (SHORTCUT-12); 0 when zellij doesn't say.
    func panesInReach(session: String) -> Int {
        let panes = run(["--session", session, "action", "list-panes", "--all", "--json"], timeout: 3)
        guard panes.status == 0 else { return 0 }
        return Self.panesInReach(
            json: panes.output,
            preferring: Self.clientPaneID(run(["--session", session, "action", "list-clients"], timeout: 3).output)
        )
    }

    /// The focused pane and those zellij moves between from it: the rest of its zellij tab,
    /// floating panes apart from the others. The client's pane is asked for only when more than
    /// one pane has a focus, which costs a second command.
    static func panesInReach(json: String, preferring id: @autoclosure () -> Int?) -> Int {
        guard let data = json.data(using: .utf8),
              let panes = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]] else { return 0 }
        func flag(_ pane: [String: Any], _ key: String) -> Bool { pane[key] as? Bool == true }
        let terminals = panes.filter { !flag($0, "is_plugin") && !flag($0, "is_suppressed") }
        var focused = terminals.filter { flag($0, "is_focused") }
        if focused.count > 1, let id = id() { focused = terminals.filter { $0["id"] as? Int == id } }
        guard let from = focused.first else { return 0 }
        return terminals.count {
            $0["tab_id"] as? Int == from["tab_id"] as? Int && flag($0, "is_floating") == flag(from, "is_floating")
        }
    }

    /// The pane a file is dropped on (TAB-15), and a cell inside it to click.
    struct DropTarget: Equatable {
        let pane: Int
        let isFocused: Bool
        let column: Int
        let row: Int

        /// A left click on the cell, as a terminal reports it. zellij's `focus-pane-id` moves
        /// only the focus of the command that runs it, not that of the client showing the tab.
        var click: String { Zellij.click(column: column, row: row) }
    }

    static func click(column: Int, row: Int) -> String {
        "\u{1b}[<0;\(column + 1);\(row + 1)M\u{1b}[<0;\(column + 1);\(row + 1)m"
    }

    func dropTarget(session: String, column: Int, row: Int) -> DropTarget? {
        let clients = run(["--session", session, "action", "list-clients"], timeout: 3)
        let panes = run(["--session", session, "action", "list-panes", "--all", "--json"], timeout: 3)
        return Self.dropTarget(json: panes.output, column: column, row: row, preferring: Self.clientPaneID(clients.output))
    }

    /// Pastes `text` into a pane, or into the focused one when that is nil.
    func paste(_ text: String, session: String, pane: Int?) {
        run(Self.pasteArguments(text, session: session, pane: pane))
    }

    static func pasteArguments(_ text: String, session: String, pane: Int?) -> [String] {
        ["--session", session, "action", "paste"] + (pane.map { ["--pane-id", "terminal_\($0)"] } ?? []) + ["--", text]
    }

    /// The pane at a cell of the active tab, or the focused pane where the cell is in none.
    /// Floating panes cover the others, and show only while one of them has the focus.
    static func dropTarget(json: String, column: Int, row: Int, preferring id: Int?) -> DropTarget? {
        guard let data = json.data(using: .utf8),
              let panes = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]] else { return nil }
        func flag(_ pane: [String: Any], _ key: String) -> Bool { pane[key] as? Bool == true }
        let terminals = panes.filter { !flag($0, "is_plugin") && !flag($0, "is_suppressed") }
        // Each zellij tab has a focused pane of its own, so the client's comes first.
        guard let focused = terminals.first(where: { id != nil && $0["id"] as? Int == id })
                ?? terminals.first(where: { flag($0, "is_focused") }),
              let focusedID = focused["id"] as? Int else { return nil }
        func holds(_ pane: [String: Any]) -> Bool {
            guard let x = pane["pane_x"] as? Int, let y = pane["pane_y"] as? Int,
                  let columns = pane["pane_columns"] as? Int, let rows = pane["pane_rows"] as? Int else { return false }
            return (x..<x + max(0, columns)).contains(column) && (y..<y + max(0, rows)).contains(row)
        }
        let onFocused = DropTarget(pane: focusedID, isFocused: true, column: column, row: row)
        if flag(focused, "is_fullscreen") || holds(focused) && flag(focused, "is_floating") { return onFocused }
        let others = terminals.filter { $0["tab_id"] as? Int == focused["tab_id"] as? Int }
        let floating = flag(focused, "is_floating") ? others.filter { flag($0, "is_floating") } : []
        guard let hit = (floating + others.filter { !flag($0, "is_floating") }).first(where: holds),
              let hitID = hit["id"] as? Int, hitID != focusedID else { return onFocused }
        // A pane's divider is part of it, but a click there is zellij's to resize with.
        func inside(_ cell: Int, _ start: String, _ length: String) -> Int {
            guard let start = hit[start] as? Int, let length = hit[length] as? Int, length > 0 else { return cell }
            return min(max(cell, start), start + length - 1)
        }
        return DropTarget(
            pane: hitID, isFocused: false,
            column: inside(column, "pane_content_x", "pane_content_columns"),
            row: inside(row, "pane_content_y", "pane_content_rows")
        )
    }
}
