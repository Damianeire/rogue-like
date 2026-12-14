# Dungeon Primetime: instructions for Claude

Dungeon Primetime is a turn-based roguelike dungeon crawler for the **TrimUI Smart Pro**
(1280x720, Allwinner A133P, gamepad only, **stock TrimUI firmware**). It ships as a
self-contained app for the SD card's `Apps` folder with a bundled **LOVE 11.5** ARM runtime
(`trimui/`), plus a PortMaster package (`port/`) for other firmwares.
Theme: a dungeon run as an intergalactic TV game show, with a snarky AI host (VOX),
sarcastic achievements, Fan Boxes (loot boxes) and a live viewer count.

The owner plays it on the handheld. He does not read code. He will notice whether it
is fun, whether it crashes, and whether it looks good.

## Hard rules

1. **Never push a broken build.** `luajit tests/run.lua` and `luajit tests/sim.lua 100`
   must both pass before every commit. If you can't make something work, revert it.
2. **Original content only.** The theme is *inspired by* Dungeon Crawler Carl.
   Never use names, characters, places, phrases or plot from that series (or any other
   IP): no Carl, no Donut, no "System AI", no "Borant", no "Princess", etc. Invent everything.
3. **Gamepad first.** Every feature must be usable with D-pad, A, B, X, Y, L1, R1, Start,
   Select. No mouse, no typing. Keep text readable at 1280x720 on a 5" screen
   (body text 20px minimum on gameplay screens).
4. **Keep core logic LOVE-free.** Everything in `game/src/core/` must run under plain
   LuaJIT (tests and simulator depend on it). Drawing, input and audio live in `game/src/ui/`.
5. **Determinism.** Gameplay randomness uses `game.rng`. Cosmetic randomness (host lines,
   effects) uses `game.flavor`. Never call `math.random` in core code.
6. **Performance budget.** Low-end ARM GPU: no shaders heavier than a simple tint,
   no per-frame allocations in hot loops, keep draw calls modest. 60 fps target.
7. **Lua 5.1 syntax only** (LuaJIT): no `goto`, no `//`, no integer division operators.

## Layout

```
game/                LOVE game folder (main.lua, conf.lua)
  src/core/          pure-Lua game logic: rng, map, mapgen, fov, game, entities, items,
                     host (VOX lines), achievements, bot (autopilot), version
  src/ui/            render, input, sprites (16x16 text pixel art), settings
tests/run.lua        unit tests (tests/test_*.lua)
tests/sim.lua        dumb + clever bots play N seeded games each; fails on crash or broken invariant
tools/screenshot.sh  render a frame headlessly to PNG (needs love + xvfb)
tools/build_trimui.sh  build dist/DungeonPrimetime-TrimUI.zip (the one the owner uses)
tools/build_port.sh  build dist/dungeonprimetime.zip for PortMaster
tools/build_web.sh   build dist/web, the browser version (love.js; CI publishes it to GitHub Pages)
web/index.html       the browser page around the game (dark theme, key legend)
trimui/              TrimUI app launcher, config.json, icon, bundled ARM LOVE runtime
                     (runtime/ is vendored; don't modify unless you know why)
port/                PortMaster launcher, port.json, README
BACKLOG.md           ordered work queue
CHANGELOG.md         one entry per night, newest first
```

## Setup (fresh machine)

```
apt-get install -y luajit love xvfb zip     # love may print a dpkg error; it still installs
```

## The nightly routine

Each night you are run unattended. Work steadily for the whole session. Quality beats
quantity: finishing one item properly is better than rushing three. Unfinished work that
isn't solid stays out of main (keep it on a branch, e.g. `wip/<item>`, and pick it up next night).

1. `git pull`. Read `FEEDBACK.md` first, then `BACKLOG.md` and the latest `CHANGELOG.md` entry.
   Anything new in FEEDBACK.md comes from the owner after playing: it outranks the backlog.
   Turn each new note into a backlog item (or fix it directly if it's a bug), then move the
   note to the "Handled" section of FEEDBACK.md with the version that addresses it.
2. Run the tests and simulator first to confirm a green baseline.
3. Take the **top unchecked item** in BACKLOG.md. If it's too big for one night, split it
   into smaller items in the backlog and do the first one.
4. Implement it. Add or extend unit tests for any core logic you touch.
   New sprites go in `game/src/ui/sprites.lua` as 16x16 text art (palette keys only).
5. Verify:
   - `luajit tests/run.lua` passes
   - `luajit tests/sim.lua 100` passes (no crashes). Note the balance numbers.
   - `tools/build_trimui.sh` succeeds.
   - Screenshot every screen you changed: `tools/screenshot.sh /tmp/x.png <mode> <turns> <seed>`
     and **look at the PNG** with the Read tool. Fix anything ugly, overlapping or clipped.
6. Tick the item in BACKLOG.md (`- [x]`). If fewer than 10 unchecked items remain,
   add new ideas at the end of the relevant phase.
7. Bump `game/src/core/version.lua` (patch for fixes/polish, minor for a new feature set).
8. Add a CHANGELOG.md entry at the top:
   ```
   ## v0.1.3 (2026-12-13)
   - What's new, in player terms, one line each.
   - "Try it:" one line saying where to see the change in game.
   Sim: median floor X, p90 Y, died Z/100.
   ```
   Keep it short. This is what the owner reads in the morning.
9. Commit with a clear message and push to `main`. CI rebuilds the `latest` release
   (dist zip) on every push.
10. Repeat from step 3 while you have time.

## Controls on the device

On stock TrimUI firmware SDL may expose the pad as a raw joystick rather than a gamepad.
`src/ui/input.lua` handles both (raw mapping in `Input.RAW`, D-pad via hat). If the owner
reports a wrong button, `Apps/DungeonPrimetime/log.txt` logs every raw button number.

## Balance targets (from `tests/sim.lua`)

Difficulty is measured with two benchmark bots in `game/src/core/bot.lua`, over at least 200
seeded runs each (`luajit tests/sim.lua 200`, or `--bot dumb|clever` for one), with "survive"
meaning reaching floor 10:

- **Clever bot** (plays like a careful, experienced player, with no cheating): reaches floor 10
  in about **80%** of runs (75 to 85%).
- **Dumb bot** (charges everything, never retreats, barely uses items): reaches floor 10 in
  **under 10%** of runs.

Difficulty comes from the monsters (numbers, stats, behaviour, bosses). Do not make the game
harder by cutting healing: tonic frequency and strength, natural regen and the floor timer
are deliberately generous. The owner prefers careful, well-tested balance over fast changes;
taking several nights over a balance item is fine.

If a change moves either bot outside its target, re-tune in the same night or revert, and
record both bots' numbers in the changelog.

## Style of the show

VOX is sharp, sarcastic and showbiz, never cruel about real-world groups. Achievement
names are puns or deadpan; the description is the joke. Humour is dry, British/Irish-
friendly. Keep every line short enough to read on a handheld in one glance (under ~120
characters where possible).
