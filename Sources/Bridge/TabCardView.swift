import AppKit

struct CardModel: Equatable {
    var lead = ""
    var title = ""
    var subtitle = ""
    /// beacon's color state; nil when no beacon session runs in the tab.
    var color: BeaconColor?
    var selected = false
    var hint: String?
    var commandHeld = false
    var extraSessions = 0
}

/// One tab in the sidebar: a row, not a card. Only beacon's dot has color, so the selected row
/// stands out by its surface, the terminal's own, which runs into the terminal beside it, and by a
/// heavier title. The shortcut shows only while ⌘ is held.
@MainActor
final class TabCardView: NSView {
    /// The tab title's size in points: the interface's text size (SETTINGS-09), which follows the
    /// terminal's font and ⌘= and ⌘-; every row's text, spacing, and height scale with it.
    static var textSize: CGFloat = 15
    static var scale: CGFloat { textSize / 13 }
    static var height: CGFloat { (46 * scale).rounded() }

    let tabID: String
    var model = CardModel() { didSet { if model != oldValue { apply(old: oldValue) } } }

    var onMouseDown: ((TabCardView, NSEvent) -> Void)?
    var onClose: ((TabCardView) -> Void)?
    /// The tab's context menu (TAB-17), and whether it's up.
    var contextMenu: ((TabCardView) -> NSMenu?)?
    var onContextMenu: ((Bool) -> Void)?

    /// Whether the pointer is on the row.
    var onHover: ((TabCardView, Bool) -> Void)?

    /// How far past the row's right edge the terminal starts; 0 while the sidebar floats over it,
    /// with nothing to run into, and the selected row is washed instead.
    var reach: CGFloat = 0 { didSet { if reach != oldValue { apply(old: model) } } }
    /// Set on the copy of a row that shows its text whole (SIDEBAR-11): the width of the row it
    /// lies over, where the × stays unless the title needs its place.
    var rowWidth: CGFloat? { didSet { apply(old: model) } }

    /// The selected row's surface, drawn past the row to the terminal.
    private let surface = CAShapeLayer()
    private let dot = CALayer()
    private let titleField = NSTextField(labelWithString: "")
    private let subtitleField = NSTextField(labelWithString: "")
    private let hintField = NSTextField(labelWithString: "")
    private let closeButton = HoverButton()
    private var hovering = false { didSet { if hovering != oldValue { apply(old: nil) } } }
    /// Keeps the row washed while its menu is up and the pointer is on the menu.
    private var menuOpen = false { didSet { if menuOpen != oldValue { apply(old: nil) } } }

    /// Where the text starts, and the room kept after each line: the title's holds the close button.
    private static let textX: CGFloat = 26, titleTrailing: CGFloat = 34, subtitleTrailing: CGFloat = 12

    override var isFlipped: Bool { true }

    init(tabID: String) {
        self.tabID = tabID
        super.init(frame: NSRect(x: 0, y: 0, width: 220, height: Self.height))
        wantsLayer = true
        layer?.cornerRadius = 7
        layer?.cornerCurve = .continuous

        // The selected row's surface and an open row's shadow reach past its edges.
        clipsToBounds = false
        layer?.masksToBounds = false
        surface.fillColor = Theme.background.cgColor
        layer?.addSublayer(surface)
        dot.bounds = CGRect(x: 0, y: 0, width: 7, height: 7)
        dot.cornerRadius = 3.5
        dot.shadowOffset = .zero
        layer?.addSublayer(dot)

        for field in [titleField, subtitleField, hintField] {
            field.lineBreakMode = .byTruncatingTail
            field.maximumNumberOfLines = 1
            field.cell?.truncatesLastVisibleLine = true
            addSubview(field)
        }
        hintField.textColor = Theme.secondaryText
        hintField.alignment = .right

        closeButton.symbol("xmark", size: 8.5, weight: .semibold, name: "Close Tab")
        closeButton.target = self
        closeButton.action = #selector(closeClicked)
        addSubview(closeButton)

        apply(old: nil)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override func layout() {
        super.layout()
        let width = bounds.width
        let hasSubtitle = !model.subtitle.isEmpty
        let k = Self.scale
        let line1Y = (hasSubtitle ? 6 : 14) * k
        let titleHeight = (18 * k).rounded()
        dot.position = CGPoint(x: 13.5, y: line1Y + titleHeight / 2)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        surface.path = surfacePath
        CATransaction.commit()
        titleField.frame = NSRect(x: Self.textX, y: line1Y, width: width - Self.textX - Self.titleTrailing, height: titleHeight)
        subtitleField.frame = NSRect(x: Self.textX, y: (25 * k).rounded(), width: width - Self.textX - Self.subtitleTrailing, height: (16 * k).rounded())
        subtitleField.isHidden = !hasSubtitle
        // Where the pointer already is, not at the far end of a row that opened out.
        let end = rowWidth.map { titleField.widthToShowWhole > $0 - Self.textX - Self.titleTrailing ? width : $0 } ?? width
        hintField.frame = NSRect(x: end - 50, y: line1Y + (titleHeight - 14 * k) / 2, width: 40, height: (14 * k).rounded())
        closeButton.frame = NSRect(x: end - 26, y: line1Y + (titleHeight - 16) / 2, width: 16, height: 16)
    }

    /// Whether the row cuts off its title or subtitle.
    var isCut: Bool { titleField.isCut || !model.subtitle.isEmpty && subtitleField.isCut }

    /// The row, rounded at its left, running on to the terminal and flaring into its edge.
    private var surfacePath: CGPath {
        let right = bounds.width + reach, bottom = bounds.height, corner: CGFloat = 8
        let path = CGMutablePath()
        path.move(to: CGPoint(x: right, y: -corner))
        path.addQuadCurve(to: CGPoint(x: right - corner, y: 0), control: CGPoint(x: right, y: 0))
        path.addArc(tangent1End: .zero, tangent2End: CGPoint(x: 0, y: bottom), radius: corner)
        path.addArc(tangent1End: CGPoint(x: 0, y: bottom), tangent2End: CGPoint(x: right, y: bottom), radius: corner)
        path.addLine(to: CGPoint(x: right - corner, y: bottom))
        path.addQuadCurve(to: CGPoint(x: right, y: bottom + corner), control: CGPoint(x: right, y: bottom))
        path.closeSubpath()
        return path
    }

    /// The narrowest row that shows its text whole, selected or not (SIDEBAR-01).
    var fittingWidth: CGFloat {
        let title = NSTextField(labelWithAttributedString: title(selected: true)).widthToShowWhole
        let subtitle = model.subtitle.isEmpty ? 0 : subtitleField.widthToShowWhole
        return ceil(Self.textX + max(title + Self.titleTrailing, subtitle + Self.subtitleTrailing))
    }

    private func title(selected: Bool) -> NSAttributedString {
        let k = Self.scale
        let title = NSMutableAttributedString()
        if !model.lead.isEmpty {
            title.append(NSAttributedString(string: model.lead + " ", attributes: [.font: NSFont.systemFont(ofSize: 11.5 * k)]))
        }
        title.append(NSAttributedString(string: model.title, attributes: [
            .font: NSFont.systemFont(ofSize: Self.textSize, weight: selected ? .semibold : .regular),
            .foregroundColor: selected ? Theme.foreground : Theme.secondaryText,
        ]))
        if model.extraSessions > 0 {
            title.append(NSAttributedString(string: "  +\(model.extraSessions)", attributes: [
                .font: NSFont.systemFont(ofSize: 11 * k),
                .foregroundColor: Theme.tertiaryText,
            ]))
        }
        return title
    }

    /// After `textSize` changes.
    func restyle() { apply(old: nil) }

    private func apply(old: CardModel?) {
        let m = model
        let k = Self.scale
        subtitleField.font = .systemFont(ofSize: 11.5 * k)
        hintField.font = .monospacedDigitSystemFont(ofSize: 11 * k, weight: .regular)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        let joined = m.selected && reach > 0
        surface.isHidden = !joined || rowWidth != nil
        if rowWidth == nil {
            layer?.backgroundColor = (joined ? .clear : m.selected ? Theme.selectedWash : hovering || menuOpen ? Theme.hoverWash : .clear).cgColor
        } else {
            // Over the terminal, so nothing may read through it.
            let chrome = Channel.current == .dev ? Theme.devChrome : Theme.chrome
            layer?.backgroundColor = (joined ? Theme.background : chrome.blended(withFraction: m.selected ? 0.16 : 0.08, of: .white) ?? chrome).cgColor
            layer?.borderWidth = 1
            layer?.borderColor = Theme.hairline.cgColor
            layer?.shadowColor = NSColor.black.cgColor
            layer?.shadowOpacity = 0.45
            layer?.shadowRadius = 10
            layer?.shadowOffset = CGSize(width: 0, height: -4)
        }
        dot.isHidden = m.color == nil
        if let color = m.color {
            dot.backgroundColor = color.hue.withAlphaComponent(color == .idle ? 0.55 : 1).cgColor
            dot.shadowColor = color.hue.cgColor
            dot.shadowRadius = 4
            dot.shadowOpacity = color == .blocked ? 0.9 : 0
        }
        CATransaction.commit()

        if old?.color != m.color || old == nil { updatePulse(m.color) }

        titleField.attributedStringValue = title(selected: m.selected)
        subtitleField.stringValue = m.subtitle
        if m.color == .blocked {
            subtitleField.textColor = BeaconColor.blocked.hue.blended(withFraction: 0.3, of: Theme.foreground)
        } else {
            subtitleField.textColor = m.selected || rowWidth != nil ? Theme.secondaryText : Theme.tertiaryText
        }

        hintField.stringValue = m.hint ?? ""
        hintField.isHidden = !m.commandHeld || m.hint == nil
        closeButton.isHidden = !hovering || m.commandHeld
        needsLayout = true
    }

    /// Working and blocked pulse alike (BEACON-08): color says which, motion says it is live.
    private func updatePulse(_ color: BeaconColor?) {
        dot.removeAnimation(forKey: "pulse")
        guard let color, color != .idle, !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion else { return }
        let pulse = CABasicAnimation(keyPath: "opacity")
        pulse.fromValue = 1
        pulse.toValue = 0.45
        pulse.duration = 1.4
        pulse.autoreverses = true
        pulse.repeatCount = .infinity
        pulse.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
        dot.add(pulse, forKey: "pulse")
    }

    /// A row's copy opens under the pointer, so the first it hears of it is its leaving.
    private var hoverOptions: NSTrackingArea.Options {
        let options: NSTrackingArea.Options = [.mouseEnteredAndExited, .activeAlways, .inVisibleRect]
        return rowWidth == nil ? options : options.union(.assumeInside)
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(rect: bounds, options: hoverOptions, owner: self))
    }

    override func mouseEntered(with event: NSEvent) {
        hovering = true
        onHover?(self, true)
    }

    override func mouseExited(with event: NSEvent) {
        hovering = false
        onHover?(self, false)
    }

    /// The row takes its labels' clicks: a label keeps a ⌃-click to itself.
    override func hitTest(_ point: NSPoint) -> NSView? {
        let hit = super.hitTest(point)
        return hit == nil || hit === closeButton ? hit : self
    }

    override func mouseDown(with event: NSEvent) {
        // AppKit leaves a ⌃-click to the view that takes the mouse down.
        if event.modifierFlags.contains(.control) { return rightMouseDown(with: event) }
        onMouseDown?(self, event)
    }
    override func menu(for event: NSEvent) -> NSMenu? { contextMenu?(self) }

    override func willOpenMenu(_ menu: NSMenu, with event: NSEvent) {
        super.willOpenMenu(menu, with: event)
        menuOpen = true
        onContextMenu?(true)
    }

    override func didCloseMenu(_ menu: NSMenu, with event: NSEvent?) {
        super.didCloseMenu(menu, with: event)
        menuOpen = false
        onContextMenu?(false)
    }

    override var mouseDownCanMoveWindow: Bool { false }

    func setHovering(_ value: Bool) { hovering = value }

    @objc private func closeClicked() { onClose?(self) }
}

extension NSTextField {
    /// The width a one-line label needs before it truncates. `intrinsicContentSize` leaves out the
    /// cell's own padding, which a frame set by hand has to hold.
    var widthToShowWhole: CGFloat { cell?.cellSize.width ?? 0 }
    var isCut: Bool { widthToShowWhole > frame.width }
}

/// A borderless symbol button that stays faint until the pointer is on it.
@MainActor
final class HoverButton: NSButton {
    var restingTint = Theme.tertiaryText
    var hoverTint = Theme.foreground
    private var inside = false
    /// On, the button keeps the hover tint: its panel is showing.
    var isOn = false { didSet { contentTintColor = isOn || inside ? hoverTint : restingTint } }

    override init(frame: NSRect) {
        super.init(frame: frame)
        bezelStyle = .regularSquare
        isBordered = false
        contentTintColor = restingTint
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    /// `name` is for VoiceOver: the symbols speak for themselves, so none has a tooltip.
    func symbol(_ symbol: String, size: CGFloat, weight: NSFont.Weight = .regular, name: String) {
        setAccessibilityLabel(name)
        image = NSImage(systemSymbolName: symbol, accessibilityDescription: name)?
            .withSymbolConfiguration(.init(pointSize: size, weight: weight))
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(rect: bounds, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: self))
    }

    override func mouseEntered(with event: NSEvent) {
        inside = true
        contentTintColor = hoverTint
    }

    override func mouseExited(with event: NSEvent) {
        inside = false
        contentTintColor = isOn ? hoverTint : restingTint
    }
    override var mouseDownCanMoveWindow: Bool { false }
}

/// The left gutter while the sidebar is hidden: one tick per tab, gray unless beacon has
/// something to say, so a blocked session shows with the sidebar away. Hovering reveals it.
@MainActor
/// A patch of the window that only watches the pointer: clicks pass through to whatever is
/// under it. Over the top-left corner it brings back the traffic lights the hidden sidebar
/// put away, so the close button is a hover away rather than a slide-in.
final class HoverZone: NSView {
    var onHover: ((Bool) -> Void)?

    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(rect: bounds, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: self))
    }

    override func mouseEntered(with event: NSEvent) { onHover?(true) }
    override func mouseExited(with event: NSEvent) { onHover?(false) }
}

final class RailView: NSView {
    struct Tick: Equatable {
        var color: BeaconColor?
        var selected: Bool
    }

    static let top: CGFloat = 52
    static let tickWidth: CGFloat = 3

    var ticks: [Tick] = [] { didSet { if ticks != oldValue { needsDisplay = true } } }
    var onHover: ((Bool) -> Void)?

    override var isFlipped: Bool { true }
    override var mouseDownCanMoveWindow: Bool { true }

    override func draw(_ dirtyRect: NSRect) {
        var y = Self.top
        let width = Self.tickWidth
        let x = (bounds.width - width) / 2
        for tick in ticks {
            let height: CGFloat = tick.selected ? 24 : 12
            let color: NSColor
            switch tick.color {
            case let beacon? where beacon != .idle:
                color = beacon.hue.withAlphaComponent(tick.selected ? 1 : 0.8)
            default:
                color = NSColor.white.withAlphaComponent(tick.selected ? 0.9 : 0.14)
            }
            color.setFill()
            NSBezierPath(roundedRect: NSRect(x: x, y: y, width: width, height: height), xRadius: 1.5, yRadius: 1.5).fill()
            y += height + 5
            if y > bounds.height - 10 { break }
        }
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(rect: bounds, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: self))
    }

    override func mouseEntered(with event: NSEvent) { onHover?(true) }
    override func mouseExited(with event: NSEvent) { onHover?(false) }
}

/// The row just below the last tab that opens a new one (SIDEBAR-06): a plus in the column where
/// each tab's beacon dot sits, so it reads as the next empty slot. It's out of sight, its room
/// kept, until the pointer is in the sidebar or ⌘ is held, which shows ⌘T as the tabs show their keys.
@MainActor
final class NewTabRow: NSView {
    private let plus = NSImageView()
    private let label = NSTextField(labelWithString: "New tab")
    private let hint = NSTextField(labelWithString: "⌘T")
    private var hovering = false { didSet { if hovering != oldValue { apply() } } }
    var commandHeld = false { didSet { if commandHeld != oldValue { apply() } } }
    /// The pointer is in the sidebar.
    var near = false { didSet { if near != oldValue { apply() } } }
    var onClick: (() -> Void)?

    static var height: CGFloat { (30 * TabCardView.textSize / 13).rounded() }

    override var isFlipped: Bool { true }
    override var mouseDownCanMoveWindow: Bool { false }

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        layer?.cornerRadius = 7
        layer?.cornerCurve = .continuous
        setAccessibilityRole(.button)
        setAccessibilityLabel("New Tab")
        plus.imageScaling = .scaleNone
        for field in [label, hint] {
            field.lineBreakMode = .byTruncatingTail
            field.maximumNumberOfLines = 1
            addSubview(field)
        }
        hint.alignment = .right
        addSubview(plus)
        restyle()
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    /// After `TabCardView.textSize` changes.
    func restyle() {
        let size = TabCardView.textSize
        plus.image = NSImage(systemSymbolName: "plus", accessibilityDescription: nil)?
            .withSymbolConfiguration(.init(pointSize: (size * 0.78).rounded(), weight: .medium))
        label.font = .systemFont(ofSize: size, weight: .regular)
        hint.font = .systemFont(ofSize: (size * 0.85).rounded(), weight: .regular)
        apply()
        needsLayout = true
    }

    private func apply() {
        layer?.backgroundColor = (hovering ? Theme.hoverWash : .clear).cgColor
        alphaValue = near || hovering || commandHeld ? 1 : 0
        plus.contentTintColor = hovering ? Theme.foreground : Theme.secondaryText
        label.textColor = hovering ? Theme.foreground : Theme.secondaryText
        hint.textColor = Theme.secondaryText
        hint.isHidden = !commandHeld
    }

    override func layout() {
        super.layout()
        let lineHeight = (18 * TabCardView.textSize / 13).rounded()
        let y = (bounds.height - lineHeight) / 2
        // The plus centers on the tabs' dot column, 13.5 points in; the label starts with their titles.
        plus.frame = NSRect(x: 13.5 - lineHeight / 2, y: y, width: lineHeight, height: lineHeight)
        label.frame = NSRect(x: 26, y: y, width: max(0, bounds.width - 26 - 50), height: lineHeight)
        let hintHeight = (14 * TabCardView.textSize / 13).rounded()
        hint.frame = NSRect(x: bounds.width - 50, y: (bounds.height - hintHeight) / 2, width: 40, height: hintHeight)
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(rect: bounds, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: self))
    }

    override func mouseEntered(with event: NSEvent) { hovering = true }
    override func mouseExited(with event: NSEvent) { hovering = false }
    override func mouseDown(with event: NSEvent) {}
    override func mouseUp(with event: NSEvent) {
        if bounds.contains(convert(event.locationInWindow, from: nil)) { onClick?() }
    }

    override func accessibilityPerformPress() -> Bool {
        onClick?()
        return true
    }
}
