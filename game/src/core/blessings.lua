-- Shrine blessings: on reaching floors 2, 4, 6 and 8 the hero finds a wayside shrine and may take
-- one of three blessings. Each is a boon with a catch. The gods are this game's own inventions.
--
-- Numbers are modifiers summed over every blessing taken (Game:bless(key)):
--   dmg, armor, acc, eva (monsters miss you more), maxHp, crit (extra chance), killHeal,
--   items / monsters (extra per floor), monsterHp (fraction), monsterAcc, hurt (extra damage
--   taken per hit), renown (fraction of renown gains)
-- Flags: noAlert (monsters never shout for backup), awake (monsters start awake)
-- Catches never touch healing potions, natural healing or the torch (see CLAUDE.md).

local Blessings = {}

Blessings.FLOORS = { [2] = true, [4] = true, [6] = true, [8] = true }

Blessings.defs = {
  {
    id = "ember", god = "the Ember Widow", name = "Ember's Kiss",
    boon = "2 extra damage on every blow", catch = "Monsters have a fifth more health",
    dmg = 2, monsterHp = 0.2,
  },
  {
    id = "anvil", god = "the Anvil Saint", name = "Anvil Skin",
    boon = "2 extra armour", catch = "You miss a little more often",
    armor = 2, acc = -2,
  },
  {
    id = "hound", god = "the Laughing Hound", name = "Hound's Grin",
    boon = "Critical hits three times as often", catch = "One extra monster on every floor",
    crit = 0.16, monsters = 1,
  },
  {
    id = "miser", god = "the Old Miser", name = "Miser's Purse",
    boon = "Three extra items on every floor", catch = "Two extra monsters on every floor",
    items = 3, monsters = 2,
  },
  {
    id = "pilgrim", god = "the Grey Pilgrim", name = "Pilgrim's Stamina",
    boon = "15 extra maximum health", catch = "Monsters have a tenth more health",
    maxHp = 15, monsterHp = 0.1,
  },
  {
    id = "bell", god = "the Drowned Bell", name = "Bell's Hush",
    boon = "Monsters never shout for backup", catch = "Pell only writes you half the renown",
    noAlert = true, renown = -0.5,
  },
  {
    id = "hungry", god = "the Hungry Saint", name = "Saint's Appetite",
    boon = "Every kill heals you 2", catch = "Monsters wake at the slightest sound",
    killHeal = 2, awake = true,
  },
  {
    id = "moth", god = "the Moth Queen", name = "Moth Wings",
    boon = "Monsters miss you more often", catch = "Monsters have a sixth more health",
    eva = 2, monsterHp = 0.15,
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

return Blessings
