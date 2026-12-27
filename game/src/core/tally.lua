-- The Reckoning: lifetime numbers over every finished run (deaths and retirements). Pure Lua (the sums
-- and the file format); src/ui/tallyfile.lua keeps it in tally.txt, and the Hall of Legends shows it.

local Tally = {}

-- Added up over every run, and the best of any single run.
Tally.SUMS = { "runs", "won", "kills", "bosses", "floors", "turns", "chests", "potions", "vaults", "armouries",
  "drinks", "dealt", "taken" }
Tally.BESTS = { "deepest", "level", "bestKills", "maxHit" }

function Tally.new()
  local t = { slain = {}, by = {} }
  for _, k in ipairs(Tally.SUMS) do t[k] = 0 end
  for _, k in ipairs(Tally.BESTS) do t[k] = 0 end
  return t
end

local function bump(counts, name, n) counts[name] = (counts[name] or 0) + n end

-- Whether a death notice names something worth counting (retiring isn't a cause of death).
local function countsAsKiller(cause, won)
  return cause and cause ~= "" and cause ~= "?" and not (won and cause:find("^Nobody"))
end

-- Adds a finished run.
function Tally.add(t, game)
  local s = game.stats
  t.runs = t.runs + 1
  if game.won then t.won = t.won + 1 end
  t.kills = t.kills + (s.kills or 0)
  t.bosses = t.bosses + (s.bossKills or 0)
  t.floors = t.floors + game.depth
  t.turns = t.turns + game.turn
  t.chests = t.chests + (s.boxesOpened or 0)
  t.potions = t.potions + (s.tonicsDrunk or 0)
  t.vaults = t.vaults + (s.vaults or 0)
  t.armouries = t.armouries + (s.armouries or 0)
  t.drinks = t.drinks + (s.altarDrinks or 0)
  t.dealt = t.dealt + (s.damageDealt or 0)
  t.taken = t.taken + (s.damageTaken or 0)
  t.deepest = math.max(t.deepest, game.depth)
  t.level = math.max(t.level, game.player.level)
  t.bestKills = math.max(t.bestKills, s.kills or 0)
  t.maxHit = math.max(t.maxHit, s.maxHit or 0)
  for name, n in pairs(s.slain or {}) do bump(t.slain, name, n) end
  if not game.retired and countsAsKiller(game.deathCause, game.won) then bump(t.by, game.deathCause, 1) end
  return t
end

-- A first reckoning from what the Hall of Legends remembers, so older players don't start from nothing.
function Tally.fromLegends(list)
  local t = Tally.new()
  for _, e in ipairs(list or {}) do
    t.runs = t.runs + 1
    if e.won then t.won = t.won + 1 end
    t.kills, t.floors, t.turns = t.kills + e.kills, t.floors + e.floor, t.turns + e.turns
    t.deepest, t.level = math.max(t.deepest, e.floor), math.max(t.level, e.level)
    t.bestKills = math.max(t.bestKills, e.kills)
    if countsAsKiller(e.cause, e.won) then bump(t.by, e.cause, 1) end
  end
  return t
end

-- The n highest counts, as { name, count } rows, most first (ties by name).
function Tally.top(counts, n)
  local list = {}
  for name, c in pairs(counts) do list[#list + 1] = { name, c } end
  table.sort(list, function(a, b)
    if a[2] ~= b[2] then return a[2] > b[2] end
    return a[1] < b[1]
  end)
  for i = #list, n + 1, -1 do list[i] = nil end
  return list
end

-- Pell's verdict on it all.
function Tally.verdict(t)
  if t.runs == 0 then return "Nothing to reckon yet. Go and do something regrettable." end
  if t.won >= 5 then return "The Landlord has started hiding when he hears you on the stairs." end
  if t.won > 0 then return "You've beaten the Landlord. I mention it at parties. I'm not invited to many." end
  local worst = Tally.top(t.by, 1)[1]
  if worst and worst[2] >= 3 then
    return ("Killed by the same thing %d times. At this point it's a relationship."):format(worst[2])
  end
  if t.deepest >= 10 then return "Deeper than most. The tavern has stopped taking bets." end
  if t.runs >= 20 then return "Persistence is a virtue. So I'm told, repeatedly, by you." end
  if t.runs == 1 then return "One run. One data point. I'm calling it a trend." end
  return "Every great ballad has a slow start. This one is thorough about it."
end

---------------------------------------------------------------------------
-- as text: "key value" lines, then "slain|name|count" and "by|name|count"
---------------------------------------------------------------------------

local function clean(s) return (tostring(s):gsub("[|\r\n]", " ")) end

function Tally.encode(t)
  local lines = {}
  for _, list in ipairs({ Tally.SUMS, Tally.BESTS }) do
    for _, k in ipairs(list) do lines[#lines + 1] = ("%s %d"):format(k, t[k]) end
  end
  for _, key in ipairs({ "slain", "by" }) do
    for _, row in ipairs(Tally.top(t[key], 1e9)) do
      lines[#lines + 1] = ("%s|%s|%d"):format(key, clean(row[1]), row[2])
    end
  end
  return table.concat(lines, "\n") .. "\n"
end

-- Lines it can't make sense of are skipped, so a damaged file loses only those.
function Tally.decode(text)
  local t = Tally.new()
  for line in tostring(text or ""):gmatch("[^\r\n]+") do
    local key, n = line:match("^(%a+) (%d+)$")
    if key and type(t[key]) == "number" then t[key] = tonumber(n) end
    local which, name, count = line:match("^(%a+)|([^|]+)|(%d+)$")
    if which == "slain" or which == "by" then t[which][name] = tonumber(count) end
  end
  return t
end

return Tally
