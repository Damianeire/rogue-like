-- Perks: every level up, the hero picks one of three knacks. Small, and most of them stack, so a
-- run's hero ends up shaped by its choices. Pure Lua, no LOVE.
--
-- A perk may carry:
--   stats     hero stat changes, summed into Game:stat like gear and blessings
--   killHeal  HP back on every kill
--   tonic     extra HP from every Healing Potion
--   torch     extra torch turns on every new floor
--   knife     extra damage for thrown knives
--   noPoison  poison can't touch you        (once)
--   noStun    nothing can stun you          (once)
-- `once` perks are offered until taken; the rest up to MAX_STACK times.

local Perks = {}

-- v0.27 measured: a perk every level on top of the old +1 Attack every second level made the
-- clever bot 98% (seeds 1-300); every second level with that kept, 94%. A perk every level in
-- place of the automatic Attack, each taken at most twice: 86%, then re-tuned through the monsters.
Perks.EVERY = 1        -- a perk every N levels (every level when 1; levels 2, 4, 6, ... when 2)
Perks.MAX_STACK = 2    -- how many times one perk can be taken

Perks.defs = {
  { id = "thick_skin", name = "Thick Skin", text = "+5 Max HP", stats = { maxHp = 5 },
    flavour = "Mostly scar tissue. It counts." },
  { id = "heavy_hands", name = "Heavy Hands", text = "+1 Attack", stats = { attack = 1 },
    flavour = "Thirty years of hauling a double bass up stairs." },
  { id = "keen_eye", name = "Keen Eye", text = "+4% Crit", stats = { crit = 4 },
    flavour = "You've started noticing the soft bits." },
  { id = "light_feet", name = "Light Feet", text = "+1 Evasion", stats = { evasion = 1 },
    flavour = "Years of dodging tavern furniture." },
  { id = "steady_hand", name = "Steady Hand", text = "+1 Accuracy", stats = { accuracy = 1 },
    flavour = "Like finding the note in the dark." },
  { id = "calluses", name = "Calluses", text = "+1 Defence", stats = { defence = 1 },
    flavour = "Bass strings prepared you for this." },
  { id = "second_wind", name = "Second Wind", text = "Every kill heals you 1", killHeal = 1,
    flavour = "Victory is very restorative. So is gloating." },
  { id = "strong_stomach", name = "Strong Stomach", text = "Healing Potions heal 4 more", tonic = 4,
    flavour = "You've learned to drink it without gagging." },
  { id = "long_wick", name = "Long Wick", text = "Your torch lasts 40 turns longer", torch = 40,
    flavour = "Trimmed properly at last." },
  { id = "knife_hand", name = "Knife Hand", text = "Thrown knives hit 2 harder", knife = 2,
    flavour = "It's all in the wrist. And the knife." },
  { id = "iron_gut", name = "Iron Gut", text = "Poison can't touch you", noPoison = true, once = true,
    flavour = "Years of tavern stew built a tolerance." },
  { id = "hard_head", name = "Hard Head", text = "Nothing can stun you", noStun = true, once = true,
    flavour = "Several low doorways have seen to that." },
}

Perks.byId = {}
for _, d in ipairs(Perks.defs) do Perks.byId[d.id] = d end

-- How many times each perk has been taken: id -> count.
function Perks.counts(taken)
  local out = {}
  for _, id in ipairs(taken or {}) do out[id] = (out[id] or 0) + 1 end
  return out
end

-- Three different perks to choose from (a `once` perk already taken isn't offered again, nor one
-- taken MAX_STACK times).
function Perks.offer(rng, taken)
  local pool = {}
  local counts = Perks.counts(taken)
  for _, d in ipairs(Perks.defs) do
    local n = counts[d.id] or 0
    if not (d.once and n > 0) and n < Perks.MAX_STACK then pool[#pool + 1] = d.id end
  end
  rng:shuffle(pool)
  local out = {}
  for i = 1, math.min(3, #pool) do out[i] = pool[i] end
  return out
end

-- Sum of a numeric modifier (or whether any perk taken sets a flag).
function Perks.total(taken, key)
  local sum, flag = 0, false
  for _, id in ipairs(taken or {}) do
    local v = Perks.byId[id] and Perks.byId[id][key]
    if type(v) == "number" then sum = sum + v elseif v == true then flag = true end
  end
  if flag then return true end
  return sum
end

-- Sum of one hero stat over the perks taken.
function Perks.stat(taken, name)
  local sum = 0
  for _, id in ipairs(taken or {}) do
    local d = Perks.byId[id]
    local s = d and d.stats
    if s and s[name] then sum = sum + s[name] end
  end
  return sum
end

return Perks
