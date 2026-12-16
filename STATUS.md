# Bridge: Spec Coverage Status

Tracking status of the requirements declared in [`SPEC.md`](SPEC.md).
Maintained by `/sextant:spec-status`.

**Last audit:** 2026-12-15
**Spec version:** root SPEC.md (unversioned)
**App version:** 0.1.0 (unreleased)
**Coverage:** 93 Covered, 3 Partial, 6 Missing, 1 Contradicts
**Evidence pointers:** file

## Status by category

| Prefix | Count | Status | Notes |
|--------|------:|--------|-------|
| WORKSPACE-01..16 | 16 | All Covered | `AppDelegate.swift` (`openWindow`, `newWorkspaceEntry`, `confirmClose`, `close`, `reopen`, `workspacesChanged`, `applicationShouldHandleReopen`, `applicationDockMenu`), `WorkspaceWindowController.swift` (`name`, `renameWorkspace`, `setNameShown`, `init` restoring the frame), `main.swift` for WORKSPACE-11, `WorkspaceNaming.swift` and `nameWorkspaces` for WORKSPACE-14, `onLastTabExited` for WORKSPACE-15, `nothingToAsk` for WORKSPACE-16. Driven in Bridge Dev through the debug hook (2026-12-15): two workspaces, rename, close with hibernate, reopen, Dock reopen, discard, and a second launch handing off |
| TAB-01..12 | 12 | All Covered | `Zellij.swift` (`newTabID`, `sessionName`, `isOwnSession`, `split`, `paneTitle`), `TabSession.swift` (states, `processTerminated`), `WorkspaceWindowController.swift` (`newTab`, `confirmClose`, `rename`, `split`, `probePanes`), `SidebarView.swift` (drag and context menu); tests in `BridgeTests.swift` for ids, names, and titles |
| SIDEBAR-01..08 | 8 | All Covered | `SidebarView.swift`, `TabCardView.swift` (`TabCardView`, `HoverButton`, `RailView`), `WorkspaceWindowController.swift` (`layoutRoot`, `railHover`, `peek`, `setPinned`); checked by eye from debug-hook snapshots |
| SIDEBAR-09 | Partial | `HoverZone` in `TabCardView.swift`, `cornerHover` in `WorkspaceWindowController.swift`; not yet driven, since the debug hook can't move the pointer |
| SHORTCUT-01..09 | 9 | All Covered | `Shortcuts.swift` (`action`, `hint`), `WorkspaceWindowController.swift` (`installKeyMonitor`, `perform`), menus in `AppDelegate.swift`; tests in `BridgeTests.swift` |
| HIBERNATE-01..08 | 8 | All Covered | `AppDelegate.swift` (`applicationShouldTerminate`, `nothingToAsk`, `hibernateAll`, `discardAll`, `willPowerOff`, `scheduleSave`, `start` adopting orphans), `Zellij.swift` (`isOwnSession`); quit and relaunch driven in Bridge Dev |
| STATE-01..04 | 4 | All Covered | `State.swift` (`StateFile`), `KDL.swift`; round-trip and parser tests in `BridgeTests.swift` (`KDLTests`, `StateFileTests`) |
| SETTINGS-01..07 | 7 | All Covered | `Settings.swift` (`SettingsStore`, polling every 1.5 s), `State.swift` (`BridgeConfig`), `TabSession.swift` (`TerminalStyle.load`), `SidePanel.swift` and `SidePanelPage.swift` for the page; a font change, a bad file, and its error were driven in Bridge Dev (2026-12-15) |
| ZELLIJ-01..06 | 6 | All Covered | `scripts/build-zellij.sh`, `scripts/bundle.sh`, `Environment.swift` (`zellijBinary`, `LoginEnvironment`), `Zellij.swift` (`attachArguments`); ZELLIJ-04's bar misplacement reproduced against zellij 0.47.0 |
| BEACON-01..07 | 7 | All Covered | `Environment.swift` (`beaconStateDir`), `Beacon.swift` (`BeaconMonitor.scan`, `BeaconParser`), `ProcessInspector.swift`, `WorkspaceWindowController.swift` (`apply(beacon:)`), `AppDelegate.swift` (`applyBadge`); parser tests in `BridgeTests.swift`; driven against a scratch `BEACON_DATA_DIR` |
| EVENTS-01..11 | 11 | All Covered | `Events.swift` (`EventParser`, `EventLog`, `EventSpec`, `SessionDirectory`), `SidePanel.swift`, `SidePanelPage.swift`, `AppDelegate.swift` (`describeSessions`, `showSession`); parser tests in `BridgeTests.swift` (`EventTests`); list, page, Go to tab, and live arrival driven in Bridge Dev against a scratch `CLAUDE_CONFIG_DIR` (2026-12-15) |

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
