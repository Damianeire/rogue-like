#!/bin/bash
# Render one frame of the game headlessly and save it as a PNG.
# Usage: tools/screenshot.sh OUT.png [MODE] [AUTOPLAY_TURNS] [SEED] [extra game args, e.g. --reveal, --sel N]
#   MODE: title | play | inventory | pause | help | log | gameover | chest (default play)
#         chest takes --chest bronze|silver|gold and --at SECONDS into the reveal
#         aim plays on until something is in throwing range and aims at it (--throw oil_flask for a
#         flask, --sel N for the Nth target); with --at SECONDS it throws and shows the flight
#         hero is the pack's other page (--sel N: with N blessings and three times as many knacks)
#         chosen is just after a shrine (--sel 1-3 the blessing taken, 0 walked past)
#   --spores (any play mode): the nearest Bloatcap in view bursts, shown --at SECONDS in (0.25)
#   --drift see|in|burn|aim (with --floor 11, 13 or 14): a spore drift with a troll in it
#   --hook: a Gaffling three tiles off in a line; with --at SECONDS it hooks you and shows that moment
#   --vault door|key|open|keeper|choice|warden|wakes: a vault on this floor or the next with one, seen from there
#   --flood ripples|ambush|eel|shock: the Flooded Halls' monsters beside you (with --floor 16 or deeper)
#   --kelpie see|rears|wave|under: the Kelpie on floor 18
#   --ferry see|wide|close|swing|aboard|guards: the Ferryman on floor 21 (guards: floor 30's boss and his trolls)
#   --parade mud_golem,bog_ooze: those monsters stood round you; --parade gannet: beside Mother Gannet
#   --washer see|breath|hide|keen|crack: the Washerwoman on floor 27
#   --toad see|crouch|slam|winded: the Toad King on floor 24
#   --armoury door|in|dice|captain: outside an armoury's door, or in the doorway (of one of that kind)
#   --finale see|table|smash|bell|last|won|home: the Landlord on floor 15 (table: one between you; smash: he
#         has just come through it), and what comes after
#   --altar see|open|fed|poor|full: the Thirsty Stone on this floor or the next with one
#   --grudge stand|heap|rise: a Grudgebones beside you (stand), knocked down (heap), or getting up (rise)
# Needs: love (11.x) and xvfb-run.  apt-get install -y love xvfb
set -e
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
OUT="$(realpath -m "${1:-/tmp/dp_shot.png}")"
MODE="${2:-play}"
TURNS="${3:-40}"
SEED="${4:-7}"
rm -f "$OUT"
export SDL_AUDIODRIVER=dummy ALSOFT_DRIVERS=null
timeout 60 xvfb-run -a -s "-screen 0 1280x720x24" love "$ROOT/game" \
  --seed "$SEED" --autoplay "$TURNS" --mode "$MODE" --screenshot "$OUT" "${@:5}" 2>&1 | grep -v "^ALSA" || true
if [ -f "$OUT" ]; then echo "saved $OUT"; else echo "screenshot FAILED"; exit 1; fi
