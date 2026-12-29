# Architecture

Bridge is a thin native shell around tools that already do the hard parts.
zellij owns sessions, panes, and resurrection; beacon owns what each agent
session is doing; the bridge.ai plugins own the events. Bridge's own job is the
part none of them can do from inside a terminal: holding many sessions in view
at once, in windows, with their state painted where you can see it. Why each
piece is the way it is lives in [Decisions](decisions.md); the requirements are
in [the spec](/SPEC.md).

## The pieces

```mermaid
---
config:
  look: handDrawn
---
flowchart TD
    Beacon[("beacon state")] -.->|read| Delegate
    Delegate["App"] --> Window["Workspace window"]
    Window --> Tab["Tab"]
    Window --> Panel["Side panel"]
    Tab --> Term["SwiftTerm view"]
    Term -->|pty| Zellij["zellij session"]
    Records[("agent records")] -.->|read| Panel
    Rig[("rig relay")] -.->|planned| Panel
```

| Piece | What it does |
|:---|:---|
| **App**<br>`AppDelegate.swift`<br>`main.swift`<br>`WorkspaceNaming.swift` | Owns the workspaces: opens a window per open one, numbers the ones the user hasn't named, keeps the closed ones, decides whether closing and quitting leave sessions running, builds the menus, the Dock menu, and the badge. One copy runs at a time |
| **Workspace window**<br>`WorkspaceWindowController.swift`<br>`Toast.swift`<br>`DevFrame.swift`<br>`FullScreenExit.swift`<br>`CalendarCorner.swift` | One workspace: lays out the sidebar, the terminal card, and the side panel, and sizes the panel; handles the keys; creates, closes, and splits tabs; offers Exit Full Screen at the top edge and the calendar button at the terminal's top right |
| **Sidebar**<br>`SidebarView.swift`<br>`TabCardView.swift` | The stacked tabs, the rail while hidden, drag to reorder, the pin |
| **Tab**<br>`TabSession.swift`<br>`TabStore.swift` | One tab: its terminal view and the zellij client running in it, and its state (running, detached, ended) |
| **Terminal**<br>[SwiftTerm](https://github.com/migueldeicaza/SwiftTerm) | Runs the zellij client behind a pseudo-terminal and draws it. Nothing outside `TabSession` touches it |
| **zellij**<br>`Zellij.swift`<br>`ZellijKeys.swift`<br>`scripts/fetch-zellij.sh` | The CLI Bridge drives: attach, list, kill, delete, split, focus, clear, paste, the scrollback, the pane probe, and the pane under a drop; and the locked keys preset written at launch. The binary is zellij's latest official release, downloaded and bundled |
| **Dropped files**<br>`FileDrop.swift` | Reads the files off a drag, escapes their paths for the shell, and reads escaped paths back off the screen for ⌘-click |
| **Links**<br>`PathLink.swift` | Finds the file a ⌘-clicked path names, from the focused pane's directory, and opens it in the editor `config.kdl` names |
| **beacon**<br>`Beacon.swift`<br>`ProcessInspector.swift` | Watches beacon's state folder and works out which tab each Claude Code session runs in |
| **Events**<br>`Events.swift` | Reads events and the hooks that replied from agent records, the events spec's registry, and each session's beacon name |
| **Side panel**<br>`SidePanel.swift`<br>`SidePanelPage.swift`<br>`TabInfo.swift` | The session (with its tab's recent events), event, calendar, and settings pages, in a web view, talking to the app through messages. The session page's agents and what rig loaded come from `TabInfo.swift` |
| **Calendar**<br>`Calendar.swift` | Reads the day's meetings from macOS's calendar store through EventKit, and finds each one's Zoom link |
| **Search**<br>`TabSearch.swift`<br>`TabSearchView.swift`<br>`Zoxide.swift`<br>`MenuCommands.swift` | The ⌘P palette: ranks every tab across workspaces, beacon and the tab's own text first, events second; then zoxide's directories and the menu bar's items, with the side panel's pages pinned at the bottom. ⇧⌘P lists the menu items alone |
| **Find**<br>`Find.swift` | ⌘F's field over the terminal, the keys that have zellij search for its text, and the feed of zellij's events that says when a pane is scrolled back, opens, closes, or takes the focus |
| **Panes**<br>`Panes.swift` | Where a tab's panes lie and which has the focus, read from zellij, and the view over the terminal that sets back the others |
| **Dividers**<br>`PaneDivider.swift` | Which dividers those panes have, and the view over each that resizes the panes beside it |
| **Exposé**<br>`ExposeView.swift`<br>`Expose.swift` | ⌘\`'s grid of every open tab, each drawn small and live by SwiftTerm's `TerminalRenderView` from its terminal's content snapshot, with a filter that finds what search does |
| **Settings card**<br>`SettingsCard.swift` | ⌘,'s card over the terminal, holding the side panel's settings page in its own web view |
| **State and settings**<br>`State.swift`<br>`KDL.swift`<br>`Settings.swift`<br>`TerminalFonts.swift` | `state.kdl` and `config.kdl`, the KDL reader and writer, applying a saved settings change, and the fonts the settings page offers |
| **Channel**<br>`Environment.swift`<br>`scripts/bundle.sh` | Release or dev: the app's name, state folder, and session prefix |

## How a tab runs

A tab is a zellij client, not a shell. `TabSession` starts
`zellij attach --create <session>` in a SwiftTerm view with the user's login
environment and the tab's `BRIDGE_TAB_ID`. The zellij server that client
starts, and so every pane in the session, inherits that id. Closing Bridge ends
the clients; the servers, and everything running in their panes, keep going.
Closing a workspace or quitting is exactly that, and restoring is attaching again.

## How a tab finds its agent session

beacon writes each Claude Code session's terminal device and its last render
into its state folder. Bridge looks for the `claude` process on each recorded
terminal and reads `BRIDGE_TAB_ID` out of that process's environment. That ties
the session to its tab without beacon knowing Bridge exists, and without Bridge
writing anything beacon reads.

```mermaid
---
config:
  look: handDrawn
---
flowchart LR
    TTY[("tty record")] --> Proc["claude process"]
    Proc --> Env["BRIDGE_TAB_ID"]
    Env --> TabRow["Tab"]
    Resolved[("resolved render")] --> TabRow
```

## How an event reaches the panel

A plugin prints an event line from a tool call. Today Bridge finds it by
reading Claude Code's transcripts as they grow, along with the hooks that
answered the same tool call. That is about to change: rig, already loaded in
every session of every tool Bridge cares about, will relay each event to one
file the moment the tool call finishes, and Bridge will read only that file.
The transcripts become something Bridge opens for one event when you open its
page. [Decisions](decisions.md#events-come-from-rig-not-from-transcript-folders)
has the reasoning.

## Two channels

The release build ("Bridge") and the dev build ("Bridge Dev") are separate apps
with their own bundle ids, Dock icons, state folders, and session prefixes
(`bridge-` and `bridge-dev-`). Each only adopts, ends, or restores sessions with
its own prefix, so trying a change in Bridge Dev can't touch the tabs you're
working in. Only Bridge Dev answers the debug hook, a distributed notification
that drives and photographs its front window for checking layout from a
script.
