-- Small persistent settings file in the LOVE save directory.

local Settings = { values = { swapAB = false, minimap = true, volume = "high", music = "high", font = "pixel" } }

local FILE = "settings.lua"

function Settings.load()
  if not love.filesystem.getInfo(FILE) then return end
  local ok, chunk = pcall(love.filesystem.load, FILE)
  if ok and chunk then
    local ok2, data = pcall(chunk)
    if ok2 and type(data) == "table" then
      for k, v in pairs(data) do Settings.values[k] = v end
    end
  end
end

function Settings.save()
  local parts = { "return {" }
  for k, v in pairs(Settings.values) do
    local val = type(v) == "string" and ("%q"):format(v) or tostring(v)
    parts[#parts + 1] = ("  %s = %s,"):format(k, val)
  end
  parts[#parts + 1] = "}"
  love.filesystem.write(FILE, table.concat(parts, "\n"))
end

return Settings
