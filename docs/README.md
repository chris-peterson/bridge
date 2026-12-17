# <img src="favicon.svg" alt="Bridge" width="64" height="64" style="vertical-align: middle"> Bridge

Bridge is a Mac app for working with several AI coding sessions at once. Each tab
is a [zellij](https://github.com/zellij-org/zellij) session, so a tab keeps
running when you close Bridge, and its panes, layouts, and scrollback are all
zellij's. Tabs stack down the left like the Dock, and
[beacon](https://github.com/chris-peterson/beacon) paints each one with the
state of the Claude Code session inside it: gray while it's idle, orange while
it works, red when it's waiting on you. You see which session wants you without
switching to it.

## Quickstart

Bridge is built from source. You need Xcode (Swift 6), Rust, `just`, and a
checkout of zellij; Bridge bundles the zellij it builds from that checkout.

```bash
git clone https://github.com/chris-peterson/bridge
cd bridge
just install    # builds zellij (about ten minutes the first time), then Bridge
just open
```

Right-click Bridge in the Dock, then **Options › Keep in Dock**.

Bridge opens with one tab. Press ⌘T for another, ⌘1 to ⌘9 to move between
them, and start Claude Code in any of them: once beacon has seen the session,
its tab takes the project's name and its color.

## Where to go next

- [Using Bridge](using.md): tabs, workspaces, the keyboard, and what happens when
  you quit.
- [beacon and events](beacon-and-events.md): how tabs get their colors, and the
  panel that shows what your sessions' plugins announce.
- [Settings](settings.md): the font, and the files Bridge keeps.
- [Develop](develop/architecture.md): how Bridge is put together, and why.

> [!WARNING]
> **Quitting leaves your sessions running.** ⌘Q hibernates without asking: every
> session keeps running, Claude Code included, and the next launch reattaches
> them. To end a session, close its tab (right-click › Close Tab…) or `exit` it.
>
> **A tab's color needs beacon.** Without beacon installed in the Claude Code
> session, a tab shows its folder and stays gray, whatever the session is doing.
>
> **zellij's bars stay hidden.** Bridge starts every session with zellij's tab
> and status bars hidden. zellij's own Shift+Z in pane mode brings them back,
> but in zellij 0.47 bars shown after a tab with split panes was resized land in
> the wrong place, and only a new tab clears it.
