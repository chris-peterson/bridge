import AppKit

/// Lets a script drive and photograph Bridge Dev, for checking layout without Screen Recording
/// rights or Accessibility. Only Bridge Dev listens. Post the distributed notification
/// `codes.bridgeai.bridge.dev.debug` with `{"action": …}`; actions apply to the workspace in
/// front: snapshot, newTab, select:<n>, number:<digit> (⌘ and the digit), cmdKey:<digit> and cmdUp (⌘ and the digit as key events, and letting go of ⌘), next, previous, togglePin, fitSidebar (a double-click on the pinned sidebar's edge), reveal, hide,
/// command, idle, splitRight, splitDown, nextPane and previousPane (the Tab menu's; press:cmd+] is the key), drag:<column>,<row>,<column>,<row> and doubleClick:<column>,<row> (on what lies at a cell of the terminal), ctrl:<letter>, escape, newWorkspace, focus:<n>,
/// settings, session, search (⌘P), search:<query>, expose (⌘`), expose:<query>, exposeKey:<up|down|left|right|return>, panelClose, panelSnapshot (panel.png, since a window capture leaves the
/// web view out), event:<n> (the nth of the tab's recent events), back, js:<script> (logged),
/// rename:<name>, calendarClock:<minutes> (shifts the calendar page's and the meeting nudge's clock), tabHover:<n> (the pointer in the sidebar and on a tab; -1 takes it away), performClose (the window's close button), closeTab (⌘W), reopenTab (⇧⌘T), tabMenu (the Tab menu's items, logged), closeWorkspace, discardWorkspace, reopen, hibernate, discard,
/// frame:<x>,<y>,<width>,<height>, zoom (the green button's option-click), fullScreen, exitButton and exitButtonHide (the Exit Full Screen button, WORKSPACE-07), renameTab (the session page's name field, as a double-click on a tab opens it), windowFrame (logged).
/// cmdHover:<column>,<row> and cmdClick:<column>,<row> (the pointer over, or a click on, that cell of the terminal from 0,0, ⌘ held; cmdHover takes its own snapshot).
/// rightClick:<column>,<row> (a right-click on that cell, which opens zellij's own menu).
/// drop:<column>,<row>,<path> (a file dropped on that cell, from past the drag itself, which only the pointer can make).
/// tabContext:<n> and searchContext:<n> (a right-click on the nth tab, or search result, from 0: photographs its menu over the window, logs its items, and puts it away; a `,<item>` after chooses that item instead; ctrlTabContext:<n> and ctrlSearchContext:<n> do it with a ⌃-click).
/// front (raises the window without taking the keyboard: macOS stops drawing one that others cover, so its terminal photographs stale).
/// press:<key> (a key event through the key monitor to whatever has the keyboard, as `press:cmd+shift+g`, `press:return`, `press:escape`, `press:delete`, or `press:/`) and type:<text> (the same for each character).
/// A snapshot of the front window lands in the state folder as `snapshot.png`.
@MainActor
final class DebugHook: NSObject {
    static let notification = Notification.Name("codes.bridgeai.bridge.dev.debug")
    private weak var app: AppDelegate?
    /// The context menu a posted right-click opened.
    private var openedMenu: NSMenu?

    init(app: AppDelegate) {
        self.app = app
        super.init()
        DistributedNotificationCenter.default().addObserver(
            self,
            selector: #selector(received(_:)),
            name: Self.notification,
            object: nil,
            suspensionBehavior: .deliverImmediately
        )
        Log.info("debug hook on")
    }

    /// An action's name and what follows its first colon; nil for an action without one.
    nonisolated static func split(_ action: String) -> (name: String, argument: String)? {
        let parts = action.split(separator: ":", maxSplits: 1, omittingEmptySubsequences: false).map(String.init)
        return parts.count == 2 ? (parts[0], parts[1]) : nil
    }

    @objc private func received(_ note: Notification) {
        guard let action = note.userInfo?["action"] as? String, let app else { return }
        Log.info("debug: \(action)")
        // Workspace-level actions first; they need no window in front.
        switch action {
        case "newWorkspace": return app.newWorkspace()
        case "reopenTab": return app.reopenClosedTab()
        case "tabMenu":
            guard let menu = NSApp.mainMenu?.item(withTitle: "Tab")?.submenu else { return }
            app.menuNeedsUpdate(menu)
            return Log.info("tab menu: \(menu.items.filter { !$0.isSeparatorItem }.map(\.title).joined(separator: ", "))")
        case "reopen": if let last = app.hibernated.last { app.reopen(last.id) }; return
        case "hibernate": return app.debugQuit(hibernate: true)
        case "discard": return app.debugQuit(hibernate: false)
        case "about":
            // The About panel is its own window: show it, then photograph it rather than the workspace.
            AppDelegate.showAbout()
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in
                self?.snapshot(NSApp.windows.first { $0.isVisible && !($0.windowController is WorkspaceWindowController) })
            }
            return
        default: break
        }
        let split = Self.split(action)
        switch split?.name {
        case "calendarClock":
            guard let minutes = split.flatMap({ Double($0.argument) }) else { return }
            CalendarFeed.shared.clockOffset = minutes * 60
            CalendarFeed.shared.changed()
            return app.checkMeetings()
        case "focus":
            guard let index = split.flatMap({ Int($0.argument) }), app.windows.indices.contains(index) else { return }
            return app.focus(app.windows[index])
        default: break
        }
        guard let controller = app.current else { return }
        switch action {
        case "snapshot": snapshot(controller.window)
        case "front": controller.window?.orderFrontRegardless()
        case "newTab": controller.newTab()
        case "closeTab": controller.closeTab()
        case "next": controller.perform(.next)
        case "previous": controller.perform(.previous)
        case "togglePin": controller.togglePinned()
        case "fitSidebar": controller.debugFitSidebar()
        case "reveal": controller.debugReveal(true)
        case "hide": controller.debugReveal(false)
        case "command": controller.debugPointer(command: true)
        case "idle": controller.debugPointer(command: false)
        case "splitRight": controller.split(.right)
        case "splitDown": controller.split(.down)
        case "nextPane": controller.focusPane(next: true)
        case "previousPane": controller.focusPane(next: false)
        case "settings": controller.showPanel(.settings)
        case "session": controller.showPanel(.session)
        case "calendar": controller.showPanel(.calendar)
        case "calendarHover": controller.debugCalendarHover(true)
        case "calendarLeave": controller.debugCalendarHover(false)
        case "search": app.searchTabs(from: controller)
        case "expose": app.expose(from: controller)
        case "panelClose": controller.closePanel()
        case "panelSnapshot": controller.debugPanel(snapshot: Paths.appSupport.appendingPathComponent("panel.png"))
        case "back": controller.debugPanel(open: nil)
        case "performClose": controller.window?.performClose(nil)
        case "closeWorkspace": app.close(controller, discard: false)
        case "discardWorkspace": app.close(controller, discard: true)
        case "cmdUp": releaseCommand(controller.window)
        case "escape": controller.store.selected?.terminal.send([0x1b])
        case "zoom": controller.window?.zoom(nil)
        case "fullScreen": controller.window?.toggleFullScreen(nil)
        case "renameTab": controller.rename()
        case "exitButton": controller.debugExitFullScreen(true)
        case "exitButtonHide": controller.debugExitFullScreen(false)
        case "windowFrame":
            if let window = controller.window {
                Log.info("window frame: \(window.frame) screen: \(window.screen?.frame ?? .zero) full-screen: \(window.styleMask.contains(.fullScreen))")
            }
        default:
            if let split { received(split.name, split.argument, app: app, controller: controller) }
        }
    }

    /// The actions that take an argument, `name:argument`, on the front window.
    private func received(_ name: String, _ argument: String, app: AppDelegate, controller: WorkspaceWindowController) {
        let number = Int(argument)
        let terminal = controller.store.selected?.terminal
        switch name {
        case "select":
            if let number { controller.perform(.select(number)) }
        case "cmdKey":
            // ⌘ and the digit as the keyboard would send them, through the key monitor.
            if let number { postKeys(number, to: controller.window) }
        case "press":
            press(argument, in: controller.window)
        case "type":
            for character in argument { press(String(character), in: controller.window) }
        case "number":
            // As ⌘ and the digit would, waiting for another past nine tabs.
            if let number { controller.typeNumber(number) }
        case "js":
            controller.debugPanel(evaluate: argument)
        case "event":
            if let number { controller.debugPanel(open: number) }
        case "search":
            if !controller.searchOpen { app.searchTabs(from: controller) }
            controller.debugSearch(argument)
        case "expose":
            if !controller.exposeOpen { app.expose(from: controller) }
            controller.debugExpose(argument)
        case "exposeKey":
            controller.debugExpose(key: argument)
        case "rename":
            // As the Rename Workspace sheet does: an empty name hands naming back to the app.
            controller.named = !argument.isEmpty
            if !argument.isEmpty { controller.name = argument }
            controller.onRenamed?()
        case "frame":
            let parts = argument.split(separator: ",").compactMap { Double($0) }
            if parts.count == 4 { controller.window?.setFrame(NSRect(x: parts[0], y: parts[1], width: parts[2], height: parts[3]), display: true) }
        case "cmdHover":
            // SwiftTerm underlines a link only once it has seen ⌘ go down. Photographed at once:
            // the next pointer refresh finds the real ⌘ up and drops the underline.
            if let down = commandKey(down: true, in: controller.window) { terminal?.flagsChanged(with: down) }
            commandPointer(argument, [.mouseMoved], in: controller)
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) { [weak self] in
                self?.snapshot(controller.window)
                if let up = self?.commandKey(down: false, in: controller.window) { terminal?.flagsChanged(with: up) }
            }
        case "cmdClick":
            commandPointer(argument, [.leftMouseDown, .leftMouseUp], in: controller)
        case "rightClick":
            // Held for a moment, as a hand would.
            commandPointer(argument, [.rightMouseDown], command: false, in: controller)
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) { [weak self] in
                self?.commandPointer(argument, [.rightMouseUp], command: false, in: controller)
            }
        case "drag", "doubleClick":
            pointer(argument, doubleClicks: name == "doubleClick", in: controller)
        case "drop":
            let parts = argument.split(separator: ",", maxSplits: 2)
            if parts.count == 3, let terminal, let point = point(parts[0], parts[1], in: terminal) {
                terminal.drop([String(parts[2])], at: point)
            }
        case "tabHover": controller.debugSidebarHover(Int(argument))
        case "tabContext": openContextMenu(argument, on: controller.debugTabRow, control: false)
        case "ctrlTabContext": openContextMenu(argument, on: controller.debugTabRow, control: true)
        case "searchContext": openContextMenu(argument, on: controller.debugSearchRow, control: false)
        case "ctrlSearchContext": openContextMenu(argument, on: controller.debugSearchRow, control: true)
        case "ctrl":
            // Types Ctrl+<letter> into the selected tab, as the keyboard would.
            if let letter = argument.first?.asciiValue { terminal?.send([letter & 0x1f]) }
        default: break
        }
    }

    /// Opens the menu of the row `<n>` or `<n>,<item>` names, and chooses that item.
    private func openContextMenu(_ argument: String, on row: (Int) -> NSView?, control: Bool) {
        let parts = argument.split(separator: ",", maxSplits: 1).map(String.init)
        guard let index = parts.first.flatMap({ Int($0) }), let view = row(index) else { return }
        openContextMenu(on: view, control: control, choosing: parts.count == 2 ? parts[1] : nil)
    }

    /// Right-clicks the middle of a view, so its menu opens as the pointer would open it. A
    /// ⌃-click goes straight to the view it lands on: a window that isn't in front, as Bridge Dev
    /// isn't while a script drives it, keeps the first left click to come forward. The menu then
    /// holds the event loop until it's put away.
    private func openContextMenu(on view: NSView, control: Bool, choosing title: String?) {
        guard let window = view.window,
              let event = NSEvent.mouseEvent(with: control ? .leftMouseDown : .rightMouseDown, location: view.convert(NSPoint(x: view.bounds.midX, y: view.bounds.midY), to: nil),
                                             modifierFlags: control ? .control : [], timestamp: ProcessInfo.processInfo.systemUptime,
                                             windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1) else { return }
        openedMenu = nil
        NotificationCenter.default.addObserver(self, selector: #selector(menuOpened(_:)), name: NSMenu.didBeginTrackingNotification, object: nil)
        if control {
            let target = window.contentView?.superview?.hitTest(event.locationInWindow)
            nonisolated(unsafe) let click = event
            // Once this handler returns, since the menu holds whatever opens it until it closes.
            RunLoop.main.perform { MainActor.assumeIsolated { target?.mouseDown(with: click) } }
        } else {
            NSApp.postEvent(event, atStart: false)
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { [weak self] in
            guard let self else { return }
            NotificationCenter.default.removeObserver(self, name: NSMenu.didBeginTrackingNotification, object: nil)
            guard let menu = self.openedMenu else { return Log.info("context menu: none") }
            Log.info("context menu: \(menu.items.map { $0.isEnabled ? $0.title : "\($0.title) (disabled)" }.joined(separator: ", "))")
            self.snapshot(window, withMenu: true)
            menu.cancelTrackingWithoutAnimation()
            guard let title, let index = menu.items.firstIndex(where: { $0.title == title && $0.isEnabled }) else { return }
            DispatchQueue.main.async { menu.performActionForItem(at: index) }
        }
    }

    @objc private func menuOpened(_ note: Notification) { openedMenu = note.object as? NSMenu }

    /// Hands the selected terminal mouse events on a cell, as `cmdHover`, `cmdClick`, and
    /// `rightClick` ask.
    private func commandPointer(_ cell: String, _ types: [NSEvent.EventType], command: Bool = true, in controller: WorkspaceWindowController) {
        let parts = cell.split(separator: ",")
        guard parts.count == 2, let window = controller.window, let terminal = controller.store.selected?.terminal,
              let point = point(parts[0], parts[1], in: terminal) else { return }
        for type in types {
            guard var event = NSEvent.mouseEvent(with: type, location: terminal.convert(point, to: nil), modifierFlags: command ? .command : [],
                                                 timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber,
                                                 context: nil, eventNumber: 0, clickCount: type == .mouseMoved ? 0 : 1, pressure: 0) else { continue }
            // AppKit makes every mouse event the left button's.
            if type == .rightMouseDown || type == .rightMouseUp, let right = event.cgEvent {
                right.setIntegerValueField(.mouseEventButtonNumber, value: 1)
                event = NSEvent(cgEvent: right) ?? event
            }
            switch type {
            case .leftMouseDown: terminal.mouseDown(with: event)
            case .leftMouseUp: terminal.mouseUp(with: event)
            case .rightMouseDown: terminal.rightMouseDown(with: event)
            case .rightMouseUp: terminal.rightMouseUp(with: event)
            default: terminal.mouseMoved(with: event)
            }
        }
    }

    /// Drags from one cell of the terminal to another, `<column>,<row>,<column>,<row>`, writing
    /// `snapshot.png` before letting go, or double-clicks a cell. Whatever view lies there gets
    /// the events directly, since a window that isn't in front keeps the first click.
    private func pointer(_ argument: String, doubleClicks: Bool, in controller: WorkspaceWindowController) {
        let cells = argument.split(separator: ",")
        guard cells.count == (doubleClicks ? 2 : 4), let window = controller.window, let terminal = controller.store.selected?.terminal,
              let start = point(cells[0], cells[1], in: terminal), let end = point(cells[cells.count - 2], cells[cells.count - 1], in: terminal) else { return }
        let target = window.contentView?.superview?.hitTest(terminal.convert(start, to: nil))
        func send(_ type: NSEvent.EventType, _ progress: CGFloat, clicks: Int = 1) {
            let point = NSPoint(x: start.x + (end.x - start.x) * progress, y: start.y + (end.y - start.y) * progress)
            guard let event = NSEvent.mouseEvent(with: type, location: terminal.convert(point, to: nil), modifierFlags: [],
                                                 timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber,
                                                 context: nil, eventNumber: 0, clickCount: clicks, pressure: 1) else { return }
            switch type {
            case .leftMouseDown: target?.mouseDown(with: event)
            case .leftMouseUp: target?.mouseUp(with: event)
            default: target?.mouseDragged(with: event)
            }
        }
        Log.info("\(doubleClicks ? "double-click" : "drag") on \(target.map { String(describing: type(of: $0)) } ?? "nothing")")
        send(.leftMouseDown, 0)
        if doubleClicks {
            send(.leftMouseUp, 0)
            send(.leftMouseDown, 0, clicks: 2)
            return send(.leftMouseUp, 0, clicks: 2)
        }
        let steps = 20
        for step in 1...steps {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.016 * Double(step)) { send(.leftMouseDragged, CGFloat(step) / CGFloat(steps)) }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.9) { [weak self] in
            self?.snapshot(window)
            send(.leftMouseUp, 1)
        }
    }

    /// The middle of a cell of the terminal, from 0,0.
    private func point(_ column: Substring, _ row: Substring, in terminal: BridgeTerminalView) -> NSPoint? {
        guard let column = Double(column), let row = Double(row) else { return nil }
        let size = terminal.caretFrame.size
        return NSPoint(x: (column + 0.5) * size.width, y: terminal.bounds.height - (row + 0.5) * size.height)
    }

    /// Posts ⌘ down and the digit's key, leaving ⌘ held until `cmdUp`. Posted to the app's own
    /// queue, so the key monitor sees them as it sees the keyboard's, with no Accessibility grant.
    private func postKeys(_ digit: Int, to window: NSWindow?) {
        guard let window, let code = digit == 0 ? Shortcuts.key0 : Shortcuts.digitKeyCodes.first(where: { $0.value == digit })?.key else { return }
        let time = ProcessInfo.processInfo.systemUptime
        func key(_ type: NSEvent.EventType, _ flags: NSEvent.ModifierFlags, _ code: UInt16, _ text: String) -> NSEvent? {
            NSEvent.keyEvent(with: type, location: .zero, modifierFlags: flags, timestamp: time, windowNumber: window.windowNumber,
                             context: nil, characters: text, charactersIgnoringModifiers: text, isARepeat: false, keyCode: code)
        }
        let text = "\(digit)"
        for event in [key(.flagsChanged, .command, 55, ""), key(.keyDown, .command, code, text), key(.keyUp, .command, code, text)] {
            if let event { NSApp.postEvent(event, atStart: false) }
        }
    }

    /// Posts one key, down and up, with the modifiers named before it (`cmd+shift+g`). Its key
    /// code is right only where Bridge or AppKit reads it.
    private func press(_ combination: String, in window: NSWindow?) {
        guard let window else { return }
        let names = combination.count == 1 ? [combination] : combination.components(separatedBy: "+")
        guard let key = names.last else { return }
        let modifiers: [String: NSEvent.ModifierFlags] = ["cmd": .command, "shift": .shift, "opt": .option, "ctrl": .control]
        let flags = names.dropLast().reduce(into: NSEvent.ModifierFlags()) { $0.formUnion(modifiers[$1] ?? []) }
        let named: [String: (UInt16, String)] = ["return": (36, "\r"), "escape": (53, "\u{1b}"), "delete": (51, "\u{7f}"),
                                               "up": (Shortcuts.upArrow, "\u{f700}"), "down": (Shortcuts.downArrow, "\u{f701}"),
                                               "left": (Shortcuts.leftArrow, "\u{f702}"), "right": (Shortcuts.rightArrow, "\u{f703}")]
        let digits = Shortcuts.digitKeyCodes.map { (String($1), $0) }
        let codes: [String: UInt16] = [
            "f": Shortcuts.keyF, "g": Shortcuts.keyG, "k": Shortcuts.keyK, "p": Shortcuts.keyP, "r": Shortcuts.keyR, "/": Shortcuts.slash,
            "[": Shortcuts.leftBracket, "]": Shortcuts.rightBracket,
        ].merging(digits) { code, _ in code }
        let (code, text) = named[key] ?? (codes[key] ?? .max, key)
        for type in [NSEvent.EventType.keyDown, .keyUp] {
            guard let event = NSEvent.keyEvent(with: type, location: .zero, modifierFlags: flags, timestamp: ProcessInfo.processInfo.systemUptime,
                                               windowNumber: window.windowNumber, context: nil, characters: text, charactersIgnoringModifiers: text,
                                               isARepeat: false, keyCode: code) else { continue }
            NSApp.postEvent(event, atStart: false)
        }
    }

    /// Lets go of ⌘, as `cmdUp` asks.
    private func releaseCommand(_ window: NSWindow?) {
        guard let event = commandKey(down: false, in: window) else { return }
        NSApp.postEvent(event, atStart: false)
    }

    private func commandKey(down: Bool, in window: NSWindow?) -> NSEvent? {
        guard let window else { return nil }
        return NSEvent.keyEvent(with: .flagsChanged, location: .zero, modifierFlags: down ? .command : [], timestamp: ProcessInfo.processInfo.systemUptime,
                                windowNumber: window.windowNumber, context: nil, characters: "", charactersIgnoringModifiers: "",
                                isARepeat: false, keyCode: 55)
    }

    /// Captures Bridge's own window, which needs no Screen Recording grant. A view or layer
    /// render can't stand in: SwiftTerm draws rows into tiles those renders don't see.
    /// CGWindowListCreateImageFromArray is gone from the SDK headers, so it is looked up at run time.
    private func snapshot(_ window: NSWindow?, withMenu: Bool = false) {
        typealias CreateImage = @convention(c) (CGRect, CFArray, UInt32) -> Unmanaged<CGImage>?
        guard let window,
              let symbol = dlsym(UnsafeMutableRawPointer(bitPattern: -2), "CGWindowListCreateImageFromArray") else {
            Log.info("snapshot: CGWindowListCreateImageFromArray unavailable")
            return
        }
        let create = unsafeBitCast(symbol, to: CreateImage.self)
        // An open menu is a window of its own, in front of this one.
        let numbers = (withMenu ? menuWindows() : []) + [window.windowNumber]
        var ids = numbers.map { UnsafeRawPointer(bitPattern: $0) }
        // kCGWindowImageBoundsIgnoreFraming, BestResolution
        guard let array = CFArrayCreate(nil, &ids, ids.count, nil), let image = create(.null, array, 1 << 0 | 1 << 3)?.takeRetainedValue() else {
            Log.info("snapshot: capture failed")
            return
        }
        let url = Paths.appSupport.appendingPathComponent("snapshot.png")
        try? NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])?.write(to: url)
    }

    private func menuWindows() -> [Int] {
        let windows = CGWindowListCopyWindowInfo(.optionOnScreenOnly, kCGNullWindowID) as? [[String: Any]] ?? []
        return windows.filter {
            $0[kCGWindowOwnerPID as String] as? Int32 == ProcessInfo.processInfo.processIdentifier
                && $0[kCGWindowLayer as String] as? Int == Int(CGWindowLevelForKey(.popUpMenuWindow))
        }.compactMap { $0[kCGWindowNumber as String] as? Int }
    }
}
