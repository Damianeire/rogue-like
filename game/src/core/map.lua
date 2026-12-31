-- Tile grid plus visibility/memory and BFS helpers. No LOVE dependency.

local Map = {}
Map.__index = Map

-- DOOR is a closed door (blocks sight, opens when anyone walks into it); OPEN_DOOR stays open.
-- LOCKED is a vault's iron door: as good as a wall until the hero turns the key (src/core/vault.lua).
local T = { WALL = 1, FLOOR = 2, STAIRS = 3, DOOR = 4, OPEN_DOOR = 5, LOCKED = 6 }
Map.T = T

-- 4-directional movement throughout the game (suits a D-pad).
Map.DIRS = { { 0, -1 }, { 1, 0 }, { 0, 1 }, { -1, 0 } }

function Map.new(w, h)
  -- rev counts changes to seen/visible so renderers can cache derived images.
  local m = setmetatable({ w = w, h = h, tiles = {}, seen = {}, visible = {}, rev = 0 }, Map)
  for i = 1, w * h do
    m.tiles[i] = T.WALL
    m.seen[i] = false
    m.visible[i] = false
  end
  return m
end

function Map:idx(x, y)
  return (y - 1) * self.w + x
end

function Map:xy(i)
  return (i - 1) % self.w + 1, math.floor((i - 1) / self.w) + 1
end

function Map:inBounds(x, y)
  return x >= 1 and y >= 1 and x <= self.w and y <= self.h
end

function Map:get(x, y)
  if not self:inBounds(x, y) then return T.WALL end
  return self.tiles[(y - 1) * self.w + x]
end

function Map:set(x, y, t)
  if self:inBounds(x, y) then self.tiles[(y - 1) * self.w + x] = t end
end

function Map:isWalkable(x, y)
  if self.blocked and self.blocked[(y - 1) * self.w + x] then return false end
  local t = self:get(x, y)
  return t ~= T.WALL and t ~= T.LOCKED
end

-- A floor tile something stands on for good (the merchant): you can see past it but not walk it.
function Map:block(x, y)
  self.blocked = self.blocked or {}
  self.blocked[(y - 1) * self.w + x] = true
end

-- And it's gone again.
function Map:unblock(x, y)
  if self.blocked then self.blocked[(y - 1) * self.w + x] = nil end
end

function Map:isBlocked(x, y)
  return self.blocked ~= nil and self.blocked[(y - 1) * self.w + x] == true
end

function Map:blocksSight(x, y)
  local t = self:get(x, y)
  return t == T.WALL or t == T.DOOR or t == T.LOCKED
end

-- Turns the key in a locked door at x, y: it swings open and stays open. Returns true if there was one.
function Map:unlock(x, y)
  if self:get(x, y) ~= T.LOCKED then return false end
  self:set(x, y, T.OPEN_DOOR)
  self.rev = self.rev + 1
  return true
end

-- Opens a closed door at x, y. Returns true if there was one.
function Map:openDoor(x, y)
  if self:get(x, y) ~= T.DOOR then return false end
  self:set(x, y, T.OPEN_DOOR)
  self.rev = self.rev + 1
  return true
end

function Map:isVisible(x, y)
  return self:inBounds(x, y) and self.visible[(y - 1) * self.w + x]
end

function Map:isSeen(x, y)
  return self:inBounds(x, y) and self.seen[(y - 1) * self.w + x]
end

function Map:clearVisible()
  local v = self.visible
  for i = 1, #v do v[i] = false end
  self.rev = self.rev + 1
end

function Map:markVisible(x, y)
  if self:inBounds(x, y) then
    local i = (y - 1) * self.w + x
    self.visible[i] = true
    self.seen[i] = true
  end
end

-- Reveal every floor tile and the walls that border floor (used by the Leaked Floor Plan).
function Map:revealAll()
  self.rev = self.rev + 1
  for y = 1, self.h do
    for x = 1, self.w do
      if self:isWalkable(x, y) then
        for dy = -1, 1 do
          for dx = -1, 1 do
            if self:inBounds(x + dx, y + dy) then
              self.seen[self:idx(x + dx, y + dy)] = true
            end
          end
        end
      end
    end
  end
end

-- BFS distance map from (sx, sy) across walkable tiles. Returns idx -> distance.
function Map:distances(sx, sy, maxDist)
  local w, h, tiles, blocked = self.w, self.h, self.tiles, self.blocked
  local WALL, LOCKED = T.WALL, T.LOCKED
  local dist = {}
  local start = (sy - 1) * w + sx
  local queue, head, tail = { start }, 1, 1
  dist[start] = 0
  while head <= tail do
    local ci = queue[head]
    head = head + 1
    local d = dist[ci]
    if not maxDist or d < maxDist then
      local x = (ci - 1) % w + 1
      local y = (ci - x) / w + 1
      for k = 1, 4 do                     -- the order of Map.DIRS: up, right, down, left
        local ni
        if k == 1 then ni = y > 1 and ci - w
        elseif k == 2 then ni = x < w and ci + 1
        elseif k == 3 then ni = y < h and ci + w
        else ni = x > 1 and ci - 1 end
        if ni and dist[ni] == nil then
          local t = tiles[ni]
          if t ~= WALL and t ~= LOCKED and not (blocked and blocked[ni]) then
            dist[ni] = d + 1
            tail = tail + 1
            queue[tail] = ni
          end
        end
      end
    end
  end
  return dist
end

return Map
