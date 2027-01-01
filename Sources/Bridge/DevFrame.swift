import AppKit

/// Bridge Dev's mark on every window (BUILD-05): a border in Dev's color around the window, a
/// striped band along the terminal card's top edge, and a DEV label on it, so a Dev window is
/// never taken for the Bridge you work in. The release build never adds it. It draws over
/// everything and passes every click through.
@MainActor
final class DevFrame: NSView {
    static let border: CGFloat = 3
    static let labelHeight: CGFloat = 14

    /// The terminal card's frame, which the band and the label sit on.
    var cardFrame: NSRect = .zero { didSet { if cardFrame != oldValue { needsDisplay = true } } }

    override var isFlipped: Bool { false }
    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override func draw(_ dirtyRect: NSRect) {
        // The window's own rounded edge, traced.
        let edge = NSBezierPath(roundedRect: bounds.insetBy(dx: Self.border / 2, dy: Self.border / 2), xRadius: 10, yRadius: 10)
        edge.lineWidth = Self.border
        Theme.dev.setStroke()
        edge.stroke()

        // Hazard stripes in the gutter above the card, or along the top of the strip there.
        let bottom = max(cardFrame.maxY, bounds.maxY - WorkspaceWindowController.gutter)
        let band = NSRect(x: cardFrame.minX, y: bottom, width: cardFrame.width, height: bounds.maxY - bottom - Self.border)
        guard band.width > 0, band.height > 0 else { return }
        NSGraphicsContext.saveGraphicsState()
        NSBezierPath(rect: band).addClip()
        Theme.dev.withAlphaComponent(0.8).setFill()
        let step: CGFloat = 12
        var x = band.minX - band.height
        while x < band.maxX {
            let stripe = NSBezierPath()
            stripe.move(to: NSPoint(x: x, y: band.minY))
            stripe.line(to: NSPoint(x: x + step / 2, y: band.minY))
            stripe.line(to: NSPoint(x: x + step / 2 + band.height, y: band.maxY))
            stripe.line(to: NSPoint(x: x + band.height, y: band.maxY))
            stripe.close()
            stripe.fill()
            x += step
        }
        NSGraphicsContext.restoreGraphicsState()

        // DEV, centered on the band.
        let label = NSAttributedString(string: "DEV", attributes: [
            .font: NSFont.systemFont(ofSize: 9.5, weight: .heavy),
            .foregroundColor: Theme.devInk,
            .kern: 1.6,
        ])
        let size = label.size()
        let pill = NSRect(x: (cardFrame.midX - size.width / 2 - 9).rounded(), y: bounds.maxY - Self.border - Self.labelHeight,
                          width: size.width + 18, height: Self.labelHeight)
        Theme.dev.setFill()
        NSBezierPath(roundedRect: pill, xRadius: Self.labelHeight / 2, yRadius: Self.labelHeight / 2).fill()
        label.draw(at: NSPoint(x: pill.midX - size.width / 2 + 0.8, y: pill.midY - size.height / 2))
    }
}
