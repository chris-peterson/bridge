# Using Bridge

Everything Bridge does, for looking things up. To see it in motion first, take the
[tour](tour.md).

## Tabs

Each tab is its own zellij session. A new tab (⌘T) opens at the end of the
list, in the folder the current tab's focused pane is in. A tab ends when its session does:
`exit` in its last pane closes it, and so does ⌘W, which asks first only while
an agent is running in the tab. ⇧⌘T reopens the last tab you closed, its panes
back in their folders (the programs in them don't come back), up to ten back.
Closing a window's only tab closes the window, as in a browser, and ⇧⌘T brings
back both. Bridge keeps running until you quit it.

Inside a tab, every key goes to the program in it: a new tab's zellij starts
locked, so Ctrl keys reach the shell and Claude Code (Ctrl+G opens a Claude Code
prompt in your editor). Press Option+G to unlock
zellij's own keys (Ctrl+P for panes, Ctrl+T for its tabs, and so on); each
returns to locked when it's done. Tabs opened before this change keep zellij's
usual keys until they're closed. Option is sent as Meta.

A tab shows what's running in it. With beacon, that's the Claude Code session's
project and task; without, the focused pane's title and folder.

- **Rename** a tab with F2, or by double-clicking it: its [session page](using.md?id=the-session-page)
  opens with the name ready to type over. Give it a subtitle there too. Return
  keeps what you typed; clear a field to go back to what the tab showed on its own.
- **Reorder** tabs by dragging them.
- **Duplicate** or **close** any tab by right-clicking it. A duplicate opens just
  below the tab, in the same folder, as a fresh shell.
- **Split** the focused pane with ⌘D (right) or ⇧⌘D (down). The new pane opens
  in the same folder. The panes you aren't in have [dimmed text](settings.md?id=inactive-panes),
  and pressing the tab's own number again moves to its next pane: ⌘2 goes to tab 2,
  and ⌘2 again goes on from there. Moving between panes from the keyboard shows which
  one you land on (`⌘2 beacon 2 of 3`).
- **Resize** panes by dragging the divider between them, or with ⌃⌘ and an arrow,
  which moves the focused pane's divider that way. Double-click a divider to give
  both sides the same room.
- **Open a file** a program printed by ⌘-clicking its path, such as the title of
  a diff in revdiff. It opens in VS Code, or the
  [editor you set](settings.md?id=editor), at the line for a path like `src/main.swift:12`. The path needs a slash in it: a bare `main.swift` isn't
  a link. ⌘-clicking a URL opens your browser.
- **Drop a file or folder** from Finder on a pane to put its full path there,
  escaped for the shell. The pane takes the focus, so you can keep typing.

If you detach inside a tab (zellij's own detach), the tab shows "detached" and
Return reattaches it. If you quit zellij inside a tab, the tab closes; in a
workspace's last tab, `exit` closes the window too.

## The sidebar

Pin the sidebar beside the terminal, or hide it, with ⌘/ or the button at its
top right: a sidebar symbol while it's pinned, a pin while it isn't. Hidden, it leaves a thin rail on the left edge with
each tab's number, the one that goes with ⌘, in a box where the tab was. The box is
gray unless beacon says that session is working (orange) or blocked (filled red), so
a session that needs you still shows, and so does the key that takes you there. Rest
the pointer on the rail and the sidebar slides in over the terminal, each tab level
with its number. The tab you're in has a slate blue outline, open to the terminal, whether
the sidebar shows or not. The window's close, minimize, and zoom buttons stay where
they are, with the workspace's name beside them, in a strip above the terminal that
goes away in full screen.

- Hold ⌘ to see each tab's shortcut, on its row or on the rail.
- Move the pointer into the sidebar, or hold ⌘, and **New tab** shows just below the last tab. It opens a new tab, as does double-clicking
  empty sidebar space.
- Drag the pinned sidebar's edge to make it wider or narrower, or double-click it
  to fit the longest tab.
- Switching tabs from the keyboard, or closing the one you're in, shows where you
  landed, in the middle of the terminal beside the sidebar (`⌘1 beacon`), for a
  moment; a hidden sidebar stays hidden.

The sidebar has no other buttons. ⌘, opens [settings](settings.md). Once it's
turned on, the [calendar](using.md?id=the-calendar) opens with ⌘J or from the
terminal's top right corner.

In full screen, push the pointer to the top of the screen and a large **Exit
Full Screen** button drops in below the menu bar.

## Keys

Hold ⌘ and each control shows its own key. A key that isn't listed here goes to
the tab. Escape closes Exposé, search, settings, and the side panel when
one has the keyboard.

### Tabs and workspaces

| Keys | Does |
|:---|:---|
| ⌘1 … ⌘9 | Tabs 1–9 |
| ⌘1 ⌘0, ⌘1 ⌘2, … | Tabs past nine: the second digit within half a second, ⌘ held |
| ⌘↑ / ⌘↓, ⇧⌘[ / ⇧⌘], ⌃⇧Tab / ⌃Tab | Previous / next tab, wrapping at the ends |
| ⌘T | New tab, at the end, in the current tab's folder |
| ⌘W | Close the tab |
| ⇧⌘T | Reopen the last tab closed, with its window if that closed too |
| F2 | Rename the tab, on its session page |
| ⌘R | Rename the workspace, the window and all its tabs |
| ⌘N | New workspace, in a new window |

### Panes

| Keys | Does |
|:---|:---|
| ⌘D / ⇧⌘D | Split the focused pane right / down, in its folder |
| The tab's own number, such as ⌘2 in tab 2 | Next pane, going around |
| ⌘[ / ⌘] | Previous / next pane, or the previous / next tab when this one isn't split |
| ⌥⌘ arrows | The pane in that direction |
| ⌃⌘ arrows | Move the focused pane's divider in that direction |
| ⌘K | Clear the focused pane and its scrollback |
| ⌘F | Find text in the focused pane and its scrollback; `/` does too while you're scrolled back |
| Return or ⌘G / ⇧Return or ⇧⌘G | While finding: the match above / below |

### Finding and showing

| Keys | Does |
|:---|:---|
| ⌘P or F1 | Search tabs, directories, pages, and commands |
| ⇧⌘P | Search commands |
| ⌘\` | Exposé: every open tab at once |
| ⌘I | Show or hide the session page |
| ⌘J | Show or hide the calendar |
| ⌘/ | Pin or hide the sidebar |
| ⌘, | Show or hide settings |

### Size and quitting

| Keys | Does |
|:---|:---|
| ⌘= / ⌘- / ⌘0 | Bigger / smaller / back to config.kdl's sizes: the terminal, the sidebar's tabs, and the side panel |
| ⌘Q | Quit, leaving every session running |

The size you pick with ⌘= and ⌘- lasts until ⌘0 or quitting; `config.kdl`
keeps the sizes Bridge starts at.

## Exposé

⌘\` covers the window with every tab of every open workspace at once, each a live
picture of its terminal with its panes. They run left to right, then down, in the
sidebar's order, grouped by workspace with the window you're in first, and are as
large as fit. The tab you're in is highlighted. The arrows (Tab and ⇧Tab too) move
the highlight, as does pointing at another picture, and Return or a click goes to
the tab, bringing its window forward. Type to narrow the pictures to the tabs search would find.
The ⌘ number under a picture goes to that tab as it does anywhere; past nine
tabs, ⌘1 holds Exposé open on tab 1 for half a second in case ⌘0 follows.
Escape, ⌘\` again, or a click outside the pictures puts it away. It takes ⌘\` from
macOS's next-window key: Exposé reaches every workspace's tabs instead.

## Searching tabs

⌘P, or F1, opens tab search over the terminal, listing every tab: the window you're in
first, then your other windows, then closed workspaces. Type and it narrows
to tabs whose name, folder, workspace, or beacon project and task hold every
word. Below those come tabs found only through an event one of their sessions
announced (its key, body, or a reply), each showing that event and how long ago
it was. With nothing typed, the tab you were in before this one is
highlighted, so ⌘P then Return goes back to it; otherwise the first result is,
so Return goes straight to it. ↑ and ↓ move, and Escape closes the search.
Choosing a tab in a closed workspace reopens it. Right-click a tab for **Go to
Existing Tab** (Return) or **New Tab** (⌘T), which opens another in the same
folder.

Once something is typed, folders zoxide knows follow the tabs (Return opens a
new tab there), then the menu bar's commands. Session, Calendar, and Settings
sit beneath a line at the bottom, in view however far the list scrolls. ⇧⌘P
searches the commands alone.

## The session page

⌘I, or double-clicking a tab, shows the tab you're in: its name and subtitle,
which you can type over, then its workspace, zellij session, and folder, then each agent running in its
panes. For an agent beacon tracks, you see its project, task, and session id.
For one rig launched, you see what rig loaded, written the way rig's launch
banner writes it (`base + web + spec`). You also see the pins it loads, and a
warning when a pin's checkout is the one the session is working in, since the
session then runs on the files it edits. Below them, **Recent events** lists
the [events](beacon-and-events.md?id=events) those agents announced in the last
day; click one for its page. The page follows you as you switch tabs. ⌘I leaves
the keyboard in the terminal; a double-click puts it in the name field. The panel is wide enough for a session id to sit
on one line.

The copy icon after the zellij session, the folder, a session id, or a process
id copies it, and turns into a green check to say it did.

## The calendar

⌘J, or the calendar button in the terminal's top right corner, lists the day's
meetings from every account the Calendar app syncs, Exchange included. A
meeting with a Zoom link gets a **Join** button from 5 minutes before it starts
until 3 minutes after, then **Join late** until it ends. The meeting under way, or the next one, is marked, each
one still to come today says how soon it starts, and the arrows step to other days. Today opens scrolled past the meetings
that have ended, so the top of the page is what's coming up; scroll up to see
them and the all-day events. The keyboard stays in the terminal.

You don't need the page open to catch a meeting. When a Join button appears,
Bridge bounces its Dock icon if it's in the background, and the calendar button
counts down to it (`in 3 min`) until you open the page. If the meeting starts and
you haven't joined from Bridge, the calendar opens by itself, once, with the meeting
lit up. Your keyboard stays where it was.

The calendar is off until `config.kdl` holds `calendar true`
([settings](settings.md?id=calendar)). The first time the page opens, macOS asks whether
Bridge can access your calendars; reading them takes **Full Access**, which
macOS also extends to whatever runs in Bridge's tabs. To get an Exchange or
Microsoft 365 calendar here, add the account under System Settings › Internet
Accounts and turn on Calendars for it.

## Workspaces

A workspace is a window with its own tabs, one per project or piece of work, the
way VS Code keeps a window per folder. ⌘N opens a new one. ⌘1–9 and ⌘↑/⌘↓ move
within the window you're in.

While more than one workspace window is open, or once you've named it, each
sidebar shows its workspace's name beside the traffic lights, above the tabs. Until you name a workspace, Bridge
numbers it: a lone workspace is Workspace 1, and ⌘N opens Workspace 2 beside it.
Press ⌘R to rename it, or double-click the name; F2 renames the tab you're in instead. `⌘R` shows beside the name when the pointer is there or you hold ⌘ (**Add a name**, before it has one), and a click on it does the same;
renaming it to nothing numbers it again.

Closing a workspace's window doesn't ask, and doesn't end anything: its sessions
keep running, and the Workspace menu and the Dock menu list it under Closed;
choosing it reopens the window with its tabs. The exception is a lone shell, one
tab with no agent (Claude Code, Codex, or Grok Build) running in it, which closes
for good, as a terminal window does. So does a workspace whose last tab ends or
is closed.

Closing the last window leaves Bridge running, however you close it; only ⌘Q
quits. With no window open, ⌘T opens a new one and ⇧⌘T brings back one that closed
with its only tab. Clicking its Dock icon reopens the workspace you closed most recently, or a
new one.

## Quitting leaves sessions running

⌘Q doesn't ask. Every client detaches and every session keeps running, Claude
Code included. The next launch reopens every workspace that was open and
reattaches its tabs, in order, with the same tab selected.

The one exception is a lone shell: with a single tab across every workspace,
closed ones included, and no agent running in it, quitting ends it and
cleans up, and the next launch starts with one new workspace. To end a
session yourself, close its tab with ⌘W, or `exit` its last pane.

After a reboot a session is no longer running, but zellij saved it:
reattaching brings back its layout, with each command pane waiting for Enter to
run again. Logging out or shutting down never ends a session itself, a lone
shell's included.

If Bridge crashes, the next launch restores as if you had quit, since
Bridge saves its state on every change. Any of Bridge's sessions still running
that no workspace claims comes back as a tab in the front window.
