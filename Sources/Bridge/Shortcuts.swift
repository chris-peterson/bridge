import AppKit

enum TabAction: Equatable {
    case select(Int)
    case next
    case previous
    case last
    case newTab
    /// ⌘W closes the tab and ⇧⌘T reopens the last one closed (SHORTCUT-03).
    case closeTab
    case reopenTab
    case toggleSidebar
    case splitRight
    case splitDown
    case nextPane
    case previousPane
    case focusPane(Zellij.Direction)
    case clearScrollback
    case findInScrollback
    case renameTab
    case renameWorkspace
    case newWorkspace
    case toggleSettings
    case toggleSession
    case toggleCalendar
    case searchTabs
    case searchCommands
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
    static let leftArrow: UInt16 = 123
    static let rightArrow: UInt16 = 124
    static let tab: UInt16 = 48
    static let keyK: UInt16 = 40
    static let keyF: UInt16 = 3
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
    static let f2: UInt16 = 120

    static func action(keyCode: UInt16, modifiers: NSEvent.ModifierFlags) -> TabAction? {
        let mods = modifiers.intersection([.command, .shift, .option, .control])
        if let digit = digitKeyCodes[keyCode] {
            // ⌘9 is the last tab, as in a browser; past eight, search reaches the rest.
            guard mods == [.command] else { return nil }
            return digit == 9 ? .last : .select(digit - 1)
        }
        switch (keyCode, mods) {
        // ⌘↑ ⌘↓ follow the sidebar's order; ⇧⌘[ ⇧⌘] and ⌃Tab ⌃⇧Tab are what other Mac apps use.
        case (upArrow, [.command]), (leftBracket, [.command, .shift]), (tab, [.control, .shift]): return .previous
        case (downArrow, [.command]), (rightBracket, [.command, .shift]), (tab, [.control]): return .next
        case (keyT, [.command]): return .newTab
        case (keyT, [.command, .shift]): return .reopenTab
        case (keyW, [.command]): return .closeTab
        case (keyN, [.command]): return .newWorkspace
        case (slash, [.command]): return .toggleSidebar
        case (keyD, [.command]): return .splitRight
        case (keyD, [.command, .shift]): return .splitDown
        case (rightBracket, [.command]): return .nextPane
        case (leftBracket, [.command]): return .previousPane
        case (upArrow, [.command, .option]): return .focusPane(.up)
        case (downArrow, [.command, .option]): return .focusPane(.down)
        case (leftArrow, [.command, .option]): return .focusPane(.left)
        case (rightArrow, [.command, .option]): return .focusPane(.right)
        case (keyK, [.command]): return .clearScrollback
        case (keyF, [.command]): return .findInScrollback
        // F2 renames, as in Finder's list and most editors; Shift widens it to the workspace.
        case (f2, []): return .renameTab
        case (f2, [.shift]): return .renameWorkspace
        case (comma, [.command]): return .toggleSettings
        case (keyI, [.command]): return .toggleSession
        // J for Join: the calendar page is where a meeting's Zoom link waits.
        case (keyJ, [.command]): return .toggleCalendar
        // F1 too, a key on its own; macOS sends it with the function flag, which mods drops.
        case (keyP, [.command]), (f1, []): return .searchTabs
        case (keyP, [.command, .shift]): return .searchCommands
        // ⌘= and ⌘+ (⇧⌘=) both grow the font, as in Terminal and browsers.
        case (equals, [.command]), (equals, [.command, .shift]): return .fontBigger
        case (minus, [.command]): return .fontSmaller
        case (key0, [.command]): return .fontReset
        default: return nil
        }
    }

    /// The hint a tab at `index` of `count` shows: ⌘1–⌘8, and ⌘9 on the last; the tabs between
    /// have none, since search reaches them.
    static func hint(forIndex index: Int, count: Int) -> String? {
        if index == count - 1 { return "⌘9" }
        if index < 8 { return "⌘\(index + 1)" }
        return nil
    }
}
