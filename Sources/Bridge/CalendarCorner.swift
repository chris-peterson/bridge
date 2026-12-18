import AppKit

/// The calendar's button, over the terminal's top right corner (CALENDAR-11). It stays out of
/// sight until the pointer comes into that corner or a meeting is starting; pressed, it pins the
/// calendar open beside the terminal, and it stays away while the calendar shows.
@MainActor
final class CalendarCornerButton: NSView {
    static let size: CGFloat = 30

    private let button = HoverButton()
    var onClick: (() -> Void)?

    /// A dot while a meeting's Join window is open and unseen (CALENDAR-09).
    var marked = false {
        didSet {
            button.marked = marked
            button.toolTip = marked ? "Calendar (⌘J): a meeting is starting" : "Calendar (⌘J)"
        }
    }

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

        button.toolTip = "Calendar (⌘J)"
        button.symbol("calendar", size: 13)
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
    static let height: CGFloat = 22
    private static let font = NSFont.systemFont(ofSize: 11.5, weight: .medium)
    private static let symbolWidth: CGFloat = 14
    private let label = NSTextField(labelWithString: "")
    private let icon = NSImageView()

    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    init(_ text: String, symbol: String? = nil) {
        super.init(frame: .zero)
        wantsLayer = true
        layer?.backgroundColor = Theme.currentLine.withAlphaComponent(0.97).cgColor
        layer?.cornerRadius = 6
        layer?.cornerCurve = .continuous
        layer?.borderWidth = 1
        layer?.borderColor = Theme.hairline.cgColor
        label.stringValue = text
        label.font = Self.font
        label.textColor = Theme.secondaryText
        label.alignment = .center
        addSubview(label)
        if let symbol {
            icon.image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)?
                .withSymbolConfiguration(.init(pointSize: 11, weight: .medium))
            icon.contentTintColor = Theme.secondaryText
            addSubview(icon)
        }
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    private var iconWidth: CGFloat { icon.image == nil ? 0 : Self.symbolWidth + 3 }

    var idealWidth: CGFloat {
        ceil(NSAttributedString(string: label.stringValue, attributes: [.font: Self.font]).size().width) + 16 + iconWidth
    }

    override func layout() {
        super.layout()
        let height = label.intrinsicContentSize.height
        icon.frame = NSRect(x: 8, y: (bounds.height - Self.symbolWidth) / 2, width: Self.symbolWidth, height: Self.symbolWidth)
        label.frame = NSRect(x: iconWidth, y: ((bounds.height - height) / 2).rounded(), width: bounds.width - iconWidth, height: height)
    }
}
