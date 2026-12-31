-- Spore drifts: in the Fungal Caverns (Drift.FLOORS) a cloud or two of spores wanders the floor, from one
-- room to the next. Anyone awake and in sight who stands in one is poisoned a little, the hero too. A burning
-- flask thrown into one sets the whole cloud off (Game:throw), and that's the end of it.
-- Pure Lua, its own dice, so it never disturbs the rest of the game's.
--
-- A drift is { x, y, zone, path, step, wait, trip, which }: where its middle is, the tiles it covers (index ->
-- steps from the middle), the way to the room it's making for, turns until it moves again, and how many
-- rooms it has set out for. The list is game.drifts.

local RNG = require("src.core.rng")

local Drift = {}

Drift.FLOORS = { [11] = true, [13] = true, [14] = true }  -- (the caverns, bar the bosses' floors)
Drift.COUNT = 2
Drift.REACH = 2          -- steps from the middle it spreads (never through a wall)
Drift.PACE = 3           -- turns to each tile: anyone can outwalk it
Drift.LINGER = 8         -- turns it hangs about in each room it comes to
Drift.POISON = { turns = 2, dmg = 1 }   -- for each turn in it
Drift.BLAZE = { 8, 14 }  -- what it does to everyone else in it when a flask sets it off
Drift.CLEAR = 9          -- steps from where the hero arrives to where one may begin

local function middle(r)
  return r.x + math.floor(r.w / 2), r.y + math.floor(r.h / 2)
end

local function spread(d, map)
  d.zone = map:distances(d.x, d.y, Drift.REACH)
end

-- The floor's drifts, or nil. start: where the hero arrives.
function Drift.place(seed, depth, map, rooms, start)
  if not Drift.FLOORS[depth] then return nil end
  local rng = RNG.stream("drift", seed, depth)
  local dist = map:distances(start.x, start.y)
  local spots = {}
  for _, r in ipairs(rooms) do
    local x, y = middle(r)
    if map:isWalkable(x, y) and (dist[map:idx(x, y)] or 0) >= Drift.CLEAR then spots[#spots + 1] = { x, y } end
  end
  rng:shuffle(spots)
  local out = {}
  for k = 1, math.min(Drift.COUNT, #spots) do
    out[k] = { x = spots[k][1], y = spots[k][2], which = k, trip = 0, wait = Drift.LINGER }
    spread(out[k], map)
  end
  return out
end

-- Sets out for another room: d.path is the tiles on the way.
local function setOut(d, seed, depth, map, rooms)
  d.trip = d.trip + 1
  d.path, d.step = nil, 0
  local rng = RNG.stream("drift", seed, depth, d.which, d.trip)
  local tx, ty = middle(rng:pick(rooms))
  if not map:isWalkable(tx, ty) then return end
  local dist = map:distances(tx, ty)
  local x, y = d.x, d.y
  local left = dist[map:idx(x, y)]
  if not left or left == 0 then return end
  local path = {}
  while left > 0 do
    for _, s in ipairs(map.DIRS) do
      local i = map:idx(x + s[1], y + s[2])
      if dist[i] == left - 1 then
        x, y, left = x + s[1], y + s[2], left - 1
        path[#path + 1] = i
        break
      end
    end
  end
  d.path = path
end

-- A turn goes by: it hangs where it is, moves a tile, or picks somewhere new to go.
function Drift.advance(d, seed, depth, map, rooms)
  d.wait = d.wait - 1
  if d.wait > 0 then return end
  if not d.path then setOut(d, seed, depth, map, rooms) end
  local i = d.path and d.path[d.step + 1]
  if not i then
    d.path, d.wait = nil, Drift.LINGER
    return
  end
  d.step = d.step + 1
  d.x, d.y = map:xy(i)
  d.wait = Drift.PACE
  spread(d, map)
end

-- The drift covering x, y (and its place in the list), or nil.
function Drift.at(drifts, map, x, y)
  if not drifts then return nil end
  local i = map:idx(x, y)
  for k, d in ipairs(drifts) do
    if d.zone[i] then return d, k end
  end
end

return Drift
