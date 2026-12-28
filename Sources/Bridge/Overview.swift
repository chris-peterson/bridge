import Foundation

/// The overview's arithmetic (OVERVIEW-02, OVERVIEW-04): how large the thumbnails can be with
/// every tab in view, and where an arrow key moves the highlight. Kept apart from the view so
/// it can be tested without one.
enum OverviewLayout {
    /// The thumbnails' size and how many sit in a row.
    struct Fit: Equatable {
        let columns: Int
        let width: CGFloat
    }

    /// The room around and between the thumbnails.
    struct Metrics {
        /// The terminal's width over its height, which each thumbnail keeps.
        var aspect: CGFloat
        /// The title and subtitle beneath each thumbnail.
        var caption: CGFloat
        /// A workspace's name above its tabs, when there's more than one workspace.
        var header: CGFloat
        var gap: CGFloat
        var maxWidth: CGFloat
        var minWidth: CGFloat
    }

    /// The widest thumbnails that put every tab in `area`, the tabs of each workspace (one count
    /// per entry of `sections`) starting a row of their own, no wider than `maxWidth`. When even
    /// `minWidth` won't fit them all, as many columns as keep them that wide, and the overview
    /// scrolls.
    static func fit(sections: [Int], area: CGSize, metrics m: Metrics) -> Fit {
        let counts = sections.filter { $0 > 0 }
        guard let widest = counts.max(), area.width > 0 else { return Fit(columns: 1, width: m.minWidth) }
        let headers = counts.count > 1 ? CGFloat(counts.count) * m.header : 0
        var best: Fit?
        for columns in 1...widest {
            let rows = CGFloat(counts.reduce(0) { $0 + rows(for: $1, columns: columns) })
            let byWidth = (area.width - m.gap * CGFloat(columns - 1)) / CGFloat(columns)
            let byHeight = m.aspect * ((area.height - headers - (rows - 1) * m.gap) / rows - m.caption)
            let width = min(m.maxWidth, byWidth, byHeight).rounded(.down)
            if width >= m.minWidth, width > (best?.width ?? 0) { best = Fit(columns: columns, width: width) }
        }
        if let best { return best }
        let columns = max(1, min(widest, Int((area.width + m.gap) / (m.minWidth + m.gap))))
        let width = min(m.maxWidth, (area.width - m.gap * CGFloat(columns - 1)) / CGFloat(columns)).rounded(.down)
        return Fit(columns: columns, width: max(1, width))
    }

    /// The most the highlighted thumbnail grows, as a share of its size.
    static let growth: CGFloat = 0.1

    /// The frame of the highlighted thumbnail, grown about its center (OVERVIEW-04): by `growth`,
    /// or less where that would take it past the gap around it, over another tab.
    static func grown(_ frame: CGRect, gap: CGFloat) -> CGRect {
        let longest = max(frame.width, frame.height)
        guard longest > 0 else { return frame }
        let each = min(growth / 2, max(0, gap - 4) / longest)
        return frame.insetBy(dx: -(frame.width * each).rounded(), dy: -(frame.height * each).rounded())
    }

    static func rows(for count: Int, columns: Int) -> Int {
        (count + columns - 1) / max(1, columns)
    }

    /// The thumbnails' rows, as indexes into the tabs in order: each workspace's tabs fill rows
    /// of `columns`, starting a new row.
    static func grid(sections: [Int], columns: Int) -> [[Int]] {
        var rows: [[Int]] = []
        var start = 0
        for count in sections where count > 0 {
            for offset in stride(from: 0, to: count, by: max(1, columns)) {
                rows.append(Array((start + offset)..<(start + min(count, offset + columns))))
            }
            start += count
        }
        return rows
    }

    /// Where an arrow key takes the highlight from `index`: ← and → to the tab before or after,
    /// across rows and workspaces; ↑ and ↓ to the nearest column of the row above or below,
    /// which may be another workspace's. At an edge it stays.
    static func move(_ index: Int, _ direction: Zellij.Direction, sections: [Int], columns: Int) -> Int {
        let rows = grid(sections: sections, columns: columns)
        let count = rows.reduce(0) { $0 + $1.count }
        guard count > 0 else { return index }
        switch direction {
        case .left: return max(0, index - 1)
        case .right: return min(count - 1, index + 1)
        case .up, .down:
            guard let row = rows.firstIndex(where: { $0.contains(index) }),
                  let column = rows[row].firstIndex(of: index) else { return index }
            let target = row + (direction == .up ? -1 : 1)
            guard rows.indices.contains(target) else { return index }
            return rows[target][min(column, rows[target].count - 1)]
        }
    }

    /// The results grouped by workspace, the workspaces in `order` (the front one first), each
    /// keeping the order search ranked its tabs in.
    static func sections(_ results: [TabSearchResult], order: [String]) -> [[TabSearchResult]] {
        order.map { id in results.filter { $0.candidate.workspaceID == id } }.filter { !$0.isEmpty }
    }
}
