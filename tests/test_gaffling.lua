-- The Gaffling (floors 10 to 16): hooks the hero along a straight, clear line and hauls them closer

local Game = require("src.core.game")
local Map = require("src.core.map")
local Entities = require("src.core.entities")
local Examine = require("src.core.examine")

local T = Map.T
local Bot = require("src.core.bot")
local t = {}

local function eq(a, b, msg)
  if a ~= b then error((msg or "values differ") .. ": " .. tostring(a) .. " ~= " .. tostring(b), 2) end
end

-- A lit room 2..10 x 2..6: the hero at (3,3), a Gaffling three tiles east at (6,3).
local function room()
  local g = Game.new(7)
  local map = Map.new(11, 7)
  for y = 2, 6 do for x = 2, 10 do map:set(x, y, T.FLOOR) end end
  g.map, g.items, g.traps = map, {}, {}
  g.player.x, g.player.y = 3, 3
  local m = Entities.monster(Entities.byId.gaffling, 6, 3, 12)
  m.awake = true
  g.monsters = { m }
  g:updateFOV()
  g.playerDist = g.map:distances(3, 3, 30)
  -- a sure hit, so the tests don't hang on the dice
  local hit = g.hitChance
  g.hitChance = function(self, a, d) if a == m then return 1 end return hit(self, a, d) end
  return g, m
end

local function saw(g, name)
  for _, ev in ipairs(g.events) do if ev.name == name then return true end end
  return false
end

function t.it_hauls_you_a_tile_closer()
  local g, m = room()
  assert(g:canHook(m))
  assert(g:hookAct(m), "used its action")
  eq(g.player.x, 4); eq(g.player.y, 3)
  assert(saw(g, "hook") and saw(g, "hooked"))
  eq(g.stats.hooked, 1)
  assert(g.player.hp < g.player.maxHp, "and the hook bites")
  eq(m.hookWait, Entities.byId.gaffling.hooks.reload, "and has to reel in again")
end

function t.then_it_waits_to_cast_again()
  local g, m = room()
  g:hookAct(m)
  g.player.x = 3
  for _ = 1, Entities.byId.gaffling.hooks.reload - 1 do
    eq(g:hookAct(m), false, "still reeling in")
  end
  assert(g:hookAct(m), "ready again")
end

function t.only_in_a_straight_clear_line()
  local g, m = room()
  g.player.x, g.player.y = 4, 4
  eq(g:canHook(m), false, "not on a diagonal")
  g.player.x, g.player.y = 5, 3
  eq(g:canHook(m), false, "too close: it just bites")
  g.player.x, g.player.y = 2, 3
  eq(g:canHook(m), false, "out of reach")
  g.player.x, g.player.y = 3, 3
  g.map:set(4, 3, T.WALL)
  eq(g:canHook(m), false, "a wall in the way")
  g.map:set(4, 3, T.DOOR)
  eq(g:canHook(m), false, "a shut door in the way")
  g.map:set(4, 3, T.FLOOR)
  local other = Entities.monster(Entities.byId.cave_troll, 5, 3, 12)
  g.monsters[2] = other
  eq(g:canHook(m), false, "another monster in the way")
end

function t.a_miss_leaves_you_where_you_are()
  local g, m = room()
  g.hitChance = function() return 0 end
  assert(g:hookAct(m), "it still cast")
  eq(g.player.x, 3)
end

function t.in_play_it_hooks_from_range()
  local g, m = room()
  m.hookWait = 0
  g:monsterAct(m)
  eq(g.player.x, 4, "hauled in on its turn")
end

function t.examine_explains_it()
  local g, m = room()
  local found = false
  for _, l in ipairs(Examine.traits(m)) do if l:find("Hooks you", 1, true) then found = true end end
  assert(found)
end

function t.it_only_turns_up_beside_others_on_deep_floors()
  local seen = 0
  for seed = 1, 12 do
    local g = Game.new(seed)
    g:newFloor(12)
    for _, m in ipairs(g.monsters) do
      if m.def.id == "gaffling" then
        seen = seen + 1
        local friend = false
        for _, o in ipairs(g.monsters) do
          if o ~= m and o.def.id ~= "gaffling" and math.abs(o.x - m.x) <= 1 and math.abs(o.y - m.y) <= 1 then friend = true end
        end
        assert(friend, "a Gaffling never lurks alone")
      end
    end
    g:newFloor(8)
    for _, m in ipairs(g.monsters) do assert(m.def.id ~= "gaffling", "not above floor 10") end
  end
  assert(seen >= 12, "a few per deep floor: " .. seen)
  -- never drawn from the ordinary pool
  local RNG = require("src.core.rng")
  local rng = RNG.new(3)
  for _ = 1, 500 do assert(Entities.pick(rng, 12).id ~= "gaffling") end
end

function t.the_clever_bot_steps_out_of_line()
  local g = Game.new(7)
  g.depth = 12
  local map = Map.new(15, 11)
  for y = 2, 10 do for x = 2, 14 do map:set(x, y, Map.T.FLOOR) end end
  g.map, g.items, g.traps, g.merchant, g.vault, g.armoury, g.altar = map, {}, {}, nil, nil, nil, nil
  g.player.x, g.player.y, g.player.inventory = 5, 6, {}
  local m = Entities.monster(Entities.byId.gaffling, 8, 6, 12)
  m.awake = true
  g.monsters, g.boss = { m }, nil
  g:updateFOV()
  assert(g:canHook(m) and not g:canHook(m, 5, 7))
  local M = {}
  local a = Bot.dodgeHook(g, M)
  assert(a and a.type == "move" and a.dx == 0, "sideways")
  assert(Bot.dodgeHook(g, M) and not Bot.dodgeHook(g, M), "but not for ever")
  m.hookWait = 3
  assert(not Bot.dodgeHook(g, {}), "nothing to fear while it winds in the line")
end

return t
