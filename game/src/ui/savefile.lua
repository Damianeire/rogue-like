-- Saved runs in the LOVE save directory: one slot for the descent and one for the daily delve, so
-- a daily never costs you a long run. It's a roguelike: death deletes the save.

local Game = require("src.core.game")

local SaveFile = { FILE = "run.sav", DAILY = "daily.sav" }

-- The file a run is kept in.
local function fileFor(game)
  return game.daily and SaveFile.DAILY or SaveFile.FILE
end

function SaveFile.exists(file)
  return love.filesystem.getInfo(file or SaveFile.FILE) ~= nil
end

-- Saves a living run. Returns true on success; never throws (a failed save mustn't end the run).
function SaveFile.write(game)
  if not game or game.dead then return false end
  local ok, data = pcall(game.serialize, game)
  if not ok then
    print("save failed: " .. tostring(data))
    return false
  end
  local wrote, err = love.filesystem.write(fileFor(game), data)
  if not wrote then print("save failed: " .. tostring(err)) end
  return wrote and true or false
end

-- The saved Game in `file` (default: the descent), or nil. A save that can't be loaded (corrupt, or from an incompatible
-- version) is moved aside to run.bad so the title screen stops offering it.
function SaveFile.read(file)
  file = file or SaveFile.FILE
  if not SaveFile.exists(file) then return nil end
  local data = love.filesystem.read(file)
  local ok, game, err = pcall(Game.deserialize, data)
  if not ok then game, err = nil, game end
  if not game or game.dead then
    print("save not loaded: " .. tostring(err or "run had ended"))
    if data then love.filesystem.write("run.bad", data) end
    love.filesystem.remove(file)
    return nil
  end
  return game
end

function SaveFile.delete(file)
  file = file or SaveFile.FILE
  if SaveFile.exists(file) then love.filesystem.remove(file) end
end

-- Deletes the save of a run that has ended.
function SaveFile.deleteFor(game)
  SaveFile.delete(fileFor(game))
end

return SaveFile
