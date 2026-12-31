import AppKit
import SwiftTerm

/// The pinned sidebar's right edge: drag to resize.
final class ResizeHandle: NSView {
    var onDrag: ((CGFloat) -> Void)?
    var onEnd: (() -> Void)?
    var onDoubleClick: (() -> Void)?

    override func resetCursorRects() { addCursorRect(bounds, cursor: .resizeLeftRight) }
    override var mouseDownCanMoveWindow: Bool { false }

    override func mouseDown(with event: NSEvent) {
        guard let window, let superview else { return }
        if event.clickCount == 2, let onDoubleClick { return onDoubleClick() }
        while let next = window.nextEvent(matching: [.leftMouseDragged, .leftMouseUp]) {
            if next.type == .leftMouseUp { break }
            onDrag?(superview.convert(next.locationInWindow, from: nil).x)
        }
        onEnd?()
    }
}

/// The window's backdrop: it drags the window from the gutters around the terminal card.
final class RootView: NSView {
    var onLayout: (() -> Void)?
    override var mouseDownCanMoveWindow: Bool { true }
    override func layout() {
        super.layout()
        onLayout?()
    }
}

/// One workspace: a window with its own sidebar of tabs. Bridge runs one per open workspace,
/// as VS Code runs one per folder.
@MainActor
final class WorkspaceWindowController: NSWindowController, NSWindowDelegate {
    static let gutter: CGFloat = 8
    static let railWidth: CGFloat = 12
    static let floatingInset: CGFloat = 6
    static let minimumSidebarWidth: CGFloat = 190
    static let maximumSidebarWidth: CGFloat = 440

    let workspaceID: String
    var name: String {
        didSet {
            window?.title = Self.title(for: name)
            if sidebar.workspaceName != nil { sidebar.workspaceName = name }
            updateNameOverlay()
            onNeedsSave?()
        }
    }
    /// True once the user named the workspace; until then the app names it (WorkspaceNaming).
    var named: Bool
    var onRenamed: (() -> Void)?
    let store = TabStore()
    private var style: TerminalStyle
    private var zellij: Zellij?

    private let root = RootView()
    private let backdrop = NSView()
    private let card = NSView()
    private let sidebarHost = NSView()
    private let sidebar = SidebarView(frame: .zero)
    private let rail = RailView()
    private let cornerZone = HoverZone()
    /// The top edge that brings in the Exit Full Screen button while in full screen (WORKSPACE-07).
    private let topEdge = HoverZone()
    private let exitFullScreen = FullScreenExitButton(frame: .zero)
    /// The terminal's top-right patch that brings in the calendar button (CALENDAR-11).
    private let calendarZone = HoverZone()
    private let calendarCorner = CalendarCornerButton(frame: .zero)
    private let calendarHint = KeyHintPill("⌘J")
    /// ⌘/ while ⌘ is held and the sidebar is hidden, where it would come in (SIDEBAR-10).
    private let pinHint = KeyHintPill("⌘/", symbol: "pin")
    private var calendarEnabled = false
    private var calendarHover = false
    private var calendarShown = false
    private var exitShown = false
    private var exitHideTimer: Timer?
    private let resizeHandle = ResizeHandle()
    private var panel: SidePanel?
    private var panelOpen = false
    /// The page the side panel opens on, known before the panel itself shows it.
    private var openPage: SidePanel.Page?
    /// The width the user dragged the side panel to; nil while it fits its page (CALENDAR-12).
    private(set) var panelWidth: CGFloat?
    /// The calendar page's widest row, as it measured it.
    private var calendarFitWidth: CGFloat?
    private let panelResizeHandle = ResizeHandle()
    static let minimumPanelWidth: CGFloat = 300
    /// The side panel's events and settings pages ask the app about sessions and settings.
    weak var panelHost: SidePanelHost?
    private let toast = ToastView()
    /// The tab or pane a key switched to, in the middle of it for a moment (SIDEBAR-04, TAB-20).
    private let jumpOverlay = ToastView(scale: 2)
    /// Whether that is a pane.
    private var jumpToPane = false
    /// Sets back the panes without the focus (TAB-19).
    /// The workspace's name over the card while the sidebar is hidden (WORKSPACE-05).
    private let nameOverlay = WorkspaceNameOverlay(frame: .zero)
    private var jumpShown = 0
    private var isResizingPane = false
    /// The jump overlay's own width, before it's fitted to the terminal.
    private var jumpWidth: CGFloat = 0
    private var search: TabSearchView?
    private var findBar: FindBar?
    /// The tab being found in, while the find field is open; it can outlast the selection.
    private var findTab: TabSession?
    /// What was last found here, ready to find again.
    private var lastFind = ""
    private var expose: ExposeView?
    /// Settings, over the terminal (SETTINGS-04).
    private var settingsCard: SettingsCard?
    /// Tabs ⌘W closed, newest last: their sessions ended but kept for zellij to resurrect, so
    /// ⇧⌘T can bring one back (SHORTCUT-03). Deleted when the workspace closes or Bridge quits,
    /// unless closing the only tab closed it, when they go to the app with the window.
    private var closedTabs: [ClosedTab] = []
    static let maxClosedTabs = 10
    /// Where closed tabs' sessions end, one at a time and shared by every window, so ⇧⌘T can
    /// wait for the session it reopens to be gone.
    private static let closingQueue = DispatchQueue(label: "bridge.closing", qos: .userInitiated)
    /// The tab selected before the one showing, which ⌘P highlights first (SEARCH-13).
    private(set) var previousTabID: String?
    private var currentTabID: String?
    private let devFrame: DevFrame? = Channel.current == .dev ? DevFrame() : nil

    /// The window's title: the workspace's name, marked DEV in Bridge Dev (BUILD-05), so the
    /// Window menu, Mission Control, and ⌘` tell the two apart too.
    static func title(for name: String) -> String {
        Channel.current == .dev ? "DEV · \(name)" : name
    }
    private let placeholder = NSTextField(labelWithString: "Starting zellij…")

    private(set) var pinned = true
    private(set) var sidebarWidth: CGFloat = 248
    private var revealed = false
    private var commandHeld = false
    /// The tab number typed so far with ⌘, while it waits for another digit (SHORTCUT-01).
    private var typedNumber: Int?
    private var numberTimer: Timer?
    private var revealTimer: Timer?
    private var hideTimer: Timer?
    private var keyMonitor: Any?
    private var paneTimer: Timer?
    private var paneCursor = 0
    /// beacon's sessions as last matched, for the session page to join to agent processes.
    private var beaconMatches: [BeaconMonitor.Match] = []
    private let paneQueue = DispatchQueue(label: "bridge.panes", qos: .utility)

    /// Called whenever something the state file records changes.
    var onNeedsSave: (() -> Void)?
    /// The window's close button: the app decides whether its sessions keep running (STATE-02).
    var onCloseRequest: ((WorkspaceWindowController) -> Void)?
    /// The workspace's last tab ended on its own, by `exit` in its last pane (STATE-04).
    var onLastTabEnded: ((WorkspaceWindowController) -> Void)?
    /// The user closed the workspace's only tab, which ⇧⌘T can still bring back (STATE-05).
    var onOnlyTabClosed: ((WorkspaceWindowController) -> Void)?
    /// Shortcuts that reach past this window, such as a new workspace.
    var onAppAction: ((TabAction, WorkspaceWindowController) -> Void)?

    init(workspaceID: String, name: String, named: Bool, placement: AppState.Window?, style: TerminalStyle) {
        self.workspaceID = workspaceID
        self.name = name
        self.named = named
        self.style = style
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 1280, height: 820),
            styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .hidden
        window.isMovableByWindowBackground = true
        window.appearance = NSAppearance(named: .darkAqua)
        window.minSize = NSSize(width: 560, height: 360)
        window.title = Self.title(for: name)
        window.tabbingMode = .disallowed
        window.collectionBehavior.insert(.fullScreenPrimary)
        super.init(window: window)
        window.delegate = self
        buildViews()
        bindStore()
        installKeyMonitor()
        if let placement {
            window.setFrame(from: placement.frame)
            opensFullScreen = placement.fullScreen
        } else {
            // A window with no frame of its own fills the screen the front window is on, less
            // the menu bar and the Dock.
            let front = NSApp.keyWindow ?? NSApp.windows.first(where: { $0.isVisible && $0 !== window })
            if let screen = front?.screen ?? NSScreen.main {
                window.setFrame(screen.visibleFrame, display: false)
            } else {
                window.center()
            }
        }
        restingFrame = window.frameDescriptor
    }

    /// The frame the window has out of full screen, the one to restore it to.
    private var restingFrame: String?
    private var inFullScreen = false
    /// Set from the saved placement; the window enters full screen once it's on screen.
    private var opensFullScreen = false

    /// Where the window sits, for the next launch to put it back.
    var placement: AppState.Window? {
        restingFrame.map { AppState.Window(frame: $0, fullScreen: inFullScreen) }
    }

    /// Enters full screen when the saved placement had it. Call once the window is showing.
    func enterSavedFullScreen() {
        guard opensFullScreen, let window, !window.styleMask.contains(.fullScreen) else { return }
        opensFullScreen = false
        window.toggleFullScreen(nil)
    }

    private func noteFrame() {
        guard !inFullScreen, let window, !window.styleMask.contains(.fullScreen) else { return }
        restingFrame = window.frameDescriptor
    }

    var stateEntry: AppState.Workspace {
        AppState.Workspace(
            id: workspaceID,
            name: name,
            named: named,
            selectedIndex: store.selectedIndex,
            sidebarPinned: pinned,
            sidebarWidth: Double(sidebarWidth),
            panelWidth: panelWidth.map(Double.init),
            frame: restingFrame,
            fullScreen: inFullScreen,
            tabs: store.tabs.map(\.stateEntry)
        )
    }

    /// Shows the workspace's name in the sidebar's header, above the tabs, or over the card
    /// while the sidebar is hidden (WORKSPACE-05).
    func setNameShown(_ shown: Bool) {
        sidebar.workspaceName = shown ? name : nil
        updateNameOverlay()
    }

    private func updateNameOverlay(animated: Bool = false) {
        let shown = sidebar.workspaceName != nil && !pinned && !revealed
        nameOverlay.text = sidebar.workspaceName ?? ""
        nameOverlay.frame = nameOverlayFrame
        guard shown != (!nameOverlay.isHidden && nameOverlay.alphaValue > 0) else { return }
        if shown { nameOverlay.isHidden = false }
        guard animated else {
            nameOverlay.alphaValue = shown ? 1 : 0
            nameOverlay.isHidden = !shown
            return
        }
        NSAnimationContext.runAnimationGroup({ context in
            context.duration = 0.16
            nameOverlay.animator().alphaValue = shown ? 1 : 0
        }, completionHandler: { [weak self] in
            MainActor.assumeIsolated {
                guard let self, self.nameOverlay.alphaValue == 0 else { return }
                self.nameOverlay.isHidden = true
            }
        })
    }

    /// Centered at the top of the card, just inside its edge, and below Bridge Dev's label,
    /// which sits on that edge (BUILD-05).
    private var nameOverlayFrame: NSRect {
        let width = min(card.frame.width - 40, nameOverlay.idealWidth)
        var top = card.frame.maxY - 6
        if devFrame != nil { top = min(top, root.bounds.maxY - DevFrame.border - DevFrame.labelHeight - 4) }
        return NSRect(x: (card.frame.midX - width / 2).rounded(), y: top - WorkspaceNameOverlay.height,
                      width: width, height: WorkspaceNameOverlay.height)
    }

    /// Stops the timers and the key monitor before the window goes.
    func teardown() {
        paneTimer?.invalidate()
        paneTimer = nil
        hideTimer?.invalidate()
        revealTimer?.invalidate()
        if let keyMonitor { NSEvent.removeMonitor(keyMonitor) }
        keyMonitor = nil
        panel?.stop()
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    // MARK: Views

    private func buildViews() {
        guard let window else { return }
        window.contentView = root
        root.wantsLayer = true
        root.onLayout = { [weak self] in self?.layoutRoot() }

        backdrop.wantsLayer = true
        backdrop.layer?.backgroundColor = (Channel.current == .dev ? Theme.devChrome : Theme.chrome).cgColor
        backdrop.autoresizingMask = [.width, .height]
        root.addSubview(backdrop)

        card.wantsLayer = true
        card.layer?.backgroundColor = Theme.background.cgColor
        card.layer?.cornerRadius = 10
        card.layer?.cornerCurve = .continuous
        card.layer?.masksToBounds = true
        card.layer?.borderWidth = 1
        card.layer?.borderColor = NSColor.white.withAlphaComponent(0.05).cgColor
        root.addSubview(card)

        placeholder.font = .systemFont(ofSize: 13)
        placeholder.textColor = Theme.tertiaryText
        placeholder.alignment = .center
        card.addSubview(placeholder)

        rail.onHover = { [weak self] inside in self?.railHover(inside) }
        root.addSubview(rail)
        cornerZone.onHover = { [weak self] inside in self?.cornerHover(inside) }
        topEdge.onHover = { [weak self] inside in self?.topEdgeHover(inside) }
        exitFullScreen.onHover = { [weak self] inside in self?.topEdgeHover(inside) }
        exitFullScreen.onClick = { [weak self] in self?.window?.toggleFullScreen(nil) }
        exitFullScreen.alphaValue = 0
        exitFullScreen.isHidden = true
        calendarZone.onHover = { [weak self] inside in self?.calendarCornerHover(inside) }
        calendarCorner.onClick = { [weak self] in self?.showPanel(.calendar) }
        calendarCorner.alphaValue = 0
        calendarCorner.isHidden = true

        sidebarHost.wantsLayer = true
        sidebarHost.layer?.shadowColor = NSColor.black.cgColor
        sidebarHost.layer?.shadowRadius = 18
        sidebarHost.layer?.shadowOffset = CGSize(width: 4, height: -4)
        sidebarHost.layer?.shadowOpacity = 0
        sidebar.autoresizingMask = [.width, .height]
        sidebarHost.addSubview(sidebar)
        root.addSubview(sidebarHost)

        resizeHandle.onDrag = { [weak self] x in
            guard let self else { return }
            self.sidebarWidth = min(max(Self.minimumSidebarWidth, x), Self.maximumSidebarWidth)
            self.layoutRoot()
        }
        resizeHandle.onEnd = { [weak self] in self?.onNeedsSave?() }
        resizeHandle.onDoubleClick = { [weak self] in
            guard let self else { return }
            self.sidebarWidth = min(max(Self.minimumSidebarWidth, self.sidebar.fittingWidth - SidebarView.seam), Self.maximumSidebarWidth)
            self.layoutRoot()
            self.onNeedsSave?()
        }
        root.addSubview(resizeHandle)

        toast.alphaValue = 0
        root.addSubview(toast)
        // Above the toast, which the panel sits below, so the panel's edge takes the drag.
        panelResizeHandle.onDrag = { [weak self] x in
            guard let self else { return }
            self.panelWidth = min(max(Self.minimumPanelWidth, self.root.bounds.width - x), self.panelLimit)
            self.layoutRoot()
        }
        panelResizeHandle.onEnd = { [weak self] in self?.onNeedsSave?() }
        panelResizeHandle.onDoubleClick = { [weak self] in
            self?.panelWidth = nil
            self?.layoutRoot()
            self?.onNeedsSave?()
        }
        root.addSubview(panelResizeHandle)
        jumpOverlay.alphaValue = 0
        root.addSubview(jumpOverlay)
        nameOverlay.isHidden = true
        root.addSubview(nameOverlay, positioned: .below, relativeTo: toast)
        // Last, so it sits over the card; it passes clicks through.
        root.addSubview(cornerZone)
        root.addSubview(topEdge)
        root.addSubview(calendarZone)
        root.addSubview(calendarCorner)
        calendarHint.isHidden = true
        root.addSubview(calendarHint)
        pinHint.isHidden = true
        root.addSubview(pinHint)
        if let devFrame { root.addSubview(devFrame) }
        root.addSubview(exitFullScreen)

        sidebar.onSelect = { [weak self] index in self?.store.select(index) }
        sidebar.onClose = { [weak self] index in self?.closeTab(index: index) }
        sidebar.onDuplicate = { [weak self] index in self?.duplicateTab(index: index) }
        sidebar.onRename = { [weak self] index in self?.rename(index: index) }
        sidebar.onMove = { [weak self] from, to in self?.store.move(from: from, to: to) }
        sidebar.onNewTab = { [weak self] in self?.newTab() }
        sidebar.onTogglePin = { [weak self] in self?.togglePinned() }
        sidebar.onHover = { [weak self] inside in self?.sidebarHover(inside) }
        sidebar.onOpenRow = { [weak self] row in
            guard let self else { return }
            self.root.addSubview(row, positioned: .above, relativeTo: self.resizeHandle)
        }
        sidebar.openLimit = { [weak self] in (self?.card.frame.maxX ?? 0) - 12 }
        sidebar.onRenameWorkspace = { [weak self] in self?.renameWorkspace() }
    }

    private func layoutRoot() {
        let full = root.bounds
        let panelWidth = panelOpen ? min(max(Self.minimumPanelWidth, panelWantedWidth), panelLimit) : 0
        panel?.isHidden = !panelOpen
        panel?.frame = NSRect(x: full.width - panelWidth, y: 0, width: panelWidth, height: full.height)
        panelResizeHandle.isHidden = !panelOpen
        panelResizeHandle.frame = NSRect(x: full.width - panelWidth - 3, y: 0, width: 7, height: full.height)
        // Everything else lays out as if the window ended where the panel starts.
        let bounds = NSRect(x: 0, y: 0, width: full.width - panelWidth, height: full.height)
        let gutter = panelOpen ? 2 : Self.gutter
        backdrop.frame = full
        resizeHandle.isHidden = !pinned
        cornerZone.isHidden = pinned
        if pinned {
            rail.isHidden = true
            sidebarHost.frame = NSRect(x: 0, y: 0, width: sidebarWidth + SidebarView.seam, height: bounds.height)
            resizeHandle.frame = NSRect(x: sidebarWidth - 3, y: 0, width: 7, height: bounds.height)
            card.frame = NSRect(x: sidebarWidth, y: Self.gutter, width: bounds.width - sidebarWidth - gutter, height: bounds.height - Self.gutter * 2)
        } else {
            rail.isHidden = false
            rail.frame = NSRect(x: 0, y: 0, width: Self.railWidth, height: bounds.height)
            cornerZone.frame = NSRect(x: 0, y: bounds.height - Self.cornerZoneSize.height, width: Self.cornerZoneSize.width, height: Self.cornerZoneSize.height)
            card.frame = NSRect(x: Self.railWidth, y: Self.gutter, width: bounds.width - Self.railWidth - gutter, height: bounds.height - Self.gutter * 2)
            sidebarHost.frame = floatingSidebarFrame(revealed: revealed)
        }
        sidebar.frame = sidebarHost.bounds
        placeTrafficLights()
        let content = terminalFrame
        for tab in store.tabs where tab.terminal.frame != content {
            tab.terminal.frame = content
        }
        placeholder.frame = NSRect(x: 0, y: card.bounds.midY - 10, width: card.bounds.width, height: 20)
        toast.frame = toastFrame(width: toast.frame.width)
        jumpOverlay.frame = jumpFrame(width: jumpWidth)
        nameOverlay.frame = nameOverlayFrame
        layoutSearch()
        layoutSettings()
        layoutFind()
        expose?.frame = full
        devFrame?.frame = full
        devFrame?.cardFrame = card.frame
        topEdge.isHidden = !inFullScreen
        calendarZone.isHidden = !calendarEnabled
        placeCalendarCorner()
        pinHint.frame = NSRect(x: card.frame.minX + Self.calendarCornerInset, y: card.frame.maxY - Self.calendarCornerInset - KeyHintPill.height,
                               width: pinHint.idealWidth, height: KeyHintPill.height)
        topEdge.frame = NSRect(x: 0, y: full.height - Self.topEdgeHeight, width: full.width, height: Self.topEdgeHeight)
        exitFullScreen.frame = exitFullScreenFrame
    }

    // MARK: Full screen

    /// How far down from the window's top edge the pointer brings in the Exit Full Screen
    /// button: the gutter above the terminal and a sliver of its first row.
    static let topEdgeHeight: CGFloat = 12

    /// Centered on the window, under the menu bar macOS slides in at the same edge.
    private var exitFullScreenFrame: NSRect {
        let full = root.bounds
        let width = exitFullScreen.fittingWidth, height = FullScreenExitButton.height
        let menuBar = NSApp.mainMenu?.menuBarHeight ?? 24
        return NSRect(x: ((full.width - width) / 2).rounded(), y: full.height - max(menuBar, 24) - 14 - height,
                      width: width, height: height)
    }

    private func topEdgeHover(_ inside: Bool) {
        guard inFullScreen else { return }
        if inside {
            exitHideTimer?.invalidate()
            showExitFullScreen(true)
        } else {
            scheduleExitHide(after: 0.8)
        }
    }

    /// Hides the button once the pointer has left the band from the top edge down to the
    /// button's bottom, the menu bar above the window included.
    private func scheduleExitHide(after delay: TimeInterval) {
        exitHideTimer?.invalidate()
        exitHideTimer = Timer.scheduledTimer(withTimeInterval: delay, repeats: false) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self, self.exitShown, let window = self.window else { return }
                let point = window.mouseLocationOutsideOfEventStream
                if self.inFullScreen && point.y >= self.exitFullScreen.frame.minY - 12 {
                    self.scheduleExitHide(after: 0.5)
                } else {
                    self.showExitFullScreen(false)
                }
            }
        }
    }

    private func showExitFullScreen(_ show: Bool) {
        guard show != exitShown else { return }
        exitShown = show
        if show {
            exitFullScreen.frame = exitFullScreenFrame
            exitFullScreen.isHidden = false
        }
        NSAnimationContext.runAnimationGroup({ context in
            context.duration = show ? 0.15 : 0.2
            exitFullScreen.animator().alphaValue = show ? 1 : 0
        }, completionHandler: { [weak self] in
            MainActor.assumeIsolated {
                guard let self, !self.exitShown else { return }
                self.exitFullScreen.isHidden = true
            }
        })
    }

    /// Shows or hides the Exit Full Screen button, since the debug hook can't move the pointer.
    func debugExitFullScreen(_ show: Bool) {
        exitHideTimer?.invalidate()
        showExitFullScreen(show)
    }

    private var terminalFrame: NSRect { card.bounds.insetBy(dx: 8, dy: 6) }

    /// Where the focused pane lies in the window while the selected tab is split.
    private var focusedPaneFrame: NSRect? {
        guard let tab = store.selected, tab.state == .running, let layout = tab.layout, layout.panes.count > 1,
              let pane = layout.focusedPane, let cell = tab.terminal.cellSize else { return nil }
        let frame = terminalFrame
        return root.convert(NSRect(
            x: frame.minX + CGFloat(pane.x) * cell.width, y: frame.maxY - CGFloat(pane.y + pane.rows) * cell.height,
            width: CGFloat(pane.columns) * cell.width, height: CGFloat(pane.rows) * cell.height
        ), from: card)
    }

    private func floatingSidebarFrame(revealed: Bool) -> NSRect {
        let inset = Self.floatingInset
        let x = revealed ? inset : -sidebarWidth - 24
        return NSRect(x: x, y: inset, width: sidebarWidth, height: root.bounds.height - inset * 2)
    }

    // MARK: Store

    private func bindStore() {
        store.onStructureChange = { [weak self] in
            self?.refreshSidebar()
            self?.onNeedsSave?()
        }
        store.onSelectionChange = { [weak self] in
            guard let self else { return }
            let id = self.store.selected?.id
            if id != self.currentTabID {
                if let current = self.currentTabID, self.store.tab(id: current) != nil { self.previousTabID = current }
                self.currentTabID = id
            }
            self.refreshSessionPage()
            self.showSelected()
            self.probePanes(selectedOnly: true)
            self.refreshSidebar()
            self.onNeedsSave?()
        }
        store.onTabChange = { [weak self] _ in
            self?.refreshSidebar()
            self?.onNeedsSave?()
        }
    }

    private func refreshSidebar() {
        let selected = store.selectedIndex
        let models = store.tabs.enumerated().map { index, tab in
            (id: tab.id, model: CardModel(
                lead: tab.lead,
                title: tab.title,
                subtitle: tab.subtitle,
                color: tab.beacon?.primary.color,
                selected: index == selected,
                hint: Shortcuts.hint(forIndex: index),
                commandHeld: commandHeld,
                extraSessions: max(0, (tab.beacon?.sessionCount ?? 1) - 1)
            ))
        }
        sidebar.update(models: models)
        rail.ticks = store.tabs.enumerated().map { index, tab in
            RailView.Tick(color: tab.beacon?.primary.color, selected: index == selected)
        }
    }

    private func showSelected() {
        guard let window else { return }
        let selected = store.selected
        if findTab !== selected { closeFind(refocus: false) }
        for tab in store.tabs {
            tab.terminal.isHidden = tab !== selected
            tab.isShowing = tab === selected
        }
        // With zellij running and no tab, the last one ended and the close question is up.
        placeholder.stringValue = zellij != nil && store.isEmpty ? "" : placeholder.stringValue
        placeholder.isHidden = selected != nil && zellij != nil
        if let selected {
            window.makeFirstResponder(selected.terminal)
            sidebar.scrollToCard(at: store.selectedIndex)
        }
    }

    // MARK: Tabs

    func setZellij(_ zellij: Zellij?) {
        self.zellij = zellij
        if zellij == nil {
            placeholder.stringValue = "zellij not found: reinstall Bridge with `just install`, or set BRIDGE_ZELLIJ"
            placeholder.textColor = BeaconColor.blocked.hue
        }
        placeholder.isHidden = zellij != nil && store.selected != nil
        guard zellij != nil, paneTimer == nil else { return }
        paneTimer = Timer.scheduledTimer(withTimeInterval: 3, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.probePanes() }
        }
    }

    /// Each tick asks zellij about the selected tab and one other, round-robin, whichever app is in
    /// front: enough to keep directories current (TAB-10) without a process per tab every few seconds.
    private func probePanes(selectedOnly: Bool = false) {
        guard let zellij else { return }
        var targets: [TabSession] = []
        if let selected = store.selected { targets.append(selected) }
        let others = store.tabs.filter { $0 !== store.selected }
        if !selectedOnly, !others.isEmpty {
            paneCursor = (paneCursor + 1) % others.count
            targets.append(others[paneCursor])
        }
        probe(targets, with: zellij)
    }

    /// Asks zellij about every tab's focused pane now, the selected one first, calling
    /// `updated` after each answer: search reads directories as it opens, and a tab whose
    /// directory changed since the last tick would otherwise be missed (SEARCH-06).
    func refreshPanes(updated: @escaping @MainActor () -> Void) {
        guard let zellij else { return }
        let others = store.tabs.filter { $0 !== store.selected }
        probe((store.selected.map { [$0] } ?? []) + others, with: zellij, updated: updated)
    }

    private func probe(_ targets: [TabSession], with zellij: Zellij, updated: (@MainActor () -> Void)? = nil) {
        for tab in targets where tab.state != .ended {
            let session = tab.sessionName, turn = tab.layoutTurn
            paneQueue.async {
                let panes = zellij.panes(session: session)
                DispatchQueue.main.async {
                    if let panes { tab.show(panes, asOf: turn) }
                    updated?()
                }
            }
        }
    }

    private func attach(_ tab: TabSession) {
        tab.terminal.frame = terminalFrame
        tab.terminal.autoresizingMask = []
        tab.terminal.isHidden = true
        card.addSubview(tab.terminal)
        tab.onClientExit = { [weak self] tab in self?.clientExited(tab) }
        tab.onLayout = { [weak self] tab, change in self?.layoutChanged(in: tab, change) }
    }

    func restore(_ entries: [AppState.Tab], selectedIndex: Int) {
        for entry in entries {
            let tab = TabSession(entry: entry, style: style)
            attach(tab)
            store.insert(tab, select: false)
        }
        store.select(min(max(0, selectedIndex), max(0, store.tabs.count - 1)), force: true)
        // Stagger the clients so a long restore doesn't start every server at once.
        for (offset, tab) in store.tabs.enumerated() {
            DispatchQueue.main.asyncAfter(deadline: .now() + Double(offset) * 0.08) { [weak self] in
                guard let self, let zellij = self.zellij, tab.state == .pending else { return }
                tab.start(with: zellij)
            }
        }
    }

    /// Adds tabs for live `bridge-*` sessions no tab claims, e.g. left by a crash.
    func adopt(sessions: [String]) {
        for name in sessions where store.tab(session: name) == nil {
            let id = String(name.dropFirst(Zellij.sessionPrefix.count))
            let tab = TabSession(id: id, sessionName: name, style: style)
            attach(tab)
            store.insert(tab, select: false)
            if let zellij { tab.start(with: zellij) }
        }
    }

    /// Opens after the last tab, or at `index`, in the current tab's directory unless given one.
    @discardableResult
    func newTab(in startDirectory: String? = nil, at index: Int? = nil) -> TabSession? {
        let directory = startDirectory ?? store.selected?.pane?.cwd
        let id = Zellij.newTabID()
        let tab = TabSession(id: id, sessionName: Zellij.sessionName(forTab: id), style: style)
        attach(tab)
        // At the end, beside the new tab row it's opened from (TAB-02).
        store.insert(tab, at: index)
        if let zellij { tab.start(with: zellij, in: directory) }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) { [weak self] in self?.probePanes(selectedOnly: true) }
        return tab
    }

    /// Opens a tab just below this one, in its focused pane's directory (TAB-17).
    func duplicateTab(index: Int) {
        guard store.tabs.indices.contains(index) else { return }
        let tab = store.tabs[index]
        tab.currentPaneDirectory { [weak self] directory in
            guard let self, let position = self.store.index(of: tab) else { return }
            self.newTab(in: directory ?? FileManager.default.homeDirectoryForCurrentUser.path, at: position + 1)
        }
    }

    /// ⌘W: closes the selected tab, asking first only while an agent runs in it, since ending
    /// the session ends the agent (SHORTCUT-03). ⇧⌘T brings it back, and its window when it
    /// was the only tab (STATE-05).
    func closeTab(index: Int? = nil) {
        let chosen = index.flatMap { store.tabs.indices.contains($0) ? store.tabs[$0] : nil }
        guard let window, let tab = chosen ?? store.selected else { return }
        let agent = tab.beacon != nil || ProcessInspector.tabsRunningAgents().contains(tab.id)
        guard agent else { return closeForReopen(tab) }
        let alert = NSAlert()
        alert.messageText = "Close “\(tab.title)”?"
        alert.informativeText = "An agent is running in it. ⇧⌘T reopens the tab with its panes and folders, but not the agent."
        alert.addButton(withTitle: "Close Tab").hasDestructiveAction = true
        alert.addButton(withTitle: "Cancel").keyEquivalent = "\u{1b}"
        alert.beginSheetModal(for: window) { [weak self] response in
            guard response == .alertFirstButtonReturn else { return }
            self?.closeForReopen(tab)
        }
    }

    /// Ends the tab's session but keeps zellij's resurrection data, and remembers the tab for
    /// ⇧⌘T; past `maxClosedTabs`, the oldest is deleted for good.
    private func closeForReopen(_ tab: TabSession) {
        // Its session may have ended by itself while the question was up.
        guard store.index(of: tab) != nil else { return }
        if findTab === tab { closeFind() }
        let entry = tab.stateEntry
        tab.markEnded()
        tab.terminal.terminate()
        tab.terminal.removeFromSuperview()
        store.remove(tab)
        closedTabs.append(ClosedTab(entry: entry, closed: Date()))
        let dropped = closedTabs.count > Self.maxClosedTabs ? closedTabs.removeFirst().entry.session : nil
        if let zellij {
            let session = entry.session
            Self.closingQueue.async {
                zellij.killSession(session)
                if let dropped { zellij.deleteSession(dropped) }
            }
        }
        if store.isEmpty { onOnlyTabClosed?(self) }
    }

    /// When ⌘W last closed a tab here that ⇧⌘T can still reopen.
    var lastTabClosed: Date? { closedTabs.last?.closed }

    /// Hands the closed tabs over as their window goes, so it doesn't delete their sessions.
    func takeClosedTabs() -> [ClosedTab] {
        defer { closedTabs = [] }
        return closedTabs
    }

    /// Reopens the last of `tabs` in a window reopened for it, the rest left for ⇧⌘T again.
    func restore(closed tabs: [ClosedTab]) {
        closedTabs = tabs
        reopenTab()
    }

    /// ⇧⌘T: the last tab ⌘W closed, back where new tabs go, its session resurrected with its
    /// panes in their folders (SHORTCUT-03).
    func reopenTab() {
        guard let zellij, let entry = closedTabs.popLast()?.entry else { NSSound.beep(); return }
        let tab = TabSession(entry: entry, style: style)
        attach(tab)
        store.insert(tab)
        Self.closingQueue.async {
            DispatchQueue.main.async { if tab.state == .pending { tab.start(with: zellij) } }
        }
        peek()
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) { [weak self] in self?.probePanes(selectedOnly: true) }
    }

    /// The closed tabs' sessions, which nothing can reopen once the workspace goes.
    private func deleteClosedTabs() -> [String] {
        takeClosedTabs().map(\.entry.session)
    }

    /// Removes a tab whose session ended on its own; when it was the last, the workspace goes
    /// with it (STATE-04).
    private func end(_ tab: TabSession) {
        tab.markEnded()
        tab.terminal.terminate()
        tab.terminal.removeFromSuperview()
        store.remove(tab)
        let session = tab.sessionName
        let zellij = self.zellij
        guard store.isEmpty else {
            if let zellij {
                DispatchQueue.global(qos: .utility).async { zellij.deleteSession(session) }
            }
            return
        }
        Log.info("last tab of workspace \(name) ended: closing it")
        DispatchQueue.global(qos: .utility).async { [weak self] in
            zellij?.deleteSession(session)
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                self.onLastTabEnded?(self)
            }
        }
    }

    /// The client left on its own: the user detached (the session lives) or quit zellij (it
    /// ended). A quitting server lingers for a moment, so look twice before calling it detached.
    private func clientExited(_ tab: TabSession) {
        if findTab === tab { closeFind() }
        guard let zellij else { return }
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            func alive() -> Bool {
                zellij.listSessions().contains { $0.name == tab.sessionName && !$0.exited }
            }
            Thread.sleep(forTimeInterval: 0.3)
            var detached = alive()
            if detached {
                Thread.sleep(forTimeInterval: 1.0)
                detached = alive()
            }
            DispatchQueue.main.async {
                guard let self, self.store.index(of: tab) != nil else { return }
                if detached {
                    tab.markDetached()
                } else {
                    self.end(tab)
                }
            }
        }
    }

    private func reattach(_ tab: TabSession) {
        guard let zellij, tab.state == .detached else { return }
        tab.terminal.feed(text: "\u{1b}[2J\u{1b}[H")
        tab.start(with: zellij)
    }

    /// Renaming happens on the session page: it opens on the tab with its name field ready to
    /// type in (TAB-08). A double-click on a tab and its Rename Tab… item both come here.
    func rename(index: Int? = nil) {
        if let index, store.tabs.indices.contains(index) { store.select(index) }
        guard store.selected != nil else { return }
        showPanel(.session)
        panel?.focusName()
    }

    /// The session page changed the tab's name or subtitle; empty returns it to its own.
    private func setTabText(tabID: String, field: String, value: String) {
        guard let tab = store.tabs.first(where: { $0.id == tabID }) else { return }
        let text = value.trimmingCharacters(in: .whitespacesAndNewlines)
        switch field {
        case "name": tab.customTitle = text.isEmpty ? nil : text
        case "subtitle": tab.customSubtitle = text.isEmpty ? nil : text
        default: return
        }
        refreshSessionPage()
    }

    func renameWorkspace() {
        guard let window else { return }
        let alert = NSAlert()
        alert.messageText = "Rename Workspace"
        alert.informativeText = "Leave it empty to number it again."
        let field = NSTextField(frame: NSRect(x: 0, y: 0, width: 260, height: 24))
        field.stringValue = named ? name : ""
        field.placeholderString = name
        alert.accessoryView = field
        alert.addButton(withTitle: "Rename")
        alert.addButton(withTitle: "Cancel").keyEquivalent = "\u{1b}"
        alert.window.initialFirstResponder = field
        alert.beginSheetModal(for: window) { [weak self] response in
            let name = field.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
            guard let self, response == .alertFirstButtonReturn else { return }
            self.named = !name.isEmpty
            if !name.isEmpty { self.name = name }
            self.onRenamed?()
        }
    }

    /// Ends every client so each session is left detached, waiting for the next launch.
    func detachAll(then done: @escaping () -> Void) {
        closeFind()
        let running = store.tabs.filter { $0.state == .running }
        running.forEach { $0.detachForQuit() }
        let closed = deleteClosedTabs()
        let zellij = self.zellij
        // Give the clients a moment to tell their servers they are leaving.
        let delay: UInt64 = running.isEmpty ? 0 : 350_000_000
        Task { @MainActor in
            if let zellij, !closed.isEmpty {
                await withCheckedContinuation { continuation in
                    DispatchQueue.global(qos: .userInitiated).async {
                        DispatchQueue.concurrentPerform(iterations: closed.count) { zellij.deleteSession(closed[$0]) }
                        continuation.resume()
                    }
                }
            }
            try? await Task.sleep(nanoseconds: delay)
            done()
        }
    }

    // MARK: Sidebar visibility

    func setPinned(_ value: Bool, width: CGFloat? = nil) {
        if let width { sidebarWidth = min(max(Self.minimumSidebarWidth, width), Self.maximumSidebarWidth) }
        pinned = value
        revealed = false
        sidebar.floating = !value
        sidebar.restingOffset = value ? .zero : NSPoint(x: Self.floatingInset, y: Self.floatingInset)
        rail.alphaValue = 1
        sidebarHost.layer?.shadowOpacity = 0
        setTrafficLightsHidden(!value)
        layoutRoot()
        refreshSidebar()
        updateNameOverlay()
        updateCalendarCorner()
    }

    /// A double-click on the pinned sidebar's edge, since the debug hook can't move the pointer.
    func debugFitSidebar() {
        guard pinned, let window,
              let event = NSEvent.mouseEvent(with: .leftMouseDown, location: resizeHandle.convert(NSPoint(x: 3, y: 200), to: nil), modifierFlags: [],
                                             timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber,
                                             context: nil, eventNumber: 0, clickCount: 2, pressure: 1) else { return }
        let target = window.contentView?.superview?.hitTest(event.locationInWindow)
        target?.mouseDown(with: event)
        Log.info("double-click on \(target.map { String(describing: type(of: $0)) } ?? "nothing"): sidebar \(sidebarWidth) wide")
    }

    func togglePinned() {
        setPinned(!pinned)
        onNeedsSave?()
    }

    private static let trafficLights: [NSWindow.ButtonType] = [.closeButton, .miniaturizeButton, .zoomButton]

    private func setTrafficLightsHidden(_ hidden: Bool) {
        for kind in Self.trafficLights {
            window?.standardWindowButton(kind)?.isHidden = hidden
        }
        if !hidden { placeTrafficLights() }
    }

    /// Where AppKit put each traffic light, and where we last moved it from there.
    private var trafficLightHomes: [NSWindow.ButtonType: (home: NSPoint, placed: NSPoint)] = [:]

    /// The floating sidebar sits inset from the window's corner, so the traffic lights move in
    /// with it: they keep the margin from its corner they have from the window's when pinned.
    private func placeTrafficLights() {
        guard let window else { return }
        let offset = pinned || inFullScreen ? 0 : Self.floatingInset
        var moved = false
        for kind in Self.trafficLights {
            guard let button = window.standardWindowButton(kind) else { continue }
            // A light that isn't where we left it was put back by AppKit, which lays the
            // titlebar out again after a resize or full screen: that spot is its home now.
            let current = button.frame.origin
            let home = trafficLightHomes[kind].flatMap { $0.placed == current ? $0.home : nil } ?? current
            // The titlebar isn't flipped: down is a smaller y.
            let target = NSPoint(x: home.x + offset, y: home.y - offset)
            trafficLightHomes[kind] = (home, target)
            if current != target {
                button.setFrameOrigin(target)
                moved = true
            }
        }
        // The workspace's name and the pin line up with the lights.
        if moved { sidebar.needsLayout = true }
    }

    /// The top-left patch that shows the traffic lights while the sidebar is hidden: wide
    /// enough to land on without aiming, short enough to leave the terminal's first row alone.
    static let cornerZoneSize = NSSize(width: 120, height: 44)

    private func cornerHover(_ inside: Bool) {
        guard !pinned, !revealed else { return }
        setTrafficLightsHidden(!inside)
    }

    private func railHover(_ inside: Bool) {
        guard !pinned else { return }
        if inside {
            hideTimer?.invalidate()
            revealTimer?.invalidate()
            revealTimer = Timer.scheduledTimer(withTimeInterval: 0.07, repeats: false) { [weak self] _ in
                MainActor.assumeIsolated { self?.reveal(true) }
            }
        } else if !revealed {
            revealTimer?.invalidate()
        }
    }

    private func sidebarHover(_ inside: Bool) {
        guard !pinned, revealed else { return }
        if inside {
            hideTimer?.invalidate()
        } else {
            scheduleHide(after: 0.35)
        }
    }

    private func scheduleHide(after delay: TimeInterval) {
        hideTimer?.invalidate()
        hideTimer = Timer.scheduledTimer(withTimeInterval: delay, repeats: false) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self, !self.pinned, self.revealed else { return }
                if self.sidebar.isInteracting || self.window?.attachedSheet != nil || self.mouseInsideSidebar {
                    self.scheduleHide(after: 0.35)
                } else {
                    self.reveal(false)
                }
            }
        }
    }

    private var mouseInsideSidebar: Bool {
        guard let window else { return false }
        let point = window.mouseLocationOutsideOfEventStream
        return sidebarHost.frame.insetBy(dx: -4, dy: -4).contains(point) || rail.frame.contains(point) || sidebar.openRowContains(point)
    }

    private func reveal(_ show: Bool) {
        guard !pinned, show != revealed else { return }
        revealed = show
        if show { setTrafficLightsHidden(false) } else { sidebar.closeRow() }
        updateNameOverlay(animated: true)
        updateCalendarCorner()
        let target = floatingSidebarFrame(revealed: show)
        sidebarHost.layer?.shadowOpacity = 0.45
        NSAnimationContext.runAnimationGroup({ context in
            context.duration = show ? 0.2 : 0.16
            context.timingFunction = CAMediaTimingFunction(name: show ? .easeOut : .easeIn)
            sidebarHost.animator().frame = target
            // The jump overlay stays centered on what the sidebar leaves of the terminal.
            jumpOverlay.animator().frame = jumpFrame(width: jumpWidth)
            // The rail would peek out past the panel's edge.
            rail.animator().alphaValue = show ? 0 : 1
        }, completionHandler: { [weak self] in
            MainActor.assumeIsolated {
                guard let self, !self.pinned else { return }
                if !self.revealed {
                    self.setTrafficLightsHidden(true)
                    self.sidebarHost.layer?.shadowOpacity = 0
                } else if !self.mouseInsideSidebar {
                    self.scheduleHide(after: 0.5)
                }
            }
        })
    }

    func debugReveal(_ show: Bool) {
        hideTimer?.invalidate()
        reveal(show)
        hideTimer?.invalidate()
    }

    /// The pointer-driven states, for the debug hook, which has no pointer.
    func debugPointer(command: Bool) {
        commandHeld = command
        refreshSidebar()
        updateCalendarCorner()
        panel?.setCommandHeld(command)
        settingsCard?.page.setCommandHeld(command)
    }

    /// Says where the keyboard went, in the middle of the terminal for a moment: the tab with its
    /// shortcut and, while it's split, the pane's, whether the sidebar shows or not. Leaves a
    /// hidden sidebar hidden.
    private func peek(toPane: Bool = false) {
        // In the middle, it would land on whatever covers the terminal.
        guard let tab = store.selected, !settingsOpen, !searchOpen, !exposeOpen else { return }
        jumpToPane = toPane
        nameJump(tab)
        jumpShown += 1
        let shown = jumpShown
        jumpOverlay.layer?.removeAllAnimations()
        jumpOverlay.alphaValue = 1
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.1) { [weak self] in
            guard let self, self.jumpShown == shown else { return }
            NSAnimationContext.runAnimationGroup { $0.duration = 0.3; self.jumpOverlay.animator().alphaValue = 0 }
        }
    }

    private func nameJump(_ tab: TabSession) {
        jumpWidth = jumpOverlay.show(
            tab.title,
            leadingKey: Shortcuts.hint(forIndex: store.selectedIndex),
            key: tab.state == .running ? tab.layout?.focusedNumber.flatMap(Shortcuts.hint(forPane:)) : nil
        )
        jumpOverlay.frame = jumpFrame(width: jumpWidth)
    }

    /// A switch to a pane says so in that pane, and one closing to leave a single pane as a
    /// switch to the tab does; neither when a click made it: the pointer is already there.
    private func layoutChanged(in tab: TabSession, _ change: PaneChange) {
        guard tab === store.selected else { return }
        // The tab's title and the panes' places follow the focus.
        if jumpOverlay.alphaValue > 0 { nameJump(tab) }
        guard change != .moved, ProcessInfo.processInfo.systemUptime - tab.terminal.lastPress > 0.7 else { return }
        peek(toPane: change == .switched)
    }

    /// Centered on the pane it's about, or on the terminal; past a narrow pane's edges rather than
    /// cut short, but never past the terminal's.
    private func jumpFrame(width: CGFloat) -> NSRect {
        let card = uncoveredCard
        var target = card
        if jumpToPane, let pane = focusedPaneFrame {
            let shown = target.intersection(pane)
            if !shown.isEmpty { target = shown }
        }
        let width = max(0, min(card.width - 40, width)), height = jumpOverlay.height
        let x = min(max(card.minX + 20, target.midX - width / 2), card.maxX - 20 - width)
        return NSRect(x: x.rounded(), y: (target.midY - height / 2).rounded(), width: width, height: height)
    }

    /// The part of the card the sidebar leaves in view: all of it, unless a hidden sidebar has
    /// slid in over its left edge on a hover.
    private var uncoveredCard: NSRect {
        guard !pinned, revealed else { return card.frame }
        let left = min(max(card.frame.minX, floatingSidebarFrame(revealed: true).maxX), card.frame.maxX)
        return NSRect(x: left, y: card.frame.minY, width: card.frame.maxX - left, height: card.frame.height)
    }

    // MARK: Keyboard

    /// Types a digit of a tab's number: selects at once, or waits `TabNumber.wait` for the
    /// next digit when the number so far begins a longer one (SHORTCUT-01).
    func typeNumber(_ digit: Int) {
        numberTimer?.invalidate()
        numberTimer = nil
        let (numbers, typed) = TabNumber.type(digit, after: typedNumber, count: store.tabs.count)
        typedNumber = typed
        for number in numbers { perform(.select(number - 1)) }
        guard let typed else { return }
        // Exposé stays up while a number waits, its highlight on the tab typed so far.
        expose?.highlightFront(index: typed - 1)
        numberTimer = Timer.scheduledTimer(withTimeInterval: TabNumber.wait, repeats: false) { [weak self] _ in
            MainActor.assumeIsolated { self?.finishNumber() }
        }
    }

    /// Selects the tab number waiting for another digit, if one is.
    private func finishNumber() {
        numberTimer?.invalidate()
        numberTimer = nil
        guard let typed = typedNumber else { return }
        typedNumber = nil
        perform(.select(typed - 1))
    }

    private func installKeyMonitor() {
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .flagsChanged]) { [weak self] event in
            // Local monitors run on the main thread, inside the app's event dispatch.
            nonisolated(unsafe) let event = event
            let consumed = MainActor.assumeIsolated { self?.consumes(event) ?? false }
            return consumed ? nil : event
        }
    }

    /// True when the event is a Bridge shortcut, which the terminal must not also see.
    private func consumes(_ event: NSEvent) -> Bool {
        guard let window, event.window === window, window.attachedSheet == nil, NSApp.modalWindow == nil else {
            return false
        }
        if event.type == .flagsChanged {
            let held = event.modifierFlags.contains(.command)
            if held != commandHeld {
                commandHeld = held
                refreshSidebar()
                updateCalendarCorner()
                panel?.setCommandHeld(held)
                settingsCard?.page.setCommandHeld(held)
            }
            // Letting go of ⌘ ends a tab number without waiting out the rest.
            if !held { finishNumber() }
            return false
        }
        // A tab number waiting for its next digit takes ⌘0 too, which is otherwise the font's;
        // any other key ends the number first.
        if typedNumber != nil {
            if event.modifierFlags.intersection([.command, .shift, .option, .control]) == [.command],
               let digit = Shortcuts.digit(keyCode: event.keyCode) {
                typeNumber(digit)
                return true
            }
            finishNumber()
        }
        if !searchOpen, !findOpen, let tab = store.selected, tab.state == .detached, event.keyCode == 36 || event.keyCode == 76,
           event.modifierFlags.intersection([.command, .option, .control]).isEmpty {
            reattach(tab)
            return true
        }
        guard let action = Shortcuts.action(keyCode: event.keyCode, modifiers: event.modifierFlags) else {
            guard startsFind(event) else { return false }
            showFind()
            return true
        }
        // Any other shortcut puts Exposé away first, then does what it does here; a tab's
        // number puts it away once the number is typed (EXPOSE-05).
        if exposeOpen, action != .expose, !action.isNumber { closeExpose() }
        // While search is open, ⌘T and ⌘N open the highlighted result's directory (SEARCH-08).
        if searchOpen, let search, action == .newTab || action == .newWorkspace {
            search.chooseHighlighted(action == .newTab ? .newTab : .newWorkspace)
            return true
        }
        perform(action)
        return true
    }

    func perform(_ action: TabAction) {
        switch action {
        case .select(let index):
            guard store.tabs.indices.contains(index) else { NSSound.beep(); return }
            closeExpose()
            store.select(index)
            peek()
        case .number(let digit):
            typeNumber(digit)
        case .next:
            store.selectNext()
            peek()
        case .previous:
            store.selectPrevious()
            peek()
        case .newTab:
            newTab()
        case .closeTab:
            closeTab()
        case .toggleSidebar:
            togglePinned()
        case .splitRight:
            split(.right)
        case .splitDown:
            split(.down)
        case .nextPaneOrTab:
            stepPaneOrTab(next: true)
        case .previousPaneOrTab:
            stepPaneOrTab(next: false)
        case .focusPane(let direction):
            moveFocus(direction)
        case .selectPane(let number):
            selectPane(number)
        case .resizePane(let direction):
            resizePane(direction)
        case .clearScrollback:
            clearScrollback()
        case .find:
            showFind()
        case .findNext:
            stepFind(older: true)
        case .findPrevious:
            stepFind(older: false)
        case .renameTab:
            rename()
        case .renameWorkspace:
            renameWorkspace()
        case .reopenTab, .newWorkspace, .searchTabs, .searchCommands, .expose, .fontBigger, .fontSmaller, .fontReset:
            onAppAction?(action, self)
        case .toggleSettings:
            toggleSettings()
        case .toggleSession:
            togglePanel(.session)
        case .toggleCalendar:
            togglePanel(.calendar)
        }
    }

    // MARK: Side panel

    var panelPage: SidePanel.Page? { panelOpen ? openPage : nil }

    /// The panel takes at most half the window, and leaves the terminal at least 420 points.
    private var panelLimit: CGFloat {
        let width = root.bounds.width
        return min((width / 2).rounded(), max(0, width - 420))
    }

    /// The width the user dragged the panel to, else the calendar's widest row on the calendar
    /// page, else room for a session id (SESSION-07).
    private var panelWantedWidth: CGFloat {
        if let panelWidth { return panelWidth }
        if openPage == .calendar, let calendarFitWidth { return calendarFitWidth }
        return SidePanel.width(zoom: SidePanel.zoom)
    }

    /// Restores the width the user last dragged the panel to, nil to fit each page.
    func setPanelWidth(_ width: CGFloat?) {
        panelWidth = width.map { max(Self.minimumPanelWidth, $0) }
        layoutRoot()
    }

    /// Opens the side panel on `page`, or closes it when it's already showing that page.
    func togglePanel(_ page: SidePanel.Page) {
        if panelPage == page { closePanel() } else { showPanel(page) }
    }

    func showPanel(_ page: SidePanel.Page) {
        // Settings has its own card over the terminal, not a page of the panel.
        if page == .settings { return showSettings() }
        let panel = self.panel ?? makePanel()
        panelOpen = true
        openPage = page
        layoutRoot()
        // Shown after layout, so the panel is visible when its filter takes the keyboard.
        panel.show(page)
        updateCalendarCorner()
    }

    func closePanel() {
        panelOpen = false
        openPage = nil
        layoutRoot()
        updateCalendarCorner()
        if let selected = store.selected { window?.makeFirstResponder(selected.terminal) }
    }

    /// The session page: the selected tab, and each agent running in its panes with what beacon
    /// says it's on and what rig loaded into it (SESSION-02, SESSION-03).
    func refreshSessionPage() {
        guard panelPage == .session, let tab = store.selected else { return }
        let tabID = tab.id, session = tab.sessionName
        paneQueue.async { [weak self] in
            let agents = ProcessInspector.agents(tabID: tabID, session: session)
            DispatchQueue.main.async {
                guard let self, self.panelPage == .session, self.store.selected?.id == tabID else { return }
                let byTTY = Dictionary(self.beaconMatches.map { ($0.tty, $0) }, uniquingKeysWith: { a, _ in a })
                let snapshot = TabInfoSnapshot(
                    tabID: tabID,
                    title: tab.title,
                    name: tab.customTitle ?? "",
                    ownTitle: tab.ownTitle,
                    subtitle: tab.customSubtitle ?? "",
                    ownSubtitle: tab.ownSubtitle,
                    session: session,
                    folder: tab.pane?.cwd,
                    workspace: self.name,
                    agents: agents.map { agent in
                        let match = byTTY[agent.tty]
                        return TabInfoSnapshot.Agent(
                            tool: agent.tool,
                            pid: agent.pid,
                            tty: agent.tty,
                            project: match?.snapshot.project,
                            task: match?.snapshot.line2,
                            status: match?.snapshot.color.rawValue,
                            sessionID: match?.claudeSessionID,
                            rig: agent.rig
                        )
                    }
                )
                self.panel?.showSession(snapshot)
            }
        }
    }

    private func makePanel() -> SidePanel {
        let panel = SidePanel(frame: .zero)
        panel.host = panelHost
        panel.onClose = { [weak self] in self?.closePanel() }
        panel.onSessionRequest = { [weak self] in self?.refreshSessionPage() }
        panel.onTabText = { [weak self] tabID, field, value in self?.setTabText(tabID: tabID, field: field, value: value) }
        panel.onCalendarWidth = { [weak self] width in
            guard let self, width != self.calendarFitWidth else { return }
            self.calendarFitWidth = width
            if self.panelPage == .calendar, self.panelWidth == nil { self.layoutRoot() }
        }
        panel.onFocusTerminal = { [weak self] in
            if let selected = self?.store.selected { self?.window?.makeFirstResponder(selected.terminal) }
        }
        root.addSubview(panel, positioned: .below, relativeTo: toast)
        self.panel = panel
        return panel
    }

    /// Lets the calendar button come in as config.kdl turns the calendar page on or off.
    func setCalendarEnabled(_ enabled: Bool) {
        guard enabled != calendarEnabled else { return }
        calendarEnabled = enabled
        layoutRoot()
        updateCalendarCorner()
    }

    /// Counts down to a meeting on the calendar button while its page is unseen (CALENDAR-09).
    func setCalendarCountdown(_ countdown: JoinWindow.Countdown?) {
        guard countdown != calendarCorner.countdown else { return }
        calendarCorner.countdown = countdown
        placeCalendarCorner()
        updateCalendarCorner()
    }

    private func placeCalendarCorner() {
        let size = NSSize(width: calendarCorner.idealWidth, height: CalendarCornerButton.height)
        calendarCorner.frame = NSRect(origin: NSPoint(x: card.frame.maxX - Self.calendarCornerInset - size.width,
                                                      y: card.frame.maxY - Self.calendarCornerInset - size.height), size: size)
        let hintWidth = calendarHint.idealWidth
        calendarHint.frame = NSRect(x: calendarCorner.frame.minX - 6 - hintWidth,
                                    y: (calendarCorner.frame.midY - KeyHintPill.height / 2).rounded(), width: hintWidth, height: KeyHintPill.height)
        // Large text can take the button past the patch, and it has to stay while pointed at.
        let zone = NSSize(width: max(Self.calendarZoneSize.width, size.width + Self.calendarCornerInset),
                          height: max(Self.calendarZoneSize.height, size.height + Self.calendarCornerInset))
        calendarZone.frame = NSRect(x: card.frame.maxX - zone.width, y: card.frame.maxY - zone.height, width: zone.width, height: zone.height)
    }

    /// Opens the calendar on a meeting that started without the user, leaving the keyboard where
    /// it is (CALENDAR-13). False when there's no window to see it in.
    func callToMeetings(_ ids: Set<String>) -> Bool {
        guard let window, window.isVisible, !window.isMiniaturized else { return false }
        showPanel(.calendar)
        panel?.callToMeetings(ids)
        return true
    }

    /// The patch over the terminal's top right that brings in the calendar button: as wide as
    /// the one that brings back the traffic lights, and as short.
    static let calendarZoneSize = cornerZoneSize
    static let calendarCornerInset: CGFloat = 10

    private func calendarCornerHover(_ inside: Bool) {
        calendarHover = inside
        updateCalendarCorner()
    }

    /// The calendar button shows while the pointer is in the corner, while a meeting is
    /// starting, and while ⌘ is held, with its key beside it; never while the calendar page is
    /// open, which closes from its own ×.
    private func updateCalendarCorner() {
        let show = calendarEnabled && panelPage != .calendar && (calendarHover || calendarCorner.countdown != nil || commandHeld)
        calendarHint.isHidden = !(show && commandHeld)
        pinHint.isHidden = !(commandHeld && !pinned && !revealed)
        guard show != calendarShown else { return }
        calendarShown = show
        if show { calendarCorner.isHidden = false }
        NSAnimationContext.runAnimationGroup({ context in
            context.duration = show ? 0.12 : 0.16
            calendarCorner.animator().alphaValue = show ? 1 : 0
        }, completionHandler: { [weak self] in
            MainActor.assumeIsolated {
                guard let self, !self.calendarShown else { return }
                self.calendarCorner.isHidden = true
            }
        })
    }

    /// The pointer in the calendar's corner, for the debug hook, which has no pointer.
    func debugCalendarHover(_ inside: Bool) { calendarCornerHover(inside) }

    func refreshPanel(settings: Bool = false, sessions: Bool = false) {
        if settings, settingsOpen { settingsCard?.page.refreshSettings() }
        guard let panel, panelOpen else { return }
        if settings {
            panel.refreshSettings()
            panel.refreshCalendar()
        }
        if sessions { panel.refreshSessions() }
    }

    /// For the debug hook.
    func debugPanel(open index: Int?) { panel?.debugOpen(index) }
    func debugPanel(evaluate script: String) { (settingsOpen ? settingsCard?.page : panel)?.debugEvaluate(script) }
    func debugPanel(snapshot url: URL) {
        if settingsOpen, let settingsCard { return settingsCard.page.debugSnapshot(to: url) }
        panel?.debugSnapshot(to: url)
    }

    // MARK: Settings

    var settingsOpen: Bool { settingsCard.map { !$0.isHidden } ?? false }

    /// ⌘,: shows settings over the terminal, or puts it away when it's showing.
    func toggleSettings() {
        if settingsOpen { closeSettings() } else { showSettings() }
    }

    func showSettings() {
        closeSearch()
        let card = settingsCard ?? makeSettingsCard()
        card.isHidden = false
        layoutSettings()
        card.page.applyZoom()
        card.page.setCommandHeld(commandHeld)
        card.page.show(.settings)
    }

    func closeSettings() {
        guard let settingsCard, !settingsCard.isHidden else { return }
        settingsCard.isHidden = true
        if let selected = store.selected { window?.makeFirstResponder(selected.terminal) }
    }

    private func makeSettingsCard() -> SettingsCard {
        let card = SettingsCard(frame: .zero)
        card.isHidden = true
        card.page.host = panelHost
        card.page.onClose = { [weak self] in self?.closeSettings() }
        card.page.onFocusTerminal = { [weak self] in self?.closeSettings() }
        root.addSubview(card, positioned: .above, relativeTo: toast)
        settingsCard = card
        return card
    }

    private func layoutSettings() {
        guard let settingsCard, !settingsCard.isHidden else { return }
        settingsCard.frame = SettingsCard.frame(over: card.frame)
    }

    /// A new font from settings, for every tab now and every tab to come.
    func applyStyle(_ style: TerminalStyle) {
        self.style = style
        for tab in store.tabs { style.apply(to: tab.terminal) }
        sidebar.restyleCards()
        calendarCorner.restyle()
        calendarHint.restyle()
        pinHint.restyle()
        panel?.applyZoom()
        settingsCard?.page.applyZoom()
        layoutRoot()
    }

    /// ⌘D and ⇧⌘D, as in iTerm2: a new pane beside or below the focused one, in its directory.
    func split(_ direction: Zellij.SplitDirection) {
        guard let zellij, let tab = store.selected, tab.state == .running else {
            NSSound.beep()
            return
        }
        closeFind()
        let session = tab.sessionName
        paneQueue.async {
            let cwd = zellij.focusedPane(session: session)?.cwd
            zellij.split(session: session, direction: direction, cwd: cwd)
        }
    }

    /// ⌘] and ⌘[: the next or previous pane of the selected tab, or the next or previous tab
    /// when it has no other pane to go to (SHORTCUT-12). zellij is asked at each press, since
    /// the panes may have changed since the last probe, and the tab is read when the press's
    /// turn comes, so a quick second press acts on the tab the first one reached.
    func stepPaneOrTab(next: Bool) {
        closeFind()
        guard let zellij else { return perform(next ? .next : .previous) }
        paneQueue.async { [weak self] in
            let tab = DispatchQueue.main.sync { MainActor.assumeIsolated { self?.store.selected } }
            guard let tab else { return }
            let session = DispatchQueue.main.sync { MainActor.assumeIsolated { tab.state == .running ? tab.sessionName : nil } }
            if let session, zellij.panesInReach(session: session) > 1 {
                return zellij.focusPane(session: session, next: next)
            }
            DispatchQueue.main.sync {
                MainActor.assumeIsolated {
                    guard let self, self.store.selected === tab else { return }
                    self.perform(next ? .next : .previous)
                }
            }
        }
    }

    /// The next or previous pane of the selected tab, from the Tab menu.
    func focusPane(next: Bool) {
        guard let zellij, let tab = store.selected, tab.state == .running else { return }
        closeFind()
        let session = tab.sessionName
        paneQueue.async { zellij.focusPane(session: session, next: next) }
    }

    /// ⌥⌘ arrows: the pane beside the focused one (SHORTCUT-12).
    func moveFocus(_ direction: Zellij.Direction) {
        guard let zellij, let tab = store.selected, tab.state == .running else { return }
        closeFind()
        let session = tab.sessionName
        paneQueue.async { zellij.moveFocus(session: session, direction: direction) }
    }

    /// ⌥⌘ and a digit: the pane with that number (SHORTCUT-12).
    func selectPane(_ number: Int) {
        guard let tab = store.selected, tab.state == .running, let layout = tab.layout,
              layout.panes.count > 1, number <= layout.panes.count else { NSSound.beep(); return }
        let pane = layout.numbered[number - 1]
        // A click on the focused pane would go to its program.
        guard pane.id != layout.focused else { return peek(toPane: true) }
        guard let click = layout.click(on: pane) else { NSSound.beep(); return }
        closeFind()
        tab.terminal.send(txt: click)
    }

    /// ⌃⌘ arrows: moves the focused pane's divider that way (SHORTCUT-17). A held key repeats
    /// faster than zellij may answer, so a press that finds one under way is dropped, and the
    /// divider stops when the key comes up.
    func resizePane(_ direction: Zellij.Direction) {
        guard let zellij, let tab = store.selected, tab.state == .running, !isResizingPane else { return }
        closeFind()
        isResizingPane = true
        let session = tab.sessionName
        paneQueue.async { [weak self] in
            zellij.resizePane(session: session, direction: direction)
            DispatchQueue.main.async {
                self?.isResizingPane = false
                tab.trackPanes()
            }
        }
    }

    /// ⌘K: clears the focused pane, its scrollback with it (SHORTCUT-13).
    func clearScrollback() {
        guard let zellij, let tab = store.selected, tab.state == .running else { NSSound.beep(); return }
        closeFind()
        let session = tab.sessionName
        paneQueue.async { zellij.clear(session: session) }
    }

    /// The focused pane's scrollback in the user's editor, from the Tab menu (SHORTCUT-13).
    func editScrollback() {
        guard let zellij, let tab = store.selected, tab.state == .running else { NSSound.beep(); return }
        closeFind()
        let session = tab.sessionName
        paneQueue.async { zellij.editScrollback(session: session) }
    }

    // MARK: Find

    var findOpen: Bool { findTab != nil }

    /// ⌘F: a field over the terminal that finds in the focused pane (SHORTCUT-13), holding what
    /// was last found, selected, so typing replaces it.
    func showFind() {
        if findOpen, let editor = findBar?.field.currentEditor() { return editor.selectAll(nil) }
        guard let tab = store.selected, tab.canFind else { NSSound.beep(); return }
        closeSearch()
        closeSettings()
        let bar = findBar ?? makeFindBar()
        bar.field.stringValue = lastFind
        bar.isHidden = false
        findTab = tab
        layoutFind()
        tab.find(lastFind)
        window?.makeFirstResponder(bar.field)
    }

    /// Return and ⌘G go up, to the match before: a search starts at the bottom, where the
    /// newest output is.
    private func stepFind(older: Bool) {
        if !findOpen { showFind() }
        findTab?.stepFind(older: older)
    }

    /// Ends the search. Escape goes back to the bottom of the pane; anything else, such as a
    /// click to select what was found, leaves the pane where it is.
    func closeFind(atBottom: Bool = false, refocus: Bool = true) {
        guard let tab = findTab else { return }
        // First, since hiding the field ends its editing, which comes back here.
        findTab = nil
        tab.endFind(atBottom: atBottom)
        findBar?.isHidden = true
        if refocus, let selected = store.selected { window?.makeFirstResponder(selected.terminal) }
    }

    /// `/` finds, as in vim and less, but only while the pane is scrolled back: at the bottom it
    /// starts paths in the shell and commands in Claude Code.
    private func startsFind(_ event: NSEvent) -> Bool {
        guard event.characters == "/", event.modifierFlags.intersection([.command, .option, .control]).isEmpty,
              let tab = store.selected, tab.canFind, tab.scrolledBack else { return false }
        return window?.firstResponder === tab.terminal
    }

    private func makeFindBar() -> FindBar {
        let bar = FindBar(frame: .zero)
        bar.isHidden = true
        bar.onText = { [weak self] text in
            self?.lastFind = text
            self?.findTab?.find(text)
        }
        bar.onStep = { [weak self] older in self?.stepFind(older: older) }
        bar.onFinish = { [weak self] in self?.closeFind(atBottom: true) }
        bar.onLeave = { [weak self] in self?.closeFind(refocus: false) }
        root.addSubview(bar, positioned: .below, relativeTo: toast)
        findBar = bar
        return bar
    }

    /// In the card's top right, clear of the calendar button and its key, which ⌘G brings in.
    private func layoutFind() {
        guard let findBar, !findBar.isHidden else { return }
        let right = calendarEnabled ? calendarHint.frame.minX - 6 : card.frame.maxX - Self.calendarCornerInset
        let width = min(FindBar.width, right - card.frame.minX - 20)
        findBar.frame = NSRect(x: right - width, y: card.frame.maxY - Self.calendarCornerInset - FindBar.height,
                               width: width, height: FindBar.height)
    }

    // MARK: beacon

    /// Hands each tab its beacon sessions; returns how many tabs are blocked, and whether any
    /// just became so.
    @discardableResult
    func apply(beacon matches: [BeaconMonitor.Match]) -> (blocked: Int, newlyBlocked: Bool) {
        var byTab: [String: [BeaconSnapshot]] = [:]
        for match in matches {
            let tab = match.tabID.flatMap { store.tab(id: $0) } ?? match.zellijSession.flatMap { store.tab(session: $0) }
            guard let tab else { continue }
            byTab[tab.id, default: []].append(match.snapshot)
        }
        beaconMatches = matches
        let selectedBefore = store.selected?.beacon
        var newlyBlocked = false
        for tab in store.tabs {
            let next = BeaconParser.aggregate(byTab[tab.id] ?? [])
            if next?.primary.color == .blocked && tab.beacon?.primary.color != .blocked { newlyBlocked = true }
            tab.beacon = next
        }
        let blocked = store.tabs.filter { $0.beacon?.primary.color == .blocked }.count
        if store.selected?.beacon != selectedBefore { refreshSessionPage() }
        return (blocked, newlyBlocked)
    }

    // MARK: Tab search

    var searchOpen: Bool { search.map { !$0.isHidden } ?? false }

    /// Opens search (SEARCH-01) over the terminal card, ready to type in.
    func showSearch(
        candidates: [TabSearchCandidate],
        events: [BridgeEvent],
        commands: [MenuCommand],
        zoxide: Zoxide?,
        commandsOnly: Bool = false,
        onChoose: @escaping (SearchHit, SearchOpening) -> Void
    ) {
        let view = search ?? makeSearch()
        view.onChoose = { [weak self] hit, opening in
            self?.closeSearch()
            onChoose(hit, opening)
        }
        // With nothing typed, the tab before this one is first in line, so ⌘P Return goes back.
        let previous = candidates.firstIndex { $0.workspaceID == workspaceID && store.tabs.indices.contains($0.index) && store.tabs[$0.index].id == previousTabID }
        view.present(candidates: candidates, events: events, commands: commands, zoxide: zoxide, commandsOnly: commandsOnly, highlight: previous)
        closeSettings()
        view.isHidden = false
        layoutSearch()
        window?.makeFirstResponder(view.field)
    }

    /// Recent events as they arrive, for search and Exposé to find tabs by.
    func updateSearch(events: [BridgeEvent]) {
        if searchOpen { search?.updateEvents(events) }
        if exposeOpen { expose?.updateEvents(events) }
    }

    /// The tabs as they now stand, their directories read again, keeping what's typed.
    func updateSearch(candidates: [TabSearchCandidate]) {
        guard searchOpen else { return }
        search?.updateCandidates(candidates)
    }

    func closeSearch() {
        guard let search, !search.isHidden else { return }
        search.isHidden = true
        if let selected = store.selected { window?.makeFirstResponder(selected.terminal) }
    }

    /// For the debug hook, which can't type: searches as if `query` were typed.
    func debugSearch(_ query: String) {
        guard let search else { return }
        search.field.stringValue = query
        search.controlTextDidChange(Notification(name: NSControl.textDidChangeNotification))
    }

    /// For the debug hook, which right-clicks them: a tab's row, and a search result's.
    func debugSidebarHover(_ index: Int?) { sidebar.debugHover(index) }
    func debugTabRow(_ index: Int) -> NSView? { sidebar.card(at: index) }
    func debugSearchRow(_ index: Int) -> NSView? { searchOpen ? search?.row(at: index) : nil }

    private func makeSearch() -> TabSearchView {
        let view = TabSearchView(frame: .zero)
        view.isHidden = true
        view.onDismiss = { [weak self] in self?.closeSearch() }
        view.onResize = { [weak self] in self?.layoutSearch() }
        root.addSubview(view, positioned: .above, relativeTo: toast)
        search = view
        return view
    }

    private func layoutSearch() {
        guard let search, !search.isHidden else { return }
        let width = min(TabSearchView.width, card.frame.width - 40)
        let height = search.preferredHeight
        search.frame = NSRect(x: (card.frame.midX - width / 2).rounded(), y: card.frame.maxY - 56 - height, width: width, height: height)
    }

    // MARK: Exposé

    var exposeOpen: Bool { expose.map { !$0.isHidden } ?? false }

    /// Shows Exposé (EXPOSE-01) over the whole window, with the keyboard in its filter
    /// and the selected tab highlighted.
    func showExpose(entries: [ExposeEntry], events: [BridgeEvent], onChoose: @escaping (TabSearchResult) -> Void) {
        let view = expose ?? makeExpose()
        view.onChoose = { [weak self] result in
            self?.closeExpose()
            onChoose(result)
        }
        closeSearch()
        closeSettings()
        view.frame = root.bounds
        view.isHidden = false
        view.present(
            entries: entries,
            events: events,
            current: store.selected == nil ? nil : (workspaceID, store.selectedIndex),
            terminal: terminalFrame.size
        )
        window?.makeFirstResponder(view.field)
    }

    func closeExpose() {
        guard let expose, !expose.isHidden else { return }
        expose.stop()
        expose.isHidden = true
        if let selected = store.selected { window?.makeFirstResponder(selected.terminal) }
    }

    /// For the debug hook, which can't type: filters as if `query` were typed.
    func debugExpose(_ query: String) {
        guard let expose else { return }
        expose.field.stringValue = query
        expose.controlTextDidChange(Notification(name: NSControl.textDidChangeNotification))
    }

    func debugExpose(key: String) { expose?.debugKey(key) }

    private func makeExpose() -> ExposeView {
        let view = ExposeView(frame: root.bounds)
        view.isHidden = true
        view.onDismiss = { [weak self] in self?.closeExpose() }
        // Under the Exit Full Screen button and the Dev frame, over everything else.
        root.addSubview(view, positioned: .below, relativeTo: devFrame ?? exitFullScreen)
        expose = view
        return view
    }

    // MARK: Toast

    /// Shows `text` briefly; a hint toward an action with a shortcut passes it as `key`.
    func showToast(_ text: String, key: String? = nil) {
        let width = toast.show(text, key: key)
        toast.frame = toastFrame(width: width)
        NSAnimationContext.runAnimationGroup { $0.duration = 0.2; toast.animator().alphaValue = 1 }
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.6) { [weak self] in
            guard let self, self.toast.text == text else { return }
            NSAnimationContext.runAnimationGroup { $0.duration = 0.4; self.toast.animator().alphaValue = 0 }
        }
    }

    private func toastFrame(width: CGFloat) -> NSRect {
        let width = min(card.frame.width - 40, width)
        return NSRect(x: (card.frame.midX - width / 2).rounded(), y: card.frame.minY + 44, width: width, height: toast.height)
    }

    // MARK: NSWindowDelegate

    func windowShouldClose(_ sender: NSWindow) -> Bool {
        onCloseRequest?(self)
        return false
    }

    func windowDidResize(_ notification: Notification) {
        layoutRoot()
        noteFrame()
        onNeedsSave?()
    }

    func windowDidMove(_ notification: Notification) {
        noteFrame()
        onNeedsSave?()
    }

    func windowWillEnterFullScreen(_ notification: Notification) {
        inFullScreen = true
        layoutRoot()
    }

    func windowDidEnterFullScreen(_ notification: Notification) { onNeedsSave?() }

    func windowDidExitFullScreen(_ notification: Notification) {
        inFullScreen = false
        exitHideTimer?.invalidate()
        showExitFullScreen(false)
        layoutRoot()
        noteFrame()
        onNeedsSave?()
    }

    func windowDidBecomeKey(_ notification: Notification) {
        // An open search keeps the keyboard; handing it to the terminal would end the search.
        if searchOpen, let search { window?.makeFirstResponder(search.field); return }
        // As an open find does, its field still the one being typed in.
        if findOpen { return }
        if let selected = store.selected { window?.makeFirstResponder(selected.terminal) }
    }

    func windowDidResignKey(_ notification: Notification) {
        if commandHeld {
            commandHeld = false
            refreshSidebar()
            updateCalendarCorner()
            panel?.setCommandHeld(false)
        }
    }
}
