-- The Snatchling: steals from the pack on a hit, runs, drops it when killed (Game:steal, thiefFlee)

local Game = require("src.core.game")
local Map = require("src.core.map")
local Items = require("src.core.items")
local Entities = require("src.core.entities")
local Examine = require("src.core.examine")

local T = Map.T
local t = {}

local function eq(a, b, msg)
  if a ~= b then error((msg or "values differ") .. ": " .. tostring(a) .. " ~= " .. tostring(b), 2) end
end

local function arena(w, h, px, py)
  local g = Game.new(5)
  g.depth = 7
  local map = Map.new(w + 2, h + 2)
  for y = 2, h + 1 do for x = 2, w + 1 do map:set(x, y, T.FLOOR) end end
  g.map, g.monsters, g.items, g.merchant = map, {}, {}, nil
  g.player.x, g.player.y = px, py
  g.player.hp, g.player.maxHp = 200, 200
  g.player.inventory = {}
  g:updateFOV()
  g.playerDist = map:distances(px, py, 30)
  return g
end

local function thief(g, x, y)
  local m = Entities.monster(Entities.byId.snatchling, x, y, g.depth)
  m.awake = true
  g.monsters[#g.monsters + 1] = m
  return m
end

local function sureHit(m) m.acc = 50 end

function t.snatchlings_live_on_the_middle_floors()
  local d = Entities.byId.snatchling
  assert(d and d.thief and d.solo, "a solo thief")
  assert(d.minDepth >= 6 and d.maxDepth <= 12, "floors 6 to 12")
  assert(d.speed > 100, "faster than you, so it gets away")
end

function t.a_hit_steals_one_thing_from_the_pack()
  local g = arena(10, 5, 3, 3)
  local potion = Items.create("potion")
  potion.count = 3
  g:addToInventory(potion)
  local m = thief(g, 4, 3)
  sureHit(m)
  g:attack(m, g.player)
  assert(m.loot, "it took something")
  eq(m.loot.id, "potion")
  eq(g.player.inventory[1].count, 2, "one from the stack")
  -- a second hit takes nothing more: it already has its prize
  g:attack(m, g.player)
  eq(g.player.inventory[1].count, 2)
end

function t.worn_gear_is_safe_and_an_empty_pack_has_nothing_to_take()
  local g = arena(10, 5, 3, 3)
  local m = thief(g, 4, 3)
  sureHit(m)
  g:attack(m, g.player)
  eq(m.loot, nil, "nothing to steal")
  assert(g.player.weapon, "still holding the bass neck")
end

function t.a_thief_with_loot_runs_away()
  local g = arena(16, 3, 3, 3)
  g:addToInventory(Items.create("courage"))
  local m = thief(g, 4, 3)
  sureHit(m)
  g:attack(m, g.player)
  assert(m.loot)
  for _ = 1, 4 do g:monsterAct(m) end
  assert(m.x >= 7, "it ran off down the room: " .. m.x)
  local tr = Examine.traits(m)
  local says = false
  for _, s in ipairs(tr) do if s:find("Has your") then says = true end end
  assert(says, "examine says what it took")
end

function t.killing_it_drops_what_it_took()
  local g = arena(10, 5, 3, 3)
  g:addToInventory(Items.create("teleport_scroll"))
  local m = thief(g, 4, 3)
  sureHit(m)
  g:attack(m, g.player)
  m.hp = 0
  g:killMonster(m)
  local back
  for _, it in ipairs(g.items) do if it.id == "teleport_scroll" then back = it end end
  assert(back, "the scroll is on the floor")
  eq(back.x, 4)
  eq(m.loot, nil)
end

function t.out_of_sight_long_enough_it_gets_away()
  local g = arena(10, 5, 3, 3)
  g:addToInventory(Items.create("potion"))
  local m = thief(g, 4, 3)
  sureHit(m)
  g:attack(m, g.player)
  g.map:clearVisible()                  -- pretend it slipped out of view
  for _ = 1, Game.THIEF_ESCAPE - 1 do
    g:monsterAct(m)
    g.map:clearVisible()
  end
  eq(#g.monsters, 1, "not yet")
  g:monsterAct(m)
  eq(#g.monsters, 0, "gone")
  eq(g:inventoryCount(), 0, "and the potion with it")
  assert(m.hp <= 0, "a fast thief gets no second action after it has gone")
end

function t.a_cornered_thief_bites()
  local g = arena(2, 1, 2, 2)           -- a two-tile room: nowhere to run
  g:addToInventory(Items.create("potion"))
  local m = thief(g, 3, 2)
  sureHit(m)
  g:attack(m, g.player)
  local before = g.player.hp
  g:monsterAct(m)
  assert(g.player.hp < before, "it fights when it can't flee")
end

function t.a_thief_and_its_loot_survive_save_and_load()
  local g = arena(10, 5, 3, 3)
  g:addToInventory(Items.create("potion"))
  local m = thief(g, 4, 3)
  sureHit(m)
  g:attack(m, g.player)
  local g2 = assert(Game.deserialize(g:serialize()))
  eq(g2.monsters[1].loot.id, "potion")
end

return t
