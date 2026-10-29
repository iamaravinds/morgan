#!/bin/bash
# Build the release app and wrap it in a disk image: dist/Morgan-<version>.dmg (+ .sha256), and dist/Morgan.dmg for the
# stable download link. The app is signed with the local "Morgan Dev" identity, not notarised: the install guide covers
# the one-time right-click → Open.
set -euo pipefail
cd "$(dirname "$0")/.."
./scripts/build.sh release >/dev/null
APP=build/Morgan.app
VERSION=$(defaults read "$PWD/$APP/Contents/Info.plist" CFBundleShortVersionString)
rm -rf dist/stage && mkdir -p dist/stage
cp -R "$APP" dist/stage/Morgan.app
ln -s /Applications dist/stage/Applications
OUT="dist/Morgan-$VERSION.dmg"
rm -f "$OUT" dist/Morgan.dmg
hdiutil create -volname "Morgan $VERSION" -srcfolder dist/stage -ov -format UDZO -quiet "$OUT"
cp "$OUT" dist/Morgan.dmg
shasum -a 256 "$OUT" | tee "$OUT.sha256"
SUM=$(cut -d' ' -f1 "$OUT.sha256")
cat > dist/RELEASE_NOTES.md <<NOTES
MORGAN $VERSION for macOS 14 or later, Apple silicon.

Download Morgan.dmg, drag MORGAN into Applications, then right-click it and choose Open the first time (it is signed by its developer, not through Apple's notary service).

SHA-256 of Morgan-$VERSION.dmg: $SUM
NOTES
rm -rf dist/stage
echo "✅ $OUT ($(du -h "$OUT" | cut -f1))"
