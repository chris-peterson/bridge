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

/// Tab search: what the tab is (its beacon session and its own name, title, and folder) is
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
