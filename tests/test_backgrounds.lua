-- Hero backgrounds (src/core/backgrounds.lua, Game.new(seed, background))

local Game = require("src.core.game")
local Map = require("src.core.map")
local Items = require("src.core.items")
local Entities = require("src.core.entities")
local Backgrounds = require("src.core.backgrounds")
local Skip = require("src.core.skip")
local Sprites = require("src.ui.sprites")

local T = Map.T
local t = {}

local function eq(a, b, msg)
  if a ~= b then error((msg or "values differ") .. ": " .. tostring(a) .. " ~= " .. tostring(b), 2) end
end

local function count(g, id)
  for _, e in ipairs(g.player.inventory) do if e.id == id then return e.count end end
  return 0
end

function t.every_background_is_complete()
  eq(#Backgrounds.ORDER, 3)
  for _, id in ipairs(Backgrounds.ORDER) do
    local d = Backgrounds.defs[id]
    assert(d and d.name and d.tagline and d.good and d.bad, id .. " has its words")
    assert(Sprites.data[d.sprite], id .. " has a sprite")
    assert(Items.defs[d.weapon], id .. " has a weapon")
    for _, e in ipairs(d.kit or {}) do assert(Items.defs[e[1]], id .. " kit item " .. e[1]) end
    for _, l in ipairs(d.good) do assert(#l <= 60, "fits a card: " .. l) end
    if d.intro then assert(#d.intro <= 120, "Pell's intro fits") end
  end
  assert(Backgrounds.defs[Backgrounds.DEFAULT], "the default exists")
end

function t.the_default_is_the_duellist()
  local g = Game.new(1)
  eq(g.background, "duellist")
  eq(g.player.weapon.id, "cudgel")
  eq(count(g, "throwing_knife"), 2)
  eq(g.player.maxHp, 20)
  eq(Game.new(1, "no such thing").background, "duellist", "an unknown id falls back")
end

function t.sellsword_is_tougher_and_carries_no_knives()
  local g = Game.new(1, "sellsword")
  eq(g.player.weapon.id, "short_sword")
  eq(g.player.maxHp, 25); eq(g.player.hp, 25)
  eq(g:stat("defence"), 0)
  eq(count(g, "throwing_knife"), 0)
  eq(g:bgMod("groove"), 0, "no groove")
end

function t.lamplighter_brings_oil_not_knives()
  local g = Game.new(4, "lamplighter")
  eq(count(g, "oil_flask"), 1)
  eq(count(g, "potion"), 1, "(without it, 1 in 28 died on floor 1)")
  eq(count(g, "throwing_knife"), 0)
end

function t.lamplighter_sees_further_and_burns_longer()
  local a, b = Game.new(4), Game.new(4, "lamplighter")
  eq(b.floorTimer, a.floorTimer + 75, "a longer torch")
  eq(b.player.maxHp, 15, "and frailer"); eq(b.player.hp, 15)
  eq(count(b, "oil_flask"), 1)
  local seenA, seenB = 0, 0
  for i = 1, a.map.w * a.map.h do
    if a.map.visible[i] then seenA = seenA + 1 end
    if b.map.visible[i] then seenB = seenB + 1 end
  end
  assert(seenB >= seenA, "sees at least as much from the same start")
  eq(b:bgMod("sight"), 2)
end

local function duel(background)
  local g = Game.new(5, background)
  local map = Map.new(8, 5)
  for y = 2, 4 do for x = 2, 7 do map:set(x, y, T.FLOOR) end end
  g.map, g.monsters, g.items = map, {}, {}
  g.player.x, g.player.y = 3, 3
  g.player.base.crit = 0
  local m = Entities.monster(Entities.byId.cave_troll, 4, 3, 9)
  m.hp, m.maxHp = 999, 999
  g.monsters = { m }
  g:updateFOV()
  return g, m
end

function t.the_fourth_hit_in_a_row_finds_an_opening()
  local g, m = duel("duellist")
  g.player.buffs.test = { stat = "accuracy", amount = 50, turns = 99 }
  local beats = 0
  for k = 1, 8 do
    local before = #g.events
    g:attack(g.player, m)
    for i = before + 1, #g.events do if g.events[i].name == "beat" then beats = beats + 1 end end
    if k == 4 then eq(beats, 1, "on the 4th") end
  end
  eq(beats, 2, "and the 8th")
  -- a miss breaks the rhythm
  g.player.groove = 3
  g.player.buffs.test = { stat = "accuracy", amount = -50, turns = 99 }
  g:attack(g.player, m)
  eq(g.player.groove, 0, "a miss resets it")
end

function t.the_beat_hits_hard_but_never_stuns()
  local g, m = duel("duellist")
  g.player.weapon = Items.create("flanged_mace")
  g.player.buffs.test = { stat = "accuracy", amount = 50, turns = 99 }
  for _ = 1, 4 do g:attack(g.player, m) end
  eq(require("src.core.status").has(m, "stun"), false, "a crit from the rhythm alone doesn't stun")
end

function t.the_rhythm_is_for_one_foe()
  local g, m = duel("duellist")
  local m2 = Entities.monster(Entities.byId.cave_troll, 3, 2, 9)
  m2.hp, m2.maxHp = 999, 999
  g.monsters[2] = m2
  g.player.buffs.test = { stat = "accuracy", amount = 50, turns = 99 }
  local function beats(target, n)
    local c = 0
    for _ = 1, n do
      local before = #g.events
      g:attack(g.player, target)
      for i = before + 1, #g.events do if g.events[i].name == "beat" then c = c + 1 end end
    end
    return c
  end
  eq(beats(m, 3), 0, "three on the troll")
  eq(beats(m2, 1), 0, "turning to another foe starts again")
  eq(g.player.groove, 1)
  eq(beats(m2, 3), 1, "four on the second one")
end

function t.the_opening_multiplies_the_hit()
  local g, m = duel("duellist")
  g.player.buffs.test = { stat = "accuracy", amount = 50, turns = 99 }
  g.damageRange = function() return 10, 10 end
  g.armorOf = function() return 0 end
  local hits = {}
  for k = 1, 4 do
    local before = m.hp
    g:attack(g.player, m)
    hits[k] = before - m.hp
  end
  eq(hits[3], 10, "an ordinary hit")
  local mult = Backgrounds.defs.duellist.opening
  eq(hits[4], math.floor(10 * mult + 0.5), "the opening")
  assert(mult > 1, "an opening is worth having")
end

function t.no_groove_for_the_others()
  local g, m = duel("sellsword")
  g.player.buffs.test = { stat = "accuracy", amount = 50, turns = 99 }
  for _ = 1, 8 do g:attack(g.player, m) end
  for _, ev in ipairs(g.events) do assert(ev.name ~= "beat", "only the duellist keeps the rhythm") end
end

function t.the_background_survives_a_save_and_a_skip()
  local g = Game.new(3, "lamplighter")
  local g2 = assert(Game.deserialize(g:serialize()))
  eq(g2.background, "lamplighter")
  local job = Skip.new(3, 2, "sellsword")
  eq(job.game.background, "sellsword")
end

return t
