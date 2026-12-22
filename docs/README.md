# <img src="favicon.svg" alt="" width="64" height="64" style="vertical-align: middle"> Bridge

**A modern terminal and session manager for AI-assisted development.** Bridge is a
Mac terminal built for running several coding agents at once. Think iTerm, minus the
overwhelming settings. Every session gets a tab down the left, and the tab shows
whether its agent is working, finished, or waiting on you.

<bridge-demo scene="attention">
Answering a blocked agent and getting back to your own work, without leaving the
keyboard.
</bridge-demo>

Underneath, each tab is a [zellij](https://github.com/zellij-org/zellij) session,
so it keeps running when Bridge is closed. The colors come from
[beacon](https://github.com/chris-peterson/beacon), a Claude Code plugin.

## What it's designed for

1. **[Minimize distractions](tour.md?id=minimize-distractions).** Color means a
   session's state and nothing else. No popups over your work, no toolbars.
2. **[Minimize keystrokes](tour.md?id=minimize-keystrokes).** Whatever opens is
   ready to type in, with the likeliest choice already picked.
3. **[Minimize reliance on the mouse](tour.md?id=minimize-reliance-on-the-mouse).**
   Getting around takes only the keyboard. Hold ⌘ to see the keys.
4. **[Intuitive behaviors](tour.md?id=intuitive-behaviors).** The shortcuts are the
   ones your browser and your Mac already taught you, and quitting doesn't stop your agents.

The [tour](tour.md) shows each one in motion.

## Settings

<bridge-settings-count>
iTerm2's settings next to Bridge's.
</bridge-settings-count>

Bridge prefers convention over configuration. You set only what's a matter of
personal preference, such as the [font and text size](settings.md?id=font).

## Quickstart

Bridge is built from source. You need Xcode (Swift 6) and `just`; the build
downloads zellij's latest official release and bundles it.

```bash
git clone https://github.com/chris-peterson/bridge
cd bridge
just install    # downloads zellij, then builds Bridge
just open
```

Right-click Bridge in the Dock, then **Options › Keep in Dock**.

Bridge opens with one tab. Press ⌘T for another, ⌘1 to ⌘9 to move between
them, and start Claude Code in any of them: once beacon has seen the session,
its tab takes the project's name and its color.

## Where to go next

- [Tour](tour.md): how Bridge behaves, animated.
- [Using Bridge](using.md): tabs, workspaces, the keyboard, and what happens when
  you quit.
- [beacon and events](beacon-and-events.md): how tabs get their colors, and the
  panel that shows what your sessions' plugins announce.
- [Settings](settings.md): the font, and the files Bridge keeps.
- [Develop](develop/architecture.md): how Bridge is put together, and why.

> [!WARNING]
> **Quitting leaves your sessions running.** ⌘Q doesn't ask: every
> session keeps running, Claude Code included, and the next launch reattaches
> them. To end a session, close its tab (⌘W) or `exit` it.
>
> **A tab's color needs beacon.** Without beacon installed in the Claude Code
> session, a tab shows its folder and stays gray, whatever the session is doing.
>
> **zellij's bars stay hidden.** Bridge starts every session with zellij's tab
> and status bars hidden. zellij's own Shift+Z in pane mode brings them back,
> but in zellij 0.46 bars shown after a tab with split panes was resized land in
> the wrong place, and only a new tab clears it.
