-- Benchmark for the floors below the Landlord (tests/sim.lua stops at floor 15).
-- The clever bot plays down to a floor warded (as the title screen's Skip ahead does), is put on it at
-- full health without the ward, and plays on until it dies. Reports how far each hero got.
--
-- Usage from repo root:
--   luajit tests/deep.lua heroes FILE [count=100] [firstSeed=1] [floor=16]   make heroes (slow), once
--   luajit tests/deep.lua play FILE [--pre X.lua] [--tune k=v,k=v]           play them on (quick)
-- Heroes are kept as save strings, and the floor is laid out afresh for each `play`, so changes to
-- monsters take effect there. Run several `heroes` batches in parallel and `cat` the files together.

package.path = "game/?.lua;game/?/init.lua;" .. package.path

local Game = require("src.core.game")
local Bot = require("src.core.bot")
local Skip = require("src.core.skip")
local Entities = require("src.core.entities")

local mode, file = arg[1], arg[2]
assert(file and (mode == "heroes" or mode == "play"), "usage: see the top of tests/deep.lua")

if mode == "heroes" then
  local count, first, floor = tonumber(arg[3]) or 100, tonumber(arg[4]) or 1, tonumber(arg[5]) or 16
  local f = assert(io.open(file, "w"))
  for seed = first, first + count - 1 do
    local job = Skip.new(seed, floor)
    while not Skip.advance(job, 1000) do end
    local s = job.game:serialize()
    f:write(#s, "\n", s, "\n")
    f:flush()
  end
  f:close()
  return
end

local i = 3
while arg[i] do
  if arg[i] == "--pre" then dofile(arg[i + 1])
  elseif arg[i] == "--tune" then
    for k, v in arg[i + 1]:gmatch("([%w_]+)=([%d%.%-]+)") do
      assert(Entities.TUNING[k] ~= nil, "unknown tuning key " .. k)
      Entities.TUNING[k] = tonumber(v)
    end
  else error("unknown option " .. arg[i]) end
  i = i + 2
end

local f = assert(io.open(file, "r"))
local heroes = {}
while true do
  local n = f:read("*l")
  if not n then break end
  heroes[#heroes + 1] = f:read(tonumber(n))
  f:read(1)
end
f:close()

local n, sum, turns, first, reached, killers, foes, stuck = 0, 0, 0, 0, {}, {}, 0, 0
for h, s in ipairs(heroes) do
  local g = assert(Game.deserialize(s))
  local from, t0 = g.depth, g.turn
  first = from
  g.shrine = nil
  g:newFloor(from)
  foes = foes + #g.monsters
  local hp0 = g.player.maxHp
  local steps = 0
  while not g.dead and g.depth < from + 15 and steps < 40000 do
    Bot.step(g, "clever")
    steps = steps + 1
  end
  if not g.dead and g.depth < from + 15 then stuck = stuck + 1 end
  n = n + 1
  sum = sum + g.depth - from
  turns = turns + g.turn - t0
  for d = from + 1, g.depth do reached[d] = (reached[d] or 0) + 1 end
  if g.deathCause then killers[g.deathCause] = (killers[g.deathCause] or 0) + 1 end
end

local line = {}
for d = first + 1, first + 15 do
  if reached[d] then line[#line + 1] = ("%d:%.0f%%"):format(d, 100 * reached[d] / n) end
end
local ks = {}
for k, v in pairs(killers) do ks[#ks + 1] = { k, v } end
table.sort(ks, function(a, b) return a[2] > b[2] or (a[2] == b[2] and a[1] < b[1]) end)
for k = 1, #ks do ks[k] = ks[k][1] .. " " .. ks[k][2] end
print(("%d heroes set down on floor %d (%.1f monsters on it)"):format(n, first, foes / n))
print(("floors cleared: %.2f on average, %d turns%s"):format(sum / n, turns / n, stuck > 0 and (", " .. stuck .. " STUCK") or ""))
print("reached: " .. (#line > 0 and table.concat(line, " ") or "nothing further"))
print("killed by: " .. table.concat(ks, ", ", 1, math.min(8, #ks)))
