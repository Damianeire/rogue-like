-- Vaults: a small treasury behind a locked iron door, on some floors from floor 2 (never a boss
-- floor). One of the floor's monsters wears the key round its neck, and is the tougher for it: beat it,
-- pick up the key, walk into the door. Pure Lua, no LOVE.
--
-- The state is game.vault: { x, y (the door), x1, y1, x2, y2 (the room), ox, oy (the tile outside
-- the door), locked, hasKey (the hero has it), seen, holderSeen, floorKey (it's lying about) }.
-- The keeper is an ordinary monster with m.vaultKey = true. The rules are in game.lua.
--
-- Three kinds (vault.kind, V.KINDS):
--   treasury  a prize, a second piece and two potions, all yours
--   choice    three prizes for three different slots (item.pick): take one and the others crumble
--   warden    a better prize, and a suit of armour behind it (m.statue) that wakes when anything is
--             taken (item.warded, then vault.robbed)
--
-- Vaults roll their own dice per floor and are carved out of solid rock after everything else has
-- been placed, so the rest of the floor is the same as it would be without one.

local RNG = require("src.core.rng")
local Items = require("src.core.items")
local Entities = require("src.core.entities")
local Map = require("src.core.map")

local T = Map.T
local DIRS = Map.DIRS

local V = {}

V.FROM = 2               -- first floor that can have one
V.CHANCE = 0.35          -- of a floor having one (if there's room for it)
V.KEEPER_HP = 1.5        -- the keeper has this much more HP than its kind
V.KEEPER_DMG = 1         -- and hits this much harder
V.SIZES = { { 5, 3 }, { 3, 3 } }   -- inside: tiles along the door's wall, tiles deep; first that fits

V.KINDS = { { id = "treasury", weight = 50 }, { id = "choice", weight = 25 }, { id = "warden", weight = 25 } }

-- (its own dice again, so the kinds don't change where vaults go)
function V.kindFor(seed, depth)
  return RNG.stream("vaultkind", seed or 1, depth):weighted(V.KINDS).id
end

function V.rng(seed, depth)
  return RNG.stream("vault", seed or 1, depth)
end

-- The room behind a door at (x, y) when you walk in direction (dx, dy): x1, y1, x2, y2.
local function roomBehind(x, y, dx, dy, along, deep)
  local half = math.floor(along / 2)
  if dx ~= 0 then
    local a, b = x + dx, x + dx * deep
    return math.min(a, b), y - half, math.max(a, b), y + half
  end
  local a, b = y + dy, y + dy * deep
  return x - half, math.min(a, b), x + half, math.max(a, b)
end

-- Solid rock all through the room and one tile round it (the door's own tile is in that ring)?
local function solidRock(map, x1, y1, x2, y2)
  if x1 < 3 or y1 < 3 or x2 > map.w - 2 or y2 > map.h - 2 then return false end
  for y = y1 - 1, y2 + 1 do
    for x = x1 - 1, x2 + 1 do
      if map:get(x, y) ~= T.WALL then return false end
    end
  end
  return true
end

-- Every place a vault of this size would fit, opening off one of the rooms. outside(x, y) says
-- whether a tile will do to stand on in front of the door.
function V.sites(map, rooms, along, deep, outside)
  local out = {}
  for _, r in ipairs(rooms) do
    for y = r.y, r.y + r.h - 1 do
      for x = r.x, r.x + r.w - 1 do
        if outside(x, y) then
          for _, d in ipairs(DIRS) do
            local wx, wy = x + d[1], y + d[2]
            if map:get(wx, wy) == T.WALL then
              local x1, y1, x2, y2 = roomBehind(wx, wy, d[1], d[2], along, deep)
              if solidRock(map, x1, y1, x2, y2) then
                out[#out + 1] = { x = wx, y = wy, ox = x, oy = y, dx = d[1], dy = d[2],
                  x1 = x1, y1 = y1, x2 = x2, y2 = y2 }
              end
            end
          end
        end
      end
    end
  end
  return out
end

-- A piece of gear from floor `depth` of at least quality `q` (or as near as thirty tries get), for a
-- slot not in `taken`.
function V.prize(r, depth, q, taken)
  local best
  for _ = 1, 30 do
    local it = Items.random(r, depth, "equipment")
    if not (taken and taken[it.def.slot]) then
      if not best or (it.quality or 0) > (best.quality or 0) then best = it end
      if (it.quality or 0) >= q then return it end
    end
  end
  return best or Items.random(r, depth, "equipment")
end

-- What's inside a treasury: the prize (Fine or better, from a few floors further down), a second piece of
-- gear for another slot, and a couple of Healing Potions.
function V.stock(r, depth)
  local prize
  for _ = 1, 30 do
    prize = Items.random(r, depth + 3, "equipment")
    if (prize.quality or 0) >= 1 then break end
  end
  local second
  for _ = 1, 10 do
    second = Items.random(r, depth + 1, "equipment")
    if second.def.slot ~= prize.def.slot then break end
  end
  local potions = Items.create("potion")
  potions.count = 2
  return prize, second, potions
end

-- The three on offer in a choice vault: Fine or better, each for a different slot.
function V.choices(r, depth)
  local out, taken = {}, {}
  for i = 1, 3 do
    out[i] = V.prize(r, depth + 4, 1, taken)
    taken[out[i].def.slot] = true
    out[i].pick = true
  end
  return out[1], out[2], out[3]
end

-- The suit of armour for floor `depth`, standing at (x, y).
function V.warden(depth, x, y)
  local m = Entities.monster(Entities.byId.vault_warden, x, y, depth)
  m.maxHp = 16 + 6 * depth
  m.hp = m.maxHp
  m.dmg = { 3 + math.floor(depth / 2), 7 + math.floor(depth / 2) }
  m.xp = 8 + 2 * depth
  m.statue, m.sprite = true, "warden_still"
  return m
end

-- Who has the key: any monster that will stand and fight for it (no bosses, no thieves, and none
-- of the frail ones that only tag along). With `far(m)`, the walk from the door to m, it's one of
-- the nearer half, so hunting for the key doesn't eat the whole torch. Nil if nobody will do.
function V.pickKeeper(r, monsters, far)
  local pool = {}
  for _, m in ipairs(monsters) do
    if not m.boss and not m.def.thief and not m.def.escort and not m.def.lurks then pool[#pool + 1] = m end
  end
  if #pool == 0 then return nil end
  if not far then return pool[r:int(1, #pool)] end
  local order = {}
  for i, m in ipairs(pool) do order[i] = { m = m, d = far(m), i = i } end
  table.sort(order, function(a, b) return a.d < b.d or (a.d == b.d and a.i < b.i) end)
  return order[r:int(1, math.ceil(#order / 2))].m
end

-- Digs a vault, if the floor rolls one and there's room. outside(x, y) as in V.sites. Returns the
-- vault, its contents as { item, x, y } rows and its warden if it has one, or nil. The keeper gets the key and its extra HP.
-- (chance: of there being one at all, if not the usual)
function V.place(seed, depth, map, rooms, monsters, outside, chance)
  if depth < V.FROM then return nil end
  local r = V.rng(seed, depth)
  if not r:chance(chance or V.CHANCE) then return nil end
  local site
  for _, size in ipairs(V.SIZES) do
    local sites = V.sites(map, rooms or {}, size[1], size[2], outside)
    if #sites > 0 then site = sites[r:int(1, #sites)] break end
  end
  if not site then return nil end
  local walk = map:distances(site.ox, site.oy)
  local keeper = V.pickKeeper(r, monsters, function(m) return walk[map:idx(m.x, m.y)] or 9999 end)
  if not keeper then return nil end

  keeper.vaultKey = true
  keeper.maxHp = math.floor(keeper.maxHp * V.KEEPER_HP + 0.5)
  keeper.hp = keeper.maxHp
  keeper.dmg = { keeper.dmg[1] + V.KEEPER_DMG, keeper.dmg[2] + V.KEEPER_DMG }
  if keeper.rangedDmg then
    keeper.rangedDmg = { keeper.rangedDmg[1] + V.KEEPER_DMG, keeper.rangedDmg[2] + V.KEEPER_DMG }
  end
  keeper.xp = math.floor(keeper.xp * V.KEEPER_HP + 0.5)

  for y = site.y1, site.y2 do
    for x = site.x1, site.x2 do map:set(x, y, T.FLOOR) end
  end
  map:set(site.x, site.y, T.LOCKED)

  -- the prize faces the door from the back wall, the rest stand either side of it
  local kind = V.kindFor(seed, depth)
  local prize, second, potions
  if kind == "choice" then prize, second, potions = V.choices(r, depth)
  else prize, second, potions = V.stock(r, depth) end
  local deep = (site.dx ~= 0) and (site.x2 - site.x1 + 1) or (site.y2 - site.y1 + 1)
  local bx, by = site.x + site.dx * deep, site.y + site.dy * deep
  local px, py = math.abs(site.dy), math.abs(site.dx)     -- along the back wall
  local side = (site.x2 - site.x1 >= 4 or site.y2 - site.y1 >= 4) and 2 or 1
  if r:chance(0.5) then side = -side end
  local warden
  if kind == "warden" then
    -- it stands against the back wall, and what it guards lies at its feet
    warden = V.warden(depth, bx, by)
    prize = V.prize(r, depth + 5, 2)
    bx, by = bx - site.dx, by - site.dy
    prize.warded, second.warded, potions.warded = true, true, true
  end
  local contents = {
    { item = prize, x = bx, y = by },
    { item = second, x = bx + px * side, y = by + py * side },
    { item = potions, x = bx - px * side, y = by - py * side },
  }
  return { x = site.x, y = site.y, ox = site.ox, oy = site.oy,
    x1 = site.x1, y1 = site.y1, x2 = site.x2, y2 = site.y2,
    kind = kind, locked = true, hasKey = false, seen = false, holderSeen = false }, contents, warden
end

-- Is (x, y) inside the vault (not its door)?
function V.inside(v, x, y)
  return v ~= nil and x >= v.x1 and x <= v.x2 and y >= v.y1 and y <= v.y2
end

return V
