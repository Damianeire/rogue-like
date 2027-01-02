-- The standing stones round the Washerwoman's ford (floor 27): single pillars out on the floor of the
-- bigger rooms. Pure Lua, its own dice. Each is a wall tile, so it stops feet, knives, sight and her keening
-- alike (Game:bossKeen), and the walking and seeing code needs to know nothing about it.
--
-- game.menhirs: a list of { x, y, broken = true once her voice has brought it down }.
-- None of them can cut a room in two: every tile round one is kept clear.

local RNG = require("src.core.rng")

local Menhirs = {}

Menhirs.MAX = 4            -- to a room
Menhirs.PER = 11           -- floor tiles of room to each
Menhirs.SPRITE = "menhir"
Menhirs.NAME = "Standing Stone"
Menhirs.DESC = "Taller than you, and it has heard worse. Keep it between you and her when she keens."

-- rooms: the floor's rooms. free(x, y): a tile a stone may stand on. open(x, y): a tile that can be walked on.
function Menhirs.place(seed, depth, rooms, free, open)
  local rng = RNG.stream("menhirs", seed, depth)
  local out = {}
  -- everything round x, y can be walked on, and no other stone within two tiles
  local function clearRound(x, y)
    if not free(x, y) then return false end
    for dy = -1, 1 do
      for dx = -1, 1 do if not open(x + dx, y + dy) then return false end end
    end
    for _, s in ipairs(out) do
      if math.max(math.abs(s.x - x), math.abs(s.y - y)) < 2 then return false end
    end
    return true
  end
  for _, room in ipairs(rooms) do
    local spots = {}
    for y = room.y + 1, room.y + room.h - 2 do
      for x = room.x + 1, room.x + room.w - 2 do spots[#spots + 1] = { x, y } end
    end
    rng:shuffle(spots)
    local left = math.min(Menhirs.MAX, math.max(1, math.floor(room.w * room.h / Menhirs.PER)))
    for _, s in ipairs(spots) do
      if left == 0 then break end
      if clearRound(s[1], s[2]) then
        out[#out + 1] = { x = s[1], y = s[2] }
        left = left - 1
      end
    end
  end
  return out
end

-- The ring round a tile, in order, and the place in it of a step (sx, sy).
local RING = { { 1, 0 }, { 1, 1 }, { 0, 1 }, { -1, 1 }, { -1, 0 }, { -1, -1 }, { 0, -1 }, { 1, -1 } }

-- The lee of a stone as seen from (fx, fy): calls mark(x, y) for the three tiles on its far side. (True lines
-- of sight leave a thinner shadow than anybody would expect standing behind something that size.)
function Menhirs.lee(s, fx, fy, mark)
  if s.x == fx and s.y == fy then return end
  local k = math.floor(math.atan2(s.y - fy, s.x - fx) / (math.pi / 4) + 0.5) % 8
  for o = -1, 1 do
    local d = RING[(k + o) % 8 + 1]
    mark(s.x + d[1], s.y + d[2])
  end
end

return Menhirs
