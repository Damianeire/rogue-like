-- Save files: turns a whole Game into a string and back. Pure Lua (no LOVE), so it is unit tested.
--
-- The game state is a graph of plain tables with some shared references (the boss is also in the
-- monster list, minions point at their boss, events point at monsters). The encoder walks that
-- graph once, gives every table a number and writes it as a flat token stream, so shared
-- references and cycles come back exactly as they were. Static definitions (monster, boss, item
-- and feat types, Pell's lines) are not copied: they are written by name ("Entities.defs.goblin")
-- and looked up again on load, so a loaded monster's def is the very same table as a fresh one.
--
-- Format: a header line, then whitespace-separated tokens.
--   n<number>  s<len>:<bytes>  T  F  r<node>  c<len>:<constant path>
--   N<node> <metatable name or -> <pair count> then that many key/value pairs
--   E  (end of file: a save cut short by a power-off is rejected rather than half loaded)
-- A hand-rolled format rather than Lua source: no loadstring limits on big tables, and a
-- corrupt or hostile file can only fail to parse, never run code.

local Save = {}

Save.FORMAT = 1
local HEADER = "HOLLOWDEEP-SAVE " .. Save.FORMAT

-- Metatables that game state may carry, by name.
local function metatables()
  return {
    Game = require("src.core.game"),
    Map = require("src.core.map"),
    RNG = require("src.core.rng"),
  }
end

-- Module tables whose contents are constant definitions, walked in this order (first path wins).
local function modules()
  return {
    { "Entities", require("src.core.entities") },
    { "Items", require("src.core.items") },
    { "Achievements", require("src.core.achievements") },
    { "Host", require("src.core.host") },
    { "Map", require("src.core.map") },
    { "Game", require("src.core.game") },
  }
end

local function sortedKeys(t)
  local keys = {}
  for k in pairs(t) do
    local tk = type(k)
    if tk == "string" or tk == "number" then keys[#keys + 1] = k end
  end
  table.sort(keys, function(a, b)
    local ta, tb = type(a), type(b)
    if ta ~= tb then return ta == "number" end
    return a < b
  end)
  return keys
end

-- path <-> table for every table reachable from the modules. List entries with a string id are
-- named by that id, so adding a monster to the middle of the list doesn't break old saves.
local registry
local function constants()
  if registry then return registry end
  local byTable, byPath = {}, {}
  local function walk(t, path)
    if byTable[t] then return end
    byTable[t], byPath[path] = path, t
    for _, k in ipairs(sortedKeys(t)) do
      local v = t[k]
      if type(v) == "table" then
        local name = (type(k) == "number" and type(v.id) == "string") and v.id or tostring(k)
        walk(v, path .. "." .. name)
      end
    end
  end
  for _, m in ipairs(modules()) do walk(m[2], m[1]) end
  registry = { byTable = byTable, byPath = byPath }
  return registry
end

---------------------------------------------------------------------------
-- encode
---------------------------------------------------------------------------

-- Tokens for the small whole numbers a save is mostly made of (tile indexes, tiles, distances), kept
-- once made. (v0.40: this and sorting keys by kind made an autosave twice as quick.)
local small = {}
for v = 0, 80 * 48 do small[v] = "n" .. v end

local function numToken(v)
  if small[v] then return small[v] end
  if v ~= v then return "nnan" end
  if v == math.huge then return "ninf" end
  if v == -math.huge then return "n-inf" end
  if v == math.floor(v) and math.abs(v) < 2 ^ 53 then return ("n%d"):format(v) end
  return ("n%.17g"):format(v)
end

function Save.encode(root)
  local reg = constants()
  local mtName = {}
  for name, mt in pairs(metatables()) do mtName[mt] = name end
  local ids, order = {}, {}
  local out = { HEADER }

  local function ref(t)
    local c = reg.byTable[t]
    if c then return "c" .. #c .. ":" .. c end
    if not ids[t] then
      order[#order + 1] = t
      ids[t] = #order
    end
    return "r" .. ids[t]
  end

  local function value(v, where)
    local tv = type(v)
    if tv == "number" then return numToken(v)
    elseif tv == "string" then return "s" .. #v .. ":" .. v
    elseif tv == "boolean" then return v and "T" or "F"
    elseif tv == "table" then return ref(v)
    end
    error("cannot save a " .. tv .. " at " .. tostring(where))
  end

  ref(root)
  local i = 1
  while order[i] do
    local t = order[i]
    local mt = getmetatable(t)
    local name = "-"
    if mt ~= nil then
      name = mtName[mt]
      if not name then error("cannot save a table with an unknown metatable") end
    end
    -- canonical order (list part, then sorted keys) so the same state always saves the same bytes
    local parts = {}
    -- the list part runs up to the first gap (# can land past a gap in a sparse table, such as
    -- a distance map, and the gap would then read as a nil value)
    local n = 0
    while t[n + 1] ~= nil do n = n + 1 end
    local np = 0
    for j = 1, n do
      local v = t[j]
      parts[np + 1] = small[j] or numToken(j)
      parts[np + 2] = small[v] or value(v, j)
      np = np + 2
    end
    -- the other keys: booleans, then numbers, then strings, each kind in order
    local nums, strs = {}, {}
    for k in pairs(t) do
      local tk = type(k)
      if tk ~= "string" and tk ~= "number" and tk ~= "boolean" then
        error("cannot save a " .. tk .. " key")
      end
      if tk == "string" then strs[#strs + 1] = k
      elseif tk == "number" and not (k >= 1 and k <= n and k == math.floor(k)) then nums[#nums + 1] = k end
    end
    table.sort(nums)
    table.sort(strs)
    local function pair(k)
      parts[np + 1] = value(k, "key")
      parts[np + 2] = value(t[k], k)
      np = np + 2
    end
    if t[false] ~= nil then pair(false) end
    if t[true] ~= nil then pair(true) end
    for j = 1, #nums do pair(nums[j]) end
    for j = 1, #strs do pair(strs[j]) end
    n = np / 2
    out[#out + 1] = "N" .. i .. " " .. name .. " " .. n .. "\n" .. table.concat(parts, " ")
    i = i + 1
  end
  out[#out + 1] = "E"
  return table.concat(out, "\n") .. "\n"
end

---------------------------------------------------------------------------
-- decode
---------------------------------------------------------------------------

-- Returns the root table, or nil and an error message. Never throws on bad input.
function Save.decode(str)
  if type(str) ~= "string" then return nil, "no data" end
  local reg = constants()
  local mts = metatables()
  local pos = 1
  local len = #str

  local function fail(msg) error({ save = msg .. " at byte " .. pos }, 0) end

  local function skip()
    local _, e = str:find("^%s*", pos)
    pos = e + 1
  end

  local function lenString()
    local s, e, n = str:find("^(%d+):", pos + 1)
    if not s then fail("bad length") end
    n = tonumber(n)
    local first = e + 1
    if first + n - 1 > len then fail("truncated") end
    pos = first + n
    return str:sub(first, first + n - 1)
  end

  local nodes, defined = {}, {}
  local function node(id)
    local t = nodes[id]
    if not t then t = {}; nodes[id] = t end
    return t
  end

  local function token()
    skip()
    local c = str:sub(pos, pos)
    if c == "n" then
      local s, e, num = str:find("^n(%S+)", pos)
      if not s then fail("bad number") end
      pos = e + 1
      if num == "nan" then return 0 / 0 end
      if num == "inf" then return math.huge end
      if num == "-inf" then return -math.huge end
      local v = tonumber(num)
      if not v then fail("bad number") end
      return v
    elseif c == "s" then return lenString()
    elseif c == "T" then pos = pos + 1; return true
    elseif c == "F" then pos = pos + 1; return false
    elseif c == "r" then
      local s, e, id = str:find("^r(%d+)", pos)
      if not s then fail("bad reference") end
      pos = e + 1
      return node(tonumber(id))
    elseif c == "c" then
      local path = lenString()
      local t = reg.byPath[path]
      if not t then fail("unknown definition " .. path) end
      return t
    end
    fail("unexpected '" .. c .. "'")
  end

  local ok, result = pcall(function()
    if str:sub(1, #HEADER) ~= HEADER then fail("not a save file") end
    pos = #HEADER + 1
    local ended = false
    while true do
      skip()
      if pos > len then break end
      if str:sub(pos, pos) == "E" then ended = true; break end
      local s, e, id, name, count = str:find("^N(%d+) (%S+) (%d+)", pos)
      if not s then fail("bad node") end
      pos = e + 1
      local t = node(tonumber(id))
      if defined[t] then fail("node defined twice") end
      defined[t] = true
      for _ = 1, tonumber(count) do
        local k = token()
        local v = token()
        if type(k) == "table" or k == nil or k ~= k then fail("bad key") end
        t[k] = v
      end
      if name ~= "-" then
        local mt = mts[name]
        if not mt then fail("unknown type " .. name) end
        setmetatable(t, mt)
      end
    end
    if not ended then fail("truncated save") end
    if not nodes[1] then fail("empty save") end
    for id, t in pairs(nodes) do
      if not defined[t] then fail("missing node " .. id) end
    end
    return nodes[1]
  end)
  if ok then return result end
  if type(result) == "table" and result.save then return nil, result.save end
  return nil, tostring(result)
end

return Save
