-- The Reckoning: lifetime numbers (src/core/tally.lua; the file is src/ui/tallyfile.lua)

local Game = require("src.core.game")
local Tally = require("src.core.tally")
local Entities = require("src.core.entities")

local t = {}

local function eq(a, b, msg)
  if a ~= b then error((msg or "values differ") .. ": " .. tostring(a) .. " ~= " .. tostring(b), 2) end
end

local function run(kills, depth, cause)
  local g = Game.new(5)
  for _ = 1, kills do
    local m = Entities.monster(Entities.byId.goblin, 2, 2, 2)
    g.monsters[#g.monsters + 1] = m
    m.hp = 0
    g:killMonster(m)
  end
  g.depth, g.turn, g.dead, g.deathCause = depth, 100, true, cause
  return g
end

function t.runs_add_up()
  local r = Tally.new()
  Tally.add(r, run(3, 4, "Imp"))
  Tally.add(r, run(5, 2, "Imp"))
  Tally.add(r, run(1, 7, "Cave Troll"))
  eq(r.runs, 3); eq(r.kills, 9); eq(r.bestKills, 5); eq(r.deepest, 7); eq(r.floors, 13); eq(r.turns, 300)
  eq(r.slain.Goblin, 9)
  eq(r.by.Imp, 2)
  local top = Tally.top(r.by, 1)
  eq(#top, 1); eq(top[1][1], "Imp"); eq(top[1][2], 2)
end

function t.retiring_is_a_win_and_not_a_death()
  local r, g = Tally.new(), run(1, 15, "Nobody. Retired.")
  g.won, g.retired = { depth = 15 }, true
  Tally.add(r, g)
  eq(r.won, 1)
  eq(next(r.by), nil)
end

function t.text_round_trips()
  local r = Tally.new()
  Tally.add(r, run(4, 6, "Will-o'-Wisp"))
  local back = Tally.decode(Tally.encode(r))
  for _, list in ipairs({ Tally.SUMS, Tally.BESTS }) do
    for _, k in ipairs(list) do eq(back[k], r[k], k) end
  end
  eq(back.slain.Goblin, 4); eq(back.by["Will-o'-Wisp"], 1)
end

function t.a_damaged_file_loses_only_the_damage()
  local r = Tally.decode("runs 4\nkills lots\nslain|Goblin|x\nby|Imp|2\nnonsense\nslain 9\n")
  eq(r.runs, 4); eq(r.kills, 0); eq(r.by.Imp, 2)
  eq(type(r.slain), "table")
  eq(Tally.decode(nil).runs, 0)
end

function t.it_starts_from_the_hall_of_legends()
  local r = Tally.fromLegends({
    { floor = 9, level = 8, kills = 60, turns = 4000, cause = "Banshee" },
    { floor = 15, level = 14, kills = 200, turns = 9000, cause = "Nobody. Retired.", won = true },
  })
  eq(r.runs, 2); eq(r.won, 1); eq(r.kills, 260); eq(r.deepest, 15); eq(r.bestKills, 200)
  eq(r.by.Banshee, 1); eq(r.by["Nobody. Retired."], nil)
end

function t.a_run_saved_before_the_reckoning_still_counts()
  local g = run(0, 3, "Imp")
  g.stats.slain = nil
  local m = Entities.monster(Entities.byId.goblin, 2, 2, 2)
  g.monsters[#g.monsters + 1] = m
  g:killMonster(m)
  local r = Tally.add(Tally.new(), g)
  eq(r.slain.Goblin, 1)
end

function t.pell_always_has_a_verdict()
  local r = Tally.new()
  assert(#Tally.verdict(r) > 0)
  for _, cause in ipairs({ "Imp", "Imp", "Imp" }) do
    Tally.add(r, run(0, 2, cause))
    assert(#Tally.verdict(r) <= 100, "one line on the screen")
  end
  assert(Tally.verdict(r):find("3 times"))
end

return t
