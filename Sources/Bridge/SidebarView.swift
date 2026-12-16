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
/// name; its footer centers the sidebar, events, and settings buttons.
@MainActor
final class SidebarView: NSView {
    static let headerHeight: CGFloat = 36
    static let footerHeight: CGFloat = 36
    static let inset: CGFloat = 8
    static let spacing: CGFloat = 2

    private let scroll = NSScrollView()
    private let document = FlippedView()
    private let toggleButton = HoverButton()
    private let eventsButton = HoverButton()
    private let settingsButton = HoverButton()
    private let sessionButton = HoverButton()
    private let calendarButton = HoverButton()
    private let nameField = NSTextField(labelWithString: "")
    private let newTabRow = NewTabRow()
    private(set) var cards: [TabCardView] = []
    private var draggingCard: TabCardView?
    private var hovering = false { didSet { if hovering != oldValue { updateNewTabRow() } } }

    var onSelect: ((Int) -> Void)?
    var onClose: ((Int) -> Void)?
    var onRename: ((Int) -> Void)?
    var onMove: ((Int, Int) -> Void)?
    var onNewTab: (() -> Void)?
    var onTogglePin: (() -> Void)?
    var onToggleEvents: (() -> Void)?
    var onToggleSettings: (() -> Void)?
    var onToggleSession: (() -> Void)?
    var onToggleCalendar: (() -> Void)?
    var onCopySessionName: ((Int) -> Void)?
    var onHover: ((Bool) -> Void)?
    var onRenameWorkspace: (() -> Void)?
    /// Set while a menu or a drag holds the sidebar open.
    private(set) var isInteracting = false

    var floating = false { didSet { if floating != oldValue { updateChrome() } } }
    /// The workspace's name, beside the traffic lights; nil while it's the only workspace and
    /// the user hasn't named it.
    var workspaceName: String? {
        didSet {
            nameField.stringValue = workspaceName ?? ""
            nameField.isHidden = workspaceName == nil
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

        toggleButton.symbol("sidebar.left", size: 13.5)
        toggleButton.target = self
        toggleButton.action = #selector(toggleClicked)
        addSubview(toggleButton)

        eventsButton.symbol("dot.radiowaves.left.and.right", size: 13)
        eventsButton.toolTip = "Events (⌘.)"
        eventsButton.target = self
        eventsButton.action = #selector(eventsClicked)
        addSubview(eventsButton)

        settingsButton.symbol("gearshape", size: 13)
        settingsButton.toolTip = "Settings (⌘,)"
        settingsButton.target = self
        settingsButton.action = #selector(settingsClicked)
        addSubview(settingsButton)

        sessionButton.symbol("info.circle", size: 13)
        sessionButton.toolTip = "Session Info (⌘I)"
        sessionButton.target = self
        sessionButton.action = #selector(sessionClicked)
        addSubview(sessionButton)

        calendarButton.symbol("calendar", size: 13)
        calendarButton.toolTip = "Calendar (⌘J)"
        calendarButton.target = self
        calendarButton.action = #selector(calendarClicked)
        calendarButton.isHidden = true
        addSubview(calendarButton)

        nameField.font = .systemFont(ofSize: 12, weight: .medium)
        nameField.textColor = Theme.tertiaryText
        nameField.lineBreakMode = .byTruncatingTail
        nameField.isHidden = true
        nameField.toolTip = "Double-click to rename the workspace"
        addSubview(nameField)

        newTabRow.onClick = { [weak self] in self?.onNewTab?() }
        document.addSubview(newTabRow)
        updateChrome()
        updateNewTabRow()
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    private func updateChrome() {
        // Pinned, it shows the window behind it; floating, it is that surface lifted over the
        // terminal, opaque so nothing reads through it.
        let surface = Channel.current == .dev ? Theme.devChrome : Theme.chrome
        layer?.backgroundColor = floating ? surface.withAlphaComponent(0.98).cgColor : NSColor.clear.cgColor
        layer?.cornerRadius = floating ? 10 : 0
        layer?.borderWidth = floating ? 1 : 0
        layer?.borderColor = Theme.hairline.cgColor
        toggleButton.toolTip = floating ? "Keep Sidebar Open (⌘/)" : "Hide Sidebar (⌘/)"
        updateNewTabRow()
        needsLayout = true
    }

    /// Pinned, the row waits for the pointer; floating, the sidebar is only out when the
    /// pointer is on it, so the row always shows.
    private func updateNewTabRow() {
        let visible = floating || hovering
        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.15
            newTabRow.animator().alphaValue = visible ? 1 : 0
        }
    }

    /// Where the sidebar's top-left corner sits in the window while it shows. Floating, it
    /// slides in from off-screen, so its current frame can't place the workspace's name.
    var restingOffset = NSPoint.zero { didSet { if restingOffset != oldValue { needsLayout = true } } }

    override func layout() {
        super.layout()
        // The name sits just right of the traffic lights, centered on them.
        var nameStart = NSPoint(x: 78 - restingOffset.x, y: 14 - restingOffset.y)
        if let window, let zoom = window.standardWindowButton(.zoomButton), let host = zoom.superview,
           let contentHeight = window.contentView?.bounds.height {
            let frame = host.convert(zoom.frame, to: nil)
            nameStart = NSPoint(x: frame.maxX + 12 - restingOffset.x, y: contentHeight - frame.midY - restingOffset.y)
        }
        nameField.frame = NSRect(x: nameStart.x, y: nameStart.y - 8, width: max(0, bounds.width - nameStart.x - 12), height: 16)

        // The buttons, centered in the footer.
        let buttonSize = NSSize(width: 26, height: 22), step: CGFloat = 28
        let footerMid = bounds.height - Self.footerHeight / 2 - (floating ? 2 : 0)
        let buttons = [toggleButton, eventsButton, sessionButton, calendarButton, settingsButton].filter { !$0.isHidden }
        let firstX = bounds.midX - step * CGFloat(buttons.count - 1) / 2 - buttonSize.width / 2
        for (index, button) in buttons.enumerated() {
            button.frame = NSRect(x: firstX + CGFloat(index) * step, y: footerMid - buttonSize.height / 2,
                                  width: buttonSize.width, height: buttonSize.height)
        }

        let top = Self.headerHeight - (floating ? 6 : 0)
        let bottom = Self.footerHeight + (floating ? 2 : 0)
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
        if structural { layoutCards(animated: draggingCard != nil) }
    }

    private func makeCard(id: String) -> TabCardView {
        let card = TabCardView(tabID: id)
        card.onMouseDown = { [weak self] card, event in self?.mouseDown(on: card, event: event) }
        card.onClose = { [weak self] card in
            guard let self, let index = self.cards.firstIndex(of: card) else { return }
            self.onClose?(index)
        }
        card.menuProvider = { [weak self] card in self?.menu(for: card) }
        card.onMenuOpen = { [weak self] in self?.isInteracting = true }
        card.onMenuClose = { [weak self] in self?.menuClosed() }
        document.addSubview(card)
        return card
    }

    private func frame(forIndex index: Int) -> NSRect {
        let width = max(0, scroll.contentSize.width - Self.inset * 2)
        return NSRect(x: Self.inset, y: CGFloat(index) * (TabCardView.height + Self.spacing), width: width, height: TabCardView.height)
    }

    func layoutCards(animated: Bool) {
        let newTabFrame = frame(forIndex: cards.count).insetBy(dx: 0, dy: 0)
        let rowFrame = NSRect(x: newTabFrame.minX, y: newTabFrame.minY + 2, width: newTabFrame.width, height: NewTabRow.height)
        let height = rowFrame.maxY + 8
        document.frame = NSRect(x: 0, y: 0, width: scroll.contentSize.width, height: max(height, scroll.contentSize.height))
        NSAnimationContext.runAnimationGroup { context in
            context.duration = animated ? 0.18 : 0
            context.allowsImplicitAnimation = animated
            for (index, card) in cards.enumerated() where card !== draggingCard {
                let target = frame(forIndex: index)
                if animated { card.animator().frame = target } else { card.frame = target }
            }
            if animated { newTabRow.animator().frame = rowFrame } else { newTabRow.frame = rowFrame }
        }
    }

    func scrollToCard(at index: Int) {
        guard cards.indices.contains(index) else { return }
        document.scrollToVisible(frame(forIndex: index).insetBy(dx: 0, dy: -8))
    }

    // MARK: Interaction

    /// Click selects, double-click renames, a vertical drag reorders.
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
            let maxY = max(0, frame(forIndex: cards.count - 1).origin.y)
            card.frame.origin.y = min(max(0, startY + dy), maxY)
            let slot = TabCardView.height + Self.spacing
            let target = min(max(0, Int((card.frame.midY / slot).rounded(.down))), cards.count - 1)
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

    private func menu(for card: TabCardView) -> NSMenu? {
        guard let index = cards.firstIndex(of: card) else { return nil }
        let menu = NSMenu()
        menu.addItem(ActionMenuItem(title: "Rename Tab…") { [weak self] in self?.onRename?(index) })
        menu.addItem(ActionMenuItem(title: "Copy Session Name") { [weak self] in self?.onCopySessionName?(index) })
        menu.addItem(.separator())
        if index > 0 {
            menu.addItem(ActionMenuItem(title: "Move Up") { [weak self] in self?.onMove?(index, index - 1) })
        }
        if index < cards.count - 1 {
            menu.addItem(ActionMenuItem(title: "Move Down") { [weak self] in self?.onMove?(index, index + 1) })
        }
        menu.addItem(.separator())
        menu.addItem(ActionMenuItem(title: "Close Tab") { [weak self] in self?.onClose?(index) })
        return menu
    }

    private func menuClosed() {
        isInteracting = false
        if let window, !frameInWindow.contains(window.mouseLocationOutsideOfEventStream) { onHover?(false) }
    }

    var frameInWindow: NSRect { convert(bounds, to: nil) }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(rect: bounds, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: self))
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
        hovering = true
        onHover?(true)
    }

    override func mouseExited(with event: NSEvent) {
        hovering = false
        onHover?(false)
    }

    /// For the debug hook, which has no pointer to move.
    func setHovering(_ value: Bool) { hovering = value }

    @objc private func toggleClicked() { onTogglePin?() }
    @objc private func eventsClicked() { onToggleEvents?() }
    @objc private func settingsClicked() { onToggleSettings?() }
    @objc private func sessionClicked() { onToggleSession?() }
    @objc private func calendarClicked() { onToggleCalendar?() }

    /// The calendar button shows only while config.kdl turns the calendar page on (CALENDAR-01).
    func setCalendarShown(_ shown: Bool) {
        guard calendarButton.isHidden == shown else { return }
        calendarButton.isHidden = !shown
        needsLayout = true
    }

    /// Marks the calendar button while a meeting's Join window is open and unseen (CALENDAR-09).
    func setCalendarMarked(_ marked: Bool) {
        calendarButton.marked = marked
        calendarButton.toolTip = marked ? "Calendar (⌘J): a meeting is starting" : "Calendar (⌘J)"
    }

    /// Lights the header button whose page the side panel is showing.
    func setPanelPage(_ page: SidePanel.Page?) {
        eventsButton.isOn = page == .events
        settingsButton.isOn = page == .settings
        sessionButton.isOn = page == .session
        calendarButton.isOn = page == .calendar
    }
}

/// "New tab", under the last tab: faint, and only while the pointer is in the sidebar.
@MainActor
final class NewTabRow: NSView {
    static let height: CGFloat = 30

    var onClick: (() -> Void)?
    private let icon = NSImageView()
    private let label = NSTextField(labelWithString: "New tab")
    private var hovering = false { didSet { apply() } }

    override var isFlipped: Bool { true }
    override var mouseDownCanMoveWindow: Bool { false }

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        layer?.cornerRadius = 7
        layer?.cornerCurve = .continuous
        icon.image = NSImage(systemSymbolName: "plus", accessibilityDescription: nil)?
            .withSymbolConfiguration(.init(pointSize: 10, weight: .medium))
        label.font = .systemFont(ofSize: 12)
        addSubview(icon)
        addSubview(label)
        toolTip = "New Tab (⌘T)"
        apply()
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override func layout() {
        super.layout()
        icon.frame = NSRect(x: 7, y: (bounds.height - 14) / 2, width: 14, height: 14)
        label.frame = NSRect(x: 26, y: (bounds.height - 16) / 2, width: bounds.width - 30, height: 16)
    }

    private func apply() {
        let tint = hovering ? Theme.secondaryText : Theme.tertiaryText
        icon.contentTintColor = tint
        label.textColor = tint
        layer?.backgroundColor = (hovering ? Theme.hoverWash : .clear).cgColor
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(rect: bounds, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: self))
    }

    override func mouseEntered(with event: NSEvent) { hovering = true }
    override func mouseExited(with event: NSEvent) { hovering = false }
    override func mouseUp(with event: NSEvent) {
        hovering = false
        if bounds.contains(convert(event.locationInWindow, from: nil)) { onClick?() }
    }
    override func mouseDown(with event: NSEvent) {}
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
