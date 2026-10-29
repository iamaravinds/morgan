#!/bin/bash
# test.sh — build, then run every check that needs no screen: the test suite, scene validation, the vector engine.
set -u
cd "$(dirname "$0")/.."
./scripts/build.sh >/dev/null 2>&1 || { echo "build failed"; ./scripts/build.sh 2>&1 | grep -E "error:" | head -20; exit 1; }
M=build/Morgan.app/Contents/MacOS/Morgan
status=0
echo "▶ test suite";      "$M" --test || status=1
echo "▶ scenes";          "$M" --validate | tail -1 || status=1
echo "▶ vector engine";   "$M" --vec-check | tail -1 || status=1
echo "▶ day map readers"; "$M" --daymap-selftest | grep -c "" >/dev/null || status=1
[ $status -eq 0 ] && echo "✅ all checks passed" || echo "❌ something failed"
exit $status
