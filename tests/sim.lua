-- Headless simulator: the benchmark bots play many seeded games.
-- Fails (exit 1) on any crash or broken invariant; prints balance stats either way.
--
-- Usage from repo root:
--   luajit tests/sim.lua [games=100] [maxTurns=8000] [firstSeed=1] [--bot dumb|clever|both]
--                        [--depth 15] [--quiet] [--tune key=value,key=value]
-- --tune overrides Entities.TUNING for balance experiments, e.g. --tune hpGrowth=0.1,packChance=0.2
-- --noslot helmet,ring  takes the gear for those slots out of the game (for measuring gear power)
-- --extragear 0.3       overrides Game.EXTRA_GEAR (chance of a bonus piece of gear per floor)
-- --pre FILE.lua        runs FILE first (balance experiments that change monster or item definitions)
-- --shrines 2,4,6,8      shrine floors (or "none"); --only ember  the clever bot takes only that
-- blessing (walks past the rest); --force ember  the first shrine offers only that blessing
-- --omens gutter,feast   only those omens (or "none")
-- --merchant 0.5        chance of Mother Gannet turning up on a floor (0: never)
-- --vaults 0.35         chance of a locked vault on a floor (0: never)
-- --armouries 0.35      the same for armouries (0: never)
-- --altars 0.65         the same for the Thirsty Stone (0: never)
-- --nothrow             the clever bot never throws knives or flasks (measuring what they are worth)
-- --background sellsword  the hero background every run starts with (default: the Duellist)
-- --daily               play daily delves (one a day from 1 Jan 2026) instead of seeds, with the day's hero
-- --twist market        with --daily: every day has this twist (src/core/twists.lua; "none": no twists)
-- With no --bot, both bots play the same seeds and are reported side by side.
-- A run ends at death, at --depth (default 15) or at maxTurns.
-- "Survived" means reaching floor 10 (the balance target in CLAUDE.md).

package.path = "game/?.lua;game/?/init.lua;" .. package.path

local Game = require("src.core.game")
local Bot = require("src.core.bot")

local nums, flags = {}, {}
do
  local i = 1
  while i <= #arg do
    local a = arg[i]
    if a:sub(1, 2) == "--" then
      local v = arg[i + 1]
      if v and v:sub(1, 2) ~= "--" and a ~= "--quiet" then flags[a:sub(3)] = v; i = i + 1 else flags[a:sub(3)] = true end
    else
      nums[#nums + 1] = tonumber(a)
    end
    i = i + 1
  end
end

local GAMES = nums[1] or 100
local MAX_TURNS = nums[2] or 8000
local FIRST = nums[3] or 1
local MAX_DEPTH = tonumber(flags.depth) or 15
local SURVIVE = 10
if type(flags.tune) == "string" then
  local Entities = require("src.core.entities")
  for k, v in flags.tune:gmatch("([%w_]+)=([%d%.%-]+)") do
    assert(Entities.TUNING[k] ~= nil, "unknown tuning key " .. k)
    Entities.TUNING[k] = tonumber(v)
  end
end
if type(flags.noslot) == "string" then
  local Items = require("src.core.items")
  for slot in flags.noslot:gmatch("[%w_]+") do
    for _, id in ipairs(Items.ids) do
      if Items.defs[id].slot == slot then Items.defs[id].weight = 0 end
    end
  end
end
if type(flags.pre) == "string" then dofile(flags.pre) end
if type(flags.shrines) == "string" then
  local Blessings = require("src.core.blessings")
  Blessings.FLOORS = {}
  for f in flags.shrines:gmatch("%d+") do Blessings.FLOORS[tonumber(f)] = true end
end
if type(flags.only) == "string" then
  for _, d in ipairs(require("src.core.blessings").defs) do
    if d.id ~= flags.only then Bot.WALK_PAST[d.id] = true end
  end
end
if type(flags.omens) == "string" then
  -- only these omens (or "none": no omens at all)
  local Omens = require("src.core.omens")
  local keep = {}
  for id in flags.omens:gmatch("[%w_]+") do keep[id] = true end
  for _, d in ipairs(Omens.defs) do d.weight = keep[d.id] and 1 or 0 end
  if flags.omens == "none" then Omens.FROM = 1e9 end
end
local FORCE = type(flags.force) == "string" and flags.force or nil
local BACKGROUND = type(flags.background) == "string" and flags.background or nil
if BACKGROUND then assert(require("src.core.backgrounds").defs[BACKGROUND], "unknown background " .. BACKGROUND) end
if flags.merchant then require("src.core.merchant").CHANCE = tonumber(flags.merchant) end
if flags.vaults then require("src.core.vault").CHANCE = tonumber(flags.vaults) end
if flags.armouries then require("src.core.armoury").CHANCE = tonumber(flags.armouries) end
if flags.altars then require("src.core.altar").CHANCE = tonumber(flags.altars) end
if flags.nothrow then Bot.THROW = false end
if flags.extragear then require("src.core.game").EXTRA_GEAR = tonumber(flags.extragear) end
if type(flags.twist) == "string" then
  assert(flags.twist == "none" or require("src.core.twists").defs[flags.twist], "unknown twist " .. flags.twist)
  require("src.core.daily").twist = function() return flags.twist ~= "none" and flags.twist or nil end
end
local bots = (flags.bot == nil or flags.bot == "both") and { "dumb", "clever" } or { flags.bot }
for _, b in ipairs(bots) do
  assert(b == "dumb" or b == "clever", "unknown bot '" .. tostring(b) .. "' (dumb | clever | both)")
end

local function checkInvariants(g)
  local p, map = g.player, g.map
  if not g.dead then
    assert(p.hp > 0 and p.hp <= p.maxHp, "player hp out of range: " .. p.hp .. "/" .. p.maxHp)
  end
  assert(map:isWalkable(p.x, p.y), "player inside a wall")
  local ids = {}
  for _, e in ipairs(p.inventory) do
    assert(e.count and e.count >= 1, "inventory stack with bad count")
    local key = e.id .. ":" .. (e.quality or 0)
    assert(not ids[key], "two stacks of " .. key)
    ids[key] = true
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

local function runBot(kind)
  local crashes, results, killers, achCount, blessCount = {}, {}, {}, {}, {}
  local t0 = os.clock()
  for seed = FIRST, FIRST + GAMES - 1 do
    local ok, err = xpcall(function()
      local g
      if flags.daily then
        local Daily = require("src.core.daily")
        local day = Daily.key(2026 + math.floor((seed - 1) / 336), math.floor((seed - 1) / 28) % 12 + 1, (seed - 1) % 28 + 1)
        g = Game.new(Daily.seed(day), BACKGROUND or Daily.background(day), day)
      else
        g = Game.new(seed, BACKGROUND)
      end
      local steps = 0
      while not g.dead and g.depth < MAX_DEPTH and g.turn < MAX_TURNS and steps < MAX_TURNS * 3 do
        if FORCE and g.shrine and #g.blessings == 0 then g.shrine.offer = { FORCE } end
        Bot.step(g, kind)
        steps = steps + 1
        checkInvariants(g)
      end
      results[#results + 1] = { seed = seed, depth = g.depth, turns = g.turn, dead = g.dead,
        level = g.player.level, viewers = g.peakViewers, killer = g.deathCause,
        tonics = g.stats.tonicsDrunk, bossKills = g.stats.bossKills or 0, bought = g.stats.bought or 0,
        thrown = g.stats.thrown or 0, stolen = g.stats.stolen or 0, recovered = g.stats.recovered or 0,
        afflicted = g.stats.afflicted or 0, inflicted = g.stats.inflicted or 0, statusDamage = g.stats.statusDamage or 0,
        vaults = g.stats.vaults or 0, armouries = g.stats.armouries or 0, drinks = g.stats.altarDrinks or 0, sprung = g.stats.trapsSprung or 0, found = g.stats.trapsFound or 0 }
      if g.deathCause then killers[g.deathCause] = (killers[g.deathCause] or 0) + 1 end
      for _, id in ipairs(g.achievements.order) do achCount[id] = (achCount[id] or 0) + 1 end
      for _, id in ipairs(g.blessings) do blessCount[id] = (blessCount[id] or 0) + 1 end
    end, debug.traceback)
    if not ok then crashes[#crashes + 1] = { seed = seed, err = err } end
  end
  return { kind = kind, crashes = crashes, results = results, killers = killers,
    achCount = achCount, blessCount = blessCount, secs = os.clock() - t0 }
end

local function quantile(sorted, q)
  if #sorted == 0 then return "-" end
  return sorted[math.max(1, math.floor(#sorted * q + 0.5))]
end

local function topList(counts, n)
  local list = {}
  for k, v in pairs(counts) do list[#list + 1] = { k, v } end
  table.sort(list, function(a, b) return a[2] > b[2] or (a[2] == b[2] and a[1] < b[1]) end)
  local parts = {}
  for i = 1, math.min(n or #list, #list) do parts[#parts + 1] = list[i][1] .. " " .. list[i][2] end
  return #parts > 0 and table.concat(parts, ", ") or "-"
end

local function summarise(r)
  local n = #r.results
  local survived, deaths, turns, levels, tonics, bossKills, bought, thrown = 0, 0, 0, 0, 0, 0, 0, 0
  local stolen, recovered = 0, 0
  local afflicted, inflicted, statusDamage = 0, 0, 0
  local sprung, found, vaults, armouries, drinks = 0, 0, 0, 0, 0
  local deathFloors, depths = {}, {}
  local byFloor = {}
  for _, x in ipairs(r.results) do
    if x.depth >= SURVIVE then survived = survived + 1 end
    if x.dead then
      deaths = deaths + 1
      deathFloors[#deathFloors + 1] = x.depth
      byFloor[x.depth] = (byFloor[x.depth] or 0) + 1
    end
    depths[#depths + 1] = x.depth
    turns = turns + x.turns
    levels = levels + x.level
    tonics = tonics + x.tonics
    bossKills = bossKills + x.bossKills
    bought = bought + x.bought
    thrown = thrown + x.thrown
    stolen, recovered = stolen + x.stolen, recovered + x.recovered
    afflicted, inflicted, statusDamage = afflicted + x.afflicted, inflicted + x.inflicted, statusDamage + x.statusDamage
    sprung, found, vaults = sprung + x.sprung, found + x.found, vaults + x.vaults
    armouries = armouries + x.armouries
    drinks = drinks + x.drinks
  end
  table.sort(deathFloors)
  table.sort(depths)
  local floors = {}
  for f = 1, MAX_DEPTH do
    if byFloor[f] then floors[#floors + 1] = f .. ":" .. byFloor[f] end
  end
  return {
    n = n,
    survived = survived,
    pct = n > 0 and (100 * survived / n) or 0,
    deaths = deaths,
    medDeath = quantile(deathFloors, 0.5),
    p90Death = quantile(deathFloors, 0.9),
    medDepth = quantile(depths, 0.5),
    avgTurns = n > 0 and math.floor(turns / n) or 0,
    avgLevel = n > 0 and levels / n or 0,
    avgTonics = n > 0 and tonics / n or 0,
    avgBought = n > 0 and bought / n or 0,
    avgThrown = n > 0 and thrown / n or 0,
    avgStolen = n > 0 and stolen / n or 0,
    avgRecovered = n > 0 and recovered / n or 0,
    avgAfflicted = n > 0 and afflicted / n or 0,
    avgInflicted = n > 0 and inflicted / n or 0,
    avgStatusDamage = n > 0 and statusDamage / n or 0,
    avgSprung = n > 0 and sprung / n or 0,
    avgFound = n > 0 and found / n or 0,
    avgVaults = n > 0 and vaults / n or 0,
    avgArmouries = n > 0 and armouries / n or 0,
    avgDrinks = n > 0 and drinks / n or 0,
    bossKills = bossKills,
    floors = table.concat(floors, " "),
  }
end

local runs = {}
for _, kind in ipairs(bots) do runs[#runs + 1] = runBot(kind) end

print(("Seeds %d-%d, runs end at death, floor %d or turn %d. Survive = reach floor %d."):format(
  FIRST, FIRST + GAMES - 1, MAX_DEPTH, MAX_TURNS, SURVIVE))
local rows = {
  { "", function(r) return r.kind end },
  { "reached floor 10", function(_, s) return ("%d/%d (%.0f%%)"):format(s.survived, s.n, s.pct) end },
  { "died", function(_, s) return ("%d/%d"):format(s.deaths, s.n) end },
  { "death floor median", function(_, s) return tostring(s.medDeath) end },
  { "death floor p90", function(_, s) return tostring(s.p90Death) end },
  { "floor reached median", function(_, s) return tostring(s.medDepth) end },
  { "avg level", function(_, s) return ("%.1f"):format(s.avgLevel) end },
  { "avg tonics drunk", function(_, s) return ("%.1f"):format(s.avgTonics) end },
  { "avg items bought", function(_, s) return ("%.1f"):format(s.avgBought) end },
  { "avg throws", function(_, s) return ("%.1f"):format(s.avgThrown) end },
  { "avg thefts (got back)", function(_, s) return ("%.1f (%.1f)"):format(s.avgStolen, s.avgRecovered) end },
  { "statuses on you (dmg)", function(_, s) return ("%.1f (%.0f)"):format(s.avgAfflicted, s.avgStatusDamage) end },
  { "statuses you caused", function(_, s) return ("%.1f"):format(s.avgInflicted) end },
  { "traps sprung (seen)", function(_, s) return ("%.1f (%.1f)"):format(s.avgSprung, s.avgFound) end },
  { "vaults opened", function(_, s) return ("%.1f"):format(s.avgVaults) end },
  { "armouries cleared", function(_, s) return ("%.1f"):format(s.avgArmouries) end },
  { "drinks for the stone", function(_, s) return ("%.1f"):format(s.avgDrinks) end },
  { "avg turns", function(_, s) return tostring(s.avgTurns) end },
  { "boss kills", function(_, s) return tostring(s.bossKills) end },
  { "time", function(r) return ("%.1fs"):format(r.secs) end },
}
local stats = {}
for i, r in ipairs(runs) do stats[i] = summarise(r) end
for _, row in ipairs(rows) do
  local line = ("%-22s"):format(row[1])
  for i, r in ipairs(runs) do line = line .. ("%-18s"):format(row[2](r, stats[i])) end
  print(line)
end
for i, r in ipairs(runs) do
  print(("\n[%s] deaths by floor: %s"):format(r.kind, stats[i].floors ~= "" and stats[i].floors or "-"))
  print(("[%s] killed by: %s"):format(r.kind, topList(r.killers, 6)))
  print(("[%s] blessings taken: %s"):format(r.kind, topList(r.blessCount)))
  if not flags.quiet then print(("[%s] achievements: %s"):format(r.kind, topList(r.achCount))) end
end

local failed = false
for _, r in ipairs(runs) do
  if #r.crashes > 0 then
    failed = true
    print(("\n[%s] %d CRASHES / INVARIANT FAILURES"):format(r.kind, #r.crashes))
    for i = 1, math.min(5, #r.crashes) do
      print(("seed %d:\n%s\n"):format(r.crashes[i].seed, r.crashes[i].err))
    end
  end
end
if failed then os.exit(1) end
print("\nNo crashes.")
