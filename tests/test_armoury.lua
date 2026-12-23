-- Armouries: which room, the gear and the guards (src/core/armoury.lua), and clearing one (game.lua)

local Game = require("src.core.game")
local Armoury = require("src.core.armoury")
local Entities = require("src.core.entities")
local Examine = require("src.core.examine")
local Host = require("src.core.host")
local Map = require("src.core.map")

local T = Map.T
local t = {}

local function withArmoury(depth, from)
  for seed = from or 1, (from or 1) + 400 do
    local g = Game.new(seed)
    g:newFloor(depth)
    if g.armoury then return g end
  end
  error("no armoury found")
end

local function hasEvent(g, name)
  for _, e in ipairs(g.events) do if e.name == name then return true end end
  return false
end

local function guardsOf(g)
  local out = {}
  for _, m in ipairs(g.monsters) do if m.guard then out[#out + 1] = m end end
  return out
end

-- A door of the armoury and the tile outside it: x, y, ox, oy.
local function aDoor(g)
  local a = g.armoury
  local best
  for i in pairs(a.doors) do if not best or i < best then best = i end end
  local x, y = g.map:xy(best)
  local ox = (x < a.x and -1) or (x >= a.x + a.w and 1) or 0
  local oy = (y < a.y and -1) or (y >= a.y + a.h and 1) or 0
  return x, y, x + ox, y + oy
end

function t.never_early_never_with_a_boss_never_with_a_vault()
  local seen, open = 0, 0
  for seed = 1, 120 do
    local g = Game.new(seed)
    assert(not g.armoury)
    g:newFloor(2)
    assert(not g.armoury, "not before floor " .. Armoury.FROM)
    g:newFloor(6)
    assert(not g.armoury, "not on a boss floor")
    g:newFloor(5)
    assert(not (g.armoury and g.vault), "one or the other")
    if not g.vault then open = open + 1 end
    if g.armoury then seen = seen + 1 end
  end
  local share = seen / open
  assert(share > Armoury.CHANCE - 0.15 and share < Armoury.CHANCE + 0.15, "about as often as CHANCE: " .. share)
end

function t.a_dare_not_a_toll()
  for k = 1, 15 do
    local g = withArmoury(5, k * 29)
    local a, map = g.armoury, g.map
    assert(not Armoury.inside(a, g.player.x, g.player.y) and not Armoury.inside(a, g.stairs.x, g.stairs.y))
    assert(Armoury.avoidable(map, a, g.player, g.stairs), "you can always go round")
    assert(map:get(a.x, a.y) == T.FLOOR, "and checking that leaves the room as it was")
    local mc = g.merchant
    assert(not (mc and Armoury.inside(a, mc.x, mc.y)), "Mother Gannet keeps out of it")
    -- every way in is a marked door
    local n = 0
    Armoury.rim(a, function(x, y)
      local tile = map:get(x, y)
      if tile ~= T.WALL then
        n = n + 1
        assert(tile == T.DOOR and a.doors[map:idx(x, y)], "an unmarked way in")
        assert(not g:monsterAt(x, y) and not g:hasItemAt(x, y) and not g:trapAt(x, y))
      end
    end)
    assert(n >= 1)
  end
end

function t.stocked_and_guarded()
  for k = 1, 10 do
    local g = withArmoury(8, k * 31)
    local a = g.armoury
    local guards = guardsOf(g)
    assert(#guards == Armoury.guards(8) and #guards == 5)
    local spots = {}
    for _, m in ipairs(guards) do
      assert(Armoury.inside(a, m.x, m.y) and not m.awake, "asleep inside")
      assert(not m.def.thief and not m.def.escort)
      local i = g.map:idx(m.x, m.y)
      assert(not spots[i], "one to a tile")
      spots[i] = true
    end
    local gear = 0
    for _, it in ipairs(g.items) do
      if Armoury.inside(a, it.x, it.y) and it.def.slot then gear = gear + 1 end
    end
    assert(gear >= #Armoury.RACK, "a piece for each slot on the racks")
  end
  assert(Armoury.guards(40) == Armoury.GUARDS_MAX)
end

function t.the_rest_of_the_floor_is_unchanged()
  local chance = Armoury.CHANCE
  local function play(p)
    Armoury.CHANCE = p
    local g = Game.new(5)
    local had
    for d = 2, 8 do g:newFloor(d); had = had or g.armoury end
    return g, had
  end
  local without = play(0)
  local with, had = play(1)
  Armoury.CHANCE = chance
  assert(had and with.rng:float() == without.rng:float(), "same dice")
  for i, m in ipairs(without.monsters) do
    assert(with.monsters[i].def == m.def and with.monsters[i].x == m.x)
  end
end

function t.the_door_warns_you_and_stepping_in_is_noted()
  local g = withArmoury(5)
  local a = g.armoury
  local x, y, ox, oy = aDoor(g)
  g.monsters = {}
  assert(not a.seen)
  g.player.x, g.player.y = ox, oy
  g:updateFOV()
  assert(a.seen and not a.entered and hasEvent(g, "armoury_seen"))
  assert(g:exploredMap().armoury, "marked on the map")
  local listed = false
  for _, e in ipairs(Examine.targets(g)) do listed = listed or e.kind == "armoury" end
  assert(listed, "and you can examine the door")
  g:playerAction({ type = "move", dx = x - ox, dy = y - oy })
  assert(a.entered and hasEvent(g, "armoury_enter"))
end

function t.felling_the_last_guard_clears_it()
  local g = withArmoury(5)
  local a = g.armoury
  a.seen = true
  local guards = guardsOf(g)
  g.player.hp, g.player.maxHp = 500, 500
  for i, m in ipairs(guards) do
    assert(not a.cleared and not hasEvent(g, "armoury_cleared"), "not until the last one")
    m.def = Entities.byId.goblin      -- (nothing that gets up again)
    m.hp = 0
    g:killMonster(m)
  end
  assert(a.cleared and hasEvent(g, "armoury_cleared") and g.stats.armouries == 1)
  assert(not g:exploredMap().armoury, "off the map once it's yours")
end

function t.survives_a_save()
  local g = withArmoury(5)
  local h = assert(Game.deserialize(g:serialize()))
  local x, y = aDoor(h)
  assert(h.armoury.doors[h.map:idx(x, y)] and #guardsOf(h) == #guardsOf(g))
end

function t.pell_has_lines_for_it()
  for _, k in ipairs({ "armoury_seen", "armoury_enter", "armoury_cleared" }) do
    assert(#Host.lines[k] >= 3 and Host.chance[k], k)
  end
end

return t
