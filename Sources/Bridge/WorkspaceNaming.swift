import Foundation

/// How a workspace the user hasn't named is named: after the project most of its tabs are
/// working in, as beacon reports it, so two windows read apart without anyone typing a name.
enum WorkspaceNaming {
    /// `Workspace <n>`, the name a new workspace starts with.
    static func defaultName(_ number: Int) -> String { "Workspace \(number)" }

    static func isDefault(_ name: String) -> Bool {
        guard name.hasPrefix("Workspace ") else { return false }
        let rest = name.dropFirst("Workspace ".count)
        return !rest.isEmpty && rest.allSatisfy(\.isNumber)
    }

    /// The project most of the tabs share, the selected tab's on a tie, then the earliest;
    /// nil while no tab has one, so the workspace keeps the name it has until a session
    /// (one rig opens, say) tells beacon what it is working on.
    static func automaticName(projects: [String?], selectedIndex: Int) -> String? {
        var counts: [String: Int] = [:]
        for case let project? in projects where !project.isEmpty { counts[project, default: 0] += 1 }
        guard let best = counts.values.max() else { return nil }
        let tied = Set(counts.filter { $0.value == best }.keys)
        if projects.indices.contains(selectedIndex), let selected = projects[selectedIndex], tied.contains(selected) {
            return selected
        }
        return projects.compactMap { $0 }.first(where: tied.contains)
    }

    /// Gives each wanted name a number when another workspace already holds it: the first
    /// keeps it bare, the next reads `<name> 2`, and so on. `taken` are names no wanted name
    /// may reuse (the user's own, and hibernated workspaces').
    static func distinct(_ wanted: [String], taken: Set<String>) -> [String] {
        var used = taken
        return wanted.map { name in
            var candidate = name
            var number = 2
            while used.contains(candidate) {
                candidate = "\(name) \(number)"
                number += 1
            }
            used.insert(candidate)
            return candidate
        }
    }
}
