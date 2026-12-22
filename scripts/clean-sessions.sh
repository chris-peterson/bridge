#!/usr/bin/env bash
# Ends the zellij sessions Bridge and Bridge Dev have left running: every one of Bridge Dev's,
# along with the tabs it saved (it would start them again at its next launch), and those of the
# installed Bridge that none of its saved tabs claims. Lists them and asks first; -y doesn't ask.
set -euo pipefail

root="$(cd "$(dirname "$0")/.." && pwd)"
support="$HOME/Library/Application Support"
id='[a-km-np-z2-9]{6}' # Zellij.idAlphabet and idLength

yes=false
case "${1:-}" in
  "") ;;
  -y | --yes) yes=true ;;
  *) echo "usage: just clean-sessions [-y]" >&2; exit 2 ;;
esac

zellij=""
for candidate in "${BRIDGE_ZELLIJ:-}" "$HOME/Applications/Bridge.app/Contents/MacOS/zellij" \
  "$root/build/Bridge Dev.app/Contents/MacOS/zellij" "$root/.build/zellij/zellij"; do
  if [[ -n "$candidate" && -x "$candidate" ]]; then zellij="$candidate"; break; fi
done
[[ -n "$zellij" ]] || { echo "no zellij here yet: run \`just zellij\` first" >&2; exit 1; }

# `just run` is Bridge Dev too, straight out of .build.
dev_open() { pgrep -f '(Bridge Dev\.app/Contents/MacOS|/\.build/.*)/Bridge$' >/dev/null; }
bridge_open() { pgrep -f 'Bridge\.app/Contents/MacOS/Bridge$' >/dev/null; }

# zellij fails when there are no sessions at all.
sessions="$("$zellij" list-sessions --no-formatting 2>/dev/null || true)"
ending=()

if ! dev_open; then
  while read -r name _; do
    if [[ "$name" =~ ^bridge-dev-$id$ ]]; then ending+=("$name"); fi
  done <<< "$sessions"
elif grep -qE "^bridge-dev-$id " <<< "$sessions"; then
  echo "Bridge Dev is open, so its sessions stay. To end them and quit it: just debug discard"
fi

# Without a state file there's no telling a leftover from a tab, so nothing of Bridge's goes.
state="$support/Bridge/state.kdl"
if [[ -r "$state" ]]; then
  while read -r name rest; do
    [[ "$name" =~ ^bridge-$id$ ]] || continue
    if grep -qF "session=\"$name\"" "$state"; then continue; fi
    # An open Bridge saves a new tab a moment after starting it, and keeps a closed tab's ended
    # session for ⇧⌘T.
    if pgrep -f "attach --create $name( |$)" >/dev/null; then continue; fi
    if [[ "$rest" == *EXITED* ]] && bridge_open; then continue; fi
    ending+=("$name")
  done <<< "$sessions"
fi

count=${#ending[@]}
if (( count == 0 )); then echo "no sessions to clean up"; exit 0; fi
noun="sessions"
if (( count == 1 )); then noun="session"; fi

# What each one runs, since an agent may still be working in it.
for name in "${ending[@]}"; do
  if grep -q "^$name .*EXITED" <<< "$sessions"; then
    running="(ended)"
  else
    running="$("$zellij" --session "$name" action list-panes --all --json 2>/dev/null \
      | grep -oE '"pane_command": *"([^"\\]|\\.)*"' | sed -E 's/^"pane_command": *"(.*)"$/\1/' | paste -sd, - || true)"
  fi
  printf '  %s  %s\n' "$name" "$running"
done

if ! $yes; then
  answer=""
  read -r -p "End $count $noun, and whatever runs in them? [y/N] " answer || echo
  [[ "$answer" == [yY]* ]] || { echo "nothing ended"; exit 0; }
fi

dev=false
for name in "${ending[@]}"; do
  if [[ "$name" == bridge-dev-* ]]; then dev=true; fi
done
if $dev && dev_open; then echo "Bridge Dev was opened in the meantime: nothing ended" >&2; exit 1; fi

failed=0
for name in "${ending[@]}"; do
  "$zellij" delete-session --force "$name" >/dev/null || { echo "couldn't end $name" >&2; failed=$((failed + 1)); }
done

# Bridge Dev starts fresh, knowing only where its window was (AppDelegate.saveFreshStart).
state="$support/Bridge Dev/state.kdl"
if $dev && [[ -f "$state" ]]; then
  kept="$(grep -E '^(//|version |window )' "$state" || true)"
  printf '%s\n' "$kept" > "$state"
fi

echo "ended $((count - failed)) of $count $noun"
(( failed == 0 ))
