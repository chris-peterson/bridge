import AppKit

/// The menu bar's items as search commands (SEARCH-11): every enabled, visible item that does
/// something, read when search opens so it lists what the menus offer at that moment. Items
/// that open a side panel page are left out, since search lists the pages themselves
/// (SEARCH-05), and so is search's own item.
@MainActor
enum MenuCommands {
    static func collect(from menu: NSMenu?, appName: String) -> [MenuCommand] {
        guard let menu else { return [] }
        var commands: [MenuCommand] = []
        for top in menu.items {
            guard let submenu = top.submenu else { continue }
            collect(submenu, name: top.title.isEmpty ? appName : top.title, into: &commands)
        }
        return commands
    }

    private static func collect(_ menu: NSMenu, name: String, into commands: inout [MenuCommand]) {
        // The Workspace and Tab menus fill themselves in as they open.
        menu.delegate?.menuNeedsUpdate?(menu)
        menu.update()
        for (index, item) in menu.items.enumerated() {
            if let submenu = item.submenu {
                collect(submenu, name: "\(name) › \(item.title)", into: &commands)
                continue
            }
            guard !item.isSeparatorItem, !item.isHidden, !item.isAlternate, item.isEnabled, item.action != nil,
                  !item.title.isEmpty, item.representedObject == nil else { continue }
            commands.append(MenuCommand(
                title: title(item.title),
                menu: name,
                shortcut: shortcut(key: item.keyEquivalent, modifiers: item.keyEquivalentModifierMask)
            ) { [weak menu] in
                guard let menu, index < menu.items.count else { return }
                menu.performActionForItem(at: index)
            })
        }
    }

    /// The title without the ellipsis a menu puts after an item that asks something first.
    static func title(_ title: String) -> String {
        var title = title
        for suffix in ["…", "..."] where title.hasSuffix(suffix) { title.removeLast(suffix.count) }
        return title.trimmingCharacters(in: .whitespaces)
    }

    /// A key equivalent as a menu draws it: `⇧⌘D`, `⌘↑`, or empty without one.
    static func shortcut(key: String, modifiers: NSEvent.ModifierFlags) -> String {
        guard !key.isEmpty else { return "" }
        var text = ""
        if modifiers.contains(.control) { text += "⌃" }
        if modifiers.contains(.option) { text += "⌥" }
        // An uppercase key equivalent implies Shift, as AppKit reads it.
        let shifted = modifiers.contains(.shift) || (key.lowercased() != key)
        if shifted { text += "⇧" }
        if modifiers.contains(.command) { text += "⌘" }
        let names: [Character: String] = [
            Character(UnicodeScalar(NSUpArrowFunctionKey)!): "↑",
            Character(UnicodeScalar(NSDownArrowFunctionKey)!): "↓",
            Character(UnicodeScalar(NSLeftArrowFunctionKey)!): "←",
            Character(UnicodeScalar(NSRightArrowFunctionKey)!): "→",
            "\r": "↩", "\u{1b}": "⎋", "\t": "⇥", " ": "Space",
        ]
        if let first = key.first, key.count == 1, let name = names[first] { return text + name }
        if let scalar = key.unicodeScalars.first, key.unicodeScalars.count == 1,
           (NSF1FunctionKey...NSF35FunctionKey).contains(Int(scalar.value)) {
            return text + "F\(Int(scalar.value) - NSF1FunctionKey + 1)"
        }
        return text + key.uppercased()
    }
}
