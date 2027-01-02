-- Shrine blessings: on arriving at certain floors (Blessings.FLOORS) the hero finds a wayside
-- shrine and may take one of three blessings, or walk on by. Each is a boon with a catch.
-- The gods are this game's own inventions.
--
-- A blessing may carry:
--   stats     hero stat changes, summed into Game:stat like gear (attack, defence, accuracy,
--             evasion, crit, maxHp; negative numbers are catches)
--   killHeal  HP back on every kill
--   items     extra finds on every floor
--   monsters  extra monsters on every floor
--   monsterHp fraction more health for every monster made from now on (and those on the floor)
--   renown    fraction added to every renown gain (negative for a catch)
--   noAlert   monsters never shout for backup
--   awake     monsters start awake
--   thorns    damage done back to anything that lands a melee blow on you
--   firstBlow extra damage on your own melee blows against a foe that hasn't been hurt yet
--   findDepth what lies about on a floor is rolled as if it were this many floors deeper
-- Catches never touch tonics, natural healing or the torch (see CLAUDE.md).
--
-- What things are worth to the clever bot (v0.44, one shrine on floor 2, big doses over seeds 1-400,
-- as the change in log-odds of reaching floor 10; 0.2 is about 3 points at 81%): +1 Evasion 0.36,
-- -1 Evasion -0.25, +1 Accuracy 0.32, -1 Accuracy -0.44, +1 Defence 0.18, +10% Crit 0.42,
-- +10 Max HP 0.08, one more find a floor 0.15, one more monster a floor -0.13.
-- The three from v0.50, measured the same way (share reaching floor 10, give or take 2; no shrine 67.5%):
-- heron 75.2, bramble 74.2 (78.5 at 10% more health), magpie 70.8, and ember, for comparison, 69.0.

local Blessings = {}

Blessings.FLOORS = { [2] = true, [4] = true, [6] = true, [8] = true }

Blessings.defs = {
  {
    id = "anvil", god = "the Anvil Saint", name = "Anvil Skin",
    boon = "+2 Defence, +10 Max HP", catch = "-1 Evasion",
    stats = { defence = 2, maxHp = 10, evasion = -1 },
  },
  {
    id = "ember", god = "the Ember Widow", name = "Ember's Kiss",
    boon = "+1 Attack", catch = "Monsters have 5% more health",
    stats = { attack = 1 }, monsterHp = 0.05,
  },
  {
    id = "hound", god = "the Laughing Hound", name = "Hound's Grin",
    boon = "+8% Crit", catch = "One extra monster on every floor",
    stats = { crit = 8 }, monsters = 1,
  },
  {
    id = "hungry", god = "the Hungry Saint", name = "Saint's Appetite",
    boon = "Every kill heals 1, +10 Max HP", catch = "Every monster starts awake",
    stats = { maxHp = 10 }, killHeal = 1, awake = true,
  },
  {
    id = "miser", god = "the Old Miser", name = "Miser's Purse",
    boon = "Three extra finds on every floor", catch = "Two extra monsters on every floor",
    items = 3, monsters = 2,
  },
  {
    id = "pilgrim", god = "the Grey Pilgrim", name = "Pilgrim's Stamina",
    boon = "+20 Max HP, +1 Accuracy", catch = "-1 Evasion",
    stats = { maxHp = 20, accuracy = 1, evasion = -1 },
  },
  {
    id = "moth", god = "the Moth Queen", name = "Moth Wings",
    boon = "+1 Evasion", catch = "One extra monster on every floor",
    stats = { evasion = 1 }, monsters = 1,
  },
  {
    id = "bell", god = "the Drowned Bell", name = "Bell's Hush",
    boon = "+1 Accuracy, no shouts for backup", catch = "You earn a quarter less renown",
    stats = { accuracy = 1 }, noAlert = true, renown = -0.25,
  },
  {
    id = "bramble", god = "the Bramble Mother", name = "Bramble Hide",
    boon = "Whoever hits you takes 2 back", catch = "Monsters have 15% more health",
    thorns = 2, monsterHp = 0.15,      -- (3, for one extra monster a floor: 90% reached floor 10)
  },
  {
    id = "heron", god = "the Patient Heron", name = "Heron's Strike",
    boon = "+5 damage to a foe not yet hurt", catch = "-1 Defence",
    firstBlow = 5, stats = { defence = -1 },
  },
  {
    id = "magpie", god = "the Magpie Duchess", name = "Magpie's Eye",
    boon = "Finds as good as 3 floors deeper", catch = "One extra monster on every floor",
    findDepth = 3, monsters = 1,
  },
}

Blessings.byId = {}
for _, d in ipairs(Blessings.defs) do Blessings.byId[d.id] = d end

-- Three different blessings the hero hasn't taken yet, chosen with the game's RNG.
function Blessings.offer(rng, taken)
  local have = {}
  for _, id in ipairs(taken or {}) do have[id] = true end
  local pool = {}
  for _, d in ipairs(Blessings.defs) do
    if not have[d.id] then pool[#pool + 1] = d.id end
  end
  rng:shuffle(pool)
  local out = {}
  for i = 1, math.min(3, #pool) do out[i] = pool[i] end
  return out
end

-- Sum of a numeric modifier (or whether any blessing sets a flag) over the taken blessings.
function Blessings.total(taken, key)
  local sum, flag = 0, false
  for _, id in ipairs(taken or {}) do
    local v = Blessings.byId[id] and Blessings.byId[id][key]
    if type(v) == "number" then sum = sum + v elseif v == true then flag = true end
  end
  if flag then return true end
  return sum
end

-- Sum of one hero stat over the taken blessings.
function Blessings.stat(taken, name)
  local sum = 0
  for _, id in ipairs(taken or {}) do
    local d = Blessings.byId[id]
    local s = d and d.stats
    if s and s[name] then sum = sum + s[name] end
  end
  return sum
end

return Blessings
