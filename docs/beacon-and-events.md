# beacon and events

Bridge learns what your agents are doing from two places: beacon, which colors
their tabs, and the events their plugins announce, which you can read back later.

## beacon on your tabs

[beacon](https://github.com/chris-peterson/beacon) is a Claude Code plugin that
keeps track of what each session is doing. Bridge reads what beacon writes and
paints the tab the session runs in:

| On the tab | From beacon |
|:---|:---|
| The status dot | Gray while idle, orange while working, red and glowing while blocked on you; it pulses while either |
| The glyph before the name | Why the session is waiting, or the phase it's in: ❓ a question, 🔒 a permission, 👀 a review, ⏳ background work, ⏸ paused, 🚀 releasing, 📋 a retro, 🏁 done |
| The first line | The project |
| The second line | The task, or the note a paused session left |

A tab with Claude Code running in two panes shows the more urgent of the two,
and how many others there are. The Dock icon counts the blocked tabs across
your open workspaces, and Bridge bounces the Dock icon once when a tab turns
blocked while you're in another app.

Bridge only reads beacon's state; it never changes it. It finds the state in
`$BEACON_DATA_DIR/state`, else `$XDG_STATE_HOME/beacon/state`, else
`~/.local/state/beacon/state`. Without it, tabs show their folders and stay
gray.

## Events

Plugins in the [bridge.ai suite](https://chris-peterson.github.io/claude-marketplace/)
announce what they did as one line of output, an *event*: a commit pushed, a
change request opened, a session started. Other plugins listen for those lines
and react. The [events spec](https://chris-peterson.github.io/claude-marketplace/spec/events.html)
lists every event and who listens.

The [session page](using.md?id=the-session-page) (⌘I) ends with **Recent
events**: the events the tab's agents announced in the last day, newest first,
as they happen. Each shows the plugin and event (`anchor/commit.pushed`), its
body, and which plugins replied. To find a tab by something one of its sessions
announced, search tabs with ⌘P.

Click an event for its page. It reads top to bottom as the path the event took:

- **The session that announced it**, with the command that did. **Go to tab**
  takes you to it when that session runs in Bridge; otherwise **Show
  transcript** shows its record in Finder.
- **The event's body**, each field with the spec's description of it.
- **Every plugin that listens**, from the spec, with the reason it listens and
  what its hook printed back, how long it took, and whether it failed.

A dashed line is a plugin that listens but left no reply. That can mean it
acted without printing anything, or that it isn't installed in that session.

> [!NOTE]
> Today the list shows Claude Code sessions only. Events from Codex and Grok
> Build sessions, labeled by the tool that ran them, are coming with
> [rig's event relay](develop/decisions.md#events-come-from-rig-not-from-transcript-folders).
