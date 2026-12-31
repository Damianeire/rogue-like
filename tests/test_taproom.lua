-- The Landlord's tables and stools: where they stand, and what happens when he charges one
-- (src/core/taproom.lua, Game:smashFurniture)

local Game = require("src.core.game")
local Map = require("src.core.map")
local Entities = require("src.core.entities")
local Examine = require("src.core.examine")
local Taproom = require("src.core.taproom")
local Bot = require("src.core.bot")
local Sprites = require("src.ui.sprites")

local t = {}

local function bar(seed)
  local g = Game.new(seed)
  g:newFloor(Entities.FINAL_DEPTH)
  return g
end

-- An empty 11 x 9 taproom with him on the left, one table two steps along, and the hero beyond it.
local function across(id)
  local g = bar(1)
  local map = Map.new(30, 30)
  for y = 5, 13 do for x = 5, 15 do map:set(x, y, Map.T.FLOOR) end end
  g.map = map
  local b, p = g.boss, g.player
  g.monsters, g.items, g.traps, g.merchant = { b }, {}, {}, nil
  g.furniture = { { x = 9, y = 9, id = id or "table" } }
  map:block(9, 9)
  b.x, b.y, p.x, p.y = 8, 9, 10, 9
  b.awake, b.cooldown, b.energy = true, 0, 0
  p.base.maxHp = 500
  g:refreshStats()
  p.hp = p.maxHp
  g:updateFOV()
  return g, b, p
end

local function count(g, name)
  local n = 0
  for _, ev in ipairs(g.events) do if ev.name == name then n = n + 1 end end
  return n
end

function t.tables_only_on_the_landlords_floor()
  local sets = 0
  for seed = 1, 60 do
    local g = Game.new(seed)
    assert(g.furniture == nil)
    g:newFloor(3)
    assert(g.furniture == nil, "another boss's floor")
    g:newFloor(Entities.FINAL_DEPTH)
    assert(g.furniture)
    local tables = 0
    for _, f in ipairs(g.furniture) do if f.id == "table" then tables = tables + 1 end end
    assert(tables <= Taproom.MAX_SETS)
    if tables > 0 then sets = sets + 1 end
    g:newFloor(Entities.FINAL_DEPTH + 1)
    assert(g.furniture == nil, "and gone again below")
  end
  assert(sets >= 55, "nearly every taproom has a table: " .. sets)
end

function t.furniture_stands_clear_of_everything_and_never_walls_you_off()
  for seed = 1, 80 do
    local g = bar(seed)
    local map, r = g.map, g:taproom()
    for _, f in ipairs(g.furniture) do
      assert(f.x > r.x and f.x < r.x + r.w - 1 and f.y > r.y and f.y < r.y + r.h - 1, "off the walls")
      assert(map:get(f.x, f.y) == Map.T.FLOOR and not map:isWalkable(f.x, f.y) and not map:blocksSight(f.x, f.y))
      assert(not g:monsterAt(f.x, f.y) and not g:hasItemAt(f.x, f.y) and not g:trapAt(f.x, f.y))
      assert(Sprites.data[Taproom.defs[f.id].sprite])
    end
    -- every walkable tile can still be reached from where you arrive
    local dist = map:distances(g.player.x, g.player.y)
    for y = r.y, r.y + r.h - 1 do
      for x = r.x, r.x + r.w - 1 do
        assert(not map:isWalkable(x, y) or dist[map:idx(x, y)], "cut off, seed " .. seed)
      end
    end
  end
end

function t.the_same_seed_lays_the_same_tables()
  local a, b = bar(5).furniture, bar(5).furniture
  assert(#a == #b)
  for i, f in ipairs(a) do assert(f.x == b[i].x and f.y == b[i].y and f.id == b[i].id) end
end

function t.you_cannot_walk_through_a_table()
  local g, _, p = across()
  local turn = g.turn
  assert(not g:playerAction({ type = "move", dx = -1, dy = 0 }))
  assert(p.x == 10 and g.turn == turn, "and trying costs nothing")
end

function t.he_charges_into_the_table_not_into_you()
  for _, id in ipairs({ "table", "stool" }) do
    local g, b, p = across(id)
    local hp = p.hp
    assert(g:bossCharge(b))
    assert(p.hp == hp and b.x == 9 and b.y == 9, "stopped where it stood")
    assert(b.dazed == Taproom.DAZE and g.furniture[1].broken and g.map:isWalkable(9, 9))
    assert(count(g, "smash") == 1 and g.achievements.unlocked.bar_bill)
    assert(Examine.traits(b)[1]:find("Dazed"))
  end
end

function t.the_daze_costs_him_his_next_turn()
  local g, b, p = across()
  g:bossCharge(b)
  b.cooldown = 9
  local hp = p.hp
  for _ = 1, Taproom.DAZE do g:monsterAct(b) end
  assert(p.hp == hp and not b.dazed and b.x == 9, "stands there")
  local misses = count(g, "miss")
  g:monsterAct(b)
  assert(p.hp < hp or count(g, "miss") > misses, "then swings as usual")
end

function t.in_his_last_phase_he_still_falls_for_it()
  local g, b, p = across()
  b.hp, b.phase = math.floor(b.maxHp * 0.3), 3
  local hp = p.hp
  assert(g:bossMove(b))
  assert(count(g, "smash") == 1 and p.hp == hp and not p.status, "through the table, not a shout")
  -- but with no run at you (diagonally off), he shouts
  g, b, p = across()
  b.hp, b.phase = math.floor(b.maxHp * 0.3), 3
  p.x, p.y = 10, 11
  g:updateFOV()
  assert(g:bossMove(b))
  assert(count(g, "smash") == 0 and g.Status.has(p, "stun"))
end

function t.the_careful_bot_gets_behind_a_table()
  local g, b, p = across()
  assert(Bot.behindTable(g).type == "wait", "already behind it")
  p.x, p.y = 9, 10                       -- a step from the far side of it, and from him
  g:updateFOV()
  assert(Bot.behindTable(g).type == "move")
  b.cooldown = 9
  assert(Bot.behindTable(g) == nil, "no hurry")
  b.cooldown = 0
  g.furniture[1].broken = true
  g.map:unblock(9, 9)
  assert(Bot.behindTable(g) == nil, "nothing to hide behind")
end

function t.a_broken_table_stops_nobody()
  local g, b, p = across()
  g.furniture[1].broken = true
  g.map:unblock(9, 9)
  assert(g:furnitureAt(9, 9) == nil and g:bossCharge(b))
  assert(b.x == 9 and not b.dazed and count(g, "smash") == 0 and p.x == 10)
end

function t.anything_else_in_the_way_still_stops_a_charge()
  local g, b = across()
  g.furniture = {}                      -- (the tile is blocked, but not by furniture)
  assert(not g:bossCharge(b) and b.x == 8)
end

function t.tables_survive_a_save()
  local g, b = across()
  g:bossCharge(b)
  local h = assert(Game.deserialize(g:serialize()))
  assert(h.furniture[1].broken and h.boss.dazed == Taproom.DAZE and h.map:isWalkable(9, 9))
end

function t.a_save_from_before_the_furniture_loads()
  local g = bar(3)
  for _, f in ipairs(g.furniture) do g.map:unblock(f.x, f.y) end
  g.furniture = nil
  local h = assert(Game.deserialize(g:serialize()))
  assert(h:furnitureAt(5, 5) == nil and #Examine.targets(h) >= 0)
  for _ = 1, 20 do Bot.step(h, "clever") end
end

function t.you_can_look_at_a_table()
  local g = across()
  local n = 0
  for _, e in ipairs(Examine.targets(g)) do if e.kind == "furniture" then n = n + 1 end end
  assert(n == 1)
  -- and he comes with a hint about them
  assert(table.concat(Examine.traits(g.boss), "\n"):find("table"))
end

return t
