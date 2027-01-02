# Backlog

Work top to bottom. Split anything too big for one night into smaller items.
Each item says what "done" looks like.

## Next up: Damian's request (15 Dec 2026): more gear, more stats, larger levels

Do these first, in this order, ahead of everything else. Each one makes the hero stronger or
the floors longer, so each night ends with both bots re-measured (200+ seeds) and re-tuned
through the monsters if needed (clever ~80%, dumb under 10%). Never by cutting healing or the torch.

- [x] **Hero stats.** (v0.10.0: `Game:stat(name, e)` in game.lua, items carry `slot` and `stats`;
  `Game.SLOTS` lists the slots so new ones only need adding there. Max HP is cached in `p.maxHp` and
  re-derived by `Game:refreshStats`; gear that raises it also raises current HP. Sheet sits under the
  item details on the pack screen. Sim bit-identical to v0.9.0. The "Wielding/Wearing" lines at the
  top of the pack are still 16px: replace them with a slot list in the next item.) Give the hero a proper stat line that gear and levels can raise:
  Attack (damage bonus), Defence (armour), Accuracy, Evasion, Crit chance (%) and Max HP.
  Core: one `Game:stat(name)` that sums base + level + every equipped item + buffs, used by
  combat everywhere (replace the scattered `damageRange` / `armorOf` / `accuracyOf` maths;
  same numbers as today when nothing new is equipped, so balance doesn't move). Character
  sheet on the pack screen's right-hand panel (or its own tab with L1/R1) listing every stat,
  with green/red "+1"/"-1" next to an item's stats when it would change them. Unit tests.
- [x] **More gear, part 1: new slots.** (v0.11.0: 12 items, 3 per slot. A mixed item roll keeps the
  v0.9 gear share (`Items.GEAR_SHARE`) so tonics are as common as ever; instead each floor has a 60%
  chance of one extra piece of gear (`Game.EXTRA_GEAR`). Bots score gear with `Bot.sheetValue`.
  Measured: the slots alone took clever from 77% to 97% (helmet+shield +14, ring+amulet +11, extra
  weapons/armour +4); the clever bot fills about 5 of 6 slots by floor 4. Re-tuned hpGrowth 0.06 -> 0.13,
  dmgEvery 5 -> 2: clever 80.7% over seeds 1-600 (75 / 86 / 82 per 200), dumb 0%, 60% of its deaths
  on floors 3 to 6. `tests/sim.lua --noslot a,b --extragear N` for gear experiments.) Add Helmet, Shield, Ring and Amulet slots alongside
  weapon and armour. Two or three items per slot with different stat mixes (e.g. Iron Helm
  +1 Defence; Buckler +1 Defence +1 Evasion; Ring of Precision +2 Accuracy; Amulet of
  Vigour +8 Max HP). 16x16 sprites for each. Pack shows what's worn in every slot; equipping
  swaps per slot. Both bots equip upgrades sensibly (score by stat totals). Re-tune.
- [x] **Spread the clever bot's death curve again.** (v0.12.0, with part 2: floor 3+ monsters got
  about a third more base HP and +1 damage, growth eased to hpGrowth 0.10, dmgEvery 3. Clever deaths
  before floor 10 over seeds 1-600: floor 8 41%, floor 9 34%, floor 7 13%.) Since v0.11 its deaths before floor 10 bunch on
  floor 9 (about 62%, floor 8 30%; v0.5.1 had floor 9 at 42%). Steeper per-floor growth (hpGrowth 0.13,
  dmgEvery 2) makes each floor harder than the last. Try flatter growth with tougher monsters on their
  first floors (base stats of trolls, wisps, golems), keeping clever ~80% and dumb under 10%. Can be
  done alongside part 2, which will move the numbers again anyway.
- [x] **More gear, part 2: more and better items.** (v0.12.0: Dagger, Spear, Longsword, Warhammer,
  Scale Mail, Plate. Quality -1..2 rolled per item by depth (`Items.qualityOdds`; chests roll at depth
  + bonus), baked into `item.dmg` / `item.stats` at creation; "Rusty" / "Worn" / "Tarnished" by
  `material`. Gear descriptions are flavour only; the pack shows the real stats. Took clever from 80.7%
  to 94%; re-tuned to 81.3% over seeds 1-600 (85 / 79 / 81), dumb 0%.) Widen each weapon/armour line (e.g. Dagger
  fast-but-light, Spear, Warhammer, Longsword; Scale Mail, Plate) gated by depth, plus
  quality tiers ("Rusty", plain, "Fine", "Masterwork") that shift stats by -1/0/+1/+2 and show
  in the name and colour. Deeper floors and better chests roll better tiers. Re-tune.
- [x] **Larger levels.** (v0.13.0: 80x48, 13-18 rooms (`Game.ROOMS`), 20% of rooms are big halls
  (`MapGen.BIG_ROOM`). Finds 5-9 a floor (was 3-5), chest chance 45% (was 30%), torch 450 + 30/floor
  (was 300 + 20). Monsters countBase 8, countPerFloor 2.6, cap 30. Per-turn cost unchanged (bounded
  BFS and FOV). Clever 82.5% over seeds 1-600 (78 / 82 / 89 per 200). Dumb 0%, 60% of deaths on floors 3-6.) Bigger floors: about 80x48 tiles (from 60x36) with 13 to 18 rooms and
  some larger rooms, so exploring takes longer and there's more to find. Scale with the area:
  more items per floor, the torch timer (longer, never shorter) and monster count (via
  `Entities.TUNING`, re-tuned with both bots). Check the minimap and map screen still fit and
  read well, and that frame time on a big floor stays smooth (no per-turn whole-map work).
  Screenshots of the map screen and minimap.

## Done: fantasy retheme (14 Dec 2026, v0.5.0)

- [x] **Retheme from game show to classic fantasy (Hollowdeep).** Same mechanics and balance;
  every name, line, sprite and screen reskinned. Pell the bard narrates, Renown, Feats, chests,
  torch timer. See CLAUDE.md "Theme".

## Next up: Damian's playtest feedback (12 Dec 2026)

Do these first, in this order, before Phase 1.

- [x] **Map screen.** (v0.2.0) R1 (keyboard: M) opens a full-screen map of everything explored on this
  floor: walls, floors, stairs (if seen), seen items, the player blinking, plus the floor number.
  Any button closes it. Also a small always-on minimap in the top-right corner of the play
  screen (about 180x108 px, semi-transparent, just explored tiles + player + stairs) with a
  pause menu option to hide it. Add a unit-testable helper in core that returns the explored
  tile grid so the renderer stays dumb.
- [x] **Two benchmark bots: dumb and clever.** (v0.2.1. Baseline, 200 seeds: dumb 4% reach
  floor 10, deaths mostly floors 5 to 9; clever 99%, deaths floors 12 to 14.) The simulator currently has one middling bot.
  Replace it with two, selectable with `luajit tests/sim.lua 200 --bot dumb|clever`:
  - *Dumb bot*: explores and fights whatever it meets head-on, takes the stairs as soon as it
    sees them, never retreats, only drinks a tonic when nearly dead, ignores Fizzy Courage,
    coupons and floor plans. Plays like someone mashing buttons.
  - *Clever bot*: plays like a careful, experienced roguelike player using only information
    the player has (seen tiles, visible monsters, its own inventory; no omniscient map, no
    peeking at RNG). Fights in corridors and doorways rather than open rooms, retreats and
    rests out of sight when hurt, drinks tonics at sensible thresholds, saves Fizzy Courage
    for tough monsters and bosses, uses a Teleport Coupon to escape a fight it is losing,
    equips upgrades, explores enough to find loot but leaves before the timer runs out, and
    avoids waking monsters it doesn't need to fight.
  - Sim output reports both bots side by side: % of runs that reach floor 10, median and p90
    death floor, top killers, boss kills.
  - Take time over the clever bot: it is the yardstick for every future balance change.
- [x] **Make it harder, through monsters only.** (Done v0.5.1. Seeds 1-400: clever 79.75%, dumb
  0.25% with 68% of its deaths on floors 3 to 6. Seeds 401-800: clever 81.75%. Clever deaths before
  floor 10 now split floor 9 42%, floor 8 32%, floor 7 10%, was floor 9 62%. The fix: rats, bats,
  goblins and oozes retire by floor 6 so floors 6 to 8 carry real threats, and the Banshee hits 3-7
  instead of 4-8. Finding: the clever bot rests to full between fights, so deaths come from one
  encounter out-bursting HP plus potions, never from attrition; `dmgEvery` 3 only made floor 9 worse
  (65%). Floors 4 and 5 stay nearly safe for a careful player; the dumb bot dies there.)
  Original item: The owner reached floor 5 easily on his first run.
  Make the monsters tougher (more per floor, better stats as depth grows, smarter behaviour such
  as some monsters keeping their distance or ganging up, more varied threats). Do NOT reduce
  Healing Tonics, tonic strength, natural healing or the floor timer: those stay as they are.
  Note: since v0.1.2 the inventory is unlimited, so players can hoard tonics. That is intended;
  balance against it with the monsters, not by limiting carrying.
  Targets (200+ seeded runs each, benchmark = reaching floor 10):
  - Clever bot reaches floor 10 in about **80%** of runs (75 to 85% is fine).
  - Dumb bot reaches floor 10 in **under 10%** of runs; most of its deaths on floors 3 to 6.
  Progress (v0.3.0): first pass done with knobs in `Entities.TUNING` (try values with
  `luajit tests/sim.lua 200 --tune key=value,...`). More monsters per floor, HP/damage growth with
  depth, packs from floor 3, "shouts for backup" alerts from floor 2. 200 seeds: clever 80%,
  dumb 0% (median death floor 6). Still to do before ticking this:
  - Dumb bot deaths are 45% on floors 3 to 6 (target: most). Its deaths peak at 6 to 7 because
    Bouncer Trolls arrive on floor 6; floors 3 to 5 are softened by the Fan Box gear from the
    floor 3 and floor 5 achievements.
  - Clever deaths are a cliff at floors 9 to 11 (Cave Trolls and Will-o'-Wisps). Spread them out: more varied
    mid-floor threats (a monster that keeps its distance, one that flanks), rather than more HP.
  - Re-check after Floor bosses land; they will add deaths on floors 3, 6 and 9.
  Progress (v0.4.0, with bosses, 400 seeds): clever 80%, dumb 0% with 63% of its deaths on floors
  3 to 6 (the floor 3 boss, now the Goblin Warlord, is the big wall). Dumb-bot note is done. Still open: clever deaths
  bunch on floors 9 to 12 (Cave Trolls and Will-o'-Wisps). Next: more varied mid-floor threats, then re-tune.
  v0.4.1 added the Paparazzo, now Skeleton Archer (ranged, floors 4 to 11): clever 77.5%, but deaths still bunch on 9 to 12.
  v0.4.2 added the Floor Runner, now Kobold Skulker (flanker, floors 5 to 10): clever 80% on seeds 1-400.
  Tried tougher Runners (14 HP, 3-6) with Trolls at 27 HP, and also Wisps at 3-5: totals 78% and 81%,
  but the death curve didn't move. Small stat nudges won't spread it; the clever bot rarely dies
  before floor 8 because it levels and gears up early.
  Measured (120 clever runs, state on arrival at each floor): tonics carried 4.7 on floor 3, 7.1 on 4,
  10.4 on 6, 11.2 on 8, then draining to 6.5 by 12. Monster hits needed to kill the bot stay flat at
  about 18 to 20 from floor 4 to 10 (player max HP grows ~4/floor, monster damage much slower), then
  fall to ~14. So the 9 to 12 "cliff" is the tonic stockpile running out, not a spike in monsters.
  Next: make mid-floor monster damage keep pace with player HP (e.g. `dmgEvery` 5 -> 3, or a
  per-floor damage step from floor 4) so floors 4 to 8 drain tonics, then soften 10 to 12 to land
  clever at ~80% with a gentler curve. Healing stays untouched.
  Starting point (v0.2.1, 200 seeds): clever 99%, dumb 4% with deaths mostly on floors 5 to 9.
  So: the clever bot needs to lose about 20 points, mostly from floor 4 onward, and the dumb
  bot's deaths need to move earlier (floors 3 to 6). Floor-1 bat swarms already kill ~1% of
  clever runs; don't make the first floor nastier.
  Iterate carefully: change a few numbers, run both bots, record the results in the changelog.
  It's fine for this to take more than one night. Do it well rather than quickly.
- [x] **Floor bosses.** (v0.4.0: Executive Producer summons interns, Big Gaffer charges,
  Diva Decibel stuns; floors 3, 6, 9, then round again tougher. Sealed hatch, boss bar, VOX
  intros, Headliner and No Notes achievements. Boss floors carry 70% of the usual monsters,
  `bossFloorCount` in `Entities.TUNING`.) Split was, in order:
  1. Core: boss defs (3 original show characters, HP cycling up), boss placed in the stairs room on
     floors 3, 6, 9..., stairs sealed until it dies, guaranteed Silver/Gold Fan Box, stats.bossKills
     (the sim already reports it), both bots handle sealed stairs. Unit tests.
  2. One special move each (2-tile charge, summon two minions, stunning shout), with tests.
  3. UI: locked hatch sprite, 16x16 boss sprites (2x2 if it looks good), boss HP bar while in view,
     VOX intro line, two achievements. Screenshots.
  4. Re-tune with both bots (clever ~80%), together with the open notes on the item above.
  Original spec: Every third floor (3, 6, 9, ...) has a boss guarding the stairs room.
  The stairs are sealed (shown as a locked hatch sprite) until the boss is dead. Bosses are
  original show characters with their own 16x16 sprite (drawn at 2x2 tiles if it looks good),
  a name, a boss HP bar across the top of the screen while it's in view, one special move
  each (e.g. a charge that hits from 2 tiles, summoning two minions, a stunning shout), a VOX
  intro line when first seen, and a guaranteed Silver/Gold Fan Box drop. At least three
  bosses, cycling with more HP each time. Add achievements for the first boss kill and for
  killing a boss without drinking a tonic on that floor. Bosses must keep the clever bot at
  roughly the 80% floor-10 target above; re-tune after adding them.

## Phase 1: Handheld essentials and game feel

- [x] **Save and continue.** (v0.6.0: also autosaves on every new floor and every 100 turns, in case
  the handheld is switched off mid-run; "New descent" asks before throwing a saved run away.) Quitting (pause menu, or `love.quit`) saves the run to the save
  directory; the title screen shows "Continue" when a save exists. Save is deleted on death
  (it's a roguelike). Core: `Game:serialize()` / `Game.deserialize()` with a round-trip unit test.
- [x] **Sound effects.** (v0.7.0: `src/ui/synth.lua` renders 20 sounds, `src/ui/sfx.lua` plays them from game
  events, three at most per frame by priority. Plus hurt, drink, equip, chest, arrow, boss, torch sounds.) Synthesize short chiptune SFX at load time with `love.sound.newSoundData`
  (no audio files needed): step, hit, miss, crit, kill, pickup, stairs, level up, achievement
  jingle, death sting. Volume option in the pause menu (Off / Low / High), saved in settings.
- [x] **Smooth movement.** (v0.7.1: `R.drawPos` in render.lua; lunges in one turn play one after another.) Player and monsters tween between tiles (~80 ms); attacks do a short
  lunge toward the target. Input still feels instant (no waiting for tweens before the next move).
- [x] **Item stacking** and unlimited inventory (v0.1.2, owner request).
- [x] **Pixel font.** (v0.8.0: `src/ui/pixelfont.lua`, 95 glyphs, built at scales 2/3/5/8; Font: PIXEL/SMOOTH
  in the pause menu.) Replace the default font with a bitmap pixel font defined as text glyphs
  (like sprites) and loaded with `love.graphics.newImageFont`. Must stay readable at 1280x720.
- [x] **Screen juice.** (v0.8.1: gold sparks rather than confetti, to suit the theme.) Small screen shake on crits and when the player takes 5+ damage;
  brief white flash on the hit monster; confetti burst on achievement unlock.
- [x] **Examine mode.** (v0.9.0: press L1 rather than hold, then L1 or D-pad to cycle, B to close; threat is
  a one-on-one estimate from `src/core/examine.lua`.) Hold L1 to cycle through visible monsters and items; shows name,
  HP, description and threat level in a panel.

## Phase 2: The tale

- [x] **Patrons.** (v0.14.0, rebuilt on v0.13 from `wip/patrons`: `src/core/blessings.lua`, 8 blessings
  from invented gods. Stat boons go through `Game:stat` like gear (`stats` table, `Blessings.stat`);
  catches are stat penalties, monster HP, extra monsters, everything awake or half renown. Boons cut to
  about half the v0.9 sizes (+1 Defence, +1 Attack, +8% Crit, +12 Max HP, heal 1 per kill). Shrine
  screen with Gift / Price and the stat change in numbers, HUD list under the minimap, Start pauses at a
  shrine, A ignored for 0.4 s so a double-tap can't take one blind. Three feats with no chest (Small
  Print, Agnostic, Devout). Sim flags `--shrines`, `--only`, `--force`, and "blessings taken" in the
  report. Measured: blessings alone took clever from 80% to 85.25% over seeds 1-400; monster hpGrowth
  0.10 -> 0.12 (countPerFloor 2.9 did the same on 1-200 but bunched deaths on floor 9) brings it to
  82.3% over seeds 1-600 (80 / 84 / 83), deaths before floor 10: floor 8 40%, 9 38%, 7 15%. Dumb 0%,
  53% of deaths on floors 3-6. The clever bot takes anvil, hungry, ember, hound and miser almost
  always, pilgrim rarely, moth and bell never: see the new item below.) On arriving at floors 2, 4, 6, 8: pick one of three shrine blessings
  (a boon with a catch, e.g. "+25% damage, monsters drop no loot"). Blessing shown in HUD.
- [x] **Omens.** (v0.15.0: `src/core/omens.lua`, six omens, one every 150 turns give or take 20 from
  floor 2, lasting 50 turns or until you take the stairs, never the same twice running. The Guttering
  (sight 8 -> 4), Magpie Moon (3x kill drops), Feast of Teeth (1 + depth/5 awake hunters out of sight,
  each carrying a guaranteed drop), Weeping Stones (-2 accuracy for everyone), Blood Moon (+1 damage
  both ways, double XP), Falling Star (+10% crit). Pop-up, HUD line with turns left, Pell lines,
  examine and threat include Blood Moon. Sim `--omens id,id|none`. Measured on seeds 201-400, each
  omen as the only one: guttering -1, feast (2 + depth/4 awake, no loot) -32, blood (monsters only) -10;
  all six as first built took clever from 84% to 72%. After the changes above: 77.25% over 1-400,
  then hpGrowth 0.12 -> 0.11: clever 81.2% over seeds 1-600 (83 / 80 / 81), deaths before floor 10:
  floor 9 42%, 8 40%, 7 12%. Dumb 0%, 55% of deaths on floors 3-6. Torch, tonics and natural healing
  untouched.) Every ~150 turns Pell notices an omen and a random floor modifier applies for
  50 turns (torchless dark, double loot, monster feast, slick floors).
- [x] **Chest opening animation.** (v0.16.0: `src/ui/chestreveal.lua` holds the timeline and layout,
  pure Lua with tests; `R.openChest` / `R.drawChestReveal` draw it, main.lua mode "chest". The chest
  rattles for 0.7 s, the lid flies open (open-chest sprites, flash, sparks, rays) and each item arcs out
  to its own card with name, real stats, and "For your empty X slot" / "Better than your X" (scored with
  `Bot.sheetValue`). Duplicate potions share a card. Any button skips; closing waits 0.3 s after the end
  so mashing A can't use the next pack item. The log is hidden and feat pop-ups wait until it closes.
  `box_open` now carries `items`. Screenshot: `--mode chest --chest gold --at 0.9`.) Opening a chest plays a short reveal (shake, burst, items
  fly out) instead of just log lines.
- [x] **Feat gallery.** (v0.17.0: lifetime record in `feats.txt` (src/ui/featfile.lua), "id count"
  lines; counting and the format in achievements.lua (`A.bank`, `A.unbanked`, `encodeLifetime` /
  `decodeLifetime`, tests in tests/test_feats.lua). Each feat counts once per run: the run's tracker
  keeps `banked`, saved with the run, and a run saved before v0.17 banks its feats on Continue. Every
  feat has a `hint`. Gallery: 3 x 8 grid with medals, "???" and the hint while unearned, reward and
  "earned in N runs", green pip for this run's feats. From the title menu (now always a menu: New
  descent / Feats) and the pause menu. Screenshot: `--mode feats [--title] [--sel N]`.) Lifetime feats persist across runs. Gallery screen from title and
  pause menu; locked ones show "???" with a hint.
- [x] **Hall of Legends.** (v0.18.0: `src/core/legends.lua` (entry, ranking, "|" file format, tests in
  tests/test_legends.lua), `src/ui/legendfile.lua` keeps `legends.txt`. A run is recorded once, when it
  ends. Ties go below: you have to beat a legend to pass it. Screen from the title menu ("Hall of
  Legends") and from the end screen (X), with the run that just ended lit up; the end screen says where
  it landed. The end screen no longer draws the message log under itself. Screenshot:
  `--mode legends --sel N` plays N quick dumb-bot runs first.) Top 10 runs by peak renown saved and shown on the title screen.
- [x] **Wandering merchant.** (v0.19.0: Mother Gannet, `src/core/merchant.lua`. 35% of floors from 2,
  never boss floors, in a room with neither the start nor the stairs; her own RNG stream per floor
  (seed, depth) so she never moves the game's dice. Her tile is `Map:block`ed: seen past, never walked.
  Stock: two gear (depth+2, depth+1), a Healing Potion, one other consumable; prices in renown 2.5K /
  2K / 4K x quality (0.75, 1, 1.5, 2), +5% a floor. Walking into her opens the stall (no turns pass);
  peak renown (the Hall) is untouched by spending. Clever bot visits when it can afford something it
  wants (upgrades by `Bot.sheetValue`, then potion, then the rest; about 2 items a run); dumb bot never
  shops. Examine, minimap, map screen, help, Pell lines, feat Name Dropper. Sim `--merchant CHANCE`.
  Measured: +5 points for the clever bot (86.3% over seeds 1-600); hpGrowth 0.11 -> 0.12 gave 83.2%,
  0.13 gives 81.5% (82 / 81 per 300), deaths before floor 10: floor 9 44%, 8 41%, 7 13%. Dumb 0%,
  58% of deaths on floors 3-6.) Occasional safe room with a merchant where renown can be spent
  ("trade on your name") on items. Renown drops when you spend it.
- [x] **More Pell.** (v0.20.0: 70 lines -> 221. New context events: `renown_low` (renown under half
  its peak while dawdling; again only after it recovers to 75%), `untouched` (`Game.CLEAN_STREAK` = 5
  kills without being hit), `nemesis_seen` / `death_nemesis` (a monster kind that killed you twice in
  the last five runs: `recent.txt` via src/ui/legendfile.lua, `Legends.nemeses`, set as
  `game.nemeses` on a new game). All flavour only: sim bit-identical. Tests in tests/test_pell.lua.)
  3x more bard lines, context aware (low renown, long streak without damage,
  repeated deaths to the same monster type across runs).

## Phase 3: Depth

- [x] **Doors.** (v0.21.0: `T.DOOR` / `T.OPEN_DOOR`; `MapGen.DOOR_ROOMS` = 40% of rooms get doors in
  their doorways (corridor tiles just outside the room with wall on both sides along the edge). A
  closed door blocks sight; anyone who walks into it opens it and steps into the doorway in the same
  move (monsters too; the hero's view refreshes when a monster opens one). Doors stay open. Sprites,
  creak sound, brown on the maps. Measured: clever 82.0% over seeds 1-600 (79 / 85 per 300), deaths
  before floor 10: floor 9 44%, 8 42%, 7 11%; dumb 0%, 53% of deaths on floors 3-6. No re-tune
  needed.) Closed doors block sight, open when walked into; some rooms have them.
- [x] **Throwables.** (v0.22.0: `src/core/throwing.lua`, `Game:throw`. Throwing Knife (2-5 + Attack,
  range 6, +1 accuracy, lands under the target to be fetched back, 25% snap) and Oil Flask (from
  floor 3: 4-8 ignoring armour, 2-4 splash to the eight tiles around, the hero included; range 5).
  Weight 0 in the item pool so potions aren't thinned: the hero starts with 2 knives and a floor has
  a 55% chance of one stack (knives x2-3, or from floor 3 flasks x1-2 at 40%) on its own RNG stream
  (seed, depth). A straight Bresenham line that stops at the first monster; walls, closed doors and
  Mother Gannet block it, and only clear lines are offered. Pack A on a throwable opens the aim
  screen (D-pad cycles targets nearest first, A throws, X switches kind, B cancels): dotted line,
  reticle, splash tiles, hit chance and damage, warnings for "in the way" and "the splash will reach
  you". Thrown-item animation, flame burst, two sounds, Pell lines, feat Point Taken (no reward).
  Clever bot throws knives at anything 2+ tiles off, flasks at tough monsters, bosses and crowds
  (never into its own splash); dumb bot never throws; sim `--nothrow`. Measured: +3.5 points for
  the clever bot (85.5% over seeds 1-600 at hpGrowth 0.13); hpGrowth 0.15 gave 79.0%, 0.14 gives
  82.7% (83 / 82 per 300). Also: the save encoder no longer trips on a sparse table whose `#` lands
  past a gap.) Throwing daggers and oil flasks: aim with the D-pad, A to throw, damage
  the first monster in line.
- [x] **New monsters (batch 1a): the thief.** (v0.23.0: the Snatchling, floors 6-12, weight 2, solo,
  speed 150, eva 4. A hit that doesn't kill takes one item from a random pack stack (worn gear is
  safe) into `m.loot`; it then runs (`Game:thiefFlee`: each action to the free neighbour furthest
  from you on `playerDist`; cornered, it bites) and after `Game.THIEF_ESCAPE` = 10 of its actions
  out of sight it is gone with the item. Killed, it drops the item. Holds the loot up over its head;
  examine says what it has; Pell lines for stolen / got away / recovered; steal sound. Clever bot
  ignores a runaway as a threat and throws knives at it; sim shows thefts and recoveries.
  Measured: clever 81.3% over seeds 1-600 (83 / 80 per 300) with no re-tune, about 3.9 thefts and
  1.25 recoveries a run (the bot mostly loses spare gear it carries). Deaths before floor 10:
  floor 9 39%, 8 34%, 7 23%.) The ranged attacker was done in v0.4.1 (the Skeleton Archer).
- [x] **New monsters (batch 1b): the splitter.** (v0.24.0: the Quiverjelly, floors 6-12, weight 3,
  solo, hp 26, dmg 4-6, xp 10. Struck and not killed by a melee hit or a knife, with at least
  `Game.SPLIT_MIN` = 6 HP left and a free floor tile beside it (straight neighbours first), it
  splits: HP, max HP and XP are halved between it and the new half, which copies its stats, so
  there's no HP or XP made from nothing. Burning oil never splits it. Split floater and the new
  half oozes out of the old on screen; sound; Pell lines; examine traits. Clever bot counts a
  splitter's fight as 1.6x the cost and thinks it worth a flask. Measured: first try (dmg 3-5,
  xp 4 a piece) made the game easier, 84.3%; with dmg 4-6 and halved XP, clever 82.3% over seeds
  1-600 (80 / 84 per 300), deaths before floor 10: floor 9 42%, 8 38%, 7 15%.) A floor 6 to 12
  monster that splits in two when hit.
- [x] **Status effects.** (v0.25.0: `src/core/status.lua` holds `e.status` = id -> { turns, dmg,
  from } on the hero or any monster; `Game:inflict` puts one on, `Game:tickStatuses` bites once a
  turn (the hero at the end of the turn, monsters before they act). Poisoned: 1 a turn, more stings
  add turns up to 8, a Healing Potion cures it (and can be drunk at full health to do so). On fire:
  2 a turn, topped up rather than stacked. Stunned: the next turn is lost; nobody can be stunned on
  the turn straight after one; bosses can't be. Sources via `def.afflicts`: Imp sting (poison, 35%,
  4 turns), Will-o'-Wisp touch (burning, 30%, 3 turns; its hit went from 4-7 to 3-6), Mud Golem blow
  (stun, 30%); an Oil Flask sets what it bursts on alight (3 turns); a crit with a blunt weapon
  (Cudgel, Flanged Mace, Warhammer: `def.stuns`) stuns. The Banshee's wail uses it too (old saves'
  `p.stunned` is converted). HUD rows with icons and turns, icons over afflicted creatures,
  coloured floaters, examine lines, help line, three sounds, Pell lines. Clever bot counts
  afflictions in a monster's damage and pending poison/flame damage against its HP. Measured: with
  hpGrowth 0.14 the clever bot fell to 71.7% over seeds 1-600 (75 / 69 per 300; about 46 statuses
  and 135 damage from them a run); the wisp at 3-6 alone changed nothing (74% on 1-300);
  hpGrowth 0.12 brings it back: 78.5% over seeds 1-600 (78 / 79 per 300), deaths before floor 10:
  floor 8 49%, 9 37%, 7 12%. Dumb 0%, 65% of deaths on floors 3-6.)
  Poisoned, stunned, on fire. Shown as HUD icons. Some monsters and items apply them.
- [x] **Traps.** (v0.26.0: `src/core/traps.lua`, `Game:springTrap`, `Game:searchTraps`. From floor 2,
  1 + depth/3 traps (at most 5) on plain floor at least 7 steps from the start, on their own dice
  (seed, depth) like the throwables. Spike Plate (weight 5: 2-4 + depth/2, can kill), Alarm Rune
  (3: wakes every monster on the floor, then it's spent), Trapdoor (2, at most one, never on a boss
  floor: you fall to the next floor for 2-4 that can't kill, landing somewhere random; once found,
  A on it jumps down unharmed). Each turn, 35% to spot each hidden trap next to you; a found trap
  is harmless (you step round it) and stays drawn, on the map screen too, and Examine lists it.
  Monsters never set them off. Old saves get no traps on the current floor. Sprites, TRAP! and
  SPOTTED floaters, three sounds, Pell lines, help line. Clever bot uses a found trapdoor when the
  torch is out and it's nearer than the stairs. Measured: clever 80.3% over seeds 1-600 (79 / 81
  per 300), about 2.6 traps sprung and 4.7 spotted a run; deaths before floor 10: floor 8 41%,
  9 40%, 7 16%. No re-tune needed. Also: Pell says "an Imp", not "a Imp".) Hidden trapdoors
  (drop a floor), spike plates, alarm runes that wake the whole floor. Revealed when adjacent
  with some chance.
- [x] **Perks on level up.** (v0.27.0: `src/core/perks.lua`, `Game:queuePerk` / `choosePerk`, main.lua
  "perk" mode and `Render.drawPerks`. Every level up offers three of twelve knacks (game RNG): Thick
  Skin +5 Max HP, Heavy Hands +1 Attack, Keen Eye +4% Crit, Light Feet +1 Evasion, Steady Hand +1
  Accuracy, Calluses +1 Defence, Second Wind (kill heals 1), Strong Stomach (potions +4), Long Wick
  (torch +40 a floor), Knife Hand (knives +2), Iron Gut (no poison, once), Hard Head (no stun,
  once). Each at most twice (`MAX_STACK`). No turn passes; several level ups queue; the cards come
  up 0.6 s after the level up. The old automatic +1 Attack every second level is gone
  (`Game.LEVEL_ATTACK`): Heavy Hands replaces it. Knacks listed under the pack's character sheet.
  Bots: clever by `Bot.PERK_ORDER`, dumb takes the first card. Measured on seeds 1-300: perks on
  top of the old Attack 98%; every second level with it kept 94%; every level in its place with
  a cap of 2, 86%. Re-tuned hpGrowth 0.12 -> 0.14: clever 81.8% over seeds 1-600 (82 / 82 per
  300), deaths before floor 10: floor 8 45%, 9 39%, 7 12%.) Choose one of three perks (e.g. +max HP,
  crit chance, heal on kill).
- [x] **Hero backgrounds.** (v0.28.0: `src/core/backgrounds.lua`, `Game.new(seed, background)`, a picker
  after "New descent" / "delve again" (remembered in settings), HUD pips for the Duellist's rhythm,
  Pell's intro per background, "Hero: Level N <background>" on the end screen, sim `--background`.
  Sellsword: +5 Max HP, Short Sword, no knives. Duellist (the bots' default): every 4th hit in a row
  on the same foe is a sure crit (`groove`, `opening` multiplier, `oneFoe`), base crit 0 instead of
  8%. Lamplighter: torch +100, sight +2, 2 flasks as well, 5 less Max HP. Measured (clever, seeds
  1-300 unless noted; plain v0.27 hero 82%): any extra damage on the beat is worth about +8
  (opening x1.25 87%, x1.5 90%, x2 90%, x1.0 82%); Max HP -5 and Defence -1 barely move the
  Duellist; no lucky crits 85% / 90% (seeds 301-600); one foe only 83% / 84% = 83.5% over 600, every
  5th on one foe 81% (301-600). Sellsword without the old +1 Defence 83% / 84%; Lamplighter -1 Attack
  74% (far too much), -5 Max HP 83% / 89% = 86% over 600. Dumb 0/300, 67% of deaths on floors 3-6.)
  Pick at start: Sellsword (tough), Duellist (rhythm-based crits), Lamplighter (longer torch).
- [x] **Floor themes.** (v0.29.0: `src/core/themes.lua`. Floors 1-5 the Cellars (the old tiles), 6-10
  the Crypt (purple ashlar, flagstones, the odd dim bone), 11-15 the Fungal Caverns (mossy rock,
  earth, glowing mushrooms), 16+ the Flooded Halls (wet blue brick, shallow water). Four sprites a
  theme (`floor_<id>`, `floor2_<id>`, `wall_<id>`, `wall_top_<id>`) and 16 new palette keys; tile
  names worked out once per theme so drawing allocates nothing. "You enter the Crypt." in the log
  and a Pell line (`region_<id>`) on a region's first floor. Looks only: the sim is bit-identical
  to v0.28.0. The minimap and map screen keep their colours.)
  Every 5 floors the palette and wall/floor sprites change (crypt, fungal caverns, flooded halls).
- [x] Floor themes, part 2: (v0.29.1: doors, open doors, stairs and the boss grate are derived per
  region in `sprites.lua` by swapping the cellars' stone and floor colours (`S.THEME_SWAPS`), and
  are part of each theme's tiles. Walls on the minimap and map screen take the region's stone;
  floors stay blue so the map reads.) A matching door and stairs per region, and the map screen
  and minimap tinted to the region's stone.
- [x] **New monsters (batch 2), part 1: the Bloatcap.** (v0.30.0: floors 10-16, weight 5, `def.bursts`
  and `Game:burst`: when it dies, everything on the eight tiles round it, hero included, is poisoned
  (5 turns, 2 a turn; Iron Gut protects). 30 HP, 4-7, armour 1. Examine line, green spore cloud and
  SPORES! floater, burst sound, Pell lines, sprite. Clever bot counts the spores in a melee fight's
  cost. Before it the pool on floors 13-15 was only wisps and trolls. Measured (clever, seeds 1-100,
  sim depth 15): at speed 50 it made the deep game easier (died before floor 15 80/100, was 96);
  at speed 100 92/100, 11 deaths to it. Floors 1-9 only change when the torch runs out on floor 9
  (the darkness wave draws from floor 10's pool).)
- [x] **New monsters (batch 2), part 2: the Grudgebones.** (v0.31.0: floors 10-16, weight 5, `def.rises`.
  The first ordinary death leaves a heap (`Game:collapse`: sprite `bone_heap`, 1 HP, no statuses, a
  turn countdown over it) that gets up after 3 of its turns with half its HP (`Game:rise`), once. A
  blow on the heap always lands and finishes it; fire (flask, burning) or a crit / the Duellist's
  opening on the killing blow keeps it down from the start. Examine lines, DOWN... / RISES! floaters,
  clatter and reform sounds, Pell lines, `--grudge stand|heap|rise` screenshot helper. Measured
  (clever, depth 15): at 24 HP, 4-8 it made floors 10-14 easier (died before floor 15 78% on seeds
  1-150, 93% without it); 36 HP 6-10 87%; 46 HP 6-10 acc 2 92%; 40 HP 7-11 acc 3 91% (chosen,
  then 95% on 151-300). The clever bot smashes heaps at once, so rise time and HP barely move it.)
  A crypt creature that rises again once unless finished with fire or a crit.
- [x] **New monsters (batch 2), part 3: the Gaffling.** (v0.32.0: floors 10-16, `def.hooks`
  (`Game:canHook`, `Game:hookAct`): from 2-3 tiles in a straight, clear line (no wall, shut door,
  monster or merchant between) it casts a boathook; a hit bites for its damage and hauls the hero one
  tile toward it, then it waits 3 of its actions. 12 HP, 2-5, speed 150, eva 3, xp 4. Never drawn from
  the pool (weight 0): `def.escort` 0.3, it joins each monster or pack placed on its floors, beside
  them and over the count. Hook line and HOOKED! floater, hook sound, Pell lines, `--hook` helper.
  Measured (clever, seeds 1-300, depth 15; v0.31.0: died before 15 93%, floor 10 82.7%): in the pool
  at weight 4, no bite, 83% (it replaced trolls and wisps); escort 0.2, no bite, xp 9 88% (frail XP
  and loot); escort 0.3 with the bite, xp 4 94% (chosen), floor 10 unchanged at 82.7%.)
  A fast, frail thing that drags you a tile toward it.
- [x] **Special rooms, part 1: the vault.** (v0.33.0: `src/core/vault.lua`, own dice per floor, dug out
  of solid rock behind a room's wall after everything else is placed, so the floor is otherwise
  unchanged. 35% of non-boss floors from 2. New tile `T.LOCKED`: a wall to everyone until the hero
  walks into it with the key. The key hangs on an ordinary monster (`m.vaultKey`, one of the nearer
  half to the door; 1.5x HP, +1 damage, 1.5x XP; never a boss, thief or Gaffling), drops where it
  falls, and lives in `game.vault.hasKey`, not the pack; no use on the next floor. Inside: a Fine or
  better piece of gear from depth + 3, a second piece for another slot, two Healing Potions. No
  teleporting in while it's locked. Examine, map marker, HUD line, key over the keeper's head, sounds,
  Pell lines, `--vault door|key|open|keeper` helper, `--vaults P` in the sim. Measured (clever, seeds
  1-300, floor 10): 82.7% before; 85.3% with vaults (keeper anywhere, 1.0 opened a run); nearer
  keepers (1.2 a run) and hpGrowth 0.14 -> 0.15: 80.7% (chosen). The bot opens about half; the rest
  it mostly leaves shut because the torch is running down.)
- [x] **Special rooms, part 2: the armoury.** (v0.34.0: `src/core/armoury.lua`, own dice per floor. 35%
  of non-boss floors from 4 that have no vault. Takes over an existing room of 20+ tiles without the
  start, the stairs or Mother Gannet in it, where every way in can take a door (`A.sealable`) and the
  stairs can still be reached without it (`A.avoidable`). Four pieces of gear along the walls (weapon,
  armour, helmet, shield, from depth + 1) and 3 + depth/4 sleeping guards (at most 6) over the
  floor's count (`m.guard`). Crossed-sword doors, racks on the back wall, a log warning on seeing the
  door, examine entry, map marker until cleared, Pell lines, `--armoury door|in` helper,
  `--armouries P` in the sim. The clever bot rests to full before opening one. Measured (clever, seeds
  1-300, floor 10): 80.7% before, 78.3% with. It clears about one every other run and rarely dies in
  one; most of the rest it never finds before the torch runs down.)
- [x] **Special rooms, part 3: a shrine room.** (v0.35.0: the Thirsty Stone, `src/core/altar.lua`. From
  floor 3, 65% of floors with no boss, vault or armoury (about 27% of non-boss floors in all). A stone
  face in the middle of a candlelit room of 5 x 5 or more; walking into it opens a panel with the
  odds. Three drinks at 25 / 35 / 50% of Max HP: Fine+ gear 27, one worn piece up a quality 20,
  +4 Max HP 18, nothing 17, two or three monsters 18. Map marker, examine, Pell lines, "gulp" sound,
  `--altar see|open|fed|poor|full|last` helper, `--altars P` in the sim. Measured (clever, seeds 1-400,
  floor 10): 80.0%, 0.95 drinks a run (it keeps 40% of its HP back and only drinks with torch to spare).
  Found on the way: every "own dice per floor" feature was seeded with `seed * a + depth * b`, which
  this linear generator turns into rolls that march in step. 20% of runs had no armoury at all (3%
  expected), others one on eight floors running; Mother Gannet came every second floor. All of them now
  use `RNG.stream`.)

## Phase 4: The deepest floor

- [x] **Floor 15 finale.** A final boss fight and a victory screen with run stats. (v0.36.0: the Landlord,
  `Entities.final`, three phases (`Entities.phaseOf`, notches on his health bar): charges; below 67%
  rings for the regulars (kobold skulkers); below 34% a stunning "TIME!". `Game:win` opens the victory
  screen: go home (`Game:retire`: the run ends alive) or keep delving. Won runs wear a crown in the
  Hall (optional tenth field). `--finale see|bell|last|won|home` helper. Tuned on the clever bot
  brought to floor 15 warded (as skip ahead does), 120 heroes: with a boss floor's usual crowd most
  died before meeting him, so his floor has a quarter of the usual monsters (`floorCount`). 200 HP,
  9-13: beaten in 51% of the fights over 360 floors; 8-12 63%, 9-14 48%, 10-15 with acc 4 27%.)
- [x] **Daily delve.** Seed from the date; title screen option; best result per day saved. (v0.37.0:
  `src/core/daily.lua`. The day picks the seed and the hero; each floor is laid out from its own dice
  (`Daily.floorRng`), so every try meets the same floors whatever happened above. Kept in daily.txt
  (60 days: tries and the best run), with its own save slot, daily.sav. Dailies count for feats and
  the Hall like any run. `sim.lua --daily` plays them; `--mode daily`, `--daily` for screenshots.)
- [x] **Music.** Simple procedural chiptune loop per floor theme, with volume setting. (v0.37.0:
  `src/ui/tunes.lua` writes and renders five loops (four themes and bosses, 42 to 96 seconds) from a
  few numbers each; `src/ui/music.lua` renders 2 ms a frame, fades and loops. Music has its own level;
  Sound now sets each effect's volume, not the master. Nobody has listened to it yet but the tests:
  if Damian finds a tune dull or grating, change its line in `Tunes.defs` (bpm, chords, seed).)
- [x] **Balance pass.** Use the simulator plus a scripted "smarter bot" to tune so a good
  human run reaches floor 10 to 12 regularly. (Done over v0.8 to v0.36: the clever bot reaches floor 10
  in about 80% of runs, median floor 12.)

## Ongoing (do one when the top item is blocked or done early)

- [ ] Art pass: redraw one sprite family per night (monsters, items, tiles) with more detail. (Done: the eight
  plainest monsters, v0.39.0; kobold, archer, snatchling and the first three bosses, v0.40.0; weapons, armour,
  helmets and the tower shield, the hero and the Landlord, v0.42.0; potions, rings, chests,
  scrolls, buckler, lantern and Mother Gannet, v0.43.0; amulets, wolf tooth, kite shield, shrine and wooden door, and an emblem
  for each god, v0.44.0; stairs and their bars, the three traps, throwing knife, oil flask and the Thirsty Stone, v0.45.0.
  the Sump Hag, Thunder Eel, imp, wisp and troll, v0.47.0; golem, ooze, jelly, ripples and Mother Gannet's rug, v0.49.0.
  `--parade id,id` stands monsters round you for a look. Next: Banshee, Warlord and Ogre beside the newer bosses, the floors' odd tiles.)
- [x] Write five new feats. (v0.38.0: Encore, Shortcut, Mine Actually, Recount, Well Dressed. The gallery now
  scrolls (`R.featScroll`), so there's room for as many as we like. None of the new ones pays a chest.)
- [x] Profile on a large map and fix any frame time spikes. (v0.40.0, on a desktop, so ratios only: a play frame is
  16 to 27 draw calls and 3 KB of garbage on any floor; a turn takes 0.2 ms, 1 at worst; the autosave every 100
  turns took 5 and was the one real hitch. Now half that, and the bytes are the same.)
- [x] Hall of Legends: record and show each run's background (Sellsword / Duellist / Lamplighter),
  keeping old legends.txt lines readable. (v0.34.1: an optional ninth field; older runs show "-".)
- [x] Clever bot and the Gaffling: it doesn't yet step out of a Gaffling's line or count the hook in
  a fight's cost. Teach it, then re-measure (the deep game may need a touch more bite afterwards).
  (v0.42.0: `Bot.dodgeHook`, at most two sidesteps in a row, and a cast in `fightCost`. 200 heroes set down on
  floor 10 clear 1.95 floors on average, 1.75 without it: little more than noise, so nothing was re-tuned.
  Gafflings only turn up from floor 10, so the floor 10 benchmark doesn't see it.)
- [x] Re-measure each blessing alone with the clever bot. (29 Dec, v0.42.0, seeds 1-200, one shrine on floor 2, share
  reaching floor 10, give or take 3: hound 89.5, moth 85, hungry 84, bell 83.5, ember 82.5, no shrines at all 82.5,
  miser 78.5, pilgrim 77.5, anvil 76.5. So Anvil Skin, the bot's first choice, now does more harm than good.)
- [x] **Shrines, levelled (a balance item, take the nights it needs).** From the numbers above: give Anvil Skin,
  Pilgrim's Stamina and Miser's Purse a better gift or a lighter catch (nothing on a shrine should be worse than
  walking past), then re-order `Bot.BLESSING_ORDER` by a fresh measurement, then re-tune the monsters. The bot
  still uses the old order on purpose: with hound, bell, hungry, moth, ember, miser, pilgrim, anvil it reaches floor 10
  in 88.5% of seeds 1-400 (79.25% now), so the new order needs tougher monsters with it (`hpGrowth`, was 0.15).
  (v0.44.0. Big doses of each stat first, to see what a point is worth (table at the top of `blessings.lua`): a
  price of -1 Accuracy or -1 Evasion cost more than most gifts gave. Then one shrine on floor 2, seeds 1-400, share
  reaching floor 10, give or take 2: ember 88.2, miser 87.2, hound 87.2, bell 86.5, hungry 85.8, anvil 85.2, moth 84.2,
  pilgrim 83.2, no shrine 82.2. All four shrines in that order: 91.0% at the old `hpGrowth`; 86.2 at 0.20, 83.4 at 0.23
  (800 seeds), 79.9 at 0.24 (800 seeds), chosen. Sellsword 82.3, Lamplighter 84.3 (seeds 1-300). 200 heroes set
  down on floor 15 get past it in 27% of tries (29.5% before). Below: `deepGrowth` 0.4, `deepCount` 0.35, floors
  16 / 17 / 18 cleared by 70 / 50 / 31%, floor 21 by 43%. Twist "Big Lads Only" eased from 0.5 to 0.33.)
- [x] Lamplighter re-balance after vaults and armouries. (v0.34.2. Clever, seeds 1-300: as it was 86.7%;
  torch +75 85.7%; Max HP -8 85.7%; no knives 82.3% (chosen; 85.0% on seeds 301-600, was 88.0%).
  Duellist over the same 600: 80.0%.)
- [x] A feat each for cracking a vault, clearing an armoury, feeding the Thirsty Stone three times and beating
  the Landlord. (v0.38.0: Withdrawal, Call to Arms, Blood Money, Paid in Full.)
- [x] Vault variety: now and then something other than gear on the back wall. (v0.41.0: `vault.kind`, its own dice:
  treasury 50, choice 25 (three Fine+ pieces from depth + 4, `item.pick`), warden 25 (Vault Warden, `m.statue`,
  wakes once `vault.robbed` or hurt; prize from depth + 5). Clever, seeds 1-400, floor 10: 79.8%.
  `--vault choice|warden|wakes` helper.)
- [x] The Landlord's floor should look like his: a bar, barrels and stools in the stairs room. (v0.38.0, looks
  only: `Game:taproom`, floorboards, and kegs, bottles and a pint sign on the back wall. Nothing stands on
  the floor, so nothing looks solid that isn't.)
- [x] Something new below floor 15 for those who keep delving: the Flooded Halls have no monsters of their own.
  (v0.39.0: Sump Hag (`lurks`) and Thunder Eel (`shocks`), kept to that theme by `needs = "flooded"`.
  Grudgebones now run to floor 20 and Gafflings all the way down, where there were only trolls.)
- [x] Below floor 15 it's a cliff: the clever bot, set down on floor 16 with full health and its floor 15 gear,
  dies there in 72 of 100 tries, 200 turns in (it was 84). Find out why (30 monsters a floor? HP growth?)
  and ease it on the monster side, so beating the Landlord buys more than one floor. Leave floors 1-15 alone.
  (v0.40.0: `tests/deep.lua`, 200 heroes brought to floor 16 warded. Share clearing floors 16 / 17 / 18: as it was
  24 / 6 / 2%; `deepCount` 0.7 with `deepGrowth` 0.5 49 / 15 / 9%; 0.5 and 0.5 62 / 30 / 17%; 0.5 and 0 64 / 31 / 24%;
  0.35 and 0.5 74 / 46 / 35% (all those with an easier Kelpie); 0.4 and 0.5 with the final Kelpie 73 / 51 / 26%, chosen.)
- [x] A boss for floor 18 that belongs in the water, instead of the ordinary three coming round again.
  (v0.40.0: the Kelpie, `Entities.floorBosses[18]`; `Game:bossWave` / `breakWave`, and a dive in each later phase.
  Alone with it at full health the clever bot wins 90% (Landlord 81%), but it never forgets to step aside.
  Floor 21 on, the ordinary three still come round. `--kelpie see|rears|wave|under` helper.)
- [x] Floors 21 and 24: the ordinary bosses there are weaker than a troll (a Goblin Warlord on lap 2 has 75 HP).
  Give them bodyguards, or a floor boss of their own. (v0.42.0: the Ferryman on 21, `Game:bossSwing` / `landSwing`:
  a pole swung wide or short, two passengers, a boathook. From 24 on the ordinary three get `BOSS_TUNING.deepHp`,
  `deepDmg` and two trolls. 120 heroes set down on floor 21 by `tests/deep.lua`: 40% clear it (34% before, when
  the boss was a walkover but there were more monsters). Alone with the boss at full health the clever bot beats
  the Ferryman 68%, floor 24's 55%, floor 27's 40%. `--ferry see|wide|close|swing|aboard|guards` helper.)
- [x] Tables and stools in the Landlord's taproom that really are in the way: something to put between you and
  his charge. Needs his win rate measuring again (about half the fights, see v0.36.0).
  (v0.45.0: `src/core/taproom.lua`, up to four tables, some with a stool. His charge goes through one: it breaks, and
  he loses `Taproom.DAZE` turns. `Bot.behindTable` uses them. 240 heroes brought to floor 15 warded, two layouts each:
  he's beaten in 51.0% of 337 fights, give or take 2.7 (50.6% of 340 without furniture), so his numbers stay. The bot
  mostly fights him from the corridor and breaks one table in 20 fights; set down in the taproom at full health, alone
  with him, one in 5, and it wins 59.7% (58.8% ignoring them, 720 fights each: no real difference). So what they're worth
  to a person who baits him on purpose isn't known. In his last phase he now charges if he has a run at you and shouts
  if not (it was the other way round), so they still matter then. `--finale table|smash` helper.)
- [x] The daily delve, a twist a day: one rule that changes (twice the traps, no merchant, torches burn short).
  Show it on the daily screen; check each with `sim.lua --daily`. (v0.43.0: nine of them, `src/core/twists.lua`;
  none touches the torch or healing. `sim.lua --daily --twist id`, clever, 100 days, share reaching floor 10:
  no twist 77%, rent 89, stars 86, tempers 85 (at 2 and 2 only 45), gods 83, market 80, flagstones 79,
  insomnia 79, bruisers 76, muster 74.)
- [x] The clever bot always fights a Vault Warden: teach it to grab and go when the fight looks dear.
  (v0.47.0: `Bot.shunnedWarden`, when the fight would cost half its HP or more. Clever, seeds 1-800, floor 10:
  80.5% against 79.9% without, so nothing was re-tuned.)
- [x] Armoury variety, as with vaults: now and then the guards are awake and playing dice, or one is a captain.
  (v0.43.0: `armoury.kind`, its own dice: asleep 50, dice 25 (`m.dicing`, a chest for the winner, the first blow
  can't miss), captain 25 (`m.captain`, `m.prize`). Clever, seeds 1-400, floor 10: 79.25%. `--armoury dice|captain`.)
- [x] A floor event for the Fungal Caverns (floors 11 to 15): spore drifts that move from room to room.
  (v0.46.0: `src/core/drift.lua`, two clouds on floors 11, 13 and 14, a tile every three turns; poison to whoever is awake
  and in view in one, and a flask lights the lot (`Drift.BLAZE`). 200 clever heroes set
  down on floor 11, four layouts each, without / with drifts: 66.8 / 63.6% reach floor 12, 37.1 / 34.0% 13, 16.4 / 16.1% 14,
  6.6 / 6.8% 15, give or take 1.7 each: a little harder at most. The bot keeps out of them (`Bot.mindDrift`) but hardly ever lights one. `--drift see|in|burn|aim` helper.)
- [x] Look at a worn item beside the one on the floor in the examine panel (better or worse, at a glance).
  (v0.42.0: `Examine.compare`; and a green arrow in the pack on anything better than what's worn.)
- [x] The same green arrow on gear lying in the dungeon. (v0.43.0: `isBetter`, worked out once a turn. Mother
  Gannet's cards already say "Better than your ...".)
- [x] A floor boss for 24, 27 or 30 of its own, so those who get that far meet somebody new.
  (v0.48.0: the Toad King on 24, `Game:bossLeap` / `landLeap`, then `m.dazed`. 160 heroes brought to floor 23
  warded, three layouts of 24 each, alone with the boss at full health: he's beaten in 65% (ogre and trolls 74%).
  A longer daze makes him harder for the bot, which would sooner dodge a leap than trade blows. `--toad` helper.)
- [x] Floor 27 (a Banshee come round again) could have somebody of its own too.
  (v0.49.0: the Washerwoman, `Game:bossKeen` / `letKeen`, with standing stones for cover in `src/core/menhirs.lua`.
  134 heroes brought to floor 27 warded, three layouts each, alone with her at full health: beaten in 61% (57.5% at
  300 HP, 66% at 260). One keening in five starts with no cover in reach, mostly when the bot is fighting in a
  corridor. Skip ahead now goes to 27. `--washer` helper.)
- [ ] Floor 30 is a Goblin Warlord with 195 HP and two trolls: weaker than the bosses above him. Somebody of its own,
  or more `deepHp` with each lap.
- [ ] The clever bot fights the Washerwoman in corridors, where there's nowhere to hide. Teach it to hold its ground by a stone.
- [ ] The clever bot doesn't count Bramble Hide's thorns or the Heron's first blow when it weighs up a fight (`fightCost`).
- [ ] Two knacks that play off the new gods (a harder first blow, sharper thorns), measured as all knacks are.
- [ ] Standing stones or pillars in the odd big hall higher up (`Menhirs.place`): cover from archers. Measure at floor 10.
- [x] Mother Gannet, a tune of her own while you're at her stall, and a short sting for a shrine.
  (v0.44.0: `Tunes.defs.gannet`, heard within `Music.EARSHOT` steps once you've seen her; `shrine` and `blessed`
  sounds. As with the other tunes, only the tests have listened to it.)
- [x] A page of lifetime numbers from the title screen: runs, kills, deepest floor, what kills you most.
  (v0.39.0: the Reckoning, X from the Hall of Legends. `src/core/tally.lua`, kept in tally.txt.)
- [x] Clear the drawing code of names that hide others (v0.38.0's crash was a local called `bar` over the
  function `bar`): a small test that reads the source for locals reusing a file-level function's name.
  (v0.40.0: tests/test_shadowing.lua, over the whole game. It found no others.)
- [x] The careful bot's Lamplighter dies on floor 1 in 14 runs of 300, the Duellist in 1 of 400. Find out why (no
  knives? the smaller Max HP?) and make his first floor a little kinder without helping him later.
  (v0.44.1: bats and rats against 15 HP. Even at 18 HP 1 in 50 died there; a Healing Potion in the kit makes it 1 in
  800. To pay for it: one flask, not two (85.9% reach floor 10), and torch +75, not +100: 81.1%, seeds 1-800.)
- [ ] A fourth background, once the three have settled: somebody who isn't a fighter at all.
- [x] More gods: two or three new blessings, so four shrines don't show most of the eight. Use the table at the top of
  `blessings.lua` to price them, then measure each alone (`--shrines 2 --force id`).
  (v0.50.0: the Bramble Mother (`thorns`), the Patient Heron (`firstBlow`), the Magpie Duchess (`findDepth`). One shrine on
  floor 2, seeds 1-400: heron 75.2%, bramble 74.2, magpie 70.8, ember 69.0, none 67.5. A new god has to go in
  `Bot.BLESSING_ORDER` or the bot walks past it. With all eleven: clever
  80.2% (seeds 1-800), Sellsword 83.3, Lamplighter 84.7 (1-300), so the monsters stay as they were. The daily twist
  "Feast of All Gods" had gone from 84% to 94%; monsters have 15% more health on that day now: 81%.)
- [x] A shrine you can see: put the standing stone itself in the first room of a shrine floor, once you've chosen.
  (v0.45.0: `game.stone`, in the wall near where you arrive, so it's never in the way. `--mode chosen` helper.)
- [x] Say in the character sheet what your blessings do (gift and price), not just their names. (v0.45.0: the pack's
  other page, L1 / R1, `R.drawHero`, with the knacks as well. `--mode hero --sel N` helper.)
- [x] A few more lines for Pell at a shrine, one or two for each god. (v0.45.0: `Host.lines.blessed_<god>`.)
- [ ] Teach the clever bot to fight the Landlord inside his taproom, tables and all, so they can be measured properly.
- [ ] Furniture elsewhere: the odd crate or barrel in an ordinary room, to fight round. (`Taproom.place` keeps a room
  in one piece. Shooters and Gafflings make it matter; measure at floor 10.)
- [x] The Hero page could say what the hero's background does as well. (v0.46.0: `lasting` in backgrounds.lua.)
- [ ] The clever bot never throws a flask into a spore drift on purpose: teach it, and see what the flasks are worth there.
- [ ] Something of their own for the Flooded Halls (16 on), as the caverns have their drifts: a tide that comes and goes?
