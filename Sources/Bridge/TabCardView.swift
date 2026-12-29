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
/// stands out by brightness: a wash, a bar down its left edge, and a heavier title. The shortcut
/// shows only while ⌘ is held.
@MainActor
final class TabCardView: NSView {
    /// The tab title's size in points: the interface's text size (SETTINGS-09), which follows the
    /// terminal's font and ⌘= and ⌘-; every row's text, spacing, and height scale with it.
    static var textSize: CGFloat = 15
    private static var scale: CGFloat { textSize / 13 }
    static var height: CGFloat { (46 * scale).rounded() }

    let tabID: String
    var model = CardModel() { didSet { if model != oldValue { apply(old: oldValue) } } }

    var onMouseDown: ((TabCardView, NSEvent) -> Void)?
    var onClose: ((TabCardView) -> Void)?
    /// The tab's context menu (TAB-17), and whether it's up.
    var contextMenu: ((TabCardView) -> NSMenu?)?
    var onContextMenu: ((Bool) -> Void)?

    private let dot = CALayer()
    /// The selected row's, as wide as the hidden sidebar's ticks (`RailView`), which it matches.
    private let bar = CALayer()
    private let titleField = NSTextField(labelWithString: "")
    private let subtitleField = NSTextField(labelWithString: "")
    private let hintField = NSTextField(labelWithString: "")
    private let closeButton = HoverButton()
    private var hovering = false { didSet { if hovering != oldValue { apply(old: nil) } } }
    /// Keeps the row washed while its menu is up and the pointer is on the menu.
    private var menuOpen = false { didSet { if menuOpen != oldValue { apply(old: nil) } } }

    override var isFlipped: Bool { true }

    init(tabID: String) {
        self.tabID = tabID
        super.init(frame: NSRect(x: 0, y: 0, width: 220, height: Self.height))
        wantsLayer = true
        layer?.cornerRadius = 7
        layer?.cornerCurve = .continuous

        dot.bounds = CGRect(x: 0, y: 0, width: 7, height: 7)
        dot.cornerRadius = 3.5
        dot.shadowOffset = .zero
        layer?.addSublayer(dot)
        bar.backgroundColor = Theme.foreground.cgColor
        bar.cornerRadius = RailView.tickWidth / 2
        layer?.addSublayer(bar)

        for field in [titleField, subtitleField, hintField] {
            field.lineBreakMode = .byTruncatingTail
            field.maximumNumberOfLines = 1
            field.cell?.truncatesLastVisibleLine = true
            addSubview(field)
        }
        hintField.textColor = Theme.secondaryText
        hintField.alignment = .right

        closeButton.symbol("xmark", size: 8.5, weight: .semibold)
        closeButton.target = self
        closeButton.action = #selector(closeClicked)
        closeButton.toolTip = "Close Tab (⌘W)"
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
        let textX: CGFloat = 26
        let trailing: CGFloat = 34
        let titleHeight = (18 * k).rounded()
        dot.position = CGPoint(x: 13.5, y: line1Y + titleHeight / 2)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        bar.frame = CGRect(x: 3, y: (9 * k).rounded(), width: RailView.tickWidth, height: bounds.height - (9 * k).rounded() * 2)
        CATransaction.commit()
        titleField.frame = NSRect(x: textX, y: line1Y, width: width - textX - trailing, height: titleHeight)
        subtitleField.frame = NSRect(x: textX, y: (25 * k).rounded(), width: width - textX - 12, height: (16 * k).rounded())
        subtitleField.isHidden = !hasSubtitle
        hintField.frame = NSRect(x: width - 50, y: line1Y + (titleHeight - 14 * k) / 2, width: 40, height: (14 * k).rounded())
        closeButton.frame = NSRect(x: width - 26, y: line1Y + (titleHeight - 16) / 2, width: 16, height: 16)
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
        layer?.backgroundColor = (m.selected ? Theme.selectedWash : hovering || menuOpen ? Theme.hoverWash : .clear).cgColor

        bar.isHidden = !m.selected
        dot.isHidden = m.color == nil
        if let color = m.color {
            dot.backgroundColor = color.hue.withAlphaComponent(color == .idle ? 0.55 : 1).cgColor
            dot.shadowColor = color.hue.cgColor
            dot.shadowRadius = 4
            dot.shadowOpacity = color == .blocked ? 0.9 : 0
        }
        CATransaction.commit()

        if old?.color != m.color || old == nil { updatePulse(m.color) }

        let title = NSMutableAttributedString()
        if !m.lead.isEmpty {
            title.append(NSAttributedString(string: m.lead + " ", attributes: [.font: NSFont.systemFont(ofSize: 11.5 * k)]))
        }
        title.append(NSAttributedString(string: m.title, attributes: [
            .font: NSFont.systemFont(ofSize: Self.textSize, weight: m.selected ? .semibold : .regular),
            .foregroundColor: m.selected ? Theme.foreground : Theme.secondaryText,
        ]))
        if m.extraSessions > 0 {
            title.append(NSAttributedString(string: "  +\(m.extraSessions)", attributes: [
                .font: NSFont.systemFont(ofSize: 11 * k),
                .foregroundColor: Theme.tertiaryText,
            ]))
        }
        titleField.attributedStringValue = title
        subtitleField.stringValue = m.subtitle
        if m.color == .blocked {
            subtitleField.textColor = BeaconColor.blocked.hue.blended(withFraction: 0.3, of: Theme.foreground)
        } else {
            subtitleField.textColor = m.selected ? Theme.secondaryText : Theme.tertiaryText
        }

        hintField.stringValue = m.hint ?? ""
        hintField.isHidden = !m.commandHeld || m.hint == nil
        closeButton.isHidden = !hovering || m.commandHeld
        needsLayout = true
        toolTip = [m.lead.isEmpty ? m.title : "\(m.lead) \(m.title)", m.subtitle].filter { !$0.isEmpty }.joined(separator: "\n")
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

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(rect: bounds, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: self))
    }

    override func mouseEntered(with event: NSEvent) { hovering = true }
    override func mouseExited(with event: NSEvent) { hovering = false }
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

/// A borderless symbol button that stays faint until the pointer is on it.
@MainActor
final class HoverButton: NSButton {
    var restingTint = Theme.tertiaryText
    var hoverTint = Theme.foreground
    private var inside = false
    /// On, the button keeps the hover tint: its panel is showing.
    var isOn = false { didSet { contentTintColor = isOn || inside ? hoverTint : restingTint } }
    /// A dot at the top right, for a page with something waiting (CALENDAR-09).
    var marked = false {
        didSet {
            guard marked != oldValue else { return }
            wantsLayer = true
            if marked {
                let dot = CALayer()
                dot.backgroundColor = NSColor(srgbRed: 0.31, green: 0.545, blue: 1, alpha: 1).cgColor
                dot.cornerRadius = 3
                layer?.addSublayer(dot)
                markLayer = dot
                needsLayout = true
            } else {
                markLayer?.removeFromSuperlayer()
                markLayer = nil
            }
        }
    }
    private var markLayer: CALayer?

    override func layout() {
        super.layout()
        markLayer?.frame = NSRect(x: bounds.maxX - 7, y: isFlipped ? 1 : bounds.maxY - 7, width: 6, height: 6)
    }

    override init(frame: NSRect) {
        super.init(frame: frame)
        bezelStyle = .regularSquare
        isBordered = false
        contentTintColor = restingTint
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    func symbol(_ name: String, size: CGFloat, weight: NSFont.Weight = .regular) {
        image = NSImage(systemSymbolName: name, accessibilityDescription: toolTip)?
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
/// each tab's beacon dot sits, so it reads as the next empty slot. Hovering washes it like a tab
/// and names it; holding ⌘ shows ⌘T, as the tabs show their own keys.
@MainActor
final class NewTabRow: NSView {
    private let plus = NSImageView()
    private let label = NSTextField(labelWithString: "New tab")
    private let hint = NSTextField(labelWithString: "⌘T")
    private var hovering = false { didSet { if hovering != oldValue { apply() } } }
    var commandHeld = false { didSet { if commandHeld != oldValue { apply() } } }
    var onClick: (() -> Void)?

    static var height: CGFloat { (30 * TabCardView.textSize / 13).rounded() }

    override var isFlipped: Bool { true }
    override var mouseDownCanMoveWindow: Bool { false }

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        layer?.cornerRadius = 7
        layer?.cornerCurve = .continuous
        toolTip = "New Tab (⌘T)"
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
        plus.contentTintColor = hovering ? Theme.foreground : Theme.tertiaryText
        label.textColor = Theme.secondaryText
        label.isHidden = !hovering || commandHeld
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
