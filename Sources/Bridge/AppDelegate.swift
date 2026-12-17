import AppKit

/// Owns the workspaces. An open workspace is a window; closing one with Hibernate leaves its
/// sessions running, detached, until the Workspace menu or the Dock reopens it.
@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private(set) var windows: [WorkspaceWindowController] = []
    /// Workspaces closed with Hibernate, most recently closed last.
    private(set) var hibernated: [AppState.Workspace] = []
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
    private var beacon: BeaconMonitor?
    private var lastMatches: [BeaconMonitor.Match] = []
    /// The events tab search looks through, watched from the first search on.
    private var recentEvents: [BridgeEvent] = []
    private var eventsToken: UUID?
    private var debugHook: DebugHook?
    /// The meeting nudge (CALENDAR-08, CALENDAR-09): a check every 20 seconds while the calendar
    /// is on, the meetings it has already nudged about, and those whose page the user has seen.
    private var meetingTimer: Timer?
    private var meetingToken: UUID?
    private var nudgedMeetings: Set<String> = []
    private var seenMeetings: Set<String> = []
    private var saveWork: DispatchWorkItem?
    private var ready = false
    private var quitDecided = false
    private var poweringOff = false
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
        style = settings.style
        settings.onChange = { [weak self] in self?.settingsChanged() }
        settings.watch()
        sessions = SessionDirectory(stateDir: Paths.beaconStateDir(environment: ProcessInfo.processInfo.environment))
        buildMenus()
        if Channel.current == .dev { debugHook = DebugHook(app: self) }
        watchMeetings()

        // Windows first, so Bridge looks open while the login shell is read.
        for entry in saved?.workspaces ?? [] {
            if entry.isOpen { openWindow(for: entry) } else { hibernated.append(entry) }
        }
        if windows.isEmpty { openWindow(for: hibernated.popLast() ?? newWorkspaceEntry()) }
        NSApp.activate(ignoringOtherApps: true)

        NSWorkspace.shared.notificationCenter.addObserver(
            self,
            selector: #selector(willPowerOff),
            name: NSWorkspace.willPowerOffNotification,
            object: nil
        )

        DispatchQueue.global(qos: .userInitiated).async {
            let env = LoginEnvironment.capture()
            let zellij = Paths.zellijBinary(environment: env).map { Zellij(binary: $0, environment: env) }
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
                controller.showToast(saved?.hibernatedAt != nil ? "Resumed \(count) \(noun) from hibernation" : "Restored \(count) \(noun)")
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
    /// workspaces', then the hibernated ones' (SEARCH-01). ⌘P again closes it.
    func searchTabs(from controller: WorkspaceWindowController) {
        if controller.searchOpen { controller.closeSearch(); return }
        if eventsToken == nil {
            eventsToken = EventLog.shared.observe { [weak self] list in
                self?.recentEvents = list
                self?.windows.forEach { $0.updateSearch(events: list) }
            }
        }
        controller.showSearch(candidates: searchCandidates(front: controller), events: recentEvents) { [weak self] result in
            self?.go(to: result)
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

    /// The tabs' text from config.kdl's `tabs size=` plus the keyboard's step, and the panel's
    /// zoom by the same step (SETTINGS-09, SHORTCUT-10).
    private func applyTextSizes() {
        let base = settings.tabsTextSize
        TabCardView.textSize = min(TabCardView.maximumTextSize, max(TabCardView.minimumTextSize, base + fontStep))
        SidePanel.zoom = TabCardView.textSize / base
    }

    // MARK: Workspaces

    @discardableResult
    private func openWindow(for entry: AppState.Workspace) -> WorkspaceWindowController {
        let controller = WorkspaceWindowController(workspaceID: entry.id, name: entry.name, named: entry.named, frame: entry.frame, style: style)
        controller.onRenamed = { [weak self] in self?.workspacesChanged() }
        controller.setPinned(entry.sidebarPinned, width: CGFloat(entry.sidebarWidth))
        controller.onNeedsSave = { [weak self] in self?.scheduleSave() }
        controller.panelHost = self
        controller.setCalendarEnabled(settings.config.calendarOn)
        controller.onCloseRequest = { [weak self] controller in self?.confirmClose(controller) }
        controller.onLastTabExited = { [weak self] controller, kept in self?.confirmClose(controller, onCancel: kept) }
        controller.onAppAction = { [weak self] action, controller in
            switch action {
            case .newWorkspace: self?.newWorkspace()
            case .closeWorkspace: self?.confirmClose(controller)
            case .searchTabs: self?.searchTabs(from: controller)
            case .fontBigger: self?.adjustFont(by: 1)
            case .fontSmaller: self?.adjustFont(by: -1)
            case .fontReset: self?.adjustFont(by: nil)
            default: break
            }
        }
        windows.append(controller)
        controller.showWindow(nil)
        if ready {
            controller.setZellij(zellij)
            if !entry.tabs.isEmpty { controller.restore(entry.tabs, selectedIndex: entry.selectedIndex) }
            if controller.store.isEmpty { controller.newTab() }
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

    func newWorkspace() {
        openWindow(for: newWorkspaceEntry()).window?.makeKeyAndOrderFront(nil)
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
    /// or once the user has named it, so a rename always lands somewhere visible (WORKSPACE-04).
    private func nameShown(for controller: WorkspaceWindowController) -> Bool {
        windows.count > 1 || controller.named
    }

    private func workspacesChanged() {
        nameWorkspaces()
        windows.forEach { $0.setNameShown(nameShown(for: $0)) }
        scheduleSave()
    }

    /// Names each open workspace the user hasn't named after its tabs' projects (WORKSPACE-14).
    /// One with no project yet keeps the name it has.
    private func nameWorkspaces() {
        var taken = Set(hibernated.map(\.name))
        var automatic: [(WorkspaceWindowController, String)] = []
        for controller in windows {
            if !controller.named,
               let wanted = WorkspaceNaming.automaticName(projects: controller.tabProjects, selectedIndex: controller.store.selectedIndex) {
                automatic.append((controller, wanted))
            } else {
                taken.insert(controller.name)
            }
        }
        let names = WorkspaceNaming.distinct(automatic.map(\.1), taken: taken)
        for ((controller, _), name) in zip(automatic, names) where controller.name != name {
            controller.name = name
        }
    }

    /// True when the tabs are at most one, with no agent running in it (no Claude Code, Codex,
    /// or Grok Build, under rig or not): nothing there is worth a question before it goes.
    private func nothingToAsk(about tabs: [TabSession]) -> Bool {
        guard tabs.count <= 1 else { return false }
        guard let tab = tabs.first else { return true }
        if tab.beacon != nil { return false }
        return !ProcessInspector.tabsRunningAgents().contains(tab.id)
    }

    func confirmClose(_ controller: WorkspaceWindowController, onCancel: (() -> Void)? = nil) {
        guard let window = controller.window else { return }
        // A lone shell closes the way a terminal window does: without asking, and without
        // leaving a hibernated workspace behind (WORKSPACE-16).
        if nothingToAsk(about: controller.store.tabs) {
            close(controller, discard: true)
            return
        }
        let alert = NSAlert()
        alert.alertStyle = .informational
        alert.messageText = "Close “\(controller.name)”?"
        alert.informativeText = """
            Hibernate keeps its \(plural(controller.store.tabs.count, "tab")) running in zellij. Reopen the workspace from the Workspace menu or the Dock.

            Discard ends its sessions and the processes in them, and removes the workspace.
            """
        alert.addButton(withTitle: "Hibernate")
        alert.addButton(withTitle: "Discard").hasDestructiveAction = true
        alert.addButton(withTitle: "Cancel").keyEquivalent = "\u{1b}"
        alert.beginSheetModal(for: window) { [weak self] response in
            switch response {
            case .alertFirstButtonReturn: self?.close(controller, discard: false)
            case .alertSecondButtonReturn: self?.close(controller, discard: true)
            default: onCancel?()
            }
        }
    }

    func close(_ controller: WorkspaceWindowController, discard: Bool) {
        guard let index = windows.firstIndex(where: { $0 === controller }) else { return }
        var entry = controller.stateEntry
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
            if discard, let zellij {
                DispatchQueue.global(qos: .utility).async { sessions.forEach(zellij.deleteSession) }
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
        nameWorkspaces()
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
            windows.forEach { $0.setCalendarMarked(false) }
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

    /// Nudges once for each meeting whose Join button has appeared, and marks the calendar
    /// button until its page is seen. A page showing in a window counts as seen.
    func checkMeetings() {
        guard settings.config.calendarOn, let meetings = CalendarFeed.shared.todayIfGranted() else {
            windows.forEach { $0.setCalendarMarked(false) }
            return
        }
        // Forget other days' meetings, so the sets stay as small as a day's calendar.
        let today = Set(meetings.map(\.id))
        nudgedMeetings.formIntersection(today)
        seenMeetings.formIntersection(today)
        let open = JoinWindow.open(meetings, at: CalendarFeed.shared.now)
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
        let unseen = !ids.subtracting(seenMeetings).isEmpty
        windows.forEach { $0.setCalendarMarked(unseen) }
    }

    // MARK: Persistence

    private func currentState(hibernated stamp: Bool) -> AppState {
        AppState(hibernatedAt: stamp ? Date() : nil, workspaces: windows.map(\.stateEntry) + hibernated)
    }

    private func scheduleSave() {
        guard ready, !quitDecided else { return }
        saveWork?.cancel()
        let work = DispatchWorkItem { [weak self] in
            guard let self, !self.quitDecided else { return }
            StateFile.save(self.currentState(hibernated: false))
        }
        saveWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5, execute: work)
    }

    // MARK: Quit: hibernate or discard

    @objc private func willPowerOff(_ notification: Notification) { poweringOff = true }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        if quitDecided { return .terminateNow }
        let openTabs = windows.reduce(0) { $0 + $1.store.tabs.count }
        let sleepingTabs = hibernated.reduce(0) { $0 + $1.tabs.count }
        guard ready, openTabs + sleepingTabs > 0 else { return .terminateNow }
        if poweringOff || (hibernated.allSatisfy(\.tabs.isEmpty) && nothingToAsk(about: windows.flatMap(\.store.tabs))) {
            // Logout and shutdown can't wait on a question, and a lone shell isn't worth one
            // (HIBERNATE-08); either way, keep everything.
            hibernateAll { NSApp.reply(toApplicationShouldTerminate: true) }
            return .terminateLater
        }

        let alert = NSAlert()
        alert.alertStyle = .informational
        alert.messageText = "Quit \(Channel.current.appName)?"
        let open = windows.count == 1 ? "your \(plural(openTabs, "tab"))" : "\(plural(openTabs, "tab")) in \(windows.count) workspaces"
        let sleeping = hibernated.isEmpty ? "" : ", hibernated workspaces included"
        alert.informativeText = """
            Hibernate keeps \(open) running in zellij and reopens them when Bridge opens again.

            Discard ends every session\(sleeping), and Bridge starts fresh next time.
            """
        alert.addButton(withTitle: "Hibernate")
        alert.addButton(withTitle: "Discard").hasDestructiveAction = true
        alert.addButton(withTitle: "Cancel").keyEquivalent = "\u{1b}"
        let decide: (NSApplication.ModalResponse) -> Void = { [weak self] response in
            switch response {
            case .alertFirstButtonReturn: self?.hibernateAll { NSApp.reply(toApplicationShouldTerminate: true) }
            case .alertSecondButtonReturn: self?.discardAll { NSApp.reply(toApplicationShouldTerminate: true) }
            default: NSApp.reply(toApplicationShouldTerminate: false)
            }
        }
        if let front = current, let window = front.window {
            if window.isMiniaturized { window.deminiaturize(nil) }
            front.showWindow(nil)
            alert.beginSheetModal(for: window, completionHandler: decide)
        } else {
            decide(alert.runModal())
        }
        return .terminateLater
    }

    private func plural(_ count: Int, _ noun: String) -> String { "\(count) \(noun)\(count == 1 ? "" : "s")" }

    /// The quit alert's two choices, without the alert (DebugHook).
    func debugQuit(hibernate: Bool) {
        let finish = { NSApp.terminate(nil) }
        if hibernate { hibernateAll(then: finish) } else { discardAll(then: finish) }
    }

    private func hibernateAll(then done: @escaping () -> Void) {
        saveWork?.cancel()
        StateFile.save(currentState(hibernated: true))
        quitDecided = true
        beacon?.stop()
        Log.info("hibernate: \(windows.flatMap { $0.store.tabs.map(\.sessionName) }.joined(separator: ","))")
        detachEverything(then: done)
    }

    private func discardAll(then done: @escaping () -> Void) {
        saveWork?.cancel()
        quitDecided = true
        beacon?.stop()
        StateFile.delete()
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
            guard let self, let current = self.current else { return }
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

    /// Open workspaces (the front one checked), then hibernated ones, which reopen.
    private func addWorkspaceItems(to menu: NSMenu) {
        let front = current
        for controller in windows {
            let item = ActionMenuItem(title: controller.name) { [weak self] in self?.focus(controller) }
            item.state = controller === front ? .on : .off
            menu.addItem(item)
        }
        guard !hibernated.isEmpty else { return }
        menu.addItem(.separator())
        let header = NSMenuItem(title: "Hibernated", action: nil, keyEquivalent: "")
        header.isEnabled = false
        menu.addItem(header)
        for entry in hibernated.reversed() {
            let tabs = plural(entry.tabs.count, "tab")
            menu.addItem(ActionMenuItem(title: "\(entry.name)  (\(tabs))") { [weak self] in self?.reopen(entry.id) })
        }
    }

    // MARK: Menus

    private func buildMenus() {
        let main = NSMenu()
        let appName = Channel.current.appName

        let appMenu = NSMenu()
        appMenu.addItem(withTitle: "About \(appName)", action: #selector(NSApplication.orderFrontStandardAboutPanel(_:)), keyEquivalent: "")
        appMenu.addItem(.separator())
        appMenu.addItem(ActionMenuItem(title: "Settings…", keyEquivalent: ",") { [weak self] in
            if let current = self?.current { current.togglePanel(.settings) } else { self?.editSettings() }
        })
        appMenu.addItem(.separator())
        appMenu.addItem(withTitle: "Hide \(appName)", action: #selector(NSApplication.hide(_:)), keyEquivalent: "h")
        let hideOthers = appMenu.addItem(withTitle: "Hide Others", action: #selector(NSApplication.hideOtherApplications(_:)), keyEquivalent: "h")
        hideOthers.keyEquivalentModifierMask = [.command, .option]
        appMenu.addItem(withTitle: "Show All", action: #selector(NSApplication.unhideAllApplications(_:)), keyEquivalent: "")
        appMenu.addItem(.separator())
        appMenu.addItem(withTitle: "Quit \(appName)…", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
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
        let events = ActionMenuItem(title: "Events", keyEquivalent: ".") { [weak self] in self?.current?.togglePanel(.events) }
        view.addItem(events)
        let info = ActionMenuItem(title: "Session Info", keyEquivalent: "i") { [weak self] in self?.current?.togglePanel(.session) }
        view.addItem(info)
        view.addItem(ActionMenuItem(title: "Calendar", keyEquivalent: "j") { [weak self] in self?.current?.togglePanel(.calendar) })
        view.addItem(ActionMenuItem(title: "Search Tabs…", keyEquivalent: "p") { [weak self] in
            if let current = self?.current { self?.searchTabs(from: current) }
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
            menu.addItem(ActionMenuItem(title: "Rename Workspace…") { [weak self] in self?.current?.renameWorkspace() })
            let close = ActionMenuItem(title: "Close Workspace…", keyEquivalent: "w") { [weak self] in
                if let current = self?.current { self?.confirmClose(current) }
            }
            close.keyEquivalentModifierMask = [.command, .shift]
            menu.addItem(close)
            menu.addItem(.separator())
            addWorkspaceItems(to: menu)
            return
        }
        guard menu === tabMenu, let controller = current else { return }
        menu.addItem(ActionMenuItem(title: "New Tab", keyEquivalent: "t") { controller.newTab() })
        menu.addItem(ActionMenuItem(title: "Close Tab…") { controller.confirmClose() })
        menu.addItem(ActionMenuItem(title: "Rename Tab…") { controller.rename() })
        menu.addItem(.separator())
        menu.addItem(ActionMenuItem(title: "Split Right", keyEquivalent: "d") { controller.split(.right) })
        let splitDown = ActionMenuItem(title: "Split Down", keyEquivalent: "d") { controller.split(.down) }
        splitDown.keyEquivalentModifierMask = [.command, .shift]
        menu.addItem(splitDown)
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
            if index < Shortcuts.reachableTabs {
                item.keyEquivalent = "\((index % 9) + 1)"
                item.keyEquivalentModifierMask = index < 9 ? [.command] : [.command, .shift]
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

    func editSettings() {
        NSWorkspace.shared.open(BridgeConfig.ensureFile(at: settings.url))
    }

    func setSetting(_ key: String, to value: Any) { settings.set(key, to: value) }

    private func settingsChanged() {
        style = settings.style.resized(by: fontStep)
        applyTextSizes()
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
