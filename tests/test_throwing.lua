-- Throwing knives and oil flasks (src/core/throwing.lua, Game:throw)

local Game = require("src.core.game")
local Map = require("src.core.map")
local Items = require("src.core.items")
local Entities = require("src.core.entities")
local Throwing = require("src.core.throwing")
local Save = require("src.core.save")

local T = Map.T
local t = {}

local function eq(a, b, msg)
  if a ~= b then error((msg or "values differ") .. ": " .. tostring(a) .. " ~= " .. tostring(b), 2) end
end

-- An open room (w x h inside) with the hero at (px, py) and the given pack.
local function arena(w, h, px, py)
  local g = Game.new(5)
  g.depth = 3
  local map = Map.new(w + 2, h + 2)
  for y = 2, h + 1 do for x = 2, w + 1 do map:set(x, y, T.FLOOR) end end
  g.map, g.monsters, g.items, g.merchant = map, {}, {}, nil
  g.player.x, g.player.y = px, py
  g.player.hp, g.player.maxHp = 50, 50
  g.player.inventory = {}
  g:updateFOV()
  return g
end

local function addMonster(g, id, x, y, hp)
  local m = Entities.monster(Entities.byId[id], x, y, g.depth)
  m.awake = true
  if hp then m.hp, m.maxHp = hp, hp end
  g.monsters[#g.monsters + 1] = m
  return m
end

local function give(g, id, n)
  local it = Items.create(id)
  it.count = n or 1
  return g:addToInventory(it)
end

local function packCount(g, id)
  for _, e in ipairs(g.player.inventory) do if e.id == id then return e.count end end
  return 0
end

function t.lines_run_from_the_hero_to_the_target()
  local line, n = Throwing.line(2, 2, 6, 2)
  eq(n, 4)
  eq(line[1], 3); eq(line[2], 2); eq(line[7], 6); eq(line[8], 2)
  line, n = Throwing.line(2, 2, 5, 5)
  eq(n, 3, "diagonal")
  eq(line[5], 5); eq(line[6], 5)
  line, n = Throwing.line(4, 4, 1, 6)
  eq(line[2 * n - 1], 1); eq(line[2 * n], 6)
  -- every step moves at most one tile on each axis
  local px, py = 4, 4
  for k = 1, n do
    assert(math.abs(line[2 * k - 1] - px) <= 1 and math.abs(line[2 * k] - py) <= 1, "a gap in the line")
    px, py = line[2 * k - 1], line[2 * k]
  end
end

function t.the_hero_starts_with_two_knives()
  local g = Game.new(3)
  eq(packCount(g, "throwing_knife"), 2)
end

function t.targets_are_in_view_in_range_and_in_a_clear_line()
  local g = arena(12, 5, 2, 4)
  local near = addMonster(g, "goblin", 4, 4)
  local far = addMonster(g, "goblin", 12, 4)       -- 10 tiles: out of a knife's range (6)
  local list = Throwing.targets(g, Items.defs.throwing_knife)
  eq(#list, 1)
  eq(list[1].monster, near)
  -- a wall between: no target
  g.map:set(3, 4, T.WALL)
  g:updateFOV()
  list = Throwing.targets(g, Items.defs.throwing_knife)
  for _, e in ipairs(list) do assert(e.monster ~= near, "a wall is in the way") end
  assert(far)
end

function t.the_first_monster_in_line_takes_the_hit()
  local g = arena(10, 3, 2, 3)
  local front = addMonster(g, "goblin", 4, 3)
  local back = addMonster(g, "goblin", 6, 3)
  local list = Throwing.targets(g, Items.defs.throwing_knife)
  eq(#list, 2)
  eq(list[2].monster, back)
  eq(list[2].hits, front, "the one in front is in the way")
end

function t.a_knife_hits_lands_and_can_be_fetched_back()
  local g = arena(10, 3, 2, 3)
  local m = addMonster(g, "goblin", 5, 3, 200)
  give(g, "throwing_knife", 3)
  local hits, landed = 0, 0
  for _ = 1, 40 do
    g.items = {}
    g.player.inventory = {}
    give(g, "throwing_knife", 3)
    m.x, m.y, m.hp = 5, 3, 200
    g.player.x, g.player.y = 2, 3
    g:updateFOV()
    local before = m.hp
    assert(g:playerAction({ type = "throw", index = 1, x = 5, y = 3 }), "a throw takes a turn")
    eq(packCount(g, "throwing_knife"), 2, "one knife left the pack")
    if m.hp < before then hits = hits + 1 end
    if #g.items > 0 then
      landed = landed + 1
      eq(g.items[1].id, "throwing_knife")
    end
  end
  assert(hits >= 20, "knives mostly hit: " .. hits)
  assert(landed >= 20 and landed < 40, "most knives land to be fetched, some snap: " .. landed)
end

function t.a_knife_adds_the_heros_attack()
  local g = arena(10, 3, 2, 3)
  local lo, hi = g:throwDamage(Items.defs.throwing_knife)
  local atk = g:stat("attack")
  eq(lo, 2 + atk); eq(hi, 5 + atk)
  local flo, fhi = g:throwDamage(Items.defs.oil_flask)
  eq(flo, 4); eq(fhi, 8)
end

function t.a_kill_by_knife_counts_and_earns_point_taken()
  local g = arena(10, 3, 2, 3)
  local m = addMonster(g, "goblin", 5, 3, 1)
  m.eva = -50                                       -- can't miss
  give(g, "throwing_knife", 1)
  g:playerAction({ type = "throw", index = 1, x = 5, y = 3 })
  eq(#g.monsters, 0, "dead")
  eq(g.stats.kills, 1)
  assert(g.achievements.unlocked.point_taken, "feat")
end

function t.no_throw_without_a_target_or_with_a_wall_in_the_way()
  local g = arena(10, 3, 2, 3)
  give(g, "throwing_knife", 2)
  assert(not g:playerAction({ type = "throw", index = 1, x = 6, y = 3 }), "nobody there")
  local m = addMonster(g, "goblin", 6, 3)
  g.map:set(4, 3, T.WALL)
  g.map:set(4, 2, T.WALL); g.map:set(4, 4, T.WALL)
  g:updateFOV()
  assert(not g:playerAction({ type = "throw", index = 1, x = m.x, y = m.y }), "wall in the way")
  eq(packCount(g, "throwing_knife"), 2, "nothing thrown")
  -- not a throwable
  give(g, "potion", 1)
  assert(not g:throwTargets(2))
end

function t.an_oil_flask_burns_the_target_and_splashes_its_neighbours()
  local g = arena(10, 6, 2, 3)
  local a = addMonster(g, "goblin", 6, 3, 100)
  local b = addMonster(g, "goblin", 7, 4, 100)       -- diagonal neighbour: splashed
  local c = addMonster(g, "goblin", 9, 3, 100)       -- too far: untouched
  a.armor = 20                                        -- oil ignores armour
  give(g, "oil_flask", 1)
  assert(g:playerAction({ type = "throw", index = 1, x = 6, y = 3 }))
  assert(a.hp <= 96 and a.hp >= 92, "4-8 on the target, armour or not: " .. a.hp)
  assert(b.hp <= 98 and b.hp >= 96, "2-4 splash: " .. b.hp)
  eq(c.hp, 100, "out of the splash")
  eq(packCount(g, "oil_flask"), 0, "it shatters")
  eq(#g.items, 0, "nothing to fetch back")
  eq(g.player.hp, 50 - 0, "the hero was well clear")
end

function t.a_flask_at_close_quarters_splashes_the_hero_too()
  local g = arena(10, 3, 2, 3)
  addMonster(g, "goblin", 3, 3, 100)
  give(g, "oil_flask", 1)
  local list = g:throwTargets(1)
  eq(#list, 1)
  assert(Throwing.heroInSplash(g, 3, 3), "the aim screen warns about this")
  g:playerAction({ type = "throw", index = 1, x = 3, y = 3 })
  assert(g.player.hp < 50, "the hero got splashed")
  assert(g.player.hp >= 46 - 4, "by the splash, not the full burst")
end

function t.floors_have_throwables_on_their_own_dice()
  local found, flasks = 0, 0
  for seed = 1, 40 do
    local g = Game.new(seed)
    for depth = 1, 5 do
      if depth > 1 then g:newFloor(depth) end
      for _, it in ipairs(g.items) do
        if Throwing.isThrowable(it) then
          found = found + 1
          if it.id == "oil_flask" then
            flasks = flasks + 1
            assert(depth >= Throwing.FLASK_FROM, "no flasks before floor " .. Throwing.FLASK_FROM)
          end
          assert(g.map:get(it.x, it.y) == T.FLOOR, "on the floor")
          assert(it.count >= 1)
        end
      end
    end
  end
  assert(found >= 70 and found <= 150, "about every other floor: " .. found)
  assert(flasks >= 5, "some flasks: " .. flasks)
  -- the same seed always gets the same stack, and it doesn't touch the game's dice
  local s1 = Throwing.floorStack(9, 4, { { 3, 3 }, { 4, 4 } }, function() return true end)
  local s2 = Throwing.floorStack(9, 4, { { 3, 3 }, { 4, 4 } }, function() return true end)
  eq(s1 and s1.id, s2 and s2.id)
end

function t.throwables_never_come_from_the_ordinary_item_pool()
  local g = Game.new(1)
  for _ = 1, 2000 do
    local it = Items.random(g.rng, 8)
    assert(not Throwing.isThrowable(it), "throwables have their own roll")
  end
end

function t.the_clever_bot_throws_knives_and_saves_flasks_for_the_worthy()
  local Bot = require("src.core.bot")
  local g = arena(10, 5, 2, 3)
  local m = addMonster(g, "giant_rat", 6, 3)
  give(g, "oil_flask", 1)
  eq(Bot.throwChoice(g), nil, "no flask wasted on a rat, and no knives")
  give(g, "throwing_knife", 2)
  local c = Bot.throwChoice(g)
  assert(c and c.type == "throw" and c.x == m.x and c.y == m.y, "a knife at the rat")
  eq(g.player.inventory[c.index].id, "throwing_knife")
  -- a crowd: worth a flask
  addMonster(g, "giant_rat", 7, 3)
  addMonster(g, "giant_rat", 6, 4)
  c = Bot.throwChoice(g)
  eq(g.player.inventory[c.index].id, "oil_flask", "a flask at the crowd")
  -- but not when we'd be in the splash
  g.monsters = {}
  addMonster(g, "giant_rat", 3, 3); addMonster(g, "giant_rat", 4, 3); addMonster(g, "giant_rat", 3, 4)
  c = Bot.throwChoice(g)
  assert(c == nil or g.player.inventory[c.index].id ~= "oil_flask", "never splash ourselves")
  Bot.THROW = false
  eq(Bot.throwChoice(g), nil, "switched off for measuring")
  Bot.THROW = true
end

function t.a_thrown_knife_survives_save_and_load()
  local g = arena(10, 3, 2, 3)
  local m = addMonster(g, "goblin", 5, 3, 200)
  give(g, "throwing_knife", 2)
  g:playerAction({ type = "throw", index = 1, x = m.x, y = m.y })
  local g2 = assert(Game.deserialize(g:serialize()))
  eq(packCount(g2, "throwing_knife"), 1)
  assert(#g2.items == #g.items)
  assert(Save)
end

return t
