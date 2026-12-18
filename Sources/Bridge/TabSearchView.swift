import AppKit

/// Tab search (⌘P): a field over the terminal card and the tabs it finds across every
/// workspace. The keyboard lands in the field, the first result is highlighted so Return goes
/// straight to it, ↑ and ↓ move, and Escape hands the keyboard back to the terminal. The side
/// panel's pages follow the tabs once something is typed.
@MainActor
final class TabSearchView: NSView, NSTextFieldDelegate {
    static let width: CGFloat = 560
    static let fieldHeight: CGFloat = 44
    static let rowHeight: CGFloat = 44
    static let maxRows = 8

    let field = NSTextField()
    private let divider = NSView()
    private let empty = NSTextField(labelWithString: "")
    private var rows: [TabSearchRow] = []
    private var candidates: [TabSearchCandidate] = []
    private var events: [BridgeEvent] = []
    private(set) var results: [SearchHit] = []
    private var highlighted = 0
    private var choosing = false

    var onChoose: ((SearchHit) -> Void)?
    var onDismiss: (() -> Void)?
    /// The results changed how tall the view wants to be.
    var onResize: (() -> Void)?

    override var isFlipped: Bool { true }
    override var mouseDownCanMoveWindow: Bool { false }

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        layer?.backgroundColor = Theme.chrome.withAlphaComponent(0.98).cgColor
        layer?.cornerRadius = 12
        layer?.cornerCurve = .continuous
        layer?.borderWidth = 1
        layer?.borderColor = NSColor.white.withAlphaComponent(0.1).cgColor
        layer?.shadowColor = NSColor.black.cgColor
        layer?.shadowOpacity = 0.5
        layer?.shadowRadius = 24
        layer?.shadowOffset = CGSize(width: 0, height: -8)

        field.isBordered = false
        field.isBezeled = false
        field.drawsBackground = false
        field.focusRingType = .none
        field.font = .systemFont(ofSize: 15)
        field.textColor = Theme.foreground
        field.placeholderAttributedString = NSAttributedString(
            string: "Search tabs by project, task, folder, or event",
            attributes: [.foregroundColor: Theme.tertiaryText, .font: NSFont.systemFont(ofSize: 15)]
        )
        field.cell?.usesSingleLineMode = true
        field.cell?.lineBreakMode = .byTruncatingTail
        field.delegate = self
        addSubview(field)

        divider.wantsLayer = true
        divider.layer?.backgroundColor = Theme.hairline.cgColor
        addSubview(divider)

        empty.font = .systemFont(ofSize: 12.5)
        empty.textColor = Theme.tertiaryText
        empty.isHidden = true
        addSubview(empty)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    /// Starts a search over `candidates`, front workspace first, with the events to search second.
    func present(candidates: [TabSearchCandidate], events: [BridgeEvent]) {
        self.candidates = candidates
        self.events = events
        choosing = false
        field.stringValue = ""
        update()
    }

    /// Events that arrived while the search is open: searched again, keeping what's typed.
    func updateEvents(_ events: [BridgeEvent]) {
        guard events != self.events else { return }
        self.events = events
        update()
    }

    var preferredHeight: CGFloat {
        let shown = min(results.count, Self.maxRows)
        return Self.fieldHeight + 1 + (shown == 0 ? 36 : CGFloat(shown) * Self.rowHeight + 8)
    }

    private func update() {
        results = TabSearch.search(field.stringValue, candidates: candidates, events: events)
        highlighted = 0
        let shown = Array(results.prefix(Self.maxRows))
        while rows.count < shown.count {
            let row = TabSearchRow()
            row.onClick = { [weak self, weak row] in
                guard let self, let row, let index = self.rows.firstIndex(where: { $0 === row }) else { return }
                self.choose(index)
            }
            addSubview(row)
            rows.append(row)
        }
        let oneWorkspace = Set(candidates.map(\.workspaceID)).count <= 1
        for (index, row) in rows.enumerated() {
            row.showsWorkspace = !oneWorkspace
            row.isHidden = index >= shown.count
            if index < shown.count { row.result = shown[index] }
        }
        empty.isHidden = !shown.isEmpty
        empty.stringValue = candidates.isEmpty ? "No tabs" : "No tab matches “\(field.stringValue)”"
        highlight()
        onResize?()
        needsLayout = true
    }

    private func highlight() {
        for (index, row) in rows.enumerated() { row.isHighlighted = index == highlighted }
    }

    override func layout() {
        super.layout()
        field.frame = NSRect(x: 18, y: (Self.fieldHeight - 22) / 2, width: bounds.width - 36, height: 22)
        divider.frame = NSRect(x: 0, y: Self.fieldHeight, width: bounds.width, height: 1)
        empty.frame = NSRect(x: 18, y: Self.fieldHeight + 10, width: bounds.width - 36, height: 18)
        for (index, row) in rows.enumerated() {
            row.frame = NSRect(x: 6, y: Self.fieldHeight + 5 + CGFloat(index) * Self.rowHeight, width: bounds.width - 12, height: Self.rowHeight)
        }
    }

    private func choose(_ index: Int) {
        guard results.indices.contains(index) else { NSSound.beep(); return }
        choosing = true
        onChoose?(results[index])
    }

    // MARK: NSTextFieldDelegate

    func controlTextDidChange(_ obj: Notification) { update() }

    /// Clicking away (into the terminal) ends the search.
    func controlTextDidEndEditing(_ obj: Notification) {
        if !choosing { onDismiss?() }
    }

    func control(_ control: NSControl, textView: NSTextView, doCommandBy selector: Selector) -> Bool {
        let shown = min(results.count, Self.maxRows)
        switch selector {
        case #selector(NSResponder.moveDown(_:)):
            if shown > 0 { highlighted = (highlighted + 1) % shown; highlight() }
        case #selector(NSResponder.moveUp(_:)):
            if shown > 0 { highlighted = (highlighted - 1 + shown) % shown; highlight() }
        case #selector(NSResponder.insertNewline(_:)):
            choose(highlighted)
        case #selector(NSResponder.cancelOperation(_:)):
            choosing = true
            onDismiss?()
        default:
            return false
        }
        return true
    }
}

/// One result: the tab's beacon dot and lead, its title, and beneath it its task or folder,
/// or the event that found it; its workspace on the right. A side panel page has its symbol in
/// the dot's place and its key on the right.
@MainActor
final class TabSearchRow: NSView {
    var onClick: (() -> Void)?
    var isHighlighted = false { didSet { layer?.backgroundColor = isHighlighted ? Theme.wash.cgColor : nil } }
    var result: SearchHit? { didSet { apply() } }
    /// Only worth the room when the tabs span more than one workspace.
    var showsWorkspace = true

    private let dot = NSView()
    private let icon = NSImageView()
    private let title = NSTextField(labelWithString: "")
    private let detail = NSTextField(labelWithString: "")
    private let place = NSTextField(labelWithString: "")

    override var isFlipped: Bool { true }
    override var mouseDownCanMoveWindow: Bool { false }

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        layer?.cornerRadius = 7
        layer?.cornerCurve = .continuous
        dot.wantsLayer = true
        dot.layer?.cornerRadius = 3.5
        title.font = .systemFont(ofSize: 13, weight: .medium)
        title.textColor = Theme.foreground
        title.lineBreakMode = .byTruncatingTail
        detail.font = .systemFont(ofSize: 11.5)
        detail.textColor = Theme.secondaryText
        detail.lineBreakMode = .byTruncatingTail
        place.font = .systemFont(ofSize: 11)
        place.textColor = Theme.tertiaryText
        place.alignment = .right
        place.lineBreakMode = .byTruncatingHead
        icon.imageScaling = .scaleProportionallyDown
        icon.contentTintColor = Theme.secondaryText
        [dot, icon, title, detail, place].forEach(addSubview)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override func mouseDown(with event: NSEvent) { onClick?() }

    private func apply() {
        switch result {
        case .tab(let tab): apply(tab)
        case .page(let page): apply(page)
        case nil: break
        }
        needsLayout = true
    }

    private func apply(_ page: SidePanel.Page) {
        dot.isHidden = true
        icon.isHidden = false
        icon.image = NSImage(systemSymbolName: page.symbol, accessibilityDescription: nil)?
            .withSymbolConfiguration(.init(pointSize: 11, weight: .medium))
        title.stringValue = page.searchTitle
        detail.stringValue = page.searchDetail
        detail.textColor = Theme.secondaryText
        place.stringValue = page.shortcut
    }

    private func apply(_ result: TabSearchResult) {
        icon.isHidden = true
        let tab = result.candidate
        title.stringValue = [tab.lead, tab.title].filter { !$0.isEmpty }.joined(separator: " ")
        if let event = result.event {
            detail.stringValue = "\(event.key) · \(Self.age(of: event.time))"
            detail.textColor = Theme.tertiaryText
        } else {
            detail.stringValue = tab.subtitle.isEmpty ? (tab.folder ?? "") : tab.subtitle
            detail.textColor = Theme.secondaryText
        }
        place.stringValue = !showsWorkspace ? "" : tab.hibernated ? "\(tab.workspace) · hibernated" : tab.workspace
        dot.isHidden = tab.color == nil
        dot.layer?.backgroundColor = tab.color?.hue.cgColor
    }

    override func layout() {
        super.layout()
        let placeWidth = min(170, bounds.width * 0.3)
        dot.frame = NSRect(x: 12, y: 11, width: 7, height: 7)
        icon.frame = NSRect(x: 8, y: 6, width: 15, height: 15)
        let textX: CGFloat = 26
        let textWidth = bounds.width - textX - placeWidth - 18
        title.frame = NSRect(x: textX, y: 5, width: textWidth, height: 17)
        detail.frame = NSRect(x: textX, y: 23, width: textWidth, height: 15)
        place.frame = NSRect(x: bounds.width - placeWidth - 12, y: 6, width: placeWidth, height: 15)
    }

    static func age(of date: Date, now: Date = Date()) -> String {
        let seconds = max(0, Int(now.timeIntervalSince(date)))
        if seconds < 60 { return "just now" }
        if seconds < 3600 { return "\(seconds / 60)m ago" }
        if seconds < 86400 { return "\(seconds / 3600)h ago" }
        return "\(seconds / 86400)d ago"
    }
}
