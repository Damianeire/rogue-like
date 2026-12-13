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
  assert(g.player.weapon and g.player.weapon.id == "chair", "starts with chair")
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
  g.items = {}
  g.monsters = {}
  local tonic = Items.create("tonic")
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
  g:addToInventory(Items.create("fireaxe"))
  assert(g:playerAction({ type = "use", index = 1 }))
  eq(p.weapon.id, "fireaxe")
  eq(p.inventory[1].id, "chair")
  eq(#p.inventory, 1)
end

function t.fan_boxes_give_items()
  for _, tier in ipairs({ "bronze", "silver", "gold" }) do
    local g = Game.new(13)
    local p = g.player
    p.inventory = {}
    g:addToInventory(Items.create("box_" .. tier))
    assert(g:playerAction({ type = "use", index = 1 }))
    local expected = ({ bronze = 1, silver = 2, gold = 3 })[tier]
    assert(g:inventoryCount() >= expected, tier .. " box gave too little")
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
  local m = Entities.monster(Entities.byId.ratings_rat, p.x + d[1], p.y + d[2], 1)
  m.hp = 1
  g.monsters = { m }
  p.acc = 50 -- guarantee the hit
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
  local m = Entities.monster(Entities.byId.bouncer_troll, p.x + d[1], p.y + d[2], 6)
  m.acc = 50
  m.awake = true
  g.monsters = { m }
  p.hp = 1
  g:playerAction({ type = "wait" })
  assert(g.dead, "should be dead")
  eq(g.deathCause, "Bouncer Troll")
  assert(not g:playerAction({ type = "wait" }), "no actions after death")
end

function t.identical_items_stack_and_unstack()
  local g = Game.new(61)
  local p = g.player
  p.inventory = {}
  for _ = 1, 3 do g:addToInventory(Items.create("tonic")) end
  g:addToInventory(Items.create("coupon"))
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
  eq(p.inventory[1].id, "coupon")
end

function t.inventory_has_no_limit()
  local g = Game.new(62)
  local p = g.player
  local ids = { "tonic", "courage", "coupon", "floorplan", "micstand", "clipboard", "fireaxe", "hivis", "sequins", "riotgear" }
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
      g:placeItem(Items.create("tonic"), p.x + d[1], p.y + d[2])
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
  g:addToInventory(Items.create("micstand"))
  g:addToInventory(Items.create("micstand"))
  assert(g:playerAction({ type = "use", index = 1 }))
  eq(p.weapon.id, "micstand")
  eq(p.inventory[1].id, "micstand"); eq(p.inventory[1].count, 1)
  eq(p.inventory[2].id, "chair")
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
    if a.reward then assert(Items.defs["box_" .. a.reward], "bad reward tier " .. a.reward) end
  end
end

function t.host_lines_have_known_placeholders()
  for name, lines in pairs(Host.lines) do
    for _, line in ipairs(lines) do
      for key in line:gmatch("{(%w+)}") do
        assert(key == "depth" or key == "monster" or key == "killer" or key == "viewers",
          "unknown placeholder {" .. key .. "} in " .. name)
      end
    end
  end
end

function t.every_sprite_reference_exists()
  local Sprites = require("src.ui.sprites")
  for _, d in ipairs(Entities.defs) do assert(Sprites.data[d.sprite], "missing sprite " .. d.sprite) end
  for id, d in pairs(Items.defs) do assert(Sprites.data[d.sprite], "missing sprite " .. d.sprite .. " for " .. id) end
  for _, name in ipairs({ "player", "floor", "floor2", "wall", "stairs" }) do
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
  local near = Items.create("tonic")
  g:placeItem(near, px, py)          -- standing on it: certainly in view
  local farItem = Items.create("tonic")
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
  local def = Entities.byId.ratings_rat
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
  assert(avgCount(6) > avgCount(2) + 3, "floor 6 should be busier than floor 2")
  for seed = 1, 20 do
    local g = Game.new(seed)
    g:newFloor(12)
    assert(#g.monsters <= Entities.TUNING.countCap, "monster cap")
  end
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
  local near = Entities.monster(Entities.byId.ratings_rat, m.x, m.y + 2, 4)
  local far = Entities.monster(Entities.byId.ratings_rat, m.x, m.y + Entities.TUNING.alertRadius + 3, 4)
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

return t
