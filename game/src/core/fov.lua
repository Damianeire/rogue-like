-- Recursive shadowcasting field of view (after Bjorn Bergstrom's RogueBasin algorithm).

local FOV = {}

local MULT = {
  { 1, 0, 0, -1, -1, 0, 0, 1 },
  { 0, 1, -1, 0, 0, -1, 1, 0 },
  { 0, 1, 1, 0, 0, -1, -1, 0 },
  { 1, 0, 0, 1, -1, 0, 0, -1 },
}

local function castLight(map, cx, cy, row, start, finish, radius, xx, xy, yx, yy, mark)
  if start < finish then return end
  local radius2 = radius * radius
  local newStart = 0
  for j = row, radius do
    local dx, dy = -j - 1, -j
    local blocked = false
    while dx <= 0 do
      dx = dx + 1
      local X = cx + dx * xx + dy * xy
      local Y = cy + dx * yx + dy * yy
      local lSlope = (dx - 0.5) / (dy + 0.5)
      local rSlope = (dx + 0.5) / (dy - 0.5)
      if start < rSlope then
        -- not yet in the lit arc
      elseif finish > lSlope then
        break
      else
        if dx * dx + dy * dy < radius2 then mark(X, Y) end
        if blocked then
          if map:blocksSight(X, Y) then
            newStart = rSlope
          else
            blocked = false
            start = newStart
          end
        elseif map:blocksSight(X, Y) and j < radius then
          blocked = true
          castLight(map, cx, cy, j + 1, start, lSlope, radius, xx, xy, yx, yy, mark)
          newStart = rSlope
        end
      end
    end
    if blocked then break end
  end
end

-- Calls mark(x, y) for every tile visible from (cx, cy) within radius.
function FOV.compute(map, cx, cy, radius, mark)
  mark(cx, cy)
  for oct = 1, 8 do
    castLight(map, cx, cy, 1, 1.0, 0.0, radius,
      MULT[1][oct], MULT[2][oct], MULT[3][oct], MULT[4][oct], mark)
  end
end

return FOV
