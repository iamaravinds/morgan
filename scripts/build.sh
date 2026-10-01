#!/bin/bash
# Build Morgan.app from the Swift package. No Xcode project needed (CommandLineTools is enough).
set -euo pipefail
cd "$(dirname "$0")/.."

CONFIG="${1:-release}"

# Toolchain guard. The macOS 27 SDK's SwiftUI implements `@State` as a macro whose plugin (SwiftUIMacros) ships only
# with Xcode, so with the Command Line Tools alone `swift build` fails: "plugin for module 'SwiftUIMacros' not found".
# In that case build against the newest installed SDK whose SwiftUI still has @State as a plain property wrapper (26.x
# runs fine on macOS 27; the deployment target stays 14.0). Older SDKs also reference SwiftUIMacros, but only for
# @Entry / @Animatable, which Morgan does not use, so the test is specifically for StateMacro.
# Override by exporting SDKROOT=/path/to/MacOSX.sdk yourself.
state_is_macro() {   # $1 = SDK path; true when its SwiftUI declares @State via the SwiftUIMacros plugin
  grep -qs 'type: "StateMacro"' "$1"/System/Library/Frameworks/SwiftUI*.framework/Modules/*.swiftmodule/arm64*-apple-macos.swiftinterface 2>/dev/null
}
if [ -z "${SDKROOT:-}" ]; then
  ACTIVE_SDK="$(xcrun --show-sdk-path 2>/dev/null || true)"
  DEV="$(xcode-select -p 2>/dev/null || true)"
  HAS_PLUGIN=no
  for d in "$DEV/usr/lib/swift/host/plugins" "$DEV/Toolchains/XcodeDefault.xctoolchain/usr/lib/swift/host/plugins"; do
    [ -e "$d/libSwiftUIMacros.dylib" ] && HAS_PLUGIN=yes
  done
  if [ -n "$ACTIVE_SDK" ] && [ "$HAS_PLUGIN" = no ] && state_is_macro "$ACTIVE_SDK"; then
    for sdk in $(ls -d "$(dirname "$ACTIVE_SDK")"/MacOSX[0-9]*.[0-9]*.sdk 2>/dev/null | sort -rV || true); do
      if ! state_is_macro "$sdk"; then export SDKROOT="$sdk"; break; fi
    done
    if [ -n "${SDKROOT:-}" ]; then
      echo "ℹ️  This toolchain lacks the SwiftUIMacros plugin that $(basename "$ACTIVE_SDK") needs; building against $(basename "$SDKROOT") instead."
    else
      echo "⚠️  This toolchain lacks the SwiftUIMacros plugin and no older SDK is installed. Install Xcode, or export SDKROOT pointing at an SDK whose SwiftUI predates the @State macro." >&2
    fi
  fi
fi

echo "▶ swift build -c $CONFIG${SDKROOT:+  (SDKROOT=$SDKROOT)}"
swift build -c "$CONFIG" 2>&1 | grep -v "^\[" | tail -20

BIN=".build/$CONFIG/Morgan"
APP="build/Morgan.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN" "$APP/Contents/MacOS/Morgan"
cp Info.plist "$APP/Contents/Info.plist"

# App icon: MORGAN's lattice, rendered by the binary itself.
ICONSET="build/AppIcon.iconset"
rm -rf "$ICONSET"; mkdir -p "$ICONSET"
"$BIN" --render-icon build/icon_1024.png
for s in 16 32 128 256 512; do
  sips -z $s $s build/icon_1024.png --out "$ICONSET/icon_${s}x${s}.png" >/dev/null
  d=$((s*2))
  sips -z $d $d build/icon_1024.png --out "$ICONSET/icon_${s}x${s}@2x.png" >/dev/null
done
iconutil -c icns "$ICONSET" -o "$APP/Contents/Resources/AppIcon.icns"

# Sign with a stable identity when one exists ("Morgan Dev", a self-signed code-signing certificate in the login keychain;
# see docs/DEVELOPMENT.md). macOS ties Screen Recording and the other privacy grants to the app's code identity: an
# ad-hoc signature changes with every build and silently breaks the grant, a certificate keeps it across rebuilds.
if security find-identity -v -p codesigning 2>/dev/null | grep -q '"Morgan Dev"'; then
  codesign --force --deep --sign "Morgan Dev" --identifier com.aravind.morgan "$APP" 2>/dev/null || codesign --force --deep --sign - "$APP" 2>/dev/null || true
else
  codesign --force --deep --sign - "$APP" 2>/dev/null || true
fi
echo "✅ Built $APP"
