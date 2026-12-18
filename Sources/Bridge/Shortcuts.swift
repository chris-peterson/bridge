import AppKit

enum TabAction: Equatable {
    case select(Int)
    case next
    case previous
    case newTab
    /// ⌘W: claimed so it neither closes the tab nor reaches the terminal. A tab ends with its
    /// session (`exit`) or from Close Tab in its menu (SHORTCUT-03).
    case ignore
    case toggleSidebar
    case splitRight
    case splitDown
    case nextPane
    case previousPane
    case newWorkspace
    case toggleSettings
    case toggleSession
    case toggleCalendar
    case searchTabs
    case fontBigger
    case fontSmaller
    case fontReset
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
    static let keyD: UInt16 = 2
    static let keyN: UInt16 = 45
    static let comma: UInt16 = 43
    static let slash: UInt16 = 44
    static let equals: UInt16 = 24
    static let minus: UInt16 = 27
    static let key0: UInt16 = 29
    static let keyP: UInt16 = 35
    static let keyI: UInt16 = 34
    static let keyJ: UInt16 = 38
    static let rightBracket: UInt16 = 30
    static let leftBracket: UInt16 = 33
    static let f1: UInt16 = 122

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
        case (keyW, [.command]): return .ignore
        case (keyN, [.command]): return .newWorkspace
        case (slash, [.command]): return .toggleSidebar
        case (keyD, [.command]): return .splitRight
        case (keyD, [.command, .shift]): return .splitDown
        case (rightBracket, [.command]): return .nextPane
        case (leftBracket, [.command]): return .previousPane
        case (comma, [.command]): return .toggleSettings
        case (keyI, [.command]): return .toggleSession
        // J for Join: the calendar page is where a meeting's Zoom link waits.
        case (keyJ, [.command]): return .toggleCalendar
        // F1 too, a key on its own; macOS sends it with the function flag, which mods drops.
        case (keyP, [.command]), (f1, []): return .searchTabs
        // ⌘= and ⌘+ (⇧⌘=) both grow the font, as in Terminal and browsers.
        case (equals, [.command]), (equals, [.command, .shift]): return .fontBigger
        case (minus, [.command]): return .fontSmaller
        case (key0, [.command]): return .fontReset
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
