import AppKit

/// Settings (⌘,) as a card over the terminal, like search, rather than a side panel page
/// (SETTINGS-04): the terminal stays in view around it, so a new font or size shows as it's
/// chosen, and Escape or ⌘, puts it away. It holds the same page the side panel draws, filter
/// first.
@MainActor
final class SettingsCard: NSView {
    static let width: CGFloat = 560
    /// Tall enough for every setting and the note beneath them without scrolling.
    static let maxHeight: CGFloat = 780

    let page = SidePanel(frame: .zero)
    private let clip = NSView()

    override var isFlipped: Bool { true }
    override var mouseDownCanMoveWindow: Bool { false }

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        layer?.shadowColor = NSColor.black.cgColor
        layer?.shadowOpacity = 0.5
        layer?.shadowRadius = 24
        layer?.shadowOffset = CGSize(width: 0, height: -8)
        clip.wantsLayer = true
        clip.layer?.cornerRadius = 12
        clip.layer?.cornerCurve = .continuous
        clip.layer?.masksToBounds = true
        clip.layer?.borderWidth = 1
        clip.layer?.borderColor = NSColor.white.withAlphaComponent(0.1).cgColor
        addSubview(clip)
        clip.addSubview(page)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override func layout() {
        super.layout()
        clip.frame = bounds
        page.frame = clip.bounds
    }

    /// Where the card sits over the terminal card: centered, as high as search sits.
    static func frame(over card: NSRect) -> NSRect {
        let width = min(Self.width, card.width - 40)
        let height = min(Self.maxHeight, card.height - 80)
        return NSRect(x: (card.midX - width / 2).rounded(), y: card.maxY - 40 - height, width: width, height: height)
    }
}
