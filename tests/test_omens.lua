-- Omens (src/core/omens.lua and the hooks in game.lua)

local Game = require("src.core.game")
local Entities = require("src.core.entities")
local Omens = require("src.core.omens")
local RNG = require("src.core.rng")

local t = {}

-- A game on floor 2 with nothing in view, so waiting is just the clock ticking.
local function quietGame(seed)
  local g = Game.new(seed or 21)
  g:newFloor(2)
  g.monsters = {}
  return g
end

local function wait(g, n)
  for _ = 1, n do assert(g:playerAction({ type = "wait" })) end
end

function t.no_omens_on_floor_one()
  local g = Game.new(21)
  g.monsters = {}
  wait(g, Omens.EVERY + 5)
  assert(g.omen == nil and g.depth == 1)
end

function t.an_omen_comes_when_due_and_passes()
  local g = quietGame()
  g.omenNext = g.turn + 3
  wait(g, 2)
  assert(g.omen == nil, "not yet")
  wait(g, 1)
  assert(g.omen and Omens.byId[g.omen.id], "an omen begins on the turn it's due")
  assert(#g.popups > 0, "announced with a popup")
  local id = g.omen.id
  wait(g, Omens.LENGTH - 1)
  assert(g.omen and g.omen.id == id, "lasts its length")
  wait(g, 1)
  assert(g.omen == nil, "then passes")
  local gap = g.omenNext - g.turn
  assert(gap >= Omens.EVERY - Omens.JITTER and gap <= Omens.EVERY + Omens.JITTER, "next one scheduled")
end

function t.never_the_same_omen_twice_running()
  local rng = RNG.new(5)
  for _ = 1, 100 do
    assert(Omens.pick(rng, "magpie") ~= "magpie")
  end
end

function t.taking_the_stairs_leaves_the_omen_behind()
  local g = quietGame()
  g:beginOmen("blood")
  g:descend()
  if g.shrine then g:chooseBlessing(0) end
  assert(g.omen == nil)
  assert(g.omenNext > g.turn + Omens.EVERY - Omens.JITTER - 1, "and the next is a while off")
end

function t.guttering_halves_your_sight()
  local g = quietGame()
  local function seen()
    local n = 0
    for y = 1, g.map.h do
      for x = 1, g.map.w do
        if g.map:isVisible(x, y) then n = n + 1 end
      end
    end
    return n
  end
  local before = seen()
  g:beginOmen("gutter")
  local during = seen()
  assert(during < before, ("sees less (%d vs %d)"):format(during, before))
  local p = g.player
  for y = 1, g.map.h do
    for x = 1, g.map.w do
      if g.map:isVisible(x, y) then
        assert(math.abs(x - p.x) <= 4 and math.abs(y - p.y) <= 4, "nothing past 4 tiles")
      end
    end
  end
  g:endOmen()
  assert(seen() == before, "sight comes back")
end

function t.weeping_stones_make_everyone_clumsy()
  local g = quietGame()
  local m = Entities.monster(Entities.byId.goblin, 1, 1, 2)
  local pa, ma = g:stat("accuracy"), g:stat("accuracy", m)
  g:beginOmen("slick")
  assert(g:stat("accuracy") == pa - 2 and g:stat("accuracy", m) == ma - 2)
end

function t.blood_moon_hits_harder_and_teaches_more()
  local g = quietGame()
  local m = Entities.monster(Entities.byId.goblin, 1, 1, 2)
  local lo, hi = g:damageRange(m)
  g:beginOmen("blood")
  local lo2, hi2 = g:damageRange(m)
  assert(lo2 == lo + 1 and hi2 == hi + 1)
  local plo = g:damageRange(g.player)
  g:endOmen()
  assert(g:damageRange(g.player) == plo - 1, "yours land harder too")
  g:beginOmen("blood")
  local p = g.player
  local xp = p.xp
  m.xp = 1
  g.monsters = { m }
  g:killMonster(m)
  assert(p.xp == xp + 2, "double XP")
end

function t.magpie_moon_drops_more_loot()
  local drops = { 0, 0 }
  for k, omen in ipairs({ false, "magpie" }) do
    for seed = 1, 300 do
      local g = quietGame(seed)
      if omen then g:beginOmen(omen) end
      local m = Entities.monster(Entities.byId.goblin, g.player.x, g.player.y, 2)
      g.monsters = { m }
      local items = #g.items
      g:killMonster(m)
      if #g.items > items then drops[k] = drops[k] + 1 end
    end
  end
  assert(drops[2] > drops[1] * 2, ("drops %d vs %d"):format(drops[2], drops[1]))
end

function t.feast_of_teeth_brings_hunters_out_of_sight()
  local g = quietGame()
  g:beginOmen("feast")
  assert(#g.monsters >= 1, "monsters came up")
  for _, m in ipairs(g.monsters) do
    assert(m.awake, "already hunting")
    assert(not g.map:isVisible(m.x, m.y), "out of sight when they arrive")
    assert(g.map:isWalkable(m.x, m.y))
  end
end

function t.feast_monsters_carry_their_lunch()
  local g = quietGame()
  g:beginOmen("feast")
  local m = g.monsters[1]
  local items = #g.items
  g:killMonster(m)
  assert(#g.items == items + 1, "a feast monster always drops something")
end

function t.falling_star_is_lucky()
  local g = quietGame()
  local c = g:stat("crit")
  g:beginOmen("star")
  assert(g:stat("crit") == c + 10)
end

function t.omens_survive_save_and_load()
  local g = quietGame()
  g:beginOmen("slick")
  g.omen.turns = 17
  local h = assert(Game.deserialize(g:serialize()))
  assert(h.omen.id == "slick" and h.omen.turns == 17)
  assert(h:stat("accuracy") == g:stat("accuracy"))
end

function t.omen_text_fits()
  for _, d in ipairs(Omens.defs) do
    assert(#d.name <= 18, d.id .. " name")
    assert(#d.text <= 80, d.id .. " text")
    assert(#d.short <= 22, d.id .. " short")
  end
end

return t
