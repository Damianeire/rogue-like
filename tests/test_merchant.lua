-- The wandering merchant (src/core/merchant.lua, Game:openShop / buy / leaveShop)

local Game = require("src.core.game")
local Merchant = require("src.core.merchant")
local Items = require("src.core.items")
local Bot = require("src.core.bot")
local Entities = require("src.core.entities")
local Map = require("src.core.map")

local T = Map.T
local t = {}

-- A game on floor `depth` where she has turned up (searching seeds from `from`).
local function withMerchant(depth, from)
  for seed = from or 1, (from or 1) + 400 do
    local g = Game.new(seed)
    g:newFloor(depth)
    if g.merchant then return g end
  end
  error("no merchant found")
end

local function inside(room, p)
  return p.x >= room.x and p.x < room.x + room.w and p.y >= room.y and p.y < room.y + room.h
end

function t.she_turns_up_sometimes_never_on_floor_one_or_boss_floors()
  local seen, tries = 0, 0
  for seed = 1, 200 do
    local g = Game.new(seed)
    assert(not g.merchant, "never on floor 1")
    g:newFloor(3)
    assert(not g.merchant, "never on a boss floor")
    g:newFloor(4)
    tries = tries + 1
    if g.merchant then seen = seen + 1 end
  end
  local share = seen / tries
  assert(share > Merchant.CHANCE - 0.12 and share < Merchant.CHANCE + 0.12, "turns up about as often as CHANCE: " .. share)
end

function t.she_stands_somewhere_sensible()
  for k = 1, 20 do
    local g = withMerchant(5, k * 37)
    local mc, map = g.merchant, g.map
    assert(map:get(mc.x, mc.y) == T.FLOOR)
    assert(map:isBlocked(mc.x, mc.y) and not map:isWalkable(mc.x, mc.y), "nobody walks through her")
    assert(not g:monsterAt(mc.x, mc.y) and not g:hasItemAt(mc.x, mc.y))
    for _, room in ipairs(g.rooms) do
      if inside(room, mc) then
        assert(not inside(room, g.stairs), "not in the stairs room")
        assert(not inside(room, g.player), "not in the room you arrive in")
      end
    end
    assert(#mc.stock == 4)
    for _, e in ipairs(mc.stock) do assert(e.item.def and e.price > 0 and e.price % 50 == 0) end
    assert(mc.stock[1].item.def.slot and mc.stock[2].item.def.slot, "two pieces of gear")
    assert(mc.stock[3].item.def.effect == "heal", "a potion")
    local other = mc.stock[4].item.def
    assert(not other.slot and other.effect ~= "heal" and other.effect ~= "box")
  end
end

function t.she_never_moves_the_games_own_dice()
  -- same seed, same floor: the game's rng ends up in the same state whether or not she can appear
  local a = Game.new(77)
  a:newFloor(5)
  local saved = Merchant.CHANCE
  Merchant.CHANCE = 0
  local b = Game.new(77)
  b:newFloor(5)
  Merchant.CHANCE = saved
  assert(a.rng.state == b.rng.state, "the merchant must use her own random stream")
end

function t.prices_grow_with_quality_and_depth()
  local plain = Items.create("longsword", 0)
  local fine = Items.create("longsword", 1)
  assert(Merchant.price(fine, 4) > Merchant.price(plain, 4))
  assert(Merchant.price(plain, 8) > Merchant.price(plain, 2))
  assert(Merchant.price(Items.create("potion"), 2) < Merchant.price(plain, 2))
end

local function stepToward(g)
  local mc, p = g.merchant, g.player
  -- stand the hero right next to her
  for _, d in ipairs(Map.DIRS) do
    local x, y = mc.x + d[1], mc.y + d[2]
    if g.map:isWalkable(x, y) and not g:monsterAt(x, y) then
      p.x, p.y = x, y
      return mc.x - x, mc.y - y
    end
  end
  error("nowhere to stand")
end

function t.bumping_opens_the_stall_buying_costs_renown()
  local g = withMerchant(4)
  g.monsters = {}
  local dx, dy = stepToward(g)
  local turn = g.turn
  assert(g:playerAction({ type = "move", dx = dx, dy = dy }) == false, "opening the stall takes no turn")
  assert(g.shop == g.merchant and g.turn == turn)
  assert(g:playerAction({ type = "wait" }) == false, "only buying or leaving while the stall is open")
  g.viewers = 0
  assert(not g:playerAction({ type = "buy", index = 3 }), "can't buy with no renown")
  g.viewers = 50000
  g.achievements.unlocked.name_dropper = 1   -- its renown bonus would muddy the sums
  local peak = g.peakViewers
  local before = g:inventoryCount()
  local price = g.merchant.stock[3].price
  assert(g:playerAction({ type = "buy", index = 3 }))
  assert(g.viewers == 50000 - price, "renown drops by the price")
  assert(g.peakViewers >= peak, "peak renown (the Hall of Legends) is untouched")
  assert(g:inventoryCount() == before + 1)
  assert(not g:playerAction({ type = "buy", index = 3 }), "sold is sold")
  assert(g.turn == turn, "browsing takes no turns")
  assert(g:playerAction({ type = "leave" }))
  assert(not g.shop)
end

function t.monsters_cannot_walk_through_her()
  local g = withMerchant(5)
  local mc = g.merchant
  local dist = g.map:distances(g.player.x, g.player.y)
  assert(dist[g.map:idx(mc.x, mc.y)] == nil, "paths go round her")
end

function t.the_stall_survives_save_and_load()
  local g = withMerchant(7, 50)
  g.monsters = {}
  local dx, dy = stepToward(g)
  g:playerAction({ type = "move", dx = dx, dy = dy })
  g.viewers = 99999
  g:playerAction({ type = "buy", index = 4 })
  local h = assert(Game.deserialize(g:serialize()))
  assert(h.shop and h.shop == h.merchant, "the open stall is still her")
  assert(h.merchant.stock[4].sold)
  assert(h.map:isBlocked(h.merchant.x, h.merchant.y))
end

function t.clever_bot_buys_what_it_needs_and_the_dumb_one_walks_on()
  local g = withMerchant(4)
  g.monsters = {}
  local dx, dy = stepToward(g)
  g:playerAction({ type = "move", dx = dx, dy = dy })
  g.viewers = 3000
  local a = Bot.chooseShop(g, "dumb")
  assert(a.type == "leave")
  g.viewers = 1e6
  local bought = 0
  for _ = 1, 10 do
    if not g.shop then break end
    local act = Bot.step(g, "clever")
    if act.type == "buy" then bought = bought + 1 end
  end
  assert(bought >= 2, "with money to burn it buys at least a potion and the other consumable")
  assert(not g.shop, "and then leaves")
end

function t.clever_bot_walks_over_to_her()
  local g = withMerchant(4, 3)
  g.monsters = {}
  g.viewers = 1e6
  g.merchant.seen = true
  g.map:revealAll()
  local opened = false
  for _ = 1, 300 do
    Bot.step(g, "clever")
    if g.shop or g.merchant.visits > 0 then opened = true break end
  end
  assert(opened, "the clever bot goes shopping")
end

function t.examine_lists_her_after_monsters()
  local Examine = require("src.core.examine")
  local g = withMerchant(5, 9)
  g.monsters = {}
  local mc = g.merchant
  g.player.x, g.player.y = mc.x, mc.y + 1
  if not g.map:isWalkable(g.player.x, g.player.y) then g.player.x, g.player.y = mc.x, mc.y - 1 end
  g:updateFOV()
  local found
  for _, tg in ipairs(Examine.targets(g)) do if tg.kind == "merchant" then found = tg end end
  assert(found and found.ref == mc)
end

function t.first_purchase_earns_name_dropper()
  local g = withMerchant(4)
  g.monsters = {}
  local dx, dy = stepToward(g)
  g:playerAction({ type = "move", dx = dx, dy = dy })
  g.viewers = 50000
  assert(g:playerAction({ type = "buy", index = 3 }))
  assert(g.achievements.unlocked.name_dropper, "Name Dropper on the first purchase")
end

return t
