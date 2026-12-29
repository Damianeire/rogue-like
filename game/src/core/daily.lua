-- The daily delve: one dungeon a day, the same floors and the same hero for every try, and the
-- day's best result kept. Pure Lua: the caller says what day it is (core has no clock), and
-- src/ui/dailyfile.lua keeps the results in daily.txt.
--
-- A day is a key, "2026-12-26". A run remembers its day (game.daily), so one finished after
-- midnight still counts for the day it began.

local RNG = require("src.core.rng")
local Backgrounds = require("src.core.backgrounds")
local Legends = require("src.core.legends")
local Twists = require("src.core.twists")

local D = {}

D.KEEP = 60        -- days remembered

local MONTHS = { "Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec" }
local WEEKDAYS = { "Sunday", "Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday" }

function D.key(y, m, d)
  return ("%04d-%02d-%02d"):format(y, m, d)
end

-- year, month, day; nil if `key` isn't a day.
function D.parse(key)
  local y, m, d = tostring(key or ""):match("^(%d%d%d%d)%-(%d%d)%-(%d%d)$")
  y, m, d = tonumber(y), tonumber(m), tonumber(d)
  if not y or m < 1 or m > 12 or d < 1 or d > 31 then return nil end
  return y, m, d
end

-- Days since a fixed point long ago (only differences and weekdays matter).
function D.dayNumber(key)
  local y, m, d = D.parse(key)
  if not y then return nil end
  if m <= 2 then y, m = y - 1, m + 12 end
  return 365 * y + math.floor(y / 4) - math.floor(y / 100) + math.floor(y / 400)
    + math.floor((153 * (m - 3) + 2) / 5) + d
end

-- "26 Dec"
function D.short(key)
  local _, m, d = D.parse(key)
  return m and (d .. " " .. MONTHS[m]) or "?"
end

-- "Saturday 26 Dec"
function D.long(key)
  local n = D.dayNumber(key)
  return n and (WEEKDAYS[(n + 2) % 7 + 1] .. " " .. D.short(key)) or "?"
end

function D.seed(key)
  local y, m, d = D.parse(key)
  return RNG.stream("daily", y, m, d):int(1, 2000000000)
end

-- The day picks who falls. Never the same hero more than two days running, and all three turn up
-- within any five days: each three-day block is its own shuffle of the three.
function D.background(key)
  local n = D.dayNumber(key)
  local block = math.floor(n / 3)
  local order = {}
  for i, id in ipairs(Backgrounds.ORDER) do order[i] = id end
  RNG.stream("daily hero", block):shuffle(order)
  return order[n % 3 + 1]
end

-- The day's twist (an id from src/core/twists.lua). Every one has its turn before any comes round again,
-- and never the same two days running.
function D.twist(key)
  local n = D.dayNumber(key)
  local size = #Twists.ORDER
  local function shuffled(block)
    local order = {}
    for i, id in ipairs(Twists.ORDER) do order[i] = id end
    RNG.stream("daily twist", block):shuffle(order)
    return order
  end
  local block = math.floor(n / size)
  local order = shuffled(block)
  if order[1] == shuffled(block - 1)[size] then order[1], order[2] = order[2], order[1] end
  return order[n % size + 1]
end

-- The dice a daily floor is laid out with: they depend on the day and the floor only, not on what
-- the hero got up to on the way down.
function D.floorRng(seed, depth)
  return RNG.stream("daily floor", seed, depth)
end

---------------------------------------------------------------------------
-- results: a list of days, newest first: { day, tries, best = a legends entry or nil }
---------------------------------------------------------------------------

function D.find(list, key)
  for _, r in ipairs(list) do
    if r.day == key then return r end
  end
end

local function newestFirst(a, b) return a.day > b.day end

local function dayRecord(list, key)
  local r = D.find(list, key)
  if not r then
    r = { day = key, tries = 0 }
    list[#list + 1] = r
    table.sort(list, newestFirst)
    while #list > D.KEEP do list[#list] = nil end
  end
  return r
end

-- A try begins.
function D.begin(list, key)
  local r = dayRecord(list, key)
  r.tries = r.tries + 1
  return r
end

-- A try is over. Returns "first" (the day's first result), "best" (beat it) or nil, and the
-- day's record. A tie doesn't beat the best.
function D.finish(list, key, entry)
  local r = dayRecord(list, key)
  r.tries = math.max(r.tries, 1)
  if not r.best then r.best = entry; return "first", r end
  if Legends.better(entry, r.best) then r.best = entry; return "best", r end
  return nil, r
end

-- Days in a row with a result, up to `today`. Today still to play doesn't break the run.
function D.streak(list, today)
  local done = {}
  for _, r in ipairs(list) do
    if r.best then done[D.dayNumber(r.day)] = true end
  end
  local n = D.dayNumber(today)
  if not done[n] then n = n - 1 end
  local count = 0
  while done[n] do count, n = count + 1, n - 1 end
  return count
end

-- One day per line: day|tries, and after that the best run as the Hall of Legends writes it.
function D.encode(list)
  local lines = {}
  for i, r in ipairs(list) do
    local line = r.day .. "|" .. math.floor(r.tries)
    if r.best then line = line .. "|" .. Legends.encode({ r.best }):gsub("\n", "") end
    lines[i] = line
  end
  return table.concat(lines, "\n") .. "\n"
end

-- Reads it back, skipping damaged lines and repeated days.
function D.decode(text)
  local list = {}
  for line in tostring(text or ""):gmatch("[^\r\n]+") do
    local day, tries, rest = line:match("^([%d%-]+)|(%d+)|?(.*)$")
    if day and D.parse(day) and not D.find(list, day) then
      list[#list + 1] = { day = day, tries = tonumber(tries), best = Legends.decode(rest)[1] }
    end
  end
  table.sort(list, newestFirst)
  while #list > D.KEEP do list[#list] = nil end
  return list
end

return D
