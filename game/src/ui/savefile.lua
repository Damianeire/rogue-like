-- The saved run in the LOVE save directory. One slot: it's a roguelike, death deletes it.

local Game = require("src.core.game")

local SaveFile = { FILE = "run.sav" }

function SaveFile.exists()
  return love.filesystem.getInfo(SaveFile.FILE) ~= nil
end

-- Saves a living run. Returns true on success; never throws (a failed save mustn't end the run).
function SaveFile.write(game)
  if not game or game.dead then return false end
  local ok, data = pcall(game.serialize, game)
  if not ok then
    print("save failed: " .. tostring(data))
    return false
  end
  local wrote, err = love.filesystem.write(SaveFile.FILE, data)
  if not wrote then print("save failed: " .. tostring(err)) end
  return wrote and true or false
end

-- The saved Game, or nil. A save that can't be loaded (corrupt, or from an incompatible
-- version) is moved aside to run.bad so the title screen stops offering it.
function SaveFile.read()
  if not SaveFile.exists() then return nil end
  local data = love.filesystem.read(SaveFile.FILE)
  local ok, game, err = pcall(Game.deserialize, data)
  if not ok then game, err = nil, game end
  if not game or game.dead then
    print("save not loaded: " .. tostring(err or "run had ended"))
    if data then love.filesystem.write("run.bad", data) end
    love.filesystem.remove(SaveFile.FILE)
    return nil
  end
  return game
end

function SaveFile.delete()
  if SaveFile.exists() then love.filesystem.remove(SaveFile.FILE) end
end

return SaveFile
