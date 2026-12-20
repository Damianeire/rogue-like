-- Traps: hidden spike plates, alarm runes and trapdoors (src/core/traps.lua, Game:springTrap)

local Game = require("src.core.game")
local Map = require("src.core.map")
local Entities = require("src.core.entities")
local Examine = require("src.core.examine")
local Traps = require("src.core.traps")
local RNG = require("src.core.rng")

local T = Map.T
local t = {}

local function eq(a, b, msg)
  if a ~= b then error((msg or "values differ") .. ": " .. tostring(a) .. " ~= " .. tostring(b), 2) end
end

local function arena(w, h, px, py)
  local g = Game.new(5)
  g.depth = 4
  local map = Map.new(w + 2, h + 2)
  for y = 2, h + 1 do for x = 2, w + 1 do map:set(x, y, T.FLOOR) end end
  g.map, g.monsters, g.items, g.merchant, g.boss, g.traps = map, {}, {}, nil, nil, {}
  g.player.x, g.player.y = px, py
  g.player.hp, g.player.maxHp = 50, 50
  g.player.inventory = {}
  g.floorTimer = 500
  g.omenNext = 1e9
  g:updateFOV()
  return g
end

local function trap(g, id, x, y, found)
  local tr = { x = x, y = y, id = id, found = found }
  g.traps[#g.traps + 1] = tr
  return tr
end

local function noSpotting(g)
  local r = RNG.new(1)
  local chance = r.chance
  r.chance = function(self, p)
    if p == Traps.SPOT_CHANCE then return false end
    return chance(self, p)
  end
  g.rng = r
end

function t.floors_get_traps_from_floor_two_away_from_the_start()
  eq(Traps.count(1), 0)
  assert(Traps.count(2) >= 1 and Traps.count(15) <= 5)
  for seed = 1, 20 do
    local g = Game.new(seed)
    eq(#g.traps, 0, "none on floor 1")
    g:newFloor(5)
    eq(#g.traps, Traps.count(5), "floor 5 has its traps")
    local doors = 0
    for _, tr in ipairs(g.traps) do
      eq(g.map:get(tr.x, tr.y), T.FLOOR, "on plain floor")
      assert(not tr.found, "hidden to begin with")
      assert(math.abs(tr.x - g.player.x) + math.abs(tr.y - g.player.y) >= 5, "not by the start")
      if tr.id == "trapdoor" then doors = doors + 1 end
    end
    assert(doors <= 1, "one trapdoor at most")
  end
end

function t.no_trapdoors_on_boss_floors()
  for seed = 1, 30 do
    local g = Game.new(seed)
    g:newFloor(6)
    for _, tr in ipairs(g.traps) do assert(tr.id ~= "trapdoor", "the boss has to be faced") end
  end
end

function t.placement_is_the_same_every_time()
  local a, b = Game.new(9), Game.new(9)
  a:newFloor(7); b:newFloor(7)
  eq(#a.traps, #b.traps)
  for i, tr in ipairs(a.traps) do
    eq(tr.x, b.traps[i].x); eq(tr.y, b.traps[i].y); eq(tr.id, b.traps[i].id)
  end
end

function t.spikes_hurt_once_then_you_step_round_them()
  local g = arena(8, 3, 3, 3)
  noSpotting(g)
  local tr = trap(g, "spikes", 4, 3)
  g:playerAction({ type = "move", dx = 1, dy = 0 })
  assert(g.player.hp < 50, "ouch")
  assert(tr.found, "and now you know")
  local hp = g.player.hp
  g:playerAction({ type = "move", dx = -1, dy = 0 })
  g:playerAction({ type = "move", dx = 1, dy = 0 })
  assert(g.player.hp >= hp, "a known plate is harmless")
end

function t.spikes_can_kill()
  local g = arena(8, 3, 3, 3)
  noSpotting(g)
  g.player.hp = 1
  trap(g, "spikes", 4, 3)
  g:playerAction({ type = "move", dx = 1, dy = 0 })
  assert(g.dead)
  eq(g.deathCause, "Spike Plate")
end

function t.an_alarm_wakes_the_floor_and_is_spent()
  local g = arena(20, 3, 3, 3)
  noSpotting(g)
  local a = Entities.monster(Entities.byId.goblin, 18, 3, 4)
  local b = Entities.monster(Entities.byId.goblin, 20, 4, 4)
  g.monsters = { a, b }
  trap(g, "alarm", 4, 3)
  g:playerAction({ type = "move", dx = 1, dy = 0 })
  assert(a.awake and b.awake, "everyone's up")
  eq(#g.traps, 0, "the rune is spent")
end

function t.a_trapdoor_drops_you_a_floor_and_never_kills()
  local g = Game.new(3)
  g:newFloor(4)
  local p = g.player
  noSpotting(g)
  g.traps = { { x = p.x + 1, y = p.y, id = "trapdoor" } }
  g.map:set(p.x + 1, p.y, T.FLOOR)
  p.hp = 1
  eq(g:playerAction({ type = "move", dx = 1, dy = 0 }), true)
  eq(g.depth, 5, "fell to the next floor")
  assert(not g.dead and p.hp >= 1, "a fall never kills")
end

function t.a_found_trapdoor_is_a_way_down_with_A()
  local g = Game.new(3)
  g:newFloor(4)
  local p = g.player
  g.traps = { { x = p.x, y = p.y, id = "trapdoor", found = true } }
  local hp = p.hp
  eq(g:playerAction({ type = "interact" }), true)
  eq(g.depth, 5, "jumped")
  eq(p.hp, hp, "no harm in jumping on purpose")
end

function t.traps_next_to_you_get_spotted()
  local g = arena(8, 3, 3, 3)
  local tr = trap(g, "spikes", 4, 3)
  local r = RNG.new(1)
  r.chance = function() return true end
  g.rng = r
  g:playerAction({ type = "wait" })
  assert(tr.found, "spotted")
  -- and a found one shows up in examine
  local found = false
  for _, e in ipairs(Examine.targets(g)) do if e.kind == "trap" then found = true end end
  assert(found, "examine lists it")
end

function t.monsters_never_set_traps_off()
  local g = arena(8, 3, 3, 3)
  noSpotting(g)
  local m = Entities.monster(Entities.byId.goblin, 7, 3, 4)
  m.awake = true
  g.monsters = { m }
  local tr = trap(g, "spikes", 6, 3)
  g:playerAction({ type = "wait" })
  eq(m.x, 6, "it walked onto it")
  eq(m.hp, m.maxHp, "and nothing happened")
  assert(not tr.found)
end

function t.traps_survive_a_save_and_old_saves_get_none()
  local g = Game.new(4)
  g:newFloor(5)
  g.traps[1].found = true
  local g2 = assert(Game.deserialize(g:serialize()))
  eq(#g2.traps, #g.traps)
  eq(g2.traps[1].found, true)
  g.traps = nil
  local g3 = assert(Game.deserialize(g:serialize()))
  eq(#g3.traps, 0, "an old save's floor has no traps")
end

return t
