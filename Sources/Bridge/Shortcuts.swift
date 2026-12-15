import AppKit

enum TabAction: Equatable {
    case select(Int)
    case next
    case previous
    case newTab
    case closeTab
    case toggleSidebar
    case splitRight
    case splitDown
    case newWorkspace
    case closeWorkspace
    case toggleEvents
    case toggleSettings
}

/// Tab shortcuts, matched by key code so ⇧⌘1 still reads as "1" on layouts where
/// Shift+1 types "!".
enum Shortcuts {
    /// Number row, ANSI key codes for 1 through 9.
    static let digitKeyCodes: [UInt16: Int] = [
        18: 1, 19: 2, 20: 3, 21: 4, 23: 5, 22: 6, 26: 7, 28: 8, 25: 9,
    ]
    static let upArrow: UInt16 = 126
    static let downArrow: UInt16 = 125
    static let keyT: UInt16 = 17
    static let keyW: UInt16 = 13
    static let keyS: UInt16 = 1
    static let keyD: UInt16 = 2
    static let keyN: UInt16 = 45
    static let keyE: UInt16 = 14
    static let comma: UInt16 = 43

    /// The most tabs a shortcut can reach: ⌘1–9, then ⇧⌘1–9.
    static let reachableTabs = 18

    static func action(keyCode: UInt16, modifiers: NSEvent.ModifierFlags) -> TabAction? {
        let mods = modifiers.intersection([.command, .shift, .option, .control])
        if let digit = digitKeyCodes[keyCode] {
            if mods == [.command] { return .select(digit - 1) }
            if mods == [.command, .shift] { return .select(9 + digit - 1) }
            return nil
        }
        switch (keyCode, mods) {
        case (upArrow, [.command]): return .previous
        case (downArrow, [.command]): return .next
        case (keyT, [.command]): return .newTab
        case (keyW, [.command]): return .closeTab
        case (keyW, [.command, .shift]): return .closeWorkspace
        case (keyN, [.command]): return .newWorkspace
        case (keyS, [.command, .control]): return .toggleSidebar
        case (keyD, [.command]): return .splitRight
        case (keyD, [.command, .shift]): return .splitDown
        case (keyE, [.command, .shift]): return .toggleEvents
        case (comma, [.command]): return .toggleSettings
        default: return nil
        }
    }

    /// The hint a tab at `index` shows: ⌘1–⌘9, then ⇧⌘1–⇧⌘9 once there are more than nine.
    static func hint(forIndex index: Int) -> String? {
        if index < 9 { return "⌘\(index + 1)" }
        if index < reachableTabs { return "⇧⌘\(index - 8)" }
        return nil
    }
}
