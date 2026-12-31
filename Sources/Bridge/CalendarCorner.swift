import AppKit

/// The calendar's button, over the terminal's top right corner (CALENDAR-11). It stays out of
/// sight until the pointer comes into that corner or a meeting is starting; pressed, it pins the
/// calendar open beside the terminal, and it stays away while the calendar shows.
@MainActor
final class CalendarCornerButton: NSView {
    static var height: CGFloat { (30 * TabCardView.scale).rounded() }

    private let button = HoverButton()
    var onClick: (() -> Void)?

    /// How soon a meeting starts, or how far in it is, while its link hasn't been seen
    /// (CALENDAR-09); amber once joining would be late.
    var countdown: JoinWindow.Countdown? {
        didSet {
            guard countdown != oldValue else { return }
            restyle()
            button.isOn = countdown != nil
        }
    }

    /// After `TabCardView.textSize` changes too.
    func restyle() {
        let k = TabCardView.scale
        button.symbol("calendar", size: 13 * k, name: countdown.map { "Calendar: a meeting, \($0.text)" } ?? "Calendar")
        button.imagePosition = countdown == nil ? .imageOnly : .imageLeading
        button.attributedTitle = NSAttributedString(string: countdown.map { " " + $0.text } ?? "", attributes: [
            .font: NSFont.monospacedDigitSystemFont(ofSize: 12 * k, weight: .semibold),
            .foregroundColor: countdown?.late == true ? Theme.late : Theme.foreground,
        ])
    }

    var idealWidth: CGFloat { countdown == nil ? Self.height : ceil(button.intrinsicContentSize.width + 16 * TabCardView.scale) }

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        layer?.cornerRadius = 8
        layer?.cornerCurve = .continuous
        layer?.borderWidth = 1
        layer?.borderColor = Theme.hairline.cgColor
        layer?.shadowColor = NSColor.black.cgColor
        layer?.shadowOpacity = 0.35
        layer?.shadowRadius = 10
        layer?.shadowOffset = CGSize(width: 0, height: -3)

        restyle()
        button.imageHugsTitle = true
        button.target = self
        button.action = #selector(clicked)
        addSubview(button)
        setAccessibilityElement(false)
        layer?.backgroundColor = Theme.currentLine.withAlphaComponent(0.97).cgColor
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override func layout() {
        super.layout()
        button.frame = bounds
    }

    @objc private func clicked() { onClick?() }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override var mouseDownCanMoveWindow: Bool { false }
}

/// A control's key over the terminal while ⌘ is held (UX-01): beside the calendar button
/// (CALENDAR-11), or, with the pin's symbol, in the corner a hidden sidebar comes in from
/// (SIDEBAR-10). A pill like the calendar button, since it sits over the terminal's text.
@MainActor
final class KeyHintPill: NSView {
    static var height: CGFloat { (22 * TabCardView.scale).rounded() }
    private static var symbolWidth: CGFloat { (14 * TabCardView.scale).rounded() }
    private static var padding: CGFloat { 8 * TabCardView.scale }
    private let label = NSTextField(labelWithString: "")
    private let icon = NSImageView()
    private let symbol: String?

    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    init(_ text: String, symbol: String? = nil) {
        self.symbol = symbol
        super.init(frame: .zero)
        wantsLayer = true
        layer?.backgroundColor = Theme.currentLine.withAlphaComponent(0.97).cgColor
        layer?.cornerRadius = 6
        layer?.cornerCurve = .continuous
        layer?.borderWidth = 1
        layer?.borderColor = Theme.hairline.cgColor
        label.stringValue = text
        label.textColor = Theme.secondaryText
        label.alignment = .center
        addSubview(label)
        if symbol != nil {
            icon.contentTintColor = Theme.secondaryText
            addSubview(icon)
        }
        restyle()
    }

    /// After `TabCardView.textSize` changes too.
    func restyle() {
        let k = TabCardView.scale
        label.font = .systemFont(ofSize: 11.5 * k, weight: .medium)
        icon.image = symbol.flatMap { NSImage(systemSymbolName: $0, accessibilityDescription: nil) }?
            .withSymbolConfiguration(.init(pointSize: 11 * k, weight: .medium))
        needsLayout = true
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    private var iconWidth: CGFloat { icon.image == nil ? 0 : Self.symbolWidth + 3 }

    var idealWidth: CGFloat {
        ceil(label.widthToShowWhole + Self.padding * 2 + iconWidth)
    }

    override func layout() {
        super.layout()
        let height = label.intrinsicContentSize.height
        icon.frame = NSRect(x: Self.padding, y: (bounds.height - Self.symbolWidth) / 2, width: Self.symbolWidth, height: Self.symbolWidth)
        label.frame = NSRect(x: iconWidth, y: ((bounds.height - height) / 2).rounded(), width: bounds.width - iconWidth, height: height)
    }
}
