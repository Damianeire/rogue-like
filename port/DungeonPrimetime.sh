#!/bin/bash
# PortMaster launcher for Dungeon Primetime (LOVE 11.5 runtime)

XDG_DATA_HOME=${XDG_DATA_HOME:-$HOME/.local/share}

if [ -d "/opt/system/Tools/PortMaster/" ]; then
  controlfolder="/opt/system/Tools/PortMaster"
elif [ -d "/opt/tools/PortMaster/" ]; then
  controlfolder="/opt/tools/PortMaster"
elif [ -d "$XDG_DATA_HOME/PortMaster/" ]; then
  controlfolder="$XDG_DATA_HOME/PortMaster"
else
  controlfolder="/roms/ports/PortMaster"
fi

source $controlfolder/control.txt
[ -f "${controlfolder}/mod_${CFW_NAME}.txt" ] && source "${controlfolder}/mod_${CFW_NAME}.txt"
get_controls

GAMEDIR="/$directory/ports/dungeonprimetime"
cd "$GAMEDIR"

> "$GAMEDIR/log.txt" && exec > >(tee "$GAMEDIR/log.txt") 2>&1

# keep settings and saves inside the port folder
export XDG_DATA_HOME="$GAMEDIR/saves"
mkdir -p "$XDG_DATA_HOME"
export DP_FULLSCREEN=1
export SDL_GAMECONTROLLERCONFIG="$sdl_controllerconfig"

if [ -f "$controlfolder/runtimes/love_11.5/love.txt" ]; then
  source "$controlfolder/runtimes/love_11.5/love.txt"
  $GPTOKEYB "$LOVE_GPTK" &
  pm_platform_helper "$LOVE_BINARY"
  $LOVE_RUN "$GAMEDIR/dungeonprimetime.love"
elif command -v love >/dev/null 2>&1; then
  $GPTOKEYB "love" &
  love "$GAMEDIR/dungeonprimetime.love"
else
  pm_message "The LOVE 11.5 runtime is missing. Open PortMaster, update it, then try again."
  sleep 5
fi

pm_finish
