# Bridge: Spec Coverage Status

Tracking status of the requirements declared in [`SPEC.md`](SPEC.md).
Maintained by `/sextant:spec-status`.

**Last audit:** 2026-12-16
**Spec version:** root SPEC.md (unversioned)
**App version:** 0.1.0 (unreleased)
**Coverage:** 118 Covered, 3 Partial, 6 Missing, 1 Contradicts
**Evidence pointers:** file

## Status by category

| Prefix | Count | Status | Notes |
|--------|------:|--------|-------|
| WORKSPACE-01..16 | 16 | All Covered | `AppDelegate.swift` (`openWindow`, `newWorkspaceEntry`, `confirmClose`, `close`, `reopen`, `workspacesChanged`, `applicationShouldHandleReopen`, `applicationDockMenu`), `WorkspaceWindowController.swift` (`name`, `renameWorkspace`, `setNameShown`, `init` restoring the frame), `main.swift` for WORKSPACE-11, `WorkspaceNaming.swift` and `nameWorkspaces` for WORKSPACE-14, `onLastTabExited` for WORKSPACE-15, `nothingToAsk` for WORKSPACE-16. Driven in Bridge Dev through the debug hook (2026-12-15): two workspaces, rename, close with hibernate, reopen, Dock reopen, discard, and a second launch handing off. WORKSPACE-04's name on a lone named workspace (`nameShown(for:)`) driven 2026-12-16: a rename shows it above the tabs, clearing it hides it |
| TAB-01..13 | 13 | All Covered | TAB-13 (2026-12-16): `BridgeTerminalView` in `TabSession.swift` keeps a drag in the terminal from moving the window; tested in `TerminalViewTests`, not driven, since the debug hook can't drag. `Zellij.swift` (`newTabID`, `sessionName`, `isOwnSession`, `split`, `paneTitle`), `TabSession.swift` (states, `processTerminated`), `WorkspaceWindowController.swift` (`newTab`, `confirmClose`, `rename`, `split`, `probePanes`), `SidebarView.swift` (drag and context menu); tests in `BridgeTests.swift` for ids, names, and titles |
| SIDEBAR-01..08 | 8 | All Covered | SIDEBAR-07's session button and SIDEBAR-08's Dev exception added 2026-12-16; SIDEBAR-06's New tab row replaced by SIDEBAR-07's new tab button, and SIDEBAR-04's peek by a jump overlay (`peek`, `jumpOverlay`, `ToastView.keyFirst`), 2026-12-16, both checked by eye in Bridge Dev. `SidebarView.swift`, `TabCardView.swift` (`TabCardView`, `HoverButton`, `RailView`), `WorkspaceWindowController.swift` (`layoutRoot`, `railHover`, `peek`, `setPinned`); checked by eye from debug-hook snapshots |
| SIDEBAR-09 | 1 | Partial | `HoverZone` in `TabCardView.swift`, `cornerHover` in `WorkspaceWindowController.swift`; not yet driven, since the debug hook can't move the pointer |
| SHORTCUT-01..11 | 11 | All Covered | ⌘W claimed as `.ignore` and Close Tab's key equivalent dropped (SHORTCUT-03); ⌘I (SHORTCUT-07); font size in `AppDelegate.adjustFont` with `TerminalStyle.resized`, and the tabs and panel with it through `applyTextSizes` (SHORTCUT-10), unit-tested but not driven, since the debug hook can't press keys; ⌘P (SHORTCUT-11). `Shortcuts.swift` (`action`, `hint`), `WorkspaceWindowController.swift` (`installKeyMonitor`, `perform`), menus in `AppDelegate.swift`; tests in `BridgeTests.swift` |
| SEARCH-01..04 | 4 | All Covered | `TabSearch.swift` (`rank`, tested in `TabSearchTests`), `TabSearchView.swift`, `AppDelegate.swift` (`searchTabs`, `searchCandidates`, `go(to:)`), `WorkspaceWindowController.swift` (`showSearch`). Driven in Bridge Dev (2026-12-16) against scratch beacon state and a scratch transcript: a beacon match, and a tab found by its event's body with the event's key and age. Return and click (SEARCH-04) not driven, since the debug hook can't press keys |
| CALENDAR-01..09 | 9 | All Covered | `Calendar.swift` (`CalendarFeed`, `ZoomLink`, tested in `ZoomLinkTests`), `State.swift` (`BridgeConfig.calendar`, tested in `StateFileTests`), `SidePanel.swift` (`refreshCalendar`), `SidePanelPage.swift` (`renderCalendar`), `SidebarView.setCalendarShown`, `scripts/bundle.sh` (`NSCalendarsFullAccessUsageDescription`). Driven in Bridge Dev (2026-12-16) against a synced Exchange calendar: access asked and granted, today and the next day listed, and Join shown at 9:04 and gone at 9:12 for a 9:00 meeting by setting the page's clock. CALENDAR-07's page driven through the debug hook (2026-12-16) with the snapshot set to denied: the page showed, and its button opened System Settings; a real refusal not yet driven. CALENDAR-08 and CALENDAR-09: `JoinWindow` (tested in `JoinWindowTests`), `AppDelegate.watchMeetings` and `checkMeetings`, `HoverButton.marked`; not yet driven, since the rebuild took back Dev's calendar access; `calendarClock:<minutes>` shifts the clock for it |
| SESSION-01..06 | 6 | All Covered | SESSION-06's copy buttons (`copyable` in `SidePanelPage.swift`) driven in Bridge Dev (2026-12-16): the check showed and the clipboard held the zellij session. | `TabInfo.swift` (`RigLoad.from`, tested in `RigLoadTests`; `ProcessInspector.agents`), `WorkspaceWindowController.refreshSessionPage`, `SidePanel.swift` and `SidePanelPage.swift` (`renderSession`). Driven in Bridge Dev (2026-12-16) with a stand-in `claude` process carrying rig's variables: rigs, pins, the live-checkout warning, and beacon's project and task showed |
| HIBERNATE-01..08 | 8 | All Covered | `AppDelegate.swift` (`applicationShouldTerminate`, `nothingToAsk`, `hibernateAll`, `discardAll`, `willPowerOff`, `scheduleSave`, `start` adopting orphans), `Zellij.swift` (`isOwnSession`); quit and relaunch driven in Bridge Dev |
| STATE-01..04 | 4 | All Covered | `State.swift` (`StateFile`), `KDL.swift`; round-trip and parser tests in `BridgeTests.swift` (`KDLTests`, `StateFileTests`) |
| SETTINGS-01..09 | 9 | All Covered | SETTINGS-08's in-place writes in `ConfigEdit` and `SettingsStore.set` (tested in `ConfigEditTests`); the calendar switch and the tab-size stepper driven in Bridge Dev (2026-12-16), writing `calendar false` and `tabs size=16` and applying both at once. `TabCardView.textSize` (SETTINGS-09). `Settings.swift` (`SettingsStore`, polling every 1.5 s), `State.swift` (`BridgeConfig`), `TabSession.swift` (`TerminalStyle.load`), `SidePanel.swift` and `SidePanelPage.swift` for the page; a font change, a bad file, and its error were driven in Bridge Dev (2026-12-15) |
| ZELLIJ-01..06 | 6 | All Covered | `scripts/build-zellij.sh`, `scripts/bundle.sh`, `Environment.swift` (`zellijBinary`, `LoginEnvironment`), `Zellij.swift` (`attachArguments`); ZELLIJ-04's bar misplacement reproduced against zellij 0.47.0 |
| BEACON-01..07 | 7 | All Covered | `Environment.swift` (`beaconStateDir`), `Beacon.swift` (`BeaconMonitor.scan`, `BeaconParser`), `ProcessInspector.swift`, `WorkspaceWindowController.swift` (`apply(beacon:)`), `AppDelegate.swift` (`applyBadge`); parser tests in `BridgeTests.swift`; driven against a scratch `BEACON_DATA_DIR` |
| BUILD-01..06 | 6 | All Covered | `scripts/bundle.sh`, `scripts/make-icon.swift`, `Environment.swift` (`Channel`), `DebugHook.swift`, `justfile`; BUILD-06 in `DevFrame.swift`, `Theme.devChrome`, and `WorkspaceWindowController.title(for:)`, checked by eye in Bridge Dev (2026-12-16) |
| EVENTS-01..11 | 11 | All Covered | EVENTS-01's loading state (`eventsRead`) added 2026-12-16, not caught on screen, since a scratch scan finishes first. | `Events.swift` (`EventParser`, `EventLog`, `EventSpec`, `SessionDirectory`), `SidePanel.swift`, `SidePanelPage.swift`, `AppDelegate.swift` (`describeSessions`, `showSession`); parser tests in `BridgeTests.swift` (`EventTests`); list, page, Go to tab, and live arrival driven in Bridge Dev against a scratch `CLAUDE_CONFIG_DIR` (2026-12-15) |

### Not yet built

| ID | Status | Evidence |
|----|--------|----------|
| EVENTS-12 | Contradicts | `EventLog` watches `$CLAUDE_CONFIG_DIR/projects` (or `~/.claude/projects`) every 1.5 s. Waits on rig's relay file (RIG-01) |
| EVENTS-13 | Missing | Events carry no tool; every one today comes from Claude Code |
| EVENTS-14 | Partial | Claude Code's hook attachments are read, but while scanning rather than when the page opens. Grok Build's `hook_execution` runs in `updates.jsonl` (no tool call id; follow the call in order) and Codex aren't read |
| EVENTS-15 | Partial | `EventLog.projectsDir` honors `CLAUDE_CONFIG_DIR`; Codex (`sessions/<y>/<m>/<d>/rollout-*.jsonl`, events in `event_msg` `item_completed` command executions) and Grok Build (`sessions/<folder>/<id>/`) aren't read |
| RIG-01 | Missing | No relay hook in rig yet |
| RIG-02 | Missing | Record shape not yet written |
| RIG-03 | Missing | rig already sets `RIG_TOOL` on its launches |
| RIG-04 | Missing | |
| RIG-05 | Missing | |

## Audit history

- 2026-12-15: spec bootstrapped from the work so far; first audit.
- 2026-12-16: WORKSPACE-04 shows a named workspace's name even when its window is the only one. Added SEARCH-01..04 (tab search), SESSION-01..05 (the session page, with what rig loaded), SHORTCUT-10 (font size), SHORTCUT-11 (⌘P), and BUILD-06 (Dev's window marks); SHORTCUT-03 now leaves ⌘W unbound; TAB-13 fixes a drag in the terminal moving the window; SHORTCUT-07 and SIDEBAR-07 add the session page; SIDEBAR-08 allows Dev's marks.
- 2026-12-16 (spec-status): coverage refreshed against the code, 116 requirements; SIDEBAR-09's row given its missing count column.
- 2026-12-16: added CALENDAR-01..07 (the calendar page, off until `config.kdl` turns it on); SHORTCUT-07 adds ⌘J, SIDEBAR-07 the calendar button, BUILD-01 the calendar usage description.
- 2026-12-16: added CALENDAR-08..09 (a Dock bounce and a mark on the calendar button when a meeting's Join button appears).
- 2026-12-16: SIDEBAR-06 drops the New tab row under the tabs; SIDEBAR-07 adds a new tab button (+) to the sidebar's footer, after the sidebar button.
- 2026-12-16: SIDEBAR-04 shows a jump overlay rather than flashing the sidebar open; SHORTCUT-10 scales the tabs and the panel too; SETTINGS-04 gives each setting a control, added SETTINGS-08 (writing config.kdl in place) and SETTINGS-09 (`tabs size=`, 14 points by default); added SESSION-06 (copy buttons); EVENTS-01 says it's loading before the first read.
