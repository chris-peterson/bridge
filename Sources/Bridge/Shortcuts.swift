import AppKit
import Carbon.HIToolbox

enum TabAction: Equatable {
    case select(Int)
    /// ⌘ and a digit of a tab's number, which may wait for the next (SHORTCUT-01). The selected
    /// tab's own number moves to its next pane (SHORTCUT-12).
    case number(Int)
    case next
    case previous
    case newTab
    /// ⌘W closes the tab and ⇧⌘T reopens the last one closed (SHORTCUT-03).
    case closeTab
    case reopenTab
    case toggleSidebar
    case splitRight
    case splitDown
    /// ⌘] and ⌘[ move between a split tab's panes, and between tabs otherwise (SHORTCUT-12).
    case nextPaneOrTab
    case previousPaneOrTab
    case focusPane(Zellij.Direction)
    /// ⌃⌘ and an arrow move the focused pane's divider (SHORTCUT-17).
    case resizePane(Zellij.Direction)
    case clearScrollback
    /// ⌘F finds in the focused pane; ⌘G and ⇧⌘G step through the matches (SHORTCUT-13).
    case find
    case findNext
    case findPrevious
    case renameTab
    case renameWorkspace
    case newWorkspace
    case toggleSettings
    case toggleSession
    case toggleCalendar
    case searchTabs
    case searchCommands
    /// ⌘` shows every tab of every open workspace at once (SHORTCUT-15).
    case expose
    case fontBigger
    case fontSmaller
    case fontReset

    var isNumber: Bool { if case .number = self { true } else { false } }
}

/// Tab shortcuts, matched by key code so ⇧⌘1 still reads as "1" on layouts where
/// Shift+1 types "!".
enum Shortcuts {
    // macOS's names for the keys, from Carbon's HIToolbox/Events.h: a key's place on the keyboard,
    // named for what an ANSI layout types there.
    static let digitKeyCodes: [UInt16: Int] = [
        UInt16(kVK_ANSI_1): 1, UInt16(kVK_ANSI_2): 2, UInt16(kVK_ANSI_3): 3,
        UInt16(kVK_ANSI_4): 4, UInt16(kVK_ANSI_5): 5, UInt16(kVK_ANSI_6): 6,
        UInt16(kVK_ANSI_7): 7, UInt16(kVK_ANSI_8): 8, UInt16(kVK_ANSI_9): 9,
    ]
    static let upArrow = UInt16(kVK_UpArrow)
    static let downArrow = UInt16(kVK_DownArrow)
    static let leftArrow = UInt16(kVK_LeftArrow)
    static let rightArrow = UInt16(kVK_RightArrow)
    static let tab = UInt16(kVK_Tab)
    static let keyD = UInt16(kVK_ANSI_D)
    static let keyF = UInt16(kVK_ANSI_F)
    static let keyG = UInt16(kVK_ANSI_G)
    static let keyI = UInt16(kVK_ANSI_I)
    static let keyJ = UInt16(kVK_ANSI_J)
    static let keyK = UInt16(kVK_ANSI_K)
    static let keyN = UInt16(kVK_ANSI_N)
    static let keyP = UInt16(kVK_ANSI_P)
    static let keyR = UInt16(kVK_ANSI_R)
    static let keyT = UInt16(kVK_ANSI_T)
    static let keyW = UInt16(kVK_ANSI_W)
    static let key0 = UInt16(kVK_ANSI_0)
    static let comma = UInt16(kVK_ANSI_Comma)
    static let slash = UInt16(kVK_ANSI_Slash)
    static let equals = UInt16(kVK_ANSI_Equal)
    static let minus = UInt16(kVK_ANSI_Minus)
    static let leftBracket = UInt16(kVK_ANSI_LeftBracket)
    static let rightBracket = UInt16(kVK_ANSI_RightBracket)
    static let f1 = UInt16(kVK_F1)
    static let f2 = UInt16(kVK_F2)
    /// The key left of 1 on ANSI keyboards, which macOS's ⌘` takes for cycling windows.
    static let grave = UInt16(kVK_ANSI_Grave)

    static func action(keyCode: UInt16, modifiers: NSEvent.ModifierFlags) -> TabAction? {
        let mods = modifiers.intersection([.command, .shift, .option, .control])
        if let digit = digitKeyCodes[keyCode] {
            // Each tab is its own number; past nine, a second digit picks a two-digit one.
            return mods == [.command] ? .number(digit) : nil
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
        case (rightBracket, [.command]): return .nextPaneOrTab
        case (leftBracket, [.command]): return .previousPaneOrTab
        case (upArrow, [.command, .option]): return .focusPane(.up)
        case (downArrow, [.command, .option]): return .focusPane(.down)
        case (leftArrow, [.command, .option]): return .focusPane(.left)
        case (rightArrow, [.command, .option]): return .focusPane(.right)
        // As in iTerm2 and Ghostty.
        case (upArrow, [.command, .control]): return .resizePane(.up)
        case (downArrow, [.command, .control]): return .resizePane(.down)
        case (leftArrow, [.command, .control]): return .resizePane(.left)
        case (rightArrow, [.command, .control]): return .resizePane(.right)
        case (keyK, [.command]): return .clearScrollback
        case (keyF, [.command]): return .find
        case (keyG, [.command]): return .findNext
        case (keyG, [.command, .shift]): return .findPrevious
        // F2 renames the tab, as it renames a file in most editors; ⌘R renames the workspace,
        // whose name shows that key.
        case (f2, []): return .renameTab
        case (keyR, [.command]): return .renameWorkspace
        case (comma, [.command]): return .toggleSettings
        case (keyI, [.command]): return .toggleSession
        // J for Join: the calendar page is where a meeting's Zoom link waits.
        case (keyJ, [.command]): return .toggleCalendar
        // F1 too, a key on its own; macOS sends it with the function flag, which mods drops.
        case (keyP, [.command]), (f1, []): return .searchTabs
        case (keyP, [.command, .shift]): return .searchCommands
        // ⌘`, which macOS gives to moving between an app's windows; Exposé reaches every
        // workspace's tabs instead.
        case (grave, [.command]): return .expose
        // ⌘= and ⌘+ (⇧⌘=) both grow the font, as in Terminal and browsers.
        case (equals, [.command]), (equals, [.command, .shift]): return .fontBigger
        case (minus, [.command]): return .fontSmaller
        case (key0, [.command]): return .fontReset
        default: return nil
        }
    }

    /// The digit a key types, 0 included: ⌘0 is a tab's second digit only while one waits.
    static func digit(keyCode: UInt16) -> Int? {
        keyCode == key0 ? 0 : digitKeyCodes[keyCode]
    }

    /// Whether a key is ⌘ and a digit, 0 included.
    static func isTabDigit(keyCode: UInt16, modifiers: NSEvent.ModifierFlags) -> Bool {
        modifiers.intersection([.command, .shift, .option, .control]) == [.command] && digit(keyCode: keyCode) != nil
    }

    /// The hint the tab at `index` shows: its number, two digits past nine.
    static func hint(forIndex index: Int) -> String {
        "⌘\(index + 1)"
    }
}

/// A tab's number typed with ⌘ a digit at a time (SHORTCUT-01). Up to nine tabs every digit
/// selects at once. Past nine, a digit that begins a tab's longer number, as 1 does with ten
/// tabs, waits `wait` for the next before selecting, so ⌘1 ⌘0 reaches tab 10.
enum TabNumber {
    static let wait: TimeInterval = 0.5

    /// What typing `digit` after the number `typed` does with `count` tabs: the tab numbers to
    /// select, in order, and the number left waiting for another digit.
    static func type(_ digit: Int, after typed: Int?, count: Int) -> (select: [Int], typed: Int?) {
        if let typed {
            let number = typed * 10 + digit
            if number <= count { return number * 10 <= count ? ([], number) : ([number], nil) }
            // No tab has that number: what was typed stands alone, and this digit starts afresh.
            let fresh = type(digit, after: nil, count: count)
            return ([typed] + fresh.select, fresh.typed)
        }
        guard digit > 0 else { return ([], nil) }
        if count > 9, digit * 10 <= count { return ([], digit) }
        return ([digit], nil)
    }
}
