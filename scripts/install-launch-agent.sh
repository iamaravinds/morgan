#!/bin/bash
# Keep Morgan alive: a launchd agent starts it at login and restarts it after a crash or a kill (never after Quit).
#   scripts/install-launch-agent.sh            # uses build/Morgan.app
#   scripts/install-launch-agent.sh --remove   # stop managing it
# Restart the managed app after a build:  launchctl kickstart -k gui/$(id -u)/com.aravind.morgan
set -euo pipefail
cd "$(dirname "$0")/.."
LABEL=com.aravind.morgan
PLIST="$HOME/Library/LaunchAgents/$LABEL.plist"
if [ "${1:-}" = "--remove" ]; then
  launchctl bootout "gui/$(id -u)/$LABEL" 2>/dev/null || true
  rm -f "$PLIST"; echo "removed $LABEL"; exit 0
fi
APP="${1:-$PWD/build/Morgan.app}"; BIN="$APP/Contents/MacOS/Morgan"
[ -x "$BIN" ] || { echo "no app at $APP (run scripts/build.sh first)"; exit 1; }
mkdir -p "$HOME/Library/LaunchAgents"
cat > "$PLIST" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>Label</key><string>$LABEL</string>
  <key>ProgramArguments</key><array><string>$BIN</string></array>
  <key>EnvironmentVariables</key><dict><key>MORGAN_MANAGED</key><string>1</string></dict>
  <key>RunAtLoad</key><true/>
  <key>KeepAlive</key><dict><key>SuccessfulExit</key><false/></dict>
  <key>ThrottleInterval</key><integer>10</integer>
  <key>ProcessType</key><string>Interactive</string>
  <key>LimitLoadToSessionType</key><string>Aqua</string>
</dict></plist>
PLIST
launchctl bootout "gui/$(id -u)/$LABEL" 2>/dev/null || true
# stop a hand-launched copy (not the MCP servers, which are also called Morgan)
for p in $(pgrep -x Morgan); do ps -o command= -p "$p" | grep -q -- '--mcp' || kill "$p" 2>/dev/null || true; done
sleep 1
launchctl bootstrap "gui/$(id -u)" "$PLIST"
echo "✅ launchd keeps Morgan alive ($LABEL). Restart it after a build with: launchctl kickstart -k gui/$(id -u)/$LABEL"
