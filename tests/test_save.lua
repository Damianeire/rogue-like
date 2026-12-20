-- Save and continue: Game:serialize() / Game.deserialize()

local Game = require("src.core.game")
local Bot = require("src.core.bot")
local Entities = require("src.core.entities")
local Items = require("src.core.items")
local RNG = require("src.core.rng")
local Map = require("src.core.map")

local t = {}

local function play(g, n, kind)
  for _ = 1, n do
    if g.dead then break end
    Bot.step(g, kind or "dumb")
  end
end

function t.save_round_trip_is_exact()
  for _, seed in ipairs({ 3, 11, 27 }) do
    local g = Game.new(seed)
    play(g, 700, "clever")
    local s = g:serialize()
    local h = assert(Game.deserialize(s))
    assert(h:serialize() == s, "same state, same bytes")
    assert(getmetatable(h) == Game and getmetatable(h.map) == Map and getmetatable(h.rng) == RNG)
    assert(h.depth == g.depth and h.turn == g.turn and h.player.hp == g.player.hp)
  end
end

function t.loaded_game_plays_on_exactly_like_the_original()
  -- the dumb bot keeps no memory of its own, so both copies must make identical choices
  local g = Game.new(19)
  play(g, 500, "clever")
  local h = assert(Game.deserialize(g:serialize()))
  for _ = 1, 800 do
    if g.dead then break end
    Bot.step(g, "dumb")
    Bot.step(h, "dumb")
  end
  assert(g.turn == h.turn and g.depth == h.depth and g.dead == h.dead, "diverged")
  assert(g:serialize() == h:serialize(), "states differ after more play")
end

function t.save_keeps_shared_references_and_definitions()
  local g = Game.new(5)
  g:newFloor(3)
  assert(g.boss, "floor 3 has a boss")
  local minion = Entities.monster(Entities.byId.goblin, g.boss.x, g.boss.y, 3)
  minion.minionOf = g.boss
  g.monsters[#g.monsters + 1] = minion
  g.player.inventory = { Items.create("potion") }
  g.player.inventory[1].count = 4
  local h = assert(Game.deserialize(g:serialize()))
  local inList = false
  for _, m in ipairs(h.monsters) do if m == h.boss then inList = true end end
  assert(inList, "the boss is the same table as its monster-list entry")
  local hm = h.monsters[#h.monsters]
  assert(hm.minionOf == h.boss, "minion still points at its boss")
  assert(hm.def == Entities.byId.goblin, "monster definitions are shared, not copied")
  assert(h.boss.def == Entities.bossById.goblin_warlord)
  assert(h.player.inventory[1].def == Items.defs.potion and h.player.inventory[1].count == 4)
  assert(h.player.weapon.def == Items.defs.bass_neck)
  assert(h.stairsSealed == true)
  -- the dice carry on from the same place
  assert(h.rng:next() == g.rng:next() and h.flavor:next() == g.flavor:next())
end

function t.saving_works_on_every_floor()
  -- covers bosses, chests, buffs and whatever else a long run accumulates
  for _, seed in ipairs({ 1, 2 }) do
    local g = Game.new(seed)
    local lastDepth = g.depth
    for _ = 1, 6000 do
      if g.dead then break end
      Bot.step(g, "clever")
      if g.depth ~= lastDepth then
        lastDepth = g.depth
        local h, err = Game.deserialize(g:serialize())
        assert(h, err)
      end
    end
  end
end

function t.bad_saves_are_rejected_not_crashed_on()
  local g = Game.new(8)
  play(g, 200)
  local s = g:serialize()
  local cases = {
    "", "hello", "HOLLOWDEEP-SAVE 1\n",
    s:sub(1, math.floor(#s / 2)),                    -- cut short
    s:sub(1, #s - 3),                                -- end marker missing
    (s:gsub("c%d+:%S+", "c13:Entities.nope", 1)),  -- a definition this version doesn't have
    "HOLLOWDEEP-SAVE 1\nN1 Game 1\ns1:x r2\nE\n",    -- points at a table that isn't there
    "HOLLOWDEEP-SAVE 1\nN1 - 0\nE\n",                -- parses, but isn't a game
  }
  for i, c in ipairs(cases) do
    local ok, h, err = pcall(Game.deserialize, c)
    assert(ok, "case " .. i .. " threw: " .. tostring(h))
    assert(h == nil and type(err) == "string", "case " .. i .. " should be rejected")
  end
  assert(Game.deserialize(nil) == nil)
end

function t.old_saves_get_new_fields_filled_in()
  local g = Game.new(4)
  g.stats.bossKills = nil      -- as if saved before this stat existed
  g.hostQuietUntil = nil
  local h = assert(Game.deserialize(g:serialize()))
  assert(h.stats.bossKills == 0, "missing stat filled with its default")
  assert(type(h.hostQuietUntil) == "number", "missing field filled")
  assert(#h.monsters == #g.monsters, "list entries are never filled from a fresh game")
end

function t.sparse_tables_with_gaps_save_and_load()
  -- a distance map on a small floor: # can land past the gap at index 1, which used to stop the save
  local Save = require("src.core.save")
  local sparse = {}
  for i = 2, 47 do sparse[i] = i end
  local back = assert(Save.decode(Save.encode({ d = sparse })))
  for i = 2, 47 do assert(back.d[i] == i, "value " .. i) end
  assert(back.d[1] == nil)
end

function t.functions_cannot_sneak_into_a_save()
  local g = Game.new(6)
  g.oops = function() end
  local ok = pcall(g.serialize, g)
  assert(not ok, "a function in the state is an error, not silently dropped")
end

return t
