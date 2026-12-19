-- The Quiverjelly: struck and not killed, it splits in two (Game:split)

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
  return g
end

local function jelly(g, x, y, hp)
  local m = Entities.monster(Entities.byId.quiverjelly, x, y, g.depth)
  m.awake = true
  if hp then m.hp, m.maxHp = hp, hp end
  g.monsters[#g.monsters + 1] = m
  return m
end

local function totalHp(g)
  local n = 0
  for _, m in ipairs(g.monsters) do n = n + m.hp end
  return n
end

function t.quiverjellies_live_on_the_middle_floors()
  local d = Entities.byId.quiverjelly
  assert(d and d.splits, "a splitter")
  assert(d.minDepth >= 6 and d.maxDepth <= 12, "floors 6 to 12")
end

function t.a_split_halves_the_hp_onto_a_free_tile_beside_it()
  local g = arena(8, 5, 2, 3)
  local m = jelly(g, 4, 3, 20)
  local xp = m.xp
  local o = assert(g:split(m), "it split")
  eq(o.xp, math.ceil(xp / 2), "each half is worth half the XP")
  eq(m.xp, o.xp)
  eq(#g.monsters, 2)
  eq(m.hp + o.hp, 20, "HP is shared, not made")
  eq(m.hp, 10); eq(o.hp, 10)
  assert(math.abs(o.x - m.x) <= 1 and math.abs(o.y - m.y) <= 1, "right beside it")
  assert(not (o.x == g.player.x and o.y == g.player.y), "not on the hero")
  assert(o.awake, "and angry")
end

function t.too_small_or_boxed_in_it_cannot_split()
  local g = arena(8, 5, 2, 3)
  local m = jelly(g, 4, 3, Game.SPLIT_MIN - 1)
  eq(g:split(m), nil, "too small")
  -- a one-tile cell: nowhere for the other half to go
  local g2 = arena(1, 1, 5, 5)
  g2.player.x, g2.player.y = 1, 1
  local m2 = jelly(g2, 2, 2, 30)
  eq(g2:split(m2), nil, "no room")
  eq(m2.hp, 30, "and nothing lost")
end

function t.a_hit_that_leaves_it_standing_splits_it()
  local g = arena(8, 5, 3, 3)
  local m = jelly(g, 4, 3, 60)
  m.eva = -50
  g:attack(g.player, m)
  eq(#g.monsters, 2, "two of them now")
  assert(totalHp(g) < 60, "and the hit counted")
  -- a killing blow doesn't split
  local g2 = arena(8, 5, 3, 3)
  local m2 = jelly(g2, 4, 3, 1)
  m2.eva = -50
  g2:attack(g2.player, m2)
  eq(#g2.monsters, 0)
end

function t.fire_stops_it_splitting()
  local g = arena(10, 5, 2, 3)
  local m = jelly(g, 6, 3, 60)
  local f = Items.create("oil_flask")
  g:addToInventory(f)
  g:playerAction({ type = "throw", index = 1, x = 6, y = 3 })
  eq(#g.monsters, 1, "burnt, not split")
  assert(m.hp < 60)
end

function t.examine_warns_about_it()
  local m = Entities.monster(Entities.byId.quiverjelly, 1, 1, 7)
  local found = false
  for _, s in ipairs(Examine.traits(m)) do if s:find("Splits") then found = true end end
  assert(found)
end

return t
