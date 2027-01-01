# Tour

Each of Bridge's design tenets is shown here in a small copy of its window, with
the keys that drive it and a running count of what it took.
Pause a window, or pick a dot under it to go to that step.

> [!NOTE]
> These windows are drawn by the page, at Bridge's own sizes and colors. They
> aren't recordings, and the projects in them are made up.

## Minimize distractions

When several agents run at once, the terminal's job is to stay quiet until one of
them needs you, then make it obvious which.

<bridge-demo scene="quiet">
With the sidebar put away, a thin rail keeps each tab's number. A red one is a
session waiting on you, and ⌘ with that number goes to it.
</bridge-demo>

- **Color is information.** The window is one flat gray surface. Orange is a
  session at work and red is one waiting on you. The one other color is a blue dot
  on the calendar button when a meeting is starting.
- **Nothing covers your work to tell you something.** A blocked session changes
  its own tab. If you're in another app, Bridge's Dock icon bounces once and
  counts the sessions waiting.
- **No bars.** zellij's tab and status bars are hidden, and so are its hints. The
  calendar button stays away until your pointer reaches its corner or a meeting is
  about to start.

What each color and glyph means is in
[beacon on your tabs](beacon-and-events.md?id=beacon-on-your-tabs).

## Minimize keystrokes

A view that opens is ready to type in, and the choice you're likeliest to want is
already highlighted.

<bridge-demo scene="search">
One search finds tabs, folders, pages, and commands. With nothing typed, it's a
two-key trip back to the last tab.
</bridge-demo>

- **⌘P, Return** goes back to the tab you were in before this one.
- **One search for everything.** Tabs come first, then folders from
  [zoxide](https://github.com/ajeetdsouza/zoxide), then the menu bar's commands.
  ⇧⌘P searches the commands alone.
- **Lists have filters.** [Exposé](using.md?id=exposé) and
  [settings](settings.md) open with the keyboard in theirs.

[Searching tabs](using.md?id=searching-tabs) lists all that it looks through.

## Minimize reliance on the mouse

Moving between tabs, panes, and windows never takes the mouse, and you don't have
to memorize a table of shortcuts first.

### Hold ⌘ to see the keys

<bridge-demo scene="keys">
While ⌘ is down, each control shows its own key beside it, even the ones that are
hidden the rest of the time.
</bridge-demo>

### See every tab at once

<bridge-demo scene="expose">
Exposé draws every tab's terminal live. The arrows move, Return goes, and
typing narrows the pictures.
</bridge-demo>

The mouse still works where it's the natural tool: drag a tab to reorder it,
⌘-click a path to open it in your editor, or drop a file on a pane to paste its
path. All the shortcuts are in [Keys](using.md?id=keys).

## Intuitive behaviors

You already know most of Bridge's keys, and closing a tab or quitting doesn't cost
you what it would in most terminals.

### Tabs work like your browser's

<bridge-demo scene="familiar">
⌘T, ⌘W, and ⇧⌘T do what they do in a browser. New tabs and panes start in the
folder you're in.
</bridge-demo>

A reopened tab gets its panes and folders back, but not the programs that were
running in them. ⌘W asks first only when an agent is running in the tab.

### Quitting doesn't stop your agents

<bridge-demo scene="quit">
Each tab is a zellij session, so closing Bridge only detaches from it. Your agents
keep working, and the next launch picks every tab back up.
</bridge-demo>

[Quitting leaves sessions running](using.md?id=quitting-leaves-sessions-running)
covers the exceptions, and what comes back after a reboot.
