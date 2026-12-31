import AppKit
import EventKit

/// One meeting on the calendar page.
struct Meeting: Encodable, Equatable {
    var id: String
    var title: String
    var start: Date
    var end: Date
    var allDay: Bool
    var location: String
    /// The meeting's Zoom link, from its location, URL, or notes.
    var zoom: String?
    /// The user's answer: accepted, declined, tentative, pending, organizer, or none.
    var status: String
    var calendar: String
    /// The organizer canceled it, and it's still on the calendar until the user removes it.
    var canceled = false
}

/// What the calendar page shows: the day, whether Bridge may read the calendar, and its meetings.
struct CalendarSnapshot: Encodable {
    enum Access: String, Encodable {
        /// `calendar` isn't on in config.kdl, so Bridge hasn't asked macOS.
        case off
        case asking
        case granted
        case denied
    }

    var access: Access
    var day: Date
    var meetings: [Meeting]
    /// Minutes before a meeting's start that its Join button shows, and after its start that it
    /// hides (CALENDAR-03).
    var joinBefore = 5
    var joinAfter = JoinWindow.grace
    /// How far the feed's clock is shifted, in milliseconds, so the page stands at the same
    /// moment as the nudge (debug hook only).
    var clockOffset: Double = 0
}

/// Meetings from macOS's own calendar store, which holds every account the Calendar app syncs,
/// Exchange included. Bridge reads that copy rather than any server, and asks macOS for access
/// only when the calendar page first opens with `calendar` on (CALENDAR-01, CALENDAR-02).
@MainActor
final class CalendarFeed {
    static let shared = CalendarFeed()

    private let store = EKEventStore()
    private var listeners: [UUID: () -> Void] = [:]
    private var watching = false
    private(set) var access: CalendarSnapshot.Access = .asking

    private init() {
        access = Self.currentAccess
    }

    private static var currentAccess: CalendarSnapshot.Access {
        switch EKEventStore.authorizationStatus(for: .event) {
        case .fullAccess: return .granted
        case .notDetermined: return .asking
        default: return .denied
        }
    }

    /// Calls `listener` whenever the calendar store changes, as a sync lands (CALENDAR-06).
    func observe(_ listener: @escaping () -> Void) -> UUID {
        let token = UUID()
        listeners[token] = listener
        if !watching {
            watching = true
            NotificationCenter.default.addObserver(forName: .EKEventStoreChanged, object: store, queue: .main) { _ in
                MainActor.assumeIsolated { CalendarFeed.shared.changed() }
            }
        }
        return token
    }

    func remove(_ token: UUID) { listeners[token] = nil }

    func changed() {
        access = Self.currentAccess
        listeners.values.forEach { $0() }
    }

    /// Shifts the feed's clock, so Bridge Dev can stand at a meeting's start (debug hook only).
    var clockOffset: TimeInterval = 0
    var now: Date { Date().addingTimeInterval(clockOffset) }

    /// Today's meetings, only if macOS already granted access: the nudge never asks (CALENDAR-08).
    func todayIfGranted() -> [Meeting]? {
        access = Self.currentAccess
        guard access == .granted else { return nil }
        return meetings(on: Calendar.current.startOfDay(for: now))
    }

    /// Asks macOS for access the first time, then hands `completion` the day's meetings.
    func snapshot(for day: Date, completion: @escaping (CalendarSnapshot) -> Void) {
        let start = Calendar.current.startOfDay(for: day)
        access = Self.currentAccess
        switch access {
        case .granted:
            completion(CalendarSnapshot(access: .granted, day: start, meetings: meetings(on: start), clockOffset: clockOffset * 1000))
        case .asking:
            completion(CalendarSnapshot(access: .asking, day: start, meetings: []))
            store.requestFullAccessToEvents { granted, error in
                if let error { Log.info("calendar access: \(error.localizedDescription)") }
                DispatchQueue.main.async {
                    MainActor.assumeIsolated {
                        self.store.reset()
                        self.access = granted ? .granted : .denied
                        self.snapshot(for: start, completion: completion)
                    }
                }
            }
        case .denied, .off:
            completion(CalendarSnapshot(access: .denied, day: start, meetings: []))
        }
    }

    private func meetings(on day: Date) -> [Meeting] {
        guard let end = Calendar.current.date(byAdding: .day, value: 1, to: day) else { return [] }
        // EventKit expands a recurring meeting into its occurrences in the range.
        let events = store.events(matching: store.predicateForEvents(withStart: day, end: end, calendars: nil))
        return events.map(Self.meeting).sorted { ($0.allDay ? 0 : 1, $0.start, $0.title) < ($1.allDay ? 0 : 1, $1.start, $1.title) }
    }

    private static func meeting(_ event: EKEvent) -> Meeting {
        let me = event.attendees?.first { $0.isCurrentUser }
        let status: String
        if let me {
            status = Self.status(me.participantStatus)
        } else {
            status = event.organizer?.isCurrentUser == true ? "organizer" : "none"
        }
        let title = event.title ?? ""
        return Meeting(
            id: (event.eventIdentifier ?? UUID().uuidString) + "@\(event.startDate.timeIntervalSince1970)",
            title: Cancellation.title(title),
            start: event.startDate,
            end: event.endDate,
            allDay: event.isAllDay,
            location: event.location ?? "",
            zoom: ZoomLink.find(in: event.location) ?? ZoomLink.find(in: event.url?.absoluteString) ?? ZoomLink.find(in: event.notes),
            status: status,
            calendar: event.calendar.title,
            canceled: event.status == .canceled || Cancellation.marked(title)
        )
    }

    private static func status(_ status: EKParticipantStatus) -> String {
        switch status {
        case .accepted: return "accepted"
        case .declined: return "declined"
        case .tentative: return "tentative"
        case .pending: return "pending"
        default: return "none"
        }
    }

    /// The Privacy & Security pane where the user grants calendar access after declining it.
    static let privacySettings = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Calendars")!
}

/// Which meetings are starting, for the nudge (CALENDAR-08, CALENDAR-09, CALENDAR-13): from their
/// Join button's 5 minutes ahead until 10 minutes in, by when anyone coming has come.
enum JoinWindow {
    /// Minutes into a meeting before joining it is late (CALENDAR-03).
    static let grace = 3

    struct Countdown: Equatable {
        var text: String
        var late: Bool
    }

    /// What the calendar button says of the meeting nearest its start.
    static func countdown(_ meetings: [Meeting], at now: Date) -> Countdown? {
        guard let start = meetings.map(\.start).min(by: { abs($0.timeIntervalSince(now)) < abs($1.timeIntervalSince(now)) }) else { return nil }
        let elapsed = now.timeIntervalSince(start), minutes = Int(elapsed / 60)
        if elapsed < 0 { return Countdown(text: "in \(Int((-elapsed / 60).rounded(.up))) min", late: false) }
        return Countdown(text: minutes == 0 ? "now" : "\(minutes) min in", late: minutes >= grace)
    }

    /// Those that have started.
    static func started(_ meetings: [Meeting], at now: Date) -> [Meeting] { meetings.filter { $0.start <= now } }

    static func open(_ meetings: [Meeting], at now: Date, before: Int = 5, after: Int = 10) -> [Meeting] {
        meetings.filter { m in
            guard !m.allDay, !m.canceled, m.status != "declined", m.zoom != nil else { return false }
            return m.start.addingTimeInterval(TimeInterval(-before * 60)) <= now
                && now < m.start.addingTimeInterval(TimeInterval(after * 60))
        }
    }
}

/// Canceled meetings. EventKit doesn't always mark an Exchange meeting the organizer canceled, but
/// Exchange puts "Canceled: " before its title, so the title says so either way (CALENDAR-10).
enum Cancellation {
    private static let prefix = try! NSRegularExpression(pattern: #"^\s*cancell?ed\s*:\s*"#, options: .caseInsensitive)

    static func marked(_ title: String) -> Bool {
        prefix.firstMatch(in: title, range: NSRange(title.startIndex..., in: title)) != nil
    }

    /// The title without Exchange's "Canceled: ", since the page says it's canceled its own way.
    static func title(_ title: String) -> String {
        let stripped = prefix.stringByReplacingMatches(in: title, range: NSRange(title.startIndex..., in: title), withTemplate: "")
        return stripped.isEmpty ? title : stripped
    }
}

/// Zoom join links, as Outlook's Zoom add-in writes them into a meeting's location or notes.
enum ZoomLink {
    private static let pattern = try! NSRegularExpression(
        pattern: #"https://(?:[A-Za-z0-9-]+\.)*zoom\.us/(?:j|my|w|s)/[^\s"'<>)\]]+"#
    )

    /// The first Zoom join link in `text`.
    static func find(in text: String?) -> String? {
        guard let text else { return nil }
        let range = NSRange(text.startIndex..., in: text)
        guard let match = pattern.firstMatch(in: text, range: range), let found = Range(match.range, in: text) else {
            return nil
        }
        return String(text[found])
    }
}
