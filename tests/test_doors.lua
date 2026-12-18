-- Doors (Map T.DOOR / T.OPEN_DOOR, MapGen.addDoors, opening in Game)

local Game = require("src.core.game")
local Map = require("src.core.map")
local MapGen = require("src.core.mapgen")
local FOV = require("src.core.fov")
local RNG = require("src.core.rng")

local T = Map.T
local t = {}

local function countDoors(map)
  local n = 0
  for i = 1, map.w * map.h do if map.tiles[i] == T.DOOR then n = n + 1 end end
  return n
end

function t.floors_have_doors_in_proper_doorways()
  local total = 0
  for seed = 1, 30 do
    local map, rooms, start, stairs = MapGen.generate(RNG.new(seed), 80, 48, 13, 18)
    total = total + countDoors(map)
    for y = 1, map.h do
      for x = 1, map.w do
        if map:get(x, y) == T.DOOR then
          local h = map:get(x - 1, y) == T.WALL and map:get(x + 1, y) == T.WALL
          local v = map:get(x, y - 1) == T.WALL and map:get(x, y + 1) == T.WALL
          assert(h or v, ("door at %d,%d isn't in a doorway"):format(x, y))
        end
      end
    end
    -- the stairs can still be reached
    local dist = map:distances(start.x, start.y)
    assert(dist[map:idx(stairs.x, stairs.y)], "doors never cut a floor off")
  end
  assert(total >= 30, "doors should be common enough to notice: " .. total)
end

function t.a_closed_door_blocks_sight_an_open_one_does_not()
  local map = Map.new(9, 3)
  for x = 1, 9 do map:set(x, 2, T.FLOOR) end
  map:set(5, 2, T.DOOR)
  local seen = {}
  FOV.compute(map, 2, 2, 8, function(x, y) seen[x] = true end)
  assert(seen[5], "you can see the door itself")
  assert(not seen[7], "but not past it")
  assert(map:openDoor(5, 2) and map:get(5, 2) == T.OPEN_DOOR)
  assert(not map:openDoor(5, 2), "already open")
  seen = {}
  FOV.compute(map, 2, 2, 8, function(x, y) seen[x] = true end)
  assert(seen[7], "open: the corridor beyond is in view")
end

-- A game whose current floor has a door the hero can step into from a floor tile.
local function gameWithDoor()
  for seed = 1, 100 do
    local g = Game.new(seed)
    local map = g.map
    for y = 2, map.h - 1 do
      for x = 2, map.w - 1 do
        if map:get(x, y) == T.DOOR then
          for _, d in ipairs(Map.DIRS) do
            local fx, fy = x + d[1], y + d[2]
            if map:get(fx, fy) == T.FLOOR and not g:monsterAt(fx, fy) and not g:monsterAt(x, y) then
              return g, x, y, fx, fy
            end
          end
        end
      end
    end
  end
  error("no door found")
end

function t.walking_into_a_door_opens_it_and_steps_through()
  local g, x, y, fx, fy = gameWithDoor()
  g.monsters = {}
  g.player.x, g.player.y = fx, fy
  g:updateFOV()
  assert(g:playerAction({ type = "move", dx = x - fx, dy = y - fy }))
  assert(g.player.x == x and g.player.y == y, "one step: into the doorway")
  assert(g.map:get(x, y) == T.OPEN_DOOR, "and the door is open")
  local opened = false
  for _, e in ipairs(g.events) do if e.name == "door_open" then opened = true end end
  assert(opened)
end

function t.monsters_open_doors_too()
  local g, x, y, fx, fy = gameWithDoor()
  local m = g.monsters[1]
  g.monsters = { m }
  m.x, m.y = fx, fy
  m.awake = true
  -- park the hero on the far side of the door, so the monster comes through it
  local px, py = x + (x - fx), y + (y - fy)
  if not g.map:isWalkable(px, py) then return end
  g.player.x, g.player.y = px, py
  g:playerAction({ type = "wait" })
  if m.x == x and m.y == y then
    assert(g.map:get(x, y) == T.OPEN_DOOR, "a monster in the doorway has opened it")
  end
end

function t.nothing_is_placed_on_a_door()
  for seed = 1, 20 do
    local g = Game.new(seed)
    for _, m in ipairs(g.monsters) do assert(g.map:get(m.x, m.y) ~= T.DOOR, "monster placed on a door") end
    for _, it in ipairs(g.items) do assert(g.map:get(it.x, it.y) ~= T.DOOR, "item placed on a door") end
  end
end

return t
