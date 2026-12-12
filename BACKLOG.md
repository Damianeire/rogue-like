# Backlog

Work top to bottom. Split anything too big for one night into smaller items.
Each item says what "done" looks like.

## Phase 1: Handheld essentials and game feel

- [ ] **Save and continue.** Quitting (pause menu, or `love.quit`) saves the run to the save
  directory; the title screen shows "Continue" when a save exists. Save is deleted on death
  (it's a roguelike). Core: `Game:serialize()` / `Game.deserialize()` with a round-trip unit test.
- [ ] **Sound effects.** Synthesize short chiptune SFX at load time with `love.sound.newSoundData`
  (no audio files needed): step, hit, miss, crit, kill, pickup, stairs, level up, achievement
  jingle, death sting. Volume option in the pause menu (Off / Low / High), saved in settings.
- [ ] **Smooth movement.** Player and monsters tween between tiles (~80 ms); attacks do a short
  lunge toward the target. Input still feels instant (no waiting for tweens before the next move).
- [ ] **Item stacking.** Identical consumables stack in the inventory ("Healing Tonic x3");
  INV_SIZE counts stacks. Update tests and the bot.
- [ ] **Pixel font.** Replace the default font with a bitmap pixel font defined as text glyphs
  (like sprites) and loaded with `love.graphics.newImageFont`. Must stay readable at 1280x720.
- [ ] **Screen juice.** Small screen shake on crits and when the player takes 5+ damage;
  brief white flash on the hit monster; confetti burst on achievement unlock.
- [ ] **Examine mode.** Hold L1 to cycle through visible monsters and items; shows name,
  HP, description and threat level in a panel.
- [ ] **Minimap.** R1 toggles a minimap overlay of explored tiles, stairs (if seen) and the player.

## Phase 2: The show

- [ ] **Sponsors.** On arriving at floors 2, 4, 6, 8: pick one of three sponsor deals
  (a perk with a catch, e.g. "+25% damage, monsters drop no loot"). Sponsor shown in HUD.
- [ ] **Audience votes.** Every ~150 turns VOX announces a viewer vote and applies a random
  floor modifier for 50 turns (lights out, double loot, monster party, slippery floors).
- [ ] **Fan Box opening animation.** Opening a box plays a short reveal (shake, burst, items
  fly out) instead of just log lines.
- [ ] **Achievement gallery.** Lifetime achievements persist across runs. Gallery screen from
  title and pause menu; locked ones show "???" with a hint.
- [ ] **Hall of Fame.** Top 10 runs by peak viewers saved and shown on the title screen.
- [ ] **Floor bosses.** Every third floor has a "Floor Manager" boss guarding the stairs
  (original design, unique sprite, one special attack). Stairs stay locked until it's down.
- [ ] **The Green Room.** Occasional safe room with a vending machine where viewers can be
  spent ("cash in your fame") on items. Viewers drop when you spend them.
- [ ] **More VOX.** 3x more host lines, context aware (low viewers, long streak without damage,
  repeated deaths to the same monster type across runs).

## Phase 3: Depth

- [ ] **Doors.** Closed doors block sight, open when walked into; some rooms have them.
- [ ] **Throwables.** Stage-light bulbs and darts: aim with the D-pad, A to throw, damage the
  first monster in line.
- [ ] **New monsters (batch 1).** Three new floor 6 to 12 monsters with abilities: ranged
  attacker, one that steals an item and flees, one that splits when hit.
- [ ] **Status effects.** Poisoned, stunned, on fire. Shown as HUD icons. Some monsters and
  items apply them.
- [ ] **Traps.** Hidden trapdoors (drop a floor), spike plates, confetti cannons that wake
  the whole floor. Revealed when adjacent with some chance.
- [ ] **Perks on level up.** Choose one of three perks (e.g. +max HP, crit chance, heal on kill).
- [ ] **Contestant archetypes.** Pick at start: Roadie (tough), Session Bassist (rhythm-based
  crits), Stage Manager (sees the floor timer bonus). Different starting kit.
- [ ] **Floor themes.** Every 5 floors the palette and wall/floor sprites change
  (backstage, sound stage, flooded studio basement).
- [ ] **New monsters (batch 2).** Three more for floors 10 to 15.
- [ ] **Special rooms.** Prop warehouse (lots of items, lots of monsters), vault (locked,
  key elsewhere), shrine (trade HP for a gift).

## Phase 4: Season finale

- [ ] **Floor 15 finale.** A season-finale boss fight and a victory screen with run stats.
- [ ] **Daily episode.** Seed from the date; title screen option; best result per day saved.
- [ ] **Music.** Simple procedural chiptune loop per floor theme, with volume setting.
- [ ] **Balance pass.** Use the simulator plus a scripted "smarter bot" to tune so a good
  human run reaches floor 10 to 12 regularly.

## Ongoing (do one when the top item is blocked or done early)

- [ ] Art pass: redraw one sprite family per night (monsters, items, tiles) with more detail.
- [ ] Write five new achievements.
- [ ] Profile on a large map and fix any frame time spikes.
