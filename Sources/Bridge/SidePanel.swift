import AppKit
import WebKit

/// What the side panel needs from the app: sessions' names and tabs, and the settings.
@MainActor
protocol SidePanelHost: AnyObject {
    func describeSessions(_ ids: Set<String>, completion: @escaping ([String: SessionInfo]) -> Void)
    func showSession(_ id: String)
    func editSettings()
    /// The settings page changed a setting: write it to config.kdl (SETTINGS-08).
    func setSetting(_ key: String, to value: Any)
    var settingsSnapshot: SettingsSnapshot { get }
    /// Whether config.kdl turns the calendar page on (CALENDAR-01).
    var calendarEnabled: Bool { get }
    /// The calendar page opened, so the meetings starting now are seen (CALENDAR-09).
    func calendarSeen()
    /// The user opened a meeting's link from the calendar page (CALENDAR-13).
    func joinedMeeting(_ id: String)
}

/// The settings page's content: each setting with its current value, and the file they live in.
struct SettingsSnapshot: Encodable {
    struct Row: Encodable {
        var label: String
        var value: String
        /// The line in config.kdl that set it, or nil for the default.
        var source: String?
        /// How the page changes it.
        var control: Control?
    }

    /// A toggle, a choice among options (a menu, or a list of fonts with their details), a line
    /// of text, or a number between min and max, stepped by buttons or slid along notches.
    struct Control: Encodable {
        var kind: String
        var key: String
        var value: Value
        var options: [Option]? = nil
        var min: Double? = nil
        var max: Double? = nil
        /// How far one press of a stepper, or one notch of a slider, moves it; 1 without one.
        var step: Double? = nil
        /// The slider's labeled stops.
        var marks: [Double]? = nil
    }

    enum Value: Encodable {
        case string(String), number(Double), bool(Bool)
        func encode(to encoder: Encoder) throws {
            var container = encoder.singleValueContainer()
            switch self {
            case .string(let s): try container.encode(s)
            case .number(let n): try container.encode(n)
            case .bool(let b): try container.encode(b)
            }
        }
    }

    struct Option: Encodable {
        var value: String
        var label: String
        /// For a list of fonts: why it's offered, who made it and when, and short facts such as
        /// where it comes from.
        var detail: String? = nil
        var maker: String? = nil
        var tags: [String]? = nil
        /// A sample of terminal text drawn in the font, as a PNG data URL.
        var preview: String? = nil
    }

    var path: String
    var rows: [Row]
    var error: String?
}

/// The panel on the window's right: the selected tab's session with its recent bridge.ai events,
/// an event's detail, the day's meetings, or settings. One web view renders them all,
/// so the event pages can be laid out like a document; it reports clicks back here.
@MainActor
final class SidePanel: NSView, WKNavigationDelegate {
    enum Page: String {
        case settings, session, calendar
    }

    static let defaultWidth: CGFloat = 392

    /// The panel's width at `zoom`: wide enough that an agent's session id, a 36-character UUID in
    /// the page's 13 px monospace, sits on one line beside its label (SESSION-02), and never
    /// narrower than the default.
    static func width(zoom: CGFloat) -> CGFloat {
        let mono = NSFont(name: "SFMono-Regular", size: 13) ?? .monospacedSystemFont(ofSize: 13, weight: .regular)
        let id = ("0" as NSString).size(withAttributes: [.font: mono]).width * 36
        let label = ("Switched to" as NSString).size(withAttributes: [.font: NSFont.systemFont(ofSize: 13)]).width
        // The page's padding, the label column's gap, the copy button and its gap, and room for
        // the scroller.
        let chrome: CGFloat = 18 * 2 + 14 + 4 + 20 + 12
        return max(defaultWidth, ((id + label + chrome) * zoom).rounded(.up))
    }

    weak var host: SidePanelHost?
    var onClose: (() -> Void)?
    /// The session page asks its window for the selected tab's facts, which only it knows.
    var onSessionRequest: (() -> Void)?
    /// The session page's name or subtitle field changed: the tab's id, `name` or `subtitle`,
    /// and the text, empty to return to the tab's own (TAB-08).
    var onTabText: ((String, String, String) -> Void)?
    /// A field on the page let go of the keyboard (Return or Escape), back to the terminal.
    var onFocusTerminal: (() -> Void)?
    /// The calendar page measured its widest row, in points at the pages' zoom; nil while it
    /// has no meetings to measure (CALENDAR-12).
    var onCalendarWidth: ((CGFloat?) -> Void)?
    private(set) var page: Page?
    private let web: WKWebView
    private var loaded = false
    private var queued: [String] = []
    private var token: UUID?
    private var known: Set<String> = []
    private var events: [String: BridgeEvent] = [:]
    private var calendarToken: UUID?
    /// The calendar page's day, as days from today, so a page left open turns over at midnight.
    private var calendarOffset = 0

    /// The pages' zoom: 1 at config.kdl's sizes, following ⌘= and ⌘- with the tabs.
    static var zoom: CGFloat = 1
    func applyZoom() { web.pageZoom = Self.zoom }

    override init(frame: NSRect) {
        let configuration = WKWebViewConfiguration()
        let proxy = MessageProxy()
        configuration.userContentController.add(proxy, name: "bridge")
        web = WKWebView(frame: .zero, configuration: configuration)
        super.init(frame: frame)
        proxy.owner = self
        web.navigationDelegate = self
        web.setValue(false, forKey: "drawsBackground")
        web.underPageBackgroundColor = Theme.chrome
        web.autoresizingMask = [.width, .height]
        web.frame = bounds
        web.pageZoom = Self.zoom
        addSubview(web)
        web.loadHTMLString(SidePanelPage.html, baseURL: nil)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    /// Shows `page` and hands its filter the keyboard, so opening the panel is ready to type in.
    func show(_ page: Page) {
        self.page = page
        call("bridge.page", page.rawValue)
        switch page {
        case .settings: refreshSettings()
        case .session:
            startEvents()
            onSessionRequest?()
        case .calendar:
            calendarOffset = 0
            refreshCalendar()
            host?.calendarSeen()
        }
        // The session and calendar pages have nothing to type into, so the keyboard stays in
        // the terminal.
        if page != .session && page != .calendar { focusFilter() }
    }

    /// While ⌘ is held, the page shows the key that toggles it beside its × (SESSION-10).
    func setCommandHeld(_ held: Bool) {
        call("bridge.commandHeld", held)
    }

    /// Draws the eye to meetings that started without the user (CALENDAR-13).
    func callToMeetings(_ ids: Set<String>) {
        call("bridge.callToMeetings", Array(ids))
    }

    func showSession(_ snapshot: TabInfoSnapshot) {
        call("bridge.session", snapshot)
    }

    /// Puts the keyboard in the session page's name field, its text selected, once the page
    /// shows the tab.
    func focusName() {
        window?.makeFirstResponder(web)
        run("bridge.focusName()")
    }

    func focusFilter() {
        window?.makeFirstResponder(web)
        run("bridge.focusFilter()")
    }

    func stop() {
        if let token { EventLog.shared.remove(token) }
        token = nil
        if let calendarToken { CalendarFeed.shared.remove(calendarToken) }
        calendarToken = nil
    }

    /// The calendar page's day: off until config.kdl turns it on, and read again as the
    /// calendar store changes (CALENDAR-06).
    func refreshCalendar() {
        guard page == .calendar else { return }
        let day = Calendar.current.date(byAdding: .day, value: calendarOffset, to: Calendar.current.startOfDay(for: Date())) ?? Date()
        guard host?.calendarEnabled == true else {
            call("bridge.calendar", CalendarSnapshot(access: .off, day: day, meetings: []))
            return
        }
        if calendarToken == nil {
            calendarToken = CalendarFeed.shared.observe { [weak self] in self?.refreshCalendar() }
        }
        CalendarFeed.shared.snapshot(for: day) { [weak self] snapshot in
            guard let self, self.page == .calendar else { return }
            self.call("bridge.calendar", snapshot)
        }
    }

    func refreshSettings() {
        guard let snapshot = host?.settingsSnapshot else { return }
        call("bridge.settings", snapshot)
    }

    /// Sessions change names and tabs between events; ask again for all of them.
    func refreshSessions() {
        describe(Set(events.values.map(\.sessionID)).union(events.values.flatMap { $0.responses.map(\.sessionID) }))
    }

    /// For the debug hook: opens the nth event's page, or goes back.
    func debugOpen(_ index: Int?) {
        web.evaluateJavaScript(index.map { "bridge.openIndex(\($0))" } ?? "bridge.back()")
    }

    private func startEvents() {
        guard token == nil else { return }
        EventSpec.load { [weak self] data in
            guard let self, let json = String(data: data, encoding: .utf8) else { return }
            self.run("bridge.spec(\(json))")
        }
        token = EventLog.shared.observe { [weak self] list in
            self?.receive(list)
        }
    }

    private func receive(_ list: [BridgeEvent]) {
        events = Dictionary(uniqueKeysWithValues: list.map { ($0.id, $0) })
        call("bridge.events", list)
        let sessions = Set(list.map(\.sessionID)).union(list.flatMap { $0.responses.map(\.sessionID) }).subtracting([""])
        let fresh = sessions.subtracting(known)
        if !fresh.isEmpty { describe(fresh) }
    }

    private func describe(_ ids: Set<String>) {
        guard !ids.isEmpty else { return }
        known.formUnion(ids)
        host?.describeSessions(ids) { [weak self] info in
            self?.call("bridge.sessions", info)
        }
    }

    // MARK: Bridge to the page

    private static let encoder: JSONEncoder = {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .millisecondsSince1970
        return encoder
    }()

    private func call<T: Encodable>(_ function: String, _ value: T) {
        guard let data = try? Self.encoder.encode(value), let json = String(data: data, encoding: .utf8) else { return }
        run("\(function)(\(json))")
    }

    private func run(_ script: String) {
        if loaded {
            web.evaluateJavaScript(script) { _, error in
                if let error { Log.info("panel script failed: \(error.localizedDescription)") }
            }
        } else {
            queued.append(script)
        }
    }

    nonisolated func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        Log.info("panel page failed: \(error.localizedDescription)")
    }

    nonisolated func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
        Log.info("panel page's process ended; reloading")
        MainActor.assumeIsolated {
            loaded = false
            webView.loadHTMLString(SidePanelPage.html, baseURL: nil)
        }
    }

    /// For the debug hook: the page as drawn, to `url`. A capture of the window leaves web
    /// content out, so the panel photographs itself.
    func debugSnapshot(to url: URL) {
        web.takeSnapshot(with: nil) { image, error in
            guard let image, let tiff = image.tiffRepresentation, let rep = NSBitmapImageRep(data: tiff),
                  let png = rep.representation(using: .png, properties: [:]) else {
                Log.info("panel snapshot failed: \(error.map { "\($0)" } ?? "no image")")
                return
            }
            try? png.write(to: url)
            Log.info("panel snapshot: \(url.path)")
        }
    }

    /// For the debug hook: runs a script in the page and logs what it returns.
    func debugEvaluate(_ script: String) {
        web.evaluateJavaScript(script) { result, error in
            Log.info("panel js: \(result.map { "\($0)" } ?? "nil") \(error.map { "error \($0)" } ?? "")")
        }
    }

    nonisolated func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        MainActor.assumeIsolated {
            loaded = true
            Log.info("panel page loaded, \(queued.count) calls waiting")
            let pending = queued
            queued = []
            pending.forEach(run)
        }
    }

    fileprivate func received(_ body: Any) {
        guard let message = body as? [String: Any], let type = message["type"] as? String else { return }
        switch type {
        case "close": onClose?()
        case "tabText":
            if let tab = message["tab"] as? String, let field = message["field"] as? String, let value = message["value"] as? String {
                onTabText?(tab, field, value)
            }
        case "focusTerminal": onFocusTerminal?()
        case "showSession": (message["session"] as? String).map { host?.showSession($0) }
        case "editSettings": host?.editSettings()
        case "setSetting":
            if let key = message["key"] as? String, let value = message["value"] { host?.setSetting(key, to: value) }
        case "calendarDay":
            // -1 or 1 steps a day; 0 returns to today.
            let step = message["step"] as? Int ?? 0
            calendarOffset = step == 0 ? 0 : calendarOffset + step
            refreshCalendar()
        case "calendarPrivacy": NSWorkspace.shared.open(CalendarFeed.privacySettings)
        case "calendarWidth": onCalendarWidth?((message["width"] as? Double).map { (CGFloat($0) * Self.zoom).rounded(.up) })
        case "open":
            if let string = message["url"] as? String, let url = URL(string: string), ["http", "https"].contains(url.scheme) {
                NSWorkspace.shared.open(url)
                (message["meeting"] as? String).map { host?.joinedMeeting($0) }
            }
        case "reveal":
            if let path = message["path"] as? String {
                NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: path)])
            }
        case "command":
            guard let id = message["id"] as? String, let event = events[id] else { return }
            EventLog.shared.command(for: event) { [weak self] command in
                self?.call("bridge.command", ["id": id, "command": command ?? ""])
            }
        case "copy":
            if let text = message["text"] as? String {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(text, forType: .string)
            }
        default: break
        }
    }
}

/// WKUserContentController keeps its handlers alive; this keeps the panel out of that.
private final class MessageProxy: NSObject, WKScriptMessageHandler {
    weak var owner: SidePanel?

    func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) {
        let body = message.body
        MainActor.assumeIsolated { owner?.received(body) }
    }
}
