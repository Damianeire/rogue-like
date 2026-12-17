#!/bin/bash
# Build dist/dungeonprimetime.zip (PortMaster port) and dist/dungeonprimetime.love.
set -e
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"
VERSION=$(sed -n 's/.*"\(.*\)".*/\1/p' game/src/core/version.lua)
DIST="$ROOT/dist"
BUILD="$DIST/build"
rm -rf "$BUILD" "$DIST/dungeonprimetime.zip" "$DIST/dungeonprimetime.love"
mkdir -p "$BUILD/dungeonprimetime"

# src/dev/ (the F1 dev chat) is development-only and never ships
(cd game && zip -9 -q -r -X "$DIST/dungeonprimetime.love" . -x '*.DS_Store' -x 'src/dev/*')
"$ROOT/tools/check_release.sh" "$DIST/dungeonprimetime.love"
cp "$DIST/dungeonprimetime.love" "$BUILD/dungeonprimetime/"
cp port/DungeonPrimetime.sh "$BUILD/"
chmod +x "$BUILD/DungeonPrimetime.sh"
cp port/port.json "$BUILD/dungeonprimetime/"
cp port/README.md "$BUILD/dungeonprimetime/"
(cd "$BUILD" && zip -9 -q -r -X "$DIST/dungeonprimetime.zip" DungeonPrimetime.sh dungeonprimetime)
rm -rf "$BUILD"
echo "Built v$VERSION -> dist/dungeonprimetime.zip ($(du -h "$DIST/dungeonprimetime.zip" | cut -f1))"
