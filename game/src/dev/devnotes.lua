-- Developer notes: the plain-Lua half of the F1 dev chat (src/dev/devchat.lua is the LOVE half).
-- Builds the note record and writes it as JSON. No LOVE calls, so tests/test_devnotes.lua covers it.
-- Everything under src/dev/ is left out of every build (see tools/check_release.sh).

local DevNotes = {}

DevNotes.MAX_NOTE = 400        -- characters a note may hold
DevNotes.LOG_LINES = 20        -- recent game-log lines kept in a note
DevNotes.OUTPUT_LINES = 30     -- recent print/error lines kept in a note

---------------------------------------------------------------------------
-- JSON (pretty-printed, keys sorted, so notes diff and read well)
---------------------------------------------------------------------------

local ESC = { ['"'] = '\\"', ["\\"] = "\\\\", ["\n"] = "\\n", ["\r"] = "\\r", ["\t"] = "\\t",
  ["\b"] = "\\b", ["\f"] = "\\f" }

local function quote(s)
  return '"' .. s:gsub('[%c"\\]', function(c)
    return ESC[c] or ("\\u%04x"):format(c:byte())
  end) .. '"'
end

local function isArray(t)
  local n = #t
  if n == 0 then return next(t) == nil end
  for k in pairs(t) do
    if type(k) ~= "number" or k < 1 or k > n or k % 1 ~= 0 then return false end
  end
  return true
end

local function encode(v, indent, out)
  local tv = type(v)
  if v == nil then out[#out + 1] = "null"
  elseif tv == "boolean" then out[#out + 1] = tostring(v)
  elseif tv == "number" then
    if v ~= v or v == math.huge or v == -math.huge then out[#out + 1] = "null"
    elseif v % 1 == 0 and math.abs(v) < 2 ^ 53 then out[#out + 1] = ("%d"):format(v)
    else out[#out + 1] = ("%.14g"):format(v) end
  elseif tv == "string" then out[#out + 1] = quote(v)
  elseif tv == "table" then
    local inner = indent .. "  "
    if isArray(v) then
      if #v == 0 then out[#out + 1] = "[]" return end
      out[#out + 1] = "[\n"
      for i, x in ipairs(v) do
        out[#out + 1] = inner
        encode(x, inner, out)
        out[#out + 1] = (i < #v) and ",\n" or "\n"
      end
      out[#out + 1] = indent .. "]"
    else
      local keys = {}
      for k in pairs(v) do keys[#keys + 1] = tostring(k) end
      table.sort(keys)
      out[#out + 1] = "{\n"
      for i, k in ipairs(keys) do
        out[#out + 1] = inner .. quote(k) .. ": "
        local x = v[k]
        if x == nil then x = v[tonumber(k)] end
        encode(x, inner, out)
        out[#out + 1] = (i < #keys) and ",\n" or "\n"
      end
      out[#out + 1] = indent .. "}"
    end
  else
    out[#out + 1] = quote(tostring(v))
  end
end

function DevNotes.json(v)
  local out = {}
  encode(v, "", out)
  return table.concat(out) .. "\n"
end

---------------------------------------------------------------------------
-- notes
---------------------------------------------------------------------------

-- "2026-12-17_14-03-22" for a time value (os.time()).
function DevNotes.stamp(t)
  return os.date("%Y-%m-%d_%H-%M-%S", t)
end

-- Trims a typed note: no leading/trailing space, at most MAX_NOTE characters (UTF-8 safe).
function DevNotes.clean(text)
  text = (text or ""):gsub("^%s+", ""):gsub("%s+$", "")
  if #text <= DevNotes.MAX_NOTE then return text end
  local cut = DevNotes.MAX_NOTE
  -- don't split a UTF-8 sequence: back up over continuation bytes
  while cut > 0 and text:byte(cut + 1) and text:byte(cut + 1) >= 0x80 and text:byte(cut + 1) < 0xC0 do
    cut = cut - 1
  end
  return text:sub(1, cut)
end

local function tail(list, n)
  local out = {}
  for i = math.max(1, #list - n + 1), #list do out[#out + 1] = list[i] end
  return out
end

-- The record saved as <stamp>.json. context comes from main.lua (screen, floor, player...),
-- output is the recent print/error lines, shot the screenshot's file name (or nil).
function DevNotes.record(note, context, output, shot, t)
  return {
    note = DevNotes.clean(note),
    status = "new",                 -- new -> in-progress -> processed (or needs-info)
    created = os.date("%Y-%m-%d %H:%M:%S", t),
    screenshot = shot,
    context = context or {},
    recentOutput = tail(output or {}, DevNotes.OUTPUT_LINES),
  }
end

-- The last n lines of a game's message log, oldest first.
function DevNotes.logTail(log, n)
  local out = {}
  for i = math.max(1, #(log or {}) - (n or DevNotes.LOG_LINES) + 1), #(log or {}) do
    local l = log[i]
    out[#out + 1] = type(l) == "table" and (l.text or "") or tostring(l)
  end
  return out
end

return DevNotes
