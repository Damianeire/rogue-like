-- The Reckoning on disk (tally.txt in the LOVE save directory). Sums and format: src/core/tally.lua.

local Tally = require("src.core.tally")

local TallyFile = { FILE = "tally.txt", tally = Tally.new(), readOnly = false }

-- legends: the Hall's list, to start from when there's no reckoning yet (versions before it existed).
function TallyFile.load(legends)
  local ok, data = pcall(function()
    if not love.filesystem.getInfo(TallyFile.FILE) then return nil end
    return love.filesystem.read(TallyFile.FILE)
  end)
  if ok and data then TallyFile.tally = Tally.decode(data)
  else TallyFile.tally = Tally.fromLegends(legends) end
end

-- Adds a finished run (test runs don't count).
function TallyFile.record(game)
  if game.testRun then return end
  Tally.add(TallyFile.tally, game)
  if TallyFile.readOnly then return end
  local ok, err = pcall(love.filesystem.write, TallyFile.FILE, Tally.encode(TallyFile.tally))
  if not ok then print("reckoning not saved: " .. tostring(err)) end
end

return TallyFile
