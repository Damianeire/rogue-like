-- The Bloatcap (floors 10 to 16): bursts into poison spores when it dies

local Game = require("src.core.game")
local Map = require("src.core.map")
local Entities = require("src.core.entities")
local Status = require("src.core.status")
local Examine = require("src.core.examine")
local RNG = require("src.core.rng")

local T = Map.T
local t = {}

local function eq(a, b, msg)
  if a ~= b then error((msg or "values differ") .. ": " .. tostring(a) .. " ~= " .. tostring(b), 2) end
end

-- A small lit room: the hero at (3,3), a Bloatcap at (4,3), a troll beside it at (5,3) and another
-- two tiles off at (6,4).
local function room()
  local g = Game.new(7)
  local map = Map.new(9, 7)
  for y = 2, 6 do for x = 2, 8 do map:set(x, y, T.FLOOR) end end
  g.map, g.items, g.traps = map, {}, {}
  g.player.x, g.player.y = 3, 3
  local cap = Entities.monster(Entities.byId.bloatcap, 4, 3, 12)
  local near = Entities.monster(Entities.byId.cave_troll, 5, 3, 12)
  local far = Entities.monster(Entities.byId.cave_troll, 6, 4, 12)
  g.monsters = { cap, near, far }
  g:updateFOV()
  return g, cap, near, far
end

function t.it_bursts_and_poisons_everything_next_to_it()
  local g, cap, near, far = room()
  cap.hp = 0
  g:killMonster(cap)
  local b = Entities.byId.bloatcap.bursts
  local v = Status.get(g.player, "poison")
  assert(v, "the hero breathed it in")
  eq(v.turns, b.turns); eq(v.dmg, b.dmg)
  assert(Status.has(near, "poison"), "so did the troll beside it")
  assert(not Status.has(far, "poison"), "two tiles off is safe")
  local saw = false
  for _, ev in ipairs(g.events) do if ev.name == "spores" then saw = true end end
  assert(saw, "the burst is shown")
end

function t.from_a_distance_it_bursts_harmlessly()
  local g, cap = room()
  g.player.x, g.player.y = 2, 5
  g:updateFOV()
  cap.hp = 0
  g:killMonster(cap)
  assert(not Status.has(g.player, "poison"), "out of reach of the spores")
end

function t.iron_gut_shrugs_it_off()
  local g, cap = room()
  g.perks = { "iron_gut" }
  cap.hp = 0
  g:killMonster(cap)
  assert(not Status.has(g.player, "poison"), "tavern stew has prepared you for this")
end

function t.a_melee_kill_sets_it_off()
  local g, cap = room()
  g.player.buffs.test = { stat = "accuracy", amount = 50, turns = 99 }
  cap.hp = 1
  g:attack(g.player, cap)
  eq(cap.hp <= 0, true, "slain")
  assert(Status.has(g.player, "poison"), "and you were standing right there")
end

function t.only_from_floor_ten()
  local rng = RNG.new(1)
  for depth = 1, 9 do
    for _ = 1, 200 do assert(Entities.pick(rng, depth).id ~= "bloatcap", "not on floor " .. depth) end
  end
  local seen = false
  for _ = 1, 400 do if Entities.pick(rng, 12).id == "bloatcap" then seen = true end end
  assert(seen, "turns up on floor 12")
end

function t.examine_warns_you()
  local m = Entities.monster(Entities.byId.bloatcap, 1, 1, 10)
  local found = false
  for _, line in ipairs(Examine.traits(m)) do if line:find("Bursts") then found = true end end
  assert(found, "examine mentions the burst")
end

return t
