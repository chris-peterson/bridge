# Decisions

Why Bridge is built the way it is. Each entry says what was decided, what it was
weighed against, and what would reopen it. The requirements these decisions
produce are in [the spec](/SPEC.md).

## One zellij session per tab

**Decided:** each tab is a zellij client attached to its own session.

A tab inherits everything zellij does (panes, layouts, floating panes,
resurrection) without Bridge building any of it, and it outlives Bridge the way
a session outlives its client, which is what makes Hibernate cheap. The
alternative, one zellij session with Bridge's tabs mapped to zellij's tabs,
would tie every tab to one server's lifetime and make reordering, closing, and
discarding tabs a matter of steering zellij's own tab bar.

## SwiftTerm draws the terminal, for now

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

## zellij built from your checkout, with its bars hidden

**Decided:** bundle a zellij built from the user's zellij checkout by
`scripts/build-zellij.sh`, and start every session with zellij's tab and status
bars hidden, offering no control to show them.

Building from the checkout pins the exact zellij Bridge drives (0.47 today) and
leaves the checkout's own build untouched. The sidebar already names each tab,
so zellij's bars repeat it; with them hidden, entering a mode still shows that
mode's keys in a corner. Bridge offers no bar toggle because zellij 0.47
misplaces the bars of a tab with split panes when they're shown after the tab
was resized while hidden: both bars land at the bottom of the left column, and
nothing short of a new tab recovers it.

**Reopen when** a zellij release fixes the bar placement.

## A workspace is a window

**Decided:** workspaces, one window each, in one running app, as VS Code keeps a
window per folder.

The alternative was profiles: a second copy of the app with its own tabs, chosen
by an environment variable. Workspaces give the same separation with one Dock
icon, one badge, and one place to quit from, and a workspace can be closed and
reopened without its sessions stopping.

## Settings and state in KDL

**Decided:** `state.kdl` and `config.kdl`, written in KDL v1, read by Bridge's
own small reader, which also accepts KDL v2's `#true`, `#false`, and `#null`.

zellij's config is KDL v1, so the files a Bridge user edits look like the files
they already edit. A hand-written reader keeps the dependency count at one. JSON
was the alternative, and is still what Bridge reads from other tools.

## Release and dev are two apps

**Decided:** `scripts/bundle.sh --dev` builds "Bridge Dev", a separate app with
its own bundle id, icon, state folder, and session prefix, and only it answers
the debug hook.

This replaced an environment variable that gave a test copy its own profile.
That variable had to be remembered on every launch, and a copy launched without
it could restore, adopt, or discard the user's real tabs. A separate app makes
the safe thing the default.

## The side panel is a web view

**Decided:** the events and settings pages render in a WKWebView, which reports
clicks back to the app as messages.

An event's page is a document: a path drawn from session to event to listeners,
highlighted JSON, wrapped prose, links. That is a page of HTML and CSS, and many
times the code in AppKit. The cost is that a window capture leaves web content
out, so the debug hook photographs the panel separately (`panelSnapshot`).

## Bridge reads beacon and never writes to it

**Decided:** Bridge treats beacon's state folder as read-only and finds each
session's tab from the session's own process environment.

beacon is a plugin with no knowledge of Bridge, and should stay that way: Bridge
is one of several things that show beacon's state. Reading the environment of
the `claude` process on a recorded terminal ties a session to its tab without
beacon recording anything for Bridge.

## Events come from rig, not from transcript folders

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

Making this rig's job, rather than a new Bridge plugin's, keeps Bridge's
required plugins to rig, beacon, and lookout. rig already exists to make one
plugin work across all three tools. Each event is colored by its tool's brand
color as rig's `theme.yml` defines it: Claude `#d97757`, Codex `#8b93ff`, Grok
`#ffffff`.

**Open questions:** whether Codex runs the released rig's hooks or only a
pinned copy's, and what each tool's post-tool hook receives. rig's practice is
to try a Codex or Grok hook live before relying on it.

## Required plugins

**Decided:** Bridge is built to work with rig, beacon, and lookout. Other
bridge.ai plugins (anchor, sextant, mate, …) are adopted explicitly, as Bridge
comes to depend on them.
