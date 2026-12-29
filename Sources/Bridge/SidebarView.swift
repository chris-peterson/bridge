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
    static let headerHeight: CGFloat = 36
    /// Room under the last tab, clear of the window's bottom corner.
    static let bottomInset: CGFloat = 8
    static let inset: CGFloat = 8
    static let spacing: CGFloat = 2

    private let scroll = NSScrollView()
    private let document = FlippedView()
    /// At the top right of the tabs: an × that hides the pinned sidebar, or a pin that keeps
    /// the floating one open (SIDEBAR-07).
    private let pinButton = HoverButton()
    /// That button's key, shown beside it while ⌘ is held, as the tabs show theirs (SIDEBAR-10).
    private let pinHint = NSTextField(labelWithString: "⌘/")
    private let newTabRow = NewTabRow()
    private let nameField = NSTextField(labelWithString: "")
    private(set) var cards: [TabCardView] = []
    private var draggingCard: TabCardView?

    var onSelect: ((Int) -> Void)?
    var onClose: ((Int) -> Void)?
    var onDuplicate: ((Int) -> Void)?
    var onRename: ((Int) -> Void)?
    var onMove: ((Int, Int) -> Void)?
    var onNewTab: (() -> Void)?
    var onTogglePin: (() -> Void)?
    var onHover: ((Bool) -> Void)?
    var onRenameWorkspace: (() -> Void)?
    /// Set while a drag or a tab's context menu holds the sidebar open.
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
        nameField.toolTip = "Double-click to rename the workspace"
        addSubview(nameField)

        updateChrome()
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
        // The tooltip first: the symbol takes its accessibility description from it.
        pinButton.toolTip = floating ? "Pin Sidebar (⌘/)" : "Hide Sidebar (⌘/)"
        if floating {
            pinButton.symbol("pin", size: 12)
        } else {
            pinButton.symbol("xmark", size: 12, weight: .semibold)
        }
        pinButton.isOn = !floating
        needsLayout = true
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
        // The pin or × sits at the top right, level with the traffic lights and the name.
        let pinSize = NSSize(width: 26, height: 22)
        pinButton.frame = NSRect(x: bounds.width - Self.inset - pinSize.width, y: (nameStart.y - pinSize.height / 2).rounded(),
                                 width: pinSize.width, height: pinSize.height)
        let hintSize = (14 * TabCardView.textSize / 13).rounded()
        pinHint.font = .systemFont(ofSize: (TabCardView.textSize * 0.85).rounded(), weight: .regular)
        let hintWidth = ceil(pinHint.intrinsicContentSize.width)
        pinHint.frame = NSRect(x: pinButton.frame.minX - hintWidth, y: (nameStart.y - hintSize / 2).rounded(), width: hintWidth, height: hintSize)
        let nameEnd = pinHint.isHidden ? pinButton.frame.minX : pinHint.frame.minX
        nameField.frame = NSRect(x: nameStart.x, y: nameStart.y - 8, width: max(0, nameEnd - nameStart.x - 6), height: 16)

        let top = Self.headerHeight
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
        let commandHeld = models.first?.model.commandHeld ?? false
        newTabRow.commandHeld = commandHeld
        if pinHint.isHidden == commandHeld {
            pinHint.isHidden = !commandHeld
            needsLayout = true
        }
        if structural { layoutCards(animated: draggingCard != nil) }
    }

    private func makeCard(id: String) -> TabCardView {
        let card = TabCardView(tabID: id)
        card.onMouseDown = { [weak self] card, event in self?.mouseDown(on: card, event: event) }
        card.onClose = { [weak self] card in
            guard let self, let index = self.cards.firstIndex(of: card) else { return }
            self.onClose?(index)
        }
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
        let width = max(0, scroll.contentSize.width - Self.inset * 2)
        return NSRect(x: Self.inset, y: CGFloat(index) * (TabCardView.height + Self.spacing), width: width, height: TabCardView.height)
    }

    func layoutCards(animated: Bool) {
        var row = frame(forIndex: cards.count)
        row.size.height = NewTabRow.height
        let height = row.maxY + 8
        document.frame = NSRect(x: 0, y: 0, width: scroll.contentSize.width, height: max(height, scroll.contentSize.height))
        NSAnimationContext.runAnimationGroup { context in
            context.duration = animated ? 0.18 : 0
            context.allowsImplicitAnimation = animated
            for (index, card) in cards.enumerated() where card !== draggingCard {
                let target = frame(forIndex: index)
                if animated { card.animator().frame = target } else { card.frame = target }
            }
            if animated { newTabRow.animator().frame = row } else { newTabRow.frame = row }
        }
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
        document.scrollToVisible(frame(forIndex: index).insetBy(dx: 0, dy: -8))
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

    override func mouseEntered(with event: NSEvent) { onHover?(true) }
    override func mouseExited(with event: NSEvent) { onHover?(false) }

    @objc private func toggleClicked() { onTogglePin?() }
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
