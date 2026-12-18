import AppKit

/// How a chosen result opens: Return goes to it; ⌘T and ⌘N open a new tab or workspace in its
/// directory (SEARCH-08).
enum SearchOpening {
    case go, newTab, newWorkspace
}

/// Search (⌘P): a field over the terminal card and the tabs it finds across every workspace.
/// The keyboard lands in the field, the first result is highlighted so Return goes straight to
/// it, ↑ and ↓ move, and Escape hands the keyboard back to the terminal. Once something is
/// typed, zoxide's directories, the side panel's pages, and the menu bar's items follow the
/// tabs; past eight rows the list scrolls with the highlight.
@MainActor
final class TabSearchView: NSView, NSTextFieldDelegate {
    static let width: CGFloat = 560
    static let fieldHeight: CGFloat = 44
    static let rowHeight: CGFloat = 44
    static let maxRows = 8

    let field = NSTextField()
    private let divider = NSView()
    private let empty = NSTextField(labelWithString: "")
    /// Says why no directories are listed when zoxide isn't installed (SEARCH-10).
    private let note = NSTextField(labelWithString: "zoxide isn't on your PATH, so no directories are listed")
    private var rows: [TabSearchRow] = []
    private var candidates: [TabSearchCandidate] = []
    private var events: [BridgeEvent] = []
    private var commands: [MenuCommand] = []
    private var zoxide: Zoxide?
    /// zoxide's answer for the query as it stood when asked.
    private var directories: [String] = []
    private var asked = 0
    private(set) var results: [SearchHit] = []
    private var highlighted = 0
    /// The first result showing, once there are more than fit.
    private var offset = 0
    private var choosing = false

    var onChoose: ((SearchHit, SearchOpening) -> Void)?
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
            string: "Search tabs, directories, pages, and commands",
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

        note.font = .systemFont(ofSize: 11.5)
        note.textColor = Theme.tertiaryText
        note.isHidden = true
        addSubview(note)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    /// Starts a search over `candidates`, front workspace first, with the events to search
    /// second, then zoxide's directories and `commands` once something is typed.
    func present(candidates: [TabSearchCandidate], events: [BridgeEvent], commands: [MenuCommand], zoxide: Zoxide?) {
        self.candidates = candidates
        self.events = events
        self.commands = commands
        self.zoxide = zoxide
        directories = []
        asked += 1
        choosing = false
        field.stringValue = ""
        update()
    }

    /// Asks zoxide for the query as typed, and shows the results once it answers, so the list
    /// changes once per keystroke rather than twice; a later keystroke's answer replaces it.
    private func queryChanged() {
        let words = TabSearch.words(field.stringValue)
        asked += 1
        guard let zoxide, !words.isEmpty else {
            directories = []
            update()
            return
        }
        let ask = asked
        Task { [weak self] in
            let found = await zoxide.query(words)
            guard let self, self.asked == ask else { return }
            self.directories = found
            self.update()
        }
    }

    /// Events that arrived while the search is open: searched again, keeping what's typed.
    func updateEvents(_ events: [BridgeEvent]) {
        guard events != self.events else { return }
        self.events = events
        update()
    }

    private var showsNote: Bool { zoxide == nil && !TabSearch.words(field.stringValue).isEmpty }

    var preferredHeight: CGFloat {
        let shown = min(results.count, Self.maxRows)
        return Self.fieldHeight + 1 + (shown == 0 ? 36 : CGFloat(shown) * Self.rowHeight + 8) + (showsNote ? 22 : 0)
    }

    private func update() {
        results = TabSearch.search(field.stringValue, candidates: candidates, events: events, directories: directories, commands: commands)
        highlighted = 0
        offset = 0
        fill()
        empty.isHidden = !results.isEmpty
        empty.stringValue = candidates.isEmpty && field.stringValue.isEmpty ? "No tabs" : "Nothing matches “\(field.stringValue)”"
        note.isHidden = !showsNote
        onResize?()
        needsLayout = true
    }

    /// Puts the results from `offset` on the rows.
    private func fill() {
        let shown = Array(results.dropFirst(offset).prefix(Self.maxRows))
        while rows.count < shown.count {
            let row = TabSearchRow()
            row.onClick = { [weak self, weak row] in
                guard let self, let row, let index = self.rows.firstIndex(where: { $0 === row }) else { return }
                self.choose(self.offset + index, .go)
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
        highlight()
    }

    private func highlight() {
        for (index, row) in rows.enumerated() { row.isHighlighted = offset + index == highlighted }
    }

    /// Moves the highlight by `step`, wrapping, and scrolls the rows to keep it in view.
    private func move(_ step: Int) {
        guard !results.isEmpty else { return }
        highlighted = (highlighted + step + results.count) % results.count
        if highlighted < offset { offset = highlighted }
        if highlighted >= offset + Self.maxRows { offset = highlighted - Self.maxRows + 1 }
        fill()
    }

    override func layout() {
        super.layout()
        field.frame = NSRect(x: 18, y: (Self.fieldHeight - 22) / 2, width: bounds.width - 36, height: 22)
        divider.frame = NSRect(x: 0, y: Self.fieldHeight, width: bounds.width, height: 1)
        empty.frame = NSRect(x: 18, y: Self.fieldHeight + 10, width: bounds.width - 36, height: 18)
        note.frame = NSRect(x: 18, y: bounds.height - 26, width: bounds.width - 36, height: 16)
        for (index, row) in rows.enumerated() {
            row.frame = NSRect(x: 6, y: Self.fieldHeight + 5 + CGFloat(index) * Self.rowHeight, width: bounds.width - 12, height: Self.rowHeight)
        }
    }

    private func choose(_ index: Int, _ opening: SearchOpening) {
        guard results.indices.contains(index) else { NSSound.beep(); return }
        // A new tab or workspace needs a directory, which a page or menu item hasn't.
        if opening != .go, results[index].directory == nil { NSSound.beep(); return }
        choosing = true
        onChoose?(results[index], opening)
    }

    /// ⌘T and ⌘N while search is open: a new tab or workspace in the highlighted result's
    /// directory (SEARCH-08).
    func chooseHighlighted(_ opening: SearchOpening) {
        choose(highlighted, opening)
    }

    // MARK: NSTextFieldDelegate

    func controlTextDidChange(_ obj: Notification) { queryChanged() }

    /// Clicking away (into the terminal) ends the search.
    func controlTextDidEndEditing(_ obj: Notification) {
        if !choosing { onDismiss?() }
    }

    func control(_ control: NSControl, textView: NSTextView, doCommandBy selector: Selector) -> Bool {
        switch selector {
        case #selector(NSResponder.moveDown(_:)):
            move(1)
        case #selector(NSResponder.moveUp(_:)):
            move(-1)
        case #selector(NSResponder.insertNewline(_:)):
            choose(highlighted, .go)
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
/// or the event that found it; its workspace on the right. A directory, page, or menu item has
/// a symbol in the dot's place; a directory shows its name over its path, a page what it shows,
/// a menu item its menu, and a page or menu item its key on the right.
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
        case .directory(let path):
            let abbreviated = (path as NSString).abbreviatingWithTildeInPath
            apply(symbol: "folder", title: abbreviated == "~" ? "~" : (path as NSString).lastPathComponent, detail: abbreviated, place: "")
        case .page(let page): apply(symbol: page.symbol, title: page.searchTitle, detail: page.searchDetail, place: page.shortcut)
        case .command(let command): apply(symbol: "filemenu.and.selection", title: command.title, detail: command.menu, place: command.shortcut)
        case nil: break
        }
        needsLayout = true
    }

    private func apply(symbol: String, title: String, detail: String, place: String) {
        dot.isHidden = true
        icon.isHidden = false
        icon.image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)?
            .withSymbolConfiguration(.init(pointSize: 11, weight: .medium))
        self.title.stringValue = title
        self.detail.stringValue = detail
        self.detail.textColor = Theme.secondaryText
        self.place.stringValue = place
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
