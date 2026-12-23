-- The Hall of Legends (src/core/legends.lua; the file is src/ui/legendfile.lua)

local Game = require("src.core.game")
local L = require("src.core.legends")

local t = {}

local function run(renown, floor, turns)
  return { renown = renown, floor = floor or 5, level = 4, kills = 20, turns = turns or 1000, feats = 6,
    cause = "Cave Troll", date = "18 Dec 2026" }
end

function t.entry_reads_a_finished_run()
  local g = Game.new(4)
  g.peakViewers = 12345.7
  g.deathCause = "Will-o'-Wisp"
  local e = L.entry(g, "18 Dec 2026")
  assert(e.renown == 12345 and e.floor == g.depth and e.level == g.player.level)
  assert(e.cause == "Will-o'-Wisp" and e.date == "18 Dec 2026")
end

function t.add_keeps_the_best_ten_in_order()
  local list = {}
  for i = 1, 12 do L.add(list, run(i * 1000)) end
  assert(#list == L.MAX, "only ten")
  assert(list[1].renown == 12000 and list[10].renown == 3000)
  assert(L.add(list, run(500)) == nil, "a weak run doesn't make it")
  assert(#list == L.MAX)
  assert(L.add(list, run(6500)) == 7, "slots in at its rank")
  assert(list[7].renown == 6500 and list[10].renown == 4000)
end

function t.ties_need_beating()
  local list = {}
  L.add(list, run(5000, 6, 900))
  assert(L.add(list, run(5000, 6, 900)) == 2, "an exact tie goes below")
  assert(L.add(list, run(5000, 7, 2000)) == 1, "same renown, deeper floor wins")
  assert(L.add(list, run(5000, 6, 800)) == 2, "same renown and floor, fewer turns wins")
end

function t.text_round_trips()
  local list = {}
  L.add(list, run(9000, 9))
  L.add(list, run(4000, 4))
  local weird = run(7000, 7)
  weird.cause = "Goblin|Warlord\nof doom"
  L.add(list, weird)
  local back = L.decode(L.encode(list))
  assert(#back == 3)
  assert(back[1].renown == 9000 and back[2].renown == 7000 and back[3].renown == 4000)
  assert(back[2].cause == "Goblin Warlord of doom", "separators in names are cleaned")
  assert(back[1].date == "18 Dec 2026" and back[1].kills == 20)
end

function t.the_background_is_remembered_and_old_lines_still_read()
  local g = Game.new(4, "lamplighter")
  g.deathCause = "Imp"
  local e = L.entry(g, "23 Dec 2026")
  assert(e.background == "lamplighter")
  local back = L.decode(L.encode({ e, run(100) }))
  assert(#back == 2 and back[1].background == "lamplighter" and back[1].cause == "Imp")
  assert(back[2].background == nil, "a run from before backgrounds were recorded")
  local old = L.decode("9000|9|8|70|4000|12|Cave Troll|18 Dec 2026\n")
  assert(#old == 1 and old[1].background == nil and old[1].date == "18 Dec 2026")
end

function t.damaged_text_keeps_the_good_lines()
  local good = L.encode({ run(3000, 3) })
  local back = L.decode("rubbish\n1|2|3\n" .. good .. "x|1|1|1|1|1|a|b\n")
  assert(#back == 1 and back[1].renown == 3000)
  assert(#L.decode(nil) == 0 and #L.decode("") == 0)
end

return t
