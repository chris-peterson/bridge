# Bridge: a macOS terminal for zellij sessions, with beacon-painted stacked tabs.

set shell := ["bash", "-euo", "pipefail", "-c"]

# List the recipes
[private]
default:
    @just --list --unsorted

# Build Bridge.app into build/ (zellij's latest release included)
[group('build')]
bundle:
    scripts/bundle.sh

# Download zellij's latest release, if it isn't here already
[group('build')]
zellij:
    scripts/fetch-zellij.sh

# Install Bridge.app into ~/Applications, where the Dock can keep it
[group('install')]
install: bundle
    mkdir -p ~/Applications
    rm -rf ~/Applications/Bridge.app
    cp -R build/Bridge.app ~/Applications/Bridge.app
    @echo "installed ~/Applications/Bridge.app: open it, then right-click its Dock icon › Options › Keep in Dock"

# Open the installed app
[group('install')]
open:
    open ~/Applications/Bridge.app

# Build Bridge Dev.app and open it beside the installed Bridge, with its own tabs and state
[group('dev')]
dev:
    scripts/bundle.sh --dev
    open "build/Bridge Dev.app"

# Run the unit tests
[group('dev')]
test:
    swift test 2>&1 | grep -E "error|failed|Executed [0-9]+ tests" | tail -n 20

# Run from source against zellij's latest release (no bundle)
[group('dev')]
run:
    swift build
    zellij="$(scripts/fetch-zellij.sh)"; BRIDGE_ZELLIJ="$zellij" "$(swift build --show-bin-path)/Bridge"

# Drive Bridge Dev's front window through its debug hook: `just debug snapshot`, `just debug search:review` (actions in DebugHook.swift)
[group('dev')]
debug action:
    @osascript -l JavaScript -e 'ObjC.import("Foundation"); $.NSDistributedNotificationCenter.defaultCenter.postNotificationNameObjectUserInfoDeliverImmediately("codes.bridgeai.bridge.dev.debug", $(), $({action: "{{action}}"}), true)' >/dev/null

# Tail the log of Bridge, or of Bridge Dev with `just log "Bridge Dev"`
[group('dev')]
log app="Bridge":
    tail -n 50 -f ~/Library/Application\ Support/"{{app}}"/bridge.log

# End Bridge Dev's sessions, and Bridge's that no tab claims: lists them, then asks (`-y` doesn't ask)
[group('dev')]
clean-sessions *flags:
    @scripts/clean-sessions.sh {{flags}}

# Preview the docs site locally
docs:
    cp SPEC.md docs/SPEC.md
    npx docsify-cli serve docs --open
