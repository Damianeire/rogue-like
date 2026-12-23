-- Floor themes: every five floors the dungeon changes its stone. Pure Lua, no LOVE.
-- Cosmetic only: a theme never touches the game RNG or the rules, so runs play out the same.
--
-- id      key for the tile sprites (src/ui/sprites.lua: floor_<id>, wall_<id>, door_<id> and so
--         on for each of Themes.KINDS; the cellars use the plain names); see t.tiles
-- name    shown in the log when you first set foot in it
-- from    first floor of the theme (each runs until the next one starts)

local Themes = {}

Themes.list = {
  { id = "cellars", name = "the Cellars", from = 1 },
  { id = "crypt", name = "the Crypt", from = 6 },
  { id = "fungal", name = "the Fungal Caverns", from = 11 },
  { id = "flooded", name = "the Flooded Halls", from = 16 },
}

Themes.byId = {}
for _, t in ipairs(Themes.list) do Themes.byId[t.id] = t end

-- Sprite names for each tile kind, worked out once (the renderer looks them up every frame).
Themes.KINDS = { "floor", "floor2", "wall", "wall_top", "door", "door_open", "door_locked", "door_unlocked", "door_arms", "stairs", "grate" }
for _, t in ipairs(Themes.list) do
  t.tiles = {}
  for _, kind in ipairs(Themes.KINDS) do
    t.tiles[kind] = (t.id == "cellars") and kind or (kind .. "_" .. t.id)
  end
end

-- The theme of a floor.
function Themes.forDepth(depth)
  local pick = Themes.list[1]
  for _, t in ipairs(Themes.list) do
    if depth >= t.from then pick = t end
  end
  return pick
end

-- True on the first floor of a theme after the cellars (where the log and Pell remark on it).
function Themes.entering(depth)
  if depth <= 1 then return false end
  return Themes.forDepth(depth) ~= Themes.forDepth(depth - 1)
end

return Themes
