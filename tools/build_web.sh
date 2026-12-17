#!/bin/bash
# Build the browser version into dist/web (index.html, love.js, love.wasm, game.js, game.data).
# Uses love.js 11.4.1 (LOVE compiled to WebAssembly) in compatibility mode, so it runs on plain
# static hosting such as GitHub Pages (no special server headers needed). Needs node/npx.
set -e
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"
VERSION=$(sed -n 's/.*"\(.*\)".*/\1/p' game/src/core/version.lua)
OUT="$ROOT/dist/web"
TMP="$ROOT/dist/web-tmp"
rm -rf "$OUT" "$TMP"
mkdir -p "$TMP"
# src/dev/ (the F1 dev chat) is development-only and never ships
(cd game && zip -9 -q -r -X "$TMP/game.love" . -x '*.DS_Store' -x 'src/dev/*')
"$ROOT/tools/check_release.sh" "$TMP/game.love"
npx --yes love.js@11.4.1 -c -t "Hollowdeep" -m 67108864 "$TMP/game.love" "$OUT" > /dev/null
rm -rf "$TMP" "$OUT/theme"
cp web/index.html "$OUT/index.html"
echo "$VERSION" > "$OUT/version.txt"
echo "Built v$VERSION -> dist/web ($(du -sh "$OUT" | cut -f1))"
