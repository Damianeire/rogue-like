# Dungeon Primetime

A turn-based roguelike dungeon crawler for the TrimUI Smart Pro, staged as an
intergalactic game show. Survive the floors, entertain the viewers, unlock sarcastic
achievements and open Fan Boxes. Built with LOVE 11.5 and packaged for PortMaster.

Developed nightly by Claude: see [CHANGELOG.md](CHANGELOG.md) for what's new and
[BACKLOG.md](BACKLOG.md) for what's next.

## Install on the TrimUI Smart Pro

You need PortMaster on the device (built into CrossMix and Knulli; installable on stock
TrimUI OS and NextUI).

1. Download `dungeonprimetime.zip` from the
   [latest release](../../releases/tag/latest).
2. Either:
   - copy the zip into PortMaster's `autoinstall` folder on the SD card and open PortMaster
     once, or
   - unzip it into your ports folder so you have `DungeonPrimetime.sh` and a
     `dungeonprimetime/` folder side by side.
3. Launch **Dungeon Primetime** from Ports.

To update, repeat with the newer zip. Settings live in `dungeonprimetime/saves/`.

## Controls

| Button | Action |
| --- | --- |
| D-pad / left stick | Move; walk into a monster to attack |
| A | Take the stairs / interact |
| B | Wait a turn |
| X | Pockets (inventory) |
| Y | Quick-drink a Healing Tonic |
| Start | Pause menu (swap A/B, help, quit) |
| Select | Message log |

## Development

```
apt-get install -y luajit love xvfb zip
luajit tests/run.lua                 # unit tests
luajit tests/sim.lua 100             # bot plays 100 games, reports crashes and balance
love game                            # play on desktop (arrows, Z/X/C/V, Enter, Tab)
tools/screenshot.sh /tmp/shot.png play 60 7
tools/build_port.sh                  # dist/dungeonprimetime.zip
```
