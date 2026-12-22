-- The Grudgebones (floors 10 to 16): falls into a heap the first time it dies, then gets up again

local Game = require("src.core.game")
local Map = require("src.core.map")
local Entities = require("src.core.entities")
local Status = require("src.core.status")
local Examine = require("src.core.examine")

local T = Map.T
local t = {}

local function eq(a, b, msg)
  if a ~= b then error((msg or "values differ") .. ": " .. tostring(a) .. " ~= " .. tostring(b), 2) end
end

-- A small lit room: the hero at (3,3), a Grudgebones next to it at (4,3).
local function room()
  local g = Game.new(7)
  local map = Map.new(9, 7)
  for y = 2, 6 do for x = 2, 8 do map:set(x, y, T.FLOOR) end end
  g.map, g.items, g.traps = map, {}, {}
  g.player.x, g.player.y = 3, 3
  local gb = Entities.monster(Entities.byId.grudgebones, 4, 3, 12)
  gb.awake = true
  g.monsters = { gb }
  g:updateFOV()
  return g, gb
end

local function saw(g, name)
  for _, ev in ipairs(g.events) do if ev.name == name then return true end end
  return false
end

local function wait(g, n)
  for _ = 1, n do g:endPlayerTurn() end
end

function t.the_first_death_leaves_a_heap()
  local g, gb = room()
  local kills, xp = g.stats.kills, g.player.xp
  gb.hp = 0
  g:killMonster(gb)
  eq(g.monsters[1], gb, "still there")
  assert(gb.heap and gb.hp > 0, "a heap of bones")
  eq(gb.sprite, "bone_heap")
  eq(g.stats.kills, kills, "not a kill yet")
  eq(g.player.xp, xp, "and no XP for it")
  assert(saw(g, "collapse"), "shown")
end

function t.the_heap_gets_up_again_with_half_its_hp()
  local g, gb = room()
  local turns = Entities.byId.grudgebones.rises.turns
  gb.hp = 0
  g:killMonster(gb)
  local hp = g.player.hp
  wait(g, turns - 1)
  assert(gb.heap, "still down")
  eq(g.player.hp, hp, "a heap doesn't hit back")
  wait(g, 1)
  assert(not gb.heap and gb.risen, "up again")
  eq(gb.sprite, "grudgebones")
  eq(gb.hp, math.floor(gb.maxHp * Entities.byId.grudgebones.rises.hp + 0.5))
  assert(saw(g, "rise"))
end

function t.it_only_rises_once()
  local g, gb = room()
  gb.hp = 0
  g:killMonster(gb)
  wait(g, Entities.byId.grudgebones.rises.turns)
  assert(gb.risen)
  local kills = g.stats.kills
  gb.hp = 0
  g:killMonster(gb)
  eq(#g.monsters, 0, "the second time it stays down")
  eq(g.stats.kills, kills + 1)
end

function t.one_blow_on_the_heap_scatters_it()
  local g, gb = room()
  gb.hp = 0
  g:killMonster(gb)
  eq(g:hitChance(g.player, gb), 1, "a heap doesn't dodge")
  local kills = g.stats.kills
  g:playerAction({ type = "move", dx = 1, dy = 0 })
  eq(#g.monsters, 0, "smashed")
  eq(g.stats.kills, kills + 1, "and that's the kill")
  assert(saw(g, "scattered"))
end

function t.fire_keeps_it_down()
  local g, gb = room()
  gb.hp = 3
  g:burn(gb, 5)
  eq(#g.monsters, 0, "burnt to ash")
end

function t.burning_to_death_keeps_it_down()
  local g, gb = room()
  gb.hp = 2
  g:inflict(gb, "burning", 3, 2, "test")
  wait(g, 1)
  eq(#g.monsters, 0, "the flames finished it")
end

function t.poison_only_drops_it()
  local g, gb = room()
  gb.hp = 1
  g:inflict(gb, "poison", 3, 2, "test")
  wait(g, 1)
  assert(gb.heap, "poison is no telling blow")
  eq(Status.has(gb, "poison"), false, "and the heap is shot of it")
end

function t.a_crit_keeps_it_down()
  -- the killing blow is a crit: no heap
  local g, gb = room()
  gb.hp = 1
  g.perks = {}
  local stat = g.stat
  g.stat = function(self, name, e)
    if name == "crit" and e == nil or (name == "crit" and e == self.player) then return 100 end
    if name == "accuracy" and (e == nil or e == self.player) then return 50 end
    return stat(self, name, e)
  end
  g:attack(g.player, gb)
  eq(#g.monsters, 0, "crushed for good")
end

function t.the_duellists_opening_keeps_it_down()
  local g, gb = room()
  g.background = "duellist"
  local groove = g:bgMod("groove")
  assert(groove > 0, "the Duellist has a rhythm")
  g.player.groove, g.player.grooveFoe = groove - 1, gb
  gb.hp = 1
  local stat = g.stat
  g.stat = function(self, name, e)
    if name == "crit" and (e == nil or e == self.player) then return 0 end
    if name == "accuracy" and (e == nil or e == self.player) then return 50 end
    return stat(self, name, e)
  end
  g:attack(g.player, gb)
  eq(#g.monsters, 0, "the opening finishes it")
end

function t.a_heap_cannot_be_stunned_or_poisoned()
  local g, gb = room()
  gb.hp = 0
  g:killMonster(gb)
  eq(g:inflict(gb, "stun", 1), false)
  eq(g:inflict(gb, "poison", 3, 1, "test"), false)
end

function t.examine_explains_it()
  local g, gb = room()
  local function has(list, s)
    for _, l in ipairs(list) do if l:find(s, 1, true) then return true end end
    return false
  end
  assert(has(Examine.traits(gb), "Gets up again once"))
  assert(has(Examine.traits(gb), "Fire or a crit"))
  gb.hp = 0
  g:killMonster(gb)
  local tr = Examine.traits(gb)
  assert(has(tr, "One blow scatters it"))
  assert(has(tr, "Gets up again in 3 turns"))
end

function t.a_heap_survives_a_save()
  local g, gb = room()
  gb.hp = 0
  g:killMonster(gb)
  local g2 = assert(Game.deserialize(g:serialize()))
  local m = g2.monsters[1]
  eq(m.heap, gb.heap); eq(m.sprite, "bone_heap")
  eq(m.def, Entities.byId.grudgebones, "same definition")
end

return t
