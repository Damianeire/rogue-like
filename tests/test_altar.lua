-- The Thirsty Stone (src/core/altar.lua, Game:openAltar / feedAltar / leaveAltar)

local Game = require("src.core.game")
local Altar = require("src.core.altar")
local Bot = require("src.core.bot")
local Examine = require("src.core.examine")
local Items = require("src.core.items")
local Map = require("src.core.map")
local RNG = require("src.core.rng")
local Status = require("src.core.status")

local T = Map.T
local t = {}

-- A game on floor `depth` with a stone, the hero standing just below it, alone.
local function withAltar(depth, from)
  for seed = from or 1, (from or 1) + 600 do
    local g = Game.new(seed)
    g:newFloor(depth)
    if g.altar then
      g.monsters = {}
      g.player.x, g.player.y = g.altar.x, g.altar.y + 1
      g:updateFOV()
      return g
    end
  end
  error("no stone found")
end

local function open(g)
  local turn = g.turn
  assert(not g:playerAction({ type = "move", dx = 0, dy = -1 }), "walking into it is free")
  assert(g.altarOpen and g.turn == turn)
end

-- A game whose first drink rolls `id`, panel open.
local function thatRolls(id)
  local from = 1
  for _ = 1, 200 do
    local g = withAltar(5, from)
    from = g.seed + 1
    if Altar.roll(Altar.drinkRng(g.seed, g.depth, 1), g.player) == id then
      open(g)
      return g
    end
  end
  error("nothing rolled " .. id)
end

function t.it_stands_somewhere_sensible_and_never_blocks_the_way()
  local seen = 0
  for seed = 1, 150 do
    local g = Game.new(seed)
    assert(not g.altar, "never on floor 1")
    g:newFloor(6)
    assert(not g.altar, "never on a boss floor")
    g:newFloor(5)
    local al = g.altar
    if al then
      seen = seen + 1
      assert(not g.vault and not g.armoury, "one special room a floor")
      assert(g.map:get(al.x, al.y) == T.FLOOR and not g.map:isWalkable(al.x, al.y))
      for dy = -1, 1 do
        for dx = -1, 1 do
          if dx ~= 0 or dy ~= 0 then assert(g.map:isWalkable(al.x + dx, al.y + dy), "room to walk round it") end
        end
      end
      assert(g.map:distances(g.player.x, g.player.y)[g.map:idx(g.stairs.x, g.stairs.y)], "stairs still reachable")
    end
  end
  assert(seen >= 10 and seen <= 80, "turns up now and then: " .. seen)
end

function t.it_never_moves_the_games_own_dice()
  local saved = Altar.CHANCE
  Altar.CHANCE = 1
  local a = Game.new(77); a:newFloor(5)
  Altar.CHANCE = 0
  local b = Game.new(77); b:newFloor(5)
  Altar.CHANCE = saved
  assert(a.rng.state == b.rng.state)
end

function t.the_odds_add_up_and_are_the_odds_you_get()
  local g = withAltar(5)
  for _, worn in ipairs({ true, false }) do
    if not worn then for _, slot in ipairs(Altar.SLOTS) do g.player[slot] = nil end end
    local rows, sum, hits = Altar.odds(g.player), 0, {}
    local r = RNG.new(5)
    for _ = 1, 20000 do
      local id = Altar.roll(r, g.player)
      hits[id] = (hits[id] or 0) + 1
    end
    for _, row in ipairs(rows) do
      sum = sum + row.pct
      assert(worn or row.def.id ~= "temper", "nothing worn: nothing to improve")
      assert(math.abs((hits[row.def.id] or 0) / 200 - row.pct) < 2, "rolled as advertised: " .. row.def.id)
    end
    assert(sum == 100, "adds up: " .. sum)
  end
end

function t.each_drink_rolls_afresh()
  local g = withAltar(5)
  local same = 0
  for seed = 1, 400 do
    local a = Altar.roll(Altar.drinkRng(seed, 5, 1), g.player)
    if a == Altar.roll(Altar.drinkRng(seed, 5, 2), g.player) then same = same + 1 end
  end
  assert(same / 400 < 0.3, "one in five or so repeat by luck, no more: " .. same / 400)
end

function t.everything_on_the_panel_has_a_picture()
  local Sprites = require("src.ui.sprites")
  for _, d in ipairs(Altar.OUTCOMES) do assert(Sprites.data[d.sprite], d.id) end
  for i = 1, 9 do assert(i == 5 or Sprites.data["altar_ring" .. i]) end
end

function t.a_drink_costs_hp_and_a_turn_and_gets_dearer()
  local g = thatRolls("vigour")
  local p = g.player
  p.hp = p.maxHp
  local price = g:altarPrice()
  assert(price == math.floor(p.maxHp * Altar.PRICE[1] + 0.5))
  local before, max, turn = p.hp, p.maxHp, g.turn
  assert(g:playerAction({ type = "offer" }))
  assert(g.turn == turn + 1)
  assert(p.maxHp == max + Altar.MAX_HP and p.hp >= before - price, "sturdier for good")
  assert(g.altar.drinks == 1 and g.altarOpen, "the panel stays up for another")
  assert(g:altarPrice() > price)
  g:refreshStats()
  assert(p.maxHp == max + Altar.MAX_HP, "it sticks")
  assert(Game.HERO_BASE.maxHp == 20, "the next hero starts as usual")
end

function t.it_never_takes_your_last_point()
  local g = withAltar(5)
  open(g)
  local price = g:altarPrice()
  g.player.hp = price
  assert(not g:playerAction({ type = "offer" }) and g.player.hp == price and g.altar.drinks == 0)
  -- poison still to come counts as spent
  g.player.hp = price + 3
  Status.apply(g.player, "poison", 5, 1)
  assert(not g:playerAction({ type = "offer" }) and g.altar.drinks == 0)
end

function t.gear_goes_in_the_pack_fine_or_better()
  local g = thatRolls("gear")
  local n = g:inventoryCount()
  g:playerAction({ type = "offer" })
  assert(g:inventoryCount() == n + 1)
  assert(g.altar.last.item.def.slot and g.altar.last.item.quality >= 1)
end

function t.tempering_improves_something_worn_by_one_step()
  local g = thatRolls("temper")
  local p = g.player
  local before = {}
  for _, slot in ipairs(Altar.SLOTS) do before[slot] = p[slot] end
  g:playerAction({ type = "offer" })
  local changed = 0
  for _, slot in ipairs(Altar.SLOTS) do
    if p[slot] ~= before[slot] then
      changed = changed + 1
      assert(p[slot].id == before[slot].id and (p[slot].quality or 0) == (before[slot].quality or 0) + 1)
    end
  end
  assert(changed == 1)
  -- masterwork can't be bettered
  p.weapon = Items.create("dagger", 2)
  for _, slot in ipairs(Altar.temperable(p)) do assert(slot ~= "weapon") end
end

function t.company_comes_awake_and_not_on_top_of_you()
  local g = thatRolls("company")
  local p = g.player
  local r = Altar.drinkRng(g.seed, g.depth, 1)
  g:altarCompany(r)
  assert(#g.monsters >= 1 and #g.monsters <= 2)
  for _, m in ipairs(g.monsters) do
    assert(m.awake and g.map:isWalkable(m.x, m.y))
    assert(math.max(math.abs(m.x - p.x), math.abs(m.y - p.y)) >= 2)
  end
  g.monsters = {}
  g:playerAction({ type = "offer" })
  assert(#g.monsters >= 1 and not g.altarOpen, "the panel gets out of the way")
end

function t.three_drinks_and_it_is_full()
  local g = withAltar(5)
  for _ = 1, Altar.DRINKS do
    if not g.altarOpen then open(g) end
    g.player.hp = g.player.maxHp
    assert(g:playerAction({ type = "offer" }))
    g.monsters = {}
    g.dead = false
  end
  assert(g:altarPrice() == nil and not g:playerAction({ type = "offer" }))
  g:playerAction({ type = "leave" })
  g:playerAction({ type = "move", dx = 0, dy = -1 })
  assert(not g.altarOpen, "it won't take any more")
  assert(g:exploredMap().altar == nil, "off the map")
end

function t.stepping_away_is_free_and_nothing_else_works_meanwhile()
  local g = withAltar(5)
  open(g)
  local turn = g.turn
  assert(not g:playerAction({ type = "wait" }) and g.turn == turn)
  assert(g:playerAction({ type = "leave" }) and not g.altarOpen and g.turn == turn)
  assert(g.altar.drinks == 0)
end

function t.seen_on_the_map_and_in_examine()
  local g = withAltar(5)
  assert(g.altar.seen and g:exploredMap().altar.x == g.altar.x)
  local found
  for _, e in ipairs(Examine.targets(g)) do if e.kind == "altar" then found = true end end
  assert(found)
end

function t.it_survives_a_save_with_the_panel_open()
  local g = thatRolls("gear")
  g:playerAction({ type = "offer" })
  local h = assert(Game.deserialize(g:serialize()))
  assert(h.altar.drinks == 1 and h.altar.last.item.name == g.altar.last.item.name)
  assert(h.altarOpen == g.altarOpen and not h.map:isWalkable(h.altar.x, h.altar.y))
  g.player.hp, h.player.hp = g.player.maxHp, h.player.maxHp
  g:playerAction({ type = "offer" }); h:playerAction({ type = "offer" })
  assert(g.altar.last.id == h.altar.last.id, "same dice after loading")
end

function t.the_clever_bot_feeds_it_when_well_and_the_dumb_one_never_does()
  local g = withAltar(5)
  g.items = {}
  g.player.hp = g.player.maxHp
  for _ = 1, 40 do
    if g.altar.drinks > 0 or g.dead then break end
    Bot.step(g, "clever")
  end
  assert(g.altar.drinks == 1 and not g.altarOpen)
  local d = withAltar(5)
  for _ = 1, 60 do if not d.dead and d.depth == 5 then Bot.step(d, "dumb") end end
  assert(not d.altarOpen and (d.stats.altarDrinks or 0) == 0)
end

return t
