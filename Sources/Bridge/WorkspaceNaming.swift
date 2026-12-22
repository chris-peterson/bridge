import Foundation

/// How a workspace the user hasn't named is named: `Workspace <n>`, numbered among the
/// others. Most of the time there is one workspace and its name is never shown (WORKSPACE-05);
/// the number only matters once a second one opens.
enum WorkspaceNaming {
    /// `Workspace <n>`, the name a new workspace starts with.
    static func defaultName(_ number: Int) -> String { "Workspace \(number)" }

    static func isDefault(_ name: String) -> Bool {
        guard name.hasPrefix("Workspace ") else { return false }
        let rest = name.dropFirst("Workspace ".count)
        return !rest.isEmpty && rest.allSatisfy(\.isNumber)
    }

    /// The name each workspace should carry, in order (WORKSPACE-04). A name the user gave
    /// stays. A lone workspace the user hasn't named is `Workspace 1`. Otherwise one the app
    /// named keeps its `Workspace <n>` while no other workspace holds it, and any other takes
    /// the lowest number free, so a name from an older Bridge, or the user's name cleared,
    /// becomes a number again.
    static func numbered(_ workspaces: [(name: String, named: Bool)]) -> [String] {
        if workspaces.count == 1, let only = workspaces.first, !only.named { return [defaultName(1)] }
        var used = Set(workspaces.filter(\.named).map(\.name))
        var names: [String?] = workspaces.map { workspace in
            if workspace.named { return workspace.name }
            guard isDefault(workspace.name), !used.contains(workspace.name) else { return nil }
            used.insert(workspace.name)
            return workspace.name
        }
        var number = 1
        for index in names.indices where names[index] == nil {
            while used.contains(defaultName(number)) { number += 1 }
            names[index] = defaultName(number)
            used.insert(defaultName(number))
        }
        return names.map { $0! }
    }
}
