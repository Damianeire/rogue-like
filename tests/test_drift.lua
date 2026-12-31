-- Spore drifts in the Fungal Caverns (src/core/drift.lua, Game:tickDrifts / igniteDrift)

local Game = require("src.core.game")
local Map = require("src.core.map")
local Entities = require("src.core.entities")
local Items = require("src.core.items")
local Examine = require("src.core.examine")
local Drift = require("src.core.drift")
local Status = require("src.core.status")
local Bot = require("src.core.bot")
local Sprites = require("src.ui.sprites")

local t = {}

local function cavern(seed)
  local g = Game.new(seed)
  g:newFloor(11)
  return g
end

-- An empty 15 x 9 cave with one drift, hanging still, in the middle of it at (12, 9).
local function cave()
  local g = cavern(1)
  local map = Map.new(30, 30)
  for y = 5, 13 do for x = 5, 19 do map:set(x, y, Map.T.FLOOR) end end
  g.map, g.rooms = map, { { x = 5, y = 5, w = 15, h = 9 } }
  g.monsters, g.items, g.traps, g.merchant, g.armoury, g.altar, g.vault = {}, {}, {}, nil, nil, nil, nil
  g.drifts = { { x = 12, y = 9, zone = map:distances(12, 9, Drift.REACH), which = 1, trip = 0, wait = 999 } }
  local p = g.player
  p.base.maxHp = 200
  g:refreshStats()
  p.hp = p.maxHp
  p.x, p.y = 6, 9
  g:updateFOV()
  return g, p
end

local function monster(g, id, x, y)
  local m = Entities.monster(Entities.byId[id], x, y, g.depth)
  m.awake = true
  g.monsters[#g.monsters + 1] = m
  return m
end

function t.only_in_the_caverns_and_not_with_a_boss()
  for depth = 1, 30 do
    local g = Game.new(4)
    g:newFloor(depth)
    local want = depth == 11 or depth == 13 or depth == 14
    assert((g.drifts ~= nil) == want, "floor " .. depth)
    if want then assert(not g.boss and #g.drifts >= 1 and #g.drifts <= Drift.COUNT) end
  end
end

function t.never_where_you_arrive()
  for seed = 1, 40 do
    local g = cavern(seed)
    assert(not Drift.at(g.drifts, g.map, g.player.x, g.player.y))
  end
end

function t.it_wanders_the_floor_and_never_leaves_it()
  for seed = 1, 10 do
    local g = cavern(seed)
    local d, map = g.drifts[1], g.map
    local rooms, been = {}, 0
    local lx, ly, since = d.x, d.y, 99
    for _ = 1, 1500 do
      Drift.advance(d, g.seed, g.depth, map, g.rooms)
      since = since + 1
      if d.x ~= lx or d.y ~= ly then
        assert(math.abs(d.x - lx) + math.abs(d.y - ly) == 1, "a tile at a time")
        assert(since >= Drift.PACE, "and slowly")
        lx, ly, since = d.x, d.y, 0
      end
      for i, far in pairs(d.zone) do
        local x, y = map:xy(i)
        assert(map:isWalkable(x, y) and far <= Drift.REACH)
      end
      for k, r in ipairs(g.rooms) do
        if d.x == r.x + math.floor(r.w / 2) and d.y == r.y + math.floor(r.h / 2) and not rooms[k] then
          rooms[k] = true
          been = been + 1
        end
      end
    end
    assert(been >= 4, "gets about, seed " .. seed .. ": " .. been)
  end
end

function t.the_same_seed_drifts_the_same_way()
  local a, b = cavern(9), cavern(9)
  for _ = 1, 300 do
    Drift.advance(a.drifts[1], a.seed, a.depth, a.map, a.rooms)
    Drift.advance(b.drifts[1], b.seed, b.depth, b.map, b.rooms)
  end
  assert(a.drifts[1].x == b.drifts[1].x and a.drifts[1].y == b.drifts[1].y)
end

function t.standing_in_it_poisons_you_and_stepping_out_stops_it()
  local g, p = cave()
  g:playerAction({ type = "wait" })
  assert(not Status.has(p, "poison"), "not from over there")
  p.x = 11
  g:playerAction({ type = "wait" })
  assert(Status.has(p, "poison"))
  g:playerAction({ type = "wait" })
  local turns = Status.turns(p, "poison")
  assert(turns <= Status.POISON_CAP)
  p.x = 6
  for _ = 1, turns do g:playerAction({ type = "wait" }) end
  assert(not Status.has(p, "poison"), "it wears off outside")
end

function t.an_iron_gut_does_not_mind()
  local g, p = cave()
  g.perks = { "iron_gut" }
  p.x = 12
  g:playerAction({ type = "wait" })
  assert(not Status.has(p, "poison") and p.hp == p.maxHp)
end

function t.monsters_breathe_it_too_but_only_awake_and_in_view()
  local g, p = cave()
  local troll, cap = monster(g, "cave_troll", 12, 9), monster(g, "bloatcap", 12, 8)
  local asleep = monster(g, "cave_troll", 13, 9)
  asleep.awake = false
  g:tickDrifts()
  assert(Status.has(troll, "poison") and not Status.has(cap, "poison") and not Status.has(asleep, "poison"))
  troll.status = nil
  g.map:clearVisible()
  g:tickDrifts()
  assert(not Status.has(troll, "poison"), "nothing dies of it out of sight")
end

function t.a_flask_sets_the_whole_cloud_off()
  local g, p = cave()
  p.x = 8
  g:updateFOV()
  local on, edge, out = monster(g, "cave_troll", 12, 9), monster(g, "cave_troll", 14, 9), monster(g, "cave_troll", 15, 9)
  g:addToInventory(Items.create("oil_flask"))
  local slot
  for i, it in ipairs(p.inventory) do if it.id == "oil_flask" then slot = i end end
  assert(g:throw(slot, 12, 9))
  assert(on.hp < on.maxHp and edge.hp < edge.maxHp, "two steps from where it burst, but in the cloud")
  assert(edge.maxHp - edge.hp >= Drift.BLAZE[1] and on.maxHp - on.hp >= Drift.BLAZE[1] + 1, "and it hurts")
  assert(out.hp == out.maxHp and p.hp == p.maxHp)
  assert(#g.drifts == 0, "burnt away")
  for _ = 1, 3 do g:playerAction({ type = "wait" }) end
end

function t.and_you_with_it_if_you_are_in_there()
  local g, p = cave()
  p.x = 10
  g:updateFOV()
  monster(g, "cave_troll", 13, 9)
  assert(g.Throwing.heroInSplash(g, 13, 9), "the aim screen warns you")
  g:addToInventory(Items.create("oil_flask"))
  for i, it in ipairs(p.inventory) do
    if it.id == "oil_flask" then g:throw(i, 13, 9) break end
  end
  assert(p.hp < p.maxHp)
end

function t.drifts_survive_a_save()
  local g = cavern(6)
  for _ = 1, 40 do g:tickDrifts() end
  local h = assert(Game.deserialize(g:serialize()))
  for _ = 1, 200 do g:tickDrifts() h:tickDrifts() end
  assert(#h.drifts == #g.drifts and h.drifts[1].x == g.drifts[1].x and h.drifts[1].y == g.drifts[1].y)
  h.drifts = nil                          -- (a save from before there were any)
  h = assert(Game.deserialize(h:serialize()))
  h:playerAction({ type = "wait" })
end

function t.the_careful_bot_stays_out_of_it()
  local g, p = cave()
  p.x = 11
  g:updateFOV()
  assert(Bot.mindDrift(g, { type = "wait" }).type == "move", "out of there")
  p.x = 9
  g:updateFOV()
  assert(Bot.mindDrift(g, { type = "move", dx = 1, dy = 0 }).type == "wait", "not going in")
  for _ = 2, Bot.DRIFT_WAIT do Bot.mindDrift(g, { type = "move", dx = 1, dy = 0 }) end
  assert(Bot.mindDrift(g, { type = "move", dx = 1, dy = 0 }).type == "move", "not for ever, though")
end

function t.you_can_look_at_one()
  local g = cave()
  local n = 0
  g.player.x = 8
  g:updateFOV()
  for _, e in ipairs(Examine.targets(g)) do if e.kind == "drift" then n = n + 1 end end
  assert(n == 1 and Sprites.data.drift_puff and Sprites.data.drift_puff2)
end

return t
