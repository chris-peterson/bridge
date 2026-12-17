# Settings

The gear beside the sidebar button, or ⌘,, shows Bridge's settings and where
each comes from. The page opens with its filter ready to type in.

Change a setting right on the page: pick a font, step the font size or the
interface scale, or flip the calendar on. Each change is written into `config.kdl` and applied at once.

Settings live in `config.kdl`, written in [KDL](https://kdl.dev) like zellij's
own config. A change from the page rewrites only that setting's line and leaves
your comments and the rest of the file alone; setting something back to its
default removes its line. **Edit config.kdl** opens the file, writing a
commented template the first time. Bridge applies a hand edit as soon as you
save the file.

```text
font "<PostScript font name>" size=<points>
```

Without a font line, Bridge uses PT Mono, then SF Mono, then Menlo, at 15
points.

```text
interface scale=<ratio>
```

Everything outside the terminal, the tab names in the sidebar and the side
panel, sized as a share of the terminal's font: `0.9` makes it 90% of the font
size, from 0.5 to 1. Without it, 1, the same size as the terminal. There's one
font size, so ⌘= and ⌘- move the interface with the terminal.

```text
calendar true
```

Turns on the [calendar](using.md?id=the-calendar) (⌘J). It's off without this
line, and Bridge never asks macOS for calendar access while it is.

If the file doesn't read cleanly, Bridge keeps the settings it had, the
settings page shows which line is wrong, and its controls wait until the file is
fixed.

## The files Bridge keeps

Everything is in `~/Library/Application Support/Bridge/`:

| File | What it holds |
|:---|:---|
| `config.kdl` | Your settings |
| `state.kdl` | Your workspaces, their windows, and their tabs. Bridge rewrites it on every change; editing it by hand while Bridge runs loses the edit |
| `events-spec.json` | The events spec's list of events and listeners, refreshed hourly |
| `bridge.log` | Launches, hibernates, and discards |

Deleting `state.kdl` while Bridge is quit makes the next launch a first launch.
Bridge's sessions keep running and come back as tabs in the new workspace.
