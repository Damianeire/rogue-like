-- Headless simulator: the bot plays many seeded games.
-- Fails (exit 1) on any crash or broken invariant; prints balance stats either way.
-- Usage from repo root:  luajit tests/sim.lua [games=150] [maxTurns=4000] [firstSeed=1]

package.path = "game/?.lua;game/?/init.lua;" .. package.path

local Game = require("src.core.game")
local Bot = require("src.core.bot")
local Map = require("src.core.map")

local GAMES = tonumber(arg[1]) or 150
local MAX_TURNS = tonumber(arg[2]) or 4000
local FIRST = tonumber(arg[3]) or 1

local function checkInvariants(g)
  local p, map = g.player, g.map
  if not g.dead then
    assert(p.hp > 0 and p.hp <= p.maxHp, "player hp out of range: " .. p.hp .. "/" .. p.maxHp)
  end
  assert(map:isWalkable(p.x, p.y), "player inside a wall")
  local ids = {}
  for _, e in ipairs(p.inventory) do
    assert(e.count and e.count >= 1, "inventory stack with bad count")
    assert(not ids[e.id], "two stacks of " .. e.id)
    ids[e.id] = true
  end
  local occ = {}
  for _, m in ipairs(g.monsters) do
    assert(m.hp > 0, "dead monster still listed: " .. m.name)
    assert(map:isWalkable(m.x, m.y), m.name .. " inside a wall")
    assert(not (m.x == p.x and m.y == p.y), m.name .. " on the player")
    local i = map:idx(m.x, m.y)
    assert(not occ[i], "two monsters on one tile")
    occ[i] = true
  end
end

local crashes, results = {}, {}
local killers, achCount = {}, {}
local t0 = os.clock()

for seed = FIRST, FIRST + GAMES - 1 do
  local ok, err = xpcall(function()
    local g = Game.new(seed)
    local steps = 0
    while not g.dead and g.turn < MAX_TURNS and steps < MAX_TURNS * 3 do
      Bot.step(g)
      steps = steps + 1
      checkInvariants(g)
    end
    results[#results + 1] = { seed = seed, depth = g.depth, turns = g.turn, dead = g.dead,
      level = g.player.level, viewers = g.peakViewers, killer = g.deathCause }
    if g.deathCause then killers[g.deathCause] = (killers[g.deathCause] or 0) + 1 end
    for _, id in ipairs(g.achievements.order) do achCount[id] = (achCount[id] or 0) + 1 end
  end, debug.traceback)
  if not ok then crashes[#crashes + 1] = { seed = seed, err = err } end
end

local depths, deaths, turns = {}, 0, 0
for _, r in ipairs(results) do
  depths[#depths + 1] = r.depth
  if r.dead then deaths = deaths + 1 end
  turns = turns + r.turns
end
table.sort(depths)
local function pct(q) return depths[math.max(1, math.floor(#depths * q + 0.5))] or 0 end

print(("Simulated %d games in %.1fs"):format(GAMES, os.clock() - t0))
if #results > 0 then
  print(("Depth reached: median %d, p10 %d, p90 %d, max %d"):format(pct(0.5), pct(0.1), pct(0.9), depths[#depths]))
  print(("Died: %d/%d   avg turns: %d"):format(deaths, #results, math.floor(turns / #results)))
  local list = {}
  for k, v in pairs(killers) do list[#list + 1] = { k, v } end
  table.sort(list, function(a, b) return a[2] > b[2] end)
  local parts = {}
  for _, kv in ipairs(list) do parts[#parts + 1] = kv[1] .. " " .. kv[2] end
  print("Killed by: " .. table.concat(parts, ", "))
  list = {}
  for k, v in pairs(achCount) do list[#list + 1] = { k, v } end
  table.sort(list, function(a, b) return a[2] > b[2] end)
  parts = {}
  for _, kv in ipairs(list) do parts[#parts + 1] = kv[1] .. " " .. kv[2] end
  print("Achievements: " .. table.concat(parts, ", "))
end

if #crashes > 0 then
  print(("\n%d CRASHES / INVARIANT FAILURES"):format(#crashes))
  for i = 1, math.min(5, #crashes) do
    print(("seed %d:\n%s\n"):format(crashes[i].seed, crashes[i].err))
  end
  os.exit(1)
end
print("No crashes.")
