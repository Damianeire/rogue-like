# Changelog

## v0.3.0 (2026-12-13)
- Harder show, first pass. More monsters on every floor (about half again as many by floor 6).
- Monsters grow tougher the deeper you meet them: more HP, and harder hits every few floors.
- From floor 3, monsters often come in packs of two or three of the same kind.
- From floor 2, a monster that spots you shouts for backup and wakes its sleeping neighbours.
- Healing Tonics, natural healing and the floor timer are unchanged. Floor 1 is as gentle as before.
- Try it: reach floor 3 or 4 and fight in the open versus in a corridor. Corridors matter now.
Sim (200 seeds each): clever bot reaches floor 10 in 80% (was 99%), deaths mostly floors 9 to 12.
Dumb bot reaches floor 10 in 0% (was 4%), median death floor 6.

## v0.2.1 (2026-12-13)
- No gameplay changes. Behind the scenes there are now two test players that each play
  hundreds of seeded games after every change: a "dumb" one that charges everything and a
  "clever" one that fights in corridors, rests, saves Fizzy Courage for big monsters and
  escapes with coupons or the stairs. They're the measuring stick for tomorrow's difficulty work.
- Try it: nothing new to see; the screenshot autopilot now plays like the clever bot.
Sim (200 seeds each): dumb reaches floor 10 in 4% (deaths mostly floors 5 to 9);
clever reaches floor 10 in 99% (deaths floors 12 to 14). Target is about 80% for clever.

## v0.2.0 (2026-12-13)
- Floor map: press R1 (M on a keyboard) to see everything you've explored on this floor.
  You blink with a white ring, found stairs glow yellow, items you've spotted are shown, and
  monsters in view are marked red. Any button closes it.
- Minimap in the top-right corner of the play screen. It fades out of the way when you walk under it.
  Turn it off in the pause menu (Minimap: ON/OFF); the setting is remembered.
- How to play now lines up its buttons in a neat column and mentions R1.
- Try it: explore a bit on floor 1, then press R1. A Leaked Floor Plan fills the whole map in.
Sim (old single bot, unchanged): median floor 9, p90 12, died 100/100.

## v0.1.2 (2026-12-12)
- Unlimited pockets: you always pick up what you walk over.
- Identical items stack ("Healing Tonic x3"). Using, equipping or dropping takes one from the stack.
- The pockets list scrolls when you have more than ten kinds of item.
- The "Pockets Full" achievement is replaced by "Hoarder" (carry fifteen items).
- Try it: open your pockets with X after a couple of floors.

## v0.1.1 (2026-12-12)
- Walls are always visible now. Side walls used to be drawn almost black and looked like empty space.
- New FEEDBACK.md in the repo: write playtest notes there and the nightly run acts on them first.
- Try it: any room; the left and right walls are now light stone blocks.

## v0.1.0 (2026-12-12)
- First playable build. Endless floors of rooms and corridors, 4-way movement, bump-to-attack combat.
- 8 original monsters (Ratings Rat, Boom-Mic Bat, Feral Intern, Hype Slime, Stagehand Imp,
  Lint Golem, Spotlight Wisp, Bouncer Troll) that sleep, wake, chase and scale with depth.
- Items: Healing Tonic, Fizzy Courage, Teleport Coupon, Leaked Floor Plan, 4 weapons, 3 armours.
- VOX the AI host comments on kills, crits, near-deaths and your choices.
- 17 achievements, most of which reward Bronze, Silver or Gold Fan Boxes.
- Live viewer count, floor timer ("BREAK"): when it runs out, extra monsters are sent in.
- Pixel art tiles and sprites at 3x scale, made for the 1280x720 screen.
- Ships as a self-contained TrimUI app (Apps folder, no PortMaster needed) with LOVE bundled.
- Try it: Start on the title screen shows the controls. Start in game opens the pause menu
  (swap A/B lives there).
Sim: median floor 7, p90 8, died 150/150.
