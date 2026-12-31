-- The furniture in the Landlord's taproom (floor 15's stairs room): tables, some with a stool drawn up.
-- Pure Lua, its own dice. A piece of furniture blocks the way (Map:block) but not the view, so knives and
-- shouts go over it. The Landlord's charge doesn't go round: he comes through it, which stops him
-- there, breaks it, and costs him Taproom.DAZE of his own turns (Game:bossCharge / smashFurniture).
--
-- game.furniture: a list of { x, y, id = "table"|"stool", broken = true once he's been through it }.
-- No set of furniture can cut the room in two: every tile round it is kept clear.

local RNG = require("src.core.rng")

local Taproom = {}

Taproom.MAX_SETS = 4       -- tables
Taproom.PER_SET = 9        -- floor tiles of taproom to each
Taproom.STOOL = 0.6        -- chance a table has a stool, if there's room
Taproom.DAZE = 2           -- turns he loses among the splinters

Taproom.defs = {
  table = { name = "Tavern Table", sprite = "bar_table",
    desc = "Solid oak, and in the way. If he charges you across it, he'll come through it, and be the worse for it." },
  stool = { name = "Bar Stool", sprite = "bar_stool",
    desc = "In the way, like the table, only less so. He won't stop for it either. It'll stop him." },
}

local SIDES = { { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } }

-- room: the taproom. free(x, y): a tile furniture may stand on. open(x, y): a tile that can be walked on.
-- Returns the list (empty if the room is too small or too full).
function Taproom.place(seed, depth, room, free, open)
  local rng = RNG.stream("taproom", seed, depth)
  local out = {}
  local function taken(x, y)
    for _, f in ipairs(out) do if f.x == x and f.y == y then return true end end
    return false
  end
  -- everything round x, y can be walked on, bar the tile at (ox, oy): the other half of the set
  local function clearRound(x, y, ox, oy)
    if not free(x, y) then return false end
    for dy = -1, 1 do
      for dx = -1, 1 do
        local nx, ny = x + dx, y + dy
        if not (nx == ox and ny == oy) and (not open(nx, ny) or taken(nx, ny)) then return false end
      end
    end
    return true
  end
  local spots = {}
  for y = room.y + 1, room.y + room.h - 2 do
    for x = room.x + 1, room.x + room.w - 2 do spots[#spots + 1] = { x, y } end
  end
  rng:shuffle(spots)
  local left = math.min(Taproom.MAX_SETS, math.max(1, math.floor(room.w * room.h / Taproom.PER_SET)))
  for _, s in ipairs(spots) do
    if left == 0 then break end
    local x, y = s[1], s[2]
    if clearRound(x, y) then
      left = left - 1
      local stool
      if rng:chance(Taproom.STOOL) then
        local d = rng:pick(SIDES)
        if clearRound(x + d[1], y + d[2], x, y) then stool = { x = x + d[1], y = y + d[2], id = "stool" } end
      end
      out[#out + 1] = { x = x, y = y, id = "table" }
      out[#out + 1] = stool
    end
  end
  return out
end

return Taproom
