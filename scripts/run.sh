#!/bin/bash
# Build + (re)launch Morgan.
set -euo pipefail
cd "$(dirname "$0")/.."
./scripts/build.sh "${1:-release}"
pkill -x Morgan 2>/dev/null || true
sleep 0.3
open build/Morgan.app
echo "🚀 Morgan launched (menu bar icon top-right)."
