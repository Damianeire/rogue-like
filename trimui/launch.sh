#!/bin/sh
# Dungeon Primetime for TrimUI stock firmware / CrossMix (Apps folder). No PortMaster needed.
# Everything it needs is bundled in runtime/. A log of each launch is written to log.txt.

APPDIR="$(cd "$(dirname "$0")" && pwd)"
cd "$APPDIR"
exec >"$APPDIR/log.txt" 2>&1

echo "Dungeon Primetime $(cat "$APPDIR/version.txt" 2>/dev/null), launched $(date)"
uname -a

# Bundled LOVE libs first, then the device's own (SDL2 etc.), then bundled fallbacks.
SYSLIBS="/usr/trimui/lib:/usr/lib:/lib"
export LD_LIBRARY_PATH="$APPDIR/runtime/libs:$SYSLIBS:$APPDIR/runtime/fallback${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}"

# keep settings and saves inside this folder
export XDG_DATA_HOME="$APPDIR/saves"
export HOME="$APPDIR/saves"
mkdir -p "$XDG_DATA_HOME"
export DP_FULLSCREEN=1

# Use PortMaster's controller database if it happens to be installed.
for db in /mnt/SDCARD/Apps/PortMaster/PortMaster/gamecontrollerdb.txt /usr/lib/gamecontrollerdb.txt; do
  if [ -f "$db" ]; then export SDL_GAMECONTROLLERCONFIG_FILE="$db"; break; fi
done

chmod +x "$APPDIR/runtime/love" 2>/dev/null
if [ -x "$APPDIR/runtime/love" ]; then
  "$APPDIR/runtime/love" "$APPDIR/dungeonprimetime.love"
else
  # SD cards mounted without exec permission: start it through the dynamic loader instead
  /lib/ld-linux-aarch64.so.1 "$APPDIR/runtime/love" "$APPDIR/dungeonprimetime.love"
fi
echo "Exited with code $?"
