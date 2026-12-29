-- Mother Gannet, the wandering merchant: turns up on some floors from floor 2 (never a boss floor)
-- and trades on your name: she takes renown for her wares. Pure Lua.
--
-- She has her own random stream per floor, seeded from the run's seed and the depth, so whether
-- she turns up, where she stands and what she sells never disturb the rest of the game's dice.

local RNG = require("src.core.rng")
local Items = require("src.core.items")

local M = {}

M.NAME = "Mother Gannet"
M.CHANCE = 0.35        -- of turning up on a floor
M.FROM = 2             -- first floor she can turn up on

-- Prices in renown, before the depth markup. Gear by quality: Rusty, plain, Fine, Masterwork.
M.PRICE = { potion = 2500, consumable = 2000, gear = 4000 }
M.QUALITY_MULT = { [-1] = 0.75, [0] = 1, [1] = 1.5, [2] = 2 }
M.DEPTH_MARKUP = 0.05  -- +5% a floor

function M.rng(seed, depth)
  return RNG.stream("merchant", seed or 1, depth)
end

-- What she charges for `item` on floor `depth`, rounded to a tidy 50.
function M.price(item, depth)
  local d = item.def
  local base
  if d.slot then base = M.PRICE.gear * (M.QUALITY_MULT[item.quality or 0] or 1)
  elseif d.effect == "heal" then base = M.PRICE.potion
  else base = M.PRICE.consumable end
  local p = base * (1 + M.DEPTH_MARKUP * (depth - 1))
  return math.floor(p / 50 + 0.5) * 50
end

-- Her wares for a floor: two pieces of gear (a cut above what the floor itself offers),
-- a Healing Potion, and one other consumable. Each entry: { item = ..., price = n }.
function M.stock(r, depth)
  local items = {
    Items.random(r, depth + 2, "equipment"),
    Items.random(r, depth + 1, "equipment"),
    Items.create("potion"),
  }
  local other
  for _ = 1, 10 do
    other = Items.random(r, depth, "consumable")
    if other.def.effect ~= "heal" and other.def.effect ~= "box" then break end
  end
  items[#items + 1] = other
  local out = {}
  for i, it in ipairs(items) do out[i] = { item = it, price = M.price(it, depth) } end
  return out
end

-- Whether she turns up, and where: a spot in a room with neither the start nor the stairs, not on
-- an item, a monster or the room's edge. Returns the merchant table or nil.
-- free(x, y) says whether a tile is clear.
-- (chance: of her turning up, if not the usual)
function M.place(seed, depth, rooms, start, stairs, free, chance)
  if depth < M.FROM then return nil end
  local r = M.rng(seed, depth)
  if not r:chance(chance or M.CHANCE) then return nil end
  local function inside(room, p) return p.x >= room.x and p.x < room.x + room.w and p.y >= room.y and p.y < room.y + room.h end
  local candidates = {}
  for _, room in ipairs(rooms or {}) do
    if not inside(room, start) and not inside(room, stairs) and room.w >= 3 and room.h >= 3 then
      candidates[#candidates + 1] = room
    end
  end
  if #candidates == 0 then return nil end
  r:shuffle(candidates)
  for _, room in ipairs(candidates) do
    local spots = {}
    for y = room.y + 1, room.y + room.h - 2 do
      for x = room.x + 1, room.x + room.w - 2 do
        if free(x, y) then spots[#spots + 1] = { x, y } end
      end
    end
    if #spots > 0 then
      local s = spots[r:int(1, #spots)]
      return { x = s[1], y = s[2], name = M.NAME, sprite = "merchant", stock = M.stock(r, depth),
        seen = false, visits = 0 }
    end
  end
  return nil
end

return M
