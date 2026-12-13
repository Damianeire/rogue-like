-- Monster definitions and entity factories.
-- All monsters are original to Dungeon Primetime.

local Entities = {}

-- dmg = {min, max}; speed 100 = one action per player turn
-- erratic = chance per action to stumble randomly instead of chasing
Entities.defs = {
  {
    id = "ratings_rat", name = "Ratings Rat", sprite = "rat",
    hp = 5, dmg = { 1, 3 }, acc = 0, eva = 0, armor = 0, speed = 100, xp = 2,
    minDepth = 1, maxDepth = 4, weight = 10,
    desc = "Gnaws on anything below a 2.0 share.",
  },
  {
    id = "boom_bat", name = "Boom-Mic Bat", sprite = "bat",
    hp = 4, dmg = { 1, 2 }, acc = 1, eva = 2, armor = 0, speed = 200, xp = 3, erratic = 0.45,
    minDepth = 1, maxDepth = 6, weight = 7,
    desc = "Swoops in for the close-up. Mostly hits the ceiling.",
  },
  {
    id = "feral_intern", name = "Feral Intern", sprite = "intern",
    hp = 9, dmg = { 2, 4 }, acc = 0, eva = 0, armor = 0, speed = 100, xp = 4,
    minDepth = 2, maxDepth = 7, weight = 9,
    desc = "Unpaid, unslept, and holding a scalding latte.",
  },
  {
    id = "hype_slime", name = "Hype Slime", sprite = "slime",
    hp = 15, dmg = { 1, 4 }, acc = -1, eva = -2, armor = 1, speed = 50, xp = 5,
    minDepth = 2, maxDepth = 8, weight = 6,
    desc = "Sticky, loud and much bigger than it needs to be.",
  },
  {
    id = "stagehand_imp", name = "Stagehand Imp", sprite = "imp",
    hp = 10, dmg = { 2, 5 }, acc = 1, eva = 3, armor = 0, speed = 100, xp = 6,
    minDepth = 3, maxDepth = 10, weight = 7,
    desc = "Dressed in black so the cameras ignore it. You can't.",
  },
  {
    id = "lint_golem", name = "Lint Golem", sprite = "golem",
    hp = 24, dmg = { 3, 6 }, acc = 0, eva = -3, armor = 2, speed = 50, xp = 9,
    minDepth = 4, maxDepth = 12, weight = 5,
    desc = "Assembled from every pocket in the studio audience.",
  },
  {
    id = "spotlight_wisp", name = "Spotlight Wisp", sprite = "wisp",
    hp = 12, dmg = { 3, 6 }, acc = 2, eva = 2, armor = 0, speed = 150, xp = 10, erratic = 0.15,
    minDepth = 5, maxDepth = 15, weight = 5,
    desc = "Wherever it goes, attention follows. Burns a bit.",
  },
  {
    id = "bouncer_troll", name = "Bouncer Troll", sprite = "troll",
    hp = 30, dmg = { 4, 8 }, acc = 1, eva = -1, armor = 2, speed = 100, xp = 14,
    minDepth = 6, maxDepth = 99, weight = 5,
    desc = "Your name is not on the list.",
  },
}

-- Difficulty knobs (monster side only: healing, tonics and the floor timer are not touched).
-- Tuned against the benchmark bots in tests/sim.lua; see CLAUDE.md for the targets.
Entities.TUNING = {
  hpGrowth = 0.06,      -- extra max HP per floor below the monster's first floor (fraction of base)
  dmgEvery = 5,         -- +1 damage (min and max) every N floors below its first floor (0 = off)
  accEvery = 0,         -- +1 accuracy every N floors below its first floor (0 = off)
  countBase = 4,        -- monsters per floor = countBase + floor(depth * countPerFloor) + 0..2
  countPerFloor = 1.5,
  countCap = 18,
  packFrom = 3,         -- first floor where monsters can come in packs
  packChance = 0.5,     -- chance a placed monster brings 1-2 friends of the same kind
  alertRadius = 8,      -- a monster that spots you wakes sleeping monsters this close to it
  alertFrom = 2,        -- first floor where that happens (floor 1 stays gentle)
}

Entities.byId = {}
for _, d in ipairs(Entities.defs) do Entities.byId[d.id] = d end

function Entities.pick(rng, depth)
  local pool = {}
  for _, d in ipairs(Entities.defs) do
    if depth >= d.minDepth and depth <= d.maxDepth then pool[#pool + 1] = d end
  end
  if #pool == 0 then
    for _, d in ipairs(Entities.defs) do
      if depth >= d.minDepth then pool[#pool + 1] = d end
    end
  end
  return rng:weighted(pool)
end

function Entities.monster(def, x, y, depth)
  local tune = Entities.TUNING
  depth = depth or 1
  -- Monsters grow as you go deeper, and those met past their usual depth get tougher still.
  local below = math.max(0, depth - def.minDepth)
  local over = math.max(0, depth - def.maxDepth)
  local hp = math.floor(def.hp * (1 + tune.hpGrowth * below) + 0.5) + over * 2
  local dmgUp = math.floor(over / 2) + (tune.dmgEvery > 0 and math.floor(below / tune.dmgEvery) or 0)
  local accUp = tune.accEvery > 0 and math.floor(below / tune.accEvery) or 0
  return {
    kind = "monster",
    def = def,
    name = def.name,
    sprite = def.sprite,
    x = x, y = y,
    hp = hp, maxHp = hp,
    dmg = { def.dmg[1] + dmgUp, def.dmg[2] + dmgUp },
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
    acc = 0, eva = 0,
    inventory = {},
    weapon = nil,
    armor = nil,
    buffs = {},
    lowWarned = false,
  }
end

return Entities
