# Working on Bridge

Read `README.md` first for the build, then `docs/develop/architecture.md` for the code layout and `docs/develop/decisions.md` for why it's built that way. A decision that changes goes into `decisions.md` in the same change. Its UX tenets (fewest keystrokes, search first) settle UI questions before taste does.

Bridge is spec-driven: `SPEC.md` holds the requirements and `STATUS.md` their coverage, both kept with sextant (`/sextant:spec-req`, `/sextant:spec-status`). A change in behavior updates the requirement and the ledger in the same commit.

- `just test` must pass; it runs headless. `swift build` must stay free of warnings.
- Build zellij only through `scripts/build-zellij.sh`, which targets `.build/zellij-target`. Never build inside the zellij checkout, whose working tree belongs to someone else.
- Test in Bridge Dev (`just dev`), never the installed Bridge: it is a separate app with its own state in `~/Library/Application Support/Bridge Dev/` and sessions named `bridge-dev-<id>`, so it never restores, adopts, or discards the user's own tabs. Its `discard` debug action ends Dev's sessions only.
- Bridge reads beacon's state directory and never writes to it. To exercise the beacon path, open Bridge Dev with `open --env BEACON_DATA_DIR=<dir> "build/Bridge Dev.app"` pointing at a scratch directory rather than writing fake sessions into the real one.
- Check UI changes by looking at them. Post the distributed notification `codes.bridgeai.bridge.dev.debug` with an `action` (see `DebugHook.swift`) and read `snapshot.png` from Bridge Dev's state folder. That capture leaves out the events and settings panel, a web view; its `panelSnapshot` action writes the panel alone to `panel.png`.
- To exercise the events panel, open Bridge Dev with `--env CLAUDE_CONFIG_DIR=<dir>` and write transcripts under `<dir>/projects`, rather than reading or adding to the user's own. Write them as Claude Code does: compact JSON, no spaces after colons. A view or layer render of the window misses SwiftTerm's rows and shows the terminal white; the hook's own-window capture is the one to trust.
