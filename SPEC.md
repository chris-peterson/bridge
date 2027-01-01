# Bridge: Specification

Bridge is a native macOS terminal for zellij. Each tab is its own zellij session,
tabs are grouped into workspaces with one window each, and each tab is painted
with the beacon state of the AI coding sessions running in it. A side panel
streams the bridge.ai events those sessions announce.

Requirements use [EARS syntax](https://alistairmavin.com/ears). Each is one of:
Ubiquitous (`The <system> shall …`), State-Driven (`While …`), Event-Driven
(`When …`), Optional (`Where …`), or Unwanted Behaviour (`If … then …`).

Each requirement is its own heading carrying a stable ID (`XX-NN`), one level
below its category's heading, so every requirement has a linkable anchor
(`SPEC.md#xx-nn`). Lettered decompositions (`XX-NNa`) each count as one. Until
Bridge's first release, a requirement that no longer holds is deleted and the
rest renumbered.

## Concepts

- **Workspace**: a named set of tabs, shown in one window. A workspace is open
  (its window shows) or closed (its window is gone and its sessions keep
  running).
- **Tab**: one zellij session, named with the channel's session prefix and a
  six-character id, shown as a row in the sidebar.
- **Channel**: the release build ("Bridge") or the dev build ("Bridge Dev").
  Each has its own bundle id, Dock icon, state folder, and session prefix
  (`bridge-` or `bridge-dev-`), so the two never touch each other's tabs.
- **State folder**: `~/Library/Application Support/<app name>/`, holding
  `state.kdl`, `config.kdl`, `bridge.log`, and caches.
- **Agent session**: a Claude Code, Codex, or Grok Build session running in a
  tab's pane. Each tool is named by rig's slug: `claude`, `codex`, `grok`.
- **beacon state**: beacon's record of an agent session (project, task, and
  idle, working, or blocked) in beacon's state directory. Bridge reads it and
  never writes it.
- **Event**: a bridge.ai announcement, one line of a tool's output:
  `codes.bridgeai.<plugin>/<entity>.<event> <json>`, per the
  [events spec](https://chris-peterson.github.io/claude-marketplace/spec/events.html).
  The plugin is its publisher.
- **Events spec registry**: the spec's published `events.json`, naming each
  event's publisher, body fields, and listeners.
- **Listener**: a plugin the registry says reacts to an event. Its reply is what
  its hook left on record in the agent session.
- **Relay file**: the file rig appends each event to as a tool call announces it
  (rig's `RELAY` requirements), which Bridge reads for live events.
- **Required plugins**: the plugins Bridge is built to work with: rig, beacon,
  lookout, and anchor. Others (sextant, mate, …) are adopted explicitly.
- **Calendar store**: macOS's own copy of the calendars the Calendar app syncs
  (Exchange, iCloud, Google, …), read through EventKit. Bridge reads it and never
  writes it.

## Requirements

### `UX`
Interface conventions

#### `UX-01`
While ⌘ is held, the system shall show beside each control that has a ⌘ shortcut
the key that triggers it, whether the sidebar and the side panel are pinned or
hidden: each tab's key (SIDEBAR-05), ⌘T on the new tab row (SIDEBAR-06), the
sidebar's pin or hide button (SIDEBAR-10), the calendar button (CALENDAR-11), and the side
panel's × (SESSION-10).

### `WORKSPACE`
Workspaces and windows

#### `WORKSPACE-01`
The system shall show each open workspace in its own window, with its own
sidebar of tabs.

#### `WORKSPACE-02`
When the user asks for a new workspace, the system shall open a window for a
workspace named `Workspace <n>`, with `<n>` the lowest number no other workspace
uses, holding one new tab.

#### `WORKSPACE-03`
When the user renames a workspace, with ⌘R (SHORTCUT-14), by clicking the `⌘R`
beside its name in the sidebar or double-clicking that name, or from the Workspace
menu, the system shall show the new name in the window's title and its sidebar. The
system shall show that `⌘R` while the pointer is in the sidebar's header or ⌘ is
held, with `Add a name` before it where the header shows no name (WORKSPACE-05), and
move nothing there as it comes and goes.

#### `WORKSPACE-04`
While the user hasn't named a workspace, the system shall name it `Workspace <n>`:
`Workspace 1` while it is the only workspace, open or closed, and otherwise
the number it has unless another workspace holds it, then the lowest number no
other workspace uses. Renaming it to an empty name shall return it to this
naming.

#### `WORKSPACE-05`
While more than one workspace window is open, or the user has named the
workspace, the system shall show the workspace's name in its sidebar's header,
above the tabs, and, while the sidebar is hidden (SIDEBAR-02) and not showing on
a hover (SIDEBAR-03), in the same place beside the traffic lights (SIDEBAR-09), or,
in full screen, in a pill at the top center of the terminal card, below
Bridge Dev's label (BUILD-05); while its window is the only one and the app named
it, the system shall show no name there.

#### `WORKSPACE-06`
When a workspace's window opens, the system shall restore the frame, full
screen, sidebar state, sidebar width, and side panel width (SESSION-09) it last
had. When the window has no
frame of its own and no other window is open, the system shall instead restore
the frame and full screen the front window last had, even after its workspace
ended. Otherwise it shall fill the screen the front window is on (the main
screen without one), less the menu bar and the Dock, with the sidebar pinned.

#### `WORKSPACE-07`
While a workspace's window is full screen, when the pointer reaches the window's
top edge, the system shall show a large Exit Full Screen button centered below
the menu bar that takes the window out of full screen, and hide it once the
pointer has left the band from the top edge down to the button for about a
second.

#### `WORKSPACE-08`
The system shall offer, in the Dock menu, the open workspaces (or, with only
one, its tabs), the closed workspaces, New Tab, and New Workspace.

#### `WORKSPACE-09`
If the app is launched while a copy with the same bundle id is running, then the
system shall bring the running copy forward and exit.

### `TAB`
Tabs and their sessions

#### `TAB-01`
The system shall run each tab as a zellij client attached to its own session,
named with the channel's session prefix and six characters drawn from
`abcdefghijkmnpqrstuvwxyz23456789`.

#### `TAB-02`
When the user opens a new tab, the system shall add it after the last tab, select
it, and start it in the selected tab's focused pane's directory, or in the home
folder while that isn't known.

#### `TAB-03`
When the user closes a tab (⌘W, Close Tab in the Tab menu, Close in its context
menu (TAB-17), or the close button its row shows under the pointer), the system shall end its session, asking to
confirm first only while an agent runs in it, and keep zellij's resurrection data
so ⇧⌘T can reopen it (SHORTCUT-03). Closing a workspace's only tab shall close
its window too (STATE-05).

#### `TAB-04`
When zellij exits in a tab because its session ended, the system shall close the
tab, or end the workspace when it was the workspace's last (STATE-04).

#### `TAB-05`
When a tab's client detaches while its session keeps running, the system shall
show the tab as detached and reattach it when the user presses Return in it.

#### `TAB-06`
When the user splits the focused pane right or down, the system shall open a new
zellij pane on that side of it, in the focused pane's directory.

#### `TAB-07`
The system shall let the user reorder tabs by dragging them.

#### `TAB-08`
When the user names a tab or gives it a subtitle on its session page
(SESSION-08), the system shall show the name in place of the tab's own title
(beacon's project or the pane's), and the subtitle in place of its own (beacon's
task or the pane's directory), each until it's cleared, and keep both in
`state.kdl`.

#### `TAB-09`
Where a tab has no name of the user's and no beacon state, the system shall show
the name of its focused pane's directory (`~` for the home folder), or the pane's
title, with zellij's session prefix removed, while the directory isn't known, and
beneath it the directory's path, unless that repeats the name.

#### `TAB-10`
The system shall keep every open tab's directory current.

#### `TAB-11`
The system shall send Option as Meta, so zellij's Alt bindings work.

#### `TAB-12`
When the user drags in a tab's terminal, the system shall leave the window where
it is, so the drag selects text.

#### `TAB-13`
When the user ⌘-clicks a path in a tab's terminal, the system shall open the
file in the editor (SETTINGS-12), at the line and column when the path ends in
`:line` or `:line:column`. The system shall look for a relative path in the focused pane's
directory, then in each directory above it up to the root of its git repository.
The system shall look for a path shortened from the left (`…/templates/a.md`) in
the same directories, from its first slash, when its file name has a dot. The
system shall read a path escaped for the shell (`My\ File.png`) as the file it names.
Where the editor's command can't be found, or the path is a directory, the system
shall open it with its default application.

#### `TAB-14`
If a path in a tab's terminal names nothing that exists (e.g. a slash command),
then the system shall leave it without its ⌘ underline and pointing hand, and
a ⌘-click on it shall do nothing.

#### `TAB-15`
When the user drops files or folders on a tab's terminal, the system shall focus
the pane under the pointer and paste each one's full path into it, escaped for
the shell and followed by a space.

#### `TAB-16`
The system shall draw every tab's terminal in the Dracula palette, the one beacon
paints with.

#### `TAB-17`
When the user right-clicks or ⌃-clicks a tab in the sidebar, the system shall
show a menu, leaving the selected tab as it is, with Duplicate, which opens a new
tab just below that one in its focused pane's directory (the home folder while
that isn't known) and selects it, and Close, which closes that tab (TAB-03).
While the menu is open, the system shall keep a sidebar slid in on a hover
(SIDEBAR-03) in view.

#### `TAB-18`
When the user ⌘-clicks a URL in a tab's terminal, the system shall open it in its
default application.

#### `TAB-19`
While a tab shows more than one pane, the system shall lighten the focused one's
background as SETTINGS-13 sets, and no other's, as panes open, close, float,
fill the tab, and take the focus. The system shall have zellij draw it, so it
moves with the pane and stays under zellij's menus, and shall leave alone a
background the pane's program set.

#### `TAB-20`
When the focus moves to another pane that was already open, other than by a
click, the system shall show SIDEBAR-04's label in that pane's middle for a
moment, whole even where the pane is narrower. When a pane closes and leaves one
in view, other than by a click, the system shall show the label as a switch to
that tab would.

#### `TAB-21`
While the pointer is on a divider between a tab's panes, the system shall show a
resize pointer and, once it has rested there a moment, a bar along the part of
the divider that moves as one. When the user drags the divider, the system shall
resize the panes on both sides as the pointer moves, leaving the focus where it
is, as far as zellij allows; when the user double-clicks it, the system shall
give the panes nearest it on either side the same room, to within a cell. The
system shall offer no divider to drag while a floating pane shows.

### `STATE`
Sessions' and workspaces' lifecycle, and what Bridge keeps on disk

#### `STATE-01`
The system shall keep a tab's session running until the user closes the tab
(TAB-03), its last pane exits (TAB-04), or STATE-03 ends it.

#### `STATE-02`
When the user closes a workspace's window or quits, or macOS logs out or shuts
down, the system shall, without asking, detach from the sessions and leave them
running, unless STATE-03 applies.

#### `STATE-03`
When the user closes a workspace's window or quits, and what's closing holds at
most one tab, with no agent (Claude Code, Codex, or Grok Build, under rig or not)
running in it, the system shall, without asking, end that tab's session and
forget its workspace. Quitting counts the tabs of every workspace, open or
closed, and shall then end every other session of the channel too, so the next
launch starts with one new workspace. While quitting ends the sessions, the
system shall say so in the front window (`Ending sessions…`).

#### `STATE-04`
When zellij exits in a workspace's last tab because its session ended, the
system shall forget the workspace and close its window.

#### `STATE-05`
When the user closes a workspace's only tab (TAB-03), the system shall close its
window, and forget the workspace on quitting unless ⇧⌘T has reopened it
(SHORTCUT-03).

#### `STATE-06`
The system shall list the closed workspaces in the Workspace menu and the Dock
menu. When the user chooses one, the system shall reopen its window with its tabs
reattached in order and the same tab selected.

#### `STATE-07`
When the last window closes, however it closes, the system shall keep running
until the user quits.

#### `STATE-08`
When the user reopens the app with no window open, by clicking its Dock icon,
the system shall reopen the most recently closed workspace, or open a new
workspace when none is closed.

#### `STATE-09`
When the system launches, it shall reopen each workspace that was open when it
last quit, with its tabs reattached in order and the same tab selected; with
none, the most recently closed workspace; and with no workspace at all, a new
one.

#### `STATE-10`
When the system launches, it shall add each running session of its channel that no
workspace claims as a tab in the front workspace.

#### `STATE-11`
The system shall end, adopt, or reattach only sessions named with its own
channel's prefix and a valid id.

#### `STATE-12`
The system shall save its state on every change, so that a launch after a crash
restores as one after quitting does.

#### `STATE-13`
The system shall keep its workspaces in `state.kdl` in the state folder, written
in KDL v1: each workspace's name, id, open or closed, selected tab, window
frame and full screen, sidebar state and width, and the side panel's width when
the user dragged it; each tab's id, session,
name, and last title and subtitle; and the front window's last frame and full
screen, kept when no workspace is left.

#### `STATE-14`
The system shall read KDL v1, plus KDL v2's `#true`, `#false`, and `#null`, with
comments, slashdash, line continuations, raw strings, escapes, type annotations,
and hex, octal, and binary numbers.

#### `STATE-15`
If `state.kdl` doesn't read cleanly, then the system shall log why and start as a
first launch.

#### `STATE-16`
The system shall write no property whose value is empty.

#### `STATE-17`
When a launch restores a window's tabs, the system shall briefly show how many in
that window (`Restored 3 tabs`).

### `SIDEBAR`
The stacked-tab sidebar

#### `SIDEBAR-01`
While the sidebar is pinned, the system shall show it beside the terminal,
resizable by dragging its edge between 190 and 440 points wide. When the user
double-clicks that edge, the system shall make the sidebar as wide as the longest
tab title or subtitle, or the workspace's name, needs to show whole, within those
limits.

#### `SIDEBAR-02`
While the sidebar is hidden, the system shall show a rail on the window's left
edge with each tab's number (SHORTCUT-01) in a box, as tall as the tab's row in the
sidebar and level with it whether the sidebar is pinned or slid in, scrolled as the
tabs are. A box shall be gray unless beacon reports its session working, which tints
it, or blocked, which fills it, and the selected tab's shall take the terminal's
surface and run into the terminal, outlined as its row is (SIDEBAR-08), with its
number in its session's color. While ⌘ is held, each number shall show under a `⌘`.

#### `SIDEBAR-03`
While the sidebar is hidden, when the pointer rests on the rail, the system shall
slide the sidebar in over the terminal, flush with the window's edge, with the
traffic lights, the workspace's name, and the tabs where they are while it is
pinned, and slide it away once the pointer
leaves it.

#### `SIDEBAR-04`
When the user switches tabs from the keyboard, or the selected tab closes and leaves
another in its place (TAB-03, TAB-04), the system shall show the tab it landed on,
its shortcut then its name (`⌘1 beacon`), then while it's split which of its panes
has the focus (`⌘1 beacon 2 of 3`), counting in rows from the top, each from the
left, with floating panes last. The label shall be large and in the middle of the
part of the terminal the sidebar leaves in view for a moment, whether the sidebar is
pinned, hidden, or slid in over the terminal on a hover, and leave a hidden sidebar
hidden.

#### `SIDEBAR-05`
While ⌘ is held, the system shall show each tab's shortcut on its row: `⌘` and
the tab's number, two digits past nine (SHORTCUT-01).

#### `SIDEBAR-06`
The system shall show a new tab row just below the last tab, following it as tabs
are added, closed, and moved, while the pointer is in the sidebar or ⌘ is held, with
⌘T on it for ⌘: a plus in the tabs' dot column and `New tab` where their titles
start. Out of sight, the row shall keep its place. The system shall open a new tab from that
row and from a double-click on empty sidebar space.

#### `SIDEBAR-07`
The system shall place a button at the top right of the sidebar, level with the
traffic lights, that pins or hides it as ⌘/ does: the Mac's sidebar symbol, lit,
while the sidebar is pinned, and a pin while it is slid in over the terminal; start the tabs just below the traffic lights; and put no
buttons at the bottom of the sidebar, settings being ⌘, and the app menu's
Settings… and the calendar the corner button of CALENDAR-11.

#### `SIDEBAR-08`
The system shall draw the window as one flat surface with the terminal as a card
on it, mark the selected tab with a heavier title and, while the sidebar is pinned,
the terminal's own surface run from its row into the card with no line between them,
or, while the sidebar floats over the terminal, a wash brighter than a hovered tab's.
A slate blue outline shall go around the selected tab, open where it runs into the
terminal. The system shall use no color in the chrome other than that, beacon's,
and Bridge Dev's marks (BUILD-05).

#### `SIDEBAR-09`
While the sidebar is hidden, the system shall keep the traffic lights where they
are while it is pinned, and start the terminal card below them. In full screen,
which has no traffic lights, the card shall take that room.

#### `SIDEBAR-10`
While ⌘ is held and the sidebar shows, the system shall show `⌘/` beside
SIDEBAR-07's button, the key that pins or hides it (SHORTCUT-05); while ⌘ is held and
the sidebar is hidden, it shall show the pin's symbol and `⌘/` at the terminal
card's top left, where the sidebar comes in.

#### `SIDEBAR-11`
When the pointer has been on a tab's row that cuts off its title or subtitle for
0.12 seconds, or at once where another row was open within the last 0.4, the system
shall open the row to the right from where it is, over the terminal and no further
than its edge, to show both whole, and close it once the pointer leaves it. An open
row shall take a click, a drag, and a right-click as the tab does, and keep its text
where it was and its × too, unless the title needs that place. The system shall give no button a
tooltip that only names what its symbol or its key already says, and shall name
each such button for VoiceOver.

### `SHORTCUT`
Keyboard shortcuts

#### `SHORTCUT-01`
When the user types a tab's number with ⌘ held, the system shall select that tab.
With nine tabs or fewer, each digit shall select at once. With more, a digit that
begins a longer tab number (1 with ten tabs) shall wait half a second for the
next digit, ⌘0 included, so ⌘1 ⌘0 selects tab 10; it shall select the number
typed when the wait ends, ⌘ is let go, or another key is pressed. A digit that
continues no tab's number shall leave the number typed as it stands and start a
new one. Digits shall be matched by key code, so they work on any keyboard
layout.

#### `SHORTCUT-02`
When the user presses ⌘↑ or ⌘↓, ⇧⌘[ or ⇧⌘], or ⌃⇧Tab or ⌃Tab, the system shall
select the previous or next tab, wrapping at either end.

#### `SHORTCUT-03`
When the user presses ⌘T, the system shall open a new tab, or, with no window
open, a new workspace. When the user presses ⌘W, the system shall close the
selected tab (TAB-03). When the user presses ⇧⌘T, the system shall reopen the last
tab ⌘W closed in the front workspace, at the end, its session resurrected with its
panes in the folders they were in, up to ten back. Where a window closed with its
only tab since then (STATE-05), or no window is open, it shall instead reopen that
window, with its name, its place, and that tab, up to ten windows back; past
either limit, the oldest's sessions shall be deleted. It shall beep when there's
nothing to reopen. The sessions of closed tabs shall be deleted when their workspace
closes any other way or the system quits.

#### `SHORTCUT-04`
When the user presses ⌘D or ⇧⌘D, the system shall split the focused pane right
or down (TAB-06).

#### `SHORTCUT-05`
When the user presses ⌘/, the system shall pin or hide the sidebar.

#### `SHORTCUT-06`
When the user presses ⌘N, the system shall open a new workspace. ⇧⌘W shall be
left to the selected tab (SHORTCUT-09).

#### `SHORTCUT-07`
When the user presses ⌘I or ⌘J, the system shall show the session or calendar
page in the side panel, or close the panel when that page is already showing;
⌘, shall show or put away settings (SETTINGS-04). Escape in the panel, with
nothing in it open to fold or go back from, shall close it and return the
keyboard to the terminal. ⌘. shall be left to the selected tab (SHORTCUT-09).

#### `SHORTCUT-08`
When the user presses ⌘Q, the system shall quit (STATE-02).

#### `SHORTCUT-09`
The system shall pass every key it doesn't bind to the selected tab, so zellij's
own bindings work.

#### `SHORTCUT-10`
When the user presses ⌘= or ⌘+, or ⌘-, the system shall make every tab's font one
point larger or smaller, between 8 and 40 points, with the interface following it
(SETTINGS-09); ⌘0 shall return it to the size `config.kdl` sets. The system shall
briefly show the new size, with ⌘0 beside it while it differs from
`config.kdl`'s, and beep at either limit. The system shall leave `config.kdl` as
it is, and start each launch at its sizes.

#### `SHORTCUT-11`
When the user presses ⌘P or F1, the system shall open search (SEARCH-01), or
close it when it's open; ⇧⌘P shall open it on menu commands alone (SEARCH-14).

#### `SHORTCUT-12`
When the user presses ⌘] or ⌘[ and the selected tab is split, the system shall
move its focus to its next or previous pane, wrapping around. When the tab has no
other pane, the system shall select the next or previous tab (SHORTCUT-02). When the
user presses ⌥⌘ and an arrow, the system shall move the focus to the pane in that
direction. When the user types the selected tab's own number (SHORTCUT-01) and the
tab is split, the system shall move the focus to its next pane, wrapping around, so
⌘2 ⌘2 goes to tab 2 and on to its next pane; while Exposé, search, or settings
covers the terminal, it shall leave the focus where it is. A digit held down shall
count once.

#### `SHORTCUT-13`
When the user presses ⌘K, the system shall clear the focused pane and its
scrollback, then send it Ctrl+L so its program draws itself again.

When the user presses ⌘F, the system shall open a find field over the terminal's
top right with the keyboard in it, holding the text last found there, selected.
As the text changes, the system shall have zellij highlight its matches in the
focused pane and its scrollback, whatever their case. Return and ⌘G shall go to
the match before (up), and ⇧Return and ⇧⌘G to the match after, wrapping at either
end, with the pane scrolling to each; ⌘G and ⇧⌘G shall open the field first when
it's closed. Nothing typed in the field shall reach the program in the pane.

Escape shall close the field, clear the highlights, return the pane to its
bottom, and give the keyboard back to the program. When the keyboard leaves the
field any other way (a click in the terminal, another tab or pane, search), the
system shall close it and clear the highlights, leaving the pane where it is.
Either way the tab shall be locked again (ZELLIJ-07).

While zellij reports the pane scrolled back, `/` shall open the field too;
otherwise it is typed. The Tab menu shall offer the focused pane's scrollback in
the user's editor (zellij's `edit-scrollback`), without a key.

#### `SHORTCUT-14`
When the user presses F2, the system shall rename the selected tab, opening its
session page with the name field ready (TAB-08). When the user presses ⌘R, the
system shall rename the workspace (WORKSPACE-03).

#### `SHORTCUT-15`
When the user presses ⌘`, the system shall open Exposé (EXPOSE-01), or close it
when it's open. While Exposé is open, any other shortcut shall close it, then do
what it does.

#### `SHORTCUT-16`
The system shall keep the Mac's own keys: ⌘C, ⌘V, and ⌘A to copy, paste, and
select all; ⌘H and ⌥⌘H to hide Bridge or the other apps; ⌘M to minimize; and ⌃⌘F
for full screen.

#### `SHORTCUT-17`
When the user presses ⌃⌘ and an arrow in a split tab, the system shall move the
focused pane's divider a step in that direction: the one on that side of the pane,
or where it has no neighbor there, the one on its other side. While the keys are
held, the system shall keep moving it, and stop when they come up. The Tab menu
shall offer the four moves under Resize Pane.

### `SEARCH`
Search

#### `SEARCH-01`
When the user opens search, the system shall show a field over the terminal
card with the keyboard in it, and list every tab in every workspace: the front
workspace's first, then the other open workspaces', then the closed ones'.

#### `SEARCH-02`
When the user types in search, the system shall list first the tabs whose own
name, pane title, folder, workspace, or beacon project, task, or mode hold every
word typed, then the tabs matched only by an event one of their agent sessions
announced (its key, body, folder, branch, or replies), each group in the order
SEARCH-01 gives. While search is open, the system shall keep its results current
as events arrive.

#### `SEARCH-03`
The system shall show each result with its beacon dot and lead, its title, and
its task or folder; a result matched by an event shall show that event's key and
age in place of the task, and, while the tabs span more than one workspace, each
result shall name its workspace, marking a closed one.

#### `SEARCH-04`
When the user presses Return or clicks a result, the system shall bring its
window forward, reopening a closed workspace, and select the tab; ↑ and ↓
shall move the highlight, which starts on the first result, and Escape or a
click outside the search shall close it and return the keyboard to the terminal.

#### `SEARCH-05`
When the user types in search, the system shall list beneath the other results,
set apart by a line and in view however far the list above scrolls, the side
panel's pages (session, calendar, and settings) whose name or terms hold every
word typed, each with its symbol, a line on what it shows, and its shortcut;
Return or a click on one shall show that page (SHORTCUT-07).

#### `SEARCH-06`
When the user types in search, the system shall list, after the tabs, up to ten
of the directories `zoxide query --list` returns for the words typed, in
zoxide's order, each with its name and its path abbreviated to `~`, leaving out
any directory a listed tab's focused pane is in, each tab's directory read
again as search opens rather than as last polled. If zoxide takes longer than a
second to answer, then search shall list no directories for what's typed.

#### `SEARCH-07`
When the user presses Return or clicks a directory, the system shall open a new
tab in it after the front workspace's last tab and select it, unless an open
tab's focused pane is already in it, which it shall go to instead.

#### `SEARCH-08`
When the user presses ⌘T on a tab or directory result, the system shall open a
new tab in its directory (a tab's focused pane's) in the front workspace; ⌘N
shall open a new workspace whose first tab starts there. On a result without a
directory (a closed workspace's tab, a page, or a menu item), the system shall beep and
leave search open.

#### `SEARCH-09`
When the user opens a tab from a directory result, the system shall run
`zoxide add` on that directory, as `z` does.

#### `SEARCH-10`
If zoxide is neither on the user's PATH nor in the folders ZELLIJ-02 names, then
once something is typed, search shall say so beneath its results and list no
directories.

#### `SEARCH-11`
When the user types in search, the system shall list after the directories every
enabled item in Bridge's menu bar whose title or menu holds every word typed, each with its menu
and its shortcut, leaving out the items search itself lists as pages
(SEARCH-05) and its own.

#### `SEARCH-12`
When the user presses Return or clicks a menu item, the system shall close search
and run the item as the menu would. While more results match than search shows,
↑ and ↓ shall scroll through them.

#### `SEARCH-13`
While nothing is typed, the system shall highlight the tab selected before the
one showing in the front workspace, so ⌘P then Return goes back to it.

#### `SEARCH-14`
When the user opens search with ⇧⌘P, the system shall list only the menu items
SEARCH-11 lists, every one while nothing is typed, and no tabs, directories, or
pages.

#### `SEARCH-15`
When the user right-clicks or ⌃-clicks a tab result, the system shall highlight it and show a
menu with Go to Existing Tab, which does what Return does (SEARCH-04), and New
Tab, which does what ⌘T does (SEARCH-08), dimmed for a tab without a directory,
each beside its key.

### `EXPOSE`
Exposé: every tab at once, in a grid

#### `EXPOSE-01`
When the user opens Exposé, the system shall cover the window with a grid of
live pictures, one for every tab in every open workspace, each tab's terminal
drawn small with its panes as they stand and redrawn twice a second while it
shows. The pictures shall run left to right, then top to bottom, in sidebar
order, grouped by workspace beneath each workspace's name when more than one is
open, the front workspace first.

#### `EXPOSE-02`
The system shall draw Exposé's pictures all one size, as large as lets every tab
fit the window and no larger than the terminal itself, each workspace's tabs
starting a row of their own and every row starting at the same left edge; when
even 200 points wide won't fit them, the pictures shall keep that width and
Exposé shall scroll.

#### `EXPOSE-03`
The system shall show beneath each picture the tab's beacon dot and lead, its
title, and its task or folder, and the front workspace's tabs their ⌘ number;
a filter at the top shall take the keyboard as Exposé opens and narrow the
pictures to the tabs search would list for what's typed (SEARCH-02), those left
staying in sidebar order.

#### `EXPOSE-04`
When Exposé opens, the system shall highlight the selected tab's picture with a
border, and once something is typed, the tab search would list first. The arrows
shall move the highlight to the picture in that direction (← and → only while
nothing is typed), and Tab and ⇧Tab to the next and previous. The pointer shall
move it only by crossing onto a picture it wasn't already over: where it rests
when Exposé opens, or when pictures move beneath it, changes nothing. Moving the
highlight shall not resize or move any picture. Return or a click on a picture
shall go to that tab as SEARCH-04 does; Escape, ⌘`, or a click outside the
pictures shall close Exposé and return the keyboard to the terminal.

#### `EXPOSE-05`
While Exposé is open, when the user types a front workspace tab's number with ⌘
held, the system shall go to that tab as SHORTCUT-01 does, closing Exposé once
the number is typed; while the number waits for its next digit, Exposé shall
stay open with its highlight on the tab typed so far.

### `SESSION`
The session page

#### `SESSION-01`
When the user opens the session page, from ⌘I or a double-click on a tab
(SESSION-08), the system shall show in the side panel the selected tab's name and
subtitle (SESSION-08), workspace, zellij session, and folder, and each agent
(Claude Code, Codex, or Grok Build) running in its panes, then their recent
events (EVENTS-01), leaving the keyboard in the terminal. When the user clicks the
folder, the system shall show it in Finder; while the pointer is on the folder or ⌘
is held, the system shall show a folder symbol before it, there and beside
`config.kdl`'s path in settings, without moving the text.

#### `SESSION-02`
The system shall show for each agent its tool in that tool's brand color
(EVENTS-12), its process and terminal, and, where beacon tracks it, beacon's dot,
project, task, and session id.

#### `SESSION-03`
Where rig launched an agent, the system shall show what it loaded as rig's launch
banner names it (`base + web + x@m - a@m`), labeled as a switch after one, the
pins it loads, and a warning for each pin whose checkout the session runs in or
above; where rig didn't, it shall say so.

#### `SESSION-04`
The system shall read what rig loaded from the agent process's environment
(`RIG_TOOL`, `RIG_CURRENT`, `RIG_PICKS`, `RIG_LIVE`, `RIG_SWITCHED`), and never
from rig's files.

#### `SESSION-05`
While the session page shows, the system shall follow the selected tab and its
beacon state.

#### `SESSION-06`
The system shall put a copy button, an icon, after each value worth pasting
elsewhere: on the session page the zellij session, the folder's full path, and
each agent's session id and process id, and on an event's page its key. When the
user clicks one, the system shall copy that value and show a green check in the
icon's place for about a second.

#### `SESSION-07`
Until the user drags it (SESSION-09), the system shall make the side panel wide
enough that an agent's session id shows on one line at the panel's zoom
(SETTINGS-09), and never narrower than 392 points, the calendar page aside
(CALENDAR-12), while taking at most half the window and leaving the terminal at
least 420 points.

#### `SESSION-08`
The system shall show the tab's name and subtitle on the session page as fields,
the first labeled `Tab name`, each empty until the user gives one and showing the tab's own as its
placeholder. When the user double-clicks a tab, the system shall select it and
open its session page with the keyboard in the name field, its text selected.
When a field lets go of the keyboard, the system shall apply its text to the tab
(TAB-08), an empty field returning the tab to its own; Return shall keep the text
and Escape put back what the field held, each giving the keyboard back to the
terminal.

#### `SESSION-09`
When the user drags the side panel's left edge, the system shall resize it, no
narrower than 300 points and within SESSION-07's limits, and keep that width for
every page of that workspace's panel and across launches; when the user
double-clicks that edge, the system shall return the panel to fitting each page
(SESSION-07, CALENDAR-12).

#### `SESSION-10`
The system shall put an × at the side panel's top right, lit as the pinned
sidebar's is (SIDEBAR-07), that closes the panel; while ⌘ is
held, the system shall show beside it the key that with ⌘ toggles the page
showing (`⌘I`, `⌘J`, or `⌘,`, SHORTCUT-07), as SIDEBAR-10 does for the sidebar.

### `CALENDAR`
The calendar page

#### `CALENDAR-01`
Where `config.kdl` holds `calendar true` (or a bare `calendar`), the system shall
offer the calendar button (CALENDAR-11) and read the calendar store; while it
doesn't, the system shall never ask macOS for calendar access, and the calendar
page shall say how to turn it on, with an Edit config.kdl button.

#### `CALENDAR-02`
When the user opens the calendar page, from ⌘J or the calendar button, the system
shall ask macOS for full calendar access the first time, then list the day's
events from every calendar in the calendar store, all-day events first, then by
start, each with its start and end, title, the user's answer where it isn't
accepted, and its location, leaving the keyboard in the terminal.

#### `CALENDAR-03`
The system shall find a meeting's Zoom link in its location, URL, or notes, and
show it as a Join button from 5 minutes before the meeting starts until 3
minutes after. Before then, a meeting today shall say how soon it starts, as a
person would (`in 3 hours`, `in 5 min`). After those 3 minutes, until the meeting ends,
the system shall show the link as an amber Join late button and say how many
minutes the meeting is in. The system shall wrap a meeting's title rather than cut
it off.

#### `CALENDAR-04`
While the page shows today, the system shall mark the meeting under way, else
the next one, say how soon each meeting to come starts (CALENDAR-03), fade meetings
that have ended, and strike through declined ones. When the page opens on today,
and when the first meeting yet to end changes, the system shall scroll it to the
top, under the day, past the all-day events and the meetings that have ended,
or past all of them to a line saying there are no more meetings today; it shall
leave the page where the user scrolled it otherwise.

#### `CALENDAR-05`
When the user steps to the previous or next day, the system shall show that
day's meetings, with a Today button returning to today.

#### `CALENDAR-06`
When the calendar store changes, the system shall show the change while the page
is open.

#### `CALENDAR-07`
If macOS refuses calendar access, then the system shall say so on the page, with
a button opening Privacy & Security's Calendars pane.

#### `CALENDAR-08`
When a meeting's Join button appears (CALENDAR-03) while Bridge isn't the active
app, the system shall request the user's attention, once per meeting, whether or
not the calendar page is open; it shall not count the meeting in the Dock badge
(BEACON-05), and shall never ask macOS for calendar access to do so.

#### `CALENDAR-09`
From 5 minutes before a meeting with a Zoom link starts until 10 minutes after,
while the user hasn't seen the calendar page since then, the system shall show on
the calendar button how soon it starts or how far in it is (`in 3 min`, `now`,
`2 min in`), in amber once joining would be late (CALENDAR-03).

#### `CALENDAR-10`
If the organizer canceled a meeting (EventKit says it's canceled, or its title
starts with Exchange's `Canceled:` or `Cancelled:`), then the system shall strike
it through and say Canceled, without that prefix in its title, and show no Join,
Join late, or Zoom note for it; it shall never mark it as under way or next
(CALENDAR-04), nor request attention for it (CALENDAR-08).

#### `CALENDAR-11`
While CALENDAR-01 turns the calendar on and the calendar page isn't open, when
the pointer comes into the terminal's top right corner, the system shall show a
calendar button there that opens the calendar page beside the terminal, and hide
it once the pointer leaves; the system shall also show it while CALENDAR-09 marks
it, and while ⌘ is held, with `⌘J` beside it (SHORTCUT-07), and never while the
calendar page is open.

#### `CALENDAR-12`
Until the user drags the side panel (SESSION-09), the system shall open the
calendar page as wide as its widest meeting needs for its title, its notes, and
a Join late button each on one line, or its day bar, no narrower than 300
points and within SESSION-07's limits; it shall measure when the day's meetings
arrive or the page opens, not as the clock redraws them, and use SESSION-07's
width while the day has no meetings.

#### `CALENDAR-13`
When a meeting with a Zoom link starts and the user hasn't opened its link from
the calendar page, the system shall open that page on today in the front window,
light the meeting's row for a few seconds, and, where Bridge isn't the active app,
request the user's attention: once per meeting, no later than 10 minutes in, with
the keyboard left where it was, and never for a meeting that's declined, canceled,
or all day.

### `SETTINGS`
Settings

#### `SETTINGS-01`
The system shall read its settings from `config.kdl` in the state folder. The
terminal font is `font "<PostScript name>" size=<points>`, any installed
monospaced font or one Bridge bundles (BUILD-06), with `ligatures=false` to turn
its ligatures off (SETTINGS-10); without one, the system shall
use JetBrains Mono (BUILD-06), then PT Mono, then SF Mono, then Menlo, then the
system monospaced font, at 15
points, with ligatures on.

#### `SETTINGS-02`
When `config.kdl` changes, the system shall apply it to every tab within two
seconds.

#### `SETTINGS-03`
If `config.kdl` doesn't read cleanly, then the system shall keep the settings it
had and show the error, with its line, on the settings page.

#### `SETTINGS-04`
The system shall show settings in a card over the terminal, centered where
search opens, with the terminal in view around it so a change shows as it's
made, its filter taking the keyboard, closed by ⌘,, Escape, or its ×, listing each setting
with a control that changes it (the list of fonts SETTINGS-11 offers, a
stepper for the font size, a slider for the interface scale that stops at each
tenth, a switch for ligatures while SETTINGS-10 shows it, a stepper for how much
the active pane is highlighted, a switch for the calendar, a field for the editor's command), and the line in `config.kdl`
that set it (or Default), with an Edit config.kdl button and the file's path.
While `config.kdl` doesn't read cleanly (SETTINGS-03), the controls shall be
disabled.

#### `SETTINGS-05`
When the user edits `config.kdl` and it doesn't exist, the system shall write it
first from a template that sets every setting to its default, without comments,
its nodes and each node's properties in alphabetical order.

#### `SETTINGS-06`
When the user chooses Settings… with no window open, the system shall open
`config.kdl` itself.

#### `SETTINGS-07`
When the settings page opens, the system shall put the keyboard in its filter.
When the user types in it, the system shall list only the settings whose name,
value, or source holds every word typed.

#### `SETTINGS-08`
When the user changes a setting on the settings page, the system shall write it
into `config.kdl` by replacing that setting's top-level line, dropping any
repeats of it, or uncommenting a commented-out line for it, or adding a line in
alphabetical order among the top-level nodes, its properties in alphabetical
order, leaving every other line as it was, and apply it at once. A value set back
to its default shall stay written. When there is no `config.kdl`, the system
shall start from the template (SETTINGS-05).

#### `SETTINGS-09`
The system shall size everything outside the terminal panes, the sidebar's tab
titles and the side panel's text, at `interface scale=<ratio>` of the terminal's
font size as it stands, 1.2 without one, between 0.5 and 2, and kept between 10
and 32 points; the rest of each tab's row scales with its title, as do the calendar
button (CALENDAR-11) and the keys shown over the terminal's corners (UX-01).

#### `SETTINGS-10`
While the terminal font joins characters into ligatures (such as `->` and `!=`
drawn as one glyph), the system shall show a Ligatures switch on the settings
page, on unless `config.kdl`'s font line says `ligatures=false`. While they're
off, the system shall draw each character apart, in every face the terminal
uses.

#### `SETTINGS-11`
The system shall offer a short list of terminal fonts rather than every
monospaced face on the Mac: JetBrains Mono, the default, and Fira Code, which
come with Bridge (BUILD-06); PT Mono and Menlo, which come with macOS; and Cascadia Code, IBM
Plex Mono, Source Code Pro, Iosevka, Hack, and Monaspace Neon once installed.
Each shall show why it's offered in a phrase of one line that describes the font
as it is, its maker and year, where it comes from,
whether it has ligatures, and a few lines of terminal text drawn in it as the
terminal would draw them, ligatures on or off as SETTINGS-10 sets them. A font `config.kdl` names that isn't on the list shall
also be listed, so it stays chosen. The settings page shall show only the font in
use until the user asks to change it, then the list; choosing a font, or Escape,
shall fold the list again.

#### `SETTINGS-12`
The system shall open ⌘-clicked files (TAB-13) with `editor "<command>"`, run
with the login shell's environment and the file as its last argument, written
`path:line:column` as far as they are known. Without one, or with a blank one,
the command is `code --goto`, VS Code's, which the system shall find in VS Code
itself when it isn't on the PATH.

#### `SETTINGS-13`
The system shall highlight a split tab's focused pane (TAB-19) as
`active-pane highlight=<ratio>` says: how far its background goes toward the
text's color, from 0, which turns the highlight off, to 0.2, and 0.06 without
one.

### `ZELLIJ`
The bundled zellij

#### `ZELLIJ-01`
The system shall bundle zellij's latest official release for the Mac's
architecture, prereleases left out, downloaded by `scripts/fetch-zellij.sh` into
`.build/zellij` when it isn't the copy already there, and refused when it
doesn't match the release's published checksum. If GitHub can't be reached, then
the build shall use the copy already there, and fail when there is none. Where
`$BRIDGE_ZELLIJ` is set, the build shall bundle that binary instead.

#### `ZELLIJ-02`
The system shall run `$BRIDGE_ZELLIJ` when it names an executable, else the
bundled zellij, else the first `zellij` on the login shell's PATH, then in
`~/.local/bin`, `~/.cargo/bin`, `/opt/homebrew/bin`, and `/usr/local/bin`.

#### `ZELLIJ-03`
The system shall attach each tab with `attach --create <session> options
--on-force-close detach --bars-hidden-on-start all --hidden-bars-notification
false --pane-frames false --mode-hints-when-bars-hidden false --mouse-hover-tips
false`, so the bars are hidden, zellij shows no hints (neither a mode's keys nor
help text under the pointer), and split panes are divided by a line with no
title.

#### `ZELLIJ-04`
The system shall offer no control that shows zellij's bars, since zellij 0.46
misplaces bars shown after a tab with split panes was resized.

#### `ZELLIJ-05`
The system shall start zellij with the user's login shell environment, without
the variables that describe the shell that answered, and with the tab's
`BRIDGE_TAB_ID`. If the login shell hasn't answered within six seconds, then the
system shall use the environment Bridge was launched with.

#### `ZELLIJ-06`
If no zellij is found, then the system shall say so in the window, naming
`just install` and `BRIDGE_ZELLIJ`.

#### `ZELLIJ-07`
The system shall start each new tab's session locked, so every key reaches the
program in the pane, Ctrl+G included, and Option+G unlocks zellij's own keys: at launch it shall
write a keys preset to its state folder from zellij's default preset (`zellij
setup --dump-keybinds default`), with each way back to Normal mode pointed at
Locked, except the one in Locked, zellij's Ctrl+G moved to Option+G, and the keys
the system finds text with (SHORTCUT-13) added, and attach new sessions with `--default-mode
locked --keybinds-preset <that file>`. If zellij can't dump its default preset,
tabs shall start as the user's zellij config says.

### `BEACON`
beacon on tabs

#### `BEACON-01`
The system shall read beacon's state from `$BEACON_DATA_DIR/state`, else
`$XDG_STATE_HOME/beacon/state`, else `~/.local/state/beacon/state`, and never
write to it.

#### `BEACON-02`
The system shall match a beacon session to a tab by the terminal beacon recorded
for it (the newest record per terminal), the `claude` process on that terminal,
and that process's `BRIDGE_TAB_ID`, or its `ZELLIJ_SESSION_NAME` where that is
one of the channel's sessions.

#### `BEACON-03`
While a tab runs a beacon session, the system shall show beacon's lead glyph,
project, and task on the tab, and a status dot in beacon's color for idle,
working, or blocked.

#### `BEACON-04`
While a tab runs more than one beacon session, the system shall show the most
urgent, the newest on a tie, and how many others there are.

#### `BEACON-05`
The system shall badge its Dock icon with the number of blocked tabs across the
open workspaces.

#### `BEACON-06`
When a tab turns blocked while Bridge isn't the active app, the system shall
request the user's attention.

#### `BEACON-07`
If beacon's state directory doesn't exist, then the system shall treat every tab
as having no beacon state (TAB-09).

#### `BEACON-08`
While a tab's beacon session is working or blocked, the system shall pulse its
status dot, at the same speed for both, unless the user has asked for reduced
motion.

### `EVENTS`
bridge.ai events

#### `EVENTS-01`
The system shall list, under Recent events at the bottom of the session page
(SESSION-01), the events announced by the sessions of the selected tab's agents,
newest first, grouped by day, each with its age. Until the first read of the
transcripts finishes, the list shall say it's loading rather than that there are
no events.

#### `EVENTS-02`
The system shall treat as an event only a line that starts with
`codes.bridgeai.<plugin>/<entity>.<event>` and carries either nothing more or one
space and a JSON object.

#### `EVENTS-03`
The system shall show each event with its publisher in the publisher's color, its
`<entity>.<event>`, its body syntax-highlighted, and each listener that replied
or failed.

#### `EVENTS-04`
When the user opens an event, the system shall show a page drawn as one line from
the session that announced it, through the event, to each listener: the session's
project, task, branch, folder, and the command that announced the event; each
body field with the registry's description of it; and each listener with the
registry's reason, its reply, the hook that replied, how long it took, and
whether it failed. When the user clicks a URL in a body field, the system shall
open it in the browser.

#### `EVENTS-05`
Where the registry names a listener that left no reply, the system shall draw it
dashed and say that it may have acted silently or not be installed.

#### `EVENTS-06`
When the user chooses Go to tab on an event's page, the system shall bring the
tab's window forward and select the tab; for a session in no Bridge tab, the page
shall offer Show transcript instead.

#### `EVENTS-07`
The system shall read the registry from the published `events.json`, cached in
the state folder and fetched again when the cache is more than an hour old.

#### `EVENTS-08`
The system shall color each plugin the same wherever it appears, as publisher or
listener.

#### `EVENTS-09`
When an event arrives while the list shows, the system shall highlight it
briefly, unless the user has asked for reduced motion.

#### `EVENTS-10`
The system shall list the events of the last 24 hours, up to the newest 600.

#### `EVENTS-11`
The system shall take events live from rig's relay file, and shall not
watch any agent tool's transcript folders.

#### `EVENTS-12`
The system shall label each event with the tool its session ran (`claude`,
`codex`, or `grok`), in that tool's brand color as rig's `theme.yml` defines it:
Claude `#d97757`, Codex `#8b93ff`, Grok `#ffffff`.

#### `EVENTS-13`
When the user opens an event, the system shall read that session's own record,
and only that, for the replies: Claude Code's hook attachments for the tool call
(the hooks that printed), Grok Build's hook runs after the call (every plugin
hook, its status and time), and nothing for Codex until its record of hooks is
known.

#### `EVENTS-14`
The system shall read Claude Code's records under `$CLAUDE_CONFIG_DIR/projects`,
else `~/.claude/projects`; Codex's under `$CODEX_HOME/sessions`, else
`~/.codex/sessions`; and Grok Build's under `$GROK_HOME/sessions`, else
`~/.grok/sessions`.

### `BUILD`
Builds and channels

#### `BUILD-01`
The system shall build `build/Bridge.app` with `scripts/bundle.sh`: the app, the
bundled zellij, and the icon, with bundle id `codes.bridgeai.bridge`,
`BridgeChannel` set to `release`, the calendar usage description macOS shows
when it asks for access (CALENDAR-02), and an ad-hoc signature, so it runs and
pins in the Dock.

#### `BUILD-02`
Where `scripts/bundle.sh` is given `--dev`, the system shall build
`build/Bridge Dev.app` instead: bundle id `codes.bridgeai.bridge.dev`, named
Bridge Dev, `BridgeChannel` set to `dev`, and an icon with a DEV band.

#### `BUILD-03`
The system shall take its channel from the app's `BridgeChannel`, treating a
missing one as dev, and from it its app name, its state folder, and its session
prefix.

#### `BUILD-04`
While running as Bridge Dev, the system shall answer the distributed notification
`codes.bridgeai.bridge.dev.debug`, carrying an `action`, by driving and
photographing its front window; the release build shall not listen.

#### `BUILD-05`
While running as Bridge Dev, the system shall mark every window in its icon's
orange: a border around the window, a striped band along the terminal card's top
edge with a DEV label, a sidebar and gutters washed with the orange, and `DEV · `
before the window's title. The release build shall show none of it.

#### `BUILD-06`
The system shall bundle JetBrains Mono (regular, bold, italic, and bold italic)
and Fira Code (regular and bold) from `fonts/`, each with its license, available
to Bridge alone, so the settings page's font menu offers them whether or not
they're installed.

#### `BUILD-07`
The system shall show macOS's About panel from the app menu's About item, with
the version, an Acknowledgements section crediting zellij, SwiftTerm, zoxide,
and beacon, each with what it does for Bridge, and a line naming its
author, Chris Peterson, each name a link to its project's page, the author's to
https://github.com/chris-peterson.
