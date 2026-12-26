-- The last boss on floor 15, winning, and what you do about it (Entities.final, Game:win / retire)

local Game = require("src.core.game")
local Entities = require("src.core.entities")
local Bot = require("src.core.bot")
local Examine = require("src.core.examine")
local Legends = require("src.core.legends")
local Sprites = require("src.ui.sprites")

local t = {}

-- Floor 15 with only the Landlord on it and a sturdy hero `dist` steps away in a straight line.
local function finale(dist)
  for seed = 1, 60 do
    local g = Game.new(seed)
    g:newFloor(Entities.FINAL_DEPTH)
    local b, p = g.boss, g.player
    g.monsters = { b }
    p.base.maxHp = 500
    g:refreshStats()
    p.hp = p.maxHp
    for _, d in ipairs({ { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } }) do
      local clear = true
      for k = 1, dist do
        if not g.map:isWalkable(b.x + d[1] * k, b.y + d[2] * k) then clear = false end
      end
      if clear then
        p.x, p.y = b.x + d[1] * dist, b.y + d[2] * dist
        g:updateFOV()
        return g, b, p
      end
    end
  end
  error("no room")
end

local function said(g, text)
  for _, l in ipairs(g.log) do if l.text:find(text, 1, true) then return true end end
end

local function win(g)
  g.boss.hp = 0
  g:killMonster(g.boss)
end

function t.the_landlord_keeps_floor_fifteen_and_only_that()
  for depth = 1, 60 do
    local def = Entities.bossFor(depth)
    assert((def == Entities.final) == (depth == 15), "floor " .. depth)
  end
  local g, b = finale(2)
  assert(b.def == Entities.final and b.boss and g.stairsSealed)
  assert(Sprites.data[b.sprite] and Sprites.data.crown)
  assert(Examine.traits(b)[1]:find("tactics"))
end

function t.he_changes_tactics_as_he_is_hurt()
  local g, b = finale(2)
  assert(Entities.phaseOf(b) == 1)
  b.hp = math.floor(b.maxHp * 0.6)
  assert(Entities.phaseOf(b) == 2)
  g:playerAction({ type = "wait" })
  assert(b.phase == 2 and said(g, "REGULARS"), "he says so")
  local regulars = 0
  for _, m in ipairs(g.monsters) do if m.minionOf == b then regulars = regulars + 1 end end
  assert(regulars >= 1, "and rings the bell at once")
  b.hp = math.floor(b.maxHp * 0.3)
  g:playerAction({ type = "wait" })
  assert(b.phase == 3 and said(g, "LAST ORDERS"))
  -- each phase is announced once
  local n = 0
  for _ = 1, 6 do g:playerAction({ type = "wait" }) end
  for _, l in ipairs(g.log) do if l.text:find("LAST ORDERS", 1, true) then n = n + 1 end end
  assert(n == 1)
end

function t.the_other_bosses_have_no_phases()
  for _, d in ipairs(Entities.bosses) do assert(Entities.phaseOf(Entities.boss(d, 1, 1, 0)) == nil) end
end

function t.beating_him_wins_and_the_regulars_leave()
  local g, b = finale(2)
  b.hp = math.floor(b.maxHp * 0.6)
  g:playerAction({ type = "wait" })
  local regular
  for _, m in ipairs(g.monsters) do if m.minionOf == b then regular = m end end
  assert(regular)
  local turn = g.turn
  win(g)
  assert(g.won and g.victoryOpen and not g.stairsSealed and not g.dead)
  assert(#g.monsters == 0 and regular.hp == 0, "gone, and out of turns")
  -- nothing else happens until you choose
  assert(not g:playerAction({ type = "wait" }) and g.turn == turn)
end

function t.nothing_kills_you_on_the_turn_you_win()
  local g = finale(2)
  win(g)
  g.player.hp = -3
  g:die({ name = "Goblin" })
  assert(not g.dead and g.player.hp == 1)
end

function t.keep_delving_and_the_run_goes_on()
  local g = finale(2)
  win(g)
  assert(g:playerAction({ type = "delve" }) and not g.victoryOpen and g.won and not g.dead)
  g.perkOffer, g.perkPending = nil, 0
  g.player.x, g.player.y = g.stairs.x, g.stairs.y
  assert(g:playerAction({ type = "interact" }) and g.depth == 16)
  g.player.hp = 0
  g:die({ name = "Goblin" })
  assert(g.dead and not g.retired, "mortal again")
end

function t.retiring_ends_the_run_alive()
  local g = finale(2)
  win(g)
  assert(g:playerAction({ type = "retire" }) and g.dead and g.retired and g.player.hp > 0)
  assert(not g:playerAction({ type = "wait" }))
  local list = {}
  Legends.add(list, Legends.entry(g, "25 Dec 2026"))
  Legends.add(list, { renown = 1, floor = 2, level = 1, kills = 0, turns = 5, feats = 0, cause = "Imp", date = "x" })
  local back = Legends.decode(Legends.encode(list))
  assert(back[1].won and back[1].background == g.background and back[1].cause:find("Retired"))
  assert(not back[2].won and back[2].background == nil)
end

function t.the_victory_survives_a_save()
  local g = finale(2)
  win(g)
  local h = assert(Game.deserialize(g:serialize()))
  assert(h.victoryOpen and h.won.depth == 15)
  assert(h:playerAction({ type = "delve" }))
end

function t.a_save_mid_fight_keeps_his_mood()
  local g, b = finale(2)
  b.hp = math.floor(b.maxHp * 0.6)
  g:playerAction({ type = "wait" })
  local h = assert(Game.deserialize(g:serialize()))
  assert(h.boss.def == Entities.final and h.boss.phase == 2)
end

function t.bots_never_know_when_to_stop()
  for _, kind in ipairs(Bot.KINDS) do
    local g = finale(2)
    win(g)
    Bot.step(g, kind)
    assert(not g.victoryOpen and not g.dead)
  end
end

function t.the_landlord_keeps_a_taproom_round_the_stairs()
  for seed = 1, 12 do
    local g = Game.new(seed)
    assert(g:taproom() == nil, "only on his floor")
    g:newFloor(Game.FINAL_DEPTH)
    local r = g:taproom()
    assert(r and g.stairs.x >= r.x and g.stairs.x < r.x + r.w and g.stairs.y >= r.y and g.stairs.y < r.y + r.h)
  end
  for _, name in ipairs({ "floor_boards", "bar_shelf", "bar_keg", "bar_sign" }) do assert(Sprites.data[name], name) end
end

return t
