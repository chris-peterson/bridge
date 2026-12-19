import AppKit

/// Lets a script drive and photograph Bridge Dev, for checking layout without Screen Recording
/// rights or Accessibility. Only Bridge Dev listens. Post the distributed notification
/// `codes.bridgeai.bridge.dev.debug` with `{"action": …}`; actions apply to the workspace in
/// front: snapshot, newTab, select:<n>, number:<digit> (⌘ and the digit), next, previous, togglePin, reveal, hide,
/// command, idle, splitRight, splitDown, nextPane, previousPane, ctrl:<letter>, escape, newWorkspace, focus:<n>,
/// settings, session, search (⌘P), search:<query>, overview (⌘`), overview:<query>, overviewKey:<up|down|left|right|return>, panelClose, panelSnapshot (panel.png, since a window capture leaves the
/// web view out), event:<n> (the nth of the tab's recent events), back, js:<script> (logged),
/// rename:<name>, calendarClock:<minutes> (shifts the calendar page's and the meeting nudge's clock), performClose (the window's close button), closeWorkspace, discardWorkspace, reopen, hibernate, discard,
/// frame:<x>,<y>,<width>,<height>, zoom (the green button's option-click), fullScreen, exitButton and exitButtonHide (the Exit Full Screen button, WORKSPACE-18), renameTab (the session page's name field, as a double-click on a tab opens it), windowFrame (logged).
/// A snapshot of the front window lands in the state folder as `snapshot.png`.
@MainActor
final class DebugHook: NSObject {
    static let notification = Notification.Name("codes.bridgeai.bridge.dev.debug")
    private weak var app: AppDelegate?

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

    @objc private func received(_ note: Notification) {
        guard let action = note.userInfo?["action"] as? String, let app else { return }
        Log.info("debug: \(action)")
        // Workspace-level actions first; they need no window in front.
        switch action {
        case "newWorkspace": return app.newWorkspace()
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
        if action.hasPrefix("calendarClock:"), let minutes = Double(action.dropFirst(14)) {
            CalendarFeed.shared.clockOffset = minutes * 60
            CalendarFeed.shared.changed()
            return app.checkMeetings()
        }
        if action.hasPrefix("focus:"), let index = Int(action.dropFirst(6)), app.windows.indices.contains(index) {
            return app.focus(app.windows[index])
        }
        guard let controller = app.current else { return }
        switch action {
        case "snapshot": snapshot(controller.window)
        case "newTab": controller.newTab()
        case "next": controller.perform(.next)
        case "previous": controller.perform(.previous)
        case "togglePin": controller.togglePinned()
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
        case "overview": app.overview(from: controller)
        case "panelClose": controller.closePanel()
        case "panelSnapshot": controller.debugPanel(snapshot: Paths.appSupport.appendingPathComponent("panel.png"))
        case "back": controller.debugPanel(open: nil)
        case "performClose": controller.window?.performClose(nil)
        case "closeWorkspace": app.close(controller, discard: false)
        case "discardWorkspace": app.close(controller, discard: true)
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
            if action.hasPrefix("select:"), let index = Int(action.dropFirst(7)) {
                controller.perform(.select(index))
            } else if action.hasPrefix("number:"), let digit = Int(action.dropFirst(7)) {
                // As ⌘ and the digit would, waiting for another past nine tabs.
                controller.typeNumber(digit)
            } else if action.hasPrefix("js:") {
                controller.debugPanel(evaluate: String(action.dropFirst(3)))
            } else if action.hasPrefix("event:"), let index = Int(action.dropFirst(6)) {
                controller.debugPanel(open: index)
            } else if action.hasPrefix("search:") {
                if !controller.searchOpen { app.searchTabs(from: controller) }
                controller.debugSearch(String(action.dropFirst(7)))
            } else if action.hasPrefix("overview:") {
                if !controller.overviewOpen { app.overview(from: controller) }
                controller.debugOverview(String(action.dropFirst(9)))
            } else if action.hasPrefix("overviewKey:") {
                controller.debugOverview(key: String(action.dropFirst(12)))
            } else if action.hasPrefix("rename:") {
                // As the Rename Workspace sheet does: an empty name hands naming back to the app.
                let name = String(action.dropFirst(7))
                controller.named = !name.isEmpty
                if !name.isEmpty { controller.name = name }
                controller.onRenamed?()
            } else if action.hasPrefix("frame:") {
                let parts = action.dropFirst(6).split(separator: ",").compactMap { Double($0) }
                if parts.count == 4 { controller.window?.setFrame(NSRect(x: parts[0], y: parts[1], width: parts[2], height: parts[3]), display: true) }
            } else if action.hasPrefix("ctrl:"), let letter = action.dropFirst(5).first?.asciiValue {
                // Types Ctrl+<letter> into the selected tab, as the keyboard would.
                controller.store.selected?.terminal.send([letter & 0x1f])
            }
        }
    }

    /// Captures Bridge's own window, which needs no Screen Recording grant. A view or layer
    /// render can't stand in: SwiftTerm draws rows into tiles those renders don't see.
    /// CGWindowListCreateImage is gone from the SDK headers, so it is looked up at run time.
    private func snapshot(_ window: NSWindow?) {
        typealias CreateImage = @convention(c) (CGRect, UInt32, UInt32, UInt32) -> Unmanaged<CGImage>?
        guard let window,
              let symbol = dlsym(UnsafeMutableRawPointer(bitPattern: -2), "CGWindowListCreateImage") else {
            Log.info("snapshot: CGWindowListCreateImage unavailable")
            return
        }
        let create = unsafeBitCast(symbol, to: CreateImage.self)
        // kCGWindowListOptionIncludingWindow; kCGWindowImageBoundsIgnoreFraming, BestResolution
        guard let image = create(.null, 1 << 3, UInt32(window.windowNumber), 1 << 0 | 1 << 3)?.takeRetainedValue() else {
            Log.info("snapshot: capture failed")
            return
        }
        let url = Paths.appSupport.appendingPathComponent("snapshot.png")
        try? NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])?.write(to: url)
    }
}
