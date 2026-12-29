-- Armouries: on some floors from floor 4 (never a boss floor, never beside a vault) one of the
-- rooms is a guard room full of good steel. Every way in has a door with crossed swords on it, so
-- you know what you're opening, and it's never the only way to the stairs: it's a dare, not a toll.
-- Pure Lua, no LOVE.
--
-- The state is game.armoury: { x, y, w, h (the room), doors (map index -> true for each door),
-- seen (a door of it), entered, cleared }. The guards are
-- ordinary monsters with m.guard = true. `kind` says what they're up to:
--   asleep   as it sounds
--   dice     awake, round a game of dice (m.dicing) with the stakes in the middle. They don't look up until
--            one of them is hit or you've been in there A.DICE_TURNS turns, and a blow before then can't miss
--   captain  one fewer, but one of them is a captain (m.captain): tougher, with a fine piece of gear on
--            (m.prize), and as soon as you set foot in there they're all awake
-- The rules are in game.lua. Armouries roll their own dice
-- per floor (as vaults do), so everything else on the floor is where it would be without one.

local RNG = require("src.core.rng")
local Items = require("src.core.items")
local Entities = require("src.core.entities")
local Map = require("src.core.map")
local MapGen = require("src.core.mapgen")

local T = Map.T

local A = {}

A.FROM = 4               -- first floor that can have one
A.CHANCE = 0.35          -- of a floor trying for one (the room has to suit, too)
A.MIN_AREA = 20          -- smallest room that will do
A.GUARDS = 3             -- guards = GUARDS + floor(depth / GUARDS_EVERY), at most GUARDS_MAX
A.GUARDS_EVERY = 4
A.GUARDS_MAX = 6
A.RACK = { "weapon", "armor", "helmet", "shield" }  -- one piece of gear for each of these slots

A.KINDS = { { id = "asleep", weight = 50 }, { id = "dice", weight = 25 }, { id = "captain", weight = 25 } }
A.DICE_TURNS = 3
A.CAPTAIN_HP = 1.6       -- a captain has this much more HP than its kind
A.CAPTAIN_DMG = 1        -- and hits this much harder

-- (its own dice again, so the kinds don't change where armouries go or what's in them)
function A.kindRng(seed, depth)
  return RNG.stream("armourykind", seed or 1, depth)
end

function A.rng(seed, depth)
  return RNG.stream("armoury", seed or 1, depth)
end

function A.guards(depth)
  return math.min(A.GUARDS_MAX, A.GUARDS + math.floor(depth / A.GUARDS_EVERY))
end

local function inside(r, x, y)
  return x >= r.x and x < r.x + r.w and y >= r.y and y < r.y + r.h
end
A.inside = inside

-- Calls f(x, y, sx, sy) for each tile just outside the room's four sides; (sx, sy) points along
-- that side.
local function rim(r, f)
  for x = r.x, r.x + r.w - 1 do
    f(x, r.y - 1, 1, 0)
    f(x, r.y + r.h, 1, 0)
  end
  for y = r.y, r.y + r.h - 1 do
    f(r.x - 1, y, 0, 1)
    f(r.x + r.w, y, 0, 1)
  end
end
A.rim = rim

-- Can every way into the room be given a door (and is there at least one)? A doorway with something
-- in it won't do.
function A.sealable(map, r, free)
  local ways, ok = 0, true
  rim(r, function(x, y, sx, sy)
    local t = map:get(x, y)
    if t ~= T.WALL then
      ways = ways + 1
      if t == T.STAIRS or t == T.LOCKED or not free(x, y) then ok = false end
      if map:get(x + sx, y + sy) ~= T.WALL or map:get(x - sx, y - sy) ~= T.WALL then ok = false end
    end
  end)
  return ok and ways > 0
end

-- Somebody standing in the room for good (Mother Gannet)? Then it's hers.
local function taken(map, r)
  for y = r.y, r.y + r.h - 1 do
    for x = r.x, r.x + r.w - 1 do
      if map:isBlocked(x, y) then return true end
    end
  end
  return false
end

-- Can you still walk from start to the stairs without setting foot in the room?
function A.avoidable(map, r, start, stairs)
  local kept = {}
  for y = r.y, r.y + r.h - 1 do
    for x = r.x, r.x + r.w - 1 do
      local i = map:idx(x, y)
      kept[i] = map.tiles[i]
      map.tiles[i] = T.WALL
    end
  end
  local dist = map:distances(start.x, start.y)
  for i, t in pairs(kept) do map.tiles[i] = t end
  return dist[map:idx(stairs.x, stairs.y)] ~= nil
end

-- A piece of gear for a slot, from a floor or two further down.
local function gearFor(r, depth, slot)
  local it
  for _ = 1, 60 do
    it = Items.random(r, depth + 1, "equipment")
    if it.def.slot == slot then break end
  end
  return it
end

-- Round the middle of the room with them, and the stakes (a chest) on the floor between them.
-- open: the tiles with nothing else on them.
function A.sitDown(r, map, room, open, gear, guards)
  local used, spots = {}, {}
  for _, g in ipairs(gear) do used[map:idx(g.x, g.y)] = true end
  local cx, cy = room.x + (room.w - 1) / 2, room.y + (room.h - 1) / 2
  for _, pos in ipairs(open) do
    local x, y = pos[1], pos[2]
    local i = map:idx(x, y)
    if not used[i] then spots[#spots + 1] = { x = x, y = y, i = i, d = (x - cx) ^ 2 + (y - cy) ^ 2 } end
  end
  table.sort(spots, function(a, b) return a.d < b.d or (a.d == b.d and a.i < b.i) end)
  local pot = spots[1]
  gear[#gear + 1] = { item = Items.create(r:chance(0.3) and "chest_silver" or "chest_bronze"), x = pot.x, y = pot.y }
  for k, m in ipairs(guards) do
    m.x, m.y = spots[k + 1].x, spots[k + 1].y
    m.dicing, m.awake = true, true
  end
end

-- Furnishes an armoury if the floor rolls one and a room suits: shuts its doors, and returns the
-- armoury, its gear as { item, x, y } rows and its guards (sleeping monsters), or nil. free(x, y)
-- says whether a tile is clear of monsters, items, traps and the merchant.
-- (chance: of trying for one, if not the usual)
function A.place(seed, depth, map, rooms, start, stairs, free, chance)
  if depth < A.FROM then return nil end
  local r = A.rng(seed, depth)
  if not r:chance(chance or A.CHANCE) then return nil end
  local pool = {}
  for _, room in ipairs(rooms or {}) do
    if room.w * room.h >= A.MIN_AREA and not inside(room, start.x, start.y) and not inside(room, stairs.x, stairs.y)
        and not taken(map, room)
        and A.sealable(map, room, free) and A.avoidable(map, room, start, stairs) then
      pool[#pool + 1] = room
    end
  end
  if #pool == 0 then return nil end
  local room = pool[r:int(1, #pool)]

  -- the gear goes against the walls, the guards wherever there's room
  local edge, middle, open = {}, {}, {}
  for y = room.y, room.y + room.h - 1 do
    for x = room.x, room.x + room.w - 1 do
      if map:get(x, y) == T.FLOOR and free(x, y) then
        local onEdge = x == room.x or y == room.y or x == room.x + room.w - 1 or y == room.y + room.h - 1
        local list = onEdge and edge or middle
        list[#list + 1] = { x, y }
        open[#open + 1] = { x, y }
      end
    end
  end
  local nGuards = A.guards(depth)
  if #edge < #A.RACK or #edge + #middle < #A.RACK + nGuards + 1 then return nil end
  r:shuffle(edge)
  r:shuffle(middle)

  local gear = {}
  for _, slot in ipairs(A.RACK) do
    local pos = table.remove(edge)
    gear[#gear + 1] = { item = gearFor(r, depth, slot), x = pos[1], y = pos[2] }
  end
  local guards = {}
  for _ = 1, nGuards do
    local pos = table.remove(middle) or table.remove(edge)
    local def
    for _ = 1, 20 do
      def = Entities.pick(r, depth)
      if not def.solo then break end
    end
    local m = Entities.monster(def, pos[1], pos[2], depth)
    m.guard, m.sunk = true, nil      -- (a guard sleeps on the job, not under it)
    guards[#guards + 1] = m
  end

  local kr = A.kindRng(seed, depth)
  local kind = kr:weighted(A.KINDS).id
  if kind == "dice" then A.sitDown(kr, map, room, open, gear, guards)
  elseif kind == "captain" then
    table.remove(guards)
    local c = guards[1]
    c.captain = true
    c.maxHp = math.floor(c.maxHp * A.CAPTAIN_HP + 0.5)
    c.hp = c.maxHp
    c.dmg = { c.dmg[1] + A.CAPTAIN_DMG, c.dmg[2] + A.CAPTAIN_DMG }
    for _ = 1, 30 do
      c.prize = Items.random(kr, depth + 3, "equipment")
      if (c.prize.quality or 0) >= 1 then break end
    end
  end

  MapGen.addDoors(map, room)
  local doors = {}
  rim(room, function(x, y)
    if map:get(x, y) ~= T.WALL then doors[map:idx(x, y)] = true end
  end)
  return { x = room.x, y = room.y, w = room.w, h = room.h, doors = doors, kind = kind,
    seen = false, entered = false, cleared = false }, gear, guards
end

return A
