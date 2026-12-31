import AppKit

/// Owns the workspaces. An open workspace is a window; closing one leaves its
/// sessions running, detached, until the Workspace menu or the Dock reopens it.
@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private(set) var windows: [WorkspaceWindowController] = []
    /// The closed workspaces, their sessions still running, most recently closed last.
    private(set) var hibernated: [AppState.Workspace] = []
    /// Off while launch restores the workspaces (WORKSPACE-04).
    private var numbering = true
    /// Tabs read from the state file, waiting for zellij before they attach.
    private var pending: [String: AppState.Workspace] = [:]
    private var style: TerminalStyle!
    /// Points added to config.kdl's font size by ⌘= and ⌘-, for every tab, until ⌘0 or quit.
    private var fontStep: CGFloat = 0
    private let settings = SettingsStore()
    private var sessions: SessionDirectory?
    private let sessionQueue = DispatchQueue(label: "bridge.sessions", qos: .utility)
    private var sessionsRefreshed = Date.distantPast
    private var zellij: Zellij?
    /// Where search finds directories (SEARCH-06); nil while zoxide isn't installed.
    private var zoxide: Zoxide?
    private var beacon: BeaconMonitor?
    private var lastMatches: [BeaconMonitor.Match] = []
    /// The events tab search looks through, watched from the first search on.
    private var recentEvents: [BridgeEvent] = []
    private var eventsToken: UUID?
    private var debugHook: DebugHook?
    /// The meeting nudge (CALENDAR-08, CALENDAR-09, CALENDAR-13): a check every 20 seconds while the
    /// calendar is on, the meetings it has already nudged about, those whose page the user has seen,
    /// those they joined from it, and those the calendar opened itself for.
    private var meetingTimer: Timer?
    private var meetingToken: UUID?
    private var nudgedMeetings: Set<String> = []
    private var seenMeetings: Set<String> = []
    private var joinedMeetings: Set<String> = []
    private var calledMeetings: Set<String> = []
    private var saveWork: DispatchWorkItem?
    /// Where the front window last sat, kept when its workspace goes (WORKSPACE-06).
    private var lastWindow: AppState.Window?
    private var ready = false
    private var quitDecided = false
    private var poweringOff = false
    /// Windows that closed with their only tab, newest last, for ⇧⌘T to reopen (STATE-05).
    private var closedWindows: [(entry: AppState.Workspace, tabs: [ClosedTab])] = []
    private let workspaceMenu = NSMenu(title: "Workspace")
    private let tabMenu = NSMenu(title: "Tab")

    /// The workspace in front: the key window's, else the frontmost open one.
    var current: WorkspaceWindowController? {
        for window in NSApp.orderedWindows {
            if let controller = windows.first(where: { $0.window === window }) { return controller }
        }
        return windows.last
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        let saved = StateFile.load()
        lastWindow = saved?.lastWindow
        style = settings.style
        applyTextSizes()
        applyPaneHighlight()
        Editor.command = settings.config.editorCommand
        settings.onChange = { [weak self] in self?.settingsChanged() }
        settings.watch()
        sessions = SessionDirectory(stateDir: Paths.beaconStateDir(environment: ProcessInfo.processInfo.environment))
        buildMenus()
        if Channel.current == .dev { debugHook = DebugHook(app: self) }
        watchMeetings()

        // Windows first, so Bridge looks open while the login shell is read. Numbering waits
        // until every workspace is back, so a lone first window isn't renumbered on the way.
        numbering = false
        for entry in saved?.workspaces ?? [] {
            if entry.isOpen { openWindow(for: entry) } else { hibernated.append(entry) }
        }
        if windows.isEmpty { openWindow(for: hibernated.popLast() ?? newWorkspaceEntry()) }
        numbering = true
        workspacesChanged()
        NSApp.activate(ignoringOtherApps: true)

        NSWorkspace.shared.notificationCenter.addObserver(
            self,
            selector: #selector(willPowerOff),
            name: NSWorkspace.willPowerOffNotification,
            object: nil
        )

        DispatchQueue.global(qos: .userInitiated).async {
            let env = LoginEnvironment.capture()
            var zellij = Paths.zellijBinary(environment: env).map { Zellij(binary: $0, environment: env) }
            if let found = zellij { zellij?.keys = ZellijKeys.install(found) }
            let zoxide = Zoxide(environment: env)
            DispatchQueue.main.async { self.zoxide = zoxide }
            let live = zellij?.listSessions() ?? []
            DispatchQueue.main.async { self.start(zellij: zellij, environment: env, saved: saved, live: live) }
        }
    }

    private func start(zellij: Zellij?, environment: [String: String], saved: AppState?, live: [ZellijSessionInfo]) {
        self.zellij = zellij
        let restoring = windows.reduce(0) { $0 + (pending[$1.workspaceID]?.tabs.count ?? 0) }
        Log.info("launch: \(Channel.current.appName) zellij=\(zellij?.binary ?? "missing") workspaces=\(windows.count)+\(hibernated.count) restoring=\(restoring)")

        for controller in windows {
            controller.setZellij(zellij)
            if let entry = pending.removeValue(forKey: controller.workspaceID), !entry.tabs.isEmpty {
                controller.restore(entry.tabs, selectedIndex: entry.selectedIndex)
                let count = entry.tabs.count
                let noun = count == 1 ? "tab" : "tabs"
                controller.showToast("Restored \(count) \(noun)")
            }
        }
        // Sessions no workspace claims, e.g. left by a crash, join the front workspace.
        let claimed = Set(windows.flatMap { $0.store.tabs.map(\.sessionName) } + hibernated.flatMap { $0.tabs.map(\.session) })
        let orphans = live.filter { Zellij.isOwnSession($0.name) && !$0.exited && !claimed.contains($0.name) }.map(\.name)
        current?.adopt(sessions: orphans)
        for controller in windows where controller.store.isEmpty { controller.newTab() }
        ready = true
        scheduleSave()

        let monitor = BeaconMonitor(stateDir: Paths.beaconStateDir(environment: environment))
        monitor.onMatches = { [weak self] matches in self?.apply(beacon: matches) }
        monitor.start()
        beacon = monitor
    }

    // MARK: Tab search

    /// ⌘P: tab search over every tab, the front workspace's first, then the other open
    /// workspaces', then the hibernated ones' (SEARCH-01); once something is typed, zoxide's
    /// directories (SEARCH-06), the side panel's pages (SEARCH-05), and the menu bar's items
    /// (SEARCH-11) after them. ⌘P again closes it.
    func searchTabs(from controller: WorkspaceWindowController, commandsOnly: Bool = false) {
        if controller.searchOpen { controller.closeSearch(); return }
        watchEvents()
        // Read before search takes the keyboard, so items are enabled as they'd be for the tab.
        let commands = MenuCommands.collect(from: NSApp.mainMenu, appName: Channel.current.appName)
        controller.showSearch(
            candidates: searchCandidates(front: controller),
            events: recentEvents,
            commands: commands,
            zoxide: zoxide,
            commandsOnly: commandsOnly
        ) { [weak self, weak controller] hit, opening in
            guard let self, let controller else { return }
            self.open(hit, opening, from: controller)
        }
        // Directories are polled every few seconds, so one just changed with `cd` or `z` would
        // be missed: read them all again now, and search again as each answers (SEARCH-06).
        guard !commandsOnly else { return }
        for window in windows {
            window.refreshPanes { [weak self, weak controller] in
                guard let self, let controller, controller.searchOpen else { return }
                controller.updateSearch(candidates: self.searchCandidates(front: controller))
            }
        }
    }

    /// Keeps the recent events at hand for search and Exposé to find tabs by, from the
    /// first time either opens.
    private func watchEvents() {
        guard eventsToken == nil else { return }
        eventsToken = EventLog.shared.observe { [weak self] list in
            self?.recentEvents = list
            self?.windows.forEach { $0.updateSearch(events: list) }
        }
    }

    /// ⌘`: every tab of every open workspace at once, over `controller`'s window, or put away
    /// when it's showing (EXPOSE-01). Choosing one goes to it as search does (SEARCH-04).
    func expose(from controller: WorkspaceWindowController) {
        if controller.exposeOpen { controller.closeExpose(); return }
        watchEvents()
        let entries = searchCandidates(front: controller).filter { !$0.hibernated }.map { candidate in
            let owner = windows.first { $0.workspaceID == candidate.workspaceID }
            let tab = owner.flatMap { $0.store.tabs.indices.contains(candidate.index) ? $0.store.tabs[candidate.index] : nil }
            return ExposeEntry(candidate: candidate, terminal: tab?.terminal)
        }
        controller.showExpose(entries: entries, events: recentEvents) { [weak self] result in
            self?.go(to: result)
        }
    }

    /// What choosing a search result does: Return goes to a tab, opens a new tab in a
    /// directory, shows a page, or runs a menu item; ⌘T and ⌘N open a new tab or workspace in
    /// the result's directory (SEARCH-07, SEARCH-08, SEARCH-12). Opening one of zoxide's
    /// directories counts as a visit to it (SEARCH-09).
    private func open(_ hit: SearchHit, _ opening: SearchOpening, from controller: WorkspaceWindowController) {
        if case .directory(let path) = hit { zoxide?.add(path) }
        switch (hit, opening) {
        case (.tab(let result), .go): go(to: result)
        // A tab already there, its directory learned after the results were drawn, is gone
        // to rather than opened a second time (SEARCH-07).
        case (.directory(let path), .go):
            if let tab = searchCandidates(front: controller).first(where: { !$0.hibernated && $0.folder.map(TabSearch.normalized) == TabSearch.normalized(path) }) {
                go(to: TabSearchResult(candidate: tab, event: nil))
            } else {
                controller.newTab(in: path)
            }
        case (.page(let page), .go): controller.showPanel(page)
        // After search has handed the keyboard back, so the item acts on the tab.
        case (.command(let command), .go): DispatchQueue.main.async { command.run() }
        case (_, .newTab): if let directory = hit.directory { controller.newTab(in: directory) }
        case (_, .newWorkspace): if let directory = hit.directory { newWorkspace(in: directory) }
        }
    }

    private func searchCandidates(front: WorkspaceWindowController) -> [TabSearchCandidate] {
        func sessions(tabID: String, session: String) -> Set<String> {
            Set(lastMatches.filter { $0.tabID == tabID || $0.zellijSession == session }.compactMap(\.claudeSessionID))
        }
        var result: [TabSearchCandidate] = []
        for controller in [front] + windows.filter({ $0 !== front }) {
            for (index, tab) in controller.store.tabs.enumerated() {
                let beacon = tab.beacon?.primary
                result.append(TabSearchCandidate(
                    workspaceID: controller.workspaceID,
                    workspace: controller.name,
                    hibernated: false,
                    index: index,
                    title: tab.title,
                    subtitle: tab.subtitle,
                    folder: tab.pane?.cwd,
                    beacon: beacon.map { [$0.project, $0.line2, $0.mode == "dev" ? "" : $0.mode, $0.note] } ?? [],
                    lead: tab.lead,
                    color: beacon?.color,
                    sessionIDs: sessions(tabID: tab.id, session: tab.sessionName)
                ))
            }
        }
        for workspace in hibernated.reversed() {
            for (index, tab) in workspace.tabs.enumerated() {
                let beacon = BeaconParser.aggregate(lastMatches.filter { $0.tabID == tab.id || $0.zellijSession == tab.session }.map(\.snapshot))?.primary
                result.append(TabSearchCandidate(
                    workspaceID: workspace.id,
                    workspace: workspace.name,
                    hibernated: true,
                    index: index,
                    title: tab.customTitle ?? beacon?.project ?? tab.lastTitle ?? tab.session,
                    subtitle: beacon?.line2 ?? tab.lastSubtitle ?? "",
                    folder: nil,
                    beacon: beacon.map { [$0.project, $0.line2, $0.mode == "dev" ? "" : $0.mode, $0.note] } ?? [],
                    lead: beacon?.lead ?? "",
                    color: beacon?.color,
                    sessionIDs: sessions(tabID: tab.id, session: tab.session)
                ))
            }
        }
        return result
    }

    /// Brings the tab's window forward, reopening its workspace when it's hibernated, and
    /// selects it (SEARCH-04).
    private func go(to result: TabSearchResult) {
        let tab = result.candidate
        if tab.hibernated { reopen(tab.workspaceID) }
        guard let controller = windows.first(where: { $0.workspaceID == tab.workspaceID }) else { return }
        focus(controller)
        controller.perform(.select(tab.index))
    }

    // MARK: Font size

    /// ⌘= and ⌘- move every tab's font a point at a time from config.kdl's size, and the
    /// sidebar's tabs and the side panel with it; ⌘0 (nil) goes back to it. config.kdl is left
    /// as it is (SHORTCUT-10).
    private func adjustFont(by points: CGFloat?) {
        let base = settings.style
        let target = points.map { base.resized(by: fontStep + $0) } ?? base
        let step = target.font.pointSize - base.font.pointSize
        guard step != fontStep || points == nil else { NSSound.beep(); return }
        fontStep = step
        style = target
        applyTextSizes()
        windows.forEach { $0.applyStyle(target) }
        let size = Int(target.font.pointSize.rounded())
        current?.showToast(step == 0 ? "\(size) pt, as config.kdl sets it" : "\(size) pt", key: step == 0 ? nil : "⌘0")
    }

    /// The sidebar's tabs and the side panel at config.kdl's `interface scale=` of the terminal's
    /// font as it stands, ⌘= and ⌘-'s step included (SETTINGS-09, SHORTCUT-10).
    private func applyTextSizes() {
        let size = Interface.textSize(terminal: style.font.pointSize, scale: settings.config.interfaceScale)
        TabCardView.textSize = size
        SidePanel.zoom = size / Interface.panelTextSize
    }

    private func applyPaneHighlight() {
        TabSession.highlight = PaneHighlight(settings.config)
        for controller in windows { controller.store.tabs.forEach { $0.updateHighlight() } }
    }

    // MARK: Workspaces

    @discardableResult
    private func openWindow(for entry: AppState.Workspace, in startDirectory: String? = nil, reopening closed: [ClosedTab] = []) -> WorkspaceWindowController {
        let placement = AppState.Window.opening(own: entry.window, last: lastWindow, othersOpen: !windows.isEmpty)
        let controller = WorkspaceWindowController(workspaceID: entry.id, name: entry.name, named: entry.named, placement: placement, style: style)
        controller.onRenamed = { [weak self] in self?.workspacesChanged() }
        controller.setPinned(entry.sidebarPinned, width: CGFloat(entry.sidebarWidth))
        controller.setPanelWidth(entry.panelWidth.map { CGFloat($0) })
        controller.onNeedsSave = { [weak self] in self?.scheduleSave() }
        controller.panelHost = self
        controller.setCalendarEnabled(settings.config.calendarOn)
        controller.onCloseRequest = { [weak self] controller in self?.closeWorkspace(controller) }
        controller.onLastTabEnded = { [weak self] controller in self?.lastTabEnded(in: controller) }
        controller.onOnlyTabClosed = { [weak self] controller in self?.onlyTabClosed(in: controller) }
        controller.onAppAction = { [weak self] action, controller in
            switch action {
            case .reopenTab: self?.reopenClosedTab()
            case .newWorkspace: self?.newWorkspace()
            case .searchTabs: self?.searchTabs(from: controller)
            case .searchCommands: self?.searchTabs(from: controller, commandsOnly: true)
            case .expose: self?.expose(from: controller)
            case .fontBigger: self?.adjustFont(by: 1)
            case .fontSmaller: self?.adjustFont(by: -1)
            case .fontReset: self?.adjustFont(by: nil)
            default: break
            }
        }
        windows.append(controller)
        controller.showWindow(nil)
        controller.enterSavedFullScreen()
        if ready {
            controller.setZellij(zellij)
            if !entry.tabs.isEmpty { controller.restore(entry.tabs, selectedIndex: entry.selectedIndex) }
            if !closed.isEmpty { controller.restore(closed: closed) }
            if controller.store.isEmpty { controller.newTab(in: startDirectory) }
            controller.apply(beacon: lastMatches)
        } else {
            pending[entry.id] = entry
        }
        workspacesChanged()
        return controller
    }

    private func newWorkspaceEntry() -> AppState.Workspace {
        let taken = Set(windows.map(\.name) + hibernated.map(\.name))
        var number = 1
        while taken.contains(WorkspaceNaming.defaultName(number)) { number += 1 }
        return AppState.Workspace(id: Zellij.newTabID(), name: WorkspaceNaming.defaultName(number))
    }

    /// A new workspace, its first tab in `directory`, or the one a new tab would take.
    func newWorkspace(in directory: String? = nil) {
        openWindow(for: newWorkspaceEntry(), in: directory).window?.makeKeyAndOrderFront(nil)
    }

    func reopen(_ id: String) {
        guard let index = hibernated.firstIndex(where: { $0.id == id }) else { return }
        var entry = hibernated.remove(at: index)
        entry.isOpen = true
        openWindow(for: entry).window?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    func focus(_ controller: WorkspaceWindowController) {
        controller.showWindow(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    /// A workspace's name shows in its sidebar while there is another window to tell it from,
    /// or once the user has named it, so a rename always lands somewhere visible (WORKSPACE-05).
    private func nameShown(for controller: WorkspaceWindowController) -> Bool {
        windows.count > 1 || controller.named
    }

    private func workspacesChanged() {
        if numbering { nameWorkspaces() }
        windows.forEach { $0.setNameShown(nameShown(for: $0)) }
        scheduleSave()
    }

    /// Numbers each workspace the user hasn't named, open or hibernated (WORKSPACE-04).
    private func nameWorkspaces() {
        let all = windows.map { (name: $0.name, named: $0.named) } + hibernated.map { (name: $0.name, named: $0.named) }
        let names = WorkspaceNaming.numbered(all)
        for (controller, name) in zip(windows, names) where controller.name != name { controller.name = name }
        for (index, name) in zip(hibernated.indices, names.dropFirst(windows.count)) { hibernated[index].name = name }
    }

    /// True when the tabs are at most one, with no agent running in it (no Claude Code, Codex,
    /// or Grok Build, under rig or not): nothing there is worth a question before it goes.
    /// `closed` are tabs of closed workspaces, which quitting counts too (STATE-03).
    private func nothingToAsk(about tabs: [TabSession], closed: [AppState.Tab] = []) -> Bool {
        let ids = tabs.map(\.id) + closed.map(\.id)
        guard ids.count <= 1 else { return false }
        guard let id = ids.first else { return true }
        if tabs.first?.beacon != nil { return false }
        return !ProcessInspector.tabsRunningAgents().contains(id)
    }

    /// Closing a workspace's window leaves its sessions running, without asking (STATE-02); a lone shell, or
    /// a workspace whose last session ended, closes the way a terminal window does, without
    /// leaving a closed workspace behind (STATE-04, STATE-03).
    func closeWorkspace(_ controller: WorkspaceWindowController) {
        close(controller, discard: nothingToAsk(about: controller.store.tabs))
    }

    /// A workspace's last session ended on its own (`exit`): the workspace goes (STATE-04). The
    /// app keeps running, as it does whenever its last window closes (STATE-07).
    private func lastTabEnded(in controller: WorkspaceWindowController) {
        close(controller, discard: true)
    }

    /// The user closed a workspace's only tab: its window closes, kept with its closed tabs for
    /// ⇧⌘T as a browser's is (STATE-05). Past the limit, the oldest is deleted for good.
    private func onlyTabClosed(in controller: WorkspaceWindowController) {
        closedWindows.append((controller.stateEntry, controller.takeClosedTabs()))
        if closedWindows.count > WorkspaceWindowController.maxClosedTabs, let zellij {
            let sessions = closedWindows.removeFirst().tabs.map(\.entry.session)
            DispatchQueue.global(qos: .utility).async { sessions.forEach(zellij.deleteSession) }
        }
        close(controller, discard: true)
    }

    /// ⇧⌘T: the last tab ⌘W closed in the front window, or, closed since or with no window open,
    /// the last window that closed with its only tab (SHORTCUT-03).
    func reopenClosedTab() {
        let front = current
        guard ready, let window = closedWindows.last, let closed = window.tabs.last?.closed,
              closed > front?.lastTabClosed ?? .distantPast else {
            if let front { front.reopenTab() } else { NSSound.beep() }
            return
        }
        closedWindows.removeLast()
        openWindow(for: window.entry, reopening: window.tabs).window?.makeKeyAndOrderFront(nil)
    }

    func close(_ controller: WorkspaceWindowController, discard: Bool) {
        guard let index = windows.firstIndex(where: { $0 === controller }) else { return }
        var entry = controller.stateEntry
        lastWindow = controller.placement ?? lastWindow
        windows.remove(at: index)
        let sessions = controller.store.tabs.map(\.sessionName)
        if discard {
            Log.info("discard workspace \(entry.name): \(sessions.joined(separator: ","))")
        } else {
            entry.isOpen = false
            hibernated.append(entry)
            Log.info("hibernate workspace \(entry.name): \(sessions.joined(separator: ","))")
        }
        workspacesChanged()
        applyBadge()
        let zellij = self.zellij
        controller.detachAll {
            controller.teardown()
            controller.window?.close()
            guard discard, let zellij, !sessions.isEmpty else { return }
            DispatchQueue.global(qos: .utility).async {
                sessions.forEach(zellij.deleteSession)
            }
        }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if let current {
            focus(current)
        } else if let last = hibernated.last {
            reopen(last.id)
        } else {
            newWorkspace()
        }
        return true
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }

    // MARK: beacon

    private func apply(beacon matches: [BeaconMonitor.Match]) {
        lastMatches = matches
        var newlyBlocked = false
        for controller in windows where controller.apply(beacon: matches).newlyBlocked { newlyBlocked = true }
        applyBadge()
        if newlyBlocked && !NSApp.isActive { NSApp.requestUserAttention(.informationalRequest) }
        // Tabs come and go under the events panel's sessions; tell it now and then.
        if Date().timeIntervalSince(sessionsRefreshed) > 5 {
            sessionsRefreshed = Date()
            windows.forEach { $0.refreshPanel(sessions: true) }
        }
    }

    private func applyBadge() {
        let blocked = windows.reduce(0) { total, controller in
            total + controller.store.tabs.filter { $0.beacon?.primary.color == .blocked }.count
        }
        NSApp.dockTile.badgeLabel = blocked > 0 ? "\(blocked)" : nil
    }

    // MARK: Meetings

    /// Starts or stops the meeting nudge as config.kdl turns the calendar on or off.
    private func watchMeetings() {
        guard settings.config.calendarOn else {
            meetingTimer?.invalidate()
            meetingTimer = nil
            if let meetingToken { CalendarFeed.shared.remove(meetingToken) }
            meetingToken = nil
            windows.forEach { $0.setCalendarCountdown(nil) }
            return
        }
        if meetingTimer == nil {
            meetingTimer = Timer.scheduledTimer(withTimeInterval: 20, repeats: true) { _ in
                MainActor.assumeIsolated { (NSApp.delegate as? AppDelegate)?.checkMeetings() }
            }
            meetingToken = CalendarFeed.shared.observe { [weak self] in self?.checkMeetings() }
        }
        checkMeetings()
    }

    /// Nudges once for each meeting whose Join button has appeared, counts down to it on the calendar
    /// button until its page is seen, and opens the page once if it starts and its link hasn't been
    /// opened. A page showing in a window counts as seen.
    func checkMeetings() {
        guard settings.config.calendarOn, let meetings = CalendarFeed.shared.todayIfGranted() else {
            windows.forEach { $0.setCalendarCountdown(nil) }
            return
        }
        // Forget other days' meetings, so the sets stay as small as a day's calendar.
        let today = Set(meetings.map(\.id))
        nudgedMeetings.formIntersection(today)
        seenMeetings.formIntersection(today)
        joinedMeetings.formIntersection(today)
        calledMeetings.formIntersection(today)
        let now = CalendarFeed.shared.now
        let open = JoinWindow.open(meetings, at: now)
        let ids = Set(open.map(\.id))
        if windows.contains(where: { $0.panelPage == .calendar && $0.window?.isVisible == true }) {
            seenMeetings.formUnion(ids)
        }
        let fresh = ids.subtracting(nudgedMeetings)
        if !fresh.isEmpty {
            nudgedMeetings.formUnion(fresh)
            Log.info("meeting starting: \(open.filter { fresh.contains($0.id) }.map(\.title).joined(separator: ", "))")
            if !NSApp.isActive { NSApp.requestUserAttention(.informationalRequest) }
        }
        let countdown = JoinWindow.countdown(open.filter { !seenMeetings.contains($0.id) }, at: now)
        windows.forEach { $0.setCalendarCountdown(countdown) }
        let missed = Set(JoinWindow.started(open, at: now).map(\.id)).subtracting(joinedMeetings).subtracting(calledMeetings)
        guard !missed.isEmpty, let current else { return }
        // Kept first: the page opening checks the meetings again.
        calledMeetings.formUnion(missed)
        guard current.callToMeetings(missed) else { return calledMeetings.subtract(missed) }
        if !NSApp.isActive { NSApp.requestUserAttention(.informationalRequest) }
    }

    // MARK: Persistence

    private func currentState() -> AppState {
        if let placement = current?.placement { lastWindow = placement }
        return AppState(workspaces: windows.map(\.stateEntry) + hibernated, lastWindow: lastWindow)
    }

    /// Leaves the next launch nothing to restore but where the window was, so it starts fresh
    /// (STATE-03) in the place Bridge last had (WORKSPACE-06).
    private func saveFreshStart() {
        if let placement = current?.placement { lastWindow = placement }
        StateFile.save(AppState(lastWindow: lastWindow))
    }

    private func scheduleSave() {
        guard ready, !quitDecided else { return }
        saveWork?.cancel()
        let work = DispatchWorkItem { [weak self] in
            guard let self, !self.quitDecided else { return }
            StateFile.save(self.currentState())
        }
        saveWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5, execute: work)
    }

    // MARK: Quit: hibernate or discard

    @objc private func willPowerOff(_ notification: Notification) { poweringOff = true }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        if quitDecided { return .terminateNow }
        let openTabs = windows.flatMap(\.store.tabs), closedTabs = hibernated.flatMap(\.tabs)
        guard ready else { return .terminateNow }
        guard openTabs.count + closedTabs.count + closedWindows.count > 0 else {
            // Nothing left to come back to, as after `exit` in the last tab (STATE-04): the
            // next launch starts fresh, as STATE-03's does, not from a save still pending.
            saveWork?.cancel()
            quitDecided = true
            saveFreshStart()
            return .terminateNow
        }
        if !poweringOff && nothingToAsk(about: openTabs, closed: closedTabs) {
            // A lone shell has nothing to come back to, so it shuts down cleanly (STATE-03).
            discardAll { NSApp.reply(toApplicationShouldTerminate: true) }
        } else {
            // Everything else keeps running in zellij for the next launch, without asking
            // (STATE-02); logout and shutdown can't wait on a discard either (STATE-02).
            hibernateAll { NSApp.reply(toApplicationShouldTerminate: true) }
        }
        return .terminateLater
    }

    private func plural(_ count: Int, _ noun: String) -> String { "\(count) \(noun)\(count == 1 ? "" : "s")" }

    /// Quitting by hibernating or by discarding, whatever the tabs (DebugHook).
    func debugQuit(hibernate: Bool) {
        let finish = { NSApp.terminate(nil) }
        if hibernate { hibernateAll(then: finish) } else { discardAll(then: finish) }
    }

    private func hibernateAll(then done: @escaping () -> Void) {
        saveWork?.cancel()
        StateFile.save(currentState())
        quitDecided = true
        beacon?.stop()
        Log.info("hibernate: \(windows.flatMap { $0.store.tabs.map(\.sessionName) }.joined(separator: ","))")
        detachEverything(then: done)
    }

    private func discardAll(then done: @escaping () -> Void) {
        saveWork?.cancel()
        quitDecided = true
        beacon?.stop()
        saveFreshStart()
        current?.showToast("Ending sessions…")
        let zellij = self.zellij
        let names = windows.flatMap { $0.store.tabs.map(\.sessionName) } + hibernated.flatMap { $0.tabs.map(\.session) }
        detachEverything {
            DispatchQueue.global(qos: .userInitiated).async {
                if let zellij {
                    // Every session of this Bridge's, so a fresh start is fresh even after a crash.
                    let all = Array(Set(names + zellij.listSessions().map(\.name).filter { Zellij.isOwnSession($0) }))
                    DispatchQueue.concurrentPerform(iterations: all.count) { zellij.deleteSession(all[$0]) }
                    Log.info("discard: \(all.sorted().joined(separator: ","))")
                }
                DispatchQueue.main.async(execute: done)
            }
        }
    }

    private func detachEverything(then done: @escaping () -> Void) {
        // Nothing can reopen the windows ⌘W closed once Bridge quits.
        let closed = closedWindows.flatMap { $0.tabs.map(\.entry.session) }
        closedWindows = []
        if let zellij, !closed.isEmpty {
            return DispatchQueue.global(qos: .userInitiated).async {
                DispatchQueue.concurrentPerform(iterations: closed.count) { zellij.deleteSession(closed[$0]) }
                DispatchQueue.main.async { self.detachEverything(then: done) }
            }
        }
        var remaining = windows.count
        guard remaining > 0 else { return done() }
        for controller in windows {
            controller.detachAll {
                remaining -= 1
                if remaining == 0 { done() }
            }
        }
    }

    // MARK: Dock menu

    func applicationDockMenu(_ sender: NSApplication) -> NSMenu? {
        let menu = NSMenu()
        if windows.count == 1, hibernated.isEmpty, let only = windows.first {
            for (index, tab) in only.store.tabs.enumerated() {
                let item = ActionMenuItem(title: label(for: tab)) { [weak self] in
                    only.store.select(index)
                    self?.focus(only)
                }
                item.state = index == only.store.selectedIndex ? .on : .off
                menu.addItem(item)
            }
        } else {
            addWorkspaceItems(to: menu)
        }
        menu.addItem(.separator())
        menu.addItem(ActionMenuItem(title: "New Tab") { [weak self] in
            guard let self else { return }
            guard let current = self.current else {
                self.newWorkspace()
                return NSApp.activate(ignoringOtherApps: true)
            }
            current.newTab()
            self.focus(current)
        })
        menu.addItem(ActionMenuItem(title: "New Workspace") { [weak self] in
            self?.newWorkspace()
            NSApp.activate(ignoringOtherApps: true)
        })
        return menu
    }

    private func label(for tab: TabSession) -> String {
        tab.lead.isEmpty ? tab.title : "\(tab.lead) \(tab.title)"
    }

    /// Open workspaces (the front one checked), then closed ones, which reopen.
    private func addWorkspaceItems(to menu: NSMenu) {
        let front = current
        for controller in windows {
            let item = ActionMenuItem(title: controller.name) { [weak self] in self?.focus(controller) }
            item.state = controller === front ? .on : .off
            menu.addItem(item)
        }
        guard !hibernated.isEmpty else { return }
        menu.addItem(.separator())
        let header = NSMenuItem(title: "Closed", action: nil, keyEquivalent: "")
        header.isEnabled = false
        menu.addItem(header)
        for entry in hibernated.reversed() {
            let tabs = plural(entry.tabs.count, "tab")
            menu.addItem(ActionMenuItem(title: "\(entry.name)  (\(tabs))") { [weak self] in self?.reopen(entry.id) })
        }
    }

    // MARK: Menus

    /// The About panel's credits: an Acknowledgements section naming what Bridge is built on and
    /// what each does for it, then who made it, each name a link (BUILD-07).
    private static let credits: [[(text: String, url: String?)]] = [
        [("Acknowledgements", nil)],
        [("zellij", "https://github.com/zellij-org/zellij"), (": terminal sessions", nil)],
        [("SwiftTerm", "https://github.com/migueldeicaza/SwiftTerm"), (": the terminal's drawing", nil)],
        [("zoxide", "https://github.com/ajeetdsouza/zoxide"), (": directories in search", nil)],
        [("beacon", "https://github.com/chris-peterson/beacon"), (": tab status", nil)],
        [("", nil)],
        [("By ", nil), ("Chris Peterson", "https://github.com/chris-peterson")],
    ]

    /// macOS's About panel, its credits in place of the bundle's plain copyright line, so each
    /// name in them opens its project.
    static func showAbout() {
        let paragraph = NSMutableParagraphStyle()
        paragraph.alignment = .center
        paragraph.paragraphSpacing = 4
        let base: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: NSFont.smallSystemFontSize),
            .foregroundColor: NSColor.secondaryLabelColor,
            .paragraphStyle: paragraph,
        ]
        let text = NSMutableAttributedString()
        for (index, line) in credits.enumerated() {
            if index > 0 { text.append(NSAttributedString(string: "\n", attributes: base)) }
            for part in line {
                var attributes = base
                if index == 0 {
                    attributes[.font] = NSFont.systemFont(ofSize: NSFont.smallSystemFontSize, weight: .semibold)
                    attributes[.foregroundColor] = NSColor.labelColor
                }
                if let url = part.url.flatMap(URL.init(string:)) {
                    attributes[.link] = url
                    attributes[.toolTip] = url.absoluteString
                }
                text.append(NSAttributedString(string: part.text, attributes: attributes))
            }
        }
        NSApp.activate()
        // An empty copyright keeps the bundle's plain line from repeating the credits unlinked.
        NSApp.orderFrontStandardAboutPanel(options: [.credits: text, NSApplication.AboutPanelOptionKey(rawValue: "Copyright"): ""])
    }

    private func buildMenus() {
        let main = NSMenu()
        let appName = Channel.current.appName

        let appMenu = NSMenu()
        appMenu.addItem(ActionMenuItem(title: "About \(appName)") { Self.showAbout() })
        appMenu.addItem(.separator())
        // A page's item is marked with its page, so search lists the page rather than the item
        // (SEARCH-11).
        let settingsItem = ActionMenuItem(title: "Settings…", keyEquivalent: ",") { [weak self] in
            if let current = self?.current { current.togglePanel(.settings) } else { self?.editSettings() }
        }
        settingsItem.representedObject = SidePanel.Page.settings.rawValue
        appMenu.addItem(settingsItem)
        appMenu.addItem(.separator())
        appMenu.addItem(withTitle: "Hide \(appName)", action: #selector(NSApplication.hide(_:)), keyEquivalent: "h")
        let hideOthers = appMenu.addItem(withTitle: "Hide Others", action: #selector(NSApplication.hideOtherApplications(_:)), keyEquivalent: "h")
        hideOthers.keyEquivalentModifierMask = [.command, .option]
        appMenu.addItem(withTitle: "Show All", action: #selector(NSApplication.unhideAllApplications(_:)), keyEquivalent: "")
        appMenu.addItem(.separator())
        appMenu.addItem(withTitle: "Quit \(appName)", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        addSubmenu(appMenu, title: appName, to: main)

        workspaceMenu.delegate = self
        addSubmenu(workspaceMenu, title: "Workspace", to: main)

        let edit = NSMenu(title: "Edit")
        edit.addItem(withTitle: "Copy", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        edit.addItem(withTitle: "Paste", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        edit.addItem(withTitle: "Select All", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        addSubmenu(edit, title: "Edit", to: main)

        let view = NSMenu(title: "View")
        let toggle = ActionMenuItem(title: "Toggle Sidebar", keyEquivalent: "/") { [weak self] in self?.current?.togglePinned() }
        view.addItem(toggle)
        let info = ActionMenuItem(title: "Session Info", keyEquivalent: "i") { [weak self] in self?.current?.togglePanel(.session) }
        info.representedObject = SidePanel.Page.session.rawValue
        view.addItem(info)
        let calendar = ActionMenuItem(title: "Calendar", keyEquivalent: "j") { [weak self] in self?.current?.togglePanel(.calendar) }
        calendar.representedObject = SidePanel.Page.calendar.rawValue
        view.addItem(calendar)
        let search = ActionMenuItem(title: "Search…", keyEquivalent: "p") { [weak self] in
            if let current = self?.current { self?.searchTabs(from: current) }
        }
        search.representedObject = "search"
        view.addItem(search)
        view.addItem(ActionMenuItem(title: "Exposé", keyEquivalent: "`") { [weak self] in
            if let current = self?.current { self?.expose(from: current) }
        })
        view.addItem(.separator())
        view.addItem(ActionMenuItem(title: "Bigger", keyEquivalent: "=") { [weak self] in self?.adjustFont(by: 1) })
        view.addItem(ActionMenuItem(title: "Smaller", keyEquivalent: "-") { [weak self] in self?.adjustFont(by: -1) })
        view.addItem(ActionMenuItem(title: "Actual Size", keyEquivalent: "0") { [weak self] in self?.adjustFont(by: nil) })
        view.addItem(.separator())
        let fullScreen = view.addItem(withTitle: "Enter Full Screen", action: #selector(NSWindow.toggleFullScreen(_:)), keyEquivalent: "f")
        fullScreen.keyEquivalentModifierMask = [.command, .control]
        addSubmenu(view, title: "View", to: main)

        tabMenu.delegate = self
        addSubmenu(tabMenu, title: "Tab", to: main)

        let windowMenu = NSMenu(title: "Window")
        windowMenu.addItem(withTitle: "Minimize", action: #selector(NSWindow.performMiniaturize(_:)), keyEquivalent: "m")
        windowMenu.addItem(withTitle: "Zoom", action: #selector(NSWindow.performZoom(_:)), keyEquivalent: "")
        windowMenu.addItem(.separator())
        windowMenu.addItem(withTitle: "Bring All to Front", action: #selector(NSApplication.arrangeInFront(_:)), keyEquivalent: "")
        addSubmenu(windowMenu, title: "Window", to: main)
        NSApp.windowsMenu = windowMenu

        NSApp.mainMenu = main
    }

    private func addSubmenu(_ menu: NSMenu, title: String, to main: NSMenu) {
        let item = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        item.submenu = menu
        main.addItem(item)
    }

    /// The Workspace and Tab menus are rebuilt each time they open. Their shortcuts are handled
    /// by the windows' key monitors, which see them first, so the items here document them.
    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        if menu === workspaceMenu {
            menu.addItem(ActionMenuItem(title: "New Workspace", keyEquivalent: "n") { [weak self] in self?.newWorkspace() })
            let rename = ActionMenuItem(title: "Rename Workspace…", keyEquivalent: String(Character(UnicodeScalar(NSF2FunctionKey)!))) { [weak self] in
                self?.current?.renameWorkspace()
            }
            rename.keyEquivalentModifierMask = [.shift]
            menu.addItem(rename)
            menu.addItem(.separator())
            addWorkspaceItems(to: menu)
            return
        }
        guard menu === tabMenu else { return }
        let reopen = ActionMenuItem(title: "Reopen Closed Tab", keyEquivalent: "t") { [weak self] in self?.reopenClosedTab() }
        reopen.keyEquivalentModifierMask = [.command, .shift]
        guard let controller = current else {
            // With no window open these keys have no key monitor, so the menu handles them.
            menu.addItem(ActionMenuItem(title: "New Tab", keyEquivalent: "t") { [weak self] in self?.newWorkspace() })
            menu.addItem(reopen)
            return
        }
        let f2 = String(Character(UnicodeScalar(NSF2FunctionKey)!))
        menu.addItem(ActionMenuItem(title: "New Tab", keyEquivalent: "t") { controller.newTab() })
        menu.addItem(ActionMenuItem(title: "Close Tab", keyEquivalent: "w") { controller.closeTab() })
        menu.addItem(reopen)
        let renameTab = ActionMenuItem(title: "Rename Tab", keyEquivalent: f2) { controller.rename() }
        renameTab.keyEquivalentModifierMask = []
        menu.addItem(renameTab)
        menu.addItem(.separator())
        menu.addItem(ActionMenuItem(title: "Clear", keyEquivalent: "k") { controller.clearScrollback() })
        menu.addItem(ActionMenuItem(title: "Find", keyEquivalent: "f") { controller.perform(.find) })
        menu.addItem(ActionMenuItem(title: "Find Next", keyEquivalent: "g") { controller.perform(.findNext) })
        let findPrevious = ActionMenuItem(title: "Find Previous", keyEquivalent: "g") { controller.perform(.findPrevious) }
        findPrevious.keyEquivalentModifierMask = [.command, .shift]
        menu.addItem(findPrevious)
        menu.addItem(ActionMenuItem(title: "Open Scrollback in Editor") { controller.editScrollback() })
        menu.addItem(.separator())
        menu.addItem(ActionMenuItem(title: "Split Right", keyEquivalent: "d") { controller.split(.right) })
        let splitDown = ActionMenuItem(title: "Split Down", keyEquivalent: "d") { controller.split(.down) }
        splitDown.keyEquivalentModifierMask = [.command, .shift]
        menu.addItem(splitDown)
        menu.addItem(ActionMenuItem(title: "Previous Pane", keyEquivalent: "[") { controller.focusPane(next: false) })
        menu.addItem(ActionMenuItem(title: "Next Pane", keyEquivalent: "]") { controller.focusPane(next: true) })
        let arrows: [(String, Zellij.Direction, Int)] = [
            ("Pane Above", .up, NSUpArrowFunctionKey), ("Pane Below", .down, NSDownArrowFunctionKey),
            ("Pane Left", .left, NSLeftArrowFunctionKey), ("Pane Right", .right, NSRightArrowFunctionKey),
        ]
        for (title, direction, key) in arrows {
            let item = ActionMenuItem(title: title, keyEquivalent: String(Character(UnicodeScalar(key)!))) { controller.moveFocus(direction) }
            item.keyEquivalentModifierMask = [.command, .option]
            menu.addItem(item)
        }
        let resize = NSMenuItem(title: "Resize Pane", action: nil, keyEquivalent: "")
        let dividers = NSMenu(title: resize.title)
        for (title, direction, key) in [
            ("Move Divider Up", Zellij.Direction.up, NSUpArrowFunctionKey), ("Move Divider Down", .down, NSDownArrowFunctionKey),
            ("Move Divider Left", .left, NSLeftArrowFunctionKey), ("Move Divider Right", .right, NSRightArrowFunctionKey),
        ] {
            let item = ActionMenuItem(title: title, keyEquivalent: String(Character(UnicodeScalar(key)!))) { controller.resizePane(direction) }
            item.keyEquivalentModifierMask = [.command, .control]
            dividers.addItem(item)
        }
        resize.submenu = dividers
        menu.addItem(resize)
        menu.addItem(.separator())
        menu.addItem(ActionMenuItem(title: "Previous Tab", keyEquivalent: String(Character(UnicodeScalar(NSUpArrowFunctionKey)!))) {
            controller.perform(.previous)
        })
        menu.addItem(ActionMenuItem(title: "Next Tab", keyEquivalent: String(Character(UnicodeScalar(NSDownArrowFunctionKey)!))) {
            controller.perform(.next)
        })
        menu.addItem(.separator())
        for (index, tab) in controller.store.tabs.enumerated() {
            let item = ActionMenuItem(title: label(for: tab)) { controller.perform(.select(index)) }
            // A menu item takes one key, so the two-digit numbers are left to the keyboard.
            if index < 9 {
                item.keyEquivalent = String(index + 1)
                item.keyEquivalentModifierMask = [.command]
            }
            item.state = index == controller.store.selectedIndex ? .on : .off
            menu.addItem(item)
        }
    }
}

// MARK: - Side panel

extension AppDelegate: SidePanelHost {
    var settingsSnapshot: SettingsSnapshot { settings.snapshot }
    var calendarEnabled: Bool { settings.config.calendarOn }

    func calendarSeen() {
        seenMeetings.formUnion(JoinWindow.open(CalendarFeed.shared.todayIfGranted() ?? [], at: CalendarFeed.shared.now).map(\.id))
        checkMeetings()
    }

    func joinedMeeting(_ id: String) { joinedMeetings.insert(id) }

    func editSettings() {
        NSWorkspace.shared.open(BridgeConfig.ensureFile(at: settings.url))
    }

    func setSetting(_ key: String, to value: Any) { settings.set(key, to: value) }

    private func settingsChanged() {
        style = settings.style.resized(by: fontStep)
        Editor.command = settings.config.editorCommand
        applyTextSizes()
        applyPaneHighlight()
        for controller in windows {
            controller.applyStyle(style)
            controller.setCalendarEnabled(settings.config.calendarOn)
            controller.refreshPanel(settings: true)
        }
        watchMeetings()
    }

    /// beacon's name for each session, plus the Bridge tab it runs in.
    func describeSessions(_ ids: Set<String>, completion: @escaping ([String: SessionInfo]) -> Void) {
        guard let sessions else { return }
        sessionQueue.async {
            let described = sessions.describe(ids)
            DispatchQueue.main.async {
                var result = described
                for id in ids {
                    guard let (controller, tab) = self.tab(forClaudeSession: id) else { continue }
                    var info = result[id] ?? SessionInfo()
                    info.tab = tab.title
                    info.workspace = self.nameShown(for: controller) ? controller.name : nil
                    info.color = tab.beacon?.primary.color.rawValue ?? info.color
                    result[id] = info
                }
                completion(result)
            }
        }
    }

    func showSession(_ id: String) {
        guard let (controller, tab) = tab(forClaudeSession: id),
              let index = controller.store.tabs.firstIndex(where: { $0 === tab }) else { return }
        focus(controller)
        controller.perform(.select(index))
    }

    private func tab(forClaudeSession id: String) -> (WorkspaceWindowController, TabSession)? {
        for match in lastMatches where match.claudeSessionID == id {
            for controller in windows {
                if let tab = match.tabID.flatMap({ controller.store.tab(id: $0) }) ?? match.zellijSession.flatMap({ controller.store.tab(session: $0) }) {
                    return (controller, tab)
                }
            }
        }
        return nil
    }
}
