import AppKit
import SwiftTerm

/// One tab Exposé shows: what search knows of it, and the terminal it runs in.
struct ExposeEntry {
    let candidate: TabSearchCandidate
    weak var terminal: BridgeTerminalView?
}

/// Exposé (⌘`): every tab of every open workspace at once, each a live picture of its
/// terminal with its panes, grouped by workspace, the front one first (EXPOSE-01). It covers
/// the window. The keyboard lands in a filter at the top (EXPOSE-03); the arrows move the
/// highlight across the grid, Return or a click goes to the tab, and Escape, ⌘`, or a click
/// outside the thumbnails hands the keyboard back to the terminal (EXPOSE-04).
@MainActor
final class ExposeView: NSView, NSTextFieldDelegate {
    static let fieldWidth: CGFloat = 420
    static let fieldHeight: CGFloat = 36
    static let top: CGFloat = 24
    /// `present` sets the shape and the most a thumbnail can take, the terminal's own size.
    static let metrics = ExposeLayout.Metrics(aspect: 16 / 10, caption: 40, header: 30, gap: 24, maxWidth: 800, minWidth: 200)
    /// How often the thumbnails take a new picture of their terminals while Exposé shows.
    static let refresh: TimeInterval = 0.5

    let field = NSTextField()
    private let fieldBox = NSView()
    private let scroll = NSScrollView()
    private let content = FlippedView()
    private let empty = NSTextField(labelWithString: "")
    private var headers: [NSTextField] = []
    private var tiles: [ExposeTile] = []
    private var entries: [ExposeEntry] = []
    private var events: [BridgeEvent] = []
    private var order: [String] = []
    /// The tabs as shown, by workspace, and every one of them in that order.
    private var sections: [[TabSearchResult]] = []
    private var shown: [TabSearchResult] { sections.flatMap { $0 } }
    private var fit = ExposeLayout.Fit(columns: 1, width: 200)
    private var highlighted = 0
    /// The tile under the pointer, highlighted or not. Only the pointer crossing onto another tile
    /// takes the highlight, so where it was left when Exposé opened, or when the tiles moved
    /// beneath it, changes nothing (EXPOSE-04).
    private var hovered: Int?
    /// The pointer's place in this view.
    lazy var pointer: () -> NSPoint? = { [unowned self] in
        window.map { self.convert($0.mouseLocationOutsideOfEventStream, from: nil) }
    }
    /// The tab to highlight while nothing is typed: the one the window shows.
    private var preferred: (workspaceID: String, index: Int)?
    private var timer: Timer?
    private var metrics = ExposeView.metrics

    var onChoose: ((TabSearchResult) -> Void)?
    var onDismiss: (() -> Void)?

    override var isFlipped: Bool { true }
    override var mouseDownCanMoveWindow: Bool { false }

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        layer?.backgroundColor = Theme.chrome.cgColor

        fieldBox.wantsLayer = true
        fieldBox.layer?.backgroundColor = NSColor.white.withAlphaComponent(0.06).cgColor
        fieldBox.layer?.cornerRadius = Self.fieldHeight / 2
        fieldBox.layer?.cornerCurve = .continuous
        fieldBox.layer?.borderWidth = 1
        fieldBox.layer?.borderColor = NSColor.white.withAlphaComponent(0.1).cgColor
        addSubview(fieldBox)

        field.isBordered = false
        field.isBezeled = false
        field.drawsBackground = false
        field.focusRingType = .none
        field.font = .systemFont(ofSize: 14)
        field.textColor = Theme.foreground
        field.placeholderAttributedString = NSAttributedString(
            string: "Filter tabs",
            attributes: [.foregroundColor: Theme.tertiaryText, .font: NSFont.systemFont(ofSize: 14)]
        )
        field.cell?.usesSingleLineMode = true
        field.cell?.lineBreakMode = .byTruncatingTail
        field.delegate = self
        fieldBox.addSubview(field)

        scroll.drawsBackground = false
        scroll.hasVerticalScroller = true
        scroll.autohidesScrollers = true
        scroll.scrollerStyle = .overlay
        scroll.documentView = content
        addSubview(scroll)

        empty.font = .systemFont(ofSize: 13)
        empty.textColor = Theme.tertiaryText
        empty.alignment = .center
        empty.isHidden = true
        addSubview(empty)

        addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseMoved, .mouseEnteredAndExited, .activeInKeyWindow, .inVisibleRect], owner: self))
        // Scrolling moves tiles beneath a still pointer, and the pointer moves unseen while
        // another window has the keyboard; neither is a hover.
        scroll.contentView.postsBoundsChangedNotifications = true
        NotificationCenter.default.addObserver(self, selector: #selector(settlePointer), name: NSView.boundsDidChangeNotification, object: scroll.contentView)
        NotificationCenter.default.addObserver(self, selector: #selector(settlePointer), name: NSWindow.didBecomeKeyNotification, object: nil)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    /// Shows `entries`, the front workspace's first, highlighting the tab at `current`, with
    /// `events` to filter by as search does (SEARCH-02); `terminal` is the front terminal's size.
    func present(entries: [ExposeEntry], events: [BridgeEvent], current: (workspaceID: String, index: Int)?, terminal: CGSize) {
        self.entries = entries
        self.events = events
        metrics = Self.metrics
        if terminal.width > 0, terminal.height > 0 {
            metrics.aspect = terminal.width / terminal.height
            metrics.maxWidth = max(metrics.minWidth, terminal.width)
        }
        order = entries.reduce(into: []) { order, entry in
            if !order.contains(entry.candidate.workspaceID) { order.append(entry.candidate.workspaceID) }
        }
        preferred = current
        field.stringValue = ""
        update()
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: Self.refresh, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.tiles.forEach { $0.refresh() } }
        }
    }

    /// Stops taking pictures once Exposé is put away.
    func stop() {
        timer?.invalidate()
        timer = nil
    }

    /// Events that arrived while Exposé is open: filtered again, keeping what's typed and
    /// the highlighted tab while it still shows. With nothing typed, events change nothing.
    func updateEvents(_ events: [BridgeEvent]) {
        guard events != self.events else { return }
        self.events = events
        guard !TabSearch.words(field.stringValue).isEmpty else { return }
        update(keeping: shown.indices.contains(highlighted) ? shown[highlighted].candidate : nil)
    }

    private func update(keeping kept: TabSearchCandidate? = nil) {
        let candidates = entries.map(\.candidate)
        let results = TabSearch.rank(field.stringValue, candidates: candidates, events: events)
        sections = ExposeLayout.sections(results, order: order)
        let all = shown
        if TabSearch.words(field.stringValue).isEmpty, let preferred,
           let index = all.firstIndex(where: { $0.candidate.workspaceID == preferred.workspaceID && $0.candidate.index == preferred.index }) {
            highlighted = index
        } else {
            // The tab search would list first, wherever it sits in the grid.
            let best = kept.flatMap { kept in all.firstIndex { $0.candidate == kept } }
            highlighted = best ?? all.firstIndex { $0.candidate == results.first?.candidate } ?? 0
        }
        rebuild()
        empty.isHidden = !all.isEmpty
        empty.stringValue = field.stringValue.isEmpty ? "No tabs" : "Nothing matches “\(field.stringValue)”"
        needsLayout = true
    }

    /// One tile per tab shown and one header per workspace, reusing the ones there are.
    private func rebuild() {
        let all = shown
        while tiles.count < all.count {
            let tile = ExposeTile()
            tile.onClick = { [weak self, weak tile] in
                guard let self, let tile, let index = self.tiles.firstIndex(where: { $0 === tile }) else { return }
                self.choose(index)
            }
            content.addSubview(tile)
            tiles.append(tile)
        }
        let terminals = Dictionary(entries.map { ("\($0.candidate.workspaceID)/\($0.candidate.index)", $0) }, uniquingKeysWith: { first, _ in first })
        let front = order.first
        for (index, tile) in tiles.enumerated() {
            tile.isHidden = index >= all.count
            guard index < all.count else { tile.terminal = nil; continue }
            let result = all[index]
            tile.result = result
            tile.hint = result.candidate.workspaceID == front ? Shortcuts.hint(forIndex: result.candidate.index) : ""
            tile.terminal = terminals["\(result.candidate.workspaceID)/\(result.candidate.index)"]?.terminal
            tile.isHighlighted = index == highlighted
        }
        let names = sections.count > 1 ? sections.map { $0[0].candidate.workspace } : []
        while headers.count < names.count {
            let header = NSTextField(labelWithString: "")
            header.font = .systemFont(ofSize: 12, weight: .semibold)
            header.textColor = Theme.secondaryText
            content.addSubview(header)
            headers.append(header)
        }
        for (index, header) in headers.enumerated() {
            header.isHidden = index >= names.count
            if index < names.count { header.stringValue = names[index] }
        }
    }

    override func layout() {
        super.layout()
        let fieldWidth = min(Self.fieldWidth, bounds.width - 40)
        fieldBox.frame = NSRect(x: ((bounds.width - fieldWidth) / 2).rounded(), y: Self.top, width: fieldWidth, height: Self.fieldHeight)
        field.frame = NSRect(x: 16, y: (Self.fieldHeight - 20) / 2, width: fieldWidth - 32, height: 20)
        let gridTop = fieldBox.frame.maxY
        scroll.frame = NSRect(x: 0, y: gridTop, width: bounds.width, height: max(0, bounds.height - gridTop))
        empty.frame = NSRect(x: 20, y: gridTop + 64, width: bounds.width - 40, height: 20)
        layoutGrid()
    }

    /// Fits the thumbnails to the room below the field: every row starts at the same left edge
    /// and fills left to right, and the grid as a whole is centered.
    private func layoutGrid() {
        let margin = metrics.gap
        let area = CGSize(width: scroll.bounds.width - margin * 2, height: scroll.bounds.height - margin * 2)
        let counts = sections.map(\.count)
        fit = ExposeLayout.fit(sections: counts, area: area, metrics: metrics)
        let thumbHeight = (fit.width / metrics.aspect).rounded()
        let gridWidth = CGFloat(fit.columns) * (fit.width + metrics.gap) - metrics.gap
        let left = ((scroll.bounds.width - gridWidth) / 2).rounded()
        let showHeaders = sections.count > 1
        let rows = counts.reduce(0) { $0 + ExposeLayout.rows(for: $1, columns: fit.columns) }
        let height = margin * 2 - metrics.gap
            + CGFloat(rows) * (thumbHeight + metrics.caption + metrics.gap)
            + (showHeaders ? CGFloat(sections.count) * metrics.header : 0)
        content.frame = NSRect(x: 0, y: 0, width: scroll.contentSize.width, height: max(scroll.contentSize.height, height))
        // With everything in view, the grid sits in the middle of the room it has.
        var y = margin + max(0, ((scroll.contentSize.height - height) / 2).rounded())
        var first = 0
        for (section, count) in counts.enumerated() {
            if showHeaders {
                headers[section].frame = NSRect(x: left, y: y + 6, width: gridWidth, height: 16)
                y += metrics.header
            }
            for offset in 0..<count {
                let (row, column) = offset.quotientAndRemainder(dividingBy: fit.columns)
                let tile = tiles[first + offset]
                tile.frame = NSRect(
                    x: left + CGFloat(column) * (fit.width + metrics.gap),
                    y: y + CGFloat(row) * (thumbHeight + metrics.caption + metrics.gap),
                    width: fit.width,
                    height: thumbHeight + metrics.caption
                )
                tile.thumbHeight = thumbHeight
            }
            y += CGFloat(ExposeLayout.rows(for: count, columns: fit.columns)) * (thumbHeight + metrics.caption + metrics.gap)
            first += count
        }
        tiles.forEach { $0.refresh() }
        settlePointer()
    }

    /// The tile under the pointer, if there is one.
    private func tileUnderPointer() -> Int? {
        guard let point = pointer(), scroll.frame.contains(point) else { return nil }
        let inContent = content.convert(point, from: self)
        return tiles.firstIndex { !$0.isHidden && $0.frame.contains(inContent) }
    }

    /// Notes where the pointer is without taking it for a hover.
    @objc private func settlePointer() { hovered = tileUnderPointer() }

    override func mouseMoved(with event: NSEvent) { pointerMoved() }
    override func mouseExited(with event: NSEvent) { hovered = nil }

    /// Highlights the tile the pointer has just crossed onto.
    func pointerMoved() {
        let index = tileUnderPointer()
        guard index != hovered else { return }
        hovered = index
        if let index { setHighlight(index, scroll: false) }
    }

    private func setHighlight(_ index: Int, scroll: Bool = true) {
        guard tiles.indices.contains(index), index < shown.count else { return }
        highlighted = index
        for (i, tile) in tiles.enumerated() { tile.isHighlighted = i == index }
        if scroll { tiles[index].scrollToVisible(tiles[index].bounds.insetBy(dx: 0, dy: -20)) }
    }

    /// Highlights the front workspace's tab at `index`, as a tab number waiting for its next
    /// digit points at it (EXPOSE-05); a tab the filter hides leaves the highlight be.
    func highlightFront(index: Int) {
        guard let front = order.first,
              let shownIndex = shown.firstIndex(where: { $0.candidate.workspaceID == front && $0.candidate.index == index }) else { return }
        setHighlight(shownIndex)
    }

    private func move(_ direction: Zellij.Direction) {
        setHighlight(ExposeLayout.move(highlighted, direction, sections: sections.map(\.count), columns: fit.columns))
    }

    private func choose(_ index: Int) {
        let all = shown
        guard all.indices.contains(index) else { NSSound.beep(); return }
        onChoose?(all[index])
    }

    /// For the debug hook, which can't press keys: an arrow, or Return.
    func debugKey(_ key: String) {
        switch key {
        case "return": choose(highlighted)
        default: if let direction = Zellij.Direction(rawValue: key) { move(direction) }
        }
    }

    /// A click outside the thumbnails puts Exposé away.
    override func mouseDown(with event: NSEvent) { onDismiss?() }

    // MARK: NSTextFieldDelegate

    func controlTextDidChange(_ obj: Notification) { update() }

    func control(_ control: NSControl, textView: NSTextView, doCommandBy selector: Selector) -> Bool {
        switch selector {
        case #selector(NSResponder.moveLeft(_:)) where textView.string.isEmpty: move(.left)
        case #selector(NSResponder.moveRight(_:)) where textView.string.isEmpty: move(.right)
        case #selector(NSResponder.moveUp(_:)): move(.up)
        case #selector(NSResponder.moveDown(_:)): move(.down)
        // Tab and ⇧Tab step through the tabs whatever is typed, as ← and → do with nothing typed.
        case #selector(NSResponder.insertTab(_:)): move(.right)
        case #selector(NSResponder.insertBacktab(_:)): move(.left)
        case #selector(NSResponder.insertNewline(_:)): choose(highlighted)
        case #selector(NSResponder.cancelOperation(_:)): onDismiss?()
        default: return false
        }
        return true
    }
}

/// One tab in Exposé: a live picture of its terminal, and beneath it the tab's beacon dot
/// and lead, title, and task or folder, with its ⌘ number for the front workspace's tabs.
@MainActor
final class ExposeTile: NSView {
    var onClick: (() -> Void)?
    var isHighlighted = false { didSet { if isHighlighted != oldValue { applyHighlight() } } }
    var thumbHeight: CGFloat = 0 { didSet { if thumbHeight != oldValue { needsLayout = true } } }
    var hint = "" { didSet { hintLabel.stringValue = hint } }
    var result: TabSearchResult? { didSet { apply() } }
    weak var terminal: BridgeTerminalView? {
        didSet {
            if terminal !== oldValue { styled = false; refresh() }
        }
    }

    private let preview = NSView()
    private let render = TerminalRenderView(frame: NSRect(x: 0, y: 0, width: 160, height: 100))
    private let source = SnapshotFrameSource()
    private let dot = NSView()
    private let title = NSTextField(labelWithString: "")
    private let detail = NSTextField(labelWithString: "")
    private let hintLabel = NSTextField(labelWithString: "")
    /// Whether the picture has taken the terminal's colors and the font for its size.
    private var styled = false
    private var styledSize: CGSize = .zero

    override var isFlipped: Bool { true }
    override var mouseDownCanMoveWindow: Bool { false }

    override init(frame: NSRect) {
        super.init(frame: frame)
        preview.wantsLayer = true
        preview.layer?.backgroundColor = Theme.background.cgColor
        preview.layer?.cornerRadius = 8
        preview.layer?.cornerCurve = .continuous
        preview.layer?.masksToBounds = true
        preview.layer?.borderWidth = 1
        preview.layer?.borderColor = NSColor.white.withAlphaComponent(0.08).cgColor
        render.frameSource = source
        render.nativeBackgroundColor = Theme.background
        render.nativeForegroundColor = Theme.foreground
        preview.addSubview(render)
        addSubview(preview)

        dot.wantsLayer = true
        dot.layer?.cornerRadius = 3.5
        title.font = .systemFont(ofSize: 12.5, weight: .medium)
        title.textColor = Theme.foreground
        title.lineBreakMode = .byTruncatingTail
        detail.font = .systemFont(ofSize: 11)
        detail.textColor = Theme.secondaryText
        detail.lineBreakMode = .byTruncatingTail
        hintLabel.font = .monospacedDigitSystemFont(ofSize: 11, weight: .medium)
        hintLabel.textColor = Theme.tertiaryText
        hintLabel.alignment = .right
        [dot, title, detail, hintLabel].forEach(addSubview)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    /// The tile takes every click, the picture's included.
    override func hitTest(_ point: NSPoint) -> NSView? {
        frame.contains(point) && !isHidden ? self : nil
    }

    override func mouseDown(with event: NSEvent) { onClick?() }

    private func applyHighlight() {
        preview.layer?.borderWidth = isHighlighted ? 3 : 1
        preview.layer?.borderColor = (isHighlighted ? Theme.foreground.withAlphaComponent(0.85) : NSColor.white.withAlphaComponent(0.08)).cgColor
        title.textColor = isHighlighted ? Theme.foreground : Theme.foreground.withAlphaComponent(0.85)
    }

    private func apply() {
        guard let result else { return }
        let tab = result.candidate
        title.stringValue = [tab.lead, tab.title].filter { !$0.isEmpty }.joined(separator: " ")
        if let event = result.event {
            detail.stringValue = "\(event.key) · \(TabSearchRow.age(of: event.time))"
            detail.textColor = Theme.tertiaryText
        } else {
            detail.stringValue = tab.subtitle.isEmpty ? ((tab.folder as NSString?)?.abbreviatingWithTildeInPath ?? "") : tab.subtitle
            detail.textColor = Theme.secondaryText
        }
        dot.isHidden = tab.color == nil
        dot.layer?.backgroundColor = tab.color?.hue.cgColor
        needsLayout = true
    }

    override func layout() {
        super.layout()
        preview.frame = NSRect(x: 0, y: 0, width: bounds.width, height: thumbHeight)
        let textTop = thumbHeight + 7
        let hintWidth: CGFloat = hint.isEmpty ? 0 : 40
        let textX: CGFloat = dot.isHidden ? 2 : 14
        dot.frame = NSRect(x: 2, y: textTop + 5, width: 7, height: 7)
        title.frame = NSRect(x: textX, y: textTop, width: bounds.width - textX - hintWidth, height: 17)
        detail.frame = NSRect(x: textX, y: textTop + 17, width: bounds.width - textX - hintWidth, height: 15)
        hintLabel.frame = NSRect(x: bounds.width - hintWidth, y: textTop + 1, width: hintWidth, height: 15)
        layoutRender()
    }

    /// The picture is the terminal drawn small: the terminal's font scaled by how much smaller
    /// the thumbnail is, so the same columns and rows fit, centered in the thumbnail.
    private func layoutRender() {
        guard let terminal, thumbHeight > 0 else { return }
        let full = terminal.bounds.size.width > 0 ? terminal.bounds.size : CGSize(width: 800, height: 500)
        let scale = min(bounds.width / full.width, thumbHeight / full.height)
        let size = CGSize(width: (full.width * scale).rounded(), height: (full.height * scale).rounded())
        if !styled || size != styledSize {
            render.font = NSFont(descriptor: terminal.font.fontDescriptor, size: max(1, terminal.font.pointSize * scale)) ?? terminal.font
            styled = true
            styledSize = size
        }
        render.frame = NSRect(x: ((bounds.width - size.width) / 2).rounded(), y: ((thumbHeight - size.height) / 2).rounded(), width: size.width, height: size.height)
    }

    /// Takes a new picture of the terminal and draws it.
    func refresh() {
        guard !isHidden, let terminal else { return }
        layoutRender()
        if source.update(from: terminal) { render.requestRedraw() }
    }
}

/// Feeds a thumbnail what its tab's terminal shows, copied from SwiftTerm's content snapshot
/// into rows the render view draws, since a render of the terminal view itself misses its rows.
@MainActor
final class SnapshotFrameSource: TerminalExternalFrameSource {
    private var store = TerminalRowStore()
    private var lines: [Int: BufferLine] = [:]
    private var frame: TerminalExternalFrame?
    private var last: [TerminalContentRowSnapshot] = []

    static let palette = TerminalExternalFrame.makePalette(ansiColors: TerminalStyle.ansiColors)

    /// Copies the terminal's visible rows; false when nothing changed since the last copy.
    func update(from terminal: TerminalView) -> Bool {
        guard let snapshot = terminal.terminalContentSnapshot(region: .viewport) else { return false }
        guard snapshot.rows != last || frame == nil else { return false }
        last = snapshot.rows
        let columns = snapshot.dimensions.cols
        let store = TerminalRowStore()
        var lines: [Int: BufferLine] = [:]
        for row in snapshot.rows {
            let line = store.makeLine(columns: columns)
            for (column, cell) in row.cells.prefix(columns).enumerated() {
                store.setCell(line, column: column, text: cell.isBlank ? nil : cell.text, width: cell.width, attribute: cell.attribute)
            }
            store.setLineState(line, isWrapped: row.isWrapped)
            lines[row.absoluteRow] = line
        }
        self.store = store
        self.lines = lines
        frame = TerminalExternalFrame(
            columns: columns,
            rows: snapshot.rows.count,
            topLine: snapshot.rows.first?.absoluteRow ?? 0,
            cursorLine: snapshot.cursorRow,
            cursorColumn: snapshot.cursorColumn,
            cursorVisible: false,
            cursorStyle: .steadyBlock,
            isAlternateBuffer: snapshot.bufferKind == .alt,
            palette: snapshot.palette.count == 256 ? snapshot.palette : Self.palette
        )
        return true
    }

    func withFrame(_ body: (TerminalExternalFrame, TerminalRowStore, (Int) -> BufferLine?) -> Void) {
        guard let frame else { return }
        body(frame, store) { self.lines[$0] }
    }
}
