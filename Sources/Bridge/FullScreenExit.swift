import AppKit

/// The large Exit Full Screen button that drops in at the top of a full-screen window when the
/// pointer reaches the window's top edge (WORKSPACE-07). In full screen the traffic lights come
/// only with macOS's own menu-bar reveal, and Bridge hides them with the sidebar, so a button
/// big enough to hit without aiming is the way out.
final class FullScreenExitButton: NSView {
    static let height: CGFloat = 44
    private static let paddingX: CGFloat = 20
    private static let iconGap: CGFloat = 10

    private let icon = NSImageView()
    private let label = NSTextField(labelWithString: "Exit Full Screen")
    private var hovering = false { didSet { updateColors() } }
    private var pressed = false { didSet { updateColors() } }

    var onClick: (() -> Void)?
    var onHover: ((Bool) -> Void)?

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        layer?.cornerRadius = Self.height / 2
        layer?.cornerCurve = .continuous
        layer?.borderWidth = 1
        layer?.borderColor = Theme.hairline.cgColor
        layer?.shadowColor = NSColor.black.cgColor
        layer?.shadowOpacity = 0.45
        layer?.shadowRadius = 16
        layer?.shadowOffset = CGSize(width: 0, height: -4)

        let symbol = NSImage(systemSymbolName: "arrow.down.right.and.arrow.up.left", accessibilityDescription: nil)
        icon.image = symbol?.withSymbolConfiguration(.init(pointSize: 15, weight: .semibold))
        icon.contentTintColor = Theme.foreground
        addSubview(icon)

        label.font = .systemFont(ofSize: 15, weight: .semibold)
        label.textColor = Theme.foreground
        addSubview(label)

        setAccessibilityRole(.button)
        setAccessibilityLabel("Exit Full Screen")
        updateColors()
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    /// The width that holds the icon and the label.
    var fittingWidth: CGFloat {
        let iconWidth = icon.image?.size.width ?? 0
        return (Self.paddingX * 2 + iconWidth + Self.iconGap + labelWidth).rounded(.up)
    }

    /// The label's width, with room for the text field's own inset, which clips the last letter
    /// at exactly its intrinsic width.
    private var labelWidth: CGFloat { label.intrinsicContentSize.width + 4 }

    override func layout() {
        super.layout()
        let iconSize = icon.image?.size ?? .zero
        icon.frame = NSRect(x: Self.paddingX, y: ((bounds.height - iconSize.height) / 2).rounded(),
                            width: iconSize.width, height: iconSize.height)
        let labelSize = label.intrinsicContentSize
        label.frame = NSRect(x: icon.frame.maxX + Self.iconGap, y: ((bounds.height - labelSize.height) / 2).rounded(),
                             width: labelWidth, height: labelSize.height)
    }

    private func updateColors() {
        let base = Theme.currentLine
        let fill = pressed ? base.blended(withFraction: 0.25, of: .black) : hovering ? base.blended(withFraction: 0.12, of: .white) : base
        layer?.backgroundColor = (fill ?? base).withAlphaComponent(0.97).cgColor
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(rect: bounds, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: self))
    }

    override func mouseEntered(with event: NSEvent) { hovering = true; onHover?(true) }
    override func mouseExited(with event: NSEvent) { hovering = false; pressed = false; onHover?(false) }
    override func mouseDown(with event: NSEvent) { pressed = true }
    override func mouseUp(with event: NSEvent) {
        let inside = bounds.contains(convert(event.locationInWindow, from: nil))
        pressed = false
        if inside { onClick?() }
    }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func resetCursorRects() { addCursorRect(bounds, cursor: .pointingHand) }
}
