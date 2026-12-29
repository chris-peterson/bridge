# Settings

Bridge prefers convention over configuration, so its settings are the few things
that come down to personal preference.

⌘, (or Settings… in the app menu, or `settings` in ⌘P) shows Bridge's settings
in a card over the terminal, with each setting's source, so a change shows in
the terminal around it as you make it. The card opens with its filter ready to
type in; Escape, ⌘,, or its × puts it away.

<bridge-demo scene="settings">
The whole settings card. The line under each setting is the one in config.kdl that
set it.
</bridge-demo>

Change a setting right on the page: pick a font, step the font size, slide the
interface scale, set how far inactive panes fade, flip the calendar on, or name
your editor. Each change is written into `config.kdl` and applied at once.

## The config file

Settings live in `config.kdl`, written in [KDL](https://kdl.dev) like zellij's
own config. A change from the page rewrites only that setting's line and leaves
your comments and the rest of the file alone; a setting Bridge adds goes in
alphabetical order. **Edit config.kdl** opens the file, writing every setting at
its default the first time:

```text
calendar false
editor "code --goto"
font "JetBrainsMono-Regular" ligatures=true size=15
inactive-panes blur=0.5 dim=0.3 outline=true
interface scale=1.2
```

Bridge applies a hand edit as soon as you save the file. If the file doesn't read
cleanly, Bridge keeps the settings it had, the settings page shows which line is
wrong, and its controls wait until the file is fixed.

## Font

```text
font "<PostScript font name>" size=<points>
```

Without a font line, Bridge uses JetBrains Mono, which comes with it, at 15
points, with ligatures on.

The settings page shows the font in use; click it to see a short list of fonts
rather than every monospaced face on your Mac, each with a line on why it's
there and a sample of terminal text drawn in it:

- JetBrains Mono (`JetBrainsMono-Regular`), the default, and Fira Code
  (`FiraCode-Regular`), which come with Bridge.
- PT Mono and Menlo, which come with macOS.
- Cascadia Code, IBM Plex Mono, Source Code Pro, Iosevka, Hack, and Monaspace
  Neon, once you've installed them.

Any other font still works by its PostScript name in `config.kdl`, and the page
lists it while it's chosen.

Fonts like those two join sequences such as `->`, `!=`, and `>=` into one
glyph. For a font that does, the settings page shows a **Ligatures** switch;
turning it off adds `ligatures=false` to the font line, and Bridge draws each
character on its own:

```text
font "JetBrainsMono-Regular" ligatures=false
```

## Interface scale

```text
interface scale=<ratio>
```

Everything outside the terminal, the tab names in the sidebar and the side
panel, sized as a share of the terminal's font: `0.9` makes it 90% of the font
size, `1.5` half again as big, from 0.5 to 2. Without it, 1.2, a little larger
than the terminal. The settings page's slider stops at every 10%. There's one
font size, so ⌘= and ⌘- move the interface with the terminal.

## Inactive panes

```text
inactive-panes blur=<points> dim=<ratio> outline=<true or false>
```

How a split tab sets back the panes you aren't typing in. `dim` fades them toward
the background, from 0 (not at all) to 0.8; `blur` softens them, from 0 to 4
points; `outline` draws a thin line around each. Without the line, `blur=0.5
dim=0.3 outline=true`: set back, but still easy to read. `blur=0 dim=0
outline=false` leaves every pane alike.

## Calendar

```text
calendar true
```

Turns on the [calendar](using.md?id=the-calendar) (⌘J). It's off without this
line, and Bridge never asks macOS for calendar access while it is.

## Editor

```text
editor "<command>"
```

The command that opens a file you [⌘-click](using.md?id=tabs) in a tab. Bridge
adds the file as its last argument, with the line when there is one
(`src/main.swift:12`), which `code --goto`, `cursor --goto`, `zed`, and `subl`
all understand. Without it, or left blank, VS Code. An editor that runs in the
terminal, such as Vim, won't work here: the command has no terminal to draw in.

## The files Bridge keeps

Everything is in `~/Library/Application Support/Bridge/`:

| File | What it holds |
|:---|:---|
| `config.kdl` | Your settings |
| `state.kdl` | Your workspaces, their windows, and their tabs. Bridge rewrites it on every change; editing it by hand while Bridge runs loses the edit |
| `events-spec.json` | The events spec's list of events and listeners, refreshed hourly |
| `bridge.log` | Launches, closed workspaces, and ended sessions |

Deleting `state.kdl` while Bridge is quit makes the next launch a first launch.
Bridge's sessions keep running and come back as tabs in the new workspace.
