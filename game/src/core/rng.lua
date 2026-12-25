-- Deterministic Park-Miller PRNG.
-- Pure Lua with no bit ops, so results are identical on LuaJIT (LOVE) and plain Lua 5.1 (tests).

local RNG = {}
RNG.__index = RNG

local M = 2147483647
local A = 16807

function RNG.new(seed)
  seed = math.floor(tonumber(seed) or 1) % M
  if seed <= 0 then seed = seed + M - 1 end
  local r = setmetatable({ state = seed, seed = seed }, RNG)
  for _ = 1, 4 do r:next() end
  return r
end

-- A separate stream for one purpose: RNG.stream("vault", seed, depth). Use this rather than
-- RNG.new(seed * a + depth * b): this generator is linear, so seeds that differ by a fixed step
-- give first rolls that march in step too (until v0.35 that left whole runs without an armoury
-- and gave others one on eight floors running). Here every part is stirred in non-linearly.
function RNG.stream(name, ...)
  local h = 1
  local function stir(v)
    h = (h + v) % M
    for _ = 1, 3 do
      h = (h * A + 12345) % M
      local lo = h % 65536
      local hi = (h - lo) / 65536
      h = (h + lo * (2 * hi + 1)) % M     -- (below 2^33: exact in a double)
    end
  end
  for i = 1, #name do stir(name:byte(i)) end
  for i = 1, select("#", ...) do stir(math.floor(tonumber((select(i, ...))) or 1) % M) end
  return RNG.new(h)
end

function RNG:next()
  self.state = (self.state * A) % M
  return self.state
end

-- Uniform float in [0, 1)
function RNG:float()
  return (self:next() - 1) / (M - 1)
end

-- Uniform integer in [lo, hi]. With one argument, [1, lo].
function RNG:int(lo, hi)
  if hi == nil then lo, hi = 1, lo end
  if hi < lo then lo, hi = hi, lo end
  return lo + math.floor(self:float() * (hi - lo + 1))
end

function RNG:chance(p)
  return self:float() < p
end

function RNG:pick(list)
  if #list == 0 then return nil end
  return list[self:int(1, #list)]
end

-- Pick from a list of tables using a numeric weight field (default "weight").
function RNG:weighted(list, key)
  key = key or "weight"
  local total = 0
  for _, v in ipairs(list) do total = total + (v[key] or 1) end
  if total <= 0 then return nil end
  local roll = self:float() * total
  for _, v in ipairs(list) do
    roll = roll - (v[key] or 1)
    if roll < 0 then return v end
  end
  return list[#list]
end

function RNG:shuffle(list)
  for i = #list, 2, -1 do
    local j = self:int(1, i)
    list[i], list[j] = list[j], list[i]
  end
  return list
end

return RNG
