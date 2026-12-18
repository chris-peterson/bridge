#!/usr/bin/env bash
# Builds build/Bridge.app: the Swift app, zellij built from the checkout at $ZELLIJ_SRC
# (or the binary at $BRIDGE_ZELLIJ), the icon, and the fonts in fonts/. Ad-hoc signed, so it runs and pins in the Dock.
#
# --dev builds build/Bridge Dev.app instead: a separate app (bundle id, state folder, session
# names, Dock icon) for trying changes beside the Bridge you use. Only Bridge Dev answers the
# debug hook.
set -euo pipefail

root="$(cd "$(dirname "$0")/.." && pwd)"
cd "$root"

channel="release"
[[ "${1:-}" == "--dev" ]] && channel="dev"
if [[ "$channel" == "dev" ]]; then
  name="Bridge Dev"
  bundle_id="codes.bridgeai.bridge.dev"
else
  name="Bridge"
  bundle_id="codes.bridgeai.bridge"
fi

version="${BRIDGE_VERSION:-$(git describe --tags --always 2>/dev/null || echo 0.1.0)}"
version="${version#v}"
app="build/$name.app"
zellij="${BRIDGE_ZELLIJ:-}"

if [[ -z "$zellij" ]]; then
  "$root/scripts/build-zellij.sh"
  zellij="$root/.build/zellij-target/release/zellij"
fi
[[ -x "$zellij" ]] || { echo "no zellij at $zellij" >&2; exit 1; }

swift build -c release --product Bridge
bin="$(swift build -c release --show-bin-path)/Bridge"

icon_dir=".build/icon-$channel"
icon_png="$icon_dir/AppIcon.png"
iconset="$icon_dir/AppIcon.iconset"
if [[ ! -f "$icon_dir/AppIcon.icns" || scripts/make-icon.swift -nt "$icon_dir/AppIcon.icns" ]]; then
  mkdir -p "$iconset"
  if [[ "$channel" == "dev" ]]; then
    swift scripts/make-icon.swift "$icon_png" --dev >/dev/null
  else
    swift scripts/make-icon.swift "$icon_png" >/dev/null
  fi
  for size in 16 32 128 256 512; do
    sips -z "$size" "$size" "$icon_png" --out "$iconset/icon_${size}x${size}.png" >/dev/null
    sips -z $((size * 2)) $((size * 2)) "$icon_png" --out "$iconset/icon_${size}x${size}@2x.png" >/dev/null
  done
  iconutil -c icns "$iconset" -o "$icon_dir/AppIcon.icns"
fi

rm -rf "$app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp "$bin" "$app/Contents/MacOS/Bridge"
cp "$zellij" "$app/Contents/MacOS/zellij"
cp "$icon_dir/AppIcon.icns" "$app/Contents/Resources/AppIcon.icns"
# The bundled terminal fonts, with their licenses; ATSApplicationFontsPath makes them Bridge's own.
mkdir -p "$app/Contents/Resources/Fonts"
cp -R fonts/. "$app/Contents/Resources/Fonts/"

cat > "$app/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleDevelopmentRegion</key><string>en</string>
  <key>CFBundleExecutable</key><string>Bridge</string>
  <key>CFBundleIconFile</key><string>AppIcon</string>
  <key>ATSApplicationFontsPath</key><string>Fonts</string>
  <key>CFBundleIdentifier</key><string>${bundle_id}</string>
  <key>CFBundleInfoDictionaryVersion</key><string>6.0</string>
  <key>CFBundleName</key><string>${name}</string>
  <key>CFBundleDisplayName</key><string>${name}</string>
  <key>BridgeChannel</key><string>${channel}</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>${version}</string>
  <key>CFBundleVersion</key><string>${version}</string>
  <key>LSApplicationCategoryType</key><string>public.app-category.developer-tools</string>
  <key>LSMinimumSystemVersion</key><string>14.0</string>
  <key>NSHighResolutionCapable</key><true/>
  <key>NSPrincipalClass</key><string>NSApplication</string>
  <key>NSCalendarsFullAccessUsageDescription</key><string>The calendar page lists the day's meetings, with each one's Zoom link while it starts.</string>
  <key>NSHumanReadableCopyright</key><string>Terminal sessions by zellij, drawn by SwiftTerm; tab status by beacon.</string>
</dict>
</plist>
PLIST

codesign --force --sign - "$app/Contents/MacOS/zellij"
codesign --force --sign - "$app"
echo "built $app ($version, zellij $("$zellij" --version | awk '{print $2}'))"
