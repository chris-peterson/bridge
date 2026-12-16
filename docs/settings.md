# Settings

The gear beside the sidebar button, or ⌘,, shows Bridge's settings and where
each comes from. The page opens with its filter ready to type in.

Settings live in `config.kdl`, written in [KDL](https://kdl.dev) like zellij's
own config. **Edit config.kdl** opens it, writing a commented template the first
time. Bridge applies a change as soon as you save the file.

```text
font "<PostScript font name>" size=<points>
```

Without a font line, Bridge uses PT Mono, then SF Mono, then Menlo, at 15
points.

```text
calendar true
```

Turns on the [calendar](using.md?id=the-calendar) (⌘J). It's off without this
line, and Bridge never asks macOS for calendar access while it is.

If the file doesn't read cleanly, Bridge keeps the settings it had and the
settings page shows which line is wrong.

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
