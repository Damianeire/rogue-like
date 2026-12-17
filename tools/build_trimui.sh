#!/bin/bash
# Build dist/DungeonPrimetime-TrimUI.zip: a self-contained app folder for the TrimUI
# Smart Pro's Apps folder (stock firmware or CrossMix). Bundles the LOVE 11.5 runtime.
set -e
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"
VERSION=$(sed -n 's/.*"\(.*\)".*/\1/p' game/src/core/version.lua)
DIST="$ROOT/dist"
APP="$DIST/trimui-build/DungeonPrimetime"
rm -rf "$DIST/trimui-build" "$DIST/DungeonPrimetime-TrimUI.zip"
mkdir -p "$APP"
# src/dev/ (the F1 dev chat) is development-only and never ships
(cd game && zip -9 -q -r -X "$APP/dungeonprimetime.love" . -x '*.DS_Store' -x 'src/dev/*')
"$ROOT/tools/check_release.sh" "$APP/dungeonprimetime.love"
cp trimui/launch.sh trimui/config.json trimui/icon.png "$APP/"
cp -r trimui/runtime "$APP/runtime"
chmod +x "$APP/launch.sh" "$APP/runtime/love"
echo "$VERSION" > "$APP/version.txt"
cp port/README.md "$APP/README.txt"
(cd "$DIST/trimui-build" && zip -9 -q -r -X "$DIST/DungeonPrimetime-TrimUI.zip" DungeonPrimetime)
rm -rf "$DIST/trimui-build"
echo "Built v$VERSION -> dist/DungeonPrimetime-TrimUI.zip ($(du -h "$DIST/DungeonPrimetime-TrimUI.zip" | cut -f1))"
