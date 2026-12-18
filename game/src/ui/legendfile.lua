-- The Hall of Legends on disk (legends.txt in the LOVE save directory). List and format: src/core/legends.lua.

local Legends = require("src.core.legends")

local LegendFile = { FILE = "legends.txt", list = {}, readOnly = false }

function LegendFile.load()
  local ok, data = pcall(function()
    if not love.filesystem.getInfo(LegendFile.FILE) then return nil end
    return love.filesystem.read(LegendFile.FILE)
  end)
  LegendFile.list = Legends.decode(ok and data or nil)
end

-- Adds a finished run. Returns its rank in the Hall, or nil if it didn't make the ten.
function LegendFile.record(game)
  local rank = Legends.add(LegendFile.list, Legends.entry(game, os.date("%d %b %Y")))
  if rank and not LegendFile.readOnly then
    local ok, err = pcall(love.filesystem.write, LegendFile.FILE, Legends.encode(LegendFile.list))
    if not ok then print("legends not saved: " .. tostring(err)) end
  end
  return rank
end

return LegendFile
