-- Floor 27's boss, the Washerwoman: she draws breath, then keens, and everything she can see is hurt.
-- Her standing stones (src/core/menhirs.lua) are somewhere to hide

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

-- A lit room 2..14 x 2..10 on floor 27, the hero at (hx, hy), her at (bx, by), a standing stone at (8, 6).
local function ford(hx, hy, bx, by)
  local g = Game.new(7)
  g.depth = 27
  local map = Map.new(15, 11)
  for y = 2, 10 do for x = 2, 14 do map:set(x, y, T.FLOOR) end end
  map:set(8, 6, T.WALL)
  g.map, g.items, g.traps, g.merchant, g.vault, g.armoury, g.altar = map, {}, {}, nil, nil, nil, nil
  g.menhirs = { { x = 8, y = 6 } }
  local p = g.player
  p.x, p.y, p.hp, p.maxHp = hx, hy, 500, 500
  local m = Entities.boss(Entities.floorBosses[27], bx, by, 0, 27)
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

function t.she_has_floor_27_and_stones_to_hide_behind()
  eq(Entities.bossFor(27).id, "washerwoman")
  for seed = 1, 30 do
    local g = Game.new(seed)
    g:newFloor(27)
    eq(g.boss.def.id, "washerwoman")
    assert(g.boss.keenDmg[1] > 0 and #g.menhirs > 0)
    local map, p = g.map, g.player
    local inHers, s0 = 0, g.stairs
    for _, s in ipairs(g.menhirs) do
      eq(map:get(s.x, s.y), T.WALL)
      for dy = -1, 1 do
        for dx = -1, 1 do
          assert((dx == 0 and dy == 0) or map:isWalkable(s.x + dx, s.y + dy), "clear all round")
        end
      end
      assert(not g:monsterAt(s.x, s.y) and not g:hasItemAt(s.x, s.y) and not (p.x == s.x and p.y == s.y))
      for _, r in ipairs(g.rooms) do
        if s0.x >= r.x and s0.x < r.x + r.w and s0.y >= r.y and s0.y < r.y + r.h
            and s.x >= r.x and s.x < r.x + r.w and s.y >= r.y and s.y < r.y + r.h then inHers = inHers + 1 end
      end
    end
    local dist = map:distances(p.x, p.y)
    assert(dist[map:idx(g.stairs.x, g.stairs.y)], "the stairs can be reached")
    g:newFloor(28)
    eq(g.menhirs, nil)
  end
end

function t.in_the_open_it_hurts()
  local g, m = ford(8, 3, 4, 3)
  g:monsterAct(m)
  eq(m.charge, 4); assert(m.zone[g.map:idx(8, 3)])
  local hp = g.player.hp
  for _ = 1, 3 do g:monsterAct(m) end
  eq(g.player.hp, hp, "not yet")
  g:monsterAct(m)
  assert(g.player.hp < hp and saw(g, "keen"))
  eq(m.charge, nil); eq(m.zone, nil); eq(m.dazed, 1)
end

function t.behind_a_stone_it_does_not()
  local g, m = ford(10, 4, 5, 6)
    g:monsterAct(m)
  assert(m.zone, "drawing breath")
  eq(m.zone[g.map:idx(10, 6)], nil, "the stone's shadow")
  local hp = g.player.hp
  g:playerAction({ type = "move", dx = 0, dy = 1 })
  g:playerAction({ type = "move", dx = 0, dy = 1 })
  g:playerAction({ type = "wait" })
  g:playerAction({ type = "wait" })
  assert(saw(g, "keen"))
  eq(g.player.hp, hp)
  assert(not g.menhirs[1].broken, "it takes more than that, early on")
end

function t.the_lee_of_a_stone()
  local Menhirs = require("src.core.menhirs")
  local function lee(fx, fy)
    local out = {}
    Menhirs.lee({ x = 5, y = 5 }, fx, fy, function(x, y) out[#out + 1] = x .. "," .. y end)
    table.sort(out)
    return table.concat(out, " ")
  end
  eq(lee(1, 5), "6,4 6,5 6,6")
  eq(lee(9, 5), "4,4 4,5 4,6")
  eq(lee(5, 1), "4,6 5,6 6,6")
  eq(lee(2, 2), "5,6 6,5 6,6")
end

function t.late_on_the_stone_comes_down()
  local g, m = ford(9, 3, 5, 6)
  m.phase, m.hp = 3, 60
  g:monsterAct(m)
  assert(m.zone)
  g.player.x, g.player.y = 9, 6
  for _ = 1, 4 do g:monsterAct(m) end
  assert(g.menhirs[1].broken and saw(g, "menhir_falls"))
  eq(g.map:get(8, 6), T.FLOOR)
  eq(g:menhirAt(8, 6), nil)
  assert(g.map:isVisible(5, 6), "and now she can see you")
end

function t.her_own_lights_are_not_spared()
  local g, m = ford(8, 3, 4, 3)
  m.hp = math.floor(m.maxHp * 0.55)
  g:monsterAct(m)
  assert(#g.monsters > 1)
  local o = g.monsters[2]
  eq(o.def.id, "will_o_wisp")
  m.cooldown = 0
  g:monsterAct(m)
  assert(m.zone)
  o.x, o.y, o.hp = 6, 3, 500
  for _ = 1, 4 do g:monsterAct(m) end
  assert(o.hp < 500)
end

function t.the_bot_hides()
  for _, spot in ipairs({ { 10, 4 }, { 9, 4 }, { 10, 8 } }) do
    local g, m = ford(spot[1], spot[2], 5, 6)
    g.player.inventory = {}
    g:monsterAct(m)
    assert(m.zone)
    local hp = g.player.hp
    for _ = 1, 4 do g:playerAction(Bot.decide(g, "clever")) end
    assert(saw(g, "keen"))
    eq(g.player.hp, hp, "from " .. spot[1] .. "," .. spot[2])
  end
end

function t.examine_and_saving_mid_breath_and_the_feat()
  local g, m = ford(8, 3, 4, 3)
  for _, line in ipairs(Examine.traits(m)) do assert(#line <= 40, line) end
  g:monsterAct(m)
  local lines = Examine.traits(m)
  assert(table.concat(lines, "|"):find("KEENING in 4: get behind something", 1, true))
  for _, line in ipairs(lines) do assert(#line <= 40, line) end
  local stones = 0
  for _, e in ipairs(Examine.targets(g)) do if e.kind == "menhir" then stones = stones + 1 end end
  eq(stones, 1)
  local g2 = assert(Game.deserialize(g:serialize()))
  eq(g2.boss.charge, 4); eq(g2.menhirs[1].x, 8)
  for _ = 1, 4 do g2:monsterAct(g2.boss) end
  assert(g2.player.hp < 500)
  m.hp = 0
  g:killMonster(m)
  assert(not g.stairsSealed and g.achievements.unlocked.laundry_day)
end

return t
