-- A simple autopilot. Used by the headless simulator (crash + balance testing)
-- and by screenshot mode. It only plays as well as a cautious beginner.

local Map = require("src.core.map")
local T = Map.T
local DIRS = Map.DIRS

local Bot = {}

local function findItem(inv, pred)
  for i, it in ipairs(inv) do
    if pred(it) then return i end
  end
  return nil
end

local function weaponScore(it)
  if not it then return 0 end
  return it.def.dmg[1] + it.def.dmg[2] + (it.def.acc or 0)
end

-- Breadth-first search from the player. pred(x, y) marks a goal.
-- Walks only on tiles the player has seen unless omniscient is true.
-- Returns the first step {dx, dy}, or nil.
function Bot.bfs(game, pred, omniscient, occ)
  local map, p = game.map, game.player
  occ = occ or game:occupancy()
  local start = map:idx(p.x, p.y)
  local prev = { [start] = 0 }
  local qx, qy = { p.x }, { p.y }
  local head = 1
  while head <= #qx do
    local x, y = qx[head], qy[head]
    head = head + 1
    local ci = map:idx(x, y)
    if ci ~= start and pred(x, y) then
      local i = ci
      while prev[i] ~= start do i = prev[i] end
      local tx, ty = map:xy(i)
      return { tx - p.x, ty - p.y }
    end
    if ci == start or not occ[ci] then
      for k = 1, 4 do
        local nx, ny = x + DIRS[k][1], y + DIRS[k][2]
        if map:inBounds(nx, ny) then
          local ni = map:idx(nx, ny)
          if prev[ni] == nil and map:isWalkable(nx, ny) and (omniscient or map.seen[ni]) then
            prev[ni] = ci
            qx[#qx + 1] = nx
            qy[#qy + 1] = ny
          end
        end
      end
    end
  end
  return nil
end

function Bot.isFrontier(map, x, y)
  if not map:isSeen(x, y) or not map:isWalkable(x, y) then return false end
  for k = 1, 4 do
    local nx, ny = x + DIRS[k][1], y + DIRS[k][2]
    if map:inBounds(nx, ny) and not map:isSeen(nx, ny) then return true end
  end
  return false
end

function Bot.decide(game)
  local p, map = game.player, game.map
  local inv = p.inventory

  if p.hp <= p.maxHp * 0.45 then
    local i = findItem(inv, function(it) return it.def.effect == "heal" end)
    if i then return { type = "use", index = i } end
  end

  local i = findItem(inv, function(it) return it.def.effect == "box" end)
  if i then return { type = "use", index = i } end

  i = findItem(inv, function(it) return it.def.kind == "weapon" and weaponScore(it) > weaponScore(p.weapon) end)
  if i then return { type = "use", index = i } end

  local curArmor = p.armor and p.armor.def.armor or 0
  i = findItem(inv, function(it) return it.def.kind == "armor" and it.def.armor > curArmor end)
  if i then return { type = "use", index = i } end

  local adjacent = nil
  for _, d in ipairs(DIRS) do
    if game:monsterAt(p.x + d[1], p.y + d[2]) then adjacent = d break end
  end
  if adjacent then
    if not p.buffs.courage then
      i = findItem(inv, function(it) return it.def.effect == "buff_dmg" end)
      if i then return { type = "use", index = i } end
    end
    return { type = "move", dx = adjacent[1], dy = adjacent[2] }
  end

  local onStairs = map:get(p.x, p.y) == T.STAIRS
  local turnsHere = game.turn - game.stats.floorStartTurn
  local wantLeave = game.overtime or turnsHere > 250
  if onStairs and wantLeave then return { type = "interact" } end

  local occ = game:occupancy()
  local step = Bot.bfs(game, function(x, y)
    local idx = map:idx(x, y)
    if occ[idx] and map.visible[idx] then return true end
    return map.visible[idx] and #inv < game.INV_SIZE and game:hasItemAt(x, y)
  end, false, occ)

  if not step and not wantLeave then
    step = Bot.bfs(game, function(x, y) return Bot.isFrontier(map, x, y) end, false, occ)
  end
  if not step then
    if onStairs then return { type = "interact" } end
    step = Bot.bfs(game, function(x, y) return map:get(x, y) == T.STAIRS end, false, occ)
  end
  if not step then
    step = Bot.bfs(game, function(x, y) return map:get(x, y) == T.STAIRS end, true, occ)
  end
  if step then return { type = "move", dx = step[1], dy = step[2] } end
  return { type = "wait" }
end

-- Plays one turn. Falls back to waiting if the chosen action didn't use a turn.
function Bot.step(game)
  local action = Bot.decide(game)
  if not game:playerAction(action) then
    game:playerAction({ type = "wait" })
  end
  return action
end

return Bot
