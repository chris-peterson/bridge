# Bridge

**[Read the docs](https://chris-peterson.github.io/bridge/)**

A macOS terminal for [zellij](https://github.com/zellij-org/zellij) sessions, with
stacked tabs down the left that [beacon](https://github.com/chris-peterson/beacon)
paints with each AI coding session's state. Using it is in the docs; this page is
for working on it.

## Build

Needs Xcode (Swift 6), Rust, `just`, and a zellij checkout; Bridge bundles the
zellij it builds from that checkout.

```bash
just install    # builds zellij from $ZELLIJ_SRC (default ~/src/github/zellij-org/zellij), bundles, copies to ~/Applications
just open
```

The first zellij build takes about ten minutes; later builds reuse
`.build/zellij-target`, and the checkout's own `target/` is never touched. To
bundle a zellij you already have instead, set `BRIDGE_ZELLIJ=/path/to/zellij`.

## Develop

```bash
just test       # unit tests
just dev        # build and open Bridge Dev beside the installed Bridge
just run        # run from source against .build's zellij (also Bridge Dev)
just bundle     # build/Bridge.app, what `just install` installs
just log        # tail Bridge's log; `just log "Bridge Dev"` for Dev's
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
