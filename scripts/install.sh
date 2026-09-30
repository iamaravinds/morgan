#!/bin/bash
# Copy the built app to /Applications so "Launch at login" works reliably.
set -euo pipefail
cd "$(dirname "$0")/.."
./scripts/build.sh release
pkill -x Morgan 2>/dev/null || true
rm -rf /Applications/Morgan.app
cp -R build/Morgan.app /Applications/Morgan.app
open /Applications/Morgan.app
# shell helper: morgan-notify <cmd> → Morgan reports when it finishes
if ln -sf "$PWD/scripts/morgan-notify" /usr/local/bin/morgan-notify 2>/dev/null; then
  echo "🔔 morgan-notify linked into /usr/local/bin"
else
  echo "🔔 add $PWD/scripts to your PATH for morgan-notify (or: sudo ln -sf $PWD/scripts/morgan-notify /usr/local/bin/)"
fi
echo "ℹ️  Optional: scripts/install-claude-hooks.sh to have Morgan watch your Claude Code sessions."
echo "ℹ️  Optional: claude mcp add --scope user morgan -- $PWD/scripts/morgan-mcp   (lets Claude hand Morgan to-dos, reminders, notes…)"
echo "📦 Installed to /Applications/Morgan.app"
