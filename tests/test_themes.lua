-- Floor themes (src/core/themes.lua): which stone each floor gets, and the tiles for it

local Themes = require("src.core.themes")
local Game = require("src.core.game")
local Host = require("src.core.host")
local Sprites = require("src.ui.sprites")

local t = {}

local function eq(a, b, msg)
  if a ~= b then error((msg or "values differ") .. ": " .. tostring(a) .. " ~= " .. tostring(b), 2) end
end

function t.every_five_floors_the_stone_changes()
  local want = { [1] = "cellars", [5] = "cellars", [6] = "crypt", [10] = "crypt",
    [11] = "fungal", [15] = "fungal", [16] = "flooded", [20] = "flooded", [40] = "flooded" }
  for depth, id in pairs(want) do eq(Themes.forDepth(depth).id, id, "floor " .. depth) end
end

function t.you_enter_a_region_on_its_first_floor_only()
  local firsts = {}
  for depth = 1, 20 do
    if Themes.entering(depth) then firsts[#firsts + 1] = depth end
  end
  eq(table.concat(firsts, ","), "6,11,16")
end

function t.every_theme_has_its_tiles()
  for _, theme in ipairs(Themes.list) do
    for _, kind in ipairs(Themes.KINDS) do
      local name = theme.tiles[kind]
      local rows = Sprites.data[name]
      assert(rows, theme.id .. " has a sprite for " .. kind .. " (" .. tostring(name) .. ")")
      eq(#rows, 16, name .. " is 16 rows")
      for _, row in ipairs(rows) do
        eq(#row, 16, name .. " rows are 16 wide")
        for ch in row:gmatch(".") do
          assert(ch == "." or Sprites.palette[ch], name .. " uses only palette keys, not " .. ch)
        end
      end
    end
  end
  eq(Themes.byId.cellars.tiles.wall, "wall", "the cellars keep the old tiles")
end

function t.the_log_and_pell_mark_a_new_region()
  local g = Game.new(3)
  local function said(text)
    for _, m in ipairs(g.log) do if m.text:find(text, 1, true) then return true end end
    return false
  end
  assert(not said("You enter"), "nothing on floor 1")
  g:newFloor(6)
  assert(said("You enter the Crypt."), "the Crypt is announced")
  local pellCrypt = false
  for _, line in ipairs(Host.lines.region_crypt) do
    local stem = line:gsub("{depth}", "6"):sub(1, 20)
    if said(stem) then pellCrypt = true end
  end
  assert(pellCrypt, "Pell remarks on the Crypt")
  local before = #g.log
  g:newFloor(7)
  for i = before + 1, #g.log do assert(not g.log[i].text:find("You enter", 1, true), "only once") end
end

function t.pells_region_lines_fit_a_glance()
  for _, theme in ipairs(Themes.list) do
    for _, line in ipairs(Host.lines["region_" .. theme.id] or {}) do
      assert(#line <= 100, "short enough: " .. line)
    end
  end
end

return t
