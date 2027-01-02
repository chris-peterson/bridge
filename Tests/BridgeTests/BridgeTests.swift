import AppKit
import XCTest
@testable import Bridge

final class ShortcutTests: XCTestCase {
    func testCommandDigitsTypeATabNumber() {
        XCTAssertEqual(Shortcuts.action(keyCode: 18, modifiers: [.command]), .number(1))
        XCTAssertEqual(Shortcuts.action(keyCode: 28, modifiers: [.command]), .number(8))
        XCTAssertEqual(Shortcuts.action(keyCode: 25, modifiers: [.command]), .number(9))
        // ⌘0 stays the font's; a waiting tab number takes it as a digit.
        XCTAssertEqual(Shortcuts.action(keyCode: Shortcuts.key0, modifiers: [.command]), .fontReset)
        XCTAssertEqual(Shortcuts.digit(keyCode: Shortcuts.key0), 0)
        // ⇧⌘ digits are Bridge's no longer.
        XCTAssertNil(Shortcuts.action(keyCode: 18, modifiers: [.command, .shift]))
    }

    func testTabsMoveWithTheKeysOtherMacAppsUse() {
        XCTAssertEqual(Shortcuts.action(keyCode: Shortcuts.rightBracket, modifiers: [.command, .shift]), .next)
        XCTAssertEqual(Shortcuts.action(keyCode: Shortcuts.leftBracket, modifiers: [.command, .shift]), .previous)
        XCTAssertEqual(Shortcuts.action(keyCode: Shortcuts.tab, modifiers: [.control]), .next)
        XCTAssertEqual(Shortcuts.action(keyCode: Shortcuts.tab, modifiers: [.control, .shift]), .previous)
    }

    func testOptionCommandArrowsMoveBetweenPanesByDirection() {
        XCTAssertEqual(Shortcuts.action(keyCode: Shortcuts.upArrow, modifiers: [.command, .option, .function]), .focusPane(.up))
        XCTAssertEqual(Shortcuts.action(keyCode: Shortcuts.leftArrow, modifiers: [.command, .option, .function]), .focusPane(.left))
        XCTAssertEqual(Shortcuts.action(keyCode: Shortcuts.leftArrow, modifiers: [.command, .control, .function]), .resizePane(.left))
        XCTAssertEqual(Shortcuts.action(keyCode: Shortcuts.downArrow, modifiers: [.command, .control, .function]), .resizePane(.down))
        XCTAssertEqual(Zellij.moveFocusArguments(session: "bridge-x", direction: .right), ["--session", "bridge-x", "action", "move-focus", "right"])
    }

    func testOnlyCommandDigitsAreATabs() {
        XCTAssertNil(Shortcuts.action(keyCode: 18, modifiers: [.command, .option]))
        XCTAssertTrue(Shortcuts.isTabDigit(keyCode: 18, modifiers: [.command]))
        XCTAssertTrue(Shortcuts.isTabDigit(keyCode: Shortcuts.key0, modifiers: [.command]))
        XCTAssertFalse(Shortcuts.isTabDigit(keyCode: 18, modifiers: [.command, .option]))
        XCTAssertFalse(Shortcuts.isTabDigit(keyCode: Shortcuts.downArrow, modifiers: [.command]))
    }

    func testClearFindAndRenameKeys() {
        XCTAssertEqual(Shortcuts.action(keyCode: Shortcuts.keyK, modifiers: [.command]), .clearScrollback)
        XCTAssertEqual(Shortcuts.action(keyCode: Shortcuts.keyF, modifiers: [.command]), .find)
        XCTAssertEqual(Shortcuts.action(keyCode: Shortcuts.keyG, modifiers: [.command]), .findNext)
        XCTAssertEqual(Shortcuts.action(keyCode: Shortcuts.keyG, modifiers: [.command, .shift]), .findPrevious)
        XCTAssertEqual(Shortcuts.action(keyCode: Shortcuts.f2, modifiers: [.function]), .renameTab)
        XCTAssertNil(Shortcuts.action(keyCode: Shortcuts.f2, modifiers: [.function, .shift]))
        XCTAssertEqual(Shortcuts.action(keyCode: Shortcuts.keyR, modifiers: [.command]), .renameWorkspace)
        XCTAssertEqual(Shortcuts.action(keyCode: Shortcuts.keyP, modifiers: [.command, .shift]), .searchCommands)
    }

    func testArrowsCarryTheirFunctionFlagsAndStillMatch() {
        XCTAssertEqual(Shortcuts.action(keyCode: 126, modifiers: [.command, .numericPad, .function]), .previous)
        XCTAssertEqual(Shortcuts.action(keyCode: 125, modifiers: [.command, .numericPad, .function]), .next)
    }

    func testCommandJTogglesTheCalendar() {
        XCTAssertEqual(Shortcuts.action(keyCode: Shortcuts.keyJ, modifiers: [.command]), .toggleCalendar)
        XCTAssertNil(Shortcuts.action(keyCode: Shortcuts.keyJ, modifiers: [.command, .shift]))
    }

    func testCommandPAndF1SearchTabs() {
        XCTAssertEqual(Shortcuts.action(keyCode: Shortcuts.keyP, modifiers: [.command]), .searchTabs)
        XCTAssertEqual(Shortcuts.action(keyCode: Shortcuts.f1, modifiers: [.function]), .searchTabs)
        XCTAssertNil(Shortcuts.action(keyCode: Shortcuts.f1, modifiers: [.function, .shift]))
    }

    func testCommandGraveOpensExpose() {
        XCTAssertEqual(Shortcuts.action(keyCode: Shortcuts.grave, modifiers: [.command]), .expose)
        XCTAssertNil(Shortcuts.action(keyCode: Shortcuts.grave, modifiers: [.command, .shift]))
        XCTAssertNil(Shortcuts.action(keyCode: Shortcuts.grave, modifiers: []))
    }

    func testOtherModifiersFallThroughToTheTerminal() {
        XCTAssertNil(Shortcuts.action(keyCode: 18, modifiers: [.command, .control]))
        XCTAssertNil(Shortcuts.action(keyCode: 18, modifiers: [.control]))
        XCTAssertNil(Shortcuts.action(keyCode: 126, modifiers: [.command, .shift]))
        XCTAssertNil(Shortcuts.action(keyCode: 0, modifiers: [.command]))
    }

    func testCommandDSplitsLikeITerm() {
        XCTAssertEqual(Shortcuts.action(keyCode: 2, modifiers: [.command]), .splitRight)
        XCTAssertEqual(Shortcuts.action(keyCode: 2, modifiers: [.command, .shift]), .splitDown)
        XCTAssertNil(Shortcuts.action(keyCode: 2, modifiers: [.command, .option]))
    }

    func testCommandBracketsMoveBetweenPanesOrTabs() {
        XCTAssertEqual(Shortcuts.action(keyCode: Shortcuts.rightBracket, modifiers: [.command]), .nextPaneOrTab)
        XCTAssertEqual(Shortcuts.action(keyCode: Shortcuts.leftBracket, modifiers: [.command]), .previousPaneOrTab)
        XCTAssertNil(Shortcuts.action(keyCode: Shortcuts.rightBracket, modifiers: [.command, .option]))
    }

    func testCommandWClosesAndShiftCommandTReopens() {
        XCTAssertEqual(Shortcuts.action(keyCode: 13, modifiers: [.command]), .closeTab)
        XCTAssertEqual(Shortcuts.action(keyCode: Shortcuts.keyT, modifiers: [.command, .shift]), .reopenTab)
        // ⇧⌘W is Bridge's no longer, so it reaches the terminal.
        XCTAssertNil(Shortcuts.action(keyCode: 13, modifiers: [.command, .shift]))
    }

    func testFontSizeKeys() {
        XCTAssertEqual(Shortcuts.action(keyCode: 24, modifiers: [.command]), .fontBigger)
        XCTAssertEqual(Shortcuts.action(keyCode: 24, modifiers: [.command, .shift]), .fontBigger)
        XCTAssertEqual(Shortcuts.action(keyCode: 27, modifiers: [.command]), .fontSmaller)
        XCTAssertEqual(Shortcuts.action(keyCode: 29, modifiers: [.command]), .fontReset)
    }

    func testSearchAndSessionKeys() {
        XCTAssertEqual(Shortcuts.action(keyCode: 35, modifiers: [.command]), .searchTabs)
        XCTAssertEqual(Shortcuts.action(keyCode: 34, modifiers: [.command]), .toggleSession)
    }

    func testHintsAreTheTabsNumbers() {
        XCTAssertEqual(Shortcuts.hint(forIndex: 0), "⌘1")
        XCTAssertEqual(Shortcuts.hint(forIndex: 8), "⌘9")
        XCTAssertEqual(Shortcuts.hint(forIndex: 11), "⌘12")
    }

    func testDigitsSelectAtOnceUpToNineTabs() {
        XCTAssertEqual(TabNumber.type(1, after: nil, count: 2).select, [1])
        XCTAssertEqual(TabNumber.type(9, after: nil, count: 9).select, [9])
        XCTAssertNil(TabNumber.type(1, after: nil, count: 9).typed)
    }

    func testOnlyATabNumberIsANumber() {
        // Exposé stays open for a tab's number and closes for every other shortcut.
        XCTAssertTrue(TabAction.number(1).isNumber)
        XCTAssertFalse(TabAction.select(0).isNumber)
        XCTAssertFalse(TabAction.expose.isNumber)
    }

    func testPastNineADigitThatBeginsATabNumberWaits() {
        // Twelve tabs: 1 begins 10–12, so it waits; 2 begins none, so it selects.
        XCTAssertEqual(TabNumber.type(1, after: nil, count: 12).select, [])
        XCTAssertEqual(TabNumber.type(1, after: nil, count: 12).typed, 1)
        XCTAssertEqual(TabNumber.type(2, after: nil, count: 12).select, [2])
        XCTAssertEqual(TabNumber.type(0, after: 1, count: 12).select, [10])
        XCTAssertEqual(TabNumber.type(2, after: 1, count: 12).select, [12])
        XCTAssertNil(TabNumber.type(2, after: 1, count: 12).typed)
    }

    func testADigitNoTabNumberContinuesStartsAfresh() {
        // ⌘1 ⌘5 with twelve tabs: no tab 15, so tab 1, then tab 5.
        XCTAssertEqual(TabNumber.type(5, after: 1, count: 12).select, [1, 5])
        // ⌘1 ⌘1 with twenty-five tabs: 11, which waits no further.
        XCTAssertEqual(TabNumber.type(1, after: 1, count: 25).select, [11])
        // ⌘1 ⌘2 with 120 tabs: 12 begins 120, so it waits again.
        XCTAssertEqual(TabNumber.type(2, after: 1, count: 120).typed, 12)
    }
}

final class BeaconParserTests: XCTestCase {
    private func resolved(_ fields: [String: Any]) -> Data {
        try! JSONSerialization.data(withJSONObject: fields)
    }

    func testRichSnapshotTakesTheLeadFromTheLabel() {
        let data = resolved([
            "project": "bridge", "task": "sidebar", "task_line": "sidebar", "mode": "release",
            "activity": "working", "color_state": "working", "label": "🚀 bridge", "rich": true,
        ])
        let snapshot = BeaconParser.snapshot(fromResolved: data, updated: Date())
        XCTAssertEqual(snapshot?.lead, "🚀")
        XCTAssertEqual(snapshot?.project, "bridge")
        XCTAssertEqual(snapshot?.line2, "sidebar")
        XCTAssertEqual(snapshot?.color, .working)
    }

    func testPlainSnapshotTakesTheLeadFromTheTitlePrefix() {
        let data = resolved([
            "project": "goals", "task": "review", "task_nl": "review", "mode": "dev",
            "activity": "blocked", "color_state": "blocked", "title_prefix": "❓ ",
            "pending_attention": true, "kind": "question",
        ])
        let snapshot = BeaconParser.snapshot(fromResolved: data, updated: Date())
        XCTAssertEqual(snapshot?.lead, "❓")
        XCTAssertEqual(snapshot?.color, .blocked)
    }

    func testDevLeadIsEmpty() {
        let data = resolved(["project": "x", "task": "", "mode": "dev", "activity": "idle", "color_state": "idle", "label": "x"])
        XCTAssertEqual(BeaconParser.snapshot(fromResolved: data, updated: Date())?.lead, "")
    }

    func testComputedLeadFollowsTitle06() {
        XCTAssertEqual(BeaconParser.computedLead(mode: "release", activity: "blocked", pending: true, kind: "permission"), "🔒")
        XCTAssertEqual(BeaconParser.computedLead(mode: "dev", activity: "background", pending: false, kind: nil), "⏳")
        XCTAssertEqual(BeaconParser.computedLead(mode: "pause", activity: "idle", pending: true, kind: nil), "⏸")
        XCTAssertEqual(BeaconParser.computedLead(mode: "dev", activity: "idle", pending: false, kind: nil), "")
    }

    func testUnknownColorStateReadsAsIdle() {
        let data = resolved(["project": "x", "color_state": "mystery"])
        XCTAssertEqual(BeaconParser.snapshot(fromResolved: data, updated: Date())?.color, .idle)
    }

    func testATabWearsItsMostUrgentSession() {
        let now = Date()
        let idle = BeaconSnapshot(project: "a", lead: "", line2: "", color: .idle, mode: "dev", note: "", updated: now)
        let blocked = BeaconSnapshot(project: "b", lead: "❓", line2: "", color: .blocked, mode: "dev", note: "", updated: now.addingTimeInterval(-60))
        let state = BeaconParser.aggregate([idle, blocked])
        XCTAssertEqual(state?.primary.project, "b")
        XCTAssertEqual(state?.sessionCount, 2)
        XCTAssertNil(BeaconParser.aggregate([]))
    }

    func testTiesGoToTheNewestSession() {
        let now = Date()
        let older = BeaconSnapshot(project: "old", lead: "", line2: "", color: .working, mode: "dev", note: "", updated: now.addingTimeInterval(-5))
        let newer = BeaconSnapshot(project: "new", lead: "", line2: "", color: .working, mode: "dev", note: "", updated: now)
        XCTAssertEqual(BeaconParser.aggregate([older, newer])?.primary.project, "new")
    }
}

final class ZellijTests: XCTestCase {
    func testParsesSessionListing() {
        let output = """
            bridge-abc123 [Created 2h ago] (current)
            \u{1b}[32;1mbridge-zz9\u{1b}[m [Created 3days ago] (EXITED - attach to resurrect)
            wise-galaxy [Created 7days ago]
            """
        let sessions = Zellij.parseSessions(output)
        XCTAssertEqual(sessions, [
            ZellijSessionInfo(name: "bridge-abc123", exited: false),
            ZellijSessionInfo(name: "bridge-zz9", exited: true),
            ZellijSessionInfo(name: "wise-galaxy", exited: false),
        ])
    }

    func testNoSessionsListsNothing() {
        XCTAssertEqual(Zellij.parseSessions("No active zellij sessions found.\n"), [])
    }

    func testPaneTitleDropsTheSessionPrefix() {
        XCTAssertEqual(Zellij.paneTitle(fromTerminalTitle: "Zellij (bridge-abc) - ~/src/bridge"), "~/src/bridge")
        XCTAssertEqual(Zellij.paneTitle(fromTerminalTitle: "Zellij (bridge-abc)"), "")
        XCTAssertEqual(Zellij.paneTitle(fromTerminalTitle: "vim"), "vim")
        XCTAssertEqual(Zellij.paneTitle(fromTerminalTitle: "bridge-qbm9pn | me@host:~"), "me@host:~")
    }

    func testFocusedPanePrefersTheClientsPane() {
        let json = """
            [{"id": 0, "is_plugin": true, "title": "tab-bar"},
             {"id": 1, "is_plugin": false, "is_focused": true, "title": "a", "pane_cwd": "/tmp/a",
              "command_state": {"cwd": {"path": "/tmp/a2"}}},
             {"id": 2, "is_plugin": false, "is_focused": true, "title": "b", "pane_cwd": "/tmp/b", "pane_command": "vim"}]
            """
        XCTAssertEqual(Zellij.focusedPane(json: json, preferring: 2), PaneInfo(cwd: "/tmp/b", title: "b"))
        XCTAssertEqual(Zellij.focusedPane(json: json, preferring: nil)?.cwd, "/tmp/a2")
        XCTAssertEqual(Zellij.clientPaneID("CLIENT_ID  ZELLIJ_PANE_ID RUNNING_COMMAND\n1  terminal_2  vim\n"), 2)
        XCTAssertNil(Zellij.clientPaneID("CLIENT_ID  ZELLIJ_PANE_ID RUNNING_COMMAND\n"))
    }

    func testPaneInfoReadsLikeATerminalTab() {
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        XCTAssertEqual(PaneInfo(cwd: home, title: "").headline, "~")
        XCTAssertEqual(PaneInfo(cwd: home, title: "").detail, "")
        let project = PaneInfo(cwd: home + "/src/bridge", title: "")
        XCTAssertEqual(project.headline, "bridge")
        XCTAssertEqual(project.detail, "~/src/bridge")
    }

    func testAPaneRunningAProgramShowsItsDirectory() {
        let json = """
            [{"id": 1, "is_plugin": false, "is_focused": true, "title": "ping localhost", "pane_cwd": "/tmp/a",
              "pane_command": "ping localhost", "terminal_command": "ping localhost"}]
            """
        let pane = Zellij.focusedPane(json: json, preferring: nil)
        XCTAssertEqual(pane?.headline, "a")
        XCTAssertEqual(pane?.detail, "/tmp/a")
    }

    func testNewSessionsStartLockedWithBridgesKeys() {
        XCTAssertFalse(Zellij.attachArguments(session: "bridge-x").contains("--default-mode"))
        let arguments = Zellij.attachArguments(session: "bridge-x", keys: "/k.kdl").joined(separator: " ")
        XCTAssertTrue(arguments.hasSuffix("--default-mode locked --keybinds-preset /k.kdl"))
    }

    func testBridgesKeysReturnToLockedRatherThanNormal() {
        let dump = [
            "preset {", #"    name "Default""#, "}", "keybinds {",
            "    locked {", #"        bind "{primary} g" { SwitchToMode "Normal"; }"#, "    }",
            "    pane {", #"        bind "p" { SwitchToMode "Normal"; }"#, #"        bind "n" { NewPane; SwitchToMode "Normal"; }"#, "    }",
            #"    shared_except "locked" {"#, #"        bind "{primary} g" { SwitchToMode "Locked"; }"#, "    }",
            #"    shared_except "normal" "locked" {"#, #"        bind "Enter" "Esc" { SwitchToMode "Normal"; }"#, "    }",
            "}",
        ].joined(separator: "\n")
        let preset = ZellijKeys.preset(fromDefault: dump)
        XCTAssertTrue(preset.contains(#"    default_mode "locked""#))
        XCTAssertTrue(preset.contains(#"bind "{secondary} g" { SwitchToMode "Normal"; }"#))
        XCTAssertTrue(preset.contains(#"bind "{secondary} g" { SwitchToMode "Locked"; }"#))
        XCTAssertFalse(preset.contains("{primary} g"))
        XCTAssertTrue(preset.contains(#"bind "p" { SwitchToMode "Locked"; }"#))
        XCTAssertTrue(preset.contains(#"bind "n" { NewPane; SwitchToMode "Locked"; }"#))
        XCTAssertTrue(preset.contains(#"bind "Enter" "Esc" { SwitchToMode "Locked"; }"#))
    }

    func testThePresetBindsTheKeysFindUses() {
        let dump = ["keybinds {", "    locked {", "    }", "}", "mousebinds {", "    shared {", "    }", "}"].joined(separator: "\n")
        let lines = ZellijKeys.preset(fromDefault: dump).components(separatedBy: "\n")
        // In every mode, inside keybinds, and nowhere else.
        XCTAssertEqual(lines, ["keybinds {", "    locked {", "    }"] + FindKey.bindings + ["}", "mousebinds {", "    shared {", "    }", "}"])
        XCTAssertEqual(FindKey.bindings.first, "    shared {")
        XCTAssertTrue(FindKey.bindings.contains(#"        bind "Ctrl Alt Shift F7" { SwitchToMode "EnterSearch"; Search "up"; }"#))
        XCTAssertEqual(FindKey.older.bytes, Array("\u{1b}[18;8~".utf8))
        XCTAssertEqual(Set(FindKey.allCases.map(\.bytes)).count, FindKey.allCases.count)
    }

    func testAttachCreatesOrResurrectsAndAlwaysDetachesOnForceClose() {
        let arguments = Zellij.attachArguments(session: "bridge-x")
        XCTAssertEqual(Array(arguments.prefix(5)), ["attach", "--create", "bridge-x", "options", "--on-force-close"])
        XCTAssertEqual(arguments[5], "detach")
    }

    func testNewSessionsStartWithBarsHiddenQuietly() {
        let arguments = Zellij.attachArguments(session: "bridge-x").joined(separator: " ")
        XCTAssertTrue(arguments.contains("--bars-hidden-on-start all"))
        XCTAssertTrue(arguments.contains("--hidden-bars-notification false"))
    }

    func testZellijsHintsAreOff() {
        let arguments = Zellij.attachArguments(session: "bridge-x").joined(separator: " ")
        XCTAssertTrue(arguments.contains("--mode-hints-when-bars-hidden false"))
        XCTAssertTrue(arguments.contains("--mouse-hover-tips false"))
    }

    func testNewSessionsStartWithoutPaneFrames() {
        // A frame's title is whatever the pane's program sets, `user@host:~` for a shell.
        let arguments = Zellij.attachArguments(session: "bridge-x").joined(separator: " ")
        XCTAssertTrue(arguments.contains("--pane-frames false"))
    }

    func testFocusesTheNextOrPreviousPaneOfTheSession() {
        XCTAssertEqual(Zellij.focusPaneArguments(session: "bridge-x", next: true), ["--session", "bridge-x", "action", "focus-next-pane"])
        XCTAssertEqual(Zellij.focusPaneArguments(session: "bridge-x", next: false), ["--session", "bridge-x", "action", "focus-previous-pane"])
        XCTAssertEqual(Zellij.resizePaneArguments(session: "bridge-x", direction: .left), ["--session", "bridge-x", "action", "resize", "increase", "left"])
    }

    func testOwnsOnlyItsChannelsTabSessions() {
        let release = Channel.release.sessionPrefix
        XCTAssertTrue(Zellij.isOwnSession("bridge-abc234", prefix: release))
        XCTAssertFalse(Zellij.isOwnSession("bridge-dev-abc234", prefix: release))
        XCTAssertFalse(Zellij.isOwnSession("bridge-abc23", prefix: release))
        XCTAssertFalse(Zellij.isOwnSession("bridge-abc0l1", prefix: release))
        XCTAssertFalse(Zellij.isOwnSession("wise-galaxy", prefix: release))
        let dev = Channel.dev.sessionPrefix
        XCTAssertTrue(Zellij.isOwnSession("bridge-dev-abc234", prefix: dev))
        XCTAssertFalse(Zellij.isOwnSession("bridge-abc234", prefix: dev))
    }

    func testClientEnvironmentTagsTheTab() {
        let zellij = Zellij(binary: "/bin/true", environment: ["PATH": "/bin", "ZELLIJ": "0"])
        let env = zellij.clientEnvironment(tabID: "abc")
        XCTAssertTrue(env.contains("BRIDGE_TAB_ID=abc"))
        XCTAssertTrue(env.contains("TERM=xterm-256color"))
        XCTAssertTrue(env.contains("PATH=/bin"))
    }

    func testTabIDsAreShortAndUnambiguous() {
        let id = Zellij.newTabID()
        XCTAssertEqual(id.count, 6)
        XCTAssertFalse(id.contains { "l1o0".contains($0) })
    }
}

final class DebugHookTests: XCTestCase {
    func testAnActionsArgumentIsWhatFollowsItsFirstColon() {
        func split(_ action: String) -> [String]? { DebugHook.split(action).map { [$0.name, $0.argument] } }
        XCTAssertEqual(split("press:cmd+f"), ["press", "cmd+f"])
        XCTAssertEqual(split("js:a ? b : c"), ["js", "a ? b : c"])
        XCTAssertEqual(split("type::"), ["type", ":"])
        // An empty name hands naming back to the app.
        XCTAssertEqual(split("rename:"), ["rename", ""])
        XCTAssertNil(split("search"))
    }
}

final class FindTests: XCTestCase {
    private func bytes(_ parts: Any...) -> [UInt8] {
        parts.flatMap { ($0 as? FindKey)?.bytes ?? Array(($0 as! String).utf8) }
    }

    func testAFindStartsOverUnlessTheEndOfItsTextChanged() {
        XCTAssertEqual(FindKey.edit(from: nil, to: "need"), bytes(FindKey.restart, "need", FindKey.options))
        XCTAssertEqual(FindKey.edit(from: "need", to: "needle"), bytes(FindKey.resume, "le", FindKey.options))
        XCTAssertEqual(FindKey.edit(from: "needle", to: "need"), bytes(FindKey.resume, "\u{7f}\u{7f}", FindKey.options))
        XCTAssertEqual(FindKey.edit(from: "needle", to: "noodle"), bytes(FindKey.restart, "noodle", FindKey.options))
    }

    func testAnEmptyFindSearchesForNothing() {
        XCTAssertEqual(FindKey.edit(from: nil, to: ""), FindKey.restart.bytes)
        XCTAssertEqual(FindKey.edit(from: "needle", to: ""), FindKey.restart.bytes)
    }

    func testEveryEditPutsZellijInSearchFirst() {
        // Else the text would reach the program after a scroll or a click left search.
        for (old, new) in [(nil, "a"), ("a", "ab"), ("ab", "a"), ("ab", "x"), ("a", "")] as [(String?, String)] {
            let sent = FindKey.edit(from: old, to: new)
            XCTAssertTrue(sent.starts(with: FindKey.restart.bytes) || sent.starts(with: FindKey.resume.bytes))
        }
        for key in FindKey.allCases where key != .options {
            XCTAssertTrue(FindKey.bindings.contains { $0.contains("F\(key.rawValue)\" { SwitchToMode \"EnterSearch\";") })
        }
    }

    func testDeletingAnAccentCountsWhatZellijDeletes() {
        // One character, two scalars: the letter and its accent.
        XCTAssertEqual(FindKey.edit(from: "ne\u{301}", to: "n"), bytes(FindKey.resume, "\u{7f}\u{7f}", FindKey.options))
        XCTAssertEqual(FindKey.edit(from: "e", to: "e\u{301}"), bytes(FindKey.resume, "\u{301}", FindKey.options))
    }

    func testControlCharactersNeverReachZellij() {
        XCTAssertEqual(FindKey.text("one\r\ntwo\t\u{1b}[20;8~\u{3}é"), "onetwo[20;8~é")
    }

    func testAPaneIsScrolledBackWhileZellijSaysSo() {
        var modes = ClientModes()
        XCTAssertFalse(modes.scrolledBack)
        modes.read(#"{"event":"initial_state","clients":[{"client_id":1,"pane_id":"terminal_0","mode":"locked"}]}"#)
        XCTAssertFalse(modes.scrolledBack)
        modes.read(#"{"event":"mode_changed","client_id":1,"mode":"scroll","previous_mode":"locked"}"#)
        XCTAssertTrue(modes.scrolledBack)
        modes.read("not json")
        XCTAssertTrue(modes.scrolledBack)
        modes.read(#"{"event":"mode_changed","client_id":1,"mode":"locked","previous_mode":"scroll"}"#)
        XCTAssertFalse(modes.scrolledBack)
    }

    func testAnotherClientOnTheSessionMustBeScrolledBackToo() {
        var modes = ClientModes()
        modes.read(#"{"event":"initial_state","clients":[{"client_id":1,"mode":"scroll"},{"client_id":3,"mode":"locked"}]}"#)
        XCTAssertFalse(modes.scrolledBack)
        modes.read(#"{"event":"client_detached","client_id":3}"#)
        XCTAssertTrue(modes.scrolledBack)
    }
}

final class PaneLayoutTests: XCTestCase {
    private func pane(
        _ id: Int, x: Int = 0, y: Int = 0, columns: Int = 10, rows: Int = 10, tab: Int = 0, focused: Bool = false,
        floats: Bool = false, fullscreen: Bool = false, selectable: Bool = true, suppressed: Bool = false, text: String? = nil, background: String? = nil, plugin: Bool = false
    ) -> String {
        """
        {"id": \(id), "is_plugin": \(plugin), "default_fg": \(text.map { "\"\($0)\"" } ?? "null"), "default_bg": \(background.map { "\"\($0)\"" } ?? "null"), "is_suppressed": \(suppressed), "is_selectable": \(selectable), "is_focused": \(focused), "is_floating": \(floats),
         "is_fullscreen": \(fullscreen), "is_collapsed": false, "tab_id": \(tab), "title": "p\(id)", "pane_x": \(x), "pane_y": \(y), "pane_columns": \(columns), "pane_rows": \(rows),
         "pane_content_x": \(x), "pane_content_y": \(y), "pane_content_columns": \(columns), "pane_content_rows": \(rows)}
        """
    }

    private func layout(_ panes: [String], client: String? = nil) -> PaneLayout? {
        PaneLayout(json: "[\(panes.joined(separator: ","))]", client: client)
    }

    func testOnlyPanesInViewCount() {
        let split = [pane(0, focused: true), pane(1), pane(2, tab: 1, focused: true), pane(3, selectable: false), pane(4, suppressed: true)]
        XCTAssertEqual(layout(split)?.panes.map(\.id), ["terminal_0", "terminal_1"])
        XCTAssertEqual(layout(split, client: "terminal_2")?.panes.map(\.id), ["terminal_2"])
        // Floating panes are listed while they're put away, and each kind has its own focus.
        let floating = [pane(0, focused: true), pane(1), pane(2, focused: true, floats: true)]
        XCTAssertEqual(layout(floating, client: "terminal_0")?.panes.count, 2)
        XCTAssertEqual(layout(floating, client: "terminal_2")?.panes.count, 3)
        XCTAssertEqual(layout([pane(0, focused: true, fullscreen: true), pane(1)])?.panes.count, 1)
        XCTAssertNil(layout([]))
        XCTAssertNil(PaneLayout(json: "", client: nil))
    }

    func testPanesBesideTheFocusedOneAreDimmed() throws {
        let color = try XCTUnwrap(PaneDim.standard.color), older = try XCTUnwrap(PaneDim(0.8).color)
        let dimmed = PaneColors(text: color), plain = PaneColors()
        func recolored(_ panes: [String], client: String? = nil, by dim: PaneDim = .standard) throws -> [String: PaneColors] {
            var layout = try XCTUnwrap(layout(panes, client: client))
            let colors = layout.recolor(for: dim)
            XCTAssertEqual(layout.recolor(for: dim), [:], "asks for nothing twice")
            return colors
        }
        XCTAssertEqual(try recolored([pane(0, focused: true)]), [:])
        XCTAssertEqual(try recolored([pane(0, focused: true), pane(1), pane(2)]), ["terminal_1": dimmed, "terminal_2": dimmed])
        XCTAssertEqual(try recolored([pane(0), pane(1, focused: true, text: color)]), ["terminal_0": dimmed, "terminal_1": plain])
        // The other pane closed, or the focused one fills the tab.
        XCTAssertEqual(try recolored([pane(0, focused: true, text: color)]), ["terminal_0": plain])
        XCTAssertEqual(try recolored([pane(0, focused: true, fullscreen: true), pane(1, text: color)]), ["terminal_1": plain])
        // The setting changed, or was turned off, while the session kept the old color.
        XCTAssertEqual(try recolored([pane(0, focused: true, text: older), pane(1, text: older)]), ["terminal_0": plain, "terminal_1": dimmed])
        XCTAssertEqual(try recolored([pane(0, focused: true), pane(1, text: color)], by: PaneDim(0)), ["terminal_1": plain])
        // A plugin's pane has no program's text to dim.
        XCTAssertEqual(try recolored([pane(0), pane(1, text: color), pane(5, floats: true, plugin: true)], client: "plugin_5"), ["terminal_0": dimmed])
        XCTAssertEqual(try recolored([pane(0, focused: true), pane(5, plugin: true)]), [:])
    }

    func testAProgramsOwnPaneColorsStay() throws {
        let color = try XCTUnwrap(PaneDim.standard.color)
        func recolored(_ panes: [String]) throws -> [String: PaneColors] {
            var layout = try XCTUnwrap(layout(panes))
            return layout.recolor(for: .standard)
        }
        XCTAssertEqual(try recolored([pane(0, focused: true, background: "#001a3a"), pane(1, background: "#fdf6e3"), pane(2, text: "#00e000")]), [:])
        // It set one after its pane was dimmed: only the dimming goes.
        XCTAssertEqual(try recolored([pane(0, focused: true), pane(1, text: color, background: "#fdf6e3")]), ["terminal_1": PaneColors(background: "#fdf6e3")])
    }

    func testBackgroundsBridgeOnceGaveAreTakenBack() throws {
        var layout = try XCTUnwrap(layout([pane(0, focused: true, background: "#343641"), pane(1, background: "#393a45")]))
        XCTAssertEqual(layout.recolor(for: .standard), ["terminal_0": PaneColors(), "terminal_1": PaneColors(text: PaneDim.standard.color)])
    }

    func testAPaneIsGivenBothItsColorsAtOnce() {
        func arguments(_ colors: PaneColors) -> [String] { Array(Zellij.colorPaneArguments(session: "bridge-x", pane: "terminal_1", colors: colors).dropFirst(6)) }
        XCTAssertEqual(arguments(PaneColors()), ["--reset"])
        XCTAssertEqual(arguments(PaneColors(text: "#909194")), ["--fg", "#909194"])
        XCTAssertEqual(arguments(PaneColors(text: "#909194", background: "#001a3a")), ["--fg", "#909194", "--bg", "#001a3a"])
    }

    func testASwitchBeforeZellijAnswersLeavesOnePaneUndimmed() throws {
        var layout = try XCTUnwrap(layout([pane(0, focused: true), pane(1), pane(2)]))
        _ = layout.recolor(for: .standard)
        layout.focused = "terminal_1"
        _ = layout.recolor(for: .standard)
        layout.focused = "terminal_2"
        XCTAssertEqual(layout.recolor(for: .standard), ["terminal_1": PaneColors(text: PaneDim.standard.color), "terminal_2": PaneColors()])
    }

    func testADividerIsThePartThatMovesTogether() throws {
        // One pane beside two: the column between moves all three, the row only those two.
        let three = try XCTUnwrap(layout([
            pane(0, columns: 59, rows: 40, focused: true), pane(1, x: 60, columns: 60, rows: 19), pane(2, x: 60, y: 20, columns: 60, rows: 20),
        ])).dividers
        XCTAssertEqual(three, [
            PaneDivider(axis: .column, before: ["terminal_0"], after: ["terminal_1", "terminal_2"], position: 59, span: 0..<40, anchor: 9, middle: 59),
            PaneDivider(axis: .row, before: ["terminal_1"], after: ["terminal_2"], position: 19, span: 60..<120, anchor: 90, middle: 19),
        ])
        // Two beside two: each half of the column moves by itself, though they line up.
        let four = try XCTUnwrap(layout([
            pane(0, columns: 59, rows: 19, focused: true), pane(1, x: 60, columns: 60, rows: 19),
            pane(2, y: 20, columns: 59, rows: 20), pane(3, x: 60, y: 20, columns: 60, rows: 20),
        ])).dividers.filter { $0.axis == .column }
        XCTAssertEqual(four.map(\.span), [0..<19, 20..<40])
        // One pane between two takes both, whichever comes first.
        let joined = try XCTUnwrap(layout([
            pane(0, columns: 59, rows: 19, focused: true), pane(1, y: 20, columns: 59, rows: 20), pane(2, x: 60, columns: 60, rows: 40),
        ])).dividers.filter { $0.axis == .column }
        XCTAssertEqual(joined.map(\.before), [["terminal_0", "terminal_1"]])
    }

    func testNoDividerShowsUnderAFloatingPaneOrBesideOneAlone() {
        XCTAssertEqual(layout([pane(0, focused: true)])?.dividers, [])
        let floating = [pane(0, focused: true), pane(1, x: 11), pane(2, focused: true, floats: true)]
        XCTAssertEqual(layout(floating, client: "terminal_2")?.dividers, [])
        XCTAssertEqual(layout(floating, client: "terminal_0")?.dividers.count, 1)
    }

    func testMovingADividerIsADragOnItsCell() throws {
        let divider = PaneDivider(axis: .column, before: ["terminal_0"], after: ["terminal_1"], position: 59, span: 0..<40, anchor: 20, middle: 59)
        XCTAssertEqual(divider.press + divider.drag(to: 44) + divider.release(at: 44), "\u{1b}[<0;60;21M\u{1b}[<32;45;21M\u{1b}[<0;45;21m")
        let row = PaneDivider(axis: .row, before: ["terminal_0"], after: ["terminal_1"], position: 19, span: 0..<120, anchor: 60, middle: 19)
        XCTAssertEqual(row.drag(to: 25), "\u{1b}[<32;61;26M")
    }

    func testPanesAreCountedInReadingOrderWithFloatingOnesLast() throws {
        // Listed in the order they opened: left, bottom right, top right.
        let tiled = [pane(0, columns: 59, rows: 40), pane(1, x: 60, y: 20, columns: 60, rows: 20, focused: true), pane(2, x: 60, columns: 60, rows: 19)]
        let split = try XCTUnwrap(layout(tiled))
        XCTAssertEqual(split.position, "3 of 3")
        let floating = try XCTUnwrap(layout(tiled + [pane(3, x: 5, y: 5, focused: true, floats: true)], client: "terminal_3"))
        XCTAssertEqual(floating.position, "4 of 4")
        XCTAssertNil(try XCTUnwrap(layout([pane(0, focused: true)])).position)
    }

    func testReadsTheEventsThatMovePanes() {
        XCTAssertEqual(PaneEvent(line: #"{"event":"pane_focused","client_id":1,"pane_id":"terminal_1","tab_id":0,"previous_pane_id":"terminal_0"}"#), .focused("terminal_1"))
        XCTAssertEqual(PaneEvent(line: #"{"event":"pane_opened","pane":{"pane_id":"terminal_2","tab_id":0}}"#), .opened("terminal_2"))
        XCTAssertEqual(PaneEvent(line: #"{"event":"pane_closed","pane_id":"terminal_2"}"#), .closed("terminal_2"))
        XCTAssertEqual(PaneEvent(line: #"{"event":"pane_moved","pane_id":"terminal_2"}"#), .changed)
        XCTAssertEqual(PaneEvent(line: #"{"event":"initial_state","clients":[]}"#), .changed)
        XCTAssertNil(PaneEvent(line: #"{"event":"mode_changed","client_id":1,"mode":"scroll"}"#))
        XCTAssertNil(PaneEvent(line: "not json"))
    }

    func testTheClientsPaneCanBeAPlugin() {
        XCTAssertEqual(PaneLayout.clientPane("CLIENT_ID  ZELLIJ_PANE_ID RUNNING_COMMAND\n1  plugin_5  N/A\n"), "plugin_5")
        XCTAssertNil(PaneLayout.clientPane("CLIENT_ID  ZELLIJ_PANE_ID RUNNING_COMMAND\n"))
    }

    func testDimmingIsKeptWithinBounds() throws {
        XCTAssertEqual(PaneDim(BridgeConfig()), .standard)
        XCTAssertEqual(PaneDim(try BridgeConfig.parse("inactive-panes dim=7")).amount, 0.8)
        XCTAssertNil(PaneDim(try BridgeConfig.parse("inactive-panes dim=0")).color)
        XCTAssertEqual(PaneDim(0.5).color, "#909194")
        // What it once had beside it is ignored.
        XCTAssertEqual(PaneDim(try BridgeConfig.parse("inactive-panes blur=0.5 dim=0.3 outline=true")).amount, 0.3)
    }
}

@MainActor
final class SidebarFitTests: XCTestCase {
    private func sidebar(_ tabs: [CardModel], name: String? = nil) -> SidebarView {
        let sidebar = SidebarView(frame: NSRect(x: 0, y: 0, width: 248, height: 400))
        sidebar.workspaceName = name
        sidebar.update(models: tabs.enumerated().map { ("tab\($0)", $1) })
        sidebar.layoutSubtreeIfNeeded()
        return sidebar
    }

    private func width(_ tabs: CardModel..., name: String? = nil) -> CGFloat { sidebar(tabs, name: name).fittingWidth }

    /// The labels too narrow for their text.
    private func truncated(in view: NSView) -> [String] {
        view.subviews.flatMap { view -> [String] in
            guard let label = view as? NSTextField, !label.isHidden, let cell = label.cell else { return truncated(in: view) }
            return cell.cellSize.width > label.frame.width ? [label.stringValue] : []
        }
    }

    func testNothingIsCutAtTheFit() {
        let tabs = [
            CardModel(lead: "🔒", title: "a-much-longer-project-name", selected: true, extraSessions: 2),
            CardModel(title: "develop", subtitle: "~/src/github/chris-peterson/bridge/docs/develop"),
        ]
        for shown in [[tabs[0]], [tabs[1]], tabs] {
            let sidebar = sidebar(shown, name: "Everything about the ledger")
            sidebar.setFrameSize(NSSize(width: sidebar.fittingWidth, height: 400))
            sidebar.layoutSubtreeIfNeeded()
            XCTAssertEqual(truncated(in: sidebar), [])
            sidebar.setFrameSize(NSSize(width: 190, height: 400))
            sidebar.layoutSubtreeIfNeeded()
            XCTAssertFalse(truncated(in: sidebar).isEmpty)
        }
    }

    /// A tab keeps its place whether the sidebar is pinned, hidden, or slid in (SIDEBAR-02).
    func testRailBoxesAreLevelWithTheTabs() throws {
        let sidebar = sidebar([CardModel(title: "ledger"), CardModel(title: "handbook"), CardModel(title: "storefront")])
        let rail = RailView(frame: NSRect(x: 0, y: 0, width: RailView.width, height: 400))
        for floating in [false, true] {
            sidebar.floating = floating
            sidebar.layoutSubtreeIfNeeded()
            for index in 0..<3 {
                let card = try XCTUnwrap(sidebar.card(at: index))
                let row = sidebar.convert(card.bounds, from: card)
                XCTAssertEqual(rail.box(at: index).minY, row.minY)
                XCTAssertEqual(rail.box(at: index).height, row.height)
            }
        }
        rail.scrolled = 30
        XCTAssertEqual(rail.box(at: 0).minY, SidebarView.headerHeight - 30)
    }

    /// The traffic lights have their own room above the terminal (SIDEBAR-09).
    func testTheTitleStripHoldsTheTrafficLights() throws {
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 600, height: 400),
                              styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView], backing: .buffered, defer: true)
        for kind in [NSWindow.ButtonType.closeButton, .miniaturizeButton, .zoomButton] {
            let button = try XCTUnwrap(window.standardWindowButton(kind))
            let frame = try XCTUnwrap(button.superview).convert(button.frame, to: nil)
            XCTAssertLessThan(400 - frame.minY, WorkspaceWindowController.titleStrip)
        }
    }

    func testRailBoxesHoldTwoDigitsAndTheCommandKey() {
        let before = TabCardView.textSize
        defer { TabCardView.textSize = before }
        for size in stride(from: Interface.minimumTextSize, through: Interface.maximumTextSize, by: 1) {
            TabCardView.textSize = size
            for held in [false, true] {
                let label = RailView.label(88, commandHeld: held).size()
                XCTAssertLessThan(label.width, RailView.boxWidth - 2)
                XCTAssertLessThan(label.height, TabCardView.height)
            }
        }
    }

    func testFitsTheLongestTextOfAnyTab() {
        let short = CardModel(title: "ledger"), long = CardModel(title: "a-much-longer-project-name")
        XCTAssertEqual(width(short, long), width(long))
        XCTAssertGreaterThan(width(long), width(short))
        let task = CardModel(title: "ledger", subtitle: "Reconcile the totals across every account")
        XCTAssertGreaterThan(width(task), width(short))
        XCTAssertGreaterThan(width(short, name: "A workspace with a long name"), width(short))
    }

    func testARowThatCutsItsTextOffOpensOverTheTerminal() throws {
        let task = CardModel(title: "ledger", subtitle: "Reconcile the totals across every account"), short = CardModel(title: "api")
        let sidebar = sidebar([task, short]), host = NSView(frame: NSRect(x: 0, y: 0, width: 900, height: 400))
        host.addSubview(sidebar)
        var opened: NSView?
        sidebar.onOpenRow = { opened = $0; host.addSubview($0) }
        XCTAssertEqual(sidebar.cards.map(\.isCut), [true, false])
        sidebar.openRow(sidebar.cards[0])
        let row = try XCTUnwrap(opened as? TabCardView)
        row.layoutSubtreeIfNeeded()
        XCTAssertFalse(row.isCut)
        // It starts where the row is, and only its right edge moves.
        let resting = host.convert(sidebar.cards[0].bounds, from: sidebar.cards[0])
        XCTAssertEqual(row.frame.origin, resting.origin)
        XCTAssertEqual(row.frame.height, resting.height)
        XCTAssertGreaterThan(row.frame.width, resting.width)
        sidebar.closeRow()
        XCTAssertNil(row.superview)
        // Never past the terminal.
        sidebar.openLimit = { 260 }
        sidebar.openRow(sidebar.cards[0])
        XCTAssertEqual(row.frame.maxX, 260)
    }

    func testARowIsCutOnlyWhereItsTextDoesNotFit() {
        let task = CardModel(title: "ledger", subtitle: "Reconcile the totals across every account")
        let sidebar = sidebar([task])
        XCTAssertTrue(sidebar.cards[0].isCut)
        sidebar.setFrameSize(NSSize(width: sidebar.fittingWidth, height: 400))
        sidebar.layoutSubtreeIfNeeded()
        sidebar.cards[0].layoutSubtreeIfNeeded()
        XCTAssertFalse(sidebar.cards[0].isCut)
    }

    func testShowingKeysMovesNothingInTheHeader() throws {
        for (name, fits) in [("acme", true), ("A workspace with a much longer name", false)] {
            let sidebar = sidebar([CardModel(title: "ledger")], name: name)
            let label = try XCTUnwrap(sidebar.subviews.first { ($0 as? NSTextField)?.stringValue == name })
            let resting = label.frame
            sidebar.update(models: [("tab0", CardModel(title: "ledger", commandHeld: true))])
            sidebar.layoutSubtreeIfNeeded()
            XCTAssertEqual(label.frame.origin, resting.origin)
            // Only a name that needs their room gives up its end to them.
            XCTAssertEqual(label.frame.width == resting.width, fits)
        }
    }

    func testSelectingATabDoesNotChangeTheFit() {
        var tab = CardModel(title: "a-much-longer-project-name")
        let resting = width(tab)
        tab.selected = true
        XCTAssertEqual(width(tab), resting)
    }
}

final class ZellijRunTests: XCTestCase {
    /// A command that shrugs off SIGTERM, as a wedged zellij client can, once crashed Bridge
    /// when its timeout read the status before it had exited.
    func testATimeoutWaitsForTheProcessToExit() {
        let shell = Zellij(binary: "/bin/sh", environment: ["PATH": "/usr/bin:/bin"])
        let result = shell.run(["-c", "trap '' TERM; exec sleep 5"], timeout: 0.2)
        XCTAssertEqual(result.status, -1)
    }

    func testAFinishedCommandKeepsItsStatusAndOutput() {
        let shell = Zellij(binary: "/bin/sh", environment: ["PATH": "/usr/bin:/bin"])
        let result = shell.run(["-c", "echo hi; exit 3"])
        XCTAssertEqual(result.status, 3)
        XCTAssertEqual(result.output, "hi\n")
    }
}

final class ProcessInspectorTests: XCTestCase {
    func testParsesProcArgs() {
        var bytes: [UInt8] = []
        var argc: Int32 = 2
        withUnsafeBytes(of: &argc) { bytes += $0 }
        bytes += Array("/usr/local/bin/claude".utf8) + [0, 0, 0, 0]
        bytes += Array("claude".utf8) + [0] + Array("--resume".utf8) + [0]
        bytes += Array("BRIDGE_TAB_ID=k3x9q2".utf8) + [0] + Array("ZELLIJ_SESSION_NAME=bridge-k3x9q2".utf8) + [0, 0]
        let parsed = ProcessInspector.parseProcArgs(bytes)
        XCTAssertEqual(parsed?.arguments, ["claude", "--resume"])
        XCTAssertEqual(parsed?.environment["BRIDGE_TAB_ID"], "k3x9q2")
        XCTAssertEqual(parsed?.environment["ZELLIJ_SESSION_NAME"], "bridge-k3x9q2")
    }

    func testReadsOurOwnEnvironment() {
        let env = ProcessInspector.environment(of: getpid())
        XCTAssertNotNil(env)
        XCTAssertEqual(env?["HOME"], ProcessInfo.processInfo.environment["HOME"])
    }

    func testGroupsByTerminalAndSpotsClaude() {
        let entries = ProcessInspector.parsePS("""
              101 ttys003  -zsh
              102 ttys003  claude
              103 ??       /usr/sbin/cfprefsd
              104 ttys004  /Applications/Some App.app/Contents/MacOS/thing
            """)
        let grouped = ProcessInspector.group(entries)
        XCTAssertEqual(grouped["ttys003"]?.count, 2)
        XCTAssertNil(grouped["??"])
        XCTAssertEqual(grouped["ttys004"]?.first?.command, "/Applications/Some App.app/Contents/MacOS/thing")
        XCTAssertTrue(grouped["ttys003"]?.contains(where: \.isClaude) ?? false)
        XCTAssertEqual(ProcessInspector.normalizeTTY("/dev/ttys003\n"), "ttys003")
    }
}

final class LoginEnvironmentTests: XCTestCase {
    func testReadsOnlyBetweenTheMarkers() {
        let marker = LoginEnvironment.marker
        let raw = "motd noise\n\(marker)PATH=/opt/homebrew/bin:/usr/bin\0LANG=en_US.UTF-8\0MULTI=a\nb\0\(marker)trailing"
        let env = LoginEnvironment.parse(Data(raw.utf8))
        XCTAssertEqual(env["PATH"], "/opt/homebrew/bin:/usr/bin")
        XCTAssertEqual(env["LANG"], "en_US.UTF-8")
        XCTAssertEqual(env["MULTI"], "a\nb")
        XCTAssertEqual(env.count, 3)
    }

    func testTerminalIdentityIsNotCarriedOver() {
        XCTAssertTrue(LoginEnvironment.isDropped("ITERM_SESSION_ID"))
        XCTAssertTrue(LoginEnvironment.isDropped("ZELLIJ_SESSION_NAME"))
        XCTAssertTrue(LoginEnvironment.isDropped("TERM_PROGRAM"))
        XCTAssertFalse(LoginEnvironment.isDropped("PATH"))
        XCTAssertTrue(LoginEnvironment.isInherited("CLAUDECODE"))
        XCTAssertFalse(LoginEnvironment.isDropped("CLAUDE_CODE_USE_BEDROCK"))
    }
}

final class KDLTests: XCTestCase {
    func testReadsNodesArgumentsPropertiesAndChildren() throws {
        let nodes = try KDL.parse("""
            // a comment
            font "PT Mono" size=15 bold=false
            layout {
                pane split_direction="vertical"; pane
            }
            """)
        XCTAssertEqual(nodes.count, 2)
        XCTAssertEqual(nodes[0].arguments, [.string("PT Mono")])
        XCTAssertEqual(nodes[0]["size"], .number(15))
        XCTAssertEqual(nodes[0]["bold"], .bool(false))
        XCTAssertEqual(nodes[1].children.map(\.name), ["pane", "pane"])
        XCTAssertEqual(nodes[1].children[0]["split_direction"], .string("vertical"))
    }

    func testReadsWhatAPersonTypes() throws {
        let nodes = try KDL.parse(#"""
            /- skipped "node"
            path r"C:\no\escapes" r#"has "quotes""# /- "gone"
            /* block /* nested */ comment */ n 0x1f -2.5e1 1_000 null #true
            "quoted name" (u8)7 key="tab\tand \u{1F680}"
            long \
                "continued"
            """#)
        XCTAssertEqual(nodes.map(\.name), ["path", "n", "quoted name", "long"])
        XCTAssertEqual(nodes[0].arguments, [.string(#"C:\no\escapes"#), .string(#"has "quotes""#)])
        XCTAssertEqual(nodes[1].arguments, [.number(31), .number(-25), .number(1000), .null, .bool(true)])
        XCTAssertEqual(nodes[2].arguments, [.number(7)])
        XCTAssertEqual(nodes[2]["key"], .string("tab\tand 🚀"))
        XCTAssertEqual(nodes[3].arguments, [.string("continued")])
    }

    func testRejectsBareStringsAndSaysWhere() {
        XCTAssertThrowsError(try KDL.parse("ok 1\nfont PTMono")) { error in
            XCTAssertEqual((error as? KDLError)?.line, 2)
        }
        XCTAssertThrowsError(try KDL.parse("node \"unterminated"))
        XCTAssertThrowsError(try KDL.parse("node {"))
    }

    func testWritesWhatItReads() throws {
        let nodes = [
            KDLNode("workspace", [.string("Clients \"A\"")], properties: [KDLProperty(key: "open", value: .bool(true))], children: [
                KDLNode("sidebar", properties: [KDLProperty(key: "width", value: .number(248.5))]),
                KDLNode("tab", [.string("abc234")], properties: [KDLProperty(key: "last-title", value: .string("a\nb"))]),
            ]),
            KDLNode("true"),
            KDLNode("2fast"),
        ]
        let text = KDL.serialize(nodes, header: ["written by a test"])
        XCTAssertTrue(text.hasPrefix("// written by a test\nworkspace \"Clients \\\"A\\\"\" open=true {\n    sidebar width=248.5\n"))
        XCTAssertEqual(try KDL.parse(text), nodes)
    }
}

final class WorkspaceNamingTests: XCTestCase {
    func testALoneWorkspaceIsWorkspaceOne() {
        XCTAssertEqual(WorkspaceNaming.numbered([("Workspace 3", false)]), ["Workspace 1"])
        XCTAssertEqual(WorkspaceNaming.numbered([("bridge", false)]), ["Workspace 1"])
        XCTAssertEqual(WorkspaceNaming.numbered([("Clients", true)]), ["Clients"])
    }

    func testASecondWorkspaceKeepsTheFirstsNumber() {
        XCTAssertEqual(WorkspaceNaming.numbered([("Workspace 1", false), ("Workspace 2", false)]), ["Workspace 1", "Workspace 2"])
        XCTAssertEqual(WorkspaceNaming.numbered([("Workspace 3", false), ("Workspace 1", false)]), ["Workspace 3", "Workspace 1"])
    }

    func testANonNumberedNameTakesTheLowestFreeNumber() {
        // A project name from an older Bridge, or the user's name cleared.
        XCTAssertEqual(
            WorkspaceNaming.numbered([("bridge", false), ("Workspace 1", false), ("anchor", false)]),
            ["Workspace 2", "Workspace 1", "Workspace 3"]
        )
    }

    func testTheUsersNamesStayAndHoldTheirNumber() {
        XCTAssertEqual(
            WorkspaceNaming.numbered([("Workspace 1", true), ("Workspace 1", false), ("Clients", true)]),
            ["Workspace 1", "Workspace 2", "Clients"]
        )
    }

    func testRecognizesTheDefaultName() {
        XCTAssertTrue(WorkspaceNaming.isDefault("Workspace 3"))
        XCTAssertFalse(WorkspaceNaming.isDefault("Workspace"))
        XCTAssertFalse(WorkspaceNaming.isDefault("Clients"))
    }

    func testOlderStateCountsACustomNameAsTheUsers() throws {
        let state = try StateFile.decode("""
            version 1
            workspace "Workspace 2" id="aaaaaa"
            workspace "Clients" id="bbbbbb"
            workspace "bridge" id="cccccc" named=false
            """)
        XCTAssertEqual(state.workspaces.map(\.named), [false, true, false])
    }
}

final class StateFileTests: XCTestCase {
    func testRoundTrips() throws {
        let state = AppState(
            workspaces: [
                AppState.Workspace(
                    id: "k3m9qa", name: "Clients", named: true, isOpen: true, selectedIndex: 1, sidebarPinned: false, sidebarWidth: 260, panelWidth: 520,
                    frame: "100 100 1280 820 0 0 3840 2130",
                    tabs: [
                        AppState.Tab(id: "a", session: "bridge-a", customTitle: nil, lastTitle: "bridge", lastSubtitle: "sidebar"),
                        AppState.Tab(id: "b", session: "bridge-b", customTitle: "logs", customSubtitle: "tail -f", lastTitle: nil, lastSubtitle: nil),
                    ]
                ),
                AppState.Workspace(id: "p2q3r4", name: "Side project", isOpen: false),
            ]
        )
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("bridge-state-\(UUID().uuidString).kdl")
        defer { try? FileManager.default.removeItem(at: url) }
        StateFile.save(state, to: url)
        XCTAssertEqual(StateFile.load(from: url), state)
        StateFile.delete(at: url)
        XCTAssertNil(StateFile.load(from: url))
    }

    func testReadsTheDocumentedShape() throws {
        let state = try StateFile.decode("""
            version 1
            hibernated "2026-12-15T18:54:18Z"
            workspace "Clients" id="k3m9qa" open=false selected=1 {
                sidebar pinned=true width=248
                tab "abc234" session="bridge-abc234" title="logs" subtitle="api"
            }
            """)
        // `hibernated` is from before Bridge stopped writing it, and is passed over.
        XCTAssertEqual(state.workspaces.first?.isOpen, false)
        XCTAssertEqual(state.workspaces.first?.tabs, [AppState.Tab(id: "abc234", session: "bridge-abc234", customTitle: "logs", customSubtitle: "api")])
    }

    func testThePanelFitsItsPageUntilDragged() throws {
        let state = try StateFile.decode("""
            version 1
            workspace "Clients" id="k3m9qa" {
                sidebar pinned=true width=248
            }
            workspace "Side project" id="p2q3r4" {
                panel width=480
            }
            """)
        XCTAssertNil(state.workspaces[0].panelWidth)
        XCTAssertEqual(state.workspaces[1].panelWidth, 480)
        XCTAssertFalse(StateFile.encode(AppState(workspaces: [state.workspaces[0]])).contains("panel"))
    }

    func testKeepsTheLastWindowWhenNoWorkspaceIsLeft() throws {
        // `exit` in the last tab leaves no workspace to restore, but the next launch's window
        // still opens where the last one was.
        let state = AppState(lastWindow: AppState.Window(frame: "0 0 1728 1084 0 0 1728 1117", fullScreen: false))
        let decoded = try StateFile.decode(StateFile.encode(state))
        XCTAssertEqual(decoded, state)
        XCTAssertTrue(decoded.workspaces.isEmpty)
    }

    func testKeepsFullScreen() throws {
        var workspace = AppState.Workspace(id: "k3m9qa", name: "Clients")
        workspace.frame = "100 100 1280 820 0 0 3840 2130"
        workspace.fullScreen = true
        let state = AppState(
            workspaces: [workspace],
            lastWindow: AppState.Window(frame: "100 100 1280 820 0 0 3840 2130", fullScreen: true)
        )
        XCTAssertEqual(try StateFile.decode(StateFile.encode(state)), state)
        XCTAssertEqual(workspace.window, state.lastWindow)
    }

    func testANewWindowOpensWhereTheLastOneWasWhenNoOtherIsOpen() {
        let own = AppState.Window(frame: "100 100 1280 820 0 0 3840 2130", fullScreen: false)
        let last = AppState.Window(frame: "0 0 3840 2130 0 0 3840 2160", fullScreen: true)
        XCTAssertEqual(AppState.Window.opening(own: own, last: last, othersOpen: false), own)
        XCTAssertEqual(AppState.Window.opening(own: nil, last: last, othersOpen: false), last)
        XCTAssertNil(AppState.Window.opening(own: nil, last: last, othersOpen: true))
        XCTAssertNil(AppState.Window.opening(own: nil, last: nil, othersOpen: false))
    }

    func testSettingsReadTheFontLine() throws {
        XCTAssertEqual(try BridgeConfig.parse(BridgeConfig.template),
                       BridgeConfig(fontName: "JetBrainsMono-Regular", fontSize: 15, ligatures: true, calendar: false, interfaceScale: 1.2,
                                    paneDim: 0.5, editor: "code --goto"))
        let config = try BridgeConfig.parse("font \"SFMono-Regular\" size=13")
        XCTAssertEqual(config, BridgeConfig(fontName: "SFMono-Regular", fontSize: 13))
    }

    func testTheCalendarIsOffUntilTurnedOn() throws {
        XCTAssertFalse(try BridgeConfig.parse(BridgeConfig.template).calendarOn)
        XCTAssertNil(try BridgeConfig.parse("").calendar)
        XCTAssertEqual(try BridgeConfig.parse("calendar true").calendar, true)
        XCTAssertEqual(try BridgeConfig.parse("calendar").calendar, true)
        XCTAssertEqual(try BridgeConfig.parse("calendar #false").calendar, false)
        XCTAssertFalse(try BridgeConfig.parse("/-calendar true").calendarOn)
    }
}

final class ZoomLinkTests: XCTestCase {
    func testFindsTheJoinLinkTheZoomAddInWrites() {
        let link = "https://example.zoom.us/j/12345678901?pwd=AbCdEf.1&from=addon"
        XCTAssertEqual(ZoomLink.find(in: link), link)
        XCTAssertEqual(ZoomLink.find(in: "Join Zoom Meeting\n\(link)\n\nMeeting ID: 123"), link)
        XCTAssertEqual(ZoomLink.find(in: "<a href=\"\(link)\">Join</a>"), link)
    }

    func testIgnoresTextWithNoZoomLink() {
        XCTAssertNil(ZoomLink.find(in: nil))
        XCTAssertNil(ZoomLink.find(in: "office cafe"))
        XCTAssertNil(ZoomLink.find(in: "https://zoom.us.example.org/j/1"))
        XCTAssertNil(ZoomLink.find(in: "http://example.zoom.us/j/1"))
    }
}

final class JoinWindowTests: XCTestCase {
    private let nine = Date(timeIntervalSince1970: 1_800_000_000)

    private func meeting(_ id: String, zoom: String? = "https://example.zoom.us/j/1", status: String = "accepted", allDay: Bool = false) -> Meeting {
        Meeting(id: id, title: id, start: nine, end: nine.addingTimeInterval(3600), allDay: allDay, location: "", zoom: zoom, status: status, calendar: "Work")
    }

    func testOpensFiveMinutesBeforeTheStartAndClosesTenAfter() {
        let m = [meeting("a")]
        XCTAssertTrue(JoinWindow.open(m, at: nine.addingTimeInterval(-301)).isEmpty)
        XCTAssertEqual(JoinWindow.open(m, at: nine.addingTimeInterval(-300)).map(\.id), ["a"])
        XCTAssertEqual(JoinWindow.open(m, at: nine.addingTimeInterval(599)).map(\.id), ["a"])
        XCTAssertTrue(JoinWindow.open(m, at: nine.addingTimeInterval(600)).isEmpty)
    }

    @MainActor
    func testTheCalendarButtonGrowsWithTheInterface() {
        let before = TabCardView.textSize
        defer { TabCardView.textSize = before }
        let button = CalendarCornerButton(frame: .zero), hint = KeyHintPill("⌘J")
        button.countdown = .init(text: "in 3 min", late: false)
        func sizes(at size: CGFloat) -> [CGFloat] {
            TabCardView.textSize = size
            button.restyle()
            hint.restyle()
            return [button.idealWidth, CalendarCornerButton.height, hint.idealWidth, KeyHintPill.height]
        }
        let small = sizes(at: 13), large = sizes(at: 26)
        // Less than twice as wide: the system font sets large text tighter.
        for (a, b) in zip(small, large) { XCTAssertGreaterThan(b, a * 1.6) }
    }

    func testCountsDownToTheNearestMeeting() {
        let m = [meeting("a")]
        func at(_ seconds: TimeInterval) -> JoinWindow.Countdown? { JoinWindow.countdown(m, at: nine.addingTimeInterval(seconds)) }
        XCTAssertEqual(at(-300), .init(text: "in 5 min", late: false))
        XCTAssertEqual(at(-1), .init(text: "in 1 min", late: false))
        XCTAssertEqual(at(0), .init(text: "now", late: false))
        // Three minutes' grace before joining is late.
        XCTAssertEqual(at(179), .init(text: "2 min in", late: false))
        XCTAssertEqual(at(180), .init(text: "3 min in", late: true))
        var next = meeting("b")
        next.start = nine.addingTimeInterval(600)
        XCTAssertEqual(JoinWindow.countdown(m + [next], at: nine.addingTimeInterval(400))?.text, "in 4 min")
        XCTAssertNil(JoinWindow.countdown([], at: nine))
    }

    func testAMeetingHasStartedAtItsStart() {
        XCTAssertTrue(JoinWindow.started([meeting("a")], at: nine.addingTimeInterval(-1)).isEmpty)
        XCTAssertEqual(JoinWindow.started([meeting("a")], at: nine).map(\.id), ["a"])
    }

    func testSkipsMeetingsWithNoJoinButton() {
        let m = [meeting("noZoom", zoom: nil), meeting("declined", status: "declined"), meeting("allDay", allDay: true), meeting("tentative", status: "tentative")]
        XCTAssertEqual(JoinWindow.open(m, at: nine).map(\.id), ["tentative"])
    }

    func testSkipsCanceledMeetings() {
        var canceled = meeting("canceled")
        canceled.canceled = true
        XCTAssertEqual(JoinWindow.open([canceled, meeting("on")], at: nine).map(\.id), ["on"])
    }
}

final class CancellationTests: XCTestCase {
    func testExchangeTitlePrefixMarksAMeetingCanceled() {
        XCTAssertTrue(Cancellation.marked("Canceled: LCT Meeting"))
        XCTAssertTrue(Cancellation.marked("Cancelled: LCT Meeting"))
        XCTAssertTrue(Cancellation.marked("canceled:LCT Meeting"))
        XCTAssertFalse(Cancellation.marked("Discuss canceled: orders"))
        XCTAssertFalse(Cancellation.marked("LCT Meeting"))
    }

    func testTitleDropsThePrefix() {
        XCTAssertEqual(Cancellation.title("Canceled: LCT Meeting"), "LCT Meeting")
        XCTAssertEqual(Cancellation.title("LCT Meeting"), "LCT Meeting")
        XCTAssertEqual(Cancellation.title("Canceled:"), "Canceled:")
    }
}

@MainActor
final class TabStoreTests: XCTestCase {
    private func tab(_ id: String) -> TabSession {
        TabSession(id: id, sessionName: "bridge-\(id)", style: TerminalStyle(font: .monospacedSystemFont(ofSize: 12, weight: .regular)))
    }

    func testSelectionWrapsAndFollowsMoves() {
        let store = TabStore()
        let a = tab("a"), b = tab("b"), c = tab("c")
        store.insert(a)
        store.insert(b)
        store.insert(c)
        XCTAssertTrue(store.selected === c)
        store.selectNext()
        XCTAssertTrue(store.selected === a)
        store.selectPrevious()
        XCTAssertTrue(store.selected === c)
        store.move(from: 2, to: 0)
        XCTAssertEqual(store.tabs.map(\.id), ["c", "a", "b"])
        XCTAssertTrue(store.selected === c)
    }

    func testClosingTheSelectedTabSelectsItsNeighbor() {
        let store = TabStore()
        let a = tab("a"), b = tab("b"), c = tab("c")
        [a, b, c].forEach { store.insert($0, select: false) }
        store.select(1)
        store.remove(b)
        XCTAssertTrue(store.selected === c)
        store.remove(c)
        XCTAssertTrue(store.selected === a)
        store.remove(a)
        XCTAssertNil(store.selected)
    }

    func testATabInsertedBelowAnotherIsSelectedThere() {
        let store = TabStore()
        let a = tab("a"), b = tab("b"), c = tab("c")
        [a, b].forEach { store.insert($0) }
        store.insert(c, at: 1)
        XCTAssertEqual(store.tabs.map(\.id), ["a", "c", "b"])
        XCTAssertTrue(store.selected === c)
    }

    func testInsertingBeforeTheSelectionKeepsIt() {
        let store = TabStore()
        let a = tab("a"), b = tab("b"), c = tab("c")
        store.insert(a)
        store.insert(b)
        store.insert(c, at: 0, select: false)
        XCTAssertTrue(store.selected === b)
    }
}

final class EventTests: XCTestCase {
    func testFindsWholeLineAnnouncementsWithAJSONBody() {
        let output = """
            branch 'main' set up to track 'origin/main'.
            PUSHED=ok
            codes.bridgeai.anchor/commit.pushed {"sha":"d27c089","branch":"main"}
            codes.bridgeai.tack/session.ended
              codes.bridgeai.anchor/indented.line {}
            codes.bridgeai.anchor/cr.created {'subscriber': 'tack'}
            see codes.bridgeai.anchor/commit.pushed {"sha":"x"} in the docs
            """
        let found = EventParser.announcements(in: output)
        XCTAssertEqual(found.map(\.publisher), ["anchor", "tack"])
        XCTAssertEqual(found.map(\.name), ["commit.pushed", "session.ended"])
        XCTAssertEqual(found.map(\.body), [#"{"sha":"d27c089","branch":"main"}"#, "{}"])
    }

    func testReadsEventsFromToolResultsOnly() throws {
        let result: [String: Any] = [
            "type": "user", "sessionId": "s1", "cwd": "/repo", "gitBranch": "main",
            "timestamp": "2026-11-25T20:18:50.608Z",
            "message": ["content": [["type": "tool_result", "tool_use_id": "toolu_1",
                                     "content": "codes.bridgeai.anchor/cr.merged {\"uri\":\"u\"}"]]],
        ]
        let events = EventParser.events(fromLine: result, transcript: "/p/s1.jsonl")
        XCTAssertEqual(events.count, 1)
        XCTAssertEqual(events.first?.id, "toolu_1#0")
        XCTAssertEqual(events.first?.key, "codes.bridgeai.anchor/cr.merged")
        XCTAssertEqual(events.first?.sessionID, "s1")
        XCTAssertEqual(events.first?.branch, "main")
        XCTAssertEqual(events.first?.time, EventParser.date("2026-11-25T20:18:50.608Z"))

        var typed = result
        typed["type"] = "assistant"
        XCTAssertTrue(EventParser.events(fromLine: typed, transcript: "/p/s1.jsonl").isEmpty)
    }

    func testReadsAHooksReplyAndSkipsSilentOnes() {
        let reply: [String: Any] = [
            "type": "attachment", "sessionId": "s1",
            "attachment": [
                "type": "hook_success", "hookName": "PostToolUse:Bash", "toolUseID": "toolu_1",
                "command": "bash \"${CLAUDE_PLUGIN_ROOT}/hooks/react.sh\"", "exitCode": 0, "durationMs": 84,
                "content": #"{"hookSpecificOutput":{"hookEventName":"PostToolUse","additionalContext":"mate: pushed."}}"#,
            ],
        ]
        let parsed = EventParser.response(fromLine: reply)
        XCTAssertEqual(parsed?.toolUseID, "toolu_1")
        XCTAssertEqual(parsed?.response.output, "mate: pushed.")
        XCTAssertEqual(parsed?.response.durationMs, 84)

        var silent = reply
        silent["attachment"] = ["type": "hook_success", "hookName": "PostToolUse:Bash", "toolUseID": "toolu_1", "content": ""]
        XCTAssertNil(EventParser.response(fromLine: silent))
        var repeated = reply
        repeated["attachment"] = ["type": "hook_additional_context", "hookName": "PostToolUse:Bash", "toolUseID": "toolu_1", "content": ["mate: pushed."]]
        XCTAssertNil(EventParser.response(fromLine: repeated))
    }

    func testListsTheLastDaysEventsHoweverRecentTheTranscript() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("bridge-events-\(UUID().uuidString)")
        let folder = root.appendingPathComponent("project")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let lines = [("old", 25.0), ("recent", 23.0), ("new", 0.1)].map { id, hours in
            let time = ISO8601DateFormatter().string(from: Date().addingTimeInterval(-hours * 3600))
            return #"{"type":"user","sessionId":"s1","timestamp":"\#(time)","message":{"content":[{"type":"tool_result","tool_use_id":"\#(id)","content":"codes.bridgeai.anchor/commit.pushed"}]}}"#
        }
        // Just written, so its modification time says nothing about the old event in it.
        try (lines.joined(separator: "\n") + "\n").write(to: folder.appendingPathComponent("s1.jsonl"), atomically: true, encoding: .utf8)
        let log = EventLog(root: root)
        let listed = expectation(description: "listed")
        let token = log.observe { events in
            guard !events.isEmpty else { return }
            XCTAssertEqual(events.map(\.toolUseID), ["new", "recent"])
            listed.fulfill()
        }
        listed.assertForOverFulfill = false
        wait(for: [listed], timeout: 5)
        log.remove(token)
    }

    func testFindsTheLinesWorthParsing() {
        let text = """
            {"type":"assistant","x":1}
            {"type":"user","c":"codes.bridgeai.anchor/a.b {}"}
            {"type":"attachment","attachment":{"type":"hook_success"}}
            {"type":"system"}
            """
        let data = Data(text.utf8)
        let lines = EventLog.interestingLines(in: data).map { String(decoding: data[$0], as: UTF8.self) }
        XCTAssertEqual(lines.count, 2)
        XCTAssertTrue(lines[0].contains("codes.bridgeai"))
        XCTAssertTrue(lines[1].contains("hook_success"))
    }

    func testSettingsHasAShortcutAndCommandPeriodIsLeftToTheTerminal() {
        // Events fold into the session page (⌘I), so ⌘. is Bridge's no longer.
        XCTAssertNil(Shortcuts.action(keyCode: 47, modifiers: [.command]))
        XCTAssertEqual(Shortcuts.action(keyCode: Shortcuts.comma, modifiers: [.command]), .toggleSettings)
        XCTAssertNil(Shortcuts.action(keyCode: 14, modifiers: [.command]))
    }

    func testSidebarToggleIsCommandSlash() {
        XCTAssertEqual(Shortcuts.action(keyCode: Shortcuts.slash, modifiers: [.command]), .toggleSidebar)
        XCTAssertNil(Shortcuts.action(keyCode: 1, modifiers: [.command]))
    }
}

final class TerminalStyleTests: XCTestCase {
    func testResizingStaysBetweenEightAndForty() {
        let style = TerminalStyle(font: NSFont.monospacedSystemFont(ofSize: 15, weight: .regular))
        XCTAssertEqual(style.resized(by: 2).font.pointSize, 17)
        XCTAssertEqual(style.resized(by: -20).font.pointSize, 8)
        XCTAssertEqual(style.resized(by: 40).font.pointSize, 40)
    }
}

final class RigLoadTests: XCTestCase {
    func testASessionRigDidNotLaunchHasNoLoad() {
        XCTAssertNil(RigLoad.from(environment: ["RIG_TOOL": "claude"]))
    }

    func testLabelReadsLikeRigsBanner() {
        let load = RigLoad.from(environment: [
            "RIG_TOOL": "claude",
            "RIG_CURRENT": "web spec",
            "RIG_PICKS": #"{"added":["x@m"],"removed":["a@m"],"loaded":[{"plugin":"beacon@cp"}]}"#,
            "RIG_LIVE": "beacon@cp",
            "RIG_SWITCHED": "",
        ])
        XCTAssertEqual(load?.label, "base + web + spec + x@m - a@m")
        XCTAssertEqual(load?.pins, ["beacon@cp"])
        XCTAssertEqual(load?.live, ["beacon@cp"])
        XCTAssertEqual(load?.tool, "claude")
        XCTAssertEqual(load?.switched, false)
    }

    func testBaseAloneIsJustBase() {
        XCTAssertEqual(RigLoad.from(environment: ["RIG_CURRENT": "base", "RIG_PICKS": "{}"])?.label, "base")
    }
}

@MainActor
final class ContextMenuTests: XCTestCase {
    private var event: NSEvent {
        NSEvent.mouseEvent(with: .rightMouseDown, location: .zero, modifierFlags: [], timestamp: 0, windowNumber: 0,
                           context: nil, eventNumber: 0, clickCount: 1, pressure: 1)!
    }

    private func choose(_ title: String, in menu: NSMenu) {
        menu.performActionForItem(at: menu.items.firstIndex { $0.title == title }!)
    }

    private func candidate(folder: String?) -> TabSearchCandidate {
        TabSearchCandidate(workspaceID: "w", workspace: "Workspace 1", hibernated: folder == nil, index: 0, title: "bridge",
                           subtitle: "", folder: folder, beacon: [], lead: "", color: nil, sessionIDs: [])
    }

    private func search(_ candidates: [TabSearchCandidate], query: String = "", commands: [MenuCommand] = []) -> TabSearchView {
        let view = TabSearchView(frame: NSRect(x: 0, y: 0, width: 560, height: 400))
        view.present(candidates: candidates, events: [], commands: commands, zoxide: nil)
        view.field.stringValue = query
        if !query.isEmpty { view.controlTextDidChange(Notification(name: NSControl.textDidChangeNotification)) }
        return view
    }

    func testATabsMenuFindsItsTabAfterTheTabsMove() throws {
        let sidebar = SidebarView(frame: NSRect(x: 0, y: 0, width: 220, height: 400))
        var chosen: [String] = []
        sidebar.onDuplicate = { chosen.append("duplicate \($0)") }
        sidebar.onClose = { chosen.append("close \($0)") }
        sidebar.update(models: [("a", CardModel()), ("b", CardModel())])
        let menu = try XCTUnwrap(sidebar.card(at: 1)?.menu(for: event))
        XCTAssertEqual(menu.items.map(\.title), ["Duplicate", "Close"])
        choose("Duplicate", in: menu)
        sidebar.update(models: [("b", CardModel())])
        choose("Close", in: menu)
        sidebar.update(models: [])
        choose("Close", in: menu)
        XCTAssertEqual(chosen, ["duplicate 1", "close 0"])
    }

    func testATabResultsMenuGoesToItOrOpensANewTab() throws {
        for (title, opening) in [("Go to Existing Tab", SearchOpening.go), ("New Tab", .newTab)] {
            let view = search([candidate(folder: "/src/bridge")])
            var chosen: (SearchHit, SearchOpening)?
            view.onChoose = { chosen = ($0, $1) }
            let menu = try XCTUnwrap(view.row(at: 0)?.menu(for: event))
            XCTAssertEqual(menu.items.map(\.title), ["Go to Existing Tab", "New Tab"])
            // The results moving on under the menu doesn't change what it acts on.
            view.updateCandidates([])
            choose(title, in: menu)
            XCTAssertEqual(chosen?.0.directory, "/src/bridge")
            XCTAssertEqual(chosen?.1, opening)
        }
    }

    func testAClosedWorkspacesTabOffersNoNewTab() throws {
        let menu = try XCTUnwrap(search([candidate(folder: nil)]).row(at: 0)?.menu(for: event))
        XCTAssertEqual(menu.items.map(\.isEnabled), [true, false])
    }

    func testOnlyTabsHaveAMenuInSearch() {
        let split = MenuCommand(title: "Split Right", menu: "Tab", shortcut: "⌘D") {}
        let view = search([], query: "split", commands: [split])
        XCTAssertEqual(view.results, [.command(split)])
        XCTAssertNil(view.row(at: 0)?.menu(for: event))
    }
}

final class TabSearchTests: XCTestCase {
    private func tab(_ title: String, task: String = "", project: String? = nil, sessions: Set<String> = [], index: Int = 0) -> TabSearchCandidate {
        TabSearchCandidate(
            workspaceID: "w", workspace: "Workspace 1", hibernated: false, index: index,
            title: title, subtitle: task, folder: nil, beacon: project.map { [$0, task] } ?? [],
            lead: "", color: nil, sessionIDs: sessions
        )
    }

    private func event(_ key: String, session: String, body: String = "{}", age: TimeInterval = 0) -> BridgeEvent {
        BridgeEvent(
            id: UUID().uuidString, key: key, publisher: "anchor", name: "review.requested", body: body,
            time: Date().addingTimeInterval(-age), sessionID: session, transcript: "", toolUseID: "",
            cwd: nil, branch: nil, subagent: false
        )
    }

    func testEmptyQueryListsEveryTabInOrder() {
        let tabs = [tab("a", index: 0), tab("b", index: 1)]
        XCTAssertEqual(TabSearch.rank("  ", candidates: tabs, events: []).map(\.candidate.title), ["a", "b"])
    }

    func testBeaconMatchesComeBeforeEventMatches() {
        let viaEvent = tab("docs", sessions: ["s1"], index: 0)
        let viaBeacon = tab("bridge", task: "review flow", project: "bridge", index: 1)
        let events = [event("codes.bridgeai.anchor/review.requested", session: "s1")]
        let results = TabSearch.rank("review", candidates: [viaEvent, viaBeacon], events: events)
        XCTAssertEqual(results.map(\.candidate.title), ["bridge", "docs"])
        XCTAssertNil(results[0].event)
        XCTAssertEqual(results[1].event?.sessionID, "s1")
    }

    func testEveryWordMustMatchAndTheNewestEventIsShown() {
        let t = tab("docs", sessions: ["s1"])
        let events = [
            event("codes.bridgeai.anchor/review.requested", session: "s1", body: #"{"pr":12}"#, age: 600),
            event("codes.bridgeai.anchor/review.requested", session: "s1", body: #"{"pr":12}"#, age: 60),
            event("codes.bridgeai.anchor/review.requested", session: "s2", body: #"{"pr":12}"#, age: 0),
        ]
        let results = TabSearch.rank("review 12", candidates: [t], events: events)
        XCTAssertEqual(results.count, 1)
        XCTAssertEqual(results[0].event?.time, events[1].time)
        XCTAssertTrue(TabSearch.rank("review 99", candidates: [t], events: events).isEmpty)
    }
    func testPanelPagesFollowTheTabsOnceSomethingIsTyped() {
        let tabs = [tab("calendar sync", index: 0), tab("bridge", index: 1)]
        XCTAssertEqual(TabSearch.search("", candidates: tabs, events: []).count, 2)
        let hits = TabSearch.search("cal", candidates: tabs, events: [])
        guard case .tab(let first) = hits.first else { return XCTFail("a tab should lead") }
        XCTAssertEqual(first.candidate.title, "calendar sync")
        XCTAssertEqual(hits.last, .page(.calendar))
        XCTAssertEqual(hits.count, 2)
    }

    func testPanelPagesMatchTheirTermsByEveryWord() {
        XCTAssertEqual(TabSearch.pages("set"), [.settings])
        XCTAssertEqual(TabSearch.pages("events"), [.session])
        XCTAssertEqual(TabSearch.pages("meetings"), [.calendar])
        XCTAssertEqual(TabSearch.pages("session font"), [])
    }
    private func folderTab(_ title: String, folder: String) -> TabSearchCandidate {
        TabSearchCandidate(
            workspaceID: "w", workspace: "Workspace 1", hibernated: false, index: 0,
            title: title, subtitle: "", folder: folder, beacon: [], lead: "", color: nil, sessionIDs: []
        )
    }

    func testDirectoriesFollowTabsLessTheListedTabsFolders() {
        let tabs = [folderTab("gitlab", folder: "/src/pwsh-gitlab")]
        let hits = TabSearch.search("gitlab", candidates: tabs, events: [], directories: ["/src/pwsh-gitlab/", "/src/gitlab-ci"])
        XCTAssertEqual(hits.count, 2)
        guard case .tab = hits[0] else { return XCTFail("the tab should lead") }
        XCTAssertEqual(hits[1], .directory("/src/gitlab-ci"))
        XCTAssertEqual(hits[0].directory, "/src/pwsh-gitlab")
    }

    func testDirectoriesAreCappedAndLeftOutOfAnEmptyQuery() {
        let directories = (0..<30).map { "/src/repo\($0)" }
        XCTAssertEqual(TabSearch.search("repo", candidates: [], events: [], directories: directories).count, TabSearch.maxDirectories)
        XCTAssertTrue(TabSearch.search("", candidates: [], events: [], directories: directories).isEmpty)
    }

    func testMenuItemsComeLastAndMatchTheirMenu() {
        let split = MenuCommand(title: "Split Right", menu: "Tab", shortcut: "⌘D") {}
        let quit = MenuCommand(title: "Quit Bridge", menu: "Bridge", shortcut: "⌘Q") {}
        let hits = TabSearch.search("tab split", candidates: [], events: [], directories: [], commands: [split, quit])
        XCTAssertEqual(hits, [.command(split)])
        XCTAssertNil(hits[0].directory)
        let calendar = TabSearch.search("cal", candidates: [], events: [], directories: ["/src/local"], commands: [MenuCommand(title: "Calendar", menu: "View", shortcut: "⌘J") {}])
        XCTAssertEqual(calendar.count, 3)
        XCTAssertEqual(calendar[0], .directory("/src/local"))
        guard case .command = calendar[1] else { return XCTFail("the menu item should follow the directories") }
        XCTAssertEqual(calendar[2], .page(.calendar))
    }

    func testCommandsAloneListEveryItemUntilSomethingIsTyped() {
        let split = MenuCommand(title: "Split Right", menu: "Tab", shortcut: "⌘D") {}
        let quit = MenuCommand(title: "Quit Bridge", menu: "Bridge", shortcut: "⌘Q") {}
        XCTAssertEqual(TabSearch.commands("", commands: [split, quit]), [.command(split), .command(quit)])
        XCTAssertEqual(TabSearch.commands("quit", commands: [split, quit]), [.command(quit)])
    }

    func testPagesComeLastAndArePinnedPastAFullListOfDirectories() {
        let directories = (0..<30).map { "/src/asset\($0)" }
        let hits = TabSearch.search("set", candidates: [], events: [], directories: directories)
        XCTAssertEqual(hits.count, TabSearch.maxDirectories + 1)
        XCTAssertEqual(hits.last, .page(.settings))
        XCTAssertTrue(hits.last!.isPinned)
        XCTAssertFalse(hits[0].isPinned)
        XCTAssertEqual(TabSearch.search("cal", candidates: [], events: [], directories: directories).last, .page(.calendar))
    }

    @MainActor
    func testMenuShortcutsReadAsTheMenuDrawsThem() {
        XCTAssertEqual(MenuCommands.shortcut(key: "d", modifiers: [.command, .shift]), "⇧⌘D")
        XCTAssertEqual(MenuCommands.shortcut(key: "f", modifiers: [.command, .control]), "⌃⌘F")
        XCTAssertEqual(MenuCommands.shortcut(key: String(Character(UnicodeScalar(NSUpArrowFunctionKey)!)), modifiers: [.command]), "⌘↑")
        XCTAssertEqual(MenuCommands.shortcut(key: "", modifiers: [.command]), "")
        XCTAssertEqual(MenuCommands.shortcut(key: String(Character(UnicodeScalar(NSF2FunctionKey)!)), modifiers: [.shift]), "⇧F2")
        XCTAssertEqual(MenuCommands.title("Close Tab…"), "Close Tab")
    }

    func testZoxideOutputKeepsOnlyPaths() {
        XCTAssertEqual(Zoxide.parse("/a/b\n  /c d\nzoxide: error\n\n"), ["/a/b", "/c d"])
    }
}

final class TerminalViewTests: XCTestCase {
    @MainActor
    func testADragInTheTerminalNeverMovesTheWindow() {
        XCTAssertFalse(BridgeTerminalView(frame: .zero).mouseDownCanMoveWindow)
    }
}

final class FileDropTests: XCTestCase {
    func testAPathIsEscapedForTheShell() {
        XCTAssertEqual(ShellPath.escape("/Users/me/a-b_c.txt"), "/Users/me/a-b_c.txt")
        XCTAssertEqual(ShellPath.escape("/tmp/My File (1).png"), #"/tmp/My\ File\ \(1\).png"#)
        XCTAssertEqual(ShellPath.escape("/tmp/it's $HOME & co"), #"/tmp/it\'s\ \$HOME\ \&\ co"#)
        XCTAssertEqual(ShellPath.escape("/tmp/é\u{202F}日本.txt"), "/tmp/é\u{202F}日本.txt")
        XCTAssertEqual(ShellPath.escape("/tmp/a\nrm 'b'\u{1B}"), #"$'/tmp/a\012rm \'b\'\033'"#)
    }

    func testTheShellReadsAnEscapedPathAsOneWord() throws {
        for path in ["/tmp/My File (1).png", "/tmp/it's $(here) `a` \"b\" \\ ~!#*?[x]{y};<z>|&^=", "/tmp/a\nb\tc\u{1B}[201~'d\\", "/tmp/é\u{202F}日本"] {
            for shell in ["/bin/zsh", "/bin/bash"] {
                let process = Process(), pipe = Pipe()
                process.executableURL = URL(fileURLWithPath: shell)
                process.arguments = ["-c", "printf '%s|' \(ShellPath.escape(path))"]
                process.standardOutput = pipe
                try process.run()
                let output = String(decoding: pipe.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
                process.waitUntilExit()
                XCTAssertEqual(output, path + "|", shell)
            }
        }
    }

    func testFilesAndFoldersAreReadOffTheDrag() {
        let pasteboard = NSPasteboard(name: NSPasteboard.Name("bridge-test-\(UUID().uuidString)"))
        defer { pasteboard.releaseGlobally() }
        pasteboard.clearContents()
        pasteboard.writeObjects([URL(fileURLWithPath: "/tmp/a b.txt") as NSURL, URL(fileURLWithPath: "/usr/local", isDirectory: true) as NSURL])
        XCTAssertEqual(FileDrop.paths(on: pasteboard), ["/tmp/a b.txt", "/usr/local"])
        XCTAssertEqual(FileDrop.text(for: FileDrop.paths(on: pasteboard)), #"/tmp/a\ b.txt /usr/local "#)
        pasteboard.clearContents()
        pasteboard.writeObjects([NSURL(string: "https://example.com/a")!, "text" as NSString])
        XCTAssertEqual(FileDrop.paths(on: pasteboard), [])
    }

    func testAnEscapedPathIsReadOffARowBetweenItsDividers() {
        let row = #"ls a\b │/tmp/My\ File.png x│/c d"#.map(String.init)
        let words = ShellPath.words(in: row)
        XCTAssertEqual(words.map(\.path), ["ab", "/tmp/My File.png"])
        XCTAssertEqual(words[1].raw, #"/tmp/My\ File.png"#)
        XCTAssertEqual(words[1].columns, 8..<25)
        // A wide character takes two columns, the second empty.
        XCTAssertEqual(ShellPath.words(in: ["日", "", "\\", " ", "本", ""]), [.init(columns: 0..<6, raw: #"日\ 本"#, path: "日 本")])
        // A path cut off at the pane's edge ends at the divider.
        XCTAssertEqual(ShellPath.words(in: #"/a\│b"#.map(String.init)).map(\.path), ["/a"])
    }

    /// Two panes side by side in zellij's first tab, one across its second.
    private func pane(at column: Int, _ row: Int, client: Int?, floating: Bool = false, fullscreen: Bool = false) -> Int? {
        func pane(_ id: Int, tab: Int, x: Int, columns: Int, focused: Bool, floats: Bool = false) -> String {
            """
            {"id": \(id), "is_plugin": false, "is_suppressed": false, "is_focused": \(focused), "is_floating": \(floats),
             "is_fullscreen": \(fullscreen && focused), "pane_x": \(x), "pane_y": 0, "pane_columns": \(columns), "pane_rows": 20, "tab_id": \(tab)}
            """
        }
        let bar = #"{"id": 1, "is_plugin": true, "is_suppressed": false, "is_focused": false, "pane_x": 0, "pane_y": 0, "pane_columns": 80, "pane_rows": 20, "tab_id": 0}"#
        let panes = [bar, pane(5, tab: 1, x: 0, columns: 80, focused: true), pane(1, tab: 0, x: 0, columns: 40, focused: !floating),
                     pane(2, tab: 0, x: 40, columns: 40, focused: false), pane(3, tab: 0, x: 30, columns: 20, focused: floating, floats: true)]
        return Zellij.dropTarget(json: "[\(panes.joined(separator: ","))]", column: column, row: row, preferring: client)?.pane
    }

    func testADropGoesToThePaneUnderThePointer() {
        XCTAssertEqual(pane(at: 10, 3, client: 1), 1)
        XCTAssertEqual(pane(at: 60, 3, client: 1), 2)
        XCTAssertEqual(pane(at: 60, 3, client: 5), 5)
        // Off every pane, the focused one takes it.
        XCTAssertEqual(pane(at: 60, 30, client: 1), 1)
        // A floating pane covers the others only while it shows.
        XCTAssertEqual(pane(at: 35, 3, client: 1), 1)
        XCTAssertEqual(pane(at: 35, 3, client: 3, floating: true), 3)
        XCTAssertEqual(pane(at: 60, 3, client: 3, floating: true), 2)
        XCTAssertEqual(pane(at: 60, 3, client: 1, fullscreen: true), 1)
        XCTAssertNil(Zellij.dropTarget(json: "", column: 0, row: 0, preferring: nil))
    }

    func testPanesInReachAreTheFocusedOnesNeighbors() {
        func pane(_ id: Int, tab: Int = 0, focused: Bool = false, floats: Bool = false, plugin: Bool = false, suppressed: Bool = false) -> String {
            """
            {"id": \(id), "is_plugin": \(plugin), "is_suppressed": \(suppressed), "is_focused": \(focused), "is_floating": \(floats), "tab_id": \(tab)}
            """
        }
        func reach(_ panes: [String], client: Int? = nil) -> Int {
            Zellij.panesInReach(json: "[\(panes.joined(separator: ","))]", preferring: client)
        }
        // zellij's bars and a pane its scrollback's editor stands in for don't count.
        XCTAssertEqual(reach([pane(0, focused: true), pane(1, plugin: true), pane(2, suppressed: true)]), 1)
        XCTAssertEqual(reach([pane(0, focused: true), pane(1)]), 2)
        // Each zellij tab has a focused pane, so the client's says which tab is showing.
        let tabs = [pane(0, focused: true), pane(1), pane(2, tab: 1, focused: true)]
        XCTAssertEqual(reach(tabs, client: 0), 2)
        XCTAssertEqual(reach(tabs, client: 2), 1)
        // A floating pane over a split, then the split with the floating pane put away.
        XCTAssertEqual(reach([pane(0), pane(1), pane(2, focused: true, floats: true)]), 1)
        XCTAssertEqual(reach([pane(0, focused: true), pane(1), pane(2, floats: true)]), 2)
        XCTAssertEqual(Zellij.panesInReach(json: "", preferring: nil), 0)
    }

    func testAPaneWithoutTheFocusIsClickedInsideItsDivider() {
        let json = """
            [{"id": 0, "is_plugin": false, "is_focused": true, "pane_x": 0, "pane_y": 0, "pane_columns": 41, "pane_rows": 20,
              "pane_content_x": 0, "pane_content_y": 0, "pane_content_columns": 40, "pane_content_rows": 20},
             {"id": 1, "is_plugin": false, "is_focused": true, "pane_x": 41, "pane_y": 0, "pane_columns": 39, "pane_rows": 20,
              "pane_content_x": 41, "pane_content_y": 0, "pane_content_columns": 39, "pane_content_rows": 20}]
            """
        let target = Zellij.dropTarget(json: json, column: 40, row: 4, preferring: 1)
        XCTAssertEqual(target, .init(pane: 0, isFocused: false, column: 39, row: 4))
        XCTAssertEqual(target?.click, "\u{1b}[<0;40;5M\u{1b}[<0;40;5m")
        XCTAssertEqual(Zellij.dropTarget(json: json, column: 50, row: 4, preferring: 1)?.isFocused, true)
    }

    func testThePathIsPastedIntoItsPane() {
        XCTAssertEqual(Zellij.pasteArguments("/a ", session: "s", pane: 2), ["--session", "s", "action", "paste", "--pane-id", "terminal_2", "--", "/a "])
        XCTAssertEqual(Zellij.pasteArguments("/a ", session: "s", pane: nil), ["--session", "s", "action", "paste", "--", "/a "])
    }
}

final class PathLinkTests: XCTestCase {
    private var root = ""

    override func setUpWithError() throws {
        root = FileManager.default.temporaryDirectory.appendingPathComponent("links-\(UUID().uuidString)").path
        for folder in [".git", "docs", "src/deep"] {
            try FileManager.default.createDirectory(atPath: "\(root)/\(folder)", withIntermediateDirectories: true)
        }
        for file in ["docs/a.md", "src/b.swift", "src/deep/c.swift"] {
            try Data().write(to: URL(fileURLWithPath: "\(root)/\(file)"))
        }
    }

    override func tearDown() { try? FileManager.default.removeItem(atPath: root) }

    private func resolve(_ link: String, in folder: String = "") -> String? {
        PathLink.resolve(link, from: root + folder).map { $0.location.replacingOccurrences(of: root, with: "") }
    }

    func testAPathIsFoundFromThePanesFolderAndItsRepositorysRoot() {
        XCTAssertEqual(resolve("docs/a.md"), "/docs/a.md")
        XCTAssertEqual(resolve("deep/c.swift", in: "/src"), "/src/deep/c.swift")
        XCTAssertEqual(resolve("docs/a.md", in: "/src/deep"), "/docs/a.md")
        XCTAssertEqual(resolve("../b.swift", in: "/src/deep"), "/src/b.swift")
        XCTAssertEqual(resolve("\(root)/docs/a.md", in: "/src"), "/docs/a.md")
        XCTAssertNil(PathLink.resolve("docs/a.md", from: nil))
    }

    func testOutsideARepositoryOnlyThePanesFolderCounts() throws {
        try FileManager.default.removeItem(atPath: root + "/.git")
        XCTAssertNil(resolve("docs/a.md", in: "/src"))
        XCTAssertEqual(resolve("docs/a.md"), "/docs/a.md")
    }

    func testTheLineAndColumnAreKept() {
        XCTAssertEqual(resolve("src/b.swift:12"), "/src/b.swift:12")
        XCTAssertEqual(resolve("src/b.swift:12:4"), "/src/b.swift:12:4")
    }

    func testWordsAfterThePathComeOff() {
        XCTAssertEqual(resolve("src/b.swift and docs/a.md"), "/src/b.swift")
        XCTAssertEqual(resolve("docs/a.md."), "/docs/a.md")
    }

    func testASlashCommandNamesNothing() {
        for command in ["/commit", "/anchor:commit", "/docs", "/docs the folder", "/"] {
            XCTAssertNil(resolve(command), command)
        }
    }

    func testAPathShortenedFromTheLeftIsFound() {
        XCTAssertEqual(resolve("/docs/a.md"), "/docs/a.md")
    }

    func testTheEditorIsVSCodeUntilConfigNamesAnother() throws {
        XCTAssertEqual(try BridgeConfig.parse("").editorCommand, "code --goto")
        XCTAssertEqual(try BridgeConfig.parse("editor \"\"").editorCommand, "code --goto")
        XCTAssertEqual(try BridgeConfig.parse("editor \"zed\"").editorCommand, "zed")
    }

    @MainActor
    func testTheEditorsCommandGetsTheLocationAsOneArgument() throws {
        let file = root + "/it's $(here) a.txt"
        try Data().write(to: URL(fileURLWithPath: file))
        let out = root + "/out"
        Editor.command = "printf '%s|' --goto >'\(out)'; printf '%s' >>'\(out)'"
        defer { Editor.command = Editor.defaultCommand }
        Editor.open(PathLink(path: file, line: 3), environment: [:]) { XCTFail("the command ran") }
        let written = expectation(for: NSPredicate { _, _ in (try? String(contentsOfFile: out, encoding: .utf8)) == "--goto|\(file):3" }, evaluatedWith: nil)
        wait(for: [written], timeout: 5)
    }

    @MainActor
    func testAMissingEditorHandsTheFileBack() {
        Editor.command = "no-such-editor"
        defer { Editor.command = Editor.defaultCommand }
        let handedBack = expectation(description: "handed back")
        Editor.open(PathLink(path: root + "/docs/a.md"), environment: ["PATH": "/usr/bin:/bin"]) { handedBack.fulfill() }
        wait(for: [handedBack], timeout: 5)
    }

    func testURLsAreNotPaths() {
        for url in ["https://example.com/a", "mailto:a@b.c", "file:///tmp/a", "tel:5551234"] {
            XCTAssertFalse(PathLink.isPath(url), url)
        }
    }

    @MainActor
    func testThePointerShowsAHandOnlyOverAPathThatExists() {
        let terminal = BridgeTerminalView(frame: NSRect(x: 0, y: 0, width: 800, height: 600))
        terminal.paneDirectory = { [root] in root }
        XCTAssertFalse(terminal.pointerShowsHand(overLink: "/commit", isExplicit: false))
        XCTAssertEqual(terminal.linkUnderlineColor, .clear)
        XCTAssertTrue(terminal.pointerShowsHand(overLink: "docs/a.md", isExplicit: false))
        XCTAssertNil(terminal.linkUnderlineColor)
    }
}

final class ConfigEditTests: XCTestCase {
    func testReplacesTheLiveLineAndKeepsComments() {
        let text = "// mine\nfont \"Menlo-Regular\" size=13\ncalendar false\n"
        XCTAssertEqual(ConfigEdit.set("calendar", to: "calendar true", in: text), "// mine\nfont \"Menlo-Regular\" size=13\ncalendar true\n")
    }

    func testTheTemplateIsSortedWithoutComments() {
        let lines = BridgeConfig.template.split(separator: "\n").map(String.init)
        XCTAssertEqual(lines, ["calendar false", "editor \"code --goto\"", "font \"JetBrainsMono-Regular\" ligatures=true size=15", "inactive-panes dim=0.5", "interface scale=1.2"])
        XCTAssertEqual(lines, lines.sorted())
        let config = try? BridgeConfig.parse(BridgeConfig.template)
        XCTAssertEqual(config?.line(for: "font"), lines[2])
        XCTAssertEqual(config?.line(for: "inactive-panes"), lines[3])
        XCTAssertEqual(config.map { PaneDim($0) }, .standard)
    }

    func testUncommentsACommentedLine() {
        let text = "// Bridge settings.\n// font \"JetBrainsMono-Regular\" size=15\n// calendar true\n"
        let edited = ConfigEdit.set("calendar", to: "calendar true", in: text)
        XCTAssertEqual(edited, "// Bridge settings.\n// font \"JetBrainsMono-Regular\" size=15\ncalendar true\n")
        XCTAssertEqual(try BridgeConfig.parse(edited).calendar, true)
    }

    func testAddsInAlphabeticalOrderWhenAbsent() {
        XCTAssertEqual(ConfigEdit.set("interface", to: "interface scale=0.9", in: "calendar true\n"), "calendar true\ninterface scale=0.9\n")
        XCTAssertEqual(ConfigEdit.set("interface", to: "interface scale=0.9", in: ""), "interface scale=0.9\n")
        XCTAssertEqual(ConfigEdit.set("font", to: "font size=16", in: "calendar true\n\ninterface scale=1\n"),
                       "calendar true\n\nfont size=16\ninterface scale=1\n")
        XCTAssertEqual(ConfigEdit.set("calendar", to: "calendar true", in: "// mine\nfont size=16\n"), "// mine\ncalendar true\nfont size=16\n")
    }

    @MainActor
    func testTheSettingsPageKeepsDefaultsWritten() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("config-\(UUID().uuidString).kdl")
        defer { try? FileManager.default.removeItem(at: url) }
        _ = BridgeConfig.ensureFile(at: url)
        let store = SettingsStore(url: url)
        store.set("fontSize", to: 16)
        store.set("fontSize", to: 15)
        store.set("ligatures", to: false)
        store.set("ligatures", to: true)
        store.set("interfaceScale", to: 1.5)
        store.set("interfaceScale", to: 1.2)
        store.set("paneDim", to: 9)
        XCTAssertEqual(store.config.paneDim, 0.8)
        store.set("paneDim", to: 0.5)
        store.set("fontName", to: "PTMono-Regular")
        store.set("fontName", to: "")
        store.set("editor", to: "zed")
        XCTAssertEqual(store.config.editorCommand, "zed")
        store.set("editor", to: " ")
        XCTAssertEqual(try String(contentsOf: url, encoding: .utf8), BridgeConfig.template)
    }

    func testRemovesForTheDefaultAndDropsRepeats() {
        let text = "font size=12\ncalendar true\nfont \"Menlo-Regular\"\n"
        XCTAssertEqual(ConfigEdit.set("font", to: "font size=18", in: text), "font size=18\ncalendar true\n")
        XCTAssertEqual(ConfigEdit.set("font", to: nil, in: text), "calendar true\n")
    }

    func testIgnoresNestedNodesAndPrefixes() {
        let text = "fonts 1\ngroup {\n    calendar false\n}\n"
        XCTAssertEqual(ConfigEdit.set("calendar", to: "calendar true", in: text), "calendar true\n" + text)
    }

    func testConfigLines() {
        var config = BridgeConfig()
        XCTAssertNil(config.line(for: "font"))
        config.fontSize = 16
        XCTAssertEqual(config.line(for: "font"), "font size=16")
        config.fontName = "Menlo-Regular"
        XCTAssertEqual(config.line(for: "font"), "font \"Menlo-Regular\" size=16")
        config.ligatures = true
        XCTAssertEqual(config.line(for: "font"), "font \"Menlo-Regular\" ligatures=true size=16")
        config.interfaceScale = 0.9
        XCTAssertEqual(config.line(for: "interface"), "interface scale=0.9")
        XCTAssertEqual(try BridgeConfig.parse("interface scale=0.9").interfaceScale, 0.9)
    }

    func testInterfaceFollowsTheTerminalFont() {
        XCTAssertEqual(Interface.textSize(terminal: 15, scale: nil), 18)
        XCTAssertEqual(Interface.textSize(terminal: 16, scale: 0.9), 14)
        XCTAssertEqual(Interface.textSize(terminal: 18, scale: 0.9), 16)
        // Up to twice the terminal's font, so the default font reaches every stop to 200%.
        XCTAssertEqual(Interface.textSize(terminal: 15, scale: 2), 30)
        XCTAssertEqual(Interface.textSize(terminal: 15, scale: 1.5), 23)
        // Kept to what the sidebar's rows hold, and to a scale between 0.5 and 2.
        XCTAssertEqual(Interface.textSize(terminal: 40, scale: 1), Interface.maximumTextSize)
        XCTAssertEqual(Interface.textSize(terminal: 12, scale: 0.1), Interface.minimumTextSize)
        XCTAssertEqual(Interface.scale(nil), 1.2)
        XCTAssertEqual(Interface.scale(1.4), 1.4)
        XCTAssertEqual(Interface.scale(2.6), 2)
        XCTAssertEqual(Interface.scale(0.2), 0.5)
        XCTAssertEqual(Interface.scale(0.951), 0.95)
        XCTAssertEqual(Interface.percent(0.85), "85%")
    }
}

final class LigaturesTests: XCTestCase {
    /// The fonts Bridge bundles, registered from the checkout as the app registers them from
    /// its bundle.
    override class func setUp() {
        let fonts = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("fonts")
        let files = FileManager.default.enumerator(at: fonts, includingPropertiesForKeys: nil)?
            .compactMap { $0 as? URL }.filter { $0.pathExtension == "ttf" } ?? []
        for file in files { CTFontManagerRegisterFontsForURL(file as CFURL, .process, nil) }
    }

    func testFindsLigaturesByShaping() throws {
        XCTAssertTrue(Ligatures.supported(by: try XCTUnwrap(NSFont(name: "JetBrainsMono-Regular", size: 15))))
        XCTAssertTrue(Ligatures.supported(by: try XCTUnwrap(NSFont(name: "FiraCode-Regular", size: 15))))
        XCTAssertFalse(Ligatures.supported(by: try XCTUnwrap(NSFont(name: "Menlo-Regular", size: 15))))
    }

    func testOffKeepsSequencesApartInEveryFace() throws {
        let font = try XCTUnwrap(NSFont(name: "JetBrainsMono-Regular", size: 15))
        let apart = Ligatures.glyphs(font, "-") + Ligatures.glyphs(font, ">")
        XCTAssertNotEqual(Ligatures.glyphs(font, "->"), apart)
        let off = Ligatures.off(font)
        XCTAssertEqual(Ligatures.glyphs(off, "->"), apart)
        // SwiftTerm derives bold through NSFontManager; the settings come along.
        let bold = NSFontManager.shared.convert(off, toHaveTrait: .boldFontMask)
        XCTAssertEqual(bold.fontName, "JetBrainsMono-Bold")
        XCTAssertEqual(Ligatures.glyphs(bold, "->"), Ligatures.glyphs(bold, "-") + Ligatures.glyphs(bold, ">"))
        // Still a font that has them, so the settings page keeps its switch.
        XCTAssertTrue(Ligatures.supported(by: off))
    }

    func testConfigLine() throws {
        var config = try BridgeConfig.parse("font \"FiraCode-Regular\" ligatures=false")
        XCTAssertEqual(config.ligatures, false)
        XCTAssertEqual(config.line(for: "font"), "font \"FiraCode-Regular\" ligatures=false")
        config.fontName = nil
        XCTAssertEqual(config.line(for: "font"), "font ligatures=false")
        config.ligatures = nil
        XCTAssertNil(config.line(for: "font"))
    }
}

final class TerminalFontsTests: XCTestCase {
    func testCatalogNamesEachFamilyOnceWithItsReasons() {
        let families = TerminalFonts.catalog.map(\.family)
        XCTAssertEqual(Set(families).count, families.count)
        for entry in TerminalFonts.catalog {
            XCTAssertFalse(entry.why.isEmpty, entry.family)
            // One line on the settings page.
            XCTAssertLessThanOrEqual(entry.why.count, 50, entry.family)
            XCTAssertFalse(entry.maker.isEmpty, entry.family)
        }
        XCTAssertFalse(families.contains("Courier New"))
    }

    func testOffersOnlyWhatTheMacHasInCatalogOrder() {
        let have = ["Hack": "Hack-Regular", "PT Mono": "PTMono-Regular", "JetBrains Mono": "JetBrainsMono-Regular"]
        let offered = TerminalFonts.offered { have[$0] }
        XCTAssertEqual(offered.map(\.entry.family), ["JetBrains Mono", "PT Mono", "Hack"])
        XCTAssertEqual(offered.map(\.postScriptName), ["JetBrainsMono-Regular", "PTMono-Regular", "Hack-Regular"])
        XCTAssertEqual(offered.first?.entry.family, TerminalFonts.defaultFamily)
    }

    @MainActor
    func testPreviewIsAPNGOfAFontTheMacHas() throws {
        let url = try XCTUnwrap(FontPreview.dataURL(face: "Menlo-Regular", ligatures: true))
        XCTAssertTrue(url.hasPrefix("data:image/png;base64,"))
        let png = try XCTUnwrap(Data(base64Encoded: String(url.dropFirst("data:image/png;base64,".count))))
        let image = try XCTUnwrap(NSBitmapImageRep(data: png))
        XCTAssertEqual(image.pixelsWide, 600)
        XCTAssertNil(FontPreview.dataURL(face: "NoSuchFont-Regular", ligatures: true))
    }

    @MainActor
    func testOptionsMarkTheDefaultAndKeepAFontTheCatalogLacks() {
        let offered = TerminalFonts.offered { ["JetBrains Mono": "JetBrainsMono-Regular", "PT Mono": "PTMono-Regular"][$0] }
        let plain = SettingsStore.fontOptions(chosen: nil, offered: offered)
        // JetBrains Mono is the default, offered by the empty value.
        XCTAssertEqual(plain.map(\.value), ["", "PTMono-Regular"])
        XCTAssertEqual(plain.first?.tags?.first, "Default")
        XCTAssertEqual(plain.last?.maker, "ParaType, 2012")
        // A font config.kdl names outside the catalog stays choosable, and isn't listed twice.
        XCTAssertEqual(SettingsStore.fontOptions(chosen: "Monaco", offered: offered).map(\.value), ["", "PTMono-Regular", "Monaco"])
        XCTAssertEqual(SettingsStore.fontOptions(chosen: "PTMono-Regular", offered: offered).count, 2)
        XCTAssertEqual(SettingsStore.fontOptions(chosen: "JetBrainsMono-Regular", offered: offered).count, 2)
    }
}

final class ExposeLayoutTests: XCTestCase {
    private let metrics = ExposeLayout.Metrics(aspect: 2, caption: 0, header: 0, gap: 0, maxWidth: 1000, minWidth: 100)

    func testOneTabTakesTheWidestThumbnailThatFits() {
        let fit = ExposeLayout.fit(sections: [1], area: CGSize(width: 800, height: 300), metrics: metrics)
        XCTAssertEqual(fit, .init(columns: 1, width: 600))
    }

    func testFourTabsInAWideAreaSitInTwoRowsOfTwo() {
        // One row of four: 200 wide. Two rows of two: 400 wide, 200 tall each, fits 400.
        let fit = ExposeLayout.fit(sections: [4], area: CGSize(width: 800, height: 400), metrics: metrics)
        XCTAssertEqual(fit, .init(columns: 2, width: 400))
    }

    func testEachWorkspaceStartsARowOfItsOwn() {
        // Two workspaces of one tab: two rows even at two columns, so one column is as good.
        XCTAssertEqual(ExposeLayout.grid(sections: [1, 1], columns: 2), [[0], [1]])
        XCTAssertEqual(ExposeLayout.grid(sections: [3, 2], columns: 2), [[0, 1], [2], [3, 4]])
    }

    func testTooManyTabsKeepTheMinimumWidthAndScroll() {
        let fit = ExposeLayout.fit(sections: [40], area: CGSize(width: 500, height: 100), metrics: metrics)
        XCTAssertEqual(fit, .init(columns: 5, width: 100))
    }

    @MainActor
    private func tiles(in view: NSView) -> [ExposeTile] {
        view.subviews.flatMap { ($0 as? ExposeTile).map { [$0] } ?? tiles(in: $0) }
    }

    /// Exposé over `count` tabs of one workspace, the one at `current` selected.
    @MainActor
    private func expose(_ count: Int, current: Int, size: CGSize = CGSize(width: 1700, height: 1000), pointer: @escaping () -> NSPoint?) -> ExposeView {
        let view = ExposeView(frame: NSRect(origin: .zero, size: size))
        view.pointer = pointer
        let entries = (0..<count).map { index in
            ExposeEntry(candidate: TabSearchCandidate(
                workspaceID: "w", workspace: "w", hibernated: false, index: index, title: "t\(index)", subtitle: "",
                folder: nil, beacon: [], lead: "", color: nil, sessionIDs: []
            ), terminal: nil)
        }
        view.present(entries: entries, events: [], current: ("w", current), terminal: CGSize(width: 1400, height: 900))
        view.layoutSubtreeIfNeeded()
        return view
    }

    @MainActor
    func testPicturesFillLeftToRightThenDownAllOneSize() {
        let view = expose(5, current: 4) { nil }
        defer { view.stop() }
        let frames = tiles(in: view).map(\.frame)
        XCTAssertEqual(tiles(in: view).map(\.isHighlighted), [false, false, false, false, true])
        XCTAssertEqual(Set(frames.map(\.width)).count, 1)
        // Three in the first row, and the last two under the first two rather than centered.
        XCTAssertEqual(Set(frames[0...2].map(\.minY)).count, 1)
        XCTAssertLessThan(frames[0].minX, frames[1].minX)
        XCTAssertLessThan(frames[1].minX, frames[2].minX)
        XCTAssertGreaterThan(frames[3].minY, frames[0].maxY)
        XCTAssertEqual(frames[3].minX, frames[0].minX)
        XCTAssertEqual(frames[4].minX, frames[1].minX)
    }

    @MainActor
    func testOnlyCrossingOntoAnotherPictureTakesTheHighlight() {
        var pointer: NSPoint?
        let view = expose(3, current: 1) { pointer }
        defer { view.stop() }
        let all = tiles(in: view)
        let frames = all.map(\.frame)
        func over(_ index: Int, _ offset: CGFloat = 0) -> NSPoint {
            view.convert(NSPoint(x: all[index].bounds.midX + offset, y: all[index].bounds.midY), from: all[index])
        }
        func highlighted() -> Int? { all.firstIndex(where: \.isHighlighted) }

        // The pointer was over the first picture as Exposé opened: moving within it does nothing.
        pointer = over(0)
        view.needsLayout = true
        view.layoutSubtreeIfNeeded()
        pointer = over(0, 15)
        view.pointerMoved()
        XCTAssertEqual(highlighted(), 1)
        // Crossing onto another takes the highlight, and moves nothing.
        pointer = over(2)
        view.pointerMoved()
        XCTAssertEqual(highlighted(), 2)
        XCTAssertEqual(all.map(\.frame), frames)
        // The arrows take it from there, and the pointer still has to leave the picture it's on.
        view.debugKey("left")
        pointer = over(2, 15)
        view.pointerMoved()
        XCTAssertEqual(highlighted(), 1)
        // Off the pictures, the highlight stays; back onto the same one is a hover again.
        pointer = NSPoint(x: 1, y: 1)
        view.pointerMoved()
        XCTAssertEqual(highlighted(), 1)
        pointer = over(2)
        view.pointerMoved()
        XCTAssertEqual(highlighted(), 2)
    }

    @MainActor
    func testEventsThatArriveWhileOpenAreFilteredToo() {
        func entry(_ index: Int, task: String = "") -> ExposeEntry {
            ExposeEntry(candidate: TabSearchCandidate(
                workspaceID: "w", workspace: "w", hibernated: false, index: index, title: "t\(index)", subtitle: task,
                folder: nil, beacon: ["t\(index)", task], lead: "", color: nil, sessionIDs: ["s\(index)"]
            ), terminal: nil)
        }
        func event(session: String) -> BridgeEvent {
            BridgeEvent(
                id: session, key: "codes.bridgeai.anchor/review.requested", publisher: "anchor", name: "review.requested",
                body: "{}", time: Date(), sessionID: session, transcript: "", toolUseID: "", cwd: nil, branch: nil, subagent: false
            )
        }
        let view = ExposeView(frame: NSRect(x: 0, y: 0, width: 1700, height: 1900))
        view.present(entries: [entry(0), entry(1), entry(2, task: "review")], events: [], current: ("w", 1), terminal: CGSize(width: 1400, height: 900))
        func shown() -> [String] { tiles(in: view).filter { !$0.isHidden }.compactMap { $0.result?.candidate.title } }
        func highlighted() -> [String] { tiles(in: view).filter { !$0.isHidden && $0.isHighlighted }.compactMap { $0.result?.candidate.title } }

        // With nothing typed, an event leaves the pictures and the highlight alone.
        view.debugKey("right")
        view.updateEvents([event(session: "s1")])
        XCTAssertEqual(shown(), ["t0", "t1", "t2"])
        XCTAssertEqual(highlighted(), ["t2"])

        view.field.stringValue = "requested"
        view.controlTextDidChange(Notification(name: NSControl.textDidChangeNotification))
        XCTAssertEqual(shown(), ["t1"])
        // A tab that starts to match ahead of the highlighted one doesn't take its highlight.
        view.updateEvents([event(session: "s0"), event(session: "s1")])
        XCTAssertEqual(shown(), ["t0", "t1"])
        XCTAssertEqual(highlighted(), ["t1"])

        // Search lists t2 first, matched by its own text; it keeps its place after t0 and t1,
        // matched by their events, and takes the highlight.
        view.field.stringValue = "review"
        view.controlTextDidChange(Notification(name: NSControl.textDidChangeNotification))
        XCTAssertEqual(shown(), ["t0", "t1", "t2"])
        XCTAssertEqual(highlighted(), ["t2"])
        view.stop()
    }

    func testArrowsMoveAcrossTheGridAndWorkspaces() {
        let sections = [3, 2]
        // [[0, 1], [2], [3, 4]]
        XCTAssertEqual(ExposeLayout.move(1, .down, sections: sections, columns: 2), 2)
        XCTAssertEqual(ExposeLayout.move(2, .down, sections: sections, columns: 2), 3)
        XCTAssertEqual(ExposeLayout.move(4, .up, sections: sections, columns: 2), 2)
        XCTAssertEqual(ExposeLayout.move(2, .right, sections: sections, columns: 2), 3)
        XCTAssertEqual(ExposeLayout.move(0, .left, sections: sections, columns: 2), 0)
        XCTAssertEqual(ExposeLayout.move(4, .right, sections: sections, columns: 2), 4)
        XCTAssertEqual(ExposeLayout.move(0, .up, sections: sections, columns: 2), 0)
    }

    func testSectionsFollowTheWorkspaceAndSidebarOrder() {
        func result(_ workspace: String, _ index: Int) -> TabSearchResult {
            TabSearchResult(candidate: TabSearchCandidate(
                workspaceID: workspace, workspace: workspace, hibernated: false, index: index, title: "t", subtitle: "",
                folder: nil, beacon: [], lead: "", color: nil, sessionIDs: []
            ), event: nil)
        }
        let sections = ExposeLayout.sections([result("b", 0), result("a", 1), result("a", 0)], order: ["a", "b", "c"])
        XCTAssertEqual(sections.map { $0.map(\.candidate.workspaceID) }, [["a", "a"], ["b"]])
        XCTAssertEqual(sections[0].map(\.candidate.index), [0, 1])
    }
}
