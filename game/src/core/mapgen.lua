-- Rooms-and-corridors floor generator.

local Map = require("src.core.map")
local T = Map.T

local MapGen = {}

local function carveRoom(map, r)
  for y = r.y, r.y + r.h - 1 do
    for x = r.x, r.x + r.w - 1 do
      map:set(x, y, T.FLOOR)
    end
  end
end

local function center(r)
  return r.x + math.floor(r.w / 2), r.y + math.floor(r.h / 2)
end

local function carveH(map, x1, x2, y)
  for x = math.min(x1, x2), math.max(x1, x2) do map:set(x, y, T.FLOOR) end
end

local function carveV(map, y1, y2, x)
  for y = math.min(y1, y2), math.max(y1, y2) do map:set(x, y, T.FLOOR) end
end

local function connect(map, rng, a, b)
  local ax, ay = center(a)
  local bx, by = center(b)
  if rng:chance(0.5) then
    carveH(map, ax, bx, ay)
    carveV(map, ay, by, bx)
  else
    carveV(map, ay, by, ax)
    carveH(map, ax, bx, by)
  end
end

local function overlaps(rooms, rx, ry, rw, rh)
  for _, o in ipairs(rooms) do
    -- keep at least one wall tile between rooms
    if rx - 1 <= o.x + o.w and rx + rw >= o.x - 1 and ry - 1 <= o.y + o.h and ry + rh >= o.y - 1 then
      return true
    end
  end
  return false
end

MapGen.BIG_ROOM = 0.2   -- chance a room is a big hall (9-14 x 6-9) rather than 4-10 x 4-7
MapGen.DOOR_ROOMS = 0.4 -- chance a room has doors in its doorways

-- Puts closed doors in a room's doorways: corridor tiles just outside its edge with wall on both
-- sides along that edge (so a corridor running alongside the room never gets a row of doors).
local function addDoors(map, r)
  local function try(x, y, sx, sy)
    if map:get(x, y) == T.FLOOR and map:get(x + sx, y + sy) == T.WALL and map:get(x - sx, y - sy) == T.WALL then
      map:set(x, y, T.DOOR)
    end
  end
  for x = r.x, r.x + r.w - 1 do
    try(x, r.y - 1, 1, 0)
    try(x, r.y + r.h, 1, 0)
  end
  for y = r.y, r.y + r.h - 1 do
    try(r.x - 1, y, 0, 1)
    try(r.x + r.w, y, 0, 1)
  end
end
MapGen.addDoors = addDoors

-- Returns map, rooms, start {x,y}, stairs {x,y}. Aims for minRooms..maxRooms rooms (default 9-13).
function MapGen.generate(rng, w, h, minRooms, maxRooms)
  w, h = w or 60, h or 36
  for _ = 1, 20 do
    local map = Map.new(w, h)
    local rooms = {}
    local target = rng:int(minRooms or 9, maxRooms or 13)
    local attempts = 0
    while #rooms < target and attempts < 600 do
      attempts = attempts + 1
      local rw, rh
      if rng:chance(MapGen.BIG_ROOM) then rw, rh = rng:int(9, 14), rng:int(6, 9)
      else rw, rh = rng:int(4, 10), rng:int(4, 7) end
      local rx, ry = rng:int(2, w - rw), rng:int(2, h - rh)
      if not overlaps(rooms, rx, ry, rw, rh) then
        local room = { x = rx, y = ry, w = rw, h = rh }
        carveRoom(map, room)
        rooms[#rooms + 1] = room
      end
    end

    if #rooms >= math.min(4, target) then
      table.sort(rooms, function(a, b) return a.x + a.w / 2 < b.x + b.w / 2 end)
      for i = 2, #rooms do connect(map, rng, rooms[i - 1], rooms[i]) end
      for _ = 1, rng:int(1, 3) do
        local a, b = rng:pick(rooms), rng:pick(rooms)
        if a ~= b then connect(map, rng, a, b) end
      end

      local startRoom = rooms[rng:int(1, #rooms)]
      local sx, sy = center(startRoom)
      local dist = map:distances(sx, sy)

      -- stairs go in the room whose centre is furthest away by walking distance
      local best, bestD = nil, -1
      for _, r in ipairs(rooms) do
        local cx, cy = center(r)
        local d = dist[map:idx(cx, cy)]
        if r ~= startRoom and d and d > bestD then best, bestD = r, d end
      end
      if best then
        local tx = rng:int(best.x, best.x + best.w - 1)
        local ty = rng:int(best.y, best.y + best.h - 1)
        map:set(tx, ty, T.STAIRS)
        for _, r in ipairs(rooms) do
          if rng:chance(MapGen.DOOR_ROOMS) then addDoors(map, r) end
        end
        return map, rooms, { x = sx, y = sy }, { x = tx, y = ty }
      end
    end
  end
  error("MapGen failed to build a floor after 20 attempts")
end

return MapGen
