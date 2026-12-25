-- The Hall of Legends on disk (legends.txt in the LOVE save directory). List and format: src/core/legends.lua.

local Legends = require("src.core.legends")

local LegendFile = { FILE = "legends.txt", RECENT_FILE = "recent.txt", list = {}, recent = {}, readOnly = false }

local function readFile(name)
  local ok, data = pcall(function()
    if not love.filesystem.getInfo(name) then return nil end
    return love.filesystem.read(name)
  end)
  return ok and data or nil
end

local function writeFile(name, text)
  if LegendFile.readOnly then return end
  local ok, err = pcall(love.filesystem.write, name, text)
  if not ok then print(name .. " not saved: " .. tostring(err)) end
end

function LegendFile.load()
  LegendFile.list = Legends.decode(readFile(LegendFile.FILE))
  LegendFile.recent = Legends.decodeRecent(readFile(LegendFile.RECENT_FILE))
end

-- Kinds of monster that keep killing you (name -> deaths in the last few runs), for Pell.
function LegendFile.nemeses()
  return Legends.nemeses(LegendFile.recent)
end

-- Adds a finished run (and its killer to the recent list). Returns its rank in the Hall, or nil
-- if it didn't make the ten.
function LegendFile.record(game)
  if game.testRun then return nil end   -- skipped-ahead test runs don't count
  local rank = Legends.add(LegendFile.list, Legends.entry(game, os.date("%d %b %Y")))
  if rank then writeFile(LegendFile.FILE, Legends.encode(LegendFile.list)) end
  if game.deathCause and not game.retired then
    Legends.pushRecent(LegendFile.recent, game.deathCause)
    writeFile(LegendFile.RECENT_FILE, Legends.encodeRecent(LegendFile.recent))
  end
  return rank
end

return LegendFile
