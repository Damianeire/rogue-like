-- Floor 18's boss, the Kelpie: a telegraphed wave three tiles wide, and a dive in each later phase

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

-- A lit room 2..14 x 2..10 on floor 18, the hero at (hx, hy), the Kelpie at (bx, by).
local function room(hx, hy, bx, by)
  local g = Game.new(7)
  g.depth = 18
  local map = Map.new(15, 11)
  for y = 2, 10 do for x = 2, 14 do map:set(x, y, T.FLOOR) end end
  g.map, g.items, g.traps, g.merchant, g.vault, g.armoury, g.altar = map, {}, {}, nil, nil, nil, nil
  local p = g.player
  p.x, p.y, p.hp, p.maxHp = hx, hy, 500, 500
  local m = Entities.boss(Entities.floorBosses[18], bx, by, 0)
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

function t.it_has_floor_18_and_the_cycle_goes_on_round_it()
  eq(Entities.bossFor(18).id, "kelpie")
  eq(Entities.bossFor(12).id, "goblin_warlord")
  local d, lap = Entities.bossFor(30)
  eq(d.id, "goblin_warlord"); eq(lap, 3)
  local g = Game.new(3)
  g:newFloor(18)
  eq(g.boss.def.id, "kelpie")
  assert(g.stairsSealed and not g.boss.sunk)
end

function t.it_rears_two_turns_before_the_wave()
  local g, m = room(9, 6, 5, 6)
  g:monsterAct(m)
  eq(m.charge, 2)
  assert(saw(g, "rears"))
  -- three lanes, six long, and nothing behind it
  for y = 5, 7 do for x = 6, 11 do assert(m.zone[g.map:idx(x, y)], x .. "," .. y) end end
  assert(not m.zone[g.map:idx(12, 6)] and not m.zone[g.map:idx(4, 6)] and not m.zone[g.map:idx(8, 4)])
  local hp = g.player.hp
  g:monsterAct(m)
  eq(g.player.hp, hp)
  g:monsterAct(m)
  assert(g.player.hp < hp, "it breaks")
  eq(g.player.x, 12, "and sweeps you three tiles")
  eq(g.player.y, 6)
  eq(m.charge, nil); eq(m.zone, nil)
end

function t.sideways_is_out_of_the_way()
  local g, m = room(6, 6, 5, 6)
  g:monsterAct(m)
  eq(m.charge, 2)
  local hp = g.player.hp
  g:playerAction({ type = "move", dx = 0, dy = 1 })
  g:playerAction({ type = "move", dx = 0, dy = 1 })
  assert(saw(g, "wave"))
  eq(g.player.hp, hp)
end

function t.walls_and_others_stop_the_sweep()
  local g, m = room(13, 6, 9, 6)
  g:monsterAct(m); g:monsterAct(m); g:monsterAct(m)
  eq(g.player.x, 14, "the wall")
  g, m = room(8, 6, 6, 6)
  local rat = Entities.monster(Entities.byId.cave_troll, 9, 6, 18)
  rat.hp = 999
  g.monsters[2] = rat
  g:monsterAct(m); g:monsterAct(m); g:monsterAct(m)
  assert(rat.hp < 999, "its own side gets wet too")
  eq(rat.x, 12, "the furthest goes first")
  eq(g.player.x, 11)
end

function t.a_doorway_lets_one_lane_through()
  local g, m = room(9, 6, 5, 6)
  for y = 2, 10 do if y ~= 6 then g.map:set(7, y, T.WALL) end end
  g.map:set(7, 6, T.OPEN_DOOR)
  g:updateFOV()
  g:monsterAct(m)
  assert(m.zone[g.map:idx(9, 6)])
  assert(not m.zone[g.map:idx(9, 5)] and not m.zone[g.map:idx(9, 7)])
end

function t.it_works_in_every_direction()
  for _, d in ipairs({ { 3, 0 }, { -3, 0 }, { 0, 3 }, { 0, -3 } }) do
    local g, m = room(8 + d[1], 6 + d[2], 8, 6)
    g:monsterAct(m)
    eq(m.charge, 2)
    g:monsterAct(m); g:monsterAct(m)
    eq(g.player.x, 8 + d[1] * 2)
    eq(g.player.y, d[2] == 0 and 6 or 6 + d[2] + (d[2] > 0 and 1 or -1), "the wall's a tile behind")
  end
end

function t.it_dives_once_each_phase()
  local g, m = room(6, 6, 5, 6)
  m.hp = math.floor(m.maxHp * 0.55)
  g:monsterAct(m)
  assert(m.sunk and saw(g, "boss_phase"), "hurt, it goes under at once")
  eq(#g:visibleMonsters(), 0)
  for _ = 1, 20 do if m.sunk then g:monsterAct(m) end end
  assert(not m.sunk, "and comes back")
  assert(saw(g, "surface"))
  eq(g:dive(m), false, "once a phase")
  m.hp = math.floor(m.maxHp * 0.2)
  g:monsterAct(m)
  assert(m.sunk, "and once more in the last")
  g:playerAction({ type = "wait" })
end

function t.it_comes_up_if_you_leave_the_water()
  local g, m = room(3, 6, 12, 6)
  for y = 2, 10 do g.map:set(6, y, y == 6 and T.OPEN_DOOR or T.WALL) end
  g:updateFOV()
  g.playerDist = g.map:distances(3, 6, 30)
  m.phase, m.hp = 2, 100
  assert(g:dive(m))
  for _ = 1, Game.BOSS_UNDER + 6 do if m.sunk then g:monsterAct(m) end end
  assert(not m.sunk, "it can't swim through a doorway, so it walks")
  for _ = 1, 10 do g:monsterAct(m) end
  assert(m.x <= 6, "after you")
end

function t.beating_it_opens_the_stairs()
  local g, m = room(6, 6, 5, 6)
  m.hp = 0
  g:killMonster(m)
  assert(not g.stairsSealed and not g.won)
  assert(g.achievements.unlocked.horse_to_water)
end

function t.saves_mid_wave_and_under_water()
  local g, m = room(9, 6, 5, 6)
  g:monsterAct(m)
  local g2 = assert(Game.deserialize(g:serialize()))
  eq(g2.boss.charge, 2)
  assert(g2.boss == g2.monsters[1])
  g2:monsterAct(g2.boss); g2:monsterAct(g2.boss)
  eq(g2.player.x, 12)
  g2.boss.hp = 60
  g2.boss.cooldown = 0
  g2:monsterAct(g2.boss)
  assert(g2.boss.sunk)
  local g3 = assert(Game.deserialize(g2:serialize()))
  assert(g3.boss.sunk)
end

function t.the_bot_steps_aside()
  local g, m = room(6, 6, 5, 6)
  g:monsterAct(m)
  local hp = g.player.hp
  for _ = 1, 2 do g:playerAction(Bot.decide(g, "clever")) end
  assert(saw(g, "wave"))
  eq(g.player.hp, hp)
end

function t.examine_gives_fair_warning()
  local g, m = room(9, 6, 5, 6)
  local text = table.concat(Examine.traits(m), "|")
  assert(text:find("three tiles wide", 1, true) and text:find("it's hurt", 1, true), text)
  g:monsterAct(m)
  assert(table.concat(Examine.traits(m), "|"):find("CHARGING: 2 turns left", 1, true))
end

return t
