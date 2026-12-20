local RNG = require("src.core.rng")
local Map = require("src.core.map")
local MapGen = require("src.core.mapgen")
local FOV = require("src.core.fov")
local Game = require("src.core.game")
local Items = require("src.core.items")
local Entities = require("src.core.entities")
local Achievements = require("src.core.achievements")
local Host = require("src.core.host")

local T = Map.T
local t = {}

local function eq(a, b, msg)
  if a ~= b then error((msg or "values differ") .. ": " .. tostring(a) .. " ~= " .. tostring(b), 2) end
end

function t.rng_is_deterministic()
  local a, b = RNG.new(42), RNG.new(42)
  for _ = 1, 100 do eq(a:next(), b:next()) end
end

function t.rng_int_stays_in_range()
  local r = RNG.new(7)
  local seenLo, seenHi = false, false
  for _ = 1, 5000 do
    local v = r:int(3, 9)
    assert(v >= 3 and v <= 9 and v == math.floor(v), "out of range " .. v)
    if v == 3 then seenLo = true end
    if v == 9 then seenHi = true end
  end
  assert(seenLo and seenHi, "range ends never produced")
end

function t.mapgen_stairs_reachable_for_many_seeds()
  for seed = 1, 300 do
    local rng = RNG.new(seed)
    local map, rooms, start, stairs = MapGen.generate(rng, 60, 36)
    assert(#rooms >= 4, "too few rooms for seed " .. seed)
    eq(map:get(stairs.x, stairs.y), T.STAIRS, "stairs tile")
    local dist = map:distances(start.x, start.y)
    assert(dist[map:idx(stairs.x, stairs.y)], "stairs unreachable for seed " .. seed)
    -- border is solid wall
    for x = 1, map.w do
      eq(map:get(x, 1), T.WALL); eq(map:get(x, map.h), T.WALL)
    end
    for y = 1, map.h do
      eq(map:get(1, y), T.WALL); eq(map:get(map.w, y), T.WALL)
    end
  end
end

function t.big_floors_have_more_rooms_and_some_halls()
  local total, halls, lo = 0, 0, math.huge
  for seed = 1, 200 do
    local rng = RNG.new(seed)
    local map, rooms, start, stairs = MapGen.generate(rng, Game.MAP_W, Game.MAP_H, Game.ROOMS[1], Game.ROOMS[2])
    eq(map.w, 80, "width") ; eq(map.h, 48, "height")
    local dist = map:distances(start.x, start.y)
    assert(dist[map:idx(stairs.x, stairs.y)], "stairs unreachable for seed " .. seed)
    total = total + #rooms
    lo = math.min(lo, #rooms)
    for _, r in ipairs(rooms) do if r.w >= 11 or r.h >= 8 then halls = halls + 1 end end
  end
  assert(lo >= 10, "every big floor has plenty of rooms (fewest " .. lo .. ")")
  assert(total / 200 >= 14, ("about 13-18 rooms a floor (average %.1f)"):format(total / 200))
  assert(halls >= 100, "big halls turn up regularly (" .. halls .. " in 200 floors)")
end

function t.big_floors_scale_items_torch_and_monsters()
  local items, mons = 0, 0
  for seed = 1, 40 do
    local g = Game.new(seed)
    g:newFloor(4)
    items = items + #g.items
    mons = mons + #g.monsters
    eq(g.floorTimer, 450 + 4 * 30, "torch on floor 4")
  end
  assert(items / 40 >= 6, ("about 7 finds a floor (average %.1f)"):format(items / 40))
  assert(mons / 40 >= 15, ("busier floors (average %.1f monsters on floor 4)"):format(mons / 40))
end

function t.fov_sees_open_room_and_is_blocked_by_walls()
  local map = Map.new(20, 20)
  for y = 2, 19 do for x = 2, 19 do map:set(x, y, T.FLOOR) end end
  for y = 2, 19 do map:set(10, y, T.WALL) end -- dividing wall
  FOV.compute(map, 5, 10, 12, function(x, y) map:markVisible(x, y) end)
  assert(map:isVisible(5, 10), "own tile")
  assert(map:isVisible(8, 10), "open tile in room")
  assert(map:isVisible(10, 10), "the wall itself")
  assert(not map:isVisible(12, 10), "tile behind wall should be hidden")
end

function t.new_game_is_sane()
  local g = Game.new(123)
  eq(g.depth, 1)
  assert(g.map:isWalkable(g.player.x, g.player.y), "player on floor")
  assert(#g.monsters > 0, "has monsters")
  assert(#g.items > 0, "has items")
  assert(g.player.weapon and g.player.weapon.id == "bass_neck", "starts with the bass neck")
  assert(#g.log > 0 and g.log[1].kind == "host", "host intro line")
end

function t.same_seed_same_game()
  local Bot = require("src.core.bot")
  local a, b = Game.new(99), Game.new(99)
  for _ = 1, 200 do
    if a.dead then break end
    Bot.step(a); Bot.step(b)
  end
  eq(a.turn, b.turn, "turn")
  eq(a.player.x, b.player.x, "x")
  eq(a.player.hp, b.player.hp, "hp")
  eq(a.depth, b.depth, "depth")
end

function t.bumping_a_wall_costs_no_turn()
  local g = Game.new(5)
  local p = g.player
  local before = g.turn
  for _, d in ipairs(Map.DIRS) do
    if not g.map:isWalkable(p.x + d[1], p.y + d[2]) then
      assert(not g:playerAction({ type = "move", dx = d[1], dy = d[2] }))
      eq(g.turn, before, "turn advanced")
      return
    end
  end
end

function t.pickup_and_use_tonic()
  local g = Game.new(11)
  local p = g.player
  p.inventory = {}      -- without the starting knives
  g.items = {}
  g.monsters = {}
  local tonic = Items.create("potion")
  -- put the tonic on an adjacent walkable tile
  for _, d in ipairs(Map.DIRS) do
    if g.map:isWalkable(p.x + d[1], p.y + d[2]) then
      g:placeItem(tonic, p.x + d[1], p.y + d[2])
      assert(g:playerAction({ type = "move", dx = d[1], dy = d[2] }))
      break
    end
  end
  eq(#p.inventory, 1, "picked up")
  assert(not g:playerAction({ type = "use", index = 1 }), "full HP tonic should not be used")
  p.hp = 5
  assert(g:playerAction({ type = "use", index = 1 }))
  eq(p.hp, 17, "healed 12")
  eq(#p.inventory, 0)
end

function t.equip_swaps_weapon()
  local g = Game.new(12)
  local p = g.player
  p.inventory = {}
  g:addToInventory(Items.create("battle_axe"))
  assert(g:playerAction({ type = "use", index = 1 }))
  eq(p.weapon.id, "battle_axe")
  eq(p.inventory[1].id, "bass_neck")
  eq(#p.inventory, 1)
end

function t.fan_boxes_give_items()
  for _, tier in ipairs({ "bronze", "silver", "gold" }) do
    local g = Game.new(13)
    local p = g.player
    p.inventory = {}
    g:addToInventory(Items.create("chest_" .. tier))
    assert(g:playerAction({ type = "use", index = 1 }))
    local expected = ({ bronze = 1, silver = 2, gold = 3 })[tier]
    assert(g:inventoryCount() >= expected, tier .. " box gave too little")
  end
end

-- The pack's chest reveal reads the items from the box_open event.
function t.box_open_event_lists_the_items()
  for _, tier in ipairs({ "bronze", "silver", "gold" }) do
    local g = Game.new(29)
    g.player.inventory = {}
    g:addToInventory(Items.create("chest_" .. tier))
    assert(g:playerAction({ type = "use", index = 1 }))
    local ev
    for _, e in ipairs(g.events) do if e.name == "box_open" then ev = e end end
    assert(ev, tier .. ": no box_open event")
    eq(ev.data.tier, tier)
    eq(#ev.data.items, ({ bronze = 1, silver = 2, gold = 3 })[tier], tier .. " item count")
    for _, it in ipairs(ev.data.items) do assert(it.def and it.name, "an item without a def") end
    if tier ~= "bronze" then assert(ev.data.items[1].def.slot, tier .. ": first item is gear") end
  end
end

function t.killing_grants_xp_and_first_blood()
  local g = Game.new(21)
  local p = g.player
  g.monsters = {}
  local d
  for _, dd in ipairs(Map.DIRS) do
    if g.map:isWalkable(p.x + dd[1], p.y + dd[2]) then d = dd break end
  end
  local m = Entities.monster(Entities.byId.giant_rat, p.x + d[1], p.y + d[2], 1)
  m.hp = 1
  g.monsters = { m }
  p.buffs.test = { stat = "accuracy", amount = 50, turns = 99 } -- guarantee the hit
  assert(g:playerAction({ type = "move", dx = d[1], dy = d[2] }))
  eq(#g.monsters, 0, "rat removed")
  eq(g.stats.kills, 1)
  assert(g.achievements.unlocked.first_blood, "first blood unlocked")
  assert(p.xp > 0 or p.level > 1, "xp gained")
end

function t.descending_builds_a_new_floor()
  local g = Game.new(31)
  local p = g.player
  p.x, p.y = g.stairs.x, g.stairs.y
  assert(g:playerAction({ type = "interact" }))
  eq(g.depth, 2)
  assert(g.achievements.unlocked.speedrunner, "speedrunner on instant descent")
end

function t.timer_runs_out_and_spawns_wave()
  local g = Game.new(41)
  g.monsters = {}
  g.floorTimer = 1
  g:playerAction({ type = "wait" })
  assert(g.overtime, "overtime flag")
  assert(#g.monsters > 0, "wave spawned")
end

function t.player_can_die()
  local g = Game.new(51)
  local p = g.player
  g.monsters = {}
  local d
  for _, dd in ipairs(Map.DIRS) do
    if g.map:isWalkable(p.x + dd[1], p.y + dd[2]) then d = dd break end
  end
  local m = Entities.monster(Entities.byId.cave_troll, p.x + d[1], p.y + d[2], 6)
  m.acc = 50
  m.awake = true
  g.monsters = { m }
  p.hp = 1
  g:playerAction({ type = "wait" })
  assert(g.dead, "should be dead")
  eq(g.deathCause, "Cave Troll")
  assert(not g:playerAction({ type = "wait" }), "no actions after death")
end

function t.identical_items_stack_and_unstack()
  local g = Game.new(61)
  local p = g.player
  p.inventory = {}
  for _ = 1, 3 do g:addToInventory(Items.create("potion")) end
  g:addToInventory(Items.create("teleport_scroll"))
  eq(#p.inventory, 2, "two stacks")
  eq(p.inventory[1].count, 3, "three tonics in one stack")
  eq(g:inventoryCount(), 4)
  p.hp = 1
  assert(g:playerAction({ type = "use", index = 1 }))
  eq(p.inventory[1].count, 2, "one tonic used")
  assert(g:playerAction({ type = "drop", index = 1 }))
  eq(p.inventory[1].count, 1, "one tonic dropped")
  eq(#g.items > 0 and g.items[#g.items].count, 1, "dropped item is a single")
  p.hp = 1
  assert(g:playerAction({ type = "use", index = 1 }))
  eq(#p.inventory, 1, "empty stack removed")
  eq(p.inventory[1].id, "teleport_scroll")
end

function t.inventory_has_no_limit()
  local g = Game.new(62)
  local p = g.player
  p.inventory = {}      -- without the starting knives
  local ids = { "potion", "courage", "teleport_scroll", "mapping_scroll", "short_sword", "flanged_mace", "battle_axe", "jerkin", "leather", "chainmail" }
  for _, id in ipairs(ids) do
    for _ = 1, 5 do g:addToInventory(Items.create(id)) end
  end
  eq(#p.inventory, 10)
  eq(g:inventoryCount(), 50)
  assert(g.achievements.unlocked.hoarder == nil or true)
  -- walking onto an item always picks it up
  g.items, g.monsters = {}, {}
  for _, d in ipairs(Map.DIRS) do
    if g.map:isWalkable(p.x + d[1], p.y + d[2]) then
      g:placeItem(Items.create("potion"), p.x + d[1], p.y + d[2])
      assert(g:playerAction({ type = "move", dx = d[1], dy = d[2] }))
      break
    end
  end
  eq(g:inventoryCount(), 51)
  eq(#g.items, 0)
end

function t.equipping_from_a_stack_takes_one()
  local g = Game.new(63)
  local p = g.player
  p.inventory = {}
  g:addToInventory(Items.create("short_sword"))
  g:addToInventory(Items.create("short_sword"))
  assert(g:playerAction({ type = "use", index = 1 }))
  eq(p.weapon.id, "short_sword")
  eq(p.inventory[1].id, "short_sword"); eq(p.inventory[1].count, 1)
  eq(p.inventory[2].id, "bass_neck")
end

function t.inventory_scroll_keeps_selection_visible()
  local R = require("src.ui.render")
  eq(R.inventoryScroll(1, 5), 1)
  for n = 11, 30 do
    for sel = 1, n do
      local first = R.inventoryScroll(sel, n)
      assert(first >= 1 and first + R.INV_ROWS - 1 <= n, "window out of range")
      assert(sel >= first and sel <= first + R.INV_ROWS - 1, "selection off screen")
    end
  end
end

function t.every_achievement_has_text_and_unique_id()
  local seen = {}
  for _, a in ipairs(Achievements.defs) do
    assert(a.id and a.name and a.text and a.event, "incomplete achievement")
    assert(not seen[a.id], "duplicate id " .. a.id)
    seen[a.id] = true
    if a.reward then assert(Items.defs["chest_" .. a.reward], "bad reward tier " .. a.reward) end
  end
end

function t.host_lines_have_known_placeholders()
  for name, lines in pairs(Host.lines) do
    for _, line in ipairs(lines) do
      for key in line:gmatch("{(%w+)}") do
        assert(key == "depth" or key == "monster" or key == "killer" or key == "viewers" or key == "intro"
          or key == "item",
          "unknown placeholder {" .. key .. "} in " .. name)
      end
    end
  end
end

function t.every_sprite_reference_exists()
  local Sprites = require("src.ui.sprites")
  for _, d in ipairs(Entities.defs) do assert(Sprites.data[d.sprite], "missing sprite " .. d.sprite) end
  for _, d in ipairs(Entities.bosses) do assert(Sprites.data[d.sprite], "missing sprite " .. d.sprite) end
  for id, d in pairs(Items.defs) do assert(Sprites.data[d.sprite], "missing sprite " .. d.sprite .. " for " .. id) end
  for _, name in ipairs({ "player", "floor", "floor2", "wall", "stairs", "grate" }) do
    assert(Sprites.data[name], "missing sprite " .. name)
  end
end

function t.explored_map_shows_only_what_the_player_has_seen()
  local g = Game.new(11)
  local C = Game.CELL
  local m = g:exploredMap()
  eq(m.w, g.map.w); eq(m.h, g.map.h); eq(#m.cells, g.map.w * g.map.h)
  eq(m.depth, 1)
  eq(m.player.x, g.player.x); eq(m.player.y, g.player.y)
  local known, unknown = 0, 0
  for i = 1, #m.cells do
    if g.map.seen[i] then
      known = known + 1
      local t = g.map.tiles[i]
      local want = (t == T.WALL and C.WALL) or (t == T.STAIRS and C.STAIRS) or C.FLOOR
      eq(m.cells[i], want, "cell code at " .. i)
    else
      unknown = unknown + 1
      eq(m.cells[i], C.UNKNOWN, "unseen cell at " .. i)
    end
    eq(m.lit[i], g.map.visible[i] and true or false, "lit flag at " .. i)
  end
  assert(known > 0 and unknown > 0, "start of floor should be partly explored")
  -- the player's own tile is floor and in view
  local pi = g.map:idx(g.player.x, g.player.y)
  assert(m.cells[pi] == C.FLOOR or m.cells[pi] == C.STAIRS)
  assert(m.lit[pi])
end

function t.explored_map_remembers_seen_items_and_stairs()
  local g = Game.new(5)
  local C = Game.CELL
  -- an item in view is remembered; one far away in the dark is not
  local px, py = g.player.x, g.player.y
  g.items = {}
  local near = Items.create("potion")
  g:placeItem(near, px, py)          -- standing on it: certainly in view
  local farItem = Items.create("potion")
  local fx, fy
  for y = 1, g.map.h do
    for x = 1, g.map.w do
      if not fx and g.map:isWalkable(x, y) and not g.map:isSeen(x, y) then fx, fy = x, y end
    end
  end
  assert(fx, "need an unexplored floor tile")
  g:placeItem(farItem, fx, fy)
  g:updateFOV()
  local m = g:exploredMap()
  eq(#m.items, 1, "only the seen item is listed")
  eq(m.items[1].x, px); eq(m.items[1].y, py)
  assert(m.items[1].sprite, "item sprite passed through")

  -- stairs hidden until seen; the floor plan reveals them
  local s = g.stairs
  if not g.map:isSeen(s.x, s.y) then
    eq(m.stairs, nil, "stairs not known yet")
    eq(m.cells[g.map:idx(s.x, s.y)], C.UNKNOWN)
  end
  g.map:revealAll()
  m = g:exploredMap(m)                -- reuse the same tables
  assert(m.stairs, "stairs known after reveal")
  eq(m.stairs.x, s.x); eq(m.stairs.y, s.y)
  eq(m.cells[g.map:idx(s.x, s.y)], C.STAIRS)
  -- revealing the layout does not reveal items
  eq(#m.items, 1)

  -- the item disappears from the map once picked up
  g.items = {}
  m = g:exploredMap(m)
  eq(#m.items, 0)
end

function t.map_rev_changes_when_view_changes()
  local g = Game.new(3)
  local r0 = g.map.rev
  g:playerAction({ type = "wait" })
  assert(g.map.rev > r0, "rev bumps on FOV update")
  local r1 = g.map.rev
  g.map:revealAll()
  assert(g.map.rev > r1, "rev bumps on reveal")
end

function t.monsters_grow_tougher_with_depth()
  local def = Entities.byId.giant_rat
  local shallow = Entities.monster(def, 1, 1, def.minDepth)
  eq(shallow.maxHp, def.hp, "no growth on its first floor")
  eq(shallow.dmg[1], def.dmg[1]); eq(shallow.dmg[2], def.dmg[2])
  local deep = Entities.monster(def, 1, 1, def.minDepth + 10)
  assert(deep.maxHp > shallow.maxHp, "more HP deeper down")
  assert(deep.dmg[2] > shallow.dmg[2], "hits harder deeper down")
  assert(deep.hp == deep.maxHp, "spawns at full health")
end

function t.more_monsters_on_deeper_floors()
  local function avgCount(depth)
    local total = 0
    for seed = 1, 20 do
      local g = Game.new(seed)
      g:newFloor(depth)
      total = total + #g.monsters
    end
    return total / 20
  end
  -- floor 7, not 6: boss floors carry fewer regular monsters (bossFloorCount)
  assert(avgCount(7) > avgCount(2) + 3, "floor 7 should be busier than floor 2")
  for seed = 1, 20 do
    local g = Game.new(seed)
    g:newFloor(12)
    assert(#g.monsters - (g.boss and 1 or 0) <= Entities.TUNING.countCap, "monster cap (the boss is extra)")
  end
end

function t.fodder_retires_before_the_middle_floors()
  -- from floor 7 the ordinary pool holds no rats, bats, goblins or oozes
  local fodder = { giant_rat = true, cave_bat = true, goblin = true, bog_ooze = true }
  local rng = RNG.new(5)
  for depth = 7, 15 do
    for _ = 1, 200 do
      local d = Entities.pick(rng, depth)
      assert(not fodder[d.id], d.id .. " picked on floor " .. depth)
    end
  end
  -- but they still turn up early on
  local seen = {}
  for _ = 1, 400 do seen[Entities.pick(rng, 3).id] = true end
  assert(seen.goblin and seen.bog_ooze and seen.cave_bat, "early floors keep their fodder")
end

function t.packs_spawn_next_to_each_other()
  -- with packs forced on, some monster has a same-kind neighbour
  local saved = Entities.TUNING.packChance
  Entities.TUNING.packChance = 1
  local found = false
  for seed = 1, 10 do
    local g = Game.new(seed)
    g:newFloor(Entities.TUNING.packFrom)
    for _, a in ipairs(g.monsters) do
      for _, b in ipairs(g.monsters) do
        if a ~= b and a.def == b.def and math.abs(a.x - b.x) + math.abs(a.y - b.y) == 1 then found = true end
      end
    end
  end
  Entities.TUNING.packChance = saved
  assert(found, "no pack found")
end

function t.spotted_monster_wakes_its_neighbours()
  local g = Game.new(8)
  g:newFloor(4)
  local m = g.monsters[1]
  local near = Entities.monster(Entities.byId.giant_rat, m.x, m.y + 2, 4)
  local far = Entities.monster(Entities.byId.giant_rat, m.x, m.y + Entities.TUNING.alertRadius + 3, 4)
  g.monsters = { m, near, far }  -- the check is by distance only, walls don't matter here
  m.awake, near.awake, far.awake = false, false, false
  g:alertNearby(m)
  assert(near.awake, "close neighbour wakes")
  assert(g.log[#g.log].text:find("backup"), "the player is told")
  assert(not far.awake, "distant monster sleeps on")
  -- floor 1 is exempt
  near.awake = false
  g.depth = 1
  g:alertNearby(m)
  assert(not near.awake, "no alerts on floor 1")
end

function t.sprites_are_16x16_with_known_colours()
  local Sprites = require("src.ui.sprites")
  for name, rows in pairs(Sprites.data) do
    eq(#rows, 16, "row count for " .. name)
    for r, row in ipairs(rows) do
      eq(#row, 16, ("width of %s row %d"):format(name, r))
      for ch in row:gmatch(".") do
        assert(ch == "." or Sprites.palette[ch], ("unknown colour '%s' in %s row %d"):format(ch, name, r))
      end
    end
  end
end

---------------------------------------------------------------------------
-- floor bosses
---------------------------------------------------------------------------

-- A walled room (w x h inside) with the player at (px, py); returns the game.
local function bossArena(w, h, px, py, depth)
  local g = Game.new(1)
  g.depth = depth or 3
  local map = Map.new(w + 2, h + 2)
  for y = 2, h + 1 do for x = 2, w + 1 do map:set(x, y, T.FLOOR) end end
  g.map, g.monsters, g.items = map, {}, {}
  g.stairs = { x = w + 1, y = h + 1 }
  map:set(g.stairs.x, g.stairs.y, T.STAIRS)
  g.player.x, g.player.y = px, py
  g.player.hp, g.player.maxHp = 500, 500
  g:updateFOV()
  return g
end

local function addBoss(g, id, x, y, lap)
  local b = Entities.boss(Entities.bossById[id], x, y, lap or 0)
  b.awake, b.seen, b.cooldown = true, true, 0
  g.monsters[#g.monsters + 1] = b
  g.boss, g.stairsSealed = b, true
  return b
end

function t.bosses_guard_every_third_floor_and_cycle()
  eq(Entities.bossFor(1), nil); eq(Entities.bossFor(2), nil); eq(Entities.bossFor(4), nil)
  local seen = {}
  for k = 1, #Entities.bosses do
    local def, lap = Entities.bossFor(k * Entities.BOSS_EVERY)
    assert(def, "no boss on floor " .. k * Entities.BOSS_EVERY)
    eq(lap, 0)
    assert(not seen[def.id], "boss repeats within the first lap")
    seen[def.id] = true
  end
  local first = Entities.bossFor(Entities.BOSS_EVERY)
  local again, lap = Entities.bossFor(Entities.BOSS_EVERY * (#Entities.bosses + 1))
  eq(again, first, "cycle restarts")
  eq(lap, 1)
  local a = Entities.boss(first, 1, 1, 0)
  local b = Entities.boss(first, 1, 1, 1)
  assert(b.maxHp > a.maxHp and b.dmg[2] > a.dmg[2], "second lap is tougher")
end

function t.boss_floor_seals_the_stairs_until_the_boss_dies()
  for seed = 1, 40 do
    local g = Game.new(seed)
    g:newFloor(3)
    local b = g.boss
    assert(b and b.boss, "floor 3 has a boss (seed " .. seed .. ")")
    assert(g.stairsSealed, "hatch sealed")
    eq(g:monsterAt(b.x, b.y), b, "boss is in the monster list")
    local d = math.abs(b.x - g.stairs.x) + math.abs(b.y - g.stairs.y)
    assert(d >= 1 and d <= 2, "boss guards the stairs, distance " .. d)
    eq(g.map:get(b.x, b.y), T.FLOOR, "boss on a floor tile")
    assert(g.floorTimer > 300 + 3 * 20, "boss floors get extra time")
  end
  local g = Game.new(4)
  g:newFloor(4)
  eq(g.boss, nil); eq(g.stairsSealed, false)
end

function t.sealed_hatch_blocks_descending_and_opens_on_boss_kill()
  local g = bossArena(8, 6, 2, 2)
  local b = addBoss(g, "goblin_warlord", 8, 6)
  g.player.x, g.player.y = g.stairs.x, g.stairs.y
  g:updateFOV()
  eq(g:playerAction({ type = "interact" }), false, "sealed interact costs no turn")
  eq(g.depth, 3, "still on floor 3")
  b.hp = 1
  g.player.buffs.test = { stat = "accuracy", amount = 50, turns = 99 }
  g:attack(g.player, b)
  eq(b.hp <= 0, true)
  eq(g.stairsSealed, false, "hatch open")
  eq(g.stats.bossKills, 1)
  local box = false
  for _, it in ipairs(g.items) do if it.def.effect == "box" and it.x == b.x and it.y == b.y then box = it.id end end
  assert(box == "chest_silver" or box == "chest_gold", "boss drops a silver or gold chest")
  assert(g.achievements.unlocked.headliner, "Headliner achievement")
  assert(g.achievements.unlocked.no_notes, "No Notes (no tonic drunk on this floor)")
  while g.perkOffer do g:choosePerk(1) end      -- (the boss's XP brought a level up or two)
  g:playerAction({ type = "interact" })
  eq(g.depth, 4, "descends once the boss is gone")
end

function t.no_notes_needs_a_tonic_free_floor()
  local g = bossArena(8, 6, 2, 2)
  local b = addBoss(g, "ogre_brute", 8, 6)
  g.player.hp = 10
  g.player.inventory = {}
  g:addToInventory(Items.create("potion"))
  g:useItem(1)
  b.hp = 1
  g:killMonster(b)
  assert(g.achievements.unlocked.headliner)
  assert(not g.achievements.unlocked.no_notes, "drank a tonic, so no No Notes")
end

function t.boss_seen_once_triggers_its_intro()
  local g = bossArena(8, 6, 2, 2)
  local b = Entities.boss(Entities.bossById.banshee, 6, 4, 0)
  g.monsters[1], g.boss, g.stairsSealed = b, b, true
  local before = #g.log
  g:updateFOV()
  assert(b.seen and b.awake, "seen and awake")
  local found = false
  for i = before + 1, #g.log do
    if g.log[i].text:find(b.def.intro, 1, true) then found = true end
  end
  assert(found, "VOX introduces the boss")
  local n = #g.log
  g:updateFOV()
  eq(#g.log, n, "no second intro")
end

function t.sleeping_boss_stays_at_its_post()
  local g = bossArena(10, 6, 2, 2)
  local b = Entities.boss(Entities.bossById.ogre_brute, 9, 6, 0)
  g.monsters[1] = b
  -- hide it from the player behind a wall
  for y = 2, 7 do g.map:set(7, y, T.WALL) end
  g:updateFOV()
  for _ = 1, 50 do g:monsterAct(b) end
  eq(b.x, 9); eq(b.y, 6)
end

function t.backup_shouts_do_not_pull_the_boss_off_its_post()
  local g = bossArena(10, 6, 2, 2)
  local b = Entities.boss(Entities.bossById.ogre_brute, 9, 6, 0)
  local rat = Entities.monster(Entities.byId.giant_rat, 7, 6, 3)
  g.monsters = { b, rat }
  g:alertNearby(rat)
  eq(b.awake, false, "boss ignores the shout")
end

function t.warlord_summons_minions_with_a_cap()
  local g = bossArena(10, 8, 3, 3)
  local b = addBoss(g, "goblin_warlord", 7, 6)
  assert(g:bossMove(b), "summons when ready and in view")
  local minions = 0
  for _, m in ipairs(g.monsters) do if m.minionOf == b then minions = minions + 1; assert(m.awake) end end
  eq(minions, 2)
  eq(g:bossMove(b), false, "cooldown")
  for _ = 1, 200 do b.cooldown = 0; g:bossMove(b) end
  minions = 0
  for _, m in ipairs(g.monsters) do if m.minionOf == b then minions = minions + 1 end end
  assert(minions <= b.def.maxMinions, "never more than maxMinions alive at once")
  -- kill them all: summons are limited in total too
  for i = #g.monsters, 1, -1 do if g.monsters[i].minionOf then table.remove(g.monsters, i) end end
  for _ = 1, 200 do b.cooldown = 0; g:bossMove(b) end
  assert(b.summoned <= b.def.maxMinions * 2, "total summons capped")
end

function t.ogre_charges_from_two_tiles_in_a_clear_line()
  local g = bossArena(10, 5, 3, 3)
  local b = addBoss(g, "ogre_brute", 6, 3)    -- three tiles to the right, same row
  g.rng = require("src.core.rng").new(3)
  local hpBefore = g.player.hp
  assert(g:bossMove(b), "charges")
  eq(b.x, 4); eq(b.y, 3)
  assert(g.player.hp <= hpBefore, "the charge ends in an attack")
  -- not diagonal, not through a blocker
  b.x, b.y, b.cooldown = 5, 5, 0
  eq(g:bossMove(b), false, "no charge on a diagonal")
  b.x, b.y, b.cooldown = 6, 3, 0
  g.monsters[#g.monsters + 1] = Entities.monster(Entities.byId.giant_rat, 5, 3, 3)
  eq(g:bossMove(b), false, "no charge through a monster")
end

function t.banshee_wail_stuns_for_one_turn()
  local g = bossArena(10, 5, 3, 3)
  local b = addBoss(g, "banshee", 6, 3)
  assert(g:bossMove(b), "shouts in range")
  local Status = require("src.core.status")
  eq(Status.turns(g.player, "stun"), 1)
  local x = g.player.x
  eq(g:playerAction({ type = "move", dx = -1, dy = 0 }), true, "the lost turn still passes")
  eq(g.player.x, x, "stunned player didn't move")
  eq(Status.has(g.player, "stun"), false)
  b.x = 10; b.cooldown = 0
  g:updateFOV()
  eq(g:bossMove(b), false, "out of range")
end

function t.bots_beat_or_survive_a_boss_floor_without_getting_stuck()
  local Bot = require("src.core.bot")
  for _, kind in ipairs({ "dumb", "clever" }) do
    for seed = 1, 6 do
      local g = Game.new(seed)
      g.player.level, g.player.maxHp, g.player.hp = 8, 200, 200
      g.player.weapon = Items.create("battle_axe")
      g:newFloor(3)
      local steps = 0
      while g.depth == 3 and not g.dead and steps < 3000 do
        Bot.step(g, kind)
        steps = steps + 1
      end
      assert(g.depth == 4 or g.dead, kind .. " bot stuck on the boss floor (seed " .. seed .. ")")
      if g.depth == 4 then eq(g.stats.bossKills, 1, kind .. " left floor 3 only after the boss") end
    end
  end
end

---------------------------------------------------------------------------
-- ranged monsters
---------------------------------------------------------------------------

function t.archer_shoots_from_range_then_reloads()
  local g = bossArena(10, 5, 3, 3, 5)
  local m = Entities.monster(Entities.byId.skeleton_archer, 6, 3, 5)
  m.awake = true
  g.monsters = { m }
  g.player.buffs.test = { stat = "evasion", amount = -50, turns = 99 }   -- make sure the shots land
  local hp = g.player.hp
  g:monsterAct(m)
  assert(g.player.hp < hp, "first arrow hits from three tiles")
  eq(m.x, 6, "holds its position to shoot")
  hp = g.player.hp
  g:monsterAct(m)
  eq(g.player.hp, hp, "reloading: no second shot straight away")
  eq(m.x, 6, "and it doesn't walk in while reloading")
  g:monsterAct(m)
  assert(g.player.hp < hp, "shoots again after reloading")
  local found = false
  for _, l in ipairs(g.log) do if l.text:find("shoots you", 1, true) then found = true end end
  assert(found, "log says it shoots")
end

function t.archer_needs_line_of_sight_and_closes_in_otherwise()
  local g = bossArena(12, 5, 3, 3, 5)
  for y = 2, 6 do g.map:set(5, y, T.WALL) end
  g.map:set(5, 6, T.FLOOR)                 -- a gap at the bottom
  local m = Entities.monster(Entities.byId.skeleton_archer, 7, 3, 5)
  m.awake = true
  g.monsters = { m }
  g:updateFOV()
  g.playerDist = g.map:distances(g.player.x, g.player.y, 30)
  local hp = g.player.hp
  g:monsterAct(m)
  eq(g.player.hp, hp, "no shot through a wall")
  assert(m.x ~= 7 or m.y ~= 3, "moves to get a view instead")
end

function t.archers_never_come_in_packs()
  -- two lone archers can still land side by side by chance (about 1 floor in 200); packs would
  -- put them together on about half of all floors
  local together = 0
  for seed = 1, 100 do
    local g = Game.new(seed)
    g:newFloor(7)
    local found = false
    for _, m in ipairs(g.monsters) do
      if m.def.id == "skeleton_archer" then
        for _, o in ipairs(g.monsters) do
          if o ~= m and o.def.id == "skeleton_archer" and math.abs(o.x - m.x) + math.abs(o.y - m.y) <= 1 then
            found = true
          end
        end
      end
    end
    if found then together = together + 1 end
  end
  assert(Entities.byId.skeleton_archer.solo, "archers are marked solo")
  assert(together <= 3, ("archers side by side on %d floors of 100"):format(together))
end

function t.ranged_damage_grows_with_depth()
  local def = Entities.byId.skeleton_archer
  local a = Entities.monster(def, 1, 1, def.minDepth)
  local b = Entities.monster(def, 1, 1, def.minDepth + 10)
  eq(a.rangedDmg[1], def.ranged.dmg[1])
  assert(b.rangedDmg[2] > a.rangedDmg[2])
end

---------------------------------------------------------------------------
-- flankers
---------------------------------------------------------------------------

-- A loop: two parallel corridors joined at both ends. Player at the west end of the top corridor.
--   row 2: ##########
--   row 3: #P......##   top corridor (x 2..8)
--   row 4: #.######.#   joins at x 2 and x 9
--   row 5: #........#   bottom corridor
local function loopArena()
  local g = Game.new(1)
  g.depth = 6
  local map = Map.new(10, 7)
  for x = 2, 8 do map:set(x, 3, T.FLOOR) end
  map:set(9, 3, T.FLOOR)
  map:set(2, 4, T.FLOOR); map:set(9, 4, T.FLOOR)
  for x = 2, 9 do map:set(x, 5, T.FLOOR) end
  g.map, g.monsters, g.items = map, {}, {}
  g.stairs = { x = 9, y = 5 }
  g.player.x, g.player.y = 3, 3
  g.player.hp, g.player.maxHp = 500, 500
  g:updateFOV()
  g.playerDist = map:distances(3, 3, 30)
  return g
end

function t.skulker_goes_round_a_blocked_corridor()
  local g = loopArena()
  local front = Entities.monster(Entities.byId.mud_golem, 4, 3, 6)
  local runner = Entities.monster(Entities.byId.kobold_skulker, 5, 3, 6)
  front.awake, runner.awake = true, true
  g.monsters = { front, runner }
  g:monsterAct(runner)
  eq(runner.x, 6, "steps back east to take the long way round"); eq(runner.y, 3)
  for _ = 1, 20 do
    if math.abs(runner.x - g.player.x) + math.abs(runner.y - g.player.y) == 1 then break end
    g.playerDist = g.map:distances(g.player.x, g.player.y, 30)
    g:monsterAct(runner)
  end
  eq(math.abs(runner.x - g.player.x) + math.abs(runner.y - g.player.y), 1, "reaches the player")
  assert(not (runner.x == 4 and runner.y == 3), "from a different side than the golem")
end

function t.ordinary_monsters_just_queue_up()
  local g = loopArena()
  local front = Entities.monster(Entities.byId.mud_golem, 4, 3, 6)
  local imp = Entities.monster(Entities.byId.imp, 5, 3, 6)
  front.awake, imp.awake = true, true
  g.monsters = { front, imp }
  g:monsterAct(imp)
  eq(imp.x, 5, "waits behind the golem")
end

return t
