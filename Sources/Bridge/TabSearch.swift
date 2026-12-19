import Foundation

/// One tab tab search can go to, open or hibernated, with the text it's searched by.
struct TabSearchCandidate: Equatable {
    let workspaceID: String
    let workspace: String
    let hibernated: Bool
    let index: Int
    let title: String
    let subtitle: String
    let folder: String?
    /// beacon's project, task, and mode for the tab's sessions, empty without beacon.
    let beacon: [String]
    let lead: String
    let color: BeaconColor?
    /// The agent sessions running in the tab, by the id their events carry.
    let sessionIDs: Set<String>
}

struct TabSearchResult: Equatable {
    let candidate: TabSearchCandidate
    /// The newest event that matched, for a tab found only through its events.
    let event: BridgeEvent?
}

/// One row of search: a tab, then a directory zoxide knows (SEARCH-06), a menu bar item
/// (SEARCH-11), or a side panel page (SEARCH-05), in that order; the pages sit apart at the
/// bottom, always in view.
enum SearchHit: Equatable {
    case tab(TabSearchResult)
    case directory(String)
    case page(SidePanel.Page)
    case command(MenuCommand)

    /// Where ⌘T and ⌘N open a tab for this hit (SEARCH-08): a tab's focused pane's
    /// directory, or the directory itself; nil for a page or a menu item.
    var directory: String? {
        switch self {
        case .tab(let result): result.candidate.folder
        case .directory(let path): path
        case .page, .command: nil
        }
    }

    /// A page stays in view beneath the rest, which scroll (SEARCH-05).
    var isPinned: Bool {
        if case .page = self { true } else { false }
    }
}

/// An item in Bridge's menu bar, as search lists it: its title, the menu it's in, and its
/// shortcut. `run` does what choosing it from the menu does.
final class MenuCommand: Equatable {
    let title: String
    let menu: String
    let shortcut: String
    let run: () -> Void

    init(title: String, menu: String, shortcut: String, run: @escaping () -> Void) {
        self.title = title
        self.menu = menu
        self.shortcut = shortcut
        self.run = run
    }

    var searchText: String { "\(title)\n\(menu)".lowercased() }

    static func == (lhs: MenuCommand, rhs: MenuCommand) -> Bool { lhs === rhs }
}

/// The side panel's pages as tab search lists them: the words each is found by, a line on what
/// it shows, and the key that opens it (SHORTCUT-07).
extension SidePanel.Page {
    static let searchable: [SidePanel.Page] = [.session, .calendar, .settings]

    var searchTitle: String {
        switch self {
        case .session: "Session"
        case .calendar: "Calendar"
        case .settings: "Settings"
        }
    }

    var searchTerms: [String] {
        switch self {
        case .session: ["session", "info", "agents", "events", "plugins"]
        case .calendar: ["calendar", "meetings", "agenda", "today"]
        case .settings: ["settings", "preferences", "config", "font"]
        }
    }

    var searchDetail: String {
        switch self {
        case .session: "The selected tab's agents and their events"
        case .calendar: "Today's meetings"
        case .settings: "Font, size, interface scale, and calendar, in config.kdl"
        }
    }

    var shortcut: String {
        switch self {
        case .session: "⌘I"
        case .calendar: "⌘J"
        case .settings: "⌘,"
        }
    }

    var symbol: String {
        switch self {
        case .session: "info.circle"
        case .calendar: "calendar"
        case .settings: "gearshape"
        }
    }
}

/// Search: what the tab is (its beacon session and its own name, title, and folder) is
/// searched first; the events its sessions announced second (SEARCH-02).
enum TabSearch {
    static func words(_ query: String) -> [String] {
        query.lowercased().split(whereSeparator: \.isWhitespace).map(String.init)
    }

    /// Every candidate for an empty query; else those whose own text holds every word, then
    /// those matched only through an event, each group in the order given.
    static func rank(_ query: String, candidates: [TabSearchCandidate], events: [BridgeEvent]) -> [TabSearchResult] {
        let words = words(query)
        guard !words.isEmpty else { return candidates.map { TabSearchResult(candidate: $0, event: nil) } }
        var direct: [TabSearchResult] = []
        var viaEvents: [TabSearchResult] = []
        for candidate in candidates {
            if holds(words, in: ownText(candidate)) {
                direct.append(TabSearchResult(candidate: candidate, event: nil))
            } else if let event = newestMatch(words, events: events, sessions: candidate.sessionIDs) {
                viaEvents.append(TabSearchResult(candidate: candidate, event: event))
            }
        }
        return direct + viaEvents
    }

    /// The most directories one search lists, so the pages and menu items after them stay
    /// within reach.
    static let maxDirectories = 10

    /// The tabs `rank` finds; then, once something is typed, zoxide's `directories` for it
    /// (SEARCH-06), less any a listed tab is in; the menu items (SEARCH-11) whose text holds
    /// every word; and last the side panel pages (SEARCH-05), which search pins in view.
    static func search(
        _ query: String,
        candidates: [TabSearchCandidate],
        events: [BridgeEvent],
        directories: [String] = [],
        commands: [MenuCommand] = []
    ) -> [SearchHit] {
        let tabs = rank(query, candidates: candidates, events: events)
        let words = words(query)
        guard !words.isEmpty else { return tabs.map(SearchHit.tab) }
        let listed = Set(tabs.compactMap { $0.candidate.folder.map(normalized) })
        let shown = directories.filter { !listed.contains(normalized($0)) }.prefix(maxDirectories)
        return tabs.map(SearchHit.tab)
            + shown.map(SearchHit.directory)
            + commands.filter { holds(words, in: $0.searchText) }.map(SearchHit.command)
            + pages(query).map(SearchHit.page)
    }

    /// ⇧⌘P: the menu items alone, every one for an empty query (SEARCH-14).
    static func commands(_ query: String, commands: [MenuCommand]) -> [SearchHit] {
        let words = words(query)
        return commands.filter { holds(words, in: $0.searchText) }.map(SearchHit.command)
    }

    static func normalized(_ path: String) -> String {
        path.count > 1 && path.hasSuffix("/") ? String(path.dropLast()) : path
    }

    static func pages(_ query: String) -> [SidePanel.Page] {
        let words = words(query)
        guard !words.isEmpty else { return [] }
        return SidePanel.Page.searchable.filter { holds(words, in: ([$0.searchTitle] + $0.searchTerms).joined(separator: "\n").lowercased()) }
    }

    static func ownText(_ candidate: TabSearchCandidate) -> String {
        ([candidate.title, candidate.subtitle, candidate.folder ?? "", candidate.workspace] + candidate.beacon)
            .joined(separator: "\n").lowercased()
    }

    static func eventText(_ event: BridgeEvent) -> String {
        ([event.key, event.body, event.cwd ?? "", event.branch ?? ""]
            + event.responses.flatMap { [$0.command, $0.hook, $0.output] })
            .joined(separator: "\n").lowercased()
    }

    private static func newestMatch(_ words: [String], events: [BridgeEvent], sessions: Set<String>) -> BridgeEvent? {
        events.filter { sessions.contains($0.sessionID) && holds(words, in: eventText($0)) }.max { $0.time < $1.time }
    }

    private static func holds(_ words: [String], in text: String) -> Bool {
        words.allSatisfy { text.contains($0) }
    }
}
