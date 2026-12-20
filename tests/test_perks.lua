-- Level-up perks (src/core/perks.lua, Game:queuePerk / choosePerk)

local Game = require("src.core.game")
local Map = require("src.core.map")
local Items = require("src.core.items")
local Entities = require("src.core.entities")
local Perks = require("src.core.perks")
local Status = require("src.core.status")
local Bot = require("src.core.bot")

local T = Map.T
local t = {}

local function eq(a, b, msg)
  if a ~= b then error((msg or "values differ") .. ": " .. tostring(a) .. " ~= " .. tostring(b), 2) end
end

local function arena(w, h, px, py)
  local g = Game.new(5)
  g.depth = 4
  local map = Map.new(w + 2, h + 2)
  for y = 2, h + 1 do for x = 2, w + 1 do map:set(x, y, T.FLOOR) end end
  g.map, g.monsters, g.items, g.merchant, g.boss, g.traps = map, {}, {}, nil, nil, {}
  g.player.x, g.player.y = px, py
  g.player.inventory = {}
  g.floorTimer = 500
  g.omenNext = 1e9
  g:updateFOV()
  return g
end

-- Offers exactly these perks (for choosing a particular one in a test).
local function offer(g, ids)
  g.perkOffer = { offer = ids, level = g.player.level }
end

function t.every_perk_is_described_and_short()
  for _, d in ipairs(Perks.defs) do
    assert(d.name and d.text and d.flavour, d.id .. " has its words")
    assert(#d.text <= 34 and #d.flavour <= 60, d.id .. " fits on its card")
  end
end

function t.a_level_up_offers_three_different_perks_and_waits()
  local g = arena(6, 3, 3, 3)
  g:gainXp(g.player.xpNext)
  assert(g.perkOffer, "an offer")
  local o = g.perkOffer.offer
  eq(#o, 3)
  assert(o[1] ~= o[2] and o[2] ~= o[3] and o[1] ~= o[3], "all different")
  local turn = g.turn
  eq(g:playerAction({ type = "wait" }), false, "nothing else until you choose")
  eq(g.turn, turn)
  eq(g:playerAction({ type = "perk", index = 2 }), true)
  eq(g.perks[1], o[2])
  eq(g.perkOffer, nil)
  eq(g.turn, turn, "choosing takes no turn")
end

function t.two_level_ups_at_once_mean_two_choices()
  local g = arena(6, 3, 3, 3)
  g:gainXp(500)
  assert(g.player.level >= 3)
  local n = 0
  while g.perkOffer do g:choosePerk(1); n = n + 1 end
  eq(n, g.player.level - 1, "one perk per level gained")
end

function t.stat_perks_add_up()
  local g = arena(6, 3, 3, 3)
  local hp, atk = g:stat("maxHp"), g:stat("attack")
  offer(g, { "thick_skin", "heavy_hands", "keen_eye" }); g:choosePerk(1)
  offer(g, { "thick_skin", "heavy_hands", "keen_eye" }); g:choosePerk(1)
  offer(g, { "thick_skin", "heavy_hands", "keen_eye" }); g:choosePerk(2)
  eq(g:stat("maxHp"), hp + 10, "two helpings of Thick Skin")
  eq(g.player.maxHp, hp + 10, "and the bar grows")
  eq(g:stat("attack"), atk + 1)
end

function t.second_wind_heals_on_a_kill()
  local g = arena(6, 3, 3, 3)
  offer(g, { "second_wind" }); g:choosePerk(1)
  g.player.hp = 5
  local m = Entities.monster(Entities.byId.giant_rat, 4, 3, 1)
  g.monsters = { m }
  g:killMonster(m)
  assert(g.player.hp >= 6, "healed by the kill")
end

function t.strong_stomach_makes_potions_better()
  local g = arena(6, 3, 3, 3)
  offer(g, { "strong_stomach" }); g:choosePerk(1)
  g.player.maxHp, g.player.hp = 100, 50
  g:addToInventory(Items.create("potion"))
  g:playerAction({ type = "use", index = 1 })
  eq(g.player.hp, 50 + 12 + 4)
end

function t.long_wick_lengthens_the_torch()
  local g = Game.new(3)
  g:newFloor(2)
  local base = g.floorTimer
  offer(g, { "long_wick" }); g:choosePerk(1)
  g:newFloor(2)
  eq(g.floorTimer, base + 40)
end

function t.knife_hand_adds_to_thrown_knives()
  local g = arena(6, 3, 3, 3)
  local lo, hi = g:throwDamage(Items.defs.throwing_knife)
  offer(g, { "knife_hand" }); g:choosePerk(1)
  local lo2, hi2 = g:throwDamage(Items.defs.throwing_knife)
  eq(lo2, lo + 2); eq(hi2, hi + 2)
end

function t.iron_gut_and_hard_head_are_immunities_offered_once()
  local g = arena(6, 3, 3, 3)
  g:inflict(g.player, "poison", 4, 1, "Imp")
  offer(g, { "iron_gut" }); g:choosePerk(1)
  eq(Status.has(g.player, "poison"), false, "taking it cures you too")
  eq(g:inflict(g.player, "poison", 4, 1, "Imp"), false, "no more poison")
  offer(g, { "hard_head" }); g:choosePerk(1)
  eq(g:inflict(g.player, "stun", 1, nil, "Mud Golem"), false, "no more stuns")
  for _ = 1, 30 do
    for _, id in ipairs(Perks.offer(g.rng, g.perks)) do
      assert(id ~= "iron_gut" and id ~= "hard_head", "a once-only perk isn't offered again")
    end
  end
end

function t.bots_pick_a_perk()
  local g = arena(6, 3, 3, 3)
  offer(g, { "long_wick", "heavy_hands", "keen_eye" })
  eq(Bot.choosePerk(g, "clever").index, 2, "the clever bot goes for Attack")
  eq(Bot.choosePerk(g, "dumb").index, 1, "the dumb bot takes the first")
  Bot.step(g, "clever")
  eq(g.perkOffer, nil, "Bot.step deals with the offer")
  for _, d in ipairs(Perks.defs) do
    local found = false
    for _, id in ipairs(Bot.PERK_ORDER) do if id == d.id then found = true end end
    assert(found, "the clever bot ranks " .. d.id)
  end
end

function t.perks_survive_a_save()
  local g = arena(6, 3, 3, 3)
  offer(g, { "calluses", "light_feet", "keen_eye" }); g:choosePerk(1)
  g:gainXp(g.player.xpNext)
  local g2 = assert(Game.deserialize(g:serialize()))
  eq(g2.perks[1], "calluses")
  assert(g2.perkOffer and #g2.perkOffer.offer == 3, "a waiting choice is still waiting")
end

return t
