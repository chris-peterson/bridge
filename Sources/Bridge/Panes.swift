import AppKit

/// The panes zellij shows in a tab and which one has the focus, in cells from the terminal's top
/// left. zellij draws them all into one terminal, so this is how Bridge tells them apart.
struct PaneLayout: Equatable {
    struct Pane: Equatable {
        /// As zellij names it: `terminal_3`, or `plugin_5` for one of its own.
        let id: String
        let isFloating: Bool
        /// The part a program draws in, or for a floating pane its frame as well.
        let x, y, columns, rows: Int
    }

    /// Those in view: the focused pane's zellij tab, or that pane alone while it's full screen.
    /// Floating panes show only while one of them has the focus.
    var panes: [Pane]
    var focused: String
    /// The background each pane was given, by its program or by Bridge, those out of view included.
    private(set) var backgrounds: [String: String]

    var focusedPane: Pane? { panes.first { $0.id == focused } }

    /// Reads `list-panes --all --json`. Each zellij tab has a focused pane of its own, and so do
    /// its floating panes, so the client's comes first.
    init?(json: String, client: String?) {
        guard let data = json.data(using: .utf8),
              let listed = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]] else { return nil }
        func flag(_ pane: [String: Any], _ key: String) -> Bool { pane[key] as? Bool == true }
        func id(_ pane: [String: Any]) -> String { "\(flag(pane, "is_plugin") ? "plugin" : "terminal")_\(pane["id"] as? Int ?? -1)" }
        // zellij's hidden bars are plugin panes nobody can select.
        let shown = listed.filter { !flag($0, "is_suppressed") && $0["is_selectable"] as? Bool != false }
        guard let from = shown.first(where: { id($0) == client }) ?? shown.first(where: { flag($0, "is_focused") }) else { return nil }
        focused = id(from)
        backgrounds = listed.reduce(into: [:]) { $0[id($1)] = $1["default_bg"] as? String }
        panes = shown.compactMap { pane in
            let floating = flag(pane, "is_floating")
            guard pane["tab_id"] as? Int == from["tab_id"] as? Int,
                  !floating || flag(from, "is_floating"),
                  !flag(from, "is_fullscreen") || id(pane) == id(from),
                  !flag(pane, "is_collapsed") else { return nil }
            let part = floating ? "pane_" : "pane_content_"
            guard let x = pane[part + "x"] as? Int, let y = pane[part + "y"] as? Int,
                  let columns = pane[part + "columns"] as? Int, let rows = pane[part + "rows"] as? Int,
                  columns > 0, rows > 0 else { return nil }
            return Pane(id: id(pane), isFloating: floating, x: x, y: y, columns: columns, rows: rows)
        }
    }

    /// The first client's pane from `list-clients`, e.g. `terminal_3`.
    static func clientPane(_ output: String) -> String? {
        for line in output.split(whereSeparator: \.isNewline).dropFirst() {
            let columns = line.split(separator: " ", omittingEmptySubsequences: true)
            if columns.count >= 2, columns[1].hasPrefix("terminal_") || columns[1].hasPrefix("plugin_") { return String(columns[1]) }
        }
        return nil
    }

    /// Those in view by their numbers, from 1 (SHORTCUT-12): rows from the top, each from the left,
    /// the order ⌘] goes in, then the floating ones, so one opening renumbers none of the others.
    var numbered: [Pane] {
        panes.sorted { ($0.isFloating ? 1 : 0, $0.y, $0.x) < ($1.isFloating ? 1 : 0, $1.y, $1.x) }
    }

    /// The focused pane's number, while there's another to tell it from.
    var focusedNumber: Int? {
        panes.count > 1 ? numbered.firstIndex { $0.id == focused }.map { $0 + 1 } : nil
    }

    /// A left click on a cell of `pane` that no floating one covers, as a terminal reports it; nil
    /// when all of it is covered. It moves the focus of the client showing the tab, which
    /// zellij's `focus-pane-id` doesn't. As with any click that moves the focus, the pane's
    /// program sees only the release.
    func click(on pane: Pane) -> String? {
        // A floating pane's frame has buttons, and dragging it moves the pane.
        let inset = pane.isFloating ? 1 : 0
        let above = panes.filter { $0.isFloating && $0.id != pane.id }
        for row in pane.y + inset..<max(pane.y + inset, pane.y + pane.rows - inset) {
            for column in pane.x + inset..<max(pane.x + inset, pane.x + pane.columns - inset)
            where !above.contains(where: { ($0.x..<$0.x + $0.columns).contains(column) && ($0.y..<$0.y + $0.rows).contains(row) }) {
                return Zellij.click(column: column, row: row)
            }
        }
        return nil
    }

    /// The colors zellij is to give panes so that the focused one of several has `highlight`'s and
    /// no other pane keeps one of Bridge's; nil takes a pane's away. Counts them as given. A
    /// background the pane's program set for itself is left alone.
    mutating func recolor(for highlight: PaneHighlight) -> [String: String?] {
        var wanted: [String: String?] = [:]
        for (id, color) in backgrounds where id != focused && PaneHighlight.isOurs(color) { wanted[id] = .some(nil) }
        // Only a terminal pane has a program's screen to color.
        if focused.hasPrefix("terminal_") {
            let color = panes.count > 1 ? highlight.color : nil, now = backgrounds[focused]
            if now != color, now.map(PaneHighlight.isOurs) ?? true { wanted[focused] = .some(color) }
        }
        for (id, color) in wanted { backgrounds[id] = color }
        return wanted
    }
}

/// What became of a tab's panes.
enum PaneChange {
    /// They moved, or the focus went to a new one.
    case moved
    /// The focus went to a pane that was already there.
    case switched
    /// One closed and left a single pane in view.
    case leftOne
}

/// What `zellij events` says of a session's panes. It says nothing when they are resized.
enum PaneEvent: Equatable {
    case focused(String)
    case opened(String)
    case closed(String)
    /// Something else that may have moved them.
    case changed

    static let types = ["pane_focused", "pane_opened", "pane_closed", "pane_moved", "pane_floating_changed", "pane_fullscreen_changed", "tab_focused"]

    init?(line: String) {
        guard let event = try? JSONSerialization.jsonObject(with: Data(line.utf8)) as? [String: Any],
              let type = event["event"] as? String else { return nil }
        switch type {
        case "pane_focused":
            guard let id = event["pane_id"] as? String else { return nil }
            self = .focused(id)
        case "pane_opened":
            guard let id = (event["pane"] as? [String: Any])?["pane_id"] as? String else { return nil }
            self = .opened(id)
        case "pane_closed":
            guard let id = event["pane_id"] as? String else { return nil }
            self = .closed(id)
        case "initial_state": self = .changed
        default:
            guard Self.types.contains(type) else { return nil }
            self = .changed
        }
    }
}

/// How a split tab's focused pane stands out (SETTINGS-13): its background, lighter than the
/// others'. zellij draws it (`set-pane-color`), so it moves with the pane and lies under zellij's
/// own menus, neither of which a view of Bridge's over the terminal can do.
struct PaneHighlight: Equatable {
    static let maximum = 0.2
    static let step = 0.02
    static let standard = PaneHighlight(0.06)

    /// How far the background goes toward the text's color, from 0 (not at all) to `maximum`.
    let amount: Double

    init(_ amount: Double) {
        self.amount = amount.isFinite ? (min(Self.maximum, max(0, amount)) * 100).rounded() / 100 : 0
    }

    init(_ config: BridgeConfig) {
        self = config.paneHighlight.map(Self.init) ?? .standard
    }

    /// As zellij takes it, `#343641`; nil for no highlight.
    var color: String? {
        guard amount > 0 else { return nil }
        func mixed(_ part: KeyPath<NSColor, CGFloat>) -> Int {
            let from = Theme.background[keyPath: part], to = Theme.foreground[keyPath: part]
            return Int(((from + (to - from) * amount) * 255).rounded())
        }
        return String(format: "#%02x%02x%02x", mixed(\.redComponent), mixed(\.greenComponent), mixed(\.blueComponent))
    }

    /// Every color a highlight can be. A session keeps its panes' colors while Bridge is closed or
    /// the setting changes, so this is how Bridge knows its own from a program's.
    private static let colors = Set((1...Int((maximum * 100).rounded())).compactMap { PaneHighlight(Double($0) / 100).color })

    static func isOurs(_ color: String) -> Bool { colors.contains(color.lowercased()) }
}
