# Dungeon Primetime

A turn-based roguelike dungeon crawler for the TrimUI Smart Pro, staged as an
intergalactic game show. Survive the floors, entertain the viewers, unlock sarcastic
achievements and open Fan Boxes. Built with LOVE 11.5 and packaged for PortMaster.

Developed nightly by Claude: see [CHANGELOG.md](CHANGELOG.md) for what's new and
[BACKLOG.md](BACKLOG.md) for what's next.

## Play in a browser

https://damianeire.github.io/rogue-like/ (rebuilt on every push to main). Keyboard:
arrows move, Z = A, X = B, C = X (pockets), V = Y (tonic), M = R1 (map), Enter = Start,
Tab = Select. A USB or Bluetooth gamepad works too.

## Play on a Mac or PC

Install [LÖVE 11.5](https://love2d.org), download `dungeonprimetime.love` from the
[latest release](../../releases/tag/latest) and double-click it (same keys as above).

## Install on the TrimUI Smart Pro

Stock TrimUI firmware or CrossMix (no PortMaster needed):

1. Download `DungeonPrimetime-TrimUI.zip` from the [latest release](../../releases/tag/latest).
2. Unzip it and copy the `DungeonPrimetime` folder into the `Apps` folder on the SD card.
3. Launch it from the App tab. Each launch writes `Apps/DungeonPrimetime/log.txt`.

To update, replace the folder (keep `saves/` if you want your settings).

Other firmwares with PortMaster (Knulli, muOS, NextUI): use `dungeonprimetime.zip` and drop it
in PortMaster's `autoinstall` folder, or unzip it into the ports folder.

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
tools/build_trimui.sh                # dist/DungeonPrimetime-TrimUI.zip (self-contained app)
tools/build_port.sh                  # dist/dungeonprimetime.zip (PortMaster)
tools/build_web.sh                   # dist/web (browser version via love.js; needs node)
```
