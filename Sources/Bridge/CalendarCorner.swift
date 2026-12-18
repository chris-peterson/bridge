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
