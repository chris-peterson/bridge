import AppKit

/// How a chosen result opens: Return goes to it; ⌘T and ⌘N open a new tab or workspace in its
/// directory (SEARCH-08).
enum SearchOpening {
    case go, newTab, newWorkspace
}

/// Search (⌘P): a field over the terminal card and the tabs it finds across every workspace.
/// The keyboard lands in the field, the first result is highlighted so Return goes straight to
/// it, ↑ and ↓ move, and Escape hands the keyboard back to the terminal. Once something is
/// typed, zoxide's directories and the menu bar's items follow the tabs, past eight rows
/// scrolling with the highlight, and the side panel's pages that match sit beneath a line at
/// the bottom, always in view.
@MainActor
final class TabSearchView: NSView, NSTextFieldDelegate {
    static let width: CGFloat = 560
    static let fieldHeight: CGFloat = 44
    static let rowHeight: CGFloat = 44
    static let maxRows = 8
    /// The room the line above the pinned pages takes.
    static let pinGap: CGFloat = 9

    let field = NSTextField()
    private let divider = NSView()
    /// Sets the pinned pages apart from the results above them.
    private let pinDivider = NSView()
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
    /// ⇧⌘P: menu items only (SEARCH-14).
    private var commandsOnly = false
    /// The row to highlight while nothing is typed: the tab before this one (SEARCH-13).
    private var preferred: Int?
    private(set) var results: [SearchHit] = []
    private var highlighted = 0
    /// The first result showing, once there are more than fit.
    private var offset = 0
    /// How many results at the end are pinned pages, and how many scrolling rows show.
    private var pinned = 0
    private var shownList = 0
    private var listCount: Int { results.count - pinned }
    /// The scrolling rows, fewer by the pinned ones so the palette keeps its height.
    private var listRows: Int { max(1, Self.maxRows - pinned) }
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
        setPlaceholder("Search tabs, directories, pages, and commands")
        field.cell?.usesSingleLineMode = true
        field.cell?.lineBreakMode = .byTruncatingTail
        field.delegate = self
        addSubview(field)

        divider.wantsLayer = true
        divider.layer?.backgroundColor = Theme.hairline.cgColor
        addSubview(divider)

        pinDivider.wantsLayer = true
        pinDivider.layer?.backgroundColor = Theme.hairline.cgColor
        pinDivider.isHidden = true
        addSubview(pinDivider)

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

    private func setPlaceholder(_ text: String) {
        field.placeholderAttributedString = NSAttributedString(
            string: text,
            attributes: [.foregroundColor: Theme.tertiaryText, .font: NSFont.systemFont(ofSize: 15)]
        )
    }

    /// Starts a search over `candidates`, front workspace first, with the events to search
    /// second, then zoxide's directories and `commands` once something is typed.
    func present(
        candidates: [TabSearchCandidate],
        events: [BridgeEvent],
        commands: [MenuCommand],
        zoxide: Zoxide?,
        commandsOnly: Bool = false,
        highlight: Int? = nil
    ) {
        self.commandsOnly = commandsOnly
        preferred = commandsOnly ? nil : highlight
        setPlaceholder(commandsOnly ? "Search commands" : "Search tabs, directories, pages, and commands")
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
        guard let zoxide, !words.isEmpty, !commandsOnly else {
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

    /// The tabs again, with their directories read afresh as search opened (SEARCH-06),
    /// searched again keeping what's typed.
    func updateCandidates(_ candidates: [TabSearchCandidate]) {
        guard candidates != self.candidates else { return }
        self.candidates = candidates
        update()
    }

    /// Events that arrived while the search is open: searched again, keeping what's typed.
    func updateEvents(_ events: [BridgeEvent]) {
        guard events != self.events else { return }
        self.events = events
        update()
    }

    private var showsNote: Bool { zoxide == nil && !commandsOnly && !TabSearch.words(field.stringValue).isEmpty }

    private var showsPinDivider: Bool { pinned > 0 && listCount > 0 }

    var preferredHeight: CGFloat {
        let shown = min(listCount, listRows) + pinned
        return Self.fieldHeight + 1 + (shown == 0 ? 36 : CGFloat(shown) * Self.rowHeight + 8)
            + (showsPinDivider ? Self.pinGap : 0) + (showsNote ? 22 : 0)
    }

    private func update() {
        results = commandsOnly
            ? TabSearch.commands(field.stringValue, commands: commands)
            : TabSearch.search(field.stringValue, candidates: candidates, events: events, directories: directories, commands: commands)
        pinned = results.reversed().prefix(while: \.isPinned).count
        let blank = TabSearch.words(field.stringValue).isEmpty
        highlighted = blank ? preferred.flatMap { results.indices.contains($0) ? $0 : nil } ?? 0 : 0
        offset = max(0, highlighted - listRows + 1)
        fill()
        empty.isHidden = !results.isEmpty
        empty.stringValue = field.stringValue.isEmpty ? (commandsOnly ? "No commands" : "No tabs") : "Nothing matches “\(field.stringValue)”"
        note.isHidden = !showsNote
        onResize?()
        needsLayout = true
    }

    /// Puts the results from `offset` on the scrolling rows, and the pinned pages after them.
    private func fill() {
        let list = Array(results.prefix(listCount).dropFirst(offset).prefix(listRows))
        shownList = list.count
        let shown = list + results.suffix(pinned)
        while rows.count < shown.count {
            let row = TabSearchRow()
            row.onClick = { [weak self, weak row] in
                guard let self, let row, let index = self.rows.firstIndex(where: { $0 === row }) else { return }
                self.choose(self.resultIndex(ofRow: index), .go)
            }
            row.contextMenu = { [weak self] row in self?.contextMenu(for: row) }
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
        needsLayout = true
    }

    /// For the debug hook, which right-clicks a result.
    func row(at index: Int) -> NSView? { rows.indices.contains(index) && !rows[index].isHidden ? rows[index] : nil }

    /// The result on row `index`: a scrolling row's from `offset`, a pinned row's from the end.
    private func resultIndex(ofRow index: Int) -> Int {
        index < shownList ? offset + index : listCount + index - shownList
    }

    private func highlight() {
        for (index, row) in rows.enumerated() { row.isHighlighted = resultIndex(ofRow: index) == highlighted }
    }

    /// Moves the highlight by `step`, wrapping, and scrolls the rows to keep it in view; the
    /// pinned pages are always in view, so ↑ from the first result lands on the last of them.
    private func move(_ step: Int) {
        guard !results.isEmpty else { return }
        highlighted = (highlighted + step + results.count) % results.count
        if highlighted < listCount {
            if highlighted < offset { offset = highlighted }
            if highlighted >= offset + listRows { offset = highlighted - listRows + 1 }
        }
        fill()
    }

    override func layout() {
        super.layout()
        field.frame = NSRect(x: 18, y: (Self.fieldHeight - 22) / 2, width: bounds.width - 36, height: 22)
        divider.frame = NSRect(x: 0, y: Self.fieldHeight, width: bounds.width, height: 1)
        empty.frame = NSRect(x: 18, y: Self.fieldHeight + 10, width: bounds.width - 36, height: 18)
        note.frame = NSRect(x: 18, y: bounds.height - 26, width: bounds.width - 36, height: 16)
        let top = Self.fieldHeight + 5
        pinDivider.isHidden = !showsPinDivider
        pinDivider.frame = NSRect(x: 0, y: top + CGFloat(shownList) * Self.rowHeight + (Self.pinGap - 1) / 2, width: bounds.width, height: 1)
        for (index, row) in rows.enumerated() {
            let gap = index >= shownList && showsPinDivider ? Self.pinGap : 0
            row.frame = NSRect(x: 6, y: top + CGFloat(index) * Self.rowHeight + gap, width: bounds.width - 12, height: Self.rowHeight)
        }
    }

    private func choose(_ index: Int, _ opening: SearchOpening) {
        guard results.indices.contains(index) else { NSSound.beep(); return }
        choose(results[index], opening)
    }

    private func choose(_ hit: SearchHit, _ opening: SearchOpening) {
        // A new tab or workspace needs a directory, which a page or menu item hasn't.
        if opening != .go, hit.directory == nil { NSSound.beep(); return }
        choosing = true
        onChoose?(hit, opening)
    }

    /// Right-click on a tab (SEARCH-15): Return's and ⌘T's choices by name, the row highlighted
    /// as they'd have it. The results can change while the menu is up, so its items keep the tab
    /// they opened on.
    private func contextMenu(for row: TabSearchRow) -> NSMenu? {
        guard let index = rows.firstIndex(where: { $0 === row }), let hit = row.result, case .tab = hit else { return nil }
        highlighted = resultIndex(ofRow: index)
        highlight()
        let menu = NSMenu()
        menu.autoenablesItems = false
        let go = ActionMenuItem(title: "Go to Existing Tab", keyEquivalent: "\r") { [weak self] in self?.choose(hit, .go) }
        go.keyEquivalentModifierMask = []
        menu.addItem(go)
        let newTab = ActionMenuItem(title: "New Tab", keyEquivalent: "t") { [weak self] in self?.choose(hit, .newTab) }
        // A closed workspace's tab has no directory to open one in (SEARCH-08).
        newTab.isEnabled = hit.directory != nil
        menu.addItem(newTab)
        return menu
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
    var contextMenu: ((TabSearchRow) -> NSMenu?)?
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

    /// The row takes its labels' clicks: a label keeps a ⌃-click to itself.
    override func hitTest(_ point: NSPoint) -> NSView? { super.hitTest(point) == nil ? nil : self }

    override func mouseDown(with event: NSEvent) {
        if event.modifierFlags.contains(.control) { return rightMouseDown(with: event) }
        onClick?()
    }
    override func menu(for event: NSEvent) -> NSMenu? { contextMenu?(self) }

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
        place.stringValue = !showsWorkspace ? "" : tab.hibernated ? "\(tab.workspace) · closed" : tab.workspace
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
