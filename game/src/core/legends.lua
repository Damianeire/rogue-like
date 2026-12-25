-- The Hall of Legends: the ten best runs ever, by peak renown. Pure Lua (the list, the order and
-- the file format); src/ui/legendfile.lua keeps it in legends.txt.

local L = {}

L.MAX = 10

-- What the Hall remembers about a finished run. `date` comes from the caller (core has no clock).
function L.entry(game, date)
  return {
    renown = math.floor(game.peakViewers or 0),
    floor = game.depth,
    level = game.player.level,
    kills = game.stats.kills,
    turns = game.turn,
    feats = #game.achievements.order,
    cause = game.deathCause or "?",
    date = date or "",
    background = game.background,     -- who fell (src/core/backgrounds.lua); nil for runs before v0.34.1
    won = game.won and true or nil,   -- beat the last boss
  }
end

-- Better first: more renown, then deeper, then fewer turns.
local function better(a, b)
  if a.renown ~= b.renown then return a.renown > b.renown end
  if a.floor ~= b.floor then return a.floor > b.floor end
  return a.turns < b.turns
end
L.better = better

-- Puts `e` in its place in `list` (kept to L.MAX). Returns its rank, or nil if it didn't make it.
-- A tie goes below the runs already there: you have to beat a legend to pass it.
function L.add(list, e)
  local rank = #list + 1
  for i, other in ipairs(list) do
    if better(e, other) then rank = i break end
  end
  if rank > L.MAX then return nil end
  table.insert(list, rank, e)
  while #list > L.MAX do list[#list] = nil end
  return rank
end

local FIELDS = { "renown", "floor", "level", "kills", "turns", "feats", "cause", "date" }
local NUMERIC = { renown = true, floor = true, level = true, kills = true, turns = true, feats = true }

local function clean(s)
  return (tostring(s):gsub("[|\r\n]", " "))
end

-- One run per line, fields split by "|". The background came later, so it's an optional ninth field, and a won run has
-- a tenth.
function L.encode(list)
  local lines = {}
  for i, e in ipairs(list) do
    local parts = {}
    for k, f in ipairs(FIELDS) do parts[k] = NUMERIC[f] and tostring(math.floor(e[f] or 0)) or clean(e[f] or "") end
    if e.background or e.won then parts[#parts + 1] = clean(e.background or "") end
    if e.won then parts[#parts + 1] = "won" end
    lines[i] = table.concat(parts, "|")
  end
  return table.concat(lines, "\n") .. "\n"
end

-- Reads it back, skipping damaged lines, sorted and trimmed (so a hand-edited file can't break it).
function L.decode(text)
  local list = {}
  for line in tostring(text or ""):gmatch("[^\r\n]+") do
    local parts = {}
    for p in (line .. "|"):gmatch("([^|]*)|") do parts[#parts + 1] = p end
    if #parts >= #FIELDS then
      local e, ok = {}, true
      for k, f in ipairs(FIELDS) do
        if NUMERIC[f] then
          e[f] = tonumber(parts[k])
          if not e[f] then ok = false end
        else
          e[f] = parts[k]
        end
      end
      local bg = parts[#FIELDS + 1]
      if bg and bg ~= "" then e.background = bg end
      if parts[#FIELDS + 2] == "won" then e.won = true end
      if ok then list[#list + 1] = e end
    end
  end
  table.sort(list, better)
  while #list > L.MAX do list[#list] = nil end
  return list
end

---------------------------------------------------------------------------
-- what killed you lately (for Pell's rivalries): the last few runs' killers, newest first
---------------------------------------------------------------------------

L.RECENT = 5          -- runs remembered
L.NEMESIS = 2         -- deaths among them before a kind of monster counts as a rival

function L.pushRecent(list, cause)
  table.insert(list, 1, tostring(cause or "?"))
  while #list > L.RECENT do list[#list] = nil end
  return list
end

-- name -> deaths, for every killer that got you at least L.NEMESIS times in the recent runs.
function L.nemeses(list)
  local counts, out = {}, {}
  for _, name in ipairs(list or {}) do counts[name] = (counts[name] or 0) + 1 end
  for name, n in pairs(counts) do
    if n >= L.NEMESIS and name ~= "?" and name ~= "mysterious causes" then out[name] = n end
  end
  return out
end

function L.encodeRecent(list)
  local lines = {}
  for i, name in ipairs(list) do lines[i] = clean(name) end
  return table.concat(lines, "\n") .. "\n"
end

function L.decodeRecent(text)
  local list = {}
  for line in tostring(text or ""):gmatch("[^\r\n]+") do
    if #list < L.RECENT then list[#list + 1] = line end
  end
  return list
end

return L
