import AppKit

final class FlippedView: NSView {
    override var isFlipped: Bool { true }
    var onDoubleClick: (() -> Void)?

    override func mouseDown(with event: NSEvent) {
        if event.clickCount == 2 { onDoubleClick?() } else { super.mouseDown(with: event) }
    }
}

/// The stacked tabs. Pinned, it is the window's own left column, the same surface as the
/// gutter around the terminal; unpinned, it floats over the terminal's left edge while
/// revealed, like the Dock. Its header clears the traffic lights and holds the workspace's
/// name and the pin; a new tab row follows the last tab.
@MainActor
final class SidebarView: NSView {
    /// From the window's top to the first tab, pinned or floating.
    static let headerHeight: CGFloat = 36
    /// Room under the last tab, clear of the window's bottom corner.
    static let bottomInset: CGFloat = 8
    static let inset: CGFloat = 8
    static let spacing: CGFloat = 2
    /// Room above the first tab for the selected one's surface to flare into the terminal.
    static let flare: CGFloat = 8
    /// How much of the terminal card the pinned sidebar covers: the card's border, so the selected
    /// tab runs into the terminal without a line between them.
    static let seam: CGFloat = 1

    private let scroll = NSScrollView()
    private let document = FlippedView()
    /// At the top right of the tabs: the Mac's sidebar symbol, which hides the pinned sidebar, or a
    /// pin that keeps the floating one open (SIDEBAR-07). An × would read as a tab's, which closes.
    private let pinButton = HoverButton()
    /// That button's key, shown beside it while ⌘ is held, as the tabs show theirs (SIDEBAR-10).
    private let pinHint = NSTextField(labelWithString: "⌘/")
    private let newTabRow = NewTabRow()
    private let nameField = NSTextField(labelWithString: "")
    /// Names the workspace (WORKSPACE-03): its key after the name, or an offer to add one. Out of
    /// sight until the pointer is in the header or ⌘ is held.
    private let renameButton = HoverButton()
    private var headerArea: NSTrackingArea?
    private var headerHover = false { didSet { if headerHover != oldValue { updateRename() } } }
    private var commandHeld = false { didSet { if commandHeld != oldValue { updateRename() } } }
    private(set) var cards: [TabCardView] = []
    private var draggingCard: TabCardView?
    /// The copy of a row that opens over the terminal to show its text whole (SIDEBAR-11), and the
    /// row it's of.
    private let whole = TabCardView(tabID: "")
    private(set) var openedCard: TabCardView?
    private var openTimer: Timer?
    private var lastOpened: TimeInterval = 0
    static let openDelay: TimeInterval = 0.12
    /// Puts the open row in the window, over the terminal; the sidebar can't draw past itself.
    var onOpenRow: ((NSView) -> Void)?
    /// The right edge an open row may reach, in the window's root view.
    var openLimit: (() -> CGFloat)?

    var onSelect: ((Int) -> Void)?
    var onClose: ((Int) -> Void)?
    var onDuplicate: ((Int) -> Void)?
    var onRename: ((Int) -> Void)?
    var onMove: ((Int, Int) -> Void)?
    var onNewTab: (() -> Void)?
    var onTogglePin: (() -> Void)?
    var onHover: ((Bool) -> Void)?
    var onRenameWorkspace: (() -> Void)?
    /// How far the tabs are scrolled, for the rail to follow.
    var onScroll: ((CGFloat) -> Void)?
    /// Set while a drag or a tab's context menu holds the sidebar open.
    private(set) var isInteracting = false

    var floating = false { didSet { if floating != oldValue { updateChrome() } } }
    /// The workspace's name, beside the traffic lights; nil while it's the only workspace and
    /// the user hasn't named it.
    var workspaceName: String? {
        didSet {
            nameField.stringValue = workspaceName ?? ""
            nameField.isHidden = workspaceName == nil
            renameButton.title = workspaceName == nil ? "Add a name ⌘R" : "⌘R"
            renameButton.setAccessibilityLabel(workspaceName == nil ? "Name Workspace" : "Rename Workspace")
            needsLayout = true
        }
    }

    override var isFlipped: Bool { true }

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        layer?.cornerCurve = .continuous

        scroll.drawsBackground = false
        scroll.hasVerticalScroller = true
        scroll.autohidesScrollers = true
        scroll.scrollerStyle = .overlay
        scroll.documentView = document
        scroll.contentView.drawsBackground = false
        addSubview(scroll)
        document.onDoubleClick = { [weak self] in self?.onNewTab?() }

        pinButton.target = self
        pinButton.action = #selector(toggleClicked)
        addSubview(pinButton)
        pinHint.textColor = Theme.secondaryText
        pinHint.alignment = .center
        pinHint.isHidden = true
        addSubview(pinHint)

        newTabRow.onClick = { [weak self] in self?.onNewTab?() }
        document.addSubview(newTabRow)

        nameField.font = .systemFont(ofSize: 12, weight: .medium)
        nameField.textColor = Theme.tertiaryText
        nameField.lineBreakMode = .byTruncatingTail
        nameField.isHidden = true
        addSubview(nameField)
        renameButton.restingTint = Theme.secondaryText
        renameButton.contentTintColor = Theme.secondaryText
        renameButton.title = "Add a name ⌘R"
        renameButton.setAccessibilityLabel("Name Workspace")
        renameButton.target = self
        renameButton.action = #selector(renameClicked)
        addSubview(renameButton)
        updateRename()

        whole.onHover = { [weak self] _, inside in if !inside { self?.closeRow() } }
        whole.onMouseDown = { [weak self] _, event in
            guard let self, let card = self.openedCard else { return }
            self.closeRow()
            self.mouseDown(on: card, event: event)
        }
        whole.onClose = { [weak self] _ in
            guard let self, let card = self.openedCard else { return }
            self.closeRow()
            card.onClose?(card)
        }
        whole.contextMenu = { [weak self] _ in self?.openedCard.flatMap { self?.contextMenu(for: $0) } }
        whole.onContextMenu = { [weak self] open in
            self?.isInteracting = open
            if !open { self?.closeRow() }
        }
        scroll.contentView.postsBoundsChangedNotifications = true
        NotificationCenter.default.addObserver(self, selector: #selector(scrolled), name: NSView.boundsDidChangeNotification, object: scroll.contentView)

        updateChrome()
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    private func updateChrome() {
        // Pinned, it shows the window behind it; floating, it is that surface lifted over the
        // terminal, opaque so nothing reads through it.
        let surface = Channel.current == .dev ? Theme.devChrome : Theme.chrome
        layer?.backgroundColor = floating ? surface.cgColor : NSColor.clear.cgColor
        layer?.cornerRadius = floating ? 10 : 0
        layer?.maskedCorners = [.layerMaxXMinYCorner, .layerMaxXMaxYCorner]
        layer?.borderWidth = floating ? 1 : 0
        layer?.borderColor = Theme.hairline.cgColor
        if floating {
            pinButton.symbol("pin", size: 12, name: "Pin Sidebar")
        } else {
            pinButton.symbol("sidebar.left", size: 13, name: "Hide Sidebar")
        }
        pinButton.isOn = !floating
        closeRow()
        needsLayout = true
    }

    private func updateRename() {
        let shown = headerHover || commandHeld
        renameButton.isHidden = !shown
        nameField.textColor = shown ? Theme.secondaryText : Theme.tertiaryText
        needsLayout = true
    }

    /// The rename key beside the name. The button's own margins are room enough around it, and any
    /// more would cut off `Workspace 2` at the default width.
    private var renameWidth: CGFloat { ceil(renameButton.intrinsicContentSize.width) }

    /// Where the workspace's name starts, from the window's top left: just right of the traffic
    /// lights, centered on them.
    static func nameStart(in window: NSWindow?) -> NSPoint {
        guard let window, let zoom = window.standardWindowButton(.zoomButton), let host = zoom.superview,
              let contentHeight = window.contentView?.bounds.height else { return NSPoint(x: 78, y: 14) }
        let frame = host.convert(zoom.frame, to: nil)
        return NSPoint(x: frame.maxX + 12, y: contentHeight - frame.midY)
    }

    override func layout() {
        super.layout()
        let nameStart = Self.nameStart(in: window)
        // The button sits at the top right, level with the traffic lights and the name.
        let pinSize = NSSize(width: 26, height: 22)
        pinButton.frame = NSRect(x: bounds.width - overlap - Self.inset - pinSize.width, y: (nameStart.y - pinSize.height / 2).rounded(),
                                 width: pinSize.width, height: pinSize.height)
        let hintSize = (14 * TabCardView.textSize / 13).rounded()
        pinHint.font = .systemFont(ofSize: (TabCardView.textSize * 0.85).rounded(), weight: .regular)
        let hintWidth = ceil(pinHint.intrinsicContentSize.width)
        pinHint.frame = NSRect(x: pinButton.frame.minX - hintWidth, y: (nameStart.y - hintSize / 2).rounded(), width: hintWidth, height: hintSize)
        renameButton.font = nameField.isHidden ? nameField.font : pinHint.font
        // The two keys take room the name isn't using, or cover its end: it never moves.
        let room = max(0, (pinHint.isHidden ? pinButton.frame.minX : pinHint.frame.minX) - 6 - nameStart.x)
        let nameRoom = renameButton.isHidden ? room : max(0, room - renameWidth)
        let nameWidth = nameField.isHidden ? 0 : min(ceil(nameField.widthToShowWhole), nameRoom)
        nameField.frame = NSRect(x: nameStart.x, y: nameStart.y - 8, width: nameWidth, height: 16)
        let renameHeight = max(20, hintSize + 6)
        renameButton.frame = NSRect(x: nameField.frame.maxX, y: (nameStart.y - renameHeight / 2).rounded(),
                                    width: nameField.isHidden ? min(room, ceil(renameButton.intrinsicContentSize.width)) : renameWidth, height: renameHeight)

        let top = Self.headerHeight - Self.flare
        let bottom = Self.bottomInset
        scroll.frame = NSRect(x: 0, y: top, width: bounds.width, height: max(0, bounds.height - top - bottom))
        layoutCards(animated: false)
    }

    // MARK: Cards

    func update(models: [(id: String, model: CardModel)]) {
        var byID = Dictionary(uniqueKeysWithValues: cards.map { ($0.tabID, $0) })
        var next: [TabCardView] = []
        for (id, model) in models {
            let card = byID.removeValue(forKey: id) ?? makeCard(id: id)
            card.model = model
            next.append(card)
        }
        byID.values.forEach { $0.removeFromSuperview() }
        let structural = next.map(\.tabID) != cards.map(\.tabID)
        cards = next
        commandHeld = models.first?.model.commandHeld ?? false
        newTabRow.commandHeld = commandHeld
        if pinHint.isHidden == commandHeld {
            pinHint.isHidden = !commandHeld
            needsLayout = true
        }
        if structural {
            closeRow()
            layoutCards(animated: draggingCard != nil)
        } else if let openedCard {
            whole.model = openedCard.model
            placeRow()
        }
    }

    /// The part of the sidebar's width that lies over the terminal card.
    private var overlap: CGFloat { floating ? 0 : Self.seam }

    // MARK: A row's whole text

    /// Opens a row that cuts its text off after a moment, so crossing the sidebar doesn't set them
    /// off, or at once where another was just open: that's someone looking for a tab.
    private func hover(_ card: TabCardView, _ inside: Bool) {
        if inside {
            openTimer?.invalidate()
            guard !isInteracting, card !== openedCard else { return }
            closeRow()
            guard card.isCut else { return }
            if ProcessInfo.processInfo.systemUptime - lastOpened < 0.4 { return openRow(card) }
            openTimer = Timer.scheduledTimer(withTimeInterval: Self.openDelay, repeats: false) { [weak self, weak card] _ in
                MainActor.assumeIsolated {
                    guard let self, let card, !self.isInteracting else { return }
                    self.openRow(card)
                }
            }
        } else if card === openedCard {
            // Off the row, but still on what it opened out to.
            guard let host = whole.superview, let window, !isInteracting else { return }
            if !whole.frame.contains(host.convert(window.mouseLocationOutsideOfEventStream, from: nil)) { closeRow() }
        } else if openedCard == nil {
            openTimer?.invalidate()
        }
    }

    /// Shows `card`'s text whole from where the row already is, over the terminal.
    func openRow(_ card: TabCardView) {
        // A row half scrolled away has no place to open from.
        guard scroll.documentVisibleRect.insetBy(dx: 0, dy: -1).contains(card.frame) else { return }
        openedCard = card
        whole.model = card.model
        whole.reach = card.reach
        whole.rowWidth = card.bounds.width
        whole.setHovering(true)
        onOpenRow?(whole)
        placeRow()
    }

    private func placeRow() {
        guard let openedCard, let host = whole.superview else { return }
        var frame = host.convert(openedCard.bounds, from: openedCard)
        frame.size.width = max(frame.width, min(openedCard.fittingWidth, (openLimit?() ?? host.bounds.maxX) - frame.minX))
        whole.frame = frame
    }

    func closeRow() {
        openTimer?.invalidate()
        guard openedCard != nil else { return }
        openedCard = nil
        whole.removeFromSuperview()
        lastOpened = ProcessInfo.processInfo.systemUptime
    }

    /// Whether an open row is under `point`, in the window: the sidebar stays for it.
    func openRowContains(_ point: NSPoint) -> Bool {
        whole.superview.map { whole.frame.contains($0.convert(point, from: nil)) } ?? false
    }

    @objc private func scrolled() {
        closeRow()
        onScroll?(scroll.documentVisibleRect.minY)
    }

    override func setFrameSize(_ newSize: NSSize) {
        if newSize != frame.size { closeRow() }
        super.setFrameSize(newSize)
    }

    /// The pointer in the sidebar and on tab `index`, or gone, for the debug hook, which has no pointer.
    func debugHover(_ index: Int?) {
        newTabRow.near = index != nil
        if let index, cards.indices.contains(index) { hover(cards[index], true) } else { closeRow() }
    }

    private func makeCard(id: String) -> TabCardView {
        let card = TabCardView(tabID: id)
        card.onMouseDown = { [weak self] card, event in self?.mouseDown(on: card, event: event) }
        card.onClose = { [weak self] card in
            guard let self, let index = self.cards.firstIndex(of: card) else { return }
            self.onClose?(index)
        }
        card.onHover = { [weak self] card, inside in self?.hover(card, inside) }
        card.contextMenu = { [weak self] card in self?.contextMenu(for: card) }
        card.onContextMenu = { [weak self] open in self?.isInteracting = open }
        document.addSubview(card)
        return card
    }

    /// Right-click on a tab (TAB-17). Tabs can come and go while the menu is up, so an item
    /// finds its tab's place when it's chosen.
    private func contextMenu(for card: TabCardView) -> NSMenu {
        func item(_ title: String, _ action: @escaping (SidebarView, Int) -> Void) -> NSMenuItem {
            ActionMenuItem(title: title) { [weak self, weak card] in
                guard let self, let card, let index = self.cards.firstIndex(of: card) else { return }
                action(self, index)
            }
        }
        let menu = NSMenu()
        menu.addItem(item("Duplicate") { $0.onDuplicate?($1) })
        menu.addItem(item("Close") { $0.onClose?($1) })
        return menu
    }

    private func frame(forIndex index: Int) -> NSRect {
        let width = max(0, scroll.contentSize.width - overlap - Self.inset * 2)
        return NSRect(x: Self.inset, y: Self.flare + CGFloat(index) * (TabCardView.height + Self.spacing), width: width, height: TabCardView.height)
    }

    func layoutCards(animated: Bool) {
        var row = frame(forIndex: cards.count)
        row.size.height = NewTabRow.height
        let height = row.maxY + 8
        document.frame = NSRect(x: 0, y: 0, width: scroll.contentSize.width, height: max(height, scroll.contentSize.height))
        NSAnimationContext.runAnimationGroup { context in
            context.duration = animated ? 0.18 : 0
            context.allowsImplicitAnimation = animated
            for card in cards { card.reach = floating ? 0 : Self.inset + Self.seam }
            for (index, card) in cards.enumerated() where card !== draggingCard {
                let target = frame(forIndex: index)
                if animated { card.animator().frame = target } else { card.frame = target }
            }
            if animated { newTabRow.animator().frame = row } else { newTabRow.frame = row }
        }
    }

    /// The narrowest frame that shows every tab's text, and the workspace's name, whole.
    var fittingWidth: CGFloat {
        let tabs = (cards.map(\.fittingWidth).max() ?? 0) + Self.inset * 2 + overlap
        guard !nameField.isHidden else { return tabs }
        let name = nameField.frame.minX + ceil(nameField.widthToShowWhole) + renameWidth
        return max(tabs, ceil(name + 6 + pinHint.frame.width + pinButton.frame.width + Self.inset + overlap))
    }

    /// After `TabCardView.textSize` changes.
    func restyleCards() {
        cards.forEach { $0.restyle() }
        newTabRow.restyle()
        layoutCards(animated: false)
    }

    /// For the debug hook, which right-clicks a tab.
    func card(at index: Int) -> NSView? { cards.indices.contains(index) ? cards[index] : nil }

    func scrollToCard(at index: Int) {
        guard cards.indices.contains(index) else { return }
        document.scrollToVisible(frame(forIndex: index).insetBy(dx: 0, dy: -Self.flare))
    }

    // MARK: Interaction

    /// Click selects, double-click opens the tab's session page to rename it, a vertical drag
    /// reorders.
    private func mouseDown(on card: TabCardView, event: NSEvent) {
        guard let start = cards.firstIndex(of: card) else { return }
        if event.clickCount == 2 {
            onRename?(start)
            return
        }
        onSelect?(start)
        guard let window else { return }
        let origin = document.convert(event.locationInWindow, from: nil)
        let startY = card.frame.origin.y
        var dragging = false
        isInteracting = true
        defer { isInteracting = false }
        while let next = window.nextEvent(matching: [.leftMouseDragged, .leftMouseUp]) {
            if next.type == .leftMouseUp { break }
            let point = document.convert(next.locationInWindow, from: nil)
            let dy = point.y - origin.y
            if !dragging {
                guard abs(dy) > 4 else { continue }
                dragging = true
                draggingCard = card
                card.layer?.zPosition = 10
                card.layer?.shadowOpacity = 0.4
                card.layer?.shadowRadius = 8
                card.layer?.shadowOffset = CGSize(width: 0, height: -2)
                card.layer?.masksToBounds = false
            }
            let maxY = frame(forIndex: cards.count - 1).origin.y
            card.frame.origin.y = min(max(Self.flare, startY + dy), maxY)
            let slot = TabCardView.height + Self.spacing
            let target = min(max(0, Int(((card.frame.midY - Self.flare) / slot).rounded(.down))), cards.count - 1)
            if let current = cards.firstIndex(of: card), target != current {
                onMove?(current, target)
            }
        }
        if dragging {
            draggingCard = nil
            card.layer?.zPosition = 0
            card.layer?.shadowOpacity = 0
            layoutCards(animated: true)
        }
    }

    var frameInWindow: NSRect { convert(bounds, to: nil) }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(rect: bounds, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: self))
        let header = NSTrackingArea(rect: NSRect(x: 0, y: 0, width: bounds.width, height: Self.headerHeight),
                                    options: [.mouseEnteredAndExited, .activeAlways], owner: self)
        addTrackingArea(header)
        headerArea = header
        // It may have slid in under a pointer that hasn't moved since.
        if let window { newTabRow.near = bounds.contains(convert(window.mouseLocationOutsideOfEventStream, from: nil)) }
    }

    override func mouseDown(with event: NSEvent) {
        let point = convert(event.locationInWindow, from: nil)
        if event.clickCount == 2, !nameField.isHidden, nameField.frame.insetBy(dx: -4, dy: -4).contains(point) {
            onRenameWorkspace?()
        } else {
            super.mouseDown(with: event)
        }
    }

    override func mouseEntered(with event: NSEvent) {
        if event.trackingArea === headerArea { return headerHover = true }
        newTabRow.near = true
        onHover?(true)
    }

    override func mouseExited(with event: NSEvent) {
        if event.trackingArea === headerArea { return headerHover = false }
        newTabRow.near = false
        onHover?(false)
    }

    @objc private func toggleClicked() { onTogglePin?() }
    @objc private func renameClicked() { onRenameWorkspace?() }
}

/// A menu item that runs a closure.
final class ActionMenuItem: NSMenuItem {
    private let handler: () -> Void

    init(title: String, keyEquivalent: String = "", handler: @escaping () -> Void) {
        self.handler = handler
        super.init(title: title, action: #selector(run), keyEquivalent: keyEquivalent)
        target = self
    }

    required init(coder: NSCoder) { fatalError("init(coder:) is not used") }

    @objc private func run() { handler() }
}
