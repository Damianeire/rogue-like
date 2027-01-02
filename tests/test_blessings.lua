-- Shrine blessings (src/core/blessings.lua and the hooks in game.lua)

local Game = require("src.core.game")
local Entities = require("src.core.entities")
local Blessings = require("src.core.blessings")
local Bot = require("src.core.bot")
local RNG = require("src.core.rng")

local t = {}

-- A fresh game with a shrine offering exactly `ids`.
local function withShrine(ids)
  local g = Game.new(12)
  g.shrine = { offer = ids }
  return g
end

function t.shrines_appear_on_the_shrine_floors_only()
  local g = Game.new(4)
  local expected = 0
  for _ = 1, 9 do
    g.shrine = nil
    g:descend()
    assert((g.shrine ~= nil) == (Blessings.FLOORS[g.depth] == true), "shrine on floor " .. g.depth)
    if g.shrine then
      expected = expected + 1
      g:chooseBlessing(1)
    end
  end
  assert(expected > 0, "at least one shrine before floor 10")
  assert(#g.blessings == expected, "one blessing per shrine")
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

function t.blessings_feed_the_stat_sheet()
  local g = withShrine({ "ember", "anvil", "pilgrim" })
  local p = g.player
  local lo, hi = g:damageRange(p)
  local def, acc, mhp, ev = g:stat("defence"), g:stat("accuracy"), g:stat("maxHp"), g:stat("evasion")
  g:chooseBlessing(1)                                    -- ember: +1 Attack
  local lo2, hi2 = g:damageRange(p)
  assert(lo2 == lo + 1 and hi2 == hi + 1, "ember adds 1 damage")
  g.shrine = { offer = { "anvil" } }
  g:chooseBlessing(1)                                    -- anvil: +2 Defence, +10 Max HP, -1 Evasion
  assert(g:stat("defence") == def + 2 and g:stat("maxHp") == mhp + 10 and g:stat("evasion") == ev - 1)
  local maxHp, hp, eva = p.maxHp, p.hp, g:stat("evasion")
  g.shrine = { offer = { "pilgrim" } }
  g:chooseBlessing(1)                                    -- pilgrim: +20 Max HP, +1 Accuracy, -1 Evasion
  assert(p.maxHp == maxHp + 20 and p.hp == hp + 20, "pilgrim raises max and current HP")
  assert(g:stat("evasion") == eva - 1 and g:stat("accuracy") == acc + 1)
  -- and they stay through a level up (refreshStats re-derives max HP)
  g:gainXp(p.xpNext)
  assert(p.maxHp == g:stat("maxHp") and g:stat("maxHp") >= maxHp + 20 + 5)
end

function t.crit_blessing_is_a_percentage()
  local g = withShrine({ "hound" })
  local before = g:stat("crit")
  g:chooseBlessing(1)
  assert(g:stat("crit") == before + 8)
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
  if g.shrine then g:chooseBlessing(0) end
  local def = Entities.byId.goblin
  local plain = Entities.monster(def, 1, 1, g.depth)
  local m = Entities.monster(def, 1, 1, g.depth)
  g:applyCatches(m)
  assert(m.maxHp == math.floor(plain.maxHp * 1.05 + 0.5), "a twentieth more health")

  local h = withShrine({ "hungry" })
  h:chooseBlessing(1)
  for _, mm in ipairs(h.monsters) do
    assert(mm.awake or mm.boss, "the Hungry Saint's catch wakes everything")
  end
end

function t.extra_monsters_and_finds_per_floor()
  -- same seed, same floor: the Miser adds two monsters (placed before the items)
  local a, b = Game.new(31), Game.new(31)
  b.blessings = { "miser" }
  a:newFloor(2); b:newFloor(2)
  assert(#b.monsters == #a.monsters + 2, ("monsters %d vs %d"):format(#b.monsters, #a.monsters))
  -- finds alone (a blessing with no extra monsters, so the dice line up)
  Blessings.byId.test_finds = { id = "test_finds", items = 2 }
  local c, d = Game.new(31), Game.new(31)
  d.blessings = { "test_finds" }
  c:newFloor(2); d:newFloor(2)
  Blessings.byId.test_finds = nil
  assert(#d.items >= #c.items + 2, ("items %d vs %d"):format(#d.items, #c.items))
end

function t.bell_silences_the_shouts()
  local g = withShrine({ "bell" })
  g:chooseBlessing(1)
  g:newFloor(4)
  local m = g.monsters[1]
  local other = Entities.monster(Entities.byId.goblin, m.x, m.y + 1, 4)
  g.monsters = { m, other }
  other.awake = false
  g:alertNearby(m)
  assert(not other.awake, "no backup with the Drowned Bell's blessing")
  local v = g.viewers
  g:addViewers(100)
  assert(g.viewers == v + 75, "a quarter less renown")
end

function t.hungry_saint_heals_on_a_kill()
  local g = withShrine({ "hungry" })
  g:chooseBlessing(1)
  local p = g.player
  p.hp = 5
  g:killMonster(g.monsters[1])
  assert(p.hp == 6, "a kill heals 1")
end

function t.brambles_prick_whoever_hits_you()
  local g = withShrine({ "bramble" })
  g:chooseBlessing(1)
  local p = g.player
  p.hp, p.maxHp = 500, 500
  local m = Entities.monster(Entities.byId.cave_troll, p.x + 1, p.y, 9)
  m.acc = 100
  g.monsters = { m }
  local hp, mine = m.hp, p.hp
  for _ = 1, 20 do if p.hp == mine then g:attack(m, p) end end
  assert(p.hp < mine and m.hp == hp - 2, "two back for a blow that lands")
  -- an arrow costs the archer nothing
  hp, mine, m.ranging, m.def = m.hp, p.hp, true, Entities.byId.skeleton_archer
  for _ = 1, 20 do if p.hp == mine then g:attack(m, p) end end
  assert(p.hp < mine and m.hp == hp)
  -- and the last blow can be its own undoing
  m.ranging, m.def, m.hp, mine = nil, Entities.byId.cave_troll, 1, p.hp
  local kills = g.stats.kills
  for _ = 1, 20 do if p.hp == mine then g:attack(m, p) end end
  assert(m.hp <= 0 and #g.monsters == 0 and g.stats.kills == kills + 1)
end

function t.the_heron_only_helps_with_the_first_blow()
  -- two heroes with the same dice, one blessed: only the blow on an unhurt foe differs
  local function blows(blessed)
    local g = Game.new(12)
    if blessed then g.blessings = { "heron" } end
    local p = g.player
    local m = Entities.monster(Entities.byId.cave_troll, p.x + 1, p.y, 9)
    m.hp, m.maxHp, m.eva = 400, 400, -50
    g.monsters = { m }
    g:attack(p, m)
    local first = 400 - m.hp
    g:attack(p, m)
    return first, 400 - m.hp - first
  end
  local a1, a2 = blows(false)
  local b1, b2 = blows(true)
  assert(a1 > 0 and b1 == a1 + Blessings.byId.heron.firstBlow and b2 == a2, a1 .. " " .. b1 .. " " .. a2 .. " " .. b2)
end

function t.the_magpie_finds_better_things()
  local Items = require("src.core.items")
  local seen, n = {}, 0
  local real = Items.random
  Items.random = function(rng, depth, cat) seen[#seen + 1] = depth; return real(rng, depth, cat) end
  local g = Game.new(12)
  g.blessings = { "magpie" }
  seen = {}
  g:newFloor(3)
  Items.random = real
  for _, d in ipairs(seen) do if d == 3 + Blessings.byId.magpie.findDepth then n = n + 1 end end
  assert(n >= 5, "the floor's finds: " .. n)
end

function t.bots_choose_at_a_shrine()
  local g = withShrine({ "moth", "anvil", "pilgrim" })
  assert(Bot.chooseBlessing(g, "dumb").index == 1, "dumb takes the first")
  assert(Bot.chooseBlessing(g, "clever").index == 2, "clever takes its favourite")
  local turn = g.turn
  Bot.step(g, "clever")
  assert(g.shrine == nil and g.blessings[1] == "anvil" and g.turn == turn, "choosing takes no turn")
end

function t.blessings_survive_save_and_load()
  local g = withShrine({ "ember", "anvil", "moth" })
  g:chooseBlessing(2)
  g.shrine = { offer = { "moth", "bell", "miser" } }
  local h = assert(Game.deserialize(g:serialize()))
  assert(h.blessings[1] == "anvil", "taken blessings are saved")
  assert(h.shrine and h.shrine.offer[2] == "bell", "a pending shrine is saved too")
  assert(h:stat("defence") == g:stat("defence"))
end

function t.old_saves_load_without_blessings()
  local g = Game.new(5)
  g.blessings, g.shrine = nil, nil
  local h = assert(Game.deserialize(g:serialize()))
  assert(type(h.blessings) == "table" and #h.blessings == 0)
  assert(h:stat("attack") == Game.new(5):stat("attack"))
end

function t.shrine_feats()
  local g = withShrine({ "bell" })
  g:chooseBlessing(0)
  assert(g.achievements.unlocked.agnostic, "walking past earns Agnostic")
  local inv = g:inventoryCount()
  for _, id in ipairs({ "anvil", "ember", "moth", "hound" }) do
    g.shrine = { offer = { id } }
    g:chooseBlessing(1)
  end
  assert(g.achievements.unlocked.small_print and g.achievements.unlocked.devout)
  assert(g:inventoryCount() == inv, "shrine feats give no chests (balance)")
end

function t.the_shrine_stands_in_a_wall_you_can_see()
  local T = require("src.core.map").T
  local found = 0
  for seed = 1, 40 do
    local g = Game.new(seed)
    g:descend()
    local s = g.stone
    if s then
      found = found + 1
      assert(g.map:get(s.x, s.y) == T.WALL and g.map:get(s.x, s.y + 1) == T.FLOOR, "a wall with floor before it")
      assert(g.map:isVisible(s.x, s.y + 1) and s.god == nil)
      local want = g.shrine.offer[2]
      g:chooseBlessing(2)
      assert(s.god == want, "it is that god's now")
      local h = assert(Game.deserialize(g:serialize()))
      assert(h.stone.god == want and h.stone.x == s.x)
    end
    g:newFloor(3)
    assert(g.stone == nil, "left behind")
  end
  assert(found >= 38, "nearly always somewhere to put it: " .. found)
end

function t.pell_has_a_word_about_every_god()
  local Host = require("src.core.host")
  for _, d in ipairs(Blessings.defs) do
    assert(#(Host.lines["blessed_" .. d.id] or {}) >= 2, d.id)
    local own = {}
    for _, l in ipairs(Host.lines["blessed_" .. d.id]) do own[Host.NAME .. ": " .. l] = true end
    local n = 0
    for seed = 1, 20 do
      local g = Game.new(seed)
      g.shrine = { offer = { d.id } }
      g:chooseBlessing(1)
      for _, l in ipairs(g.log) do if own[l.text] then n = n + 1 end end
    end
    assert(n >= 8 and n <= 20, "more often than not, " .. d.id .. ": " .. n)
  end
end

function t.every_god_has_a_face()
  local Sprites = require("src.ui.sprites")
  for _, d in ipairs(Blessings.defs) do assert(Sprites.data["god_" .. d.id], "no picture of " .. d.god) end
end

function t.blessing_text_fits_a_card()
  for _, d in ipairs(Blessings.defs) do
    assert(#d.name <= 20, d.id .. " name too long")
    assert(#d.boon <= 34 and #d.catch <= 34, d.id .. " text too long for its card")
    assert(d.god:sub(1, 4) == "the ", "gods are named 'the Something'")
  end
end

return t
