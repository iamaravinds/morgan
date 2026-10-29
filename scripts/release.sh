#!/bin/bash
# Make the DMG and publish it as a GitHub release on the public site repository (asset name Morgan.dmg, so the site's
# download link stays stable). Works with GITHUB_TOKEN and curl; no gh needed. Without a token it writes the notes and
# tells you what to drag onto the web form.
#   GITHUB_TOKEN=… scripts/release.sh            # draft release v<version> on iamaravinds/morgan-site
#   GITHUB_TOKEN=… scripts/release.sh --publish  # publish it instead of leaving a draft
set -euo pipefail
cd "$(dirname "$0")/.."
OWNER=iamaravinds
REPO="${SITE_REPO:-$OWNER/morgan-site}"
API="https://api.github.com"
./scripts/make-dmg.sh
VERSION=$(defaults read "$PWD/build/Morgan.app/Contents/Info.plist" CFBundleShortVersionString)
if [ -z "${GITHUB_TOKEN:-}" ]; then
  echo "No GITHUB_TOKEN. On the web: github.com/$REPO/releases/new → tag v$VERSION (create on main) → title 'MORGAN $VERSION' →"
  echo "paste dist/RELEASE_NOTES.md → drag dist/Morgan.dmg and dist/Morgan-$VERSION.dmg.sha256 into the assets box → Publish."
  exit 0
fi
auth=(-H "Accept: application/vnd.github+json" -H "Authorization: Bearer $GITHUB_TOKEN")
DRAFT=true; [ "${1:-}" = "--publish" ] && DRAFT=false
body=$(python3 -c 'import json,sys; print(json.dumps(open(sys.argv[1]).read()))' dist/RELEASE_NOTES.md)
rel=$(curl -fsS "${auth[@]}" -X POST "$API/repos/$REPO/releases" -d "{\"tag_name\":\"v$VERSION\",\"target_commitish\":\"main\",\"name\":\"MORGAN $VERSION\",\"body\":$body,\"draft\":$DRAFT}")
id=$(python3 -c 'import json,sys; print(json.load(sys.stdin)["id"])' <<< "$rel")
for f in "dist/Morgan.dmg" "dist/Morgan-$VERSION.dmg.sha256"; do
  curl -fsS "${auth[@]}" -H "Content-Type: application/octet-stream" --data-binary @"$f" "https://uploads.github.com/repos/$REPO/releases/$id/assets?name=$(basename "$f")" >/dev/null
  echo "uploaded $(basename "$f")"
done
echo "✅ release v$VERSION $([ "$DRAFT" = true ] && echo '(draft)'): https://github.com/$REPO/releases"
