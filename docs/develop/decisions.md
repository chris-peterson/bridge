# Decisions

Why Bridge is built the way it is. Each entry says what was decided, what it was
weighed against, and what would reopen it. The requirements these decisions
produce are in [the spec](/SPEC.md).

## UX tenets

**Decided:** these tenets settle a UI question before taste does. The
[tour](../tour.md) shows each one to users.

- **Minimize distractions.** Color belongs to a session's state, so the loudest
  thing on screen is the session that wants you. Nothing covers the terminal
  unasked, and a control that isn't needed stays out of sight.
- **Minimize keystrokes.** A view that opens is ready to type in: the keyboard
  lands where the next keystroke goes, such as a page's filter or the terminal,
  so nobody has to click into it first. A list someone has to scan gets a filter
  at its top, and that filter takes the keyboard when the list opens. Searching
  beats scrolling once a list grows past a screen, and a filter costs nothing
  while it's short.
- **Minimize reliance on the mouse.** A hint names its shortcut, so the next time
  takes a key rather than the pointer. Holding ⌘ shows each control's key beside
  it, in every state the control has: the sidebar's button shows `⌘/` while the
  sidebar is pinned and a pill with a pin does while it's hidden, the calendar's button
  comes into its corner with `⌘J`, and an open page's × shows its key. Holding ⌘
  is how the keyboard is learned, so a control that hides when unpinned still
  answers it.
- **Intuitive behaviors.** A key does what the Mac and the browser already taught
  ("The ⌘ keys follow the Mac's", below), and an action that looks final leaves a
  way back: ⇧⌘T reopens a closed tab, and quitting leaves agents running.

These come before the look of a thing: when a layout fights one of them, the
layout gives way.

**Reopen when** a view has nothing to type into or search, and forcing a field
on it would cost more than it saves.

## Terminal and zellij

### One zellij session per tab

**Decided:** each tab is a zellij client attached to its own session.

A tab inherits everything zellij does (panes, layouts, floating panes,
resurrection) without Bridge building any of it, and it outlives Bridge the way
a session outlives its client, which is what makes closing and quitting cheap. The
alternative, one zellij session with Bridge's tabs mapped to zellij's tabs,
would tie every tab to one server's lifetime and make reordering, closing, and
discarding tabs a matter of steering zellij's own tab bar.

### SwiftTerm draws the terminal, for now

**Decided:** keep [SwiftTerm](https://github.com/migueldeicaza/SwiftTerm) as the
terminal emulator, and keep it behind `TabSession` so it can be swapped.

zellij is a terminal program, so every tab needs an emulator inside Bridge to
draw it. The other candidate is Ghostty's core, libghostty, embedded in place of
SwiftTerm, with zellij running in it the same way.

| | SwiftTerm | Embedded Ghostty |
|:---|:---|:---|
| Getting it | One SwiftPM dependency, pure Swift | Building Ghostty's Zig core into a framework, or a community Swift package wrapping it |
| API | Stable and public | Ghostty's docs describe the embedding API as used mainly by Ghostty's own macOS app and not yet stable for general embedding |
| Drawing | CPU, with CoreText | GPU, with Metal: faster and more faithful under heavy output |
| Features | Solid VT support, fewer extras | Ghostty's full set: the kitty graphics protocol, ligatures, its font rendering, the user's Ghostty config and themes |
| Overlap | None | Ghostty's own tabs and splits go unused, since zellij and the sidebar own those jobs |

Bridge's value is the sidebar, workspaces, beacon, and events, not the
emulator, and the emulator is confined to one class. Swapping it later means
putting `TabSession`'s view behind a small interface and writing a Ghostty
version of it, not a rewrite.

**Reopen when** libghostty's embedding API is declared stable, or SwiftTerm's
rendering becomes the limit (heavy output, graphics in a pane, font fidelity).

### zellij's latest release, with its bars hidden

**Decided:** bundle zellij's latest official release, downloaded by
`scripts/fetch-zellij.sh`, and start every session with zellij's tab and status
bars hidden, offering no control to show them.

Bridge first built zellij from a local checkout, which pinned the exact commit
it drove but left keeping that commit current to the user, and asked for Rust
and a ten-minute build. Each build now takes whatever release is latest, so
there is no version in this repo to bump. The cost is that zellij can change
under Bridge between two builds; `BRIDGE_ZELLIJ` bundles another binary if a
release breaks something. The download is checked against the checksum published
with the release, which catches a damaged file rather than a compromised
release.

The sidebar already names each tab, so zellij's bars repeat it. Bridge offers no
bar toggle because zellij 0.46 misplaces the bars of a tab with split panes when
they're shown after the tab was resized while hidden: both bars land at the
bottom, and nothing short of a new tab recovers it. zellij's main branch has a
fix (zellij-org/zellij#6077), not yet in a release.

Pane frames are off as well. A frame's title is whatever the pane's program
sets, which for a shell is `user@host:~`, repeated over every pane of a split;
without frames, a one-column divider separates the panes and its color marks
the focused one, along with [the others being dimmed](#inactive-panes-are-dimmed-by-zellij).

zellij's hints are off too: the mode's keys it showed in a corner while a mode
was on, and the help text that followed the pointer over panes. Both drew the
eye away from the terminal far more often than anyone needed them.

**Reopen when** a zellij release fixes the bar placement, or one breaks Bridge
often enough that a pinned version is less work.

### ⌘-click opens files in your editor

**Decided:** Bridge finds the file a ⌘-clicked path names, and opens it with the
command `config.kdl`'s `editor` names, VS Code's `code --goto` by default.
SwiftTerm still finds the paths and the URLs, and still opens the URLs.

Left to itself, SwiftTerm looks for a relative path in Bridge's own folder, `/`,
since a pane's directory never reaches it through zellij. Every path a diff or a
compiler printed was "Link blocked", and so was every slash command, which has a
path's shape. Bridge asks zellij for the focused pane's directory, then looks up
to the repository's root, where git's paths start. What names nothing is not a
link: no underline, no alert.

A command rather than an application's name, because only a command can be told a
line, and `path:line:column` as its last argument, because `code --goto`,
`cursor --goto`, `zed`, and `subl` all read it. An editor that wants another
shape takes a script of the user's own. VS Code also has `vscode://file` URLs,
but asks about each one; a file's default application would run a script.

zellij underlines paths too, under the pointer without ⌘, slash commands
included, from its bundled `link` plugin. Only zellij's config file can turn that
off, not an option Bridge can pass, and Bridge leaves that file to its owner.

**Reopen when** a common editor can't take `path:line:column`, or one that runs
in the terminal is wanted, which would need a pane to run in.

### A dropped file is its path, pasted into the pane under the pointer

**Decided:** dropping a file on a tab pastes its full path, escaped with
backslashes, into the pane it lands on, and that pane takes the focus.

Bridge can only send a pane's program text, so the path can't carry a hyperlink
of its own; ⌘-click finds it as it finds any other path. SwiftTerm ends a path
at a backslash, so Bridge reads escaped words off the row itself. A click works
anywhere on one, but SwiftTerm's underline stops at the first backslash.
Quoting the path instead was passed over: SwiftTerm still cuts some quoted
paths short, and Terminal.app and iTerm2 use backslashes.

zellij pastes by pane id, but its `focus-pane-id` moves only the focus of the
command that runs it, not that of the client showing the tab. So Bridge sends
the client a click on the pane when it isn't focused. zellij keeps the press
from the program there but passes on the release, as it does for a real click.

**Reopen when** zellij can move an attached client's focus to a pane by its id,
or SwiftTerm lets Bridge say what a link covers.

## Tabs, workspaces, and windows

### A workspace is a window

**Decided:** workspaces, one window each, in one running app, as VS Code keeps a
window per folder.

The alternative was profiles: a second copy of the app with its own tabs, chosen
by an environment variable. Workspaces give the same separation with one Dock
icon, one badge, and one place to quit from, and a workspace can be closed and
reopened without its sessions stopping.

### A workspace is numbered until you name it

**Decided:** a workspace the user hasn't named is `Workspace <n>`: `Workspace 1`
while it's the only one, and ⌘N's new one the lowest number free. Bridge no
longer names a workspace after the beacon project most of its tabs are on.

Most of the time there's one workspace, and its name isn't shown at all; the
name matters only once a second window opens, to tell the two apart. Naming
after the project changed the name under the user as tabs' sessions came and
went, gave the first workspace a project name and the second a number, and
numbered a repeated project (`bridge 2`) in a way that read like a workspace
count. A number that stays put, plus the rename the user can always give, is
less to keep track of.

**Reopen when** windows with unnamed workspaces are routinely hard to tell
apart and renaming them is the step people skip.

### ⌘W closes a tab, and ⇧⌘T brings it back

**Decided:** ⌘W closes the selected tab, asking first only while an agent runs
in it. The session ends with `kill-session`, which keeps zellij's resurrection
data, and ⇧⌘T reopens it with its panes in their folders, up to ten back per
workspace. A window's only tab takes the window with it, and ⇧⌘T brings back both.
The closed sessions are deleted when their workspace closes any other way or Bridge
quits.

⌘W used to do nothing, since a tab is a running session and ⌘W is pressed out of
habit. A dead ⌘W turned out to be the most jarring key in the app, and the
habit is the browser's: close freely, because ⇧⌘T undoes it. Resurrection makes
that undo real for a shell; an agent's process doesn't come back, which is why
closing a tab running one still asks.

⌘W on a window's only tab used to open a new tab in the old one's place, so the
window couldn't be closed from the keyboard. Quitting along with the last window,
as a terminal does and as `exit` there used to, was tried and dropped: it threw
away the tab ⇧⌘T would have brought back. So Bridge does as a browser does and
quits only on ⌘Q. zellij saves a session only now and then, so Bridge has it save
just before ending one, or a tab closed right after a `cd` reopened in the old
folder.

**Reopen when** closed tabs are wanted across a relaunch, which would mean
keeping them in `state.kdl`.

### Closing and quitting leave sessions running, without asking

**Decided:** ⌘Q and closing a workspace's window detach from its sessions without a
question. Only a lone shell (one tab, no agent in it) is ended, so a throwaway
window leaves nothing behind. There's no ⇧⌘W; a session ends when its tab is closed or
its last pane exits.

Both used to ask Hibernate or Discard. The answer was nearly always Hibernate, so
the question cost a keystroke every time and put a destructive choice one key
away from the default. Leaving a session running is cheap (a detached zellij
session) and undoable (reopen it, or close its tabs), while ending one isn't, so
the safe choice is the one taken without asking. Once it was no longer a choice,
"hibernate" stopped earning its name: a workspace is open or closed.

**Reopen when** closed workspaces pile up unused, and a way to clear them
out in one go earns its place.

### The window's place outlives its workspace

**Decided:** `state.kdl` keeps the front window's last frame and full screen at
the top level, apart from any workspace, and a fresh start writes only that
rather than deleting the file. A new window with no frame of its own opens
there when no other window is open.

The frame was only kept per workspace, so `exit` in the last tab and quitting a
lone shell, which both discard the workspace, lost it too. Every next launch
opened a default window, however the last one had been sized or which screen it
was on. A workspace's frame is the one out of full screen, so a window that was
full screen goes back to full screen and leaves it at the size it had before.

**Reopen when** a second window opening on top of the first, rather than
filling its screen, turns out to be wanted.

### Full screen has its own way out

**Decided:** in full screen, the pointer at the window's top edge drops in a
large Exit Full Screen button below the menu bar.

macOS shows the window's buttons in full screen only with its own menu-bar
reveal, and Bridge hides them along with the sidebar, so leaving full screen
took aiming at a target that often wasn't there. A wide button under the menu
bar is hard to miss, and it comes only when the pointer goes where the window's
buttons would be.

**Reopen when** macOS's own reveal is reliable enough to drop it.

## Keyboard and search

### Bridge owns ⌘, the program in the tab owns Ctrl

**Decided:** every tab's zellij session starts locked, from a keys preset Bridge
writes at launch from zellij's own default: each mode returns to Locked rather
than Normal, and Option+G is the way in. Bridge's ⌘ keys cover what zellij's modes
were needed for day to day: new tabs, splits, moving between panes (⌘[ ⌘] and
⌥⌘ arrows), clearing (⌘K), and finding text (⌘F).

zellij's default keys catch Ctrl+P, Ctrl+T, Ctrl+N, Ctrl+S, Ctrl+O, Ctrl+H,
Ctrl+B, Ctrl+G, and Ctrl+Q before the shell or Claude Code sees them, which
fought the programs Bridge exists to run: the shell and Claude Code each bind
several of them. The unlock-first preset was weighed and passed over: it
keeps Alt bindings live while locked, and with Option sent as Meta those take
Alt+F and Alt+P from the shell and Claude Code. Dumping the default preset at
launch keeps the preset in step with the bundled zellij rather than a copy that
drifts.

The way in was zellij's own Ctrl+G at first, the one Ctrl key a locked tab still
kept from its program, and Claude Code's key for writing a prompt in an editor.
Option+G is free in zellij's preset and keeps the letter.

**Reopen when** zellij's keys are wanted without unlocking often enough to cost
more than the collisions did.

### ⌘F is Bridge's field over zellij's search

**Decided:** ⌘F opens a small field over the terminal, and zellij does the
searching: Bridge sends it the text, and it highlights the matches and scrolls to
each. Bridge's preset binds a few keys of its own for this (Ctrl+Option+Shift and
F5 to F11), which Bridge sends down the tab's terminal as a keyboard would.

⌘F used to open the scrollback in the user's editor, which lost your place and the
colors for what is usually a quick look. zellij has a search mode, but draws its
field in the bars Bridge hides. Bridge can't search by itself, since its terminal
view holds only what's on screen.

- **Keys, not `zellij action`.** An action is a process of its own, which can land
  in the middle of the typing, and there is none for stepping through matches.
  zellij's own `n`, `p`, and Ctrl+C work only in the mode they're meant for: a
  Ctrl+C sent once the search had ended would reach the program. Each of Bridge's
  keys works in every mode and starts by entering search, so nothing typed in the
  field can reach the program, and a zellij release that moves its own keys
  doesn't break find. zellij reads the preset at each attach, so sessions an
  earlier Bridge started have the keys too.
- **Return goes up.** A search starts at the bottom, where the newest output is, so
  the nearest match is above. It ignores case and wraps, as a browser's does.
- **Only Escape goes back to the bottom.** Clicking a match to copy it would
  otherwise scroll it away.
- **`/` follows zellij's mode.** zellij puts a client in scroll mode while its pane
  is scrolled back, and `zellij events` streams the changes, so Bridge keeps one
  running for the tab showing and knows before the key is pressed. A pane scrolled
  while another had the focus, or left scrolled by a click out of the field, isn't
  reported, and `/` is typed there.

There's no count of matches, since zellij doesn't give one. The field can cover a
match at the right end of the terminal's top line; closing it, or going on to the
next match, uncovers it.

**Reopen when** zellij reports how many matches there are and which is current, or
where a pane is scrolled to.

### The ⌘ keys follow the Mac's

**Decided:** ⌘ and a tab's number select it, two digits past nine (⌘1 ⌘0 for tab
10), and ⇧⌘1–9 are gone; ⇧⌘[ ⇧⌘] and ⌃Tab ⌃⇧Tab move
between tabs beside ⌘↑ ⌘↓; F2 renames the tab and ⌘R the workspace; ⇧⌘P opens
search on menu commands alone; and ⌘P with nothing typed highlights the tab you
were in before, so ⌘P Return goes back.

Each tab's number is the one the sidebar shows, so no key shifts which tabs the
digits reach. Past nine, a digit that begins a two-digit number waits half a
second for the next; with nine or fewer nothing waits, and ⌘2 with twelve tabs
doesn't either, since no tab 20 exists. Lifting ⌘ ends the wait. ⌘9 as the last
tab, as browsers have it, was tried first: it left tabs 9 to the last without a
number, and with two tabs labeled them ⌘1 and ⌘9. Selecting the first digit's
tab at once and moving on when a second came was weighed and passed over: the
tab flashes by on the way. The other
keys are what browsers, Terminal, iTerm2, Finder, and VS Code already taught.
⌘[ ⌘] move between panes, as in iTerm2 and Ghostty, but in a tab that isn't split,
where those do nothing, they move between tabs. Once they reach a split tab they
stay in it, going around its panes; ⇧⌘[ ⇧⌘] always change tabs.
⌘R shows beside the workspace's name, where a pencil did: that small, next to `⌘/`,
it read as another slash. ⇧F2 renamed the workspace before, and is gone: F2 for the tab
and ⌘R for the workspace are easier to tell apart than one key with and without ⇧, and
the field F2 opens says `Tab name`.
The selected tab's own number moves to its next pane: ⌘2 ⌘2 is tab 2, then the pane
after the one it was on, with ⌘ down and one finger on one key. ⌥⌘ and a digit picked
a pane by number first, but changing modifiers between the tab's key and the pane's
was too much to do for a pane or two over. Numbering every pane among the tabs would
have made each one key away, but a split would shift the numbers of all the tabs
after it. ⌥ and a digit is the shell's. The cost falls on tab 1 with ten tabs or more, whose
number already waits for a second digit: with eleven, ⌘1 ⌘1 is tab 11, so ⌘ comes up
in between. A held key counts once, or resting on it would run on through the panes.
Moving tabs from the keyboard was left out: dragging covers it and it hasn't
been wanted.

**Reopen when** someone keeps more than eight tabs and reaches for the ones past
eight often.

### Inactive panes are dimmed by zellij

**Decided:** in a split tab, the text of every pane but the focused one is dimmed, by
an amount that is a setting. Bridge says which panes and what color, and zellij draws
it (`set-pane-color`). A large label says where the keyboard went: in the pane a key
moved to, and in the middle of the terminal for a switch of tabs or a pane closing to
leave one.

At first Bridge faded, blurred, and outlined the other panes, with a view laid over
the terminal and cut to where `list-panes` said they were. zellij draws all its
panes into one terminal, so that view couldn't know what else was there: zellij's
right-click menu lay half under it where it crossed two panes, and the shades
trailed behind a pane being dragged, since zellij doesn't announce a resize.
An outline around the active pane drawn the same way would have cut across the menu
and trailed too. A pane's colors are part of what zellij draws, so neither can happen.

Then the focused pane had a lighter background. Lighter here is also grayer, and gray
reads as disabled, so the pane with the keyboard looked like the one that was off.
Graying or darkening the other panes instead left their text at full strength, which
read as a tint more than as inactive. Dimmed text says it at a glance and is still
readable, which matters since a split is often there to watch one of them. Blur, which
only a view over the terminal can do, costs just that.

zellij can recolor only the text in a pane's default color. What a program colored
stays bright, which is fine for what it is used for: an error in a pane you're
watching is still red.

zellij has no setting for this: it marks the focused pane by the color of its frame
alone. Frames take a row or more from each pane and put a title on it, so they're off.
So Bridge dims the pane you leave on each switch, a few hundredths of a second behind,
and undims the one you go to. `list-panes` reports each pane's colors, and a session
keeps them while Bridge is closed, so Bridge goes by that rather than by what it
remembers. It takes back only the colors dimmed text can be, and the backgrounds it
once gave: any other is a program's own.

The label was small and near the top at first, for tabs alone, where it was
easy to miss. It sits where you're looking now, so it's opaque, gone in about a
second, and lets clicks through. A click on a pane shows none: the pointer is
already there. Closing the selected tab shows it however the tab closed, a click on
its × included, since the tab that takes its place isn't one you picked. A tab
closing in the background shows none: you haven't moved.

The label leads with the key that goes there, `⌘1 beacon 2 of 3`, so each switch
teaches the direct way to make it, and the count says there's more to reach with the
same key. It named the pane at first, by its folder or its program's title, but the
pane is right under it.

**Reopen when** zellij can dim inactive panes by itself.

### Tooltips say only what the window doesn't

**Decided:** a tooltip stays where it says where a click leads (a link in the About
window). Buttons have none, and a tab's cut-off text opens in place.

Most tooltips named a symbol that was already clear: Close over an ×, Copy, Previous
day. The key some of them added shows beside the button while ⌘ is held. They cost a
box over the thing being pointed at. VoiceOver still reads each button's name.

**Reopen when** a button's symbol turns out to be a guess; a better symbol comes first.

### Dividers resize panes

**Decided:** a divider between panes drags, evens out on a double-click, and moves
with ⌃⌘ and an arrow, as in iTerm2 and Ghostty.

zellij already resized panes by dragging, but only from the divider's own cell,
and with its hints off nothing said so. Bridge puts a view over each divider with
the pointer and the bar that say it moves, and sends zellij the drag it would have
had from a terminal, so zellij still decides how far panes can go. The bar covers
the part that moves together, which in a two-by-two split is half of a line that
looks like one. It waits a moment, so crossing a divider shows nothing.

zellij rounds panes to whole cells its own way, so at some sizes a divider rests a
row short of the pointer, and an evened pair can differ by a row. Correcting it
from Bridge would mean guessing at that rounding.

An arrow moves the divider, rather than growing or shrinking the pane, so the same
key does the same thing on screen from either side of it.

**Reopen when** zellij reports a resize as it happens, which would spare Bridge
from asking where the panes are during a drag.

### Tab search is a palette

**Decided:** ⌘P opens tab search as a palette over the terminal, across every
workspace, rather than a filter at the top of the sidebar.

The sidebar holds one workspace's tabs, and the tab you're after is often in
another window or a closed workspace. A palette shows one ranked list of
all of them, and leaves ⌘F free for a terminal's find. Matches on what a tab is
(beacon's project and task, its own name and folder) come first. Matches on what
its sessions said (the events they announced) come second, since an event can
belong to a session that has since moved on to other work.

**Reopen when** a sidebar filter is wanted for one workspace's tabs; it can sit
beside the palette.

### Search finds directories through zoxide, and everything else Bridge offers

**Decided:** ⌘P searches more than tabs. Once something is typed, it lists
zoxide's directories after the tabs, then the menu bar's items, with the side
panel's pages pinned beneath a line at the bottom. Return on a directory opens a new tab there; ⌘T and ⌘N on any
result with a directory open a new tab or workspace in it. Bridge asks zoxide on
each keystroke (`zoxide query --list`), runs `zoxide add` when it opens one, and
keeps no list of directories of its own.

Opening a new tab in a project directory is the most common reason to reach for
a terminal, and zoxide already solves it: it records where the shell goes, ranks
by frecency, and matches words in order with the last on the path's last
component, so `github chris gitlab` finds `pwsh-gitlab`. A query takes about
15ms. Sources that could have been merged with it (tack's repos, beacon's
session folders, VS Code's recents, a scan of `~/src`, Spotlight) were surveyed:
zoxide already held almost every directory they knew, and merging them would
have meant one matcher and one ranking of Bridge's own, competing with a tool
the user already trusts. One palette for everything follows the search-first
tenet: a directory open in a listed tab shows as that tab, so Return goes to it
rather than opening a duplicate, and menu items come last among the scrolling
results, for completeness. Pages are pinned below them because they're few and
exact: listed after ten fuzzy directory matches, `set` left Settings below the
fold and `cal` left Calendar there too, so the page that was asked for by name
took scrolling to reach. Pinned, it's always in view, and ↑ from the first
result reaches it. The menu bar is read as search opens, so a new menu item is
searchable without a list to keep in step.

**Reopen when** zoxide misses directories people want (a fresh clone never
visited is the likely one, which a scan of the source folders would add), or
the menu items crowd out what's searched for more often.

### ⌘` shows every tab at once

**Decided:** ⌘\` covers the window with a live picture of every tab in every open
workspace, grouped by workspace, with a filter at the top that takes the
keyboard. It replaces macOS's own ⌘\`, which moved to the app's next window.

Search (⌘P) finds a tab by what you remember of it; Exposé finds it by what it
looks like, which is how a tab is often remembered: the one with the
split, the one with the long build log. Mission Control shows windows, and a
Bridge window shows one tab of many, so it can't do this. ⌘\` was taken because
it's the key the Mac already teaches for "my other windows", and Exposé
reaches every workspace's tabs, a superset of cycling the windows. The filter
follows the minimize-keystrokes tenet: typing narrows the pictures to the tabs ⌘P
would list, with the highlight on the one it would list first. Closed workspaces are left out: they
have no client drawing, so there's nothing to picture, and search lists them.

Each picture is drawn by SwiftTerm's `TerminalRenderView` from the tab's
`terminalContentSnapshot`, the terminal's font scaled by how much smaller the
picture is. A render of the terminal view itself misses its rows (the debug
hook's snapshot has to capture the window for the same reason), and a window
capture can't see a tab that isn't showing. Moving each tab's own terminal view
into the grid, scaled, was passed over: the views would need to be shrunk or
reparented without resizing the zellij clients behind them.

The pictures fill the window, in a plain grid: left to right, then down, in the
sidebar's order, so a tab is where its place in the sidebar says it is. They were
held to 560 points wide at first, which on a large or tall window left a third of
it empty around text too small to read.
A partial last row starts at the left edge rather than being centered, and
filtering takes pictures away without reordering the rest.

Only a border marks the highlighted picture. For a while it also grew by a tenth,
to be easier to read, but the grid shifting under each move of the pointer or
arrows was messier than the size was worth. The highlight moves only when you do
something: the pointer takes it by crossing onto another picture, so one left
lying over the window when Exposé opens doesn't, even when it's nudged.

It's called Exposé, after the Mac's own view of every window at once, in the menu,
the docs, and the spec; the code drops the accent. It was "the overview" at first,
which said less about what it looks like.

**Reopen when** ⌘\` is wanted back for cycling windows, or Exposé should
include closed workspaces, which would mean keeping a last picture of each
tab.

## Sidebar and side panel

### The sidebar pins from its top right

**Decided:** a button at the sidebar's top right, level with the traffic lights,
pins and hides it, in place of a sidebar button in the footer. It shows what a
click does: a pin while the sidebar floats, the Mac's sidebar symbol once it's
pinned. The side panel, which is only ever open or closed, has the × alone.

The footer's sidebar button sat with the page buttons, though it changed the
window rather than the side panel. A pin reads as what it does, keep this open,
and the top right of the tabs is free in both states. A filled pin stood for
pinned at first, on both panels, but it named the state and left the click to be
guessed. An × came next, but a few rows down the same × closes a tab, so one symbol
both ended work and put a list away. The Mac's own symbol is the one Finder and Mail
hide their sidebars with.

**Reopen when** the header needs that corner for something else.

### The selected tab is part of the terminal

**Decided:** with the sidebar pinned, the selected tab's row takes the terminal's
surface and runs into the terminal's card, its title semibold, with a slate blue outline
that opens into the terminal. With the sidebar floating there's nothing to run into,
so the row has a bright wash instead, outlined all the way around. With it
hidden, the tab's box on the rail runs into the terminal as its row does.

A tab and its terminal are one thing, and are drawn as one. The surface alone was
meant to be mark enough, but the terminal's gray is close to the window's, and on the
rail, where a tab is a number in a box, it was hard to find. The outline follows the
edge of that one shape, so it marks the tab without adding a mark to it. White was
the loudest line in the window, louder than a session at work. The blue is the
palette's own for comments, and no session's state.
A wash of 6.5% white was too close to a hovered row's to find at a glance, and a
stronger one with a white bar down its left edge drew the eye more than it helped it.
A bright accent would have been the usual fix, but that belongs to a session's
state, and a row filled with color would compete with the red or orange dot of a session that
wants you. Dimming the other tabs was weighed too, but those are the ones you scan.

**Reopen when** the selected tab is hard to find among many.

### The traffic lights keep a strip of their own

**Decided:** with the sidebar hidden, the terminal starts below the traffic lights,
which stay where they are with it pinned, and the workspace's name stays beside them.

They used to hide with the sidebar and come back when the pointer reached the
window's corner, over the terminal's first row, and the name sat in a pill over that
row's middle. That gave the terminal its whole height, but closing or moving the
window meant finding a corner first, and what came back covered text. The strip costs
about a row. It ends where the first tab's box begins to curve into the terminal,
so the tabs keep their places, and the card's corner there is square, since a round
one would leave a gap beside that box. The sidebar that slides in is flush with the
window's edge: set in from the corner, as it was, it needed the buttons moved in with
it, and once they always showed, they jumped each time the pointer reached a tab. Full screen has no traffic lights, so there
the terminal keeps the row.

**Reopen when** the row is missed more than the buttons are used.

### The rail shows each tab's number

**Decided:** with the sidebar hidden, each tab keeps a box on the left edge with its
number in it, as tall as its row and exactly where the row was. It takes about 27
points of the window at the default size, where a rail of ticks took 12.

A tick said that some session wanted you, but not which key goes to it: you had to
hold ⌘ with the sidebar out, or count. The number is that key. Keeping each tab's
height and place means hiding the sidebar only narrows it, and the row that slides in
under the pointer is the one whose number was there. While ⌘ is held, a `⌘` goes above
the number, since beside it the two would need a wider rail. A click on a box
isn't handled: the sidebar has slid in by then, and takes the click on the same tab.

Ticks fit three times as many tabs. Now a tab scrolled out of the sidebar is out of
the rail too, about ten tabs down in a window 700 points tall.

**Reopen when** the two columns of terminal it costs are missed, or a session waiting
on you goes unnoticed because its box is scrolled away.

### A tab's whole title opens where the tab is

**Decided:** a row that cuts its text off opens to the right, over the terminal,
0.12 seconds after the pointer comes to it, and at once from one row to the next.
Its name doesn't move, and neither do the rows around it.

It was a tooltip: a second's wait for each tab, then a box somewhere below the
pointer, which is no way to tell two tabs with the same name apart. The short wait
keeps the rows shut as the pointer crosses the sidebar.

**Reopen when** rows opening gets in the way of the terminal.

### The new tab row waits out of sight

**Decided:** the row below the last tab shows while the pointer is in the sidebar or
⌘ is held, and keeps its place the rest of the time.

A plus on its own sat all day in the column where dots say how sessions are doing.
⌘T and a double-click on the sidebar open a tab without it. Beside the sidebar's
button it would have been far from where the tab lands, and crowded the header.

**Reopen when** new users can't find how to open a tab.

### The sidebar has no footer; the calendar waits in the terminal's corner

**Decided:** the sidebar's footer, with its calendar and settings buttons, is
gone. Settings is ⌘, and the app menu's Settings…; the calendar is ⌘J and a
button that comes into the terminal's top right corner when the pointer does,
or when a meeting is starting, and stays away while the calendar is open.

Settings is opened rarely and already has two ways in, so a button for it cost
the tabs a row every day. The calendar earns a button, but one that shows all
the time is chrome over the work; hidden in the corner beside where its panel
opens, it is a hover away, and still shows itself when a meeting needs you
(CALENDAR-09). Once the calendar is open, the panel's own × puts it away, so
the button would only be a second way to the same place.

**Reopen when** a second page wants a corner button, or the hover is missed
often enough that the button should stay.

### The side panel is a web view

**Decided:** the events and settings pages render in a WKWebView, which reports
clicks back to the app as messages.

An event's page is a document: a path drawn from session to event to listeners,
highlighted JSON, wrapped prose, links. That is a page of HTML and CSS, and many
times the code in AppKit. The cost is that a window capture leaves web content
out, so the debug hook photographs the panel separately (`panelSnapshot`).

### The side panel fits its page until dragged

**Decided:** the calendar page opens as wide as its widest meeting, within the
panel's limits; dragging the panel's left edge sets a width that every page then
keeps, across launches, and a double-click on that edge goes back to fitting.

The calendar's titles were cut short at the session page's width, and the width
that suits one day's meetings is the wrong one for another, so it measures its
rows. It measures when the meetings arrive rather than as the clock redraws
them, and keeps room for Join late on every row, so the panel doesn't twitch as
a meeting counts down. A width the user chose is a choice, so it beats the fit.

**Reopen when** pages want widths of their own after a drag.

### A tab is edited on its session page

**Decided:** a double-click on a tab opens its session page with the name field
ready to type in, and the page holds the tab's name and subtitle as fields. The
sidebar has no session button, and a tab's context menu leaves editing to the page.

Renaming was a sheet with one field, and the session page already showed the
tab's name beside everything else about it. Putting the name there, with a
subtitle beside it, gives one place to look and to change a tab, reached by the
same double-click. The context menu tabs had then went with the sheet, since its
other items each had a better home: the session name has a copy button on the
page, and reordering is a drag. With the double-click and ⌘I reaching the page, its
button in the footer was a third way to the same place.

**Reopen when** the page is too far to go for a rename.

### Right-click offers what a click can't say

**Decided:** a tab's context menu holds Duplicate and Close, and a tab result's in
search holds Go to Existing Tab and New Tab. Nothing else has one.

Duplicating a tab that isn't selected had no home: ⌘T takes the selected tab's
folder. It opens just below its original rather than at the end, since it's asked
for from there, and as a fresh shell in the same folder: the original's splits,
name, and programs aren't copied. Close sits beside it because a right-click is
where browsers taught people to look. In search, Return and ⌘T already do both,
but nothing on screen says so; the menu names them with their keys, so using it
teaches the shorter way.

**Reopen when** duplicating is expected to bring the splits along, or directory
results want a menu too.

### The session page reads rig from the process

**Decided:** the session page shows what rig loaded into each agent by reading
the variables rig launches it with (`RIG_CURRENT`, `RIG_PICKS`, `RIG_LIVE`) from
the agent's own environment, the way Bridge already reads `BRIDGE_TAB_ID`.

rig names what it launched in a banner when the session starts, and the banner
scrolls away. The process's environment holds the same facts for as long as the
session runs, rig doesn't have to know Bridge exists, and nothing new gets
written anywhere. A switch relaunches the agent, so the environment always
describes the agent running now.

### Events live on the session page

**Decided:** a tab's events are listed at the bottom of its session page, as
Recent events, and there's no events page, button, or ⌘. of their own.

The events page listed every session's events, with a filter, beside a session
page that said which agents a tab runs. The question either answered was nearly
always about the tab in front: what did its agent just do. One page answers it
without a second button and key, and a tab's own events are few enough to need
no filter. Finding a tab by an event any session announced is search's job
(⌘P), which already searches event keys, bodies, and replies.

**Reopen when** someone wants every session's events in one list again, such as
to watch a plugin's announcements across tabs.

### The calendar reads macOS's copy, and is off until turned on

**Decided:** the calendar page reads the calendar store macOS keeps for the
Calendar app, through EventKit, and stays off until `config.kdl` holds
`calendar true`.

Reading Exchange directly, through Microsoft Graph or Exchange Web Services,
takes an app registration that a company's administrator has to approve, and
that approval is often refused. Adding the account to the Calendar app goes
through Apple's already-approved sign-in, and macOS keeps the copy in sync in
the background whether or not the Calendar app is open, so Bridge reads a local
copy that's never more than a sync behind. The same page then covers iCloud and
Google calendars for free.

It's off by default because macOS grants calendar access per app, and only as
full access: there's no read-only level. Once Bridge has it, so does every
program running in Bridge's tabs, since macOS answers for them as Bridge. A
terminal shouldn't take that on for someone who didn't ask for the page. Checked
in Bridge Dev (2026-12-16): a program run in a Dev tab read the calendar with no
prompt of its own, while the same program in a tab of a Bridge without the grant
read nothing.

Two zellij routes were weighed first.

- **A zellij plugin.** None exists for calendars; the
  [awesome-zellij](https://github.com/zellij-org/awesome-zellij) list has
  clocks, not agendas. zellij runs plugins in a WebAssembly sandbox with no way
  to EventKit, so one would need the `RunCommands` permission and a helper
  program to read the calendar for it: a second program holding full calendar
  access. It draws text in a pane, so Join becomes a key or a terminal link, and
  the agenda takes room from the terminals. What it would buy is a calendar in
  any zellij, not only Bridge's.
- **zellij's inbox.** Since 0.46, zellij's session manager gathers every pane's
  program status reports ([OSC 7501](https://www.superlogical.com/rex/docs/build/program-status))
  into one inbox across sessions, and turns the ones that need you into desktop
  notifications. A meeting could ride it: a process in some pane reports
  `blocked` with the meeting as its `msg` when the Join window opens, and
  `clear` when it closes. Three things don't fit. The protocol carries no link,
  so Join can't travel with the report. `blocked` says a program is waiting on
  you, so a meeting would count among the sessions that need you and wear their
  marks. And a meeting's title is written by whoever sent the invite, while
  agents and orchestrators read `msg`, which makes it a prompt-injection
  channel. Bridge doesn't read the reports either; it learns what needs you
  from beacon.

What the inbox does well, a nudge that reaches you wherever you are, is still
worth having for meetings, so Bridge raises its own attention instead
(CALENDAR-08, CALENDAR-09): the Dock icon bounces when a Join window opens while
Bridge is in the background, and the calendar button counts down until the
page is seen. A dot stood there at first, but only a tooltip said what it meant.
When a meeting starts and its link hasn't been opened, the calendar opens by itself.
That's the one thing in Bridge that shows itself unasked, since a missed meeting
costs more than the interruption: it opens beside the terminal rather than over it,
once per meeting, and leaves the keyboard alone. Bridge can't see a meeting joined
some other way, so it opens for those too. The Dock badge stays the count of blocked tabs, so a meeting never
reads as a session that needs you.

**Reopen when** a read-only calendar permission exists, or the page is wanted
without the Calendar app holding the account, or OSC 7501 gains a link or a kind
for reminders, at which point zellij's inbox can carry meetings.

## Fonts and settings

### Settings is a card, not a panel page

**Decided:** ⌘, shows settings in a card over the terminal, like search, rather
than as a side panel page. Escape, ⌘,, or its × puts it away.

Settings is visited, not kept open beside the work the way the session page and
calendar are. A modal sheet or a flip to the window's back would hide the
terminal, and font, size, and ligature changes are judged by watching it change;
the card leaves it in view around the edges, where a prompt's text sits. The card
isn't movable: a drag before every adjustment costs more than the few columns
it covers.

**Reopen when** a setting's effect shows where the card sits.

### The settings page writes config.kdl, a line at a time

**Decided:** each setting on the settings page has a control, and a change
rewrites only that setting's top-level line in `config.kdl`: replaced, a
commented-out line for it uncommented, or added in alphabetical order. A value set
back to its default stays written. The file Bridge first writes holds every
setting at its default, without comments, sorted by node and by property.

Turning on the calendar shouldn't mean finding a file and learning its syntax.
`config.kdl` stays the one source, so a hand edit and the page never disagree,
and editing by line rather than re-serializing the parsed file keeps the user's
comments, order, and anything Bridge doesn't know about. The first file was once
a commented template; a file that states each value shows what Bridge uses at a
glance, and sorting it gives every setting one place to look, so a page change no
longer drops a line that's back at its default.

**Reopen when** settings nest in blocks, which a line edit can't place.

### Settings and state in KDL

**Decided:** `state.kdl` and `config.kdl`, written in KDL v1, read by Bridge's
own small reader, which also accepts KDL v2's `#true`, `#false`, and `#null`.

zellij's config is KDL v1, so the files a Bridge user edits look like the files
they already edit. A hand-written reader keeps the dependency count at one. JSON
was the alternative, and is still what Bridge reads from other tools.

### JetBrains Mono and Fira Code ship in the app

**Decided:** Bridge bundles JetBrains Mono and Fira Code, the faces a terminal
draws with and their licenses, in `fonts/`, registered for Bridge alone through
`ATSApplicationFontsPath`. JetBrains Mono is the default.

They're the two coding fonts people most often reach for, and picking one from
the font menu shouldn't first mean installing it. Registering them for the
process keeps Bridge from adding fonts to the rest of the Mac. Both are under the
SIL Open Font License, which allows bundling with the license alongside. Others
(Cascadia Code, IBM Plex Mono, Source Code Pro, Iosevka, Hack, Monaspace) were
left out until someone asks for one; each adds about half a megabyte.

**Reopen when** someone wants another bundled, or the bundled ones installed
system-wide.

### JetBrains Mono is the default font

**Decided:** without a font line, Bridge draws with JetBrains Mono, with its
ligatures on. PT Mono, the default before, is one choice on the settings page.

JetBrains Mono comes with Bridge, so every install looks the same. It was drawn
for reading code: a tall lowercase that holds up at the smaller sizes split panes
push toward, and 0/O and l/1/I that don't blur. It has a true italic, where PT
Mono has none and macOS slants the upright face, and agents and shell themes set
a lot in italic. PT Mono's case was that it's wider and calmer; that's a reason
to choose it, not to start with it. Ligatures stay on because that's how the font
is drawn; the switch (SETTINGS-10) is one click for anyone who wants `!=` as two
characters.

**Reopen when** people keep switching away from it, or a bundled font draws code
better.

### A short font list, each with a reason

**Decided:** the settings page offers the fonts in `TerminalFonts.catalog`, each
with why it's there, its maker and year, where it comes from, and whether it
has ligatures, rather than a menu of every monospaced face on the Mac. Fonts
outside the catalog still work from `config.kdl`.

The full menu listed every face of every family (Courier New Bold Italic,
Andale Mono), most of which nobody picks for a terminal, and said nothing about
the few worth trying. A short list with a sentence each makes the choice in one
look. The catalog's installed-only fonts show once someone installs them, so it
grows with the Mac rather than with Bridge.

**Reopen when** people keep choosing a font that isn't on the list.

### One font size, and the interface as a share of it

**Decided:** `font size=` is the only size in `config.kdl`. Everything outside
the terminal panes (the sidebar's tabs and the side panel) is sized by
`interface scale=`, a share of that font from 0.5 to 2, defaulting to 1.2.

It replaced `tabs size=`, a second size in points. With ⌘= already moving the
tabs and the panel along with the terminal, two sizes made it hard to tell which
one was in charge, and `tabs size=` never reached the panel at all. A share keeps
the window in proportion at every font size, so one setting covers it. It first
stopped at 1, reading the interface as chrome next to the terminal; it now goes to
2, since a small terminal font on a large or distant screen left the tabs and the
panel too small to read. The settings page sets it with a slider that stops at
each tenth, since a stepper took fifteen presses to cross the range. At those
sizes the side panel would crowd the terminal out, so it takes at most half the
window, even when that wraps a session id.

**Reopen when** the sidebar and the panel want sizing apart.

### Font size from the keyboard is for now

**Decided:** ⌘=, ⌘-, and ⌘0 change every tab's font size for the running app,
and leave `config.kdl` alone.

`config.kdl` is the settings' one source, and Bridge writes it only when the
settings page changes a setting. Sizing up for a screen share or a projector is
a thing of the moment, so ⌘= doesn't write it back, and the next launch starts
at the file's size. ⌘= moves the sidebar's tabs and the side panel with it,
since sizing up the terminal alone left the rest of the window small.

**Reopen when** people keep the size they pick, and want it remembered.

## Working with beacon and rig

### Bridge reads beacon and never writes to it

**Decided:** Bridge treats beacon's state folder as read-only and finds each
session's tab from the session's own process environment.

beacon is a plugin with no knowledge of Bridge, and should stay that way: Bridge
is one of several things that show beacon's state. Reading the environment of
the `claude` process on a recorded terminal ties a session to its tab without
beacon recording anything for Bridge.

### Events come from rig, not from transcript folders

**Decided** (not yet built): rig relays every event to one file as the tool call
that announced it finishes, labeled with the tool that ran it, and Bridge reads
only that file.

Bridge first found events by reading Claude Code's transcripts as they grew.
Supporting Codex and Grok Build that way meant watching three log trees in three
formats, all of them internal to their tools. Each tool runs plugin hooks after
a tool call, and rig is already loaded in every session of all three and already
knows which tool it launched (`RIG_TOOL`). A post-tool hook in rig sees each
event line the moment it's printed, whichever tool printed it, and appends it
with the tool, session, folder, and tool call to `~/.rig/events.jsonl`. Bridge
watches that one file, and opens a tool's own record only for the event whose
page you open, to show the replies:

| Tool | What its record shows about replies |
|:---|:---|
| Claude Code | What each replying hook printed; a silent hook leaves nothing |
| Grok Build | Every plugin hook that ran after the call, its status and time, but not what it printed |
| Codex | No record of its hooks found yet |

Making this rig's job, rather than a new Bridge plugin's, keeps Bridge from
needing a plugin of its own. rig already exists to make one
plugin work across all three tools. Each event is colored by its tool's brand
color as rig's `theme.yml` defines it: Claude `#d97757`, Codex `#8b93ff`, Grok
`#ffffff`.

**Open questions:** whether Codex runs the released rig's hooks or only a
pinned copy's, and what each tool's post-tool hook receives. rig's practice is
to try a Codex or Grok hook live before relying on it.

### Required plugins

**Decided:** Bridge is built to work with rig, beacon, lookout, and anchor.
Other bridge.ai plugins (sextant, mate, …) are adopted explicitly, as Bridge
comes to depend on them.

anchor joined because its reviews are a place Bridge should be at its best.
anchor opens a review (revdiff, or the editor for a draft) in a floating zellij
pane beside the pane of the session that asked for it, so in Bridge it lands
inside that session's tab and takes the keyboard there. Nothing in Bridge has to
host it. The signal that a review is waiting comes the same way as any other:
anchor announces `attention.requested`, beacon marks the session blocked with
the 👀 lead, and Bridge paints the tab, colors its box on the rail, badges the Dock, and
asks for attention when it isn't the active app. So a review that opens in a
tab the user isn't looking at still reaches them.

Checked in a Bridge tab (2026-12-15): anchor selects its zellij host, the pane
opens floating in the tab with focus, and the command's exit status comes back.
The pane ran the `zellij` on the user's PATH (0.46.1) against the server Bridge
bundled then (a 0.47.0 development build). That works because zellij's IPC is versioned by
contract (`contract_version_1`) rather than release.

**Reopen when** zellij moves to a new IPC contract, since the PATH `zellij` and
the bundled one could then stop talking. Anchor would then need to drive the
server's own binary: the zellij process the pane descends from.

## Building Bridge

### Release and dev are two apps

**Decided:** `scripts/bundle.sh --dev` builds "Bridge Dev", a separate app with
its own bundle id, icon, state folder, and session prefix, and only it answers
the debug hook.

This replaced an environment variable that gave a test copy its own profile.
That variable had to be remembered on every launch, and a copy launched without
it could restore, adopt, or discard the user's real tabs. A separate app makes
the safe thing the default.

### Bridge Dev is marked across the window

**Decided:** every Bridge Dev window wears its icon's orange: a border, a
striped band along the terminal's top edge with a DEV label, a sidebar and
gutters washed with it, and `DEV · ` before the title.

The Dock icon alone left a Dev window looking like the Bridge you work in once
it was in front, and a Dev window is where things get discarded. The orange is
the icon's DEV band, and it's also beacon's color for a working session. That is
acceptable because Dev's marks are the window's frame and stripes, never a dot
on a tab, which is the only place beacon's color appears.

**Reopen when** the shared orange is mistaken for a session's state.
