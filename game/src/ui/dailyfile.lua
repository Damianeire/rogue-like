-- The daily delve's results on disk (daily.txt in the LOVE save directory), and what day it is.
-- List and format: src/core/daily.lua.

local Daily = require("src.core.daily")
local Legends = require("src.core.legends")

local DailyFile = { FILE = "daily.txt", list = {}, readOnly = false }

function DailyFile.today()
  local t = os.date("*t")
  return Daily.key(t.year, t.month, t.day)
end

function DailyFile.load()
  local ok, data = pcall(function()
    if not love.filesystem.getInfo(DailyFile.FILE) then return nil end
    return love.filesystem.read(DailyFile.FILE)
  end)
  DailyFile.list = Daily.decode(ok and data or nil)
end

local function save()
  if DailyFile.readOnly then return end
  local ok, err = pcall(love.filesystem.write, DailyFile.FILE, Daily.encode(DailyFile.list))
  if not ok then print("daily results not saved: " .. tostring(err)) end
end

function DailyFile.begin(key)
  Daily.begin(DailyFile.list, key)
  save()
end

-- A daily run has ended: { result = "first" | "best" | nil, record = the day's record }.
-- nil for any other run.
function DailyFile.record(game)
  if not game.daily then return nil end
  local result, record = Daily.finish(DailyFile.list, game.daily, Legends.entry(game, Daily.short(game.daily)))
  save()
  return { result = result, record = record }
end

return DailyFile
