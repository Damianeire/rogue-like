-- Throwing knives and oil flasks: lines of flight, what can be aimed at, and where throwables
-- turn up. Pure Lua. The throw itself (to-hit, damage, messages) is Game:throw in game.lua.
--
-- A throw flies along a straight line from the hero to the chosen monster and stops at the first
-- monster in the way. Walls, closed doors and Mother Gannet stop it too, so a target is only
-- offered when nothing solid stands between: what the aim screen shows is what happens.

local RNG = require("src.core.rng")
local Items = require("src.core.items")
local Map = require("src.core.map")
local Drift = require("src.core.drift")

local T = Map.T

local Throwing = {}

Throwing.FLOOR_CHANCE = 0.55   -- of a stack of throwables lying somewhere on a floor
Throwing.FLASK_FROM = 3        -- first floor an oil flask can turn up on
Throwing.FLASK_CHANCE = 0.4    -- of the floor's stack being flasks rather than knives (from FLASK_FROM)
Throwing.START_KIT = { id = "throwing_knife", count = 2 }

-- Their own dice per floor, seeded from the run's seed and the depth (like Mother Gannet), so
-- where throwables lie never disturbs the rest of the game's dice.
function Throwing.rng(seed, depth)
  return RNG.stream("throwing", seed or 1, depth)
end

-- The tiles a throw from (x0, y0) toward (x1, y1) passes over, start excluded, target included
-- (Bresenham). Fills `out` (or a new table) as a flat list x1, y1, x2, y2, ... and returns it
-- with the number of tiles.
function Throwing.line(x0, y0, x1, y1, out)
  out = out or {}
  local n = 0
  local dx, dy = math.abs(x1 - x0), -math.abs(y1 - y0)
  local sx, sy = x0 < x1 and 1 or -1, y0 < y1 and 1 or -1
  local err = dx + dy
  local x, y = x0, y0
  while not (x == x1 and y == y1) do
    local e2 = 2 * err
    if e2 >= dy then err = err + dy; x = x + sx end
    if e2 <= dx then err = err + dx; y = y + sy end
    n = n + 1
    out[2 * n - 1], out[2 * n] = x, y
  end
  for i = 2 * n + 1, #out do out[i] = nil end
  return out, n
end

-- Tiles from the hero to (x1, y1), counted the way the throw range is: the longer axis.
function Throwing.distance(x0, y0, x1, y1)
  return math.max(math.abs(x1 - x0), math.abs(y1 - y0))
end

local function solid(game, x, y)
  local t = game.map:get(x, y)
  if t == T.WALL or t == T.DOOR or t == T.LOCKED then return true end
  local mc = game.merchant
  return mc ~= nil and mc.x == x and mc.y == y
end

-- Where a throw at (tx, ty) ends: the first monster on the line, or nil if a wall gets there
-- first. Returns monster, the number of tiles flown and the line (flat x, y list).
function Throwing.flight(game, tx, ty, out)
  local p = game.player
  local line, n = Throwing.line(p.x, p.y, tx, ty, out)
  for k = 1, n do
    local x, y = line[2 * k - 1], line[2 * k]
    if solid(game, x, y) then return nil, k, line end
    local m = game:monsterAt(x, y)
    if m and not m.sunk then return m, k, line end   -- (it sails over one that's under water)
  end
  return nil, n, line
end

-- Monsters a throwable `def` can be thrown at: in view, in range, with a clear line. Each entry
-- { monster = m, dist = tiles, hits = the monster the throw would actually hit (one in the way,
-- or m itself) }, nearest first.
function Throwing.targets(game, def)
  local p, map = game.player, game.map
  local list = {}
  for _, m in ipairs(game.monsters) do
    if m.hp > 0 and not m.sunk and not m.statue and map:isVisible(m.x, m.y) then
      local d = Throwing.distance(p.x, p.y, m.x, m.y)
      if d <= def.range then
        local hit = Throwing.flight(game, m.x, m.y)
        if hit then list[#list + 1] = { monster = m, dist = d, hits = hit } end
      end
    end
  end
  table.sort(list, function(a, b)
    if a.dist ~= b.dist then return a.dist < b.dist end
    if a.monster.y ~= b.monster.y then return a.monster.y < b.monster.y end
    return a.monster.x < b.monster.x
  end)
  return list
end

-- The eight tiles around (x, y), for an oil flask's splash.
Throwing.AROUND = { { 0, -1 }, { 1, -1 }, { 1, 0 }, { 1, 1 }, { 0, 1 }, { -1, 1 }, { -1, 0 }, { -1, -1 } }

-- Whether the hero stands in the splash of a flask bursting at (x, y).
function Throwing.heroInSplash(game, x, y)
  local p = game.player
  if math.abs(p.x - x) <= 1 and math.abs(p.y - y) <= 1 then return true end
  -- (or in the same cloud of spores as it lands in: see src/core/drift.lua)
  local d = Drift.at(game.drifts, game.map, x, y)
  return d ~= nil and d.zone[game.map:idx(p.x, p.y)] ~= nil
end

-- Whether a pack entry is something to throw.
function Throwing.isThrowable(item)
  return item ~= nil and item.def.effect == "throw"
end

-- Where the floor's throwables lie, if any: returns an item (with count) or nil. `spots` is the
-- floor's shuffled list of free floor tiles; free(x, y) says whether one is still clear.
function Throwing.floorStack(seed, depth, spots, free)
  local r = Throwing.rng(seed, depth)
  if not r:chance(Throwing.FLOOR_CHANCE) then return nil end
  local flask = depth >= Throwing.FLASK_FROM and r:chance(Throwing.FLASK_CHANCE)
  local item = Items.create(flask and "oil_flask" or "throwing_knife")
  item.count = flask and r:int(1, 2) or r:int(2, 3)
  if #spots == 0 then return nil end
  local start = r:int(1, #spots)
  for k = 0, #spots - 1 do
    local pos = spots[(start + k - 1) % #spots + 1]
    if free(pos[1], pos[2]) then
      item.x, item.y = pos[1], pos[2]
      return item
    end
  end
  return nil
end

return Throwing
