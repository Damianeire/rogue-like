-- Shrine blessings (src/core/blessings.lua and the hooks in game.lua)

local Game = require("src.core.game")
local Entities = require("src.core.entities")
local Blessings = require("src.core.blessings")
local RNG = require("src.core.rng")

local t = {}

-- A game standing on floor `depth` with a shrine offering exactly `ids`.
local function withShrine(ids)
  local g = Game.new(12)
  g.shrine = { offer = ids }
  return g
end

function t.shrines_appear_on_floors_2_4_6_and_8_only()
  local g = Game.new(4)
  for depth = 1, 9 do
    g.shrine = nil
    g:descend()
    assert((g.shrine ~= nil) == (Blessings.FLOORS[g.depth] == true), "shrine on floor " .. g.depth)
    if g.shrine then g:chooseBlessing(1) end
  end
  assert(#g.blessings == 4, "four shrines on the way to floor 10, got " .. #g.blessings)
end

function t.offers_are_three_different_untaken_blessings()
  local rng = RNG.new(3)
  for _ = 1, 50 do
    local offer = Blessings.offer(rng, { "ember", "anvil" })
    assert(#offer == 3)
    local seen = {}
    for _, id in ipairs(offer) do
      assert(Blessings.byId[id], "real blessing")
      assert(id ~= "ember" and id ~= "anvil", "already-taken blessings aren't offered again")
      assert(not seen[id], "no duplicates")
      seen[id] = true
    end
  end
  local all = {}
  for _, d in ipairs(Blessings.defs) do all[#all + 1] = d.id end
  assert(#Blessings.offer(rng, all) == 0, "nothing left to offer")
end

function t.nothing_happens_until_you_choose()
  local g = withShrine({ "ember", "anvil", "pilgrim" })
  local turn, x = g.turn, g.player.x
  assert(not g:playerAction({ type = "wait" }), "waiting is refused at a shrine")
  assert(not g:playerAction({ type = "move", dx = 1, dy = 0 }))
  assert(g.turn == turn and g.player.x == x, "no turn passes")
  assert(g:playerAction({ type = "bless", index = 0 }), "walking on by is a choice")
  assert(g.shrine == nil and #g.blessings == 0)
end

function t.blessings_change_the_numbers()
  local g = withShrine({ "ember", "anvil", "pilgrim" })
  local p = g.player
  local lo, hi = g:damageRange(p)
  local armour, acc = g:armorOf(p), g:accuracyOf(p)
  g:chooseBlessing(1)                                    -- ember: +2 damage
  local lo2, hi2 = g:damageRange(p)
  assert(lo2 == lo + 2 and hi2 == hi + 2, "ember adds 2 damage")
  g.shrine = { offer = { "anvil" } }
  g:chooseBlessing(1)                                    -- anvil: +2 armour, -2 accuracy
  assert(g:armorOf(p) == armour + 2 and g:accuracyOf(p) == acc - 2)
  local maxHp = p.maxHp
  g.shrine = { offer = { "pilgrim" } }
  g:chooseBlessing(1)                                    -- pilgrim: +15 max HP
  assert(p.maxHp == maxHp + 15, "pilgrim raises max HP")
  g.shrine = { offer = { "moth" } }
  g:chooseBlessing(1)                                    -- moth: monsters miss more
  assert(g:bless("eva") == 2)
end

function t.catches_bite()
  local g = withShrine({ "ember" })
  local before = {}
  for i, m in ipairs(g.monsters) do before[i] = m.maxHp end
  g:chooseBlessing(1)
  for i, m in ipairs(g.monsters) do
    assert(m.maxHp >= before[i], "monsters already on the floor get tougher too")
  end
  -- and new monsters are made tougher
  g:descend()
  local def = Entities.byId.goblin
  local plain = Entities.monster(def, 1, 1, g.depth)
  local m = Entities.monster(def, 1, 1, g.depth)
  g:applyCatches(m)
  assert(m.maxHp == math.floor(plain.maxHp * 1.2 + 0.5), "a fifth more health")

  local h = withShrine({ "hungry" })
  h:chooseBlessing(1)
  for _, mm in ipairs(h.monsters) do
    assert(mm.awake or mm.boss, "the Hungry Saint's catch wakes everything")
  end
end

function t.bell_silences_the_shouts()
  local g = withShrine({ "bell" })
  g:chooseBlessing(1)
  g:newFloor(4)
  local m = g.monsters[1]
  local other = Entities.monster(Entities.byId.giant_rat, m.x, m.y + 1, 4)
  g.monsters = { m, other }
  other.awake = false
  g:alertNearby(m)
  assert(not other.awake, "no backup with the Drowned Bell's blessing")
end

function t.hungry_saint_heals_on_a_kill()
  local g = withShrine({ "hungry" })
  g:chooseBlessing(1)
  local p = g.player
  p.hp = 5
  local m = g.monsters[1]
  g:killMonster(m)
  assert(p.hp == 7, "a kill heals 2")
end

function t.blessings_survive_save_and_load()
  local g = withShrine({ "ember", "anvil", "moth" })
  g:chooseBlessing(2)
  g.shrine = { offer = { "moth", "bell", "miser" } }
  local h = assert(Game.deserialize(g:serialize()))
  assert(h.blessings[1] == "anvil", "taken blessings are saved")
  assert(h.shrine and h.shrine.offer[2] == "bell", "a pending shrine is saved too")
end

function t.blessing_text_fits_a_card()
  for _, d in ipairs(Blessings.defs) do
    assert(#d.name <= 20, d.id .. " name too long")
    assert(#d.boon <= 40 and #d.catch <= 40, d.id .. " text too long for its card")
    assert(d.god:sub(1, 4) == "the ", "gods are named 'the Something'")
  end
end

return t
