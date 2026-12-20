-- Status effects: poisoned, on fire, stunned (src/core/status.lua, Game:inflict, Game:tickStatuses)

local Game = require("src.core.game")
local Map = require("src.core.map")
local Items = require("src.core.items")
local Entities = require("src.core.entities")
local Examine = require("src.core.examine")
local Status = require("src.core.status")
local RNG = require("src.core.rng")

local T = Map.T
local t = {}

local function eq(a, b, msg)
  if a ~= b then error((msg or "values differ") .. ": " .. tostring(a) .. " ~= " .. tostring(b), 2) end
end

local function arena(w, h, px, py)
  local g = Game.new(5)
  g.depth = 6
  local map = Map.new(w + 2, h + 2)
  for y = 2, h + 1 do for x = 2, w + 1 do map:set(x, y, T.FLOOR) end end
  g.map, g.monsters, g.items, g.merchant, g.boss = map, {}, {}, nil, nil
  g.player.x, g.player.y = px, py
  g.player.hp, g.player.maxHp = 100, 100
  g.player.inventory = {}
  g.floorTimer = 500
  g.omenNext = 1e9
  g:updateFOV()
  g.playerDist = map:distances(px, py, 30)
  return g
end

local function add(g, id, x, y)
  local m = Entities.monster(Entities.byId[id], x, y, g.depth)
  m.awake = true
  g.monsters[#g.monsters + 1] = m
  return m
end

-- an rng whose every roll is a sure thing (chance() always true)
local function sureRng()
  local r = RNG.new(1)
  r.chance = function() return true end
  return r
end

function t.stacking_rules()
  local e = {}
  assert(Status.apply(e, "poison", 4, 1, "Imp"))
  Status.apply(e, "poison", 4, 1, "Imp")
  eq(Status.turns(e, "poison"), 8, "poison adds up")
  Status.apply(e, "poison", 4, 1, "Imp")
  eq(Status.turns(e, "poison"), Status.POISON_CAP, "up to the cap")
  Status.apply(e, "burning", 3, 2)
  Status.apply(e, "burning", 2, 2)
  eq(Status.turns(e, "burning"), 3, "fire only tops up")
  assert(Status.apply(e, "stun", 1))
  eq(Status.apply(e, "stun", 1), false, "no stun on top of a stun")
  eq(Status.pending(e), 8 * 1 + 3 * 2, "pending damage counts the ticking ones")
  local list = Status.list(e)
  eq(#list, 3); eq(list[1].id, "poison"); eq(list[2].id, "burning"); eq(list[3].id, "stun")
  Status.clear(e, "poison")
  eq(#Status.list(e, list), 2, "the list shrinks")
  eq(Status.apply(e, "nonsense", 3), false)
end

function t.poison_ticks_the_hero_each_turn_then_wears_off()
  local g = arena(8, 5, 3, 3)
  assert(g:inflict(g.player, "poison", 3, 1, "Imp"))
  local hp = g.player.hp
  for _ = 1, 3 do g:playerAction({ type = "wait" }) end
  eq(g.player.hp, hp - 3, "one a turn, three turns")
  eq(Status.has(g.player, "poison"), false, "worn off")
  g:playerAction({ type = "wait" })
  assert(g.player.hp >= hp - 3, "no more after it wears off")
end

function t.a_healing_potion_cures_poison_even_at_full_health()
  local g = arena(8, 5, 3, 3)
  g:inflict(g.player, "poison", 5, 1, "Imp")
  g:addToInventory(Items.create("potion"))
  eq(g:playerAction({ type = "use", index = 1 }), true, "drinkable when poisoned at full health")
  eq(Status.has(g.player, "poison"), false, "cured")
end

function t.poison_can_kill_and_names_the_culprit()
  local g = arena(8, 5, 3, 3)
  g.player.hp = 1
  g:inflict(g.player, "poison", 3, 1, "Imp")
  g:playerAction({ type = "wait" })
  assert(g.dead, "the poison finished the job")
  eq(g.deathCause, "Imp")
end

function t.monsters_afflict_on_a_hit()
  local cases = { imp = "poison", will_o_wisp = "burning", mud_golem = "stun" }
  for id, status in pairs(cases) do
    local g = arena(8, 5, 3, 3)
    local m = add(g, id, 4, 3)
    m.acc = 50
    g.rng = sureRng()
    g:attack(m, g.player)
    assert(Status.has(g.player, status), id .. " leaves " .. status)
    eq(Status.get(g.player, status).from, m.name)
  end
  -- a miss does nothing
  local g = arena(8, 5, 3, 3)
  local m = add(g, "imp", 4, 3)
  m.acc = -100
  g:attack(m, g.player)
  eq(Status.has(g.player, "poison"), false, "a miss doesn't sting")
end

function t.a_stunned_monster_loses_its_turn_and_isnt_stunned_twice_running()
  local g = arena(8, 5, 3, 3)
  local m = add(g, "giant_rat", 4, 3)
  m.acc = 50
  assert(g:inflict(m, "stun", 1))
  local hp = g.player.hp
  g:playerAction({ type = "wait" })
  eq(g.player.hp, hp, "stunned: it didn't bite")
  eq(Status.has(m, "stun"), false, "over after one turn")
  eq(g:inflict(m, "stun", 1), false, "no stun on the very next turn")
  g:playerAction({ type = "wait" })
  assert(g:inflict(m, "stun", 1), "fair game again a turn later")
end

function t.bosses_cannot_be_stunned()
  local g = arena(8, 5, 3, 3)
  local b = Entities.boss(Entities.bossById.ogre_brute, 5, 3, 0)
  g.monsters[1] = b
  eq(g:inflict(b, "stun", 1), false)
  assert(g:inflict(b, "burning", 3, 2), "but they burn like anyone")
end

function t.a_stunned_hero_cant_be_stunned_again_straight_away()
  local g = arena(8, 5, 3, 3)
  local m = add(g, "mud_golem", 4, 3)
  m.acc, m.speed = 50, 100
  g.rng = sureRng()
  g:attack(m, g.player)
  assert(Status.has(g.player, "stun"))
  local x = g.player.x
  -- the lost turn: the golem hits again during it, but can't stun again
  g:playerAction({ type = "move", dx = -1, dy = 0 })
  eq(g.player.x, x, "lost the turn")
  eq(Status.has(g.player, "stun"), false, "the golem's next blow can't chain the stun")
  g:playerAction({ type = "move", dx = -1, dy = 0 })
  eq(g.player.x, x - 1, "free to move")
end

function t.blunt_weapons_stun_on_a_crit()
  local g = arena(8, 5, 3, 3)
  local m = add(g, "cave_troll", 4, 3)
  g.player.weapon = Items.create("flanged_mace")
  g.player.buffs.test = { stat = "accuracy", amount = 50, turns = 99 }
  g.player.base = { attack = 0, defence = 0, accuracy = 0, evasion = 0, crit = 100, maxHp = 20 }
  g:attack(g.player, m)
  assert(Status.has(m, "stun"), "a crushing blow stuns")
  -- a blade doesn't
  local g2 = arena(8, 5, 3, 3)
  local m2 = add(g2, "cave_troll", 4, 3)
  g2.player.weapon = Items.create("short_sword")
  g2.player.buffs.test = { stat = "accuracy", amount = 50, turns = 99 }
  g2.player.base = g.player.base
  g2:attack(g2.player, m2)
  eq(Status.has(m2, "stun"), false, "a sword cuts, it doesn't stun")
end

function t.an_oil_flask_sets_its_target_alight()
  local g = arena(10, 5, 3, 3)
  local m = add(g, "cave_troll", 7, 3)
  m.hp, m.maxHp = 200, 200
  local flask = Items.create("oil_flask")
  g:addToInventory(flask)
  assert(g:playerAction({ type = "throw", index = 1, x = 7, y = 3 }), "thrown")
  -- the burn it took on impact, then one tick at the end of that turn
  assert(Status.has(m, "burning"), "still burning")
  local hp = m.hp
  m.x, m.y = 10, 3     -- (keep it out of reach so it doesn't matter what it does)
  g:playerAction({ type = "wait" })
  eq(m.hp, hp - 2, "two a turn")
end

function t.fire_kills_count_as_kills()
  local g = arena(8, 5, 3, 3)
  local m = add(g, "giant_rat", 7, 3)
  m.hp = 2
  g:inflict(m, "burning", 3, 2, "Oil Flask")
  local kills, xp = g.stats.kills, g.player.xp
  g:playerAction({ type = "wait" })
  eq(#g.monsters, 0, "burnt up")
  eq(g.stats.kills, kills + 1)
  assert(g.player.xp > xp or g.player.level > 1, "and worth the XP")
end

function t.burning_never_splits_a_jelly()
  local g = arena(8, 5, 3, 3)
  local m = add(g, "quiverjelly", 7, 3)
  m.hp = 20
  g:inflict(m, "burning", 3, 2)
  g:playerAction({ type = "wait" })
  eq(#g.monsters, 1, "fire seals it")
end

function t.statuses_survive_a_save()
  local g = arena(8, 5, 3, 3)
  local m = add(g, "giant_rat", 7, 3)
  g:inflict(g.player, "poison", 4, 1, "Imp")
  g:inflict(m, "burning", 3, 2)
  local g2 = assert(Game.deserialize(g:serialize()))
  eq(Status.turns(g2.player, "poison"), 4)
  eq(Status.get(g2.player, "poison").from, "Imp")
  eq(Status.turns(g2.monsters[1], "burning"), 3)
end

function t.an_old_save_stun_counter_becomes_a_status()
  local g = arena(8, 5, 3, 3)
  g.player.stunned = 1
  local g2 = assert(Game.deserialize(g:serialize()))
  eq(g2.player.stunned, nil)
  eq(Status.turns(g2.player, "stun"), 1)
end

function t.examine_lists_habits_and_current_statuses()
  local g = arena(8, 5, 3, 3)
  local imp = add(g, "imp", 5, 3)
  local function has(list, text)
    for _, l in ipairs(list) do if l:find(text, 1, true) then return true end end
    return false
  end
  assert(has(Examine.traits(imp), "poison"), "the sting is mentioned")
  g:inflict(imp, "burning", 3, 2)
  assert(has(Examine.traits(imp), "On fire"), "and that it's burning")
end

function t.clever_bot_drinks_when_the_poison_could_finish_it()
  local Bot = require("src.core.bot")
  local g = arena(8, 5, 3, 3)
  g:addToInventory(Items.create("potion"))
  g.player.hp = 3
  g:inflict(g.player, "poison", 4, 1, "Imp")
  local a = Bot.decide(g, "clever")
  eq(a.type, "use", "drinks")
  eq(g.player.inventory[a.index].id, "potion")
end

return t
