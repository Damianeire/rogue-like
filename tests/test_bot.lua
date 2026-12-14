-- Benchmark bots: they must behave like their descriptions in CLAUDE.md / BACKLOG.md,
-- and the clever one must not cheat.

local Game = require("src.core.game")
local Map = require("src.core.map")
local Bot = require("src.core.bot")
local Items = require("src.core.items")
local Entities = require("src.core.entities")

local T = Map.T
local t = {}

local function eq(a, b, msg)
  if a ~= b then error((msg or "values differ") .. ": " .. tostring(a) .. " ~= " .. tostring(b), 2) end
end

-- A walled room (w x h inside) with the player at (px, py) and nothing else in it.
local function arena(w, h, px, py)
  local g = Game.new(1)
  local map = Map.new(w + 2, h + 2)
  for y = 2, h + 1 do for x = 2, w + 1 do map:set(x, y, T.FLOOR) end end
  g.map, g.monsters, g.items = map, {}, {}
  g.stairs = { x = w + 1, y = h + 1 }
  map:set(g.stairs.x, g.stairs.y, T.STAIRS)
  g.player.x, g.player.y = px, py
  g.player.inventory = {}
  g:updateFOV()
  return g
end

local function addMonster(g, id, x, y)
  local m = Entities.monster(Entities.byId[id], x, y, g.depth)
  m.awake = true
  g.monsters[#g.monsters + 1] = m
  return m
end

local function give(g, id, n)
  for _ = 1, n or 1 do g:addToInventory(Items.create(id)) end
end

function t.both_bot_kinds_exist_and_play_a_few_turns()
  for _, kind in ipairs(Bot.KINDS) do
    local g = Game.new(4)
    for _ = 1, 60 do
      if g.dead then break end
      Bot.step(g, kind)
    end
    assert(g.turn > 0, kind .. " never acted")
  end
end

function t.bots_are_deterministic()
  for _, kind in ipairs(Bot.KINDS) do
    local a, b = Game.new(77), Game.new(77)
    for _ = 1, 400 do
      if a.dead then break end
      Bot.step(a, kind); Bot.step(b, kind)
    end
    eq(a.turn, b.turn, kind .. " turn")
    eq(a.depth, b.depth, kind .. " depth")
    eq(a.player.hp, b.player.hp, kind .. " hp")
  end
end

function t.dumb_bot_charges_and_ignores_courage()
  local g = arena(10, 6, 3, 3)
  give(g, "courage")
  local m = addMonster(g, "mud_golem", 4, 3)
  local a = Bot.decide(g, "dumb")
  eq(a.type, "move"); eq(a.dx, 1); eq(a.dy, 0)
  m.x, m.y = 8, 3
  g:updateFOV()
  a = Bot.decide(g, "dumb")
  eq(a.type, "move", "walks at the monster")
  eq(a.dx, 1, "towards it")
end

function t.dumb_bot_takes_stairs_as_soon_as_it_is_on_them()
  local g = arena(10, 6, 11, 7)  -- standing on the stairs, fresh floor, loot unopened
  give(g, "battle_axe")
  eq(Bot.decide(g, "dumb").type, "interact")
end

function t.dumb_bot_only_drinks_when_nearly_dead()
  local g = arena(10, 6, 3, 3)
  give(g, "potion")
  addMonster(g, "giant_rat", 4, 3)
  g.player.hp = math.floor(g.player.maxHp * 0.4)
  eq(Bot.decide(g, "dumb").type, "move", "keeps swinging at 40%")
  g.player.hp = 2
  eq(Bot.decide(g, "dumb").type, "use", "drinks when nearly dead")
end

function t.clever_bot_drinks_before_dying()
  local g = arena(10, 6, 3, 3)
  give(g, "potion", 2)
  addMonster(g, "goblin", 4, 3)
  g.player.hp = 5
  local a = Bot.decide(g, "clever")
  eq(a.type, "use")
  eq(g.player.inventory[a.index].id, "potion")
end

function t.clever_bot_escapes_down_the_stairs_when_losing()
  local g = arena(10, 6, 11, 7)
  addMonster(g, "cave_troll", 10, 7)
  addMonster(g, "cave_troll", 11, 6)
  g.player.hp = 9
  eq(Bot.decide(g, "clever").type, "interact")
end

function t.clever_bot_uses_coupon_when_fight_is_hopeless()
  local g = arena(10, 6, 3, 3)
  give(g, "teleport_scroll")
  addMonster(g, "cave_troll", 4, 3)
  addMonster(g, "cave_troll", 3, 4)
  g.player.hp = 8
  local a = Bot.decide(g, "clever")
  eq(a.type, "use")
  eq(g.player.inventory[a.index].id, "teleport_scroll")
end

function t.clever_bot_saves_courage_for_tough_monsters()
  local g = arena(10, 6, 3, 3)
  give(g, "courage")
  local rat = addMonster(g, "giant_rat", 4, 3)
  eq(Bot.decide(g, "clever").type, "move", "no courage for a rat")
  rat.hp = 0
  g.monsters = {}
  addMonster(g, "cave_troll", 4, 3)
  local a = Bot.decide(g, "clever")
  eq(a.type, "use", "courage for a troll")
  eq(g.player.inventory[a.index].id, "courage")
end

function t.clever_bot_waits_for_an_approaching_monster()
  local g = arena(10, 6, 3, 3)
  addMonster(g, "goblin", 6, 3)  -- 3 tiles away
  eq(Bot.decide(g, "clever").type, "wait", "lets it come to get the first hit")
end

function t.clever_bot_equips_upgrades_when_quiet()
  local g = arena(10, 6, 3, 3)
  give(g, "battle_axe")
  local a = Bot.decide(g, "clever")
  eq(a.type, "use")
  eq(g.player.inventory[a.index].id, "battle_axe")
end

function t.clever_bot_does_not_walk_to_unseen_stairs()
  -- two rooms joined by a corridor; the stairs are in the far room, out of sight
  local g = Game.new(1)
  local map = Map.new(40, 9)
  for y = 2, 8 do for x = 2, 8 do map:set(x, y, T.FLOOR) end end
  for x = 9, 30 do map:set(x, 5, T.FLOOR) end
  for y = 2, 8 do for x = 31, 39 do map:set(x, y, T.FLOOR) end end
  map:set(38, 7, T.STAIRS)
  g.map, g.monsters, g.items = map, {}, {}
  g.stairs = { x = 38, y = 7 }
  g.player.x, g.player.y = 4, 5
  g.player.inventory = {}
  g.floorTimer = 5           -- it wants to leave, but doesn't know where the exit is
  g:updateFOV()
  assert(not map:isSeen(38, 7), "stairs start unseen")
  local a = Bot.decide(g, "clever")
  eq(a.type, "move", "explores")
  -- exploring heads for the unexplored corridor, which happens to lead to the stairs, but it
  -- must never use the stairs position itself: with the corridor walled off it can only wait
  map:set(9, 5, T.WALL)
  g:updateFOV()
  local tries = 0
  local acted = Bot.decide(g, "clever")
  while acted.type == "move" and tries < 50 do
    g:playerAction(acted)
    acted = Bot.decide(g, "clever")
    tries = tries + 1
  end
  eq(acted.type, "wait", "no route through unseen tiles")
end

function t.clever_bot_does_not_back_away_from_shooters()
  local g = arena(10, 7, 5, 4)
  g.depth = 5
  addMonster(g, "skeleton_archer", 6, 4)
  addMonster(g, "skeleton_archer", 5, 5)
  g:updateFOV()
  local a = Bot.decide(g, "clever")
  eq(a.type, "move")
  local tx, ty = g.player.x + a.dx, g.player.y + a.dy
  assert(g:monsterAt(tx, ty), "attacks one of them rather than retreating")
end

function t.clever_bot_goes_after_a_shooter_instead_of_waiting()
  local g = arena(10, 5, 3, 3)
  g.depth = 5
  local m = addMonster(g, "skeleton_archer", 6, 3)
  g:updateFOV()
  local a = Bot.decide(g, "clever")
  eq(a.type, "move", "doesn't stand still to be photographed")
  eq(a.dx, 1)
end

return t
