-- The chest reveal timeline and layout (src/ui/chestreveal.lua is pure Lua; render.lua draws it)

local Reveal = require("src.ui.chestreveal")

local t = {}

local function items(n)
  local out = {}
  for i = 1, n do out[i] = { name = "thing " .. i } end
  return out
end

local function count(list, cue)
  local c = 0
  for _, v in ipairs(list) do if v == cue then c = c + 1 end end
  return c
end

function t.cues_pop_once_then_one_land_per_item()
  for n = 1, 3 do
    local r = Reveal.new("gold", items(n))
    local pops, lands, cues = 0, 0, {}
    local last = "none"
    for _ = 1, 400 do
      r:update(1 / 60, cues)
      for _, c in ipairs(cues) do
        if c == "land" then assert(pops == 1, "an item landed before the lid opened") end
        last = c
      end
      pops, lands = pops + count(cues, "pop"), lands + count(cues, "land")
    end
    assert(pops == 1, "the lid should pop exactly once")
    assert(lands == n, ("%d items, %d landings"):format(n, lands))
    assert(last == "land")
    assert(r:done() and r:canClose())
  end
end

function t.a_big_step_still_cues_everything_in_order()
  local r = Reveal.new("silver", items(2))
  local cues = r:update(10)
  assert(#cues == 3 and cues[1] == "pop" and cues[2] == "land" and cues[3] == "land")
  assert(#r:update(1) == 0, "nothing cues twice")
end

function t.not_closable_until_done_plus_guard()
  local r = Reveal.new("bronze", items(1))
  r:update(0.1)
  assert(not r:done() and not r:canClose())
  r:skip()
  assert(r:done(), "skip jumps to the end")
  assert(not r:canClose(), "a skip still waits out the guard, so mashing A can't close it")
  r:update(Reveal.GUARD + 0.01)
  assert(r:canClose())
  local flashBefore = r:flash()
  assert(flashBefore == 0, "no flash after a skip")
end

function t.whole_reveal_is_short()
  for n = 1, 3 do
    local r = Reveal.new("gold", items(n))
    assert(r:endTime() <= 2.0, "the reveal should take two seconds at most")
  end
end

function t.cards_fit_on_screen_and_do_not_overlap()
  for n = 1, 3 do
    for i = 1, n do
      local x = Reveal.cardX(i, n)
      assert(x >= 16 and x + Reveal.CARD_W <= 1280 - 16, "card off screen")
      if i > 1 then assert(x >= Reveal.cardX(i - 1, n) + Reveal.CARD_W, "cards overlap") end
    end
    -- the row is centred
    local left = Reveal.cardX(1, n)
    local right = 1280 - (Reveal.cardX(n, n) + Reveal.CARD_W)
    assert(math.abs(left - right) < 1)
  end
  assert(Reveal.CARD_Y + Reveal.CARD_H <= 640, "cards leave room for the prompt line")
  -- the chest sits above the cards
  assert(Reveal.CHEST_Y + 8 * Reveal.CHEST_SCALE <= Reveal.CARD_Y)
end

function t.items_fly_from_the_chest_to_their_cards()
  local r = Reveal.new("gold", items(3))
  r:update(Reveal.SHAKE - 0.01)
  assert(r:itemPos(1) == nil, "nothing leaves before the lid opens")
  r:update(0.011)
  local x, y, s, flying = r:itemPos(1)
  assert(flying and s < Reveal.ITEM_SCALE, "starts small, in the air")
  assert(math.abs(x + 8 * s - Reveal.CHEST_X) < 10, "starts at the chest")
  assert(r:itemPos(2) == nil, "the second waits its turn")
  r:update(5)
  for i = 1, 3 do
    local ix, iy, is, fl = r:itemPos(i)
    local sx, sy = Reveal.slotPos(i, 3)
    assert(not fl and is == Reveal.ITEM_SCALE and ix == sx and iy == sy, "lands on its card")
    assert(r:cardAlpha(i) == 1)
  end
end

function t.rattle_builds_then_stops()
  local r = Reveal.new("bronze", items(1))
  r:update(0.05)
  local a = math.abs(select(1, r:rattle()))
  assert(a < 3)
  r:update(Reveal.SHAKE)
  local x, y = r:rattle()
  assert(x == 0 and y == 0, "still once open")
end

function t.every_tier_has_a_look()
  for _, tier in ipairs({ "bronze", "silver", "gold" }) do
    local r = Reveal.new(tier, items(1))
    assert(r.look.sprite and r.look.open and r.look.colour)
  end
end

return t
