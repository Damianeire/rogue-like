-- The lifetime feat record (feats.txt in the LOVE save directory) behind the feat gallery.
-- Survives death, new runs and updates; the format and the counting are in src/core/achievements.lua.

local A = require("src.core.achievements")

local FeatFile = { FILE = "feats.txt", life = {}, readOnly = false }

function FeatFile.load()
  local ok, data = pcall(function()
    if not love.filesystem.getInfo(FeatFile.FILE) then return nil end
    return love.filesystem.read(FeatFile.FILE)
  end)
  FeatFile.life = A.decodeLifetime(ok and data or nil)
end

function FeatFile.save()
  if FeatFile.readOnly then return end
  local ok, err = pcall(love.filesystem.write, FeatFile.FILE, A.encodeLifetime(FeatFile.life))
  if not ok then print("feats not saved: " .. tostring(err)) end
end

-- Adds a run's newly earned feats to the record and saves it if anything changed.
function FeatFile.bank(game)
  if game and game.testRun then return end   -- skipped-ahead test runs don't count
  if game and A.bank(game, FeatFile.life) > 0 then FeatFile.save() end
end

return FeatFile
