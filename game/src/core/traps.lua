-- Traps: hidden spike plates, alarm runes and trapdoors. Pure Lua, no LOVE.
--
-- Each floor from FROM down hides a few. A trap is a plain table { x, y, id, found } in game.traps.
-- Hidden traps aren't drawn; stepping on one springs it (Game:springTrap in game.lua). Standing
-- next to one gives a SPOT_CHANCE each turn of noticing it, and a trap you know about is harmless:
-- you step round it. A trapdoor you've found is a way down (A on it), as long as it isn't a boss floor.
-- Monsters know their own home and never set them off.

local RNG = require("src.core.rng")

local Traps = {}

Traps.FROM = 2            -- first floor with traps
Traps.SPOT_CHANCE = 0.35  -- each turn, for each hidden trap next to the hero (8 neighbours)

Traps.defs = {
  spikes = {
    name = "Spike Plate", sprite = "trap_spikes", weight = 5,
    desc = "A loose flagstone with opinions. Now you know it's there, you'll step round it.",
  },
  alarm = {
    name = "Alarm Rune", sprite = "trap_rune", weight = 3, once = true,
    desc = "Rings a bell for every monster on the floor. Now you know it's there, you'll step round it.",
  },
  trapdoor = {
    name = "Trapdoor", sprite = "trapdoor", weight = 2, max = 1, noBoss = true,
    desc = "A shortcut down, of sorts. Stand on it and press A to jump.",
  },
}
Traps.ORDER = { "spikes", "alarm", "trapdoor" }

-- How many traps hide on a floor.
function Traps.count(depth)
  if depth < Traps.FROM then return 0 end
  return math.min(5, 1 + math.floor(depth / 3))
end

-- Spike damage on this floor.
function Traps.spikeDamage(rng, depth)
  return rng:int(2, 4) + math.floor(depth / 2)
end

-- Their own dice per floor (like the throwables), so traps never disturb the rest of the game's.
function Traps.rng(seed, depth)
  return RNG.stream("traps", seed or 1, depth)
end

-- The floor's traps: a list of { x, y, id }. spots is a list of { x, y } floor tiles to choose
-- from (already shuffled by the caller), free(x, y) says whether a tile is still free, and boss is
-- true on a boss floor (no trapdoors there: the boss has to be faced). times: a multiplier on how many.
function Traps.place(seed, depth, spots, free, boss, times)
  local out = {}
  local n = Traps.count(depth) * (times or 1)
  if n == 0 or #spots == 0 then return out end
  local r = Traps.rng(seed, depth)
  local made = {}
  local start = r:int(1, #spots)
  local k = 0
  for _ = 1, n do
    -- pick a kind (the trapdoor is limited to one, and none on boss floors)
    local pool = {}
    for _, id in ipairs(Traps.ORDER) do
      local d = Traps.defs[id]
      if not (d.noBoss and boss) and not (d.max and (made[id] or 0) >= d.max) then
        pool[#pool + 1] = { id = id, weight = d.weight }
      end
    end
    local id = r:weighted(pool).id
    -- and a free tile (walking the shuffled list from a random start)
    while k < #spots do
      local pos = spots[(start + k - 1) % #spots + 1]
      k = k + 1
      if free(pos[1], pos[2]) then
        out[#out + 1] = { x = pos[1], y = pos[2], id = id }
        made[id] = (made[id] or 0) + 1
        break
      end
    end
  end
  return out
end

return Traps
