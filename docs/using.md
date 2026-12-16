# Using Bridge

## Tabs

Each tab is its own zellij session. A new tab (⌘T) opens beside the one you're
in, in the folder its focused pane is in. Closing a tab (⌘W) ends its session
after you confirm. Inside a tab everything is zellij's, with your own
`~/.config/zellij`: Ctrl-key modes, panes, floating panes, Alt bindings. Option
is sent as Meta so the Alt bindings work.

A tab shows what's running in it. With beacon, that's the Claude Code session's
project and task; without, the focused pane's title and folder.

- **Rename** a tab by double-clicking it; clear the name to go back to the
  pane's title.
- **Reorder** tabs by dragging them, or with Move Up and Move Down on the
  right-click menu, which also copies the tab's zellij session name.
- **Split** the focused pane with ⌘D (right) or ⇧⌘D (down). The new pane opens
  in the same folder.

If you detach inside a tab (zellij's own detach), the tab shows "detached" and
Return reattaches it. If you quit zellij inside a tab, the tab closes; in a
workspace's last tab, `exit` closes the window.

## The sidebar

Pin the sidebar beside the terminal, or hide it with ⌘/ or the sidebar button
at the bottom of the sidebar. Hidden, it leaves a thin rail on the left edge with a tick
for each tab, gray unless beacon says that session is working or blocked, so a
session that needs you still shows. Rest the pointer on the rail and the sidebar
slides in over the terminal; rest it in the top-left corner and the window's
close, minimize, and zoom buttons come back on their own.

- Hold ⌘ to see each tab's shortcut.
- With the pointer in the sidebar, a **New tab** row appears under the last tab.
  Double-clicking empty sidebar space opens one too.
- Drag the pinned sidebar's edge to make it wider or narrower.
- With the sidebar hidden, switching tabs from the keyboard flashes it open, so
  you see where you landed.

The two buttons beside the sidebar button open the [events
panel](beacon-and-events.md#events) and [settings](settings.md).

## Keys

| Keys | Does |
|:---|:---|
| ⌘1 … ⌘9 | Tabs 1–9 |
| ⇧⌘1 … ⇧⌘9 | Tabs 10–18 |
| ⌘↑ / ⌘↓ | Previous / next tab, wrapping at the ends |
| ⌘T | New tab, beside the current one, in its folder |
| ⌘W | Close the tab, ending its session, after confirming |
| ⌘D / ⇧⌘D | Split the focused pane right / down, in its folder |
| ⌘/ | Pin or hide the sidebar |
| ⌘. | Show or hide the events panel |
| ⌘, | Show or hide settings |
| ⌘N | New workspace, in a new window |
| ⇧⌘W | Close the workspace: hibernate or discard it |
| ⌘` | Next workspace window |
| ⌘Q | Hibernate or discard everything |

Every other key goes to the tab, so zellij's own bindings work.

## Workspaces

A workspace is a window with its own tabs, one per project or piece of work, the
way VS Code keeps a window per folder. ⌘N opens a new one. ⌘1–9 and ⌘↑/⌘↓ move
within the window you're in.

While more than one workspace window is open, each sidebar shows its
workspace's name beside the traffic lights. Until you name a workspace, Bridge
names it after the project most of its tabs are on, as beacon reports it, so a
new window picks up a name once its first Claude Code session starts.
Double-click the name, or use **Workspace › Rename Workspace…**, to rename it;
renaming it to nothing hands the name back to Bridge.

Closing a workspace's window asks the same question as quitting, for that
workspace alone, unless all it holds is one tab with no agent (Claude Code,
Codex, or Grok Build) running in it; that closes without asking, as a terminal
window does. Quitting with only that one tab hibernates it without asking.
Otherwise:

- **Hibernate** closes the window and leaves its sessions running. The
  Workspace menu and the Dock menu list it under Hibernated; choosing it reopens
  the window with its tabs.
- **Discard** ends its sessions and forgets the workspace.

Closing the last window leaves Bridge running. Clicking its Dock icon reopens
the workspace you hibernated most recently, or a new one.

## Quitting: hibernate or discard

| Choice | Sessions | Next launch |
|:---|:---|:---|
| **Hibernate** (default) | Every client detaches; every session keeps running, Claude Code included | Reopens every workspace that was open and reattaches its tabs, in order, with the same tab selected |
| **Discard** | Every one of Bridge's sessions, in every workspace, hibernated ones included, is ended and its saved layout deleted | One new workspace |

After a reboot a hibernated session is no longer running, but zellij saved it:
reattaching brings back its layout, with each command pane waiting for Enter to
run again. Logging out or shutting down hibernates without asking.

If Bridge crashes, the next launch restores as if you had hibernated, since
Bridge saves its state on every change. Any of Bridge's sessions still running
that no workspace claims comes back as a tab in the front window.
