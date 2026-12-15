-- The pixel font (src/ui/pixelfont.lua)

local PixelFont = require("src.ui.pixelfont")

local t = {}

function t.every_printable_ascii_character_has_a_glyph()
  for c = 32, 126 do
    local ch = string.char(c)
    assert(PixelFont.glyphs[ch], "no glyph for '" .. ch .. "'")
  end
  assert(#PixelFont.order == 95, "exactly the 95 printable characters, got " .. #PixelFont.order)
end

function t.glyph_rows_are_consistent()
  for ch, g in pairs(PixelFont.glyphs) do
    assert(#g.rows == PixelFont.ROWS, ch .. ": " .. #g.rows .. " rows")
    assert(g.width >= 1 and g.width <= 5, ch .. ": width " .. g.width)
    local inked = false
    for i, row in ipairs(g.rows) do
      assert(#row == g.width, ("'%s' row %d is %d wide, expected %d"):format(ch, i, #row, g.width))
      assert(not row:find("[^#.]"), ch .. ": only # and . allowed")
      if row:find("#") then inked = true end
    end
    assert(inked or ch == " ", "'" .. ch .. "' is blank")
  end
end

function t.raster_lays_glyphs_out_for_newImageFont()
  local r = PixelFont.raster(2, 1, 1)
  assert(r.h == (PixelFont.ROWS + 2) * 2)
  assert(#r.glyphs == 95 and #r.seps == 96, "a separator before every glyph and one at the end")
  for i = 1, #r.ink, 2 do
    local x, y = r.ink[i], r.ink[i + 1]
    assert(x >= 0 and x < r.w and y >= 0 and y < r.h, "ink inside the image")
  end
  local sep = {}
  for _, x in ipairs(r.seps) do sep[x] = true end
  for i = 1, #r.ink, 2 do assert(not sep[r.ink[i]], "ink on a separator column") end
  -- the biggest size still fits in a texture any handheld GPU takes
  assert(PixelFont.raster(8, 1, 1).w <= 4096, "huge font too wide for a 4096 texture")
end

function t.every_game_string_is_covered()
  -- names and lines the player reads, from the data modules
  local mods = { "src.core.host", "src.core.entities", "src.core.items", "src.core.achievements" }
  local seen = {}
  local function walk(v)
    if type(v) == "string" then
      for ch in v:gmatch(".") do
        assert(PixelFont.glyphs[ch], ("missing glyph for byte %d in %q"):format(ch:byte(), v))
      end
    elseif type(v) == "table" and not seen[v] then
      seen[v] = true
      for k, x in pairs(v) do walk(k); walk(x) end
    end
  end
  for _, m in ipairs(mods) do walk(require(m)) end
end

return t
