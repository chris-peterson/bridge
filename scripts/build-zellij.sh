#!/usr/bin/env bash
# Builds zellij from the checkout at $ZELLIJ_SRC into this repo's .build, leaving the checkout's
# own target directory alone. Cargo skips the work when nothing changed.
set -euo pipefail

root="$(cd "$(dirname "$0")/.." && pwd)"
src="${ZELLIJ_SRC:-$HOME/src/github/zellij-org/zellij}"
[[ -f "$src/Cargo.toml" ]] || { echo "no zellij checkout at $src (set ZELLIJ_SRC)" >&2; exit 1; }

echo "building zellij from $src ($(git -C "$src" describe --tags --always 2>/dev/null || echo unknown))"
CARGO_TARGET_DIR="$root/.build/zellij-target" \
  cargo build --release --locked --manifest-path "$src/Cargo.toml" --bin zellij
