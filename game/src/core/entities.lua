-- Monster definitions and entity factories.
-- Classic fantasy creatures with original names, stats and descriptions.

local Themes = require("src.core.themes")

local Entities = {}

-- dmg = {min, max}; speed 100 = one action per player turn
-- maxDepth retires the early fodder (rats, bats, goblins, oozes) by floor 7, so the middle
-- floors are full of real threats rather than diluted by easy kills (v0.5.1 tuning).
-- erratic = chance per action to stumble randomly instead of chasing
-- afflicts = a melee hit that lands has `chance` of leaving a status on you (src/core/status.lua):
--   { id = "poison" | "burning" | "stun", chance, turns, dmg (a turn, for poison and burning) }
-- bursts = when it dies, every creature next to it (the hero too) gets this status: { id, turns, dmg }
-- hooks = from 2 to `range` tiles away in a straight, clear line it casts a hook that hauls you a
--   tile toward it (if it hits), then waits `reload` of its own actions: { range, reload }
-- escort = never picked on its own: with this chance it joins each monster (or pack) placed on a floor
--   in its depth range, beside them and on top of the floor's count
-- lurks = lies under the water, only ripples showing, until you are next to it (Game:lurkAct): its first
--   blow then always lands. Hurt below `dive` of its HP it goes under once more and swims round for
--   `away` actions first. Strike the ripples and it can't dodge, and it's hauled up: { dive, away }
-- shocks = charges up for `charge` of its own actions, then shocks everything within `range` steps, hero
--   and monsters alike (Game:shockAct), and waits `reload` actions: { range, charge, reload, dmg }
-- needs = only on floors of this theme (src/core/themes.lua)
-- rises = the first death leaves a heap that gets up again: { turns (its actions), hp (fraction) }
-- v0.12 (more and better gear): monsters from floor 3 down got about a third more HP and +1 damage,
-- with gentler growth per floor (see TUNING), so floors 7 to 9 share the danger instead of 9 alone.
Entities.defs = {
  {
    id = "giant_rat", name = "Giant Rat", sprite = "rat",
    hp = 5, dmg = { 1, 3 }, acc = 0, eva = 0, armor = 0, speed = 100, xp = 2,
    minDepth = 1, maxDepth = 4, weight = 10,
    desc = "The size of a small dog. The temper of a large one.",
  },
  {
    id = "cave_bat", name = "Cave Bat", sprite = "bat",
    hp = 4, dmg = { 1, 2 }, acc = 1, eva = 2, armor = 0, speed = 200, xp = 3, erratic = 0.45,
    minDepth = 1, maxDepth = 4, weight = 7,
    desc = "Swoops, bites, leaves. Mostly hits the ceiling.",
  },
  {
    id = "goblin", name = "Goblin", sprite = "goblin",
    hp = 9, dmg = { 2, 4 }, acc = 0, eva = 0, armor = 0, speed = 100, xp = 4,
    minDepth = 2, maxDepth = 6, weight = 9,
    desc = "Small, green, armed with a sharpened spoon and boundless confidence.",
  },
  {
    id = "bog_ooze", name = "Bog Ooze", sprite = "ooze",
    hp = 15, dmg = { 1, 4 }, acc = -1, eva = -2, armor = 1, speed = 50, xp = 5,
    minDepth = 2, maxDepth = 6, weight = 6,
    desc = "Sticky, slow and much bigger than it needs to be.",
  },
  {
    id = "imp", name = "Imp", sprite = "imp",
    hp = 14, dmg = { 3, 6 }, acc = 1, eva = 3, armor = 0, speed = 100, xp = 6,
    afflicts = { id = "poison", chance = 0.35, turns = 4, dmg = 1 },
    minDepth = 3, maxDepth = 10, weight = 7,
    desc = "Mischief on legs, with a sting in the tail.",
  },
  {
    id = "mud_golem", name = "Mud Golem", sprite = "golem",
    hp = 32, dmg = { 4, 7 }, acc = 0, eva = -3, armor = 2, speed = 50, xp = 9,
    afflicts = { id = "stun", chance = 0.3, turns = 1 },
    minDepth = 4, maxDepth = 12, weight = 5,
    desc = "Somebody's pottery project, animated by spite.",
  },
  {
    -- keeps its distance: looses an arrow from up to `range` tiles when it has line of sight,
    -- then needs `reload` of its own actions before the next one. Weak up close.
    id = "skeleton_archer", name = "Skeleton Archer", sprite = "archer",
    hp = 11, dmg = { 2, 4 }, acc = 1, eva = 2, armor = 0, speed = 100, xp = 7,
    ranged = { range = 4, dmg = { 2, 5 }, reload = 2, verb = "shoots" },
    solo = true,          -- never comes in packs (three of them is a firing squad)
    minDepth = 4, maxDepth = 11, weight = 6,
    desc = "Has nothing but time, and a great many arrows.",
  },
  {
    -- when another monster blocks its way to you, it runs round another tunnel to reach you
    id = "kobold_skulker", name = "Kobold Skulker", sprite = "kobold",
    hp = 15, dmg = { 3, 6 }, acc = 1, eva = 2, armor = 0, speed = 100, xp = 7,
    flanks = 16,          -- longest detour (in steps) it will take to get at you
    minDepth = 5, maxDepth = 10, weight = 6,
    desc = "Knows every back tunnel in the dungeon. Uses all of them.",
  },
  {
    -- a hit grabs one thing from your pack (never what you're wearing), then it runs, faster than
    -- you; out of your sight for long enough and it's gone with it. Kill it to get it back.
    id = "snatchling", name = "Snatchling", sprite = "snatchling",
    hp = 12, dmg = { 2, 4 }, acc = 1, eva = 4, armor = 0, speed = 150, xp = 8,
    thief = true,
    solo = true,          -- one pair of sticky hands per room is plenty
    minDepth = 6, maxDepth = 12, weight = 2,
    desc = "Small, quick and light-fingered. Whatever you're carrying, it wants it more.",
  },
  {
    -- struck and not killed, it splits: half its HP stays, half wobbles off as a second jelly on a
    -- free tile beside it (while it has at least Game.SPLIT_MIN left). Fire seals it: no split.
    id = "quiverjelly", name = "Quiverjelly", sprite = "jelly",
    hp = 26, dmg = { 4, 6 }, acc = 0, eva = -2, armor = 0, speed = 100, xp = 10,
    splits = true,        -- (each half is worth half the XP, so splitting it is no XP farm)
    alert = "The Quiverjelly quivers violently. Things nearby take the hint.",
    solo = true,          -- it brings its own friends, in a manner of speaking
    minDepth = 6, maxDepth = 12, weight = 3,
    desc = "Hit it and there are two of it. Hit it harder and there are none.",
  },
  {
    id = "will_o_wisp", name = "Will-o'-Wisp", sprite = "wisp",
    -- (v0.25: 4-7 before its touch could set you alight)
    hp = 16, dmg = { 3, 6 }, acc = 2, eva = 2, armor = 0, speed = 150, xp = 10, erratic = 0.15,
    afflicts = { id = "burning", chance = 0.3, turns = 3, dmg = 2 },
    minDepth = 5, maxDepth = 15, weight = 5,
    desc = "A pretty light that wants you dead. Burns a bit.",
  },
  {
    -- when it dies it bursts: everything next to it (you too) breathes in its spores and is
    -- poisoned. Kill it from a distance, or step in and take the dose. (v0.30: at speed 50 it
    -- made floors 10-14 easier, diluting the trolls and wisps; at 100 the deep game stays as hard.)
    id = "bloatcap", name = "Bloatcap", sprite = "bloatcap",
    hp = 30, dmg = { 4, 7 }, acc = 0, eva = -2, armor = 1, speed = 100, xp = 12,
    bursts = { id = "poison", turns = 5, dmg = 2 },
    minDepth = 10, maxDepth = 16, weight = 5,
    desc = "A mushroom the size of a barrel and twice as full of itself. Don't be next to it when it goes.",
  },
  {
    -- the first time it dies it collapses into a heap of bones instead (`Game:collapse`), and after
    -- `turns` of its own actions it pulls itself back together with `hp` of its full HP. One blow
    -- on the heap (it always lands) scatters it for good, and so does fire or a crit (or the
    -- Duellist's opening) on the killing blow. Only once: the second time it stays down.
    -- (v0.31: at 24 HP, 4-8 it diluted the trolls and wisps and made floors 10-14 easier: clever
    -- died before floor 15 in 78% of seeds 1-150 against 93% without it. At 40 HP, 7-11, acc 3: 91%.
    -- The clever bot nearly always smashes the heap at once, so the rise itself barely shows there.)
    id = "grudgebones", name = "Grudgebones", sprite = "grudgebones",
    hp = 40, dmg = { 7, 11 }, acc = 3, eva = 0, armor = 1, speed = 100, xp = 12,
    rises = { turns = 3, hp = 0.5 },
    minDepth = 10, maxDepth = 20, weight = 5,
    desc = "A skeleton with unfinished business, mostly with you. It doesn't stay dead without help.",
  },
  {
    -- casts a boathook along a straight, clear line and hauls you a tile toward it (Game:hookAct):
    -- out of a doorway, off the stairs, into the middle of its friends. Quick, but made of very little.
    -- It never turns up on its own (weight 0): it tags along beside other monsters (`escort`), on top
    -- of the floor's count. (v0.32: in the pool at weight 4 it took the place of trolls and wisps and
    -- made floors 10-14 much easier: clever died before floor 15 in 83% of seeds 1-300, was 93%.)
    id = "gaffling", name = "Gaffling", sprite = "gaffling",
    hp = 12, dmg = { 2, 5 }, acc = 2, eva = 3, armor = 0, speed = 150, xp = 4,
    hooks = { range = 3, reload = 3 },
    escort = 0.3,         -- chance it tags along with each monster (or pack) placed on its floors
    minDepth = 10, maxDepth = 99, weight = 0,
    desc = "Small, slimy and armed with a boathook. It thinks you're the catch of the day.",
  },
  {
    id = "cave_troll", name = "Cave Troll", sprite = "troll",
    hp = 41, dmg = { 5, 9 }, acc = 1, eva = -1, armor = 2, speed = 100, xp = 14,
    minDepth = 6, maxDepth = 99, weight = 5,
    desc = "Big, green, and not interested in your riddles.",
  },
  {
    -- stands in some vaults as an empty suit of armour (`m.statue`, Vault.warden) until something is
    -- taken from the shelves, or something hits it. Its HP and blows go by the floor, not by the table.
    -- Slow on purpose: grab what you came for and you can walk away from it.
    id = "vault_warden", name = "Vault Warden", sprite = "warden",
    hp = 28, dmg = { 4, 8 }, acc = 2, eva = -2, armor = 3, speed = 50, xp = 12,
    warden = true, solo = true,
    minDepth = 2, maxDepth = 99, weight = 0,
    desc = "Nobody has been inside that armour for years. It hasn't let that affect its work.",
  },
  -- the Flooded Halls (floor 16 down, after the last boss: nothing here touches the floor 10 benchmark)
  {
    id = "sump_hag", name = "Sump Hag", sprite = "sump_hag",
    hp = 70, dmg = { 9, 14 }, acc = 3, eva = 1, armor = 1, speed = 100, xp = 22,
    lurks = { dive = 0.5, away = 3 }, needs = "flooded",
    minDepth = 16, maxDepth = 99, weight = 6,
    desc = "Lives at the bottom of the puddle. Comes up for air, gossip and ankles.",
  },
  {
    id = "thunder_eel", name = "Thunder Eel", sprite = "thunder_eel",
    hp = 60, dmg = { 6, 10 }, acc = 3, eva = 3, armor = 0, speed = 100, xp = 24,
    shocks = { range = 2, charge = 2, reload = 5, dmg = { 16, 24 } }, needs = "flooded",
    solo = true,          -- (two charging at once leaves nowhere to stand)
    minDepth = 16, maxDepth = 99, weight = 5,
    desc = "Part eel, part weather. When it starts to crackle, be somewhere drier.",
  },
}

-- Difficulty knobs (monster side only: healing, tonics and the floor timer are not touched).
-- Tuned against the benchmark bots in tests/sim.lua; see CLAUDE.md for the targets.
Entities.TUNING = {
  -- v0.11 (new gear slots): hpGrowth 0.06 -> 0.13, dmgEvery 5 -> 2. v0.12 (more weapons, quality
  -- tiers): tougher base stats from floor 3 instead, and gentler growth: 0.10 and 3. v0.14 (shrine
  -- blessings, about +5 points for the clever bot): hpGrowth 0.12. v0.15 (omens, about -5): 0.11.
  -- v0.19 (the merchant, about +5): 0.13. v0.22 (throwing knives and flasks, about +3.5): 0.14
  -- (0.15 measured 79.0% over seeds 1-600). v0.25 (status effects: poison, burning, stun, about
  -- -10 for the clever bot at 0.14): 0.12. v0.27 (a perk every level, about +7): 0.14.
  -- v0.33 (vaults, about +3): 0.15.
  -- v0.44 (every shrine blessing worth having, about +10; monsters outlast it, runs are hardly longer): 0.24.
  hpGrowth = 0.24,      -- extra max HP per floor below the monster's first floor (fraction of base)
  dmgEvery = 3,         -- +1 damage (min and max) every N floors below its first floor (0 = off)
  accEvery = 0,         -- +1 accuracy every N floors below its first floor (0 = off)
  countBase = 8,        -- monsters per floor = countBase + floor(depth * countPerFloor) + 0..2
  countPerFloor = 2.6,  -- (v0.13: 4, 1.5 and 18 before floors grew from 60x36 to 80x48)
  countCap = 30,
  packFrom = 3,         -- first floor where monsters can come in packs
  packChance = 0.5,     -- chance a placed monster brings 1-2 friends of the same kind
  alertRadius = 8,      -- a monster that spots you wakes sleeping monsters this close to it
  alertFrom = 2,        -- first floor where that happens (floor 1 stays gentle)
  bossFloorCount = 0.7, -- regular monster count on boss floors (the crew clears the set for the boss)
  -- below the Landlord (v0.40: tests/deep.lua measures these; floors 1 to 15 don't see them;
  -- v0.44, with the new hpGrowth: 0.5 and 0.4 before)
  deepGrowth = 0.4,     -- each floor below 15 counts as this much of a floor for the growth above
  deepCount = 0.35,     -- of the usual monster count
}

Entities.byId = {}
Entities.escorts = {}
for _, d in ipairs(Entities.defs) do
  Entities.byId[d.id] = d
  if d.escort then Entities.escorts[#Entities.escorts + 1] = d end
end

-- Floor bosses: one guards the stairs room on every BOSS_EVERY-th floor and the hatch stays
-- sealed until it is beaten. They cycle in this order, coming back tougher each lap.
-- move: the special move (see Game:bossMove). cooldown: own actions between uses.
Entities.BOSS_EVERY = 3
Entities.bosses = {
  {
    id = "goblin_warlord", name = "Goblin Warlord", sprite = "boss_warlord",
    hp = 34, dmg = { 2, 5 }, acc = 1, eva = 0, armor = 1, speed = 100, xp = 25,
    move = "summon", cooldown = 7, minion = "goblin", maxMinions = 4,
    desc = "Rules by volume. Of goblins, and of shouting.",
    intro = "The Goblin Warlord. A crown, an army, and a lisp. Do not mention the lisp.",
  },
  {
    id = "ogre_brute", name = "Ogre Brute", sprite = "boss_ogre",
    hp = 58, dmg = { 4, 7 }, acc = 1, eva = -1, armor = 2, speed = 100, xp = 40,
    move = "charge", cooldown = 4,
    desc = "Tall as a door, and goes through them as well.",
    intro = "An Ogre Brute. He charges. Not money. At you. Mind the straight lines.",
  },
  {
    id = "banshee", name = "Banshee", sprite = "boss_banshee",
    hp = 70, dmg = { 3, 7 }, acc = 2, eva = 1, armor = 1, speed = 100, xp = 55,
    move = "shout", cooldown = 6, shoutRange = 4,
    desc = "Her wail stops hearts. Mostly it just stops you.",
    intro = "A banshee. Cover your ears. I'll keep writing; I'm used to bad reviews.",
  },
}

-- The last boss, once, on floor FINAL_DEPTH. Beating him wins the run (Game:win); the stairs behind
-- him go on down for anyone who wants to. phases: as his health falls below each `below` he
-- changes tactics, trying that phase's moves in order (the first one that can be done).
Entities.FINAL_DEPTH = 15
Entities.final = {
  id = "landlord", name = "Landlord", sprite = "boss_landlord", final = true,
  floorCount = 0.25,    -- of the usual monsters on his floor: he's barred most of them
  hp = 200, dmg = { 9, 13 }, acc = 3, eva = 0, armor = 2, speed = 100, xp = 120,
  minion = "kobold_skulker", maxMinions = 2, shoutRange = 5,
  phases = {
    { below = 1.01, moves = { "charge" }, cooldown = 4 },
    { below = 0.67, moves = { "summon", "charge" }, cooldown = 5,
      say = "The Landlord reaches for the bell. \"REGULARS! We've got a runner!\"" },
    { below = 0.34, moves = { "charge", "shout" }, cooldown = 5,   -- (shouts when he has no run at you)
      say = "The Landlord rolls up his sleeves. \"Right. LAST ORDERS.\"" },
  },
  text = {
    summon = "The Landlord rings the bell. The regulars come running!",
    shout = "\"TIME!\" bellows the Landlord. You're stunned!",
    charge = "The Landlord comes over the bar at you!",
  },
  cry = { summon = "REGULARS!", shout = "TIME!", charge = "OI!" },
  desc = "He dug the cellar. Then he kept digging. Nobody who falls in has ever settled up.",
  intro = "The Landlord! So this is where the floor went. He says you owe him for the pint.",
}

-- Bosses that keep to one floor instead of taking a turn in the cycle.
-- waves = the "wave" move (Game:bossWave): rears for `charge` of its own actions, then a wave rolls out
--   three tiles wide and `length` long toward the hero, hurting and sweeping back (up to `push` tiles)
--   everything in its path.
-- pole = the "swing" move (Game:bossSwing): winds up for `charge` of its own actions, then sweeps either
--   everything up to `near` tiles off, diagonals included, or everything beyond that out to `far`,
--   whichever you're in. `back` = the winding up before it comes round the other way (in a phase with `again`).
-- "dive" is a lurker's dive (see `lurks` above), once a phase.
-- leap = the "leap" move (Game:bossLeap): crouches for `charge` of its own actions, then comes down on
--   the tile the hero stood on, hurting everything within `radius` of it (diagonals included), and lies
--   winded for `winded` actions. In a phase with `again` it goes straight up a second time first.
-- keen = the "keen" move (Game:bossKeen): draws breath for `charge` of its own actions, then screams: everything
--   it can see within `range` is hurt, and it's hoarse for `winded` actions. Anything that blocks sight
--   is cover. In a phase with `cracks` the standing stone (src/core/menhirs.lua) you hid behind falls down.
-- menhirs = its floor has standing stones.
Entities.floorBosses = {
  [18] = {
    id = "kelpie", name = "Kelpie", sprite = "boss_kelpie", floorCount = 0.5,
    hp = 230, dmg = { 10, 14 }, acc = 3, eva = 0, armor = 1, speed = 100, xp = 140,
    waves = { length = 6, charge = 2, push = 3, dmg = { 18, 24 } },
    lurks = { dive = 1, away = 4 },
    phases = {
      { below = 1.01, moves = { "wave" }, cooldown = 5 },
      { below = 0.6, moves = { "dive", "wave" }, cooldown = 5,
        say = "The Kelpie tosses its head, and the water climbs an inch." },
      { below = 0.3, moves = { "dive", "wave" }, cooldown = 4,
        say = "The Kelpie screams like a gate in a gale." },
    },
    habits = { "Rears, then a wave, three tiles wide", "Hurt, it dives: strike the ripples" },
    desc = "A black horse made mostly of river. It would love you to climb on. Don't climb on.",
    intro = "A Kelpie. Lovely horse. Drowns people. When it rears up, step out of its way. Sideways.",
  },
  [21] = {
    id = "ferryman", name = "Ferryman", sprite = "boss_ferryman", floorCount = 0.5,
    hp = 250, dmg = { 11, 15 }, acc = 3, eva = 0, armor = 1, speed = 100, xp = 160,
    pole = { near = 1, far = 3, charge = 2, back = 1, dmg = { 20, 27 } },
    hooks = { range = 6, reload = 4 },
    minion = "grudgebones", maxMinions = 2, summons = 2, minionHp = 0.5,     -- (two, once, and not in the best of health)
    phases = {
      { below = 1.01, moves = { "swing" }, cooldown = 4 },
      { below = 0.6, moves = { "summon", "swing" }, cooldown = 4,
        say = "The Ferryman holds up two fingers. \"Room for two more. All aboard.\"" },
      { below = 0.3, moves = { "swing" }, cooldown = 3, again = true,
        say = "The Ferryman spits on his hands. \"There and back, then.\"" },
    },
    text = { summon = "The Ferryman knocks on his boat. His passengers get up!" },
    cry = { summon = "ALL ABOARD!" },
    habits = { "Swings wide: get in close to him", "Swings short: step back" },
    desc = "Takes the dead across. Doesn't say across what. Isn't strict about \"dead\".",
    intro = "The Ferryman. When he swings that pole wide, get in close. Yes, I heard myself.",
  },
  [24] = {
    id = "toad_king", name = "Toad King", sprite = "boss_toad", floorCount = 0.5,
    hp = 310, dmg = { 13, 17 }, acc = 3, eva = -1, armor = 2, speed = 100, xp = 180,
    leap = { range = 6, radius = 1, charge = 2, winded = 2, dmg = { 24, 32 } },
    minion = "bog_ooze", maxMinions = 2, summons = 2, minionHp = 0.5,
    phases = {
      { below = 1.01, moves = { "leap" }, cooldown = 4 },
      { below = 0.6, moves = { "summon", "leap" }, cooldown = 4,
        say = "The Toad King's throat swells. Something in the muck answers." },
      { below = 0.3, moves = { "leap" }, cooldown = 3, again = true,
        say = "The Toad King is hopping mad. Twice, now." },
    },
    text = { summon = "The Toad King croaks, and the muck gets up to see what he wants." },
    cry = { summon = "RIBBIT!" },
    habits = { "Leaps at your spot: get two tiles off", "Winded after landing: hit him then" },
    desc = "Crowned himself. Nobody in the pond was tall enough to argue.",
    intro = "The Toad King. Don't stand where he's looking. And whatever you've heard, don't kiss him.",
  },
  [27] = {
    id = "washerwoman", name = "Washerwoman", sprite = "boss_washer", floorCount = 0.5,
    hp = 280, dmg = { 12, 16 }, acc = 4, eva = 1, armor = 1, speed = 100, xp = 200,
    keen = { range = 8, charge = 4, winded = 1, dmg = { 30, 38 } }, menhirs = true,
    minion = "will_o_wisp", maxMinions = 2, summons = 2, minionHp = 0.5,
    phases = {
      { below = 1.01, moves = { "keen" }, cooldown = 5 },
      { below = 0.6, moves = { "summon", "keen" }, cooldown = 5,
        say = "The Washerwoman holds the shirt up to the light. \"That'll never come out.\"" },
      { below = 0.3, moves = { "keen" }, cooldown = 4, cracks = true,
        say = "The Washerwoman wrings the shirt dry. The stones begin to hum." },
    },
    text = { summon = "Two cold lights come up off the water, for the Washerwoman to see by." },
    cry = { summon = "MORE LIGHT!" },
    habits = { "Keens at all she can see: hide", "A wall or standing stone is cover" },
    desc = "Washes the shirts of those about to die. She's never short of work. That one looks familiar.",
    intro = "The Washerwoman. That's your shirt she's scrubbing. When she breathes in, get behind a stone.",
  },
}

Entities.bossById = {}
for _, d in ipairs(Entities.bosses) do Entities.bossById[d.id] = d end
for _, d in pairs(Entities.floorBosses) do Entities.bossById[d.id] = d end
Entities.bossById[Entities.final.id] = Entities.final

-- Which of a boss's phases it is in (index, phase), or nil for one without any.
function Entities.phaseOf(m)
  local list = m.def.phases
  if not list then return nil end
  local n = 1
  for i, ph in ipairs(list) do
    if m.hp / m.maxHp < ph.below then n = i end
  end
  return n, list[n]
end

Entities.BOSS_TUNING = {
  -- the ordinary three when they come round again below the Landlord (floors 30, 33...): bulk enough
  -- to stand beside a troll down there, and trolls to stand beside
  deepHp = 100, deepDmg = 3, guards = 2, guard = "cave_troll",
  hpPerLap = 0.6,       -- extra HP (fraction of base) each time the cycle comes round again
  dmgPerLap = 2,        -- extra damage (min and max) per lap
}

-- One of the ordinary three, met again below the Landlord?
function Entities.deepBoss(def, depth)
  return (depth or 0) > Entities.FINAL_DEPTH and not def.phases
end

-- Which boss guards this floor (nil on ordinary floors), and how many laps of the cycle in.
function Entities.bossFor(depth)
  local every = Entities.BOSS_EVERY
  if depth < every or depth % every ~= 0 then return nil end
  if depth == Entities.FINAL_DEPTH then return Entities.final, 0 end
  if Entities.floorBosses[depth] then return Entities.floorBosses[depth], 0 end
  local n = depth / every                       -- 1, 2, 3, ...
  local list = Entities.bosses
  return list[(n - 1) % #list + 1], math.floor((n - 1) / #list)
end

-- depth: the floor it guards (only matters below the Landlord, to the ordinary three).
function Entities.boss(def, x, y, lap, depth)
  local tune = Entities.BOSS_TUNING
  lap = lap or 0
  local hp = math.floor(def.hp * (1 + tune.hpPerLap * lap) + 0.5)
  local up = tune.dmgPerLap * lap
  if Entities.deepBoss(def, depth) then hp, up = hp + tune.deepHp, up + tune.deepDmg end
  return {
    kind = "monster",
    boss = true,
    def = def,
    name = def.name,
    sprite = def.sprite,
    x = x, y = y,
    hp = hp, maxHp = hp,
    dmg = { def.dmg[1] + up, def.dmg[2] + up },
    waveDmg = def.waves and { def.waves.dmg[1] + up, def.waves.dmg[2] + up } or nil,
    poleDmg = def.pole and { def.pole.dmg[1] + up, def.pole.dmg[2] + up } or nil,
    leapDmg = def.leap and { def.leap.dmg[1] + up, def.leap.dmg[2] + up } or nil,
    keenDmg = def.keen and { def.keen.dmg[1] + up, def.keen.dmg[2] + up } or nil,
    acc = def.acc + lap, eva = def.eva, armor = def.armor + math.floor(lap / 2),
    speed = def.speed,
    xp = def.xp * (1 + lap),
    energy = 0,
    awake = false,
    lost = 0,
    cooldown = 2,           -- a moment's grace before the first special move
    summoned = 0,
  }
end

-- floor: the floor it will stand on, if that isn't `depth` (the dark sends monsters from one floor down).
function Entities.pick(rng, depth, floor)
  local pool = {}
  local theme = Themes.forDepth(floor or depth).id
  for _, d in ipairs(Entities.defs) do
    if depth >= d.minDepth and depth <= d.maxDepth and (not d.needs or d.needs == theme) then pool[#pool + 1] = d end
  end
  if #pool == 0 then
    for _, d in ipairs(Entities.defs) do
      if depth >= d.minDepth and (not d.needs or d.needs == theme) then pool[#pool + 1] = d end
    end
  end
  return rng:weighted(pool)
end

function Entities.monster(def, x, y, depth)
  local tune = Entities.TUNING
  depth = depth or 1
  -- Monsters grow as you go deeper, and those met past their usual depth get tougher still.
  -- (gently below the Landlord: a hero gains about half as much there as a troll would)
  local last = Entities.FINAL_DEPTH
  local below = math.max(0, math.min(depth, last) - def.minDepth)
    + math.max(0, depth - math.max(last, def.minDepth)) * tune.deepGrowth
  local over = math.max(0, depth - def.maxDepth)
  local hp = math.floor(def.hp * (1 + tune.hpGrowth * below) + 0.5) + over * 2
  local dmgUp = math.floor(over / 2) + (tune.dmgEvery > 0 and math.floor(below / tune.dmgEvery) or 0)
  local accUp = tune.accEvery > 0 and math.floor(below / tune.accEvery) or 0
  local r = def.ranged
  return {
    kind = "monster",
    def = def,
    name = def.name,
    sprite = def.sprite,
    x = x, y = y,
    hp = hp, maxHp = hp,
    dmg = { def.dmg[1] + dmgUp, def.dmg[2] + dmgUp },
    shockDmg = def.shocks and { def.shocks.dmg[1] + dmgUp, def.shocks.dmg[2] + dmgUp } or nil,
    sunk = def.lurks and true or nil,
    rangedDmg = r and { r.dmg[1] + dmgUp, r.dmg[2] + dmgUp } or nil,
    reload = 0,
    acc = def.acc + accUp, eva = def.eva, armor = def.armor,
    speed = def.speed,
    xp = def.xp + over,
    energy = 0,
    awake = false,
    lost = 0,
  }
end

function Entities.player()
  return {
    kind = "player",
    name = "you",
    sprite = "player",
    x = 1, y = 1,
    hp = 20, maxHp = 20,
    level = 1, xp = 0, xpNext = 10,
    inventory = {},
    weapon = nil,
    armor = nil,
    buffs = {},
    lowWarned = false,
  }
end

return Entities
