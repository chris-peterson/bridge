import AppKit

/// A line zellij draws between panes, as one piece moves (TAB-21): every pane that touches it on
/// either side gives or takes room together.
struct PaneDivider: Equatable {
    enum Axis: CaseIterable {
        /// A column of cells, dragged left and right.
        case column
        /// A row of cells, dragged up and down.
        case row
    }

    let axis: Axis
    /// The panes left of it or above it, and those right of it or below it, as zellij names them.
    let before, after: [String]
    /// The column or row it takes up.
    let position: Int
    /// Where it runs, in cells the other way.
    let span: Range<Int>
    /// A cell along it that no other divider meets, since zellij moves both from a crossing.
    let anchor: Int
    /// The position that gives the panes nearest it on either side the same room.
    let middle: Int

    /// Whether `other` is this divider, wherever it has moved to.
    func isSame(as other: PaneDivider) -> Bool {
        axis == other.axis && before == other.before && after == other.after
    }

    // zellij resizes by a drag that starts on the divider's own cell, so moving one is what a
    // terminal would report of that drag.

    var press: String { report(0, at: position, "M") }
    func drag(to position: Int) -> String { report(32, at: position, "M") }
    func release(at position: Int) -> String { report(0, at: position, "m") }

    private func report(_ button: Int, at position: Int, _ end: String) -> String {
        let (column, row) = axis == .column ? (position, anchor) : (anchor, position)
        return "\u{1b}[<\(button);\(column + 1);\(row + 1)\(end)"
    }
}

extension PaneLayout.Pane {
    /// The cells it takes up across dividers of `axis`, and along them.
    fileprivate func across(_ axis: PaneDivider.Axis) -> Range<Int> { axis == .column ? x..<x + columns : y..<y + rows }
    fileprivate func along(_ axis: PaneDivider.Axis) -> Range<Int> { axis == .column ? y..<y + rows : x..<x + columns }
}

extension PaneLayout {
    /// The dividers in view; none while a floating pane covers them.
    var dividers: [PaneDivider] {
        guard !panes.contains(where: \.isFloating) else { return [] }
        return PaneDivider.Axis.allCases.flatMap(dividers(along:))
    }

    private func dividers(along axis: PaneDivider.Axis) -> [PaneDivider] {
        var pieces: [(before: Set<String>, after: Set<String>)] = []
        for one in panes {
            for other in panes where other.across(axis).lowerBound == one.across(axis).upperBound + 1 && other.along(axis).overlaps(one.along(axis)) {
                // A pane that borders two others moves with both.
                let joined = pieces.filter { $0.before.contains(one.id) || $0.after.contains(other.id) }
                pieces.removeAll { $0.before.contains(one.id) || $0.after.contains(other.id) }
                pieces.append(joined.reduce((before: [one.id], after: [other.id])) { ($0.before.union($1.before), $0.after.union($1.after)) })
            }
        }
        return pieces.compactMap { piece in
            let before = panes.filter { piece.before.contains($0.id) }, after = panes.filter { piece.after.contains($0.id) }
            let along = (before + after).map { $0.along(axis) }
            guard let position = before.first?.across(axis).upperBound, let first = before.first,
                  let facing = after.first(where: { $0.along(axis).overlaps(first.along(axis)) }),
                  let start = along.map(\.lowerBound).min(), let end = along.map(\.upperBound).max(),
                  let low = before.map({ $0.across(axis).lowerBound }).max(), let high = after.map({ $0.across(axis).upperBound }).min() else { return nil }
            let shared = first.along(axis).clamped(to: facing.along(axis))
            return PaneDivider(
                axis: axis,
                before: before.map(\.id),
                after: after.map(\.id),
                position: position,
                span: start..<end,
                anchor: (shared.lowerBound + shared.upperBound) / 2,
                middle: low + (high - low - 1) / 2
            )
        }
    }
}

/// Over a divider in the terminal: shows that it moves and which part of it does, and moves it.
/// It lies inside the terminal view, which leaves the pointer to the views it holds.
final class PaneDividerView: NSView {
    /// Wide enough to land on with a small font.
    private static let minimumThickness: CGFloat = 9
    private static let barThickness: CGFloat = 3

    private(set) var divider: PaneDivider
    private var cell = CGSize.zero
    private let bar = CALayer()
    /// What the terminal would send zellij.
    var send: (String) -> Void = { _ in }
    /// It was moved, and it was let go.
    var onMove: () -> Void = {}
    var onEnd: () -> Void = {}

    private var isPointedAt = false { didSet { if isPointedAt != oldValue { light() } } }
    /// A drag under way: where the pointer took hold, where the divider was, and where it was last
    /// sent, nil until the pointer has gone a whole cell.
    private var hold: (point: NSPoint, position: Int, sent: Int?)? { didSet { if (hold == nil) != (oldValue == nil) { light() } } }

    init(_ divider: PaneDivider) {
        self.divider = divider
        super.init(frame: .zero)
        wantsLayer = true
        bar.backgroundColor = Theme.secondaryText.cgColor
        bar.cornerRadius = Self.barThickness / 2
        bar.opacity = 0
        layer?.addSublayer(bar)
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.activeInKeyWindow, .mouseEnteredAndExited, .mouseMoved, .cursorUpdate, .inVisibleRect], owner: self))
        setAccessibilityElement(true)
        setAccessibilityRole(.splitter)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    /// Puts it over `divider`, in a terminal `height` tall whose cells are `cell` large.
    func place(_ divider: PaneDivider, cell: CGSize, height: CGFloat) {
        self.divider = divider
        self.cell = cell
        let start = CGFloat(divider.span.lowerBound), length = CGFloat(divider.span.count), position = CGFloat(divider.position) + 0.5
        if divider.axis == .column {
            let thickness = max(Self.minimumThickness, cell.width)
            frame = NSRect(x: position * cell.width - thickness / 2, y: height - (start + length) * cell.height, width: thickness, height: length * cell.height)
        } else {
            let thickness = max(Self.minimumThickness, cell.height)
            frame = NSRect(x: start * cell.width, y: height - position * cell.height - thickness / 2, width: length * cell.width, height: thickness)
        }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        bar.frame = divider.axis == .column
            ? bounds.insetBy(dx: (bounds.width - Self.barThickness) / 2, dy: 2)
            : bounds.insetBy(dx: 2, dy: (bounds.height - Self.barThickness) / 2)
        CATransaction.commit()
        // It can move out from under a pointer that stays put, which macOS says nothing of.
        if isPointedAt, hold == nil, let window { isPointedAt = isOnTop(at: window.mouseLocationOutsideOfEventStream) }
    }

    /// Shows the bar, once the pointer has rested a moment: one only crossing over sees nothing.
    private func light() {
        let opacity: Float = isPointedAt || hold != nil ? 1 : 0
        guard bar.opacity != opacity else { return }
        let fade = CABasicAnimation(keyPath: "opacity")
        fade.fromValue = bar.presentation()?.opacity ?? bar.opacity
        fade.duration = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion ? 0 : 0.12
        if opacity == 1, hold == nil {
            fade.beginTime = bar.convertTime(CACurrentMediaTime(), from: nil) + 0.12
            fade.fillMode = .backwards
        }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        bar.opacity = opacity
        CATransaction.commit()
        bar.add(fade, forKey: "light")
    }

    // MARK: Pointer

    override var mouseDownCanMoveWindow: Bool { false }

    /// The sidebar, search, or settings can lie over it, and macOS tells it of the pointer anyway.
    private func isOnTop(at point: NSPoint) -> Bool { window?.contentView?.superview?.hitTest(point) === self }

    private func follow(_ event: NSEvent) {
        isPointedAt = isOnTop(at: event.locationInWindow)
        if isPointedAt || hold != nil { cursor.set() }
    }

    private var cursor: NSCursor { divider.axis == .column ? .resizeLeftRight : .resizeUpDown }

    override func mouseEntered(with event: NSEvent) { follow(event) }
    override func mouseMoved(with event: NSEvent) { follow(event) }
    override func cursorUpdate(with event: NSEvent) { follow(event) }
    override func mouseExited(with event: NSEvent) { isPointedAt = false }

    override func mouseDown(with event: NSEvent) {
        if event.clickCount == 2 {
            guard divider.middle != divider.position else { return }
            send(divider.press + divider.drag(to: divider.middle) + divider.release(at: divider.middle))
            return onEnd()
        }
        hold = (event.locationInWindow, divider.position, nil)
    }

    override func mouseDragged(with event: NSEvent) {
        guard let hold, cell.width > 0, cell.height > 0 else { return }
        cursor.set()
        let moved = divider.axis == .column
            ? (event.locationInWindow.x - hold.point.x) / cell.width
            : (hold.point.y - event.locationInWindow.y) / cell.height
        let position = max(0, hold.position + Int(moved.rounded()))
        guard position != hold.sent ?? hold.position else { return }
        // Held back until now, so a click alone reaches nothing.
        if hold.sent == nil { send(divider.press) }
        send(divider.drag(to: position))
        self.hold?.sent = position
        onMove()
    }

    override func mouseUp(with event: NSEvent) {
        letGo()
        follow(event)
    }

    /// Its panes can close under a drag, which zellij would otherwise wait to see end.
    override func viewWillMove(toSuperview superview: NSView?) {
        super.viewWillMove(toSuperview: superview)
        if superview == nil { letGo() }
    }

    private func letGo() {
        guard let sent = hold?.sent else { return hold = nil }
        hold = nil
        send(divider.release(at: sent))
        onEnd()
    }
}
