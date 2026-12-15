import Foundation

/// The ordered tabs and which one is showing.
@MainActor
final class TabStore {
    private(set) var tabs: [TabSession] = []
    private(set) var selectedIndex = 0

    var onStructureChange: (() -> Void)?
    var onSelectionChange: (() -> Void)?
    var onTabChange: ((TabSession) -> Void)?

    var selected: TabSession? { tabs.indices.contains(selectedIndex) ? tabs[selectedIndex] : nil }
    var isEmpty: Bool { tabs.isEmpty }

    func tab(id: String) -> TabSession? { tabs.first { $0.id == id } }
    func tab(session: String) -> TabSession? { tabs.first { $0.sessionName == session } }
    func index(of tab: TabSession) -> Int? { tabs.firstIndex { $0 === tab } }

    func insert(_ tab: TabSession, at index: Int? = nil, select: Bool = true) {
        let position = min(max(0, index ?? tabs.count), tabs.count)
        tabs.insert(tab, at: position)
        tab.onChange = { [weak self] tab in self?.onTabChange?(tab) }
        if position <= selectedIndex && tabs.count > 1 && !select { selectedIndex += 1 }
        onStructureChange?()
        if select || tabs.count == 1 { self.select(position, force: true) }
    }

    func remove(_ tab: TabSession) {
        guard let index = index(of: tab) else { return }
        let wasSelected = index == selectedIndex
        tabs.remove(at: index)
        tab.onChange = nil
        if index < selectedIndex || (wasSelected && selectedIndex >= tabs.count) {
            selectedIndex = max(0, selectedIndex - 1)
        }
        onStructureChange?()
        if wasSelected || index <= selectedIndex { onSelectionChange?() }
    }

    func select(_ index: Int, force: Bool = false) {
        guard tabs.indices.contains(index), force || index != selectedIndex else { return }
        selectedIndex = index
        onSelectionChange?()
    }

    func selectNext() {
        guard !tabs.isEmpty else { return }
        select((selectedIndex + 1) % tabs.count)
    }

    func selectPrevious() {
        guard !tabs.isEmpty else { return }
        select((selectedIndex - 1 + tabs.count) % tabs.count)
    }

    func move(from source: Int, to destination: Int) {
        guard tabs.indices.contains(source), tabs.indices.contains(destination), source != destination else { return }
        let selectedTab = selected
        let tab = tabs.remove(at: source)
        tabs.insert(tab, at: destination)
        if let selectedTab, let index = index(of: selectedTab) { selectedIndex = index }
        onStructureChange?()
    }
}
