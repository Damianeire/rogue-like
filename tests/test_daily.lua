-- The daily delve (src/core/daily.lua; the file is src/ui/dailyfile.lua)

local Game = require("src.core.game")
local Bot = require("src.core.bot")
local Daily = require("src.core.daily")
local Twists = require("src.core.twists")

local t = {}

local function entry(renown, floor)
  return { renown = renown, floor = floor or 5, level = 4, kills = 20, turns = 1000, feats = 6,
    cause = "Cave Troll", date = "26 Dec", background = "duellist" }
end

-- everything about a floor that a player could learn on one try and use on the next
local function layout(g)
  local parts = { table.concat(g.map.tiles, ""), g.player.x .. "," .. g.player.y }
  for _, m in ipairs(g.monsters) do parts[#parts + 1] = m.name .. m.x .. "," .. m.y end
  for _, tr in ipairs(g.traps) do parts[#parts + 1] = tr.x .. "," .. tr.y end
  return table.concat(parts, " ")
end

function t.days_are_read_and_named()
  assert(Daily.key(2026, 3, 7) == "2026-03-07")
  assert(Daily.parse("2026-13-01") == nil and Daily.parse("nonsense") == nil and Daily.parse(nil) == nil)
  assert(Daily.long("2026-12-26") == "Saturday 26 Dec", Daily.long("2026-12-26"))
  assert(Daily.long("2024-02-29") == "Thursday 29 Feb", Daily.long("2024-02-29"))
  assert(Daily.long("2000-01-01") == "Saturday 1 Jan", Daily.long("2000-01-01"))
  assert(Daily.dayNumber("2027-01-01") - Daily.dayNumber("2026-12-31") == 1)
  assert(Daily.dayNumber("2028-03-01") - Daily.dayNumber("2028-02-28") == 2, "a leap year")
end

function t.every_day_has_its_own_dungeon()
  local seen = {}
  for d = 1, 28 do
    for m = 1, 12 do
      local s = Daily.seed(Daily.key(2027, m, d))
      assert(s == Daily.seed(Daily.key(2027, m, d)) and s >= 1 and s == math.floor(s))
      assert(not seen[s], "two days share a seed")
      seen[s] = true
    end
  end
end

function t.the_hero_changes_and_all_three_get_their_turn()
  local ids = {}
  for m = 1, 3 do
    for d = 1, 28 do ids[#ids + 1] = Daily.background(Daily.key(2026, m, d)) end
    if m ~= 2 then for d = 29, 31 do ids[#ids + 1] = Daily.background(Daily.key(2026, m, d)) end end
  end
  for i = 1, #ids - 4 do
    assert(not (ids[i] == ids[i + 1] and ids[i] == ids[i + 2]), "three days with the same hero")
    local seen, n = {}, 0
    for k = i, i + 4 do if not seen[ids[k]] then seen[ids[k]] = true; n = n + 1 end end
    assert(n == 3, "all three within five days")
  end
end

function t.floors_are_the_same_whatever_you_did_on_the_way()
  local day = "2026-12-26"
  local a = Game.new(Daily.seed(day), Daily.background(day), day)
  local b = Game.new(Daily.seed(day), Daily.background(day), day)
  assert(layout(a) == layout(b))
  for _ = 1, 57 do b.rng:next() end    -- b had a busier time of it
  for depth = 2, 6 do
    a:newFloor(depth)
    b:newFloor(depth)
    assert(layout(a) == layout(b), "floor " .. depth .. " differs")
    b.rng:next()
  end
end

function t.an_ordinary_descent_is_untouched()
  local g = Game.new(77)
  assert(g.daily == nil)
  local rng = g.rng
  g:newFloor(2)
  assert(g.rng == rng, "one stream of dice all the way down")
end

function t.a_saved_daily_remembers_its_day_and_its_floors()
  local day = "2026-12-26"
  local g = Game.new(Daily.seed(day), Daily.background(day), day)
  for _ = 1, 60 do Bot.step(g, "clever") end
  local back = Game.deserialize(g:serialize())
  assert(back.daily == day)
  g:newFloor(4)
  back:newFloor(4)
  assert(layout(g) == layout(back))
end

function t.the_best_try_of_the_day_is_kept()
  local list = {}
  Daily.begin(list, "2026-12-26")
  assert(Daily.finish(list, "2026-12-26", entry(5000)) == "first")
  Daily.begin(list, "2026-12-26")
  assert(Daily.finish(list, "2026-12-26", entry(4000)) == nil)
  assert(Daily.finish(list, "2026-12-26", entry(5000)) == nil, "a tie isn't a new best")
  Daily.begin(list, "2026-12-26")
  local how, rec = Daily.finish(list, "2026-12-26", entry(9000, 8))
  assert(how == "best" and rec.best.renown == 9000 and rec.tries == 3)
  assert(#list == 1)
end

function t.days_are_listed_newest_first_and_old_ones_go()
  local list = {}
  for m = 1, 3 do
    for d = 1, 28 do Daily.finish(list, Daily.key(2026, m, d), entry(d * 10)) end
  end
  assert(#list == Daily.KEEP)
  assert(list[1].day == "2026-03-28" and list[2].day == "2026-03-27")
  -- yesterday's run finished after today's first: it lands in its own place
  Daily.finish(list, "2026-03-29", entry(1))
  assert(list[1].day == "2026-03-29")
end

function t.streaks_count_days_with_a_result()
  local list = {}
  assert(Daily.streak(list, "2027-01-02") == 0)
  for _, k in ipairs({ "2026-12-28", "2026-12-30", "2026-12-31", "2027-01-01" }) do Daily.finish(list, k, entry(10)) end
  assert(Daily.streak(list, "2027-01-02") == 3, "today not played yet: the run stands")
  Daily.begin(list, "2027-01-02")
  assert(Daily.streak(list, "2027-01-02") == 3, "a try under way doesn't count yet")
  Daily.finish(list, "2027-01-02", entry(10))
  assert(Daily.streak(list, "2027-01-02") == 4)
  assert(Daily.streak(list, "2027-01-04") == 0, "a missed day breaks it")
end

function t.results_survive_the_file()
  local list = {}
  Daily.begin(list, "2026-12-25")
  Daily.begin(list, "2026-12-26")
  local won = entry(20000, 15)
  won.won = true
  Daily.finish(list, "2026-12-26", won)
  local text = Daily.encode(list)
  local back = Daily.decode(text)
  assert(#back == 2 and back[1].day == "2026-12-26" and back[1].tries == 1)
  assert(back[1].best.renown == 20000 and back[1].best.won and back[1].best.background == "duellist")
  assert(back[2].best == nil and back[2].tries == 1)
  assert(Daily.encode(back) == text)
  local messy = Daily.decode("rubbish\n2026-99-01|3\n" .. text .. "2026-12-26|9|1|2\n2026-12-01|2|broken|line\n")
  assert(#messy == 3 and messy[1].tries == 1 and messy[3].best == nil)
  assert(#Daily.decode(nil) == 0 and #Daily.decode("") == 0)
end

function t.every_twist_has_its_day()
  local size = #Twists.ORDER
  local n = 0
  for id, d in pairs(Twists.defs) do
    n = n + 1
    assert(#d.name <= 20 and #d.text <= 90, id .. " is too long for the screen")
  end
  assert(n == size)
  local ids = {}
  for m = 1, 12 do for d = 1, 28 do ids[#ids + 1] = Daily.twist(Daily.key(2027, m, d)) end end
  for i = 2, 28 do assert(ids[i] ~= ids[i - 1], "the same twist twice running") end
  local seen, kinds = {}, 0
  for _, id in ipairs(ids) do if not seen[id] then seen[id] = true; kinds = kinds + 1 end end
  assert(kinds == size, "all of them turn up")
end

-- A daily delve with this twist whatever the day says.
local function twisted(id, seed)
  local usual = Daily.twist
  Daily.twist = function() return id end
  local ok, g = pcall(Game.new, seed or 5, nil, "2026-12-26")
  Daily.twist = usual
  assert(ok, g)
  return g
end

function t.twists_do_what_they_say()
  local function over(id, count)
    local total = 0
    for seed = 1, 12 do
      local g = twisted(id, seed)
      g:newFloor(5)
      total = total + count(g)
    end
    return total
  end
  local function monsters(g) return #g.monsters end
  local function traps(g) return #g.traps end
  assert(over("market", monsters) > over(nil, monsters) * 1.1)
  assert(over("bruisers", monsters) < over(nil, monsters) * 0.85)
  assert(over("flagstones", traps) >= over(nil, traps) * 2.5)
  assert(over("rent", function(g) return g.vault and 1 or 0 end) >= 10)
  assert(over("muster", function(g) return g.armoury and 1 or 0 end) > over(nil, function(g) return g.armoury and 1 or 0 end) + 3)
  assert(over("insomnia", function(g)
    for _, m in ipairs(g.monsters) do if not m.awake and not m.statue then return 1 end end
    return 0
  end) == 0)
  local plain, tempers = twisted(nil), twisted("tempers")
  local a, b = plain:damageRange(plain.player)
  local c, d = tempers:damageRange(tempers.player)
  assert(c == a + 3 and d == b + 3)
  local m1, m2 = plain.monsters[1], tempers.monsters[1]
  assert(select(2, tempers:damageRange(m2)) == select(2, plain:damageRange(m1)) + 1)
  assert(twisted("stars").omenNext < plain.omenNext / 2)
  local gods = twisted("gods")
  gods.monsters = {}
  gods.depth = 2
  gods:descend()
  assert(gods.depth == 3 and gods.shrine, "a shrine on a floor that never has one")
  assert(plain:omenMod("xpMult", 1) == 1 and twisted("insomnia"):omenMod("xpMult", 1) == 1.25)
end

function t.twists_stay_in_the_daily_and_in_its_save()
  local day = "2026-12-26"
  assert(Game.new(5).twist == nil)
  local g = Game.new(Daily.seed(day), nil, day)
  assert(g.twist == Daily.twist(day))
  assert(Game.deserialize(g:serialize()).twist == g.twist)
  -- a daily begun before there were twists stays without one
  g.twist = nil
  assert(Game.deserialize(g:serialize()).twist == nil)
end

return t
