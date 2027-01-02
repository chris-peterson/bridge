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
    /// The colors each pane was given, by its program or by Bridge, those out of view included.
    private(set) var colors: [String: PaneColors]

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
        colors = listed.reduce(into: [:]) { $0[id($1)] = PaneColors(text: $1["default_fg"] as? String, background: $1["default_bg"] as? String) }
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

    /// Which pane has the focus, `2 of 3`, while there's another to tell it from (SIDEBAR-04): in
    /// rows from the top, each from the left, the order ⌘] goes in, then the floating ones, so one
    /// opening renumbers none of the others.
    var position: String? {
        let ordered = panes.sorted { ($0.isFloating ? 1 : 0, $0.y, $0.x) < ($1.isFloating ? 1 : 0, $1.y, $1.x) }
        guard ordered.count > 1, let index = ordered.firstIndex(where: { $0.id == focused }) else { return nil }
        return "\(index + 1) of \(ordered.count)"
    }

    /// The colors zellij is to give panes so that those in view beside the focused one have `dim`'s
    /// text and no other pane keeps one of Bridge's. Counts them as given. A pane whose program set
    /// either color for itself keeps both.
    mutating func recolor(for dim: PaneDim) -> [String: PaneColors] {
        // Only a terminal pane has a program's screen to color.
        let others = panes.count > 1 ? Set(panes.map(\.id).filter { $0 != focused && $0.hasPrefix("terminal_") }) : []
        var wanted: [String: PaneColors] = [:]
        for (id, now) in colors {
            var next = now
            if let background = now.background, PaneDim.wasOurs(background: background) { next.background = nil }
            if now.text.map(PaneDim.isOurs) ?? true {
                next.text = others.contains(id) && next.background == nil ? dim.color : nil
            }
            if next != now { wanted[id] = next }
        }
        colors.merge(wanted) { $1 }
        return wanted
    }
}

/// A pane's own default colors, as zellij takes them (`#909194`); nil for the terminal's.
struct PaneColors: Equatable {
    var text: String?
    var background: String?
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

/// How a split tab's other panes are set back (SETTINGS-13): their text fades toward the
/// background. zellij draws that (`set-pane-color`), so it moves with the panes and lies under
/// zellij's own menus, neither of which a view of Bridge's over the terminal can do. It reaches the
/// text in the default color; text a program colored stays as it is.
struct PaneDim: Equatable {
    static let maximum = 0.8
    static let step = 0.1
    static let standard = PaneDim(0.5)

    /// How far the text goes toward the background, from 0 (not at all) to `maximum`.
    let amount: Double

    init(_ amount: Double) {
        self.amount = amount.isFinite ? (min(Self.maximum, max(0, amount)) * 100).rounded() / 100 : 0
    }

    init(_ config: BridgeConfig) {
        self = config.paneDim.map(Self.init) ?? .standard
    }

    /// As zellij takes it, `#909194`; nil for no dimming.
    var color: String? { amount > 0 ? Self.mix(Theme.foreground, Theme.background, amount) : nil }

    private static func mix(_ from: NSColor, _ to: NSColor, _ amount: Double) -> String {
        func mixed(_ part: KeyPath<NSColor, CGFloat>) -> Int {
            Int(((from[keyPath: part] + (to[keyPath: part] - from[keyPath: part]) * amount) * 255).rounded())
        }
        return String(format: "#%02x%02x%02x", mixed(\.redComponent), mixed(\.greenComponent), mixed(\.blueComponent))
    }

    /// Every color dimmed text can be. A session keeps its panes' colors while Bridge is closed or
    /// the setting changes, so this is how Bridge knows its own from a program's.
    private static let colors = Set((1...Int((maximum * 100).rounded())).compactMap { PaneDim(Double($0) / 100).color })
    /// The backgrounds Bridge once marked the focused pane with. A session that was running then
    /// still has one.
    private static let backgrounds = Set((1...20).map { mix(Theme.background, Theme.foreground, Double($0) / 100) })

    static func wasOurs(background: String) -> Bool { backgrounds.contains(background.lowercased()) }

    static func isOurs(_ color: String) -> Bool { colors.contains(color.lowercased()) }
}
