# Bridge

**[Read the docs](https://chris-peterson.github.io/bridge/)**

A modern macOS terminal and session manager for AI-assisted development. Each tab is
a [zellij](https://github.com/zellij-org/zellij) session, stacked down the left and
painted by [beacon](https://github.com/chris-peterson/beacon) with its AI coding
session's state. Using it is in the docs; this page is for working on it.

## Build

Needs Xcode (Swift 6) and `just`. Bridge bundles zellij's latest official
release, which the build downloads.

```bash
just install    # downloads zellij, builds Bridge, bundles, copies to ~/Applications
just open
```

Each build checks for a newer zellij release and downloads it into
`.build/zellij` only when there is one; offline, it bundles the copy already
there. To bundle another zellij instead, set `BRIDGE_ZELLIJ=/path/to/zellij`.

## Develop

```bash
just test       # unit tests
just dev        # build and open Bridge Dev beside the installed Bridge
just run        # run from source against the same zellij (also Bridge Dev)
just bundle     # build/Bridge.app, what `just install` installs
just log        # tail Bridge's log; `just log "Bridge Dev"` for Dev's
just clean-sessions   # end the sessions Bridge Dev left running, after asking
just docs       # preview the docs site
```

Try changes in Bridge Dev, a second app built by `scripts/bundle.sh --dev` with
its own bundle id, Dock icon, state folder (`Application Support/Bridge Dev`),
and session names (`bridge-dev-<id>`), so it never touches the tabs in the
Bridge you're working in. Bridge Dev can be driven from a script: post the
distributed notification `codes.bridgeai.bridge.dev.debug` with an `action`
(listed in `DebugHook.swift`).

How the code is laid out, and why it's built the way it is, is in
[Architecture](docs/develop/architecture.md) and
[Decisions](docs/develop/decisions.md). The requirements are in
[SPEC.md](SPEC.md), with their coverage in [STATUS.md](STATUS.md).
