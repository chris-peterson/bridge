import AppKit

/// The panes zellij shows in a tab and which one has the focus, in cells from the terminal's top
/// left. zellij draws them all into one terminal, so this is how Bridge tells them apart.
struct PaneLayout: Equatable {
    struct Pane: Equatable {
        /// As zellij names it: `terminal_3`, or `plugin_5` for one of its own.
        let id: String
        let name: String
        let isFloating: Bool
        /// The part a program draws in, or for a floating pane its frame as well.
        let x, y, columns, rows: Int
    }

    /// Those in view: the focused pane's zellij tab, or that pane alone while it's full screen.
    /// Floating panes show only while one of them has the focus.
    var panes: [Pane]
    var focused: String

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
            return Pane(id: id(pane), name: Self.name(of: pane), isFloating: floating, x: x, y: y, columns: columns, rows: rows)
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

    private static let shells: Set = ["zsh", "bash", "fish", "sh", "dash", "ksh", "tcsh", "nu", "xonsh", "elvish", "pwsh"]

    /// What to call a pane: a shell's directory, as its tab would read, or what else runs in it,
    /// by the title it set. A program that sets none leaves its shell's, a path or `user@host:~`.
    static func name(of pane: [String: Any]) -> String {
        let title = (pane["title"] as? String ?? "").trimmingCharacters(in: .whitespaces)
        let command = (pane["pane_command"] as? String ?? "").split(separator: " ").first.map(String.init) ?? ""
        let program = (command as NSString).lastPathComponent.trimmingCharacters(in: ["-"])
        if program.isEmpty || shells.contains(program) {
            return PaneInfo(cwd: pane["pane_cwd"] as? String, title: title).headline ?? "Shell"
        }
        let isShells = title.isEmpty || title.hasPrefix("/") || title.hasPrefix("~") || title.range(of: #"^\S+@\S+:"#, options: .regularExpression) != nil
        return isShells ? program : title
    }

    /// How far a pane's shade reaches past its cells toward a neighbor: short of the divider in
    /// the middle of the cell between them, so zellij's line keeps its color.
    private static let reach: CGFloat = 0.25

    /// Where a pane sits, from the top left of a view `size` large whose cells start at `origin`.
    /// One along the terminal's edge takes in the margin around it.
    func rect(of pane: Pane, cell: CGSize, origin: CGPoint, in size: CGSize) -> CGRect {
        var left = origin.x + CGFloat(pane.x) * cell.width, top = origin.y + CGFloat(pane.y) * cell.height
        var right = left + CGFloat(pane.columns) * cell.width, bottom = top + CGFloat(pane.rows) * cell.height
        if !pane.isFloating {
            let tiled = panes.filter { !$0.isFloating }
            left = pane.x == 0 ? 0 : left - cell.width * Self.reach
            top = pane.y == 0 ? 0 : top - cell.height * Self.reach
            right = pane.x + pane.columns >= tiled.map { $0.x + $0.columns }.max()! ? size.width : right + cell.width * Self.reach
            bottom = pane.y + pane.rows >= tiled.map { $0.y + $0.rows }.max()! ? size.height : bottom + cell.height * Self.reach
        }
        return CGRect(x: left, y: top, width: right - left, height: bottom - top)
    }
}

/// What `zellij events` says of a session's panes. It says nothing when they are resized.
enum PaneEvent: Equatable {
    case focused(String)
    case opened(String)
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
        case "initial_state": self = .changed
        default:
            guard Self.types.contains(type) else { return nil }
            self = .changed
        }
    }
}

/// How the panes without the focus are set back (SETTINGS-13).
struct InactivePanes: Equatable {
    static let maximumBlur = 4.0
    static let blurStep = 0.5
    static let maximumDim = 0.8
    static let dimStep = 0.1
    static let standard = InactivePanes(blur: 0.5, dim: 0.3, outline: true)

    /// The blur's radius, in points.
    var blur: Double
    /// How far they fade into the terminal's background, from 0 to 1.
    var dim: Double
    var outline: Bool

    init(blur: Double, dim: Double, outline: Bool) {
        self.blur = Self.kept(blur, to: Self.maximumBlur)
        self.dim = Self.kept(dim, to: Self.maximumDim)
        self.outline = outline
    }

    init(_ config: BridgeConfig) {
        self.init(blur: config.inactiveBlur ?? Self.standard.blur, dim: config.inactiveDim ?? Self.standard.dim, outline: config.inactiveOutline ?? Self.standard.outline)
    }

    /// `value` between 0 and `maximum`, to the hundredth.
    private static func kept(_ value: Double, to maximum: Double) -> Double {
        value.isFinite ? (min(maximum, max(0, value)) * 100).rounded() / 100 : 0
    }
}

/// Over a split tab's terminal: blurs, fades, and outlines every pane but the focused one
/// (TAB-19), and passes every click through.
@MainActor
final class PaneShadeView: NSView {
    /// As the settings have it, for every window.
    static var look = InactivePanes.standard
    static let cornerRadius: CGFloat = 6

    /// The shades' shape, which cuts out the whole view. The blur is on the view's own layer with
    /// it: on a layer inside, macOS blurs nothing beyond the view.
    private let cutout = CAShapeLayer()
    private let outline = CAShapeLayer()
    /// The focused pane, in this view, while the tab is split.
    private(set) var focusedRect: NSRect?

    override var isFlipped: Bool { true }
    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        layer?.mask = cutout
        outline.fillColor = nil
        // The cutout leaves the inner half of it.
        outline.lineWidth = 2
        outline.strokeColor = NSColor.white.withAlphaComponent(0.14).cgColor
        layer?.addSublayer(outline)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    /// Shades `layout`, its cells `cell` large from `origin`; nothing for a tab that isn't split.
    func show(_ layout: PaneLayout?, cell: CGSize?, origin: CGPoint, animated: Bool) {
        guard let layout, let cell, layout.panes.count > 1, let focused = layout.focusedPane else {
            focusedRect = nil
            isHidden = true
            return
        }
        func rect(_ pane: PaneLayout.Pane) -> CGRect { layout.rect(of: pane, cell: cell, origin: origin, in: bounds.size) }
        focusedRect = rect(focused)
        isHidden = false

        let shades = CGMutablePath()
        for pane in layout.panes where pane.id != focused.id {
            let frame = rect(pane)
            let radius = min(Self.cornerRadius, frame.width / 2, frame.height / 2)
            var shade = CGPath(roundedRect: frame, cornerWidth: radius, cornerHeight: radius, transform: nil)
            // A floating pane covers the tiled ones, and the focused one the rest.
            for above in layout.panes where above.isFloating && above.id != pane.id && (!pane.isFloating || above.id == focused.id) {
                shade = shade.subtracting(CGPath(rect: rect(above), transform: nil))
            }
            shades.addPath(shade)
        }

        CATransaction.begin()
        CATransaction.setDisableActions(true)
        let look = Self.look
        layerUsesCoreImageFilters = look.blur > 0
        backgroundFilters = look.blur > 0 ? [Self.filter(radius: look.blur)] : []
        layer?.backgroundColor = Theme.background.withAlphaComponent(look.dim).cgColor
        cutout.frame = bounds
        cutout.path = shades
        outline.frame = bounds
        outline.path = shades
        outline.isHidden = !look.outline
        if animated, !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
            let fade = CATransition()
            fade.type = .fade
            fade.duration = 0.15
            layer?.add(fade, forKey: "switch")
        }
        CATransaction.commit()
    }

    private static func filter(radius: Double) -> CIFilter {
        let filter = CIFilter(name: "CIGaussianBlur")!
        filter.setDefaults()
        filter.setValue(radius, forKey: kCIInputRadiusKey)
        return filter
    }
}
