#!/usr/bin/env bash
# Downloads zellij's latest official release for this Mac into .build/zellij and prints the
# binary's path (everything else goes to stderr). Downloads only when the latest release isn't
# the copy already there; when GitHub can't be reached, that copy serves.
set -euo pipefail

root="$(cd "$(dirname "$0")/.." && pwd)"
releases="https://github.com/zellij-org/zellij/releases"
dir="$root/.build/zellij"
zellij="$dir/zellij"

case "$(uname -m)" in
  arm64) target="aarch64-apple-darwin" ;;
  x86_64) target="x86_64-apple-darwin" ;;
  *) echo "zellij has no macOS release for $(uname -m)" >&2; exit 1 ;;
esac

have=""
[[ -x "$zellij" ]] && have="$("$zellij" --version | awk '{print $2}')"

mkdir -p "$dir"
tmp="$(mktemp -d "$dir/download.XXXXXX")"
trap 'rm -rf "$tmp"' EXIT
fetch() { curl -fsSL --retry 2 --connect-timeout 10 "$@"; }

# releases/latest redirects to the newest full release's tag, prereleases left out. The API
# says the same but limits how often it answers without a login.
if ! fetch -I -o /dev/null -w '%{url_effective}\n' "$releases/latest" > "$tmp/latest"; then
  [[ -n "$have" ]] || { echo "can't reach $releases, and no zellij is downloaded yet" >&2; exit 1; }
  echo "can't reach $releases; using zellij $have, already downloaded" >&2
  echo "$zellij"
  exit 0
fi
read -r latest < "$tmp/latest"
tag="${latest##*/}"
[[ "$tag" =~ ^v[0-9]+(\.[0-9]+)+$ ]] || { echo "no release tag in $latest" >&2; exit 1; }

if [[ "$have" != "${tag#v}" ]]; then
  echo "downloading zellij ${tag#v} ($target)" >&2
  fetch -o "$tmp/zellij.tar.gz" "$releases/download/$tag/zellij-$target.tar.gz"
  fetch -o "$tmp/sha256sum" "$releases/download/$tag/zellij-$target.sha256sum"
  tar -xzf "$tmp/zellij.tar.gz" -C "$tmp" zellij
  # The published checksum is the binary's, not the archive's.
  read -r want _ < "$tmp/sha256sum"
  got="$(shasum -a 256 "$tmp/zellij" | awk '{print $1}')"
  [[ "$got" == "$want" ]] || { echo "zellij $tag: checksum is $got, its release says $want" >&2; exit 1; }
  mv -f "$tmp/zellij" "$zellij"
fi
echo "$zellij"
