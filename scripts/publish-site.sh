#!/bin/bash
# Push site/ to a public GitHub repository of its own (the app's code stays in this private one); GitHub Pages serves it
# for free from that repository's main branch. Needs only git over the personal SSH alias. Create the repository first,
# on the web (github.com/new → morgan-site, Public, empty) or with GITHUB_TOKEN set (a classic token with the repo scope):
# then this script creates it and turns on Pages through the API; without a token, turn Pages on once in the web settings.
#   scripts/publish-site.sh                      # iamaravinds/morgan-site → https://iamaravinds.github.io/morgan-site/
#   SITE_REPO=you/other scripts/publish-site.sh
set -euo pipefail
cd "$(dirname "$0")/.."
OWNER=iamaravinds
REPO="${SITE_REPO:-$OWNER/morgan-site}"
API="https://api.github.com"
auth=(-H "Accept: application/vnd.github+json" -H "Authorization: Bearer ${GITHUB_TOKEN:-}")
if [ -n "${GITHUB_TOKEN:-}" ] && ! curl -fsS "${auth[@]}" "$API/repos/$REPO" >/dev/null 2>&1; then
  curl -fsS "${auth[@]}" -X POST "$API/user/repos" -d "{\"name\":\"${REPO#*/}\",\"private\":false,\"description\":\"MORGAN: a personal assistant for your Mac that really does things for you\"}" >/dev/null
  echo "created $REPO (public)"
fi
SSH="git@github.com-personal:$REPO.git"                      # the personal SSH alias; plain HTTPS here goes to the work account
git ls-remote "$SSH" >/dev/null 2>&1 || { echo "cannot reach $SSH: create the repository first (github.com/new, name ${REPO#*/}, Public, no README) or set GITHUB_TOKEN"; exit 1; }
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT
if ! git clone -q "$SSH" "$tmp/repo" 2>/dev/null; then git init -q "$tmp/repo"; git -C "$tmp/repo" remote add origin "$SSH"; fi
rsync -a --delete --exclude .git site/ "$tmp/repo/"
touch "$tmp/repo/.nojekyll"
git -C "$tmp/repo" add -A
git -C "$tmp/repo" -c user.name="$OWNER" -c user.email="$OWNER@users.noreply.github.com" commit -q -m "site $(date +%Y-%m-%d)" || echo "site unchanged"
git -C "$tmp/repo" branch -M main
git -C "$tmp/repo" push -q -u origin main
if [ -n "${GITHUB_TOKEN:-}" ]; then
  curl -fsS "${auth[@]}" -X POST "$API/repos/$REPO/pages" -d '{"build_type":"legacy","source":{"branch":"main","path":"/"}}' >/dev/null 2>&1 \
    || curl -fsS "${auth[@]}" -X PUT "$API/repos/$REPO/pages" -d '{"build_type":"legacy","source":{"branch":"main","path":"/"}}' >/dev/null 2>&1 || true
  echo "✅ pushed; Pages set to main. https://$OWNER.github.io/${REPO#*/}/  (the first build takes a minute)"
else
  echo "✅ pushed. Turn Pages on once: github.com/$REPO/settings/pages → Deploy from a branch → main, / (root) → Save. Then: https://$OWNER.github.io/${REPO#*/}/"
fi
