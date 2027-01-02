-- Floor 21's boss, the Ferryman: a pole swung wide (get in close) or short (step back), a boathook, and
-- passengers; and the ordinary three bosses, come round again below him with trolls beside them

local Game = require("src.core.game")
local Map = require("src.core.map")
local Entities = require("src.core.entities")
local Examine = require("src.core.examine")
local Bot = require("src.core.bot")

local T = Map.T
local t = {}

local function eq(a, b, msg)
  if a ~= b then error((msg or "values differ") .. ": " .. tostring(a) .. " ~= " .. tostring(b), 2) end
end

-- A lit room 2..14 x 2..10 on floor 21, the hero at (hx, hy), the Ferryman at (bx, by).
local function room(hx, hy, bx, by)
  local g = Game.new(7)
  g.depth = 21
  local map = Map.new(15, 11)
  for y = 2, 10 do for x = 2, 14 do map:set(x, y, T.FLOOR) end end
  g.map, g.items, g.traps, g.merchant, g.vault, g.armoury, g.altar = map, {}, {}, nil, nil, nil, nil
  local p = g.player
  p.x, p.y, p.hp, p.maxHp = hx, hy, 500, 500
  local m = Entities.boss(Entities.floorBosses[21], bx, by, 0, 21)
  m.awake, m.cooldown = true, 0
  g.monsters, g.boss, g.stairsSealed = { m }, m, true
  g:updateFOV()
  g.playerDist = map:distances(p.x, p.y, 30)
  return g, m
end

local function saw(g, name)
  for _, ev in ipairs(g.events) do if ev.name == name then return ev.data end end
  return nil
end

function t.he_has_floor_21()
  eq(Entities.bossFor(21).id, "ferryman")
  local g = Game.new(3)
  g:newFloor(21)
  eq(g.boss.def.id, "ferryman")
  assert(g.stairsSealed)
end

function t.wide_reaches_everywhere_but_beside_him()
  local g, m = room(10, 6, 8, 6)
  g:monsterAct(m)
  eq(m.swing, "wide"); eq(m.charge, 2)
  for y = 2, 10 do for x = 2, 14 do
    local off = math.max(math.abs(x - 8), math.abs(y - 6))
    eq(m.zone[g.map:idx(x, y)] ~= nil, off == 2 or off == 3, x .. "," .. y)
  end end
  local hp = g.player.hp
  g:monsterAct(m)
  eq(g.player.hp, hp, "not yet")
  g:monsterAct(m)
  assert(g.player.hp < hp and saw(g, "swing"))
  eq(m.swing, nil); eq(m.zone, nil); eq(m.charge, nil)
end

function t.short_is_for_those_beside_him_corners_too()
  for _, d in ipairs({ { 1, 0 }, { 1, 1 } }) do
    local g, m = room(8 + d[1], 6 + d[2], 8, 6)
    g:monsterAct(m)
    eq(m.swing, "close")
    local n = 0
    for _ in pairs(m.zone) do n = n + 1 end
    eq(n, 8)
    local hp = g.player.hp
    g:monsterAct(m); g:monsterAct(m)
    assert(g.player.hp < hp)
  end
end

function t.the_other_ring_is_safe()
  local g, m = room(10, 6, 8, 6)
  g:monsterAct(m)
  local hp = g.player.hp
  g:playerAction({ type = "move", dx = -1, dy = 0 })
  g:playerAction({ type = "wait" })
  eq(g.player.hp, hp, "under the pole")
  g, m = room(9, 6, 8, 6)
  g:monsterAct(m)
  g:playerAction({ type = "move", dx = 1, dy = 0 })
  g:playerAction({ type = "wait" })
  eq(g.player.hp, hp, "out of its reach")
end

function t.near_the_end_it_comes_straight_back()
  local g, m = room(10, 6, 8, 6)
  m.phase, m.hp = 3, 40
  g:monsterAct(m); g:monsterAct(m); g:monsterAct(m)
  eq(m.swing, "close", "there..."); eq(m.charge, 1)
  g:monsterAct(m)
  eq(m.swing, nil, "...and back, once"); eq(m.swungBack, nil)
end

function t.passengers_get_up_and_get_hit()
  local g, m = room(11, 6, 8, 6)
  m.hp = math.floor(m.maxHp * 0.55)
  g:monsterAct(m)
  eq(#g.monsters, 3)
  eq(g.monsters[2].def.id, "grudgebones")
  local o = g.monsters[2]
  o.x, o.y, o.hp = 6, 6, 500
  m.cooldown = 0
  g:monsterAct(m); g:monsterAct(m); g:monsterAct(m)
  assert(o.hp < 500, "his pole isn't fussy")
end

function t.walls_stop_the_pole()
  local g, m = room(6, 6, 8, 6)
  for y = 2, 10 do g.map:set(10, y, T.WALL) end
  local zone = g:swingZone(m, "wide")
  assert(not zone[g.map:idx(11, 6)] and not zone[g.map:idx(10, 6)] and zone[g.map:idx(6, 6)])
end

function t.he_hooks_you_from_across_the_water()
  local g, m = room(13, 6, 8, 6)
  m.cooldown = 9
  for _ = 1, 40 do
    m.hookWait = 0
    if g.player.x < 13 then break end
    g:monsterAct(m)
  end
  assert(saw(g, "hook"))
end

function t.beating_him_and_saving_mid_swing()
  local g, m = room(10, 6, 8, 6)
  g:monsterAct(m)
  local g2 = assert(Game.deserialize(g:serialize()))
  eq(g2.boss.swing, "wide"); eq(g2.boss.charge, 2)
  g2:monsterAct(g2.boss); g2:monsterAct(g2.boss)
  assert(g2.player.hp < 500)
  m.hp = 0
  g:killMonster(m)
  assert(not g.stairsSealed and g.achievements.unlocked.fare_dodger)
end

function t.the_bot_reads_the_floor()
  for _, x in ipairs({ 9, 10, 11 }) do
    local g, m = room(x, 6, 8, 6)
    g:monsterAct(m)
    assert(m.charge)
    local hp = g.player.hp
    for _ = 1, 2 do g:playerAction(Bot.decide(g, "clever")) end
    assert(saw(g, "swing"))
    eq(g.player.hp, hp, "from " .. x)
  end
end

function t.examine_says_which_way_to_go()
  local g, m = room(10, 6, 8, 6)
  g:monsterAct(m)
  local text = table.concat(Examine.traits(m), "|")
  assert(text:find("SWINGING WIDE in 2: get in close", 1, true), text)
  for _, kind in ipairs({ "wide", "close" }) do
    m.swing = kind
    for _, line in ipairs(Examine.traits(m)) do assert(#line <= 40, line) end
  end
end

function t.old_bosses_come_back_bigger_with_trolls()
  local g = Game.new(3)
  g:newFloor(30)
  local b = g.boss
  eq(b.def.id, "goblin_warlord")
  assert(b.maxHp >= 190 and b.dmg[1] >= 11, "stands up beside a troll")
  local guards = 0
  for _, m in ipairs(g.monsters) do
    if m.def.id == "cave_troll" and math.max(math.abs(m.x - b.x), math.abs(m.y - b.y)) == 1 then guards = guards + 1 end
  end
  assert(guards >= 2, "trolls at his side")
  -- and floors above the Landlord are as they were
  local up = Entities.boss(Entities.bosses[1], 1, 1, 1, 12)
  eq(up.maxHp, math.floor(Entities.bosses[1].hp * 1.6 + 0.5))
end

return t
