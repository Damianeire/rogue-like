-- Floor 24's boss, the Toad King: he leaps at the tile you're on, comes down on it and everything
-- beside it, and lies winded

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

-- A lit room 2..14 x 2..10 on floor 24, the hero at (hx, hy), the Toad King at (bx, by).
local function room(hx, hy, bx, by)
  local g = Game.new(7)
  g.depth = 24
  local map = Map.new(15, 11)
  for y = 2, 10 do for x = 2, 14 do map:set(x, y, T.FLOOR) end end
  g.map, g.items, g.traps, g.merchant, g.vault, g.armoury, g.altar = map, {}, {}, nil, nil, nil, nil
  local p = g.player
  p.x, p.y, p.hp, p.maxHp = hx, hy, 500, 500
  local m = Entities.boss(Entities.floorBosses[24], bx, by, 0, 24)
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

function t.he_has_floor_24()
  eq(Entities.bossFor(24).id, "toad_king")
  local g = Game.new(3)
  g:newFloor(24)
  eq(g.boss.def.id, "toad_king")
  assert(g.stairsSealed)
  assert(g.boss.leapDmg[1] > 0)
end

function t.he_lands_where_you_stood_and_lies_winded()
  local g, m = room(10, 6, 6, 6)
  g:monsterAct(m)
  eq(m.charge, 2); eq(m.leap.x, 10); eq(m.leap.y, 6)
  local n = 0
  for _ in pairs(m.zone) do n = n + 1 end
  eq(n, 9)
  local hp = g.player.hp
  g:monsterAct(m)
  eq(g.player.hp, hp, "not yet")
  g:monsterAct(m)
  assert(g.player.hp < hp and saw(g, "slam"))
  eq(m.charge, nil); eq(m.zone, nil); eq(m.leap, nil); eq(m.dazed, 2)
  assert(table.concat(Examine.traits(m), "|"):find("Dazed", 1, true))
  assert(not (m.x == g.player.x and m.y == g.player.y), "not on top of you")
  eq(math.max(math.abs(m.x - 10), math.abs(m.y - 6)), 1)
  hp = g.player.hp
  g:monsterAct(m); g:monsterAct(m)
  eq(g.player.hp, hp, "winded: no blows")
  eq(m.dazed, nil)
end

function t.two_steps_gets_you_clear_and_he_takes_your_place()
  local g, m = room(10, 6, 6, 6)
  g:monsterAct(m)
  local hp = g.player.hp
  g:playerAction({ type = "move", dx = 1, dy = 0 })
  g:playerAction({ type = "move", dx = 1, dy = 0 })
  eq(g.player.hp, hp)
  eq(m.x, 10); eq(m.y, 6)
end

function t.hurt_he_hops_twice()
  local g, m = room(10, 6, 6, 6)
  m.phase, m.hp = 3, 50
  g:monsterAct(m); g:monsterAct(m); g:monsterAct(m)
  assert(m.leap and not m.dazed, "straight back up")
  eq(m.charge, 2)
  g:monsterAct(m); g:monsterAct(m)
  eq(m.leap, nil); eq(m.dazed, 2); eq(m.hoppedAgain, nil)
end

function t.he_squashes_his_own()
  local g, m = room(10, 6, 6, 6)
  local o = Entities.monster(Entities.byId.bog_ooze, 11, 6, 24)
  o.hp = 500
  g.monsters[2] = o
  g:monsterAct(m); g:monsterAct(m); g:monsterAct(m)
  assert(o.hp < 500)
end

function t.he_calls_the_muck()
  local g, m = room(11, 6, 6, 6)
  m.hp = math.floor(m.maxHp * 0.55)
  g:monsterAct(m)
  assert(#g.monsters > 1)
  eq(g.monsters[2].def.id, "bog_ooze")
end

function t.the_bot_gets_out_from_under()
  for _, spot in ipairs({ { 10, 6 }, { 3, 3 }, { 7, 6 } }) do
    local g, m = room(spot[1], spot[2], 6, 6)
    g.player.inventory = {}
    g:monsterAct(m)
    assert(m.leap)
    local hp = g.player.hp
    for _ = 1, 2 do g:playerAction(Bot.decide(g, "clever")) end
    assert(saw(g, "slam"))
    eq(g.player.hp, hp, "from " .. spot[1] .. "," .. spot[2])
  end
end

function t.examine_and_saving_mid_air_and_the_feat()
  local g, m = room(10, 6, 6, 6)
  g:monsterAct(m)
  local lines = Examine.traits(m)
  assert(table.concat(lines, "|"):find("LEAPING in 2: get two tiles away", 1, true))
  for _, line in ipairs(lines) do assert(#line <= 40, line) end
  local g2 = assert(Game.deserialize(g:serialize()))
  eq(g2.boss.leap.x, 10); eq(g2.boss.charge, 2)
  g2:monsterAct(g2.boss); g2:monsterAct(g2.boss)
  assert(g2.player.hp < 500)
  m.hp = 0
  g:killMonster(m)
  assert(not g.stairsSealed and g.achievements.unlocked.no_kissing)
end

return t
