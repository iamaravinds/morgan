#!/bin/bash
# Wire Claude Code's Stop and Notification hooks to Morgan, so Morgan tells you when any Claude session
# finishes or is waiting on you (and jumps you back to that terminal). Idempotent; backs up settings first.
set -euo pipefail

SETTINGS="$HOME/.claude/settings.json"
HOOK="$(cd "$(dirname "$0")" && pwd)/morgan-claude-hook"
chmod +x "$HOOK" 2>/dev/null || true

case "${1:-install}" in
  uninstall)
    MODE=uninstall ;;
  *)
    MODE=install ;;
esac

[ -f "$SETTINGS" ] || echo '{}' > "$SETTINGS"
cp "$SETTINGS" "$SETTINGS.morgan-bak"

HOOK="$HOOK" MODE="$MODE" python3 - "$SETTINGS" <<'PY'
import json, os, sys
path = sys.argv[1]
hook = os.environ["HOOK"]
mode = os.environ["MODE"]
d = json.load(open(path))
hooks = d.setdefault("hooks", {})
cmd = {"type": "command", "command": hook}

def strip(evt):
    arr = hooks.get(evt, [])
    for group in arr:
        group["hooks"] = [h for h in group.get("hooks", []) if "morgan-claude-hook" not in (h.get("command") or "")]
    arr = [g for g in arr if g.get("hooks")]
    if arr: hooks[evt] = arr
    else: hooks.pop(evt, None)

for evt in ("Stop", "Notification", "UserPromptSubmit", "SessionEnd"):
    strip(evt)
    if mode == "install":
        hooks.setdefault(evt, []).append({"matcher": "", "hooks": [cmd]})

if not hooks: d.pop("hooks", None)
json.dump(d, open(path, "w"), indent=2)
print(f"{mode}ed Morgan hooks (Stop, Notification) in {path}")
PY

if [ "$MODE" = "install" ]; then
  echo "🪝  Done. New Claude Code sessions will report working / waiting / finished to Morgan."
  echo "    Turn it on in Morgan: say 'watch claude' (or Settings → General → Dev buddy)."
  echo "    Backup: $SETTINGS.morgan-bak   ·   Undo: $0 uninstall"
else
  echo "🧹  Removed Morgan's Claude hooks. Backup: $SETTINGS.morgan-bak"
fi
