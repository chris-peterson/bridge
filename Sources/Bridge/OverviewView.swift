import AppKit
import SwiftTerm

/// One tab the overview shows: what search knows of it, and the terminal it runs in.
struct OverviewEntry {
    let candidate: TabSearchCandidate
    weak var terminal: BridgeTerminalView?
}

/// The overview (⌘`): every tab of every open workspace at once, each a live picture of its
/// terminal with its panes, grouped by workspace, the front one first (OVERVIEW-01). It covers
/// the window. The keyboard lands in a filter at the top (OVERVIEW-03); the arrows move the
/// highlight across the grid, Return or a click goes to the tab, and Escape, ⌘`, or a click
/// outside the thumbnails hands the keyboard back to the terminal (OVERVIEW-04).
@MainActor
final class OverviewView: NSView, NSTextFieldDelegate {
    static let fieldWidth: CGFloat = 420
    static let fieldHeight: CGFloat = 36
    /// Room above the field for the window's buttons.
    static let top: CGFloat = 40
    static let metrics = OverviewLayout.Metrics(aspect: 16 / 10, caption: 40, header: 30, gap: 22, maxWidth: 560, minWidth: 200)
    /// How often the thumbnails take a new picture of their terminals while the overview shows.
    static let refresh: TimeInterval = 0.5

    let field = NSTextField()
    private let fieldBox = NSView()
    private let scroll = NSScrollView()
    private let content = FlippedView()
    private let empty = NSTextField(labelWithString: "")
    private var headers: [NSTextField] = []
    private var tiles: [OverviewTile] = []
    private var entries: [OverviewEntry] = []
    private var events: [BridgeEvent] = []
    private var order: [String] = []
    /// The tabs as shown, by workspace, and every one of them in that order.
    private var sections: [[TabSearchResult]] = []
    private var shown: [TabSearchResult] { sections.flatMap { $0 } }
    private var fit = OverviewLayout.Fit(columns: 1, width: 200)
    private var highlighted = 0
    /// The tab to highlight while nothing is typed: the one the window shows.
    private var preferred: (workspaceID: String, index: Int)?
    private var timer: Timer?
    private var aspect: CGFloat = OverviewView.metrics.aspect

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
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    /// Shows `entries`, the front workspace's first, highlighting the tab at `current`, with
    /// `events` to filter by as search does (SEARCH-02); `aspect` is the front terminal's shape.
    func present(entries: [OverviewEntry], events: [BridgeEvent], current: (workspaceID: String, index: Int)?, aspect: CGFloat) {
        self.entries = entries
        self.events = events
        self.aspect = aspect > 0 ? aspect : Self.metrics.aspect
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

    /// Stops taking pictures once the overview is put away.
    func stop() {
        timer?.invalidate()
        timer = nil
    }

    private func update() {
        let candidates = entries.map(\.candidate)
        let results = TabSearch.rank(field.stringValue, candidates: candidates, events: events)
        sections = OverviewLayout.sections(results, order: order)
        let all = shown
        if TabSearch.words(field.stringValue).isEmpty, let preferred,
           let index = all.firstIndex(where: { $0.candidate.workspaceID == preferred.workspaceID && $0.candidate.index == preferred.index }) {
            highlighted = index
        } else {
            highlighted = 0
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
            let tile = OverviewTile()
            tile.onClick = { [weak self, weak tile] in
                guard let self, let tile, let index = self.tiles.firstIndex(where: { $0 === tile }) else { return }
                self.choose(index)
            }
            tile.onHover = { [weak self, weak tile] in
                guard let self, let tile, let index = self.tiles.firstIndex(where: { $0 === tile }) else { return }
                self.setHighlight(index, scroll: false)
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
        let gridTop = fieldBox.frame.maxY + 24
        scroll.frame = NSRect(x: 0, y: gridTop, width: bounds.width, height: max(0, bounds.height - gridTop))
        empty.frame = NSRect(x: 20, y: gridTop + 40, width: bounds.width - 40, height: 20)
        layoutGrid()
    }

    /// Fits the thumbnails to the room below the field and centers each row.
    private func layoutGrid() {
        let margin: CGFloat = 32
        var metrics = Self.metrics
        metrics.aspect = aspect
        let area = CGSize(width: scroll.bounds.width - margin * 2, height: scroll.bounds.height - margin)
        fit = OverviewLayout.fit(sections: sections.map(\.count), area: area, metrics: metrics)
        let thumbHeight = (fit.width / aspect).rounded()
        let rowHeight = thumbHeight + metrics.caption
        var y: CGFloat = 0
        var index = 0
        let showHeaders = sections.count > 1
        let rows = OverviewLayout.grid(sections: sections.map(\.count), columns: fit.columns)
        var rowCursor = 0
        for (section, results) in sections.enumerated() {
            if showHeaders, headers.indices.contains(section) {
                let rowWidth = CGFloat(min(results.count, fit.columns)) * (fit.width + metrics.gap) - metrics.gap
                headers[section].frame = NSRect(x: ((scroll.bounds.width - rowWidth) / 2).rounded(), y: y + 6, width: rowWidth, height: 16)
                y += metrics.header
            }
            let sectionRows = OverviewLayout.rows(for: results.count, columns: fit.columns)
            for _ in 0..<sectionRows {
                let row = rows[rowCursor]
                rowCursor += 1
                let rowWidth = CGFloat(row.count) * (fit.width + metrics.gap) - metrics.gap
                var x = ((scroll.bounds.width - rowWidth) / 2).rounded()
                for _ in row {
                    tiles[index].frame = NSRect(x: x, y: y, width: fit.width, height: rowHeight)
                    tiles[index].thumbHeight = thumbHeight
                    x += fit.width + metrics.gap
                    index += 1
                }
                y += rowHeight + metrics.gap
            }
        }
        let height = max(scroll.contentSize.height, y + margin)
        content.frame = NSRect(x: 0, y: 0, width: scroll.contentSize.width, height: height)
        // With everything in view, the grid sits in the middle of the room it has.
        if y - metrics.gap <= scroll.contentSize.height {
            let slack = ((scroll.contentSize.height - margin - (y - metrics.gap)) / 2).rounded()
            if slack > 0 { tiles.forEach { $0.frame.origin.y += slack }; headers.forEach { $0.frame.origin.y += slack } }
        }
        tiles.forEach { $0.refresh() }
    }

    private func setHighlight(_ index: Int, scroll: Bool = true) {
        guard tiles.indices.contains(index), index < shown.count else { return }
        highlighted = index
        for (i, tile) in tiles.enumerated() { tile.isHighlighted = i == index }
        if scroll { tiles[index].scrollToVisible(tiles[index].bounds.insetBy(dx: 0, dy: -20)) }
    }

    /// Highlights the front workspace's tab at `index`, as a tab number waiting for its next
    /// digit points at it (OVERVIEW-05); a tab the filter hides leaves the highlight be.
    func highlightFront(index: Int) {
        guard let front = order.first,
              let shownIndex = shown.firstIndex(where: { $0.candidate.workspaceID == front && $0.candidate.index == index }) else { return }
        setHighlight(shownIndex)
    }

    private func move(_ direction: Zellij.Direction) {
        setHighlight(OverviewLayout.move(highlighted, direction, sections: sections.map(\.count), columns: fit.columns))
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

    /// A click outside the thumbnails puts the overview away.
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

/// One tab in the overview: a live picture of its terminal, and beneath it the tab's beacon dot
/// and lead, title, and task or folder, with its ⌘ number for the front workspace's tabs.
@MainActor
final class OverviewTile: NSView {
    var onClick: (() -> Void)?
    var onHover: (() -> Void)?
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
    private var tracking: NSTrackingArea?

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
    override func mouseEntered(with event: NSEvent) { onHover?() }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let tracking { removeTrackingArea(tracking) }
        let area = NSTrackingArea(rect: bounds, options: [.mouseEnteredAndExited, .activeInKeyWindow], owner: self)
        addTrackingArea(area)
        tracking = area
    }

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
