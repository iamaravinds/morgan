#!/bin/bash
# Build Morgan.app from the Swift package. No Xcode project needed (CommandLineTools is enough).
set -euo pipefail
cd "$(dirname "$0")/.."

CONFIG="${1:-release}"
echo "▶ swift build -c $CONFIG"
swift build -c "$CONFIG" 2>&1 | grep -v "^\[" | tail -20

BIN=".build/$CONFIG/Morgan"
APP="build/Morgan.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN" "$APP/Contents/MacOS/Morgan"
cp Info.plist "$APP/Contents/Info.plist"

# App icon: rendered from the pixel sprite by the binary itself.
ICONSET="build/AppIcon.iconset"
rm -rf "$ICONSET"; mkdir -p "$ICONSET"
"$BIN" --render-icon build/icon_1024.png
for s in 16 32 128 256 512; do
  sips -z $s $s build/icon_1024.png --out "$ICONSET/icon_${s}x${s}.png" >/dev/null
  d=$((s*2))
  sips -z $d $d build/icon_1024.png --out "$ICONSET/icon_${s}x${s}@2x.png" >/dev/null
done
iconutil -c icns "$ICONSET" -o "$APP/Contents/Resources/AppIcon.icns"

codesign --force --deep --sign - "$APP" 2>/dev/null || true
echo "✅ Built $APP"
