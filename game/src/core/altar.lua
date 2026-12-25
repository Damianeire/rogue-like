-- The Thirsty Stone: on some floors from floor 3 (never a boss floor, never beside a vault or an
-- armoury) a candlelit room has a carved stone face in the middle of it that drinks blood. Walk
-- into it and you may pay HP for a roll of the dice: usually a gift, sometimes nothing, now and
-- then company. Up to DRINKS times a floor, dearer each time. The odds are shown before you pay.
-- Pure Lua, no LOVE.
--
-- The state is game.altar: { x, y (the stone), room (x, y, w, h), drinks (so far), seen,
-- last ({ id, text, item, bad } once it has drunk) }; game.altarOpen while its panel is up. The rules
-- are in game.lua. It rolls its own dice (as vaults and armouries do), so everything else on the
-- floor is where it would be without one.

local RNG = require("src.core.rng")
local Items = require("src.core.items")

local A = {}

A.NAME = "The Thirsty Stone"
A.FROM = 3               -- first floor that can have one
A.CHANCE = 0.65          -- of a floor trying for one (a room has to suit, too)
A.DRINKS = 3
A.PRICE = { 0.25, 0.35, 0.5 }  -- share of Max HP for each drink
A.MAX_HP = 4             -- what the "vigour" gift adds
A.SLOTS = { "weapon", "armor", "helmet", "shield", "ring", "amulet" }

-- What it might do, best first. `text` is what the panel says beside the odds.
A.OUTCOMES = {
  { id = "gear", weight = 27, text = "Coughs up a fine piece of gear", sprite = "chest_wood" },
  { id = "temper", weight = 20, text = "Improves something you're wearing", sprite = "sword" },
  { id = "vigour", weight = 18, text = ("+%d Max HP, for good"):format(A.MAX_HP), sprite = "amulet_red" },
  { id = "nothing", weight = 17, text = "Nothing at all", sprite = "altar_full", bad = true },
  { id = "company", weight = 18, text = "Wakes something nasty", sprite = "goblin", bad = true },
}

function A.rng(seed, depth)
  return RNG.stream("altar", seed or 1, depth)
end

-- The dice for one drink: the same drink on the same floor of the same run always rolls the same.
function A.drinkRng(seed, depth, drink)
  return RNG.stream("altar drink", seed or 1, depth, drink)
end

-- HP the next drink costs, or nil if it has had its fill.
function A.price(altar, maxHp)
  local share = altar.drinks < A.DRINKS and A.PRICE[altar.drinks + 1]
  return share and math.max(1, math.floor(maxHp * share + 0.5)) or nil
end

-- Worn slots with room for improvement.
function A.temperable(player)
  local out = {}
  for _, slot in ipairs(A.SLOTS) do
    local it = player[slot]
    if it and (it.quality or 0) < 2 then out[#out + 1] = slot end
  end
  return out
end

-- The outcomes that can happen to this hero, as { def, pct } rows whose pcts add up to 100.
function A.odds(player)
  local canTemper = #A.temperable(player) > 0
  local rows, total = {}, 0
  for _, d in ipairs(A.OUTCOMES) do
    if d.id ~= "temper" or canTemper then
      rows[#rows + 1] = { def = d, pct = d.weight }
      total = total + d.weight
    end
  end
  local sum = 0
  for i = 2, #rows do
    rows[i].pct = math.floor(100 * rows[i].pct / total + 0.5)
    sum = sum + rows[i].pct
  end
  rows[1].pct = 100 - sum
  return rows
end

-- Which outcome a drink rolls, honouring exactly the odds shown.
function A.roll(r, player)
  local rows = A.odds(player)
  local n = r:int(1, 100)
  for _, row in ipairs(rows) do
    n = n - row.pct
    if n <= 0 then return row.def.id end
  end
  return rows[#rows].def.id
end

-- A Fine or better piece of gear, from a couple of floors further down.
function A.gear(r, depth)
  local it
  for _ = 1, 60 do
    it = Items.random(r, depth + 2, "equipment")
    if (it.quality or 0) >= 1 then return it end
  end
  return Items.create(it.id, 1)
end

-- Puts a stone on the floor if it rolls one and a room suits: 5 x 5 at least, without the start or
-- the stairs, and clear floor all round the middle (so nobody's way is ever blocked).
-- free(x, y) says whether a tile is clear floor.
function A.place(seed, depth, rooms, start, stairs, free)
  if depth < A.FROM then return nil end
  local r = A.rng(seed, depth)
  if not r:chance(A.CHANCE) then return nil end
  local function inside(room, p)
    return p.x >= room.x and p.x < room.x + room.w and p.y >= room.y and p.y < room.y + room.h
  end
  local pool = {}
  for _, room in ipairs(rooms or {}) do
    if room.w >= 5 and room.h >= 5 and not inside(room, start) and not inside(room, stairs) then
      local cx, cy = room.x + math.floor(room.w / 2), room.y + math.floor(room.h / 2)
      local clear = true
      for dy = -1, 1 do
        for dx = -1, 1 do
          if not free(cx + dx, cy + dy) then clear = false end
        end
      end
      if clear then pool[#pool + 1] = { room = room, x = cx, y = cy } end
    end
  end
  if #pool == 0 then return nil end
  local spot = pool[r:int(1, #pool)]
  local room = spot.room
  return { x = spot.x, y = spot.y, room = { x = room.x, y = room.y, w = room.w, h = room.h },
    drinks = 0, seen = false }
end

return A
