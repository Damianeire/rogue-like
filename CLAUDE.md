# Hollowdeep: instructions for Claude

Hollowdeep (formerly Dungeon Primetime) is a turn-based roguelike dungeon crawler for the **TrimUI Smart Pro**
(1280x720, Allwinner A133P, gamepad only, **stock TrimUI firmware**). It ships as a
self-contained app for the SD card's `Apps` folder with a bundled **LOVE 11.5** ARM runtime
(`trimui/`), plus a PortMaster package (`port/`) for other firmwares.
Theme (since v0.5.0): classic fantasy dungeon delve with dry wit. A sardonic bard, Pell,
follows the hero down and narrates (lines in `host.lua`); Renown (internally `viewers`) grows
with daring deeds; Feats (internally achievements) reward Wooden/Iron/Gilded chests; the floor
timer is the hero's torch (DARKNESS when it runs out). The hero was having a quiet pint
until the tavern floor gave way. Keep it pure classic fantasy: no bass players, bands, steampunk
or other modern-world references (the owner asked for this on 20 Dec). The game-show theme is retired: don't bring it back.
File and folder names (DungeonPrimetime-TrimUI.zip, `Apps/DungeonPrimetime`, the save
identity `dungeonprimetime`) keep the old name on purpose so installs update in place.

The owner plays it on the handheld. He does not read code. He will notice whether it
is fun, whether it crashes, and whether it looks good.

## Hard rules

1. **Never push a broken build.** `luajit tests/run.lua` and `luajit tests/sim.lua 100`
   must both pass before every commit. If you can't make something work, revert it.
2. **Original content only.** Generic folklore creatures (goblins, trolls, skeletons, ogres,
   banshees, wisps, kobolds) are fine; names, characters, places and phrases from any
   franchise are not. In particular nothing D&D-specific (beholder, mind flayer, illithid,
   owlbear, gelatinous cube, displacer beast, named settings, gods or characters), and
   nothing from Dungeon Crawler Carl or other games/books. Invent everything else.
3. **Gamepad first.** Every feature must be usable with D-pad, A, B, X, Y, L1, R1, Start,
   Select. No mouse, no typing. Keep text readable at 1280x720 on a 5" screen
   (body text 20px minimum on gameplay screens).
4. **Keep core logic LOVE-free.** Everything in `game/src/core/` must run under plain
   LuaJIT (tests and simulator depend on it). Drawing, input and audio live in `game/src/ui/`.
5. **Determinism.** Gameplay randomness uses `game.rng`. Cosmetic randomness (host lines,
   effects) uses `game.flavor`. Never call `math.random` in core code.
   A feature that rolls its own dice per floor uses `RNG.stream("name", seed, depth)`, never
   `RNG.new(seed * a + depth * b)`: the generator is linear, and such seeds roll in step.
6. **Performance budget.** Low-end ARM GPU: no shaders heavier than a simple tint,
   no per-frame allocations in hot loops, keep draw calls modest. 60 fps target.
7. **Lua 5.1 syntax only** (LuaJIT): no `goto`, no `//`, no integer division operators.

## Layout

```
game/                LOVE game folder (main.lua, conf.lua)
  src/core/          pure-Lua game logic: rng, map, mapgen, fov, game, entities, items,
                     host (Pell's lines), achievements, blessings (shrines), omens, merchant (Mother Gannet),
                     bot (autopilot), save (run <-> string),
                     examine (targets in view, threat estimate), legends (Hall of Legends), version,
                     status (poisoned / on fire / stunned bookkeeping), throwing (knives, flasks),
                     traps (spike plates, alarm runes, trapdoors: kinds and placement),
                     perks (level-up knacks: one of three every level),
                     backgrounds (Sellsword / Duellist / Lamplighter, picked at a new descent),
                     themes (every five floors the stone changes: cellars, crypt, fungal, flooded),
                     vault (locked treasuries: where they go, their three kinds, who has the key),
                     armoury (guard rooms full of gear behind crossed-sword doors),
                     taproom (the Landlord's tables and stools, which stop his charge),
                     drift (clouds of spores that wander the Fungal Caverns; a flask sets one alight),
                     menhirs (the standing stones on floor 27, to hide behind when the Washerwoman keens),
                     altar (the Thirsty Stone: pay HP for a roll of the dice, odds on show),
                     tally (the Reckoning: lifetime numbers over every finished run)
                     daily (the daily delve: a day's seed and hero, best result per day, streaks),
                     twists (the daily delve's twist: one rule bent, a different one each day),
                     skip (title-screen "Skip ahead": the bot plays a warded test run down to floor N)
  src/ui/            render, input, sprites (16x16 text pixel art), settings, savefile (run.sav),
                     synth (pure-Lua chiptune generator, unit tested), sfx (plays synth sounds on events),
                     tunes (composes and renders the music, pure Lua, unit tested), music (plays it),
                     pixelfont (the game's bitmap font as text glyphs, like the sprites)
                     chestreveal (timeline and layout of the chest-opening reveal, unit tested)
                     featfile (feats.txt: lifetime feats), legendfile (legends.txt: Hall of Legends)
                     tallyfile (tally.txt: the Reckoning)
                     dailyfile (daily.txt: daily delve results; its run is saved apart, in daily.sav)
  src/dev/           development only, never shipped: devchat (F1 note window), devnotes, selftest
tests/run.lua        unit tests (tests/test_*.lua); `run.lua 1/4` runs one part of four, to run parts side by side
                     test_drawing.lua draws real frames with a stand-in for love: add new screens to it
tests/sim.lua        dumb + clever bots play N seeded games each; fails on crash or broken invariant
tools/sim_parallel.sh  the same over many seeds on every core at once, results added up (one bot at a time)
tests/deep.lua       benchmark for floor 16 down: heroes set down there warded, then played on (see its top)
                     test_shadowing.lua fails if a local hides a function of its own file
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

## Dev notes (F1, development only)

Running the game from the source folder (`love game`) on a desktop enables a developer chat:
F1 grabs the current frame, opens a small note window (Enter or Send saves, Esc closes), and
saves `.devnotes/<stamp>.png` plus `<stamp>.json` (the note, screen, floor, seed, turn, player,
monsters in view, recent log and print output). A crash also leaves a note with its traceback.
While it is open the game takes no input. Code: `game/src/dev/` (devchat.lua is the window,
devnotes.lua the plain-Lua half with tests in tests/test_devnotes.lua, selftest.lua an
end-to-end check: `DP_DEVCHAT_SELFTEST="note" DP_DEVCHAT_SELFTEST_SHOT=/tmp/x.png love game --mode play`).
`src/dev/` is excluded from every build and `tools/check_release.sh` fails any build that has it;
it is also inert in a .love, a fused app, the handheld and the browser. `DP_NODEVCHAT=1` turns it off.
`.devnotes/` is gitignored.

Process notes with `/process-devnotes` (`.claude/commands/process-devnotes.md`): one note at a
time, a fix and a commit per note with the note in the message, status written back to the JSON.
Headless: `claude -p "/process-devnotes" --permission-mode acceptEdits` (it also needs Bash for
tests and git). The nightly cloud run can't see `.devnotes/`: it lives on the developer's machine.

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

The bots play the default background (the Duellist). Since v0.28 there are three; check the
other two with `--background sellsword` / `--background lamplighter` (300+ seeds each) whenever
hero power changes: each should land within a few points of the Duellist.

Difficulty comes from the monsters (numbers, stats, behaviour, bosses). Do not make the game
harder by cutting healing: tonic frequency and strength, natural regen and the floor timer
are deliberately generous. The owner prefers careful, well-tested balance over fast changes;
taking several nights over a balance item is fine.

For balance numbers use `tools/sim_parallel.sh 400 1 --bot clever --depth 10` (since v0.44 about two minutes on four
cores; `--depth 10` stops on arriving at floor 10, which is all the target asks). Run it in the background from a
copy of the repo if you mean to keep editing: a foreground command over 10 minutes gets killed. Seed batches of 200 can
differ by 5 to 8 points, so judge balance on 400+ seeds. `--tune`, `--pre FILE.lua`, `--noslot`
and `--extragear` are there for experiments (see the top of tests/sim.lua).

If a change moves either bot outside its target, re-tune in the same night or revert, and
record both bots' numbers in the changelog.

The last boss (`Entities.final`, floor 15) is tuned apart from the floor 10 benchmark: the clever bot
should win about half the fights it gets with him (see the v0.36.0 entry in BACKLOG.md for how).
Below him, `tests/deep.lua` with 200 heroes: about 70% clear floor 16, 50% floor 17, 25% beat floor 18's Kelpie.
Floor 21 (heroes set down there): about 40% clear it; the Ferryman loses about 6 fights in 10.
Only `deepCount` and `deepGrowth` in `Entities.TUNING` and the Flooded Halls' own monsters touch those floors.

## Style

Pell the bard is dry, sardonic and a little vain about his ballad, never cruel about
real-world groups. Feat names are puns or deadpan; the description is the joke. Humour is dry, British/Irish-
friendly. Keep every line short enough to read on a handheld in one glance (under ~120
characters where possible).
