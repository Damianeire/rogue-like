-- The Flooded Halls (floor 16 down): Sump Hags under the water, Thunder Eels that charge up and shock

local Game = require("src.core.game")
local Map = require("src.core.map")
local Entities = require("src.core.entities")
local Examine = require("src.core.examine")
local Throwing = require("src.core.throwing")
local Items = require("src.core.items")
local RNG = require("src.core.rng")
local Bot = require("src.core.bot")

local T = Map.T
local t = {}

local function eq(a, b, msg)
  if a ~= b then error((msg or "values differ") .. ": " .. tostring(a) .. " ~= " .. tostring(b), 2) end
end

-- A lit room 2..12 x 2..8 on floor 16, a tough hero at (3,4) and one monster at (x, y).
local function room(id, x, y)
  local g = Game.new(7)
  g.depth = 16
  local map = Map.new(13, 9)
  for my = 2, 8 do for mx = 2, 12 do map:set(mx, my, T.FLOOR) end end
  g.map, g.items, g.traps, g.merchant = map, {}, {}, nil
  local p = g.player
  p.x, p.y, p.hp, p.maxHp = 3, 4, 500, 500
  local m = Entities.monster(Entities.byId[id], x, y, 16)
  g.monsters = { m }
  g:updateFOV()
  g.playerDist = map:distances(p.x, p.y, 30)
  return g, m
end

local function saw(g, name)
  for _, ev in ipairs(g.events) do if ev.name == name then return ev.data end end
  return nil
end

local function move(g, dx, dy) return g:playerAction({ type = "move", dx = dx, dy = dy }) end

function t.a_hag_waits_under_the_water()
  local g, m = room("sump_hag", 8, 4)
  assert(m.sunk)
  eq(#g:visibleMonsters(), 0, "ripples aren't a monster in view")
  for _ = 1, 10 do g:monsterAct(m) end
  assert(m.sunk and m.x == 8 and m.y == 4, "it only waits")
  assert(saw(g, "ripples"), "but you notice the ripples")
  eq(g.stats.ripples, 1, "once")
end

function t.beside_it_you_are_ambushed()
  local g, m = room("sump_hag", 4, 4)
  g.player.buffs = {}
  local hp = g.player.hp
  g:monsterAct(m)
  assert(not m.sunk and m.awake)
  assert(g.player.hp < hp, "and that blow always lands")
  eq(saw(g, "surface").struck, nil)
  eq(m.pounce, nil)
end

function t.striking_the_ripples_always_hits()
  for seed = 1, 15 do
    local g, m = room("sump_hag", 4, 4)
    g.rng = RNG.new(seed)
    local hp = m.hp
    move(g, 1, 0)
    assert(m.hp < hp, "struck")
    assert(not m.sunk, "and hauled up")
    eq(saw(g, "surface").struck, true)
    assert(g.achievements.unlocked.troubled_waters)
  end
end

function t.badly_hurt_it_dives_once_and_comes_back()
  local g, m = room("sump_hag", 5, 4)
  g:surface(m)
  m.hp = 10
  assert(g:dive(m))
  assert(m.sunk and m.hunting)
  g:lurkAct(m)
  assert(math.abs(m.x - 3) + math.abs(m.y - 4) > 2, "it swims off first")
  for _ = 1, 20 do if m.sunk then g:lurkAct(m) end end
  assert(not m.sunk, "then it comes back for you")
  assert(g.player.hp < g.player.maxHp)
  eq(g:dive(m), false, "only once")
end

function t.it_keeps_to_the_water()
  local g, m = room("sump_hag", 5, 4)
  g:surface(m)
  m.hp = 10
  g.map:set(5, 4, T.OPEN_DOOR)
  eq(g:dive(m), false, "no diving in a doorway")
end

function t.nothing_thrown_reaches_it()
  local g, m = room("sump_hag", 6, 4)
  eq(#Throwing.targets(g, Items.defs.throwing_knife), 0)
  local far = Entities.monster(Entities.byId.cave_troll, 7, 4, 16)
  g.monsters[2] = far
  eq((Throwing.flight(g, 7, 4)), far, "a knife sails over it")
  g:surface(m)
  assert(#Throwing.targets(g, Items.defs.throwing_knife) >= 1)
end

function t.an_eel_gives_two_turns_warning()
  local g, m = room("thunder_eel", 4, 4)
  m.awake = true
  g:monsterAct(m)
  eq(m.charge, 2)
  assert(saw(g, "charging"))
  local hp = g.player.hp
  g:monsterAct(m)
  eq(g.player.hp, hp, "not yet")
  g:monsterAct(m)
  assert(g.player.hp < hp, "now")
  eq(m.charge, nil); eq(m.zone, nil)
end

function t.two_steps_from_beside_it_is_enough()
  local g, m = room("thunder_eel", 5, 4)
  g.player.x = 6
  g.playerDist = g.map:distances(6, 4, 30)
  m.awake = true
  g:monsterAct(m)
  eq(m.charge, 2)
  local hp = g.player.hp
  move(g, 1, 0)
  move(g, 1, 0)
  assert(saw(g, "shock"), "it went off")
  eq(g.player.hp, hp, "and you weren't there")
end

function t.its_lightning_hits_other_monsters()
  local g, m = room("thunder_eel", 5, 4)
  local rat = Entities.monster(Entities.byId.giant_rat, 5, 5, 1)
  local other = Entities.monster(Entities.byId.thunder_eel, 6, 4, 16)
  local hag = Entities.monster(Entities.byId.sump_hag, 5, 3, 16)
  g.monsters = { m, rat, other, hag }
  m.charge, m.zone = 1, g.map:distances(5, 4, 2)
  g:shockAct(m)
  assert(rat.hp <= 0, "the rat is cooked")
  assert(g.achievements.unlocked.conductor)
  eq(other.hp, other.maxHp, "eels don't mind")
  assert(hag.hp < hag.maxHp and not hag.sunk, "and a hag is flushed out")
end

function t.walls_keep_it_out()
  local g, m = room("thunder_eel", 5, 4)
  for y = 1, 9 do g.map:set(4, y, T.WALL) end
  m.awake = true
  g:updateFOV()
  eq(g:shockAct(m), false)
end

function t.the_bot_steps_clear()
  local g, m = room("thunder_eel", 4, 4)
  m.awake = true
  m.hp = 400
  g:monsterAct(m)
  local hp = g.player.hp
  for _ = 1, 2 do
    local a = Bot.decide(g, "clever")
    g:playerAction(a)
  end
  assert(saw(g, "shock"))
  eq(g.player.hp, hp)
end

function t.they_live_in_the_flooded_halls_only()
  local rng, seen = RNG.new(3), {}
  for _ = 1, 400 do seen[Entities.pick(rng, 17).id] = true end
  assert(seen.sump_hag and seen.thunder_eel and seen.cave_troll and seen.grudgebones)
  for _ = 1, 400 do
    local id = Entities.pick(rng, 16, 15).id      -- what the dark sends to floor 15
    assert(id ~= "sump_hag" and id ~= "thunder_eel")
  end
  for seed = 1, 6 do
    local g = Game.new(seed)
    g:newFloor(16)
    for _, m in ipairs(g.monsters) do
      if m.def.lurks then assert(m.guard or m.dicing or m.sunk) end
      assert(not (m.guard and m.sunk), "guards stay in sight")
      assert(not (m.vaultKey and m.def.lurks), "the key isn't at the bottom of a puddle")
    end
  end
end

function t.fewer_of_them_below_the_landlord_and_slower_to_grow()
  local troll = Entities.byId.cave_troll
  local function hp(d) return Entities.monster(troll, 1, 1, d).hp end
  eq(hp(15), math.floor(41 * (1 + Entities.TUNING.hpGrowth * 9) + 0.5), "floors 1 to 15 as they were")
  assert(hp(17) > hp(15))
  assert(hp(17) - hp(15) < (hp(15) - hp(13)) * 0.7, "gentler from here")
  local n14, n16 = 0, 0
  for seed = 1, 8 do
    local g = Game.new(seed)
    g:newFloor(14); n14 = n14 + #g.monsters
    g:newFloor(16); n16 = n16 + #g.monsters
  end
  assert(n16 < n14 * 0.7 and n16 > n14 * 0.3, n16 .. " against " .. n14)
end

function t.they_save_and_load()
  local g, m = room("thunder_eel", 4, 4)
  m.awake = true
  g:monsterAct(m)
  g.monsters[2] = Entities.monster(Entities.byId.sump_hag, 9, 7, 16)
  local g2 = assert(Game.deserialize(g:serialize()))
  eq(g2.monsters[1].charge, 2)
  assert(g2.monsters[1].zone[g2.map:idx(5, 4)])
  assert(g2.monsters[2].sunk)
  g2:monsterAct(g2.monsters[1])
end

function t.examine_explains_them()
  local g, m = room("sump_hag", 8, 4)
  local function has(mon, s)
    for _, l in ipairs(Examine.traits(mon)) do if l:find(s, 1, true) then return true end end
    return false
  end
  assert(has(m, "Strike the ripples"))
  assert(not has(m, "Asleep"))
  local e = Entities.monster(Entities.byId.thunder_eel, 4, 4, 16)
  assert(has(e, "Charges, then"))
  e.charge = 1
  assert(has(e, "CHARGING: 1 turn left"))
  assert(#Examine.targets(g) >= 1)
end

return t
