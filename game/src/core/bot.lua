-- Autopilots. Used by the headless simulator (crash + balance benchmarks) and by
-- screenshot mode. Two styles:
--
--   dumb    Plays like someone mashing buttons: charges whatever it sees, takes the stairs
--           the moment it knows where they are, never retreats or rests, only drinks a tonic
--           when nearly dead, never touches Fizzy Courage, coupons or floor plans. It does
--           open chests and put on obviously better gear (mashing A in the pack).
--   clever  Plays like a careful, experienced player. Uses only what the player knows:
--           tiles it has seen, monsters in view, its own inventory and the floor timer.
--           No omniscient map, no peeking at the RNG. Throws knives at whatever is coming
--           (and goes to fetch them back), saves oil flasks for tough monsters and crowds.
--           The dumb bot never throws anything.
--
-- Both are the yardstick for balance (see CLAUDE.md). Pure Lua, no LOVE.

local Map = require("src.core.map")
local Items = require("src.core.items")
local Status = require("src.core.status")
local T = Map.T
local DIRS = Map.DIRS

local Bot = {}
Bot.KINDS = { "dumb", "clever" }
Bot.DEFAULT = "clever"

---------------------------------------------------------------------------
-- shared helpers
---------------------------------------------------------------------------

local function findItem(inv, pred)
  for i, it in ipairs(inv) do
    if pred(it) then return i end
  end
  return nil
end

local function isEffect(effect)
  return function(it) return it.def.effect == effect end
end

-- Breadth-first search from the player. pred(x, y) marks a goal.
-- Walks only on tiles the player has seen unless omniscient is true.
-- Tiles in occ (idx -> true) are goals-only, never walked through.
-- Returns the first step {dx, dy} and the path length, or nil.
-- (The simulator spends a third of its time here, so it works on plain tile indexes and keeps its
-- tables between calls: `mark` holds the number of the search that last reached a tile. pred must
-- not start a search of its own.)
local mark, prev, dist, queue, searchNo = {}, {}, {}, {}, 0

function Bot.bfs(game, pred, omniscient, occ)
  local map, p = game.map, game.player
  occ = occ or game:occupancy()
  local w, h, tiles, seen, blocked = map.w, map.h, map.tiles, map.seen, map.blocked
  local WALL, LOCKED = T.WALL, T.LOCKED
  searchNo = searchNo + 1
  local no = searchNo
  local start = (p.y - 1) * w + p.x
  mark[start], prev[start], dist[start] = no, 0, 0
  queue[1] = start
  local head, tail = 1, 1
  while head <= tail do
    local ci = queue[head]
    head = head + 1
    local x = (ci - 1) % w + 1
    local y = (ci - x) / w + 1
    if ci ~= start and pred(x, y) then
      local i = ci
      while prev[i] ~= start do i = prev[i] end
      local tx, ty = map:xy(i)
      return { tx - p.x, ty - p.y }, dist[ci]
    end
    if ci == start or not occ[ci] then
      for k = 1, 4 do                     -- the order of Map.DIRS: up, right, down, left
        local ni
        if k == 1 then ni = y > 1 and ci - w
        elseif k == 2 then ni = x < w and ci + 1
        elseif k == 3 then ni = y < h and ci + w
        else ni = x > 1 and ci - 1 end
        if ni and mark[ni] ~= no and (omniscient or seen[ni]) then
          local t = tiles[ni]
          if t ~= WALL and t ~= LOCKED and not (blocked and blocked[ni]) then
            mark[ni], prev[ni], dist[ni] = no, ci, dist[ci] + 1
            tail = tail + 1
            queue[tail] = ni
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

-- Number of walkable orthogonal neighbours: 2 in a corridor or doorway, up to 4 in a room.
function Bot.openness(map, x, y)
  local n = 0
  for k = 1, 4 do
    if map:isWalkable(x + DIRS[k][1], y + DIRS[k][2]) then n = n + 1 end
  end
  return n
end

local function adjacentMonsters(game)
  local p, list = game.player, {}
  for _, m in ipairs(game.monsters) do
    if not m.statue and math.abs(m.x - p.x) + math.abs(m.y - p.y) == 1 then list[#list + 1] = m end
  end
  return list
end

local function stairsKnown(game)
  local s = game.stairs
  return s and game.map:isSeen(s.x, s.y)
end

local function stepTo(step)
  return { type = "move", dx = step[1], dy = step[2] }
end

-- How good a character sheet is, as one number. Damage counts per point of its range (so +1
-- Attack is worth 2), Accuracy 1, Defence and Evasion 2 (each roughly halves a point of every
-- hit), Crit and Max HP a little. Only used to compare gear for the same slot.
function Bot.sheetValue(s)
  return s.dmgLo + s.dmgHi + s.accuracy + 2 * s.defence + 2 * s.evasion + 0.3 * s.crit + 0.3 * s.maxHp
end

local sheetNow, sheetTry = {}, {}

-- Inventory index of the best gear upgrade over what is worn, or nil.
function Bot.equipUpgrade(game)
  local inv = game.player.inventory
  local base = Bot.sheetValue(game:statSheet(sheetNow))
  local best, bestGain = nil, 0.01
  for i, entry in ipairs(inv) do
    if entry.def.slot then
      local gain = Bot.sheetValue(game:previewEquip(entry, sheetTry)) - base
      if gain > bestGain then best, bestGain = i, gain end
    end
  end
  return best
end

-- In a choice vault (item.pick), the one of those in view most worth having, or nil.
function Bot.bestPick(game)
  local base, best, bestGain = nil, nil, nil
  for _, it in ipairs(game.items) do
    if it.pick and it.seen then
      base = base or Bot.sheetValue(game:statSheet(sheetNow))
      local gain = Bot.sheetValue(game:previewEquip(it, sheetTry)) - base
      if not best or gain > bestGain then best, bestGain = it, gain end
    end
  end
  return best
end

---------------------------------------------------------------------------
-- dumb bot
---------------------------------------------------------------------------

function Bot.decideDumb(game)
  local p, map = game.player, game.map
  local inv = p.inventory

  if p.hp <= p.maxHp * 0.2 then
    local i = findItem(inv, isEffect("heal"))
    if i then return { type = "use", index = i } end
  end

  local adj = adjacentMonsters(game)
  if #adj > 0 then
    return { type = "move", dx = adj[1].x - p.x, dy = adj[1].y - p.y }
  end

  local exitOpen = not game.stairsSealed
  if exitOpen and map:get(p.x, p.y) == T.STAIRS then return { type = "interact" } end

  local i = findItem(inv, isEffect("box")) or Bot.equipUpgrade(game)
  if i then return { type = "use", index = i } end

  local none = {}
  if exitOpen and stairsKnown(game) then
    -- straight for the stairs, bumping into anything in the way
    local step = Bot.bfs(game, function(x, y) return map:get(x, y) == T.STAIRS end, false, none)
    if step then return stepTo(step) end
  end

  -- charge the nearest monster in view
  local occ = game:occupancy()
  local step = Bot.bfs(game, function(x, y)
    local i = map:idx(x, y)
    return occ[i] and map.visible[i]
  end, false, occ)
  if step then return stepTo(step) end

  step = Bot.bfs(game, function(x, y) return Bot.isFrontier(map, x, y) end, false, occ)
            or Bot.bfs(game, function(x, y) return Bot.isFrontier(map, x, y) end, false, none)
  if step then return stepTo(step) end
  -- sealed hatch and nothing left to explore: the boss is by the stairs, go and find it
  if stairsKnown(game) and map:get(p.x, p.y) ~= T.STAIRS then
    step = Bot.bfs(game, function(x, y) return map:get(x, y) == T.STAIRS end, false, none)
    if step then return stepTo(step) end
  end
  return { type = "wait" }
end

---------------------------------------------------------------------------
-- clever bot
---------------------------------------------------------------------------

-- Expected damage per player attack against m.
local function playerDpa(game, m)
  local lo, hi = game:damageRange(game.player)
  local avg = (lo + hi) / 2 * ((100 + game:stat("crit")) / 100) - game:armorOf(m) / 2
  return math.max(1, avg) * game:hitChance(game.player, m)
end

-- Expected damage m deals to the player per player turn.
local function monsterDpt(game, m)
  local p = game.player
  local armor = game:armorOf(p) / 2
  local avg = (m.dmg[1] + m.dmg[2]) / 2 * 1.05 - armor
  -- a sting or a scorch keeps hurting after the hit; a stun hands it a free swing now and then
  local af = m.def.afflicts
  if af then
    if af.id == "stun" then avg = avg * (1 + af.chance * 0.5)
    else avg = avg + af.chance * af.turns * (af.dmg or 1) * 0.7 end
  end
  local actions = m.speed / 100
  if m.def.erratic then actions = actions * (1 - m.def.erratic) end
  local dpt = math.max(1, avg) * actions
  local r = m.def.ranged
  if r and m.rangedDmg then
    -- a shooter fires once per reload, whether we close in or not
    local ravg = (m.rangedDmg[1] + m.rangedDmg[2]) / 2 * 1.05 - armor
    dpt = math.max(dpt, math.max(1, ravg) * actions / r.reload)
  end
  return dpt * game:hitChance(m, p)
end

-- A visible shooter that can hit us from where it stands (it won't walk up to be hit).
local function shooterInRange(game, list)
  local p, best, bd = game.player, nil, 99
  for _, m in ipairs(list) do
    local r = m.def.ranged
    if r then
      local d = math.abs(m.x - p.x) + math.abs(m.y - p.y)
      if d >= 2 and d <= r.range and d < bd then best, bd = m, d end
    end
  end
  return best
end

-- Worst plausible damage from m in one player turn (no crit), used for emergencies.
local function monsterBurst(game, m)
  local hits = math.max(1, math.ceil(m.speed / 100))
  return m.dmg[2] * hits
end

local function turnsToKill(game, m)
  return math.ceil(m.hp / playerDpa(game, m))
end

-- Expected HP lost fighting every monster in the list one after another (corridor style):
-- each one hits us for as long as it takes to kill it, the others queue up behind.
local function fightCost(game, list)
  local cost = 0
  for _, m in ipairs(list) do
    local c = monsterDpt(game, m) * turnsToKill(game, m)
    -- a splitter turns into two of itself partway through: allow for the second mouth
    if m.def.splits and m.hp >= 6 then c = c * 1.6 end
    -- killing a burster up close means a lungful of whatever it bursts with
    local b = m.def.bursts
    if b and not (b.id == "poison" and game:perk("noPoison") == true) then c = c + b.turns * (b.dmg or 1) end
    -- one that gets up again costs a turn more: the blow that scatters its bones
    if m.def.rises and not m.risen and not m.heap then c = c + monsterDpt(game, m) end
    -- a hooker gets a cast or so in on the way (the hook bites as hard as its blows)
    if m.def.hooks and Bot.MIND_HOOKS then c = c + monsterDpt(game, m) * 100 / m.speed end
    cost = cost + c
  end
  return cost
end

local function isTough(game, m)
  return turnsToKill(game, m) >= 3 and monsterDpt(game, m) >= 2.5
end

-- Multi-source distance map from the given monsters across walkable tiles.
local function monsterDistances(game, list, limit)
  local map = game.map
  local dist, qx, qy = {}, {}, {}
  for _, m in ipairs(list) do
    local i = map:idx(m.x, m.y)
    if not dist[i] then
      dist[i] = 0
      qx[#qx + 1], qy[#qy + 1] = m.x, m.y
    end
  end
  local head = 1
  while head <= #qx do
    local x, y = qx[head], qy[head]
    head = head + 1
    local d = dist[map:idx(x, y)]
    if d < limit then
      for k = 1, 4 do
        local nx, ny = x + DIRS[k][1], y + DIRS[k][2]
        if map:isWalkable(nx, ny) then
          local ni = map:idx(nx, ny)
          if not dist[ni] then
            dist[ni] = d + 1
            qx[#qx + 1], qy[#qy + 1] = nx, ny
          end
        end
      end
    end
  end
  return dist
end

-- First step towards the nearest corridor/doorway tile (at most 4 steps away) that we can
-- reach before any of the threats can.
local function chokepointStep(game, threats)
  local map = game.map
  local mdist = monsterDistances(game, threats, 12)
  local occ = game:occupancy()
  local step, len = Bot.bfs(game, function(x, y)
    local i = map:idx(x, y)
    return not occ[i] and Bot.openness(map, x, y) <= 2 and (mdist[i] or 99) > 1
  end, false, occ)
  if step and len <= 4 then
    local target = (mdist[map:idx(game.player.x + step[1], game.player.y + step[2])] or 99)
    if target >= 1 then return step end
  end
  return nil
end

-- Per-game memory for the clever bot (kept out of the game state).
local memory = setmetatable({}, { __mode = "k" })

local function mem(game)
  local m = memory[game]
  if not m or m.depth ~= game.depth then
    m = { depth = game.depth, waited = 0 }
    memory[game] = m
  end
  return m
end

local function countOf(inv, effect)
  local n = 0
  for _, it in ipairs(inv) do
    if it.def.effect == effect then n = n + (it.count or 1) end
  end
  return n
end

-- Bot.THROW = false turns the clever bot's throwing off (for measuring what throwables are worth).
Bot.THROW = true

-- A throw worth making now, while nothing is adjacent: { type = "throw", ... } or nil.
-- Knives at the nearest thing in line; an oil flask only at something tough, a boss or a crowd,
-- and never close enough to splash ourselves.
function Bot.throwChoice(game)
  if not Bot.THROW then return nil end
  local inv = game.player.inventory
  local knife, flask
  for i, it in ipairs(inv) do
    if it.def.effect == "throw" then
      if it.def.burns then flask = flask or i else knife = knife or i end
    end
  end
  if not knife and not flask then return nil end
  if flask then
    local best, bestScore
    for _, e in ipairs(game:throwTargets(flask)) do
      local m = e.hits
      if not game.Throwing.heroInSplash(game, m.x, m.y) then
        local crowd = 0
        for _, o in ipairs(game.monsters) do
          if o ~= m and math.abs(o.x - m.x) <= 1 and math.abs(o.y - m.y) <= 1 then crowd = crowd + 1 end
        end
        local score = crowd + ((m.boss or isTough(game, m) or (m.def.splits and m.hp >= 6)) and 2 or 0)
        if score >= 2 and (not bestScore or score > bestScore) then best, bestScore = m, score end
      end
    end
    if best then return { type = "throw", index = flask, x = best.x, y = best.y } end
  end
  if knife then
    local list = game:throwTargets(knife)
    local p = game.player
    for _, e in ipairs(list) do
      local h = e.hits
      if math.max(math.abs(h.x - p.x), math.abs(h.y - p.y)) >= 2 then
        return { type = "throw", index = knife, x = h.x, y = h.y }
      end
    end
  end
  return nil
end

-- A crackling eel (def.shocks) in view with us in its reach: kill it in time if we can, otherwise get
-- out of there; and if we're already clear, don't wander back in. Returns an action or nil.
function Bot.dodgeShock(game)
  local p, map = game.player, game.map
  local me, near, foe = map:idx(p.x, p.y), nil, nil
  for _, m in ipairs(game:visibleMonsters()) do
    if m.charge and m.zone then
      if m.zone[me] then near = m else foe = m end
    end
  end
  -- (out of the Washerwoman's sight, we haven't forgotten what she was about to do)
  local b = game.boss
  if not near and not foe and b and b.def.keen and b.charge and b.zone and b.hp > 0 then
    if b.zone[me] then near = b else foe = b end
  end
  if near then
    local adj = math.abs(near.x - p.x) + math.abs(near.y - p.y) == 1
    if adj and turnsToKill(game, near) <= near.charge then
      return { type = "move", dx = near.x - p.x, dy = near.y - p.y }
    end
    local occ = game:occupancy()
    local step, len = Bot.bfs(game, function(x, y)
      local i = map:idx(x, y)
      return not near.zone[i] and not occ[i]
    end, false, occ)
    -- (a keening gives time to spare when there's cover close by: get a blow in first)
    if step and adj and near.def.keen and len < near.charge then
      return { type = "move", dx = near.x - p.x, dy = near.y - p.y }
    end
    if step and len <= near.charge then return stepTo(step) end
    return nil
  end
  if foe and #adjacentMonsters(game) == 0 then return { type = "wait" } end
  return nil
end

-- Bot.MIND_HOOKS = false: the clever bot takes no notice of boathooks (for measuring).
Bot.MIND_HOOKS = true
Bot.SIDESTEPS = 2        -- in a row, before it gets on with things

-- Standing in line with something about to cast a hook (def.hooks), and nothing beside us yet: a step
-- to a tile out of every such line, and not next to anything. Returns an action or nil.
function Bot.dodgeHook(game, M)
  if not Bot.MIND_HOOKS then return nil end
  local p, map = game.player, game.map
  local list
  for _, m in ipairs(game:visibleMonsters()) do
    if m.def.hooks and m.awake and (m.hookWait or 0) <= 1 then
      list = list or {}
      list[#list + 1] = m
    end
  end
  local function inLine(x, y)
    for _, m in ipairs(list) do if game:canHook(m, x, y) then return true end end
    return false
  end
  if not list or not inLine() then
    M.sidesteps = 0
    return nil
  end
  if (M.sidesteps or 0) >= Bot.SIDESTEPS then return nil end
  for k = 1, 4 do
    local x, y = p.x + DIRS[k][1], p.y + DIRS[k][2]
    if map:isWalkable(x, y) and not map:isBlocked(x, y) and not game:monsterAt(x, y) and not inLine(x, y) then
      local clear = true
      for _, m in ipairs(game.monsters) do
        if not m.def.hooks and not m.statue and map:isVisible(m.x, m.y) and math.abs(m.x - x) + math.abs(m.y - y) == 1 then clear = false end
      end
      for _, t in ipairs(game.traps or {}) do
        if t.found and t.x == x and t.y == y then clear = false end
      end
      if clear then
        M.sidesteps = (M.sidesteps or 0) + 1
        return stepTo(DIRS[k])
      end
    end
  end
  return nil
end

-- Bot.TABLES = false: the clever bot takes no notice of the Landlord's furniture (for measuring).
Bot.TABLES = true
Bot.TABLE_REACH = 3

-- With a charge due and a table handy (src/core/taproom.lua), get it between us and him: a step toward
-- the nearest spot in line behind one, or a wait if we're in it. Returns an action or nil.
function Bot.behindTable(game)
  local b, p, map = game.boss, game.player, game.map
  if not Bot.TABLES or not game.furniture or not b or b.hp <= 0 or b.dazed or not b.awake
      or not map:isVisible(b.x, b.y) then return nil end
  for _, m in ipairs(adjacentMonsters(game)) do if m ~= b then return nil end end
  if p.hp <= monsterBurst(game, b) * 1.5 then return nil end
  local function safe(x, y)
    local dx, dy = x - b.x, y - b.y
    if dx ~= 0 and dy ~= 0 then return false end
    local d = math.abs(dx) + math.abs(dy)
    if d < 2 or d > 3 then return false end
    local sx, sy = dx / d, dy / d
    for k = 1, d - 1 do
      if game:monsterAt(b.x + sx * k, b.y + sy * k) then return false end
      if game:furnitureAt(b.x + sx * k, b.y + sy * k) then return true end
    end
    return false
  end
  local due = b.cooldown or 0             -- his actions until he can charge
  if safe(p.x, p.y) then return due <= 1 and { type = "wait" } or nil end
  local step, len = Bot.bfs(game, safe, false, game:occupancy())
  if step and len <= Bot.TABLE_REACH and due <= len then return stepTo(step) end
  return nil
end

-- Share of Max HP the clever bot keeps back when it feeds the Thirsty Stone (above 1: never does).
Bot.ALTAR_KEEP = 0.4

-- A woken Vault Warden is half as fast as we are: when fighting it would cost more than this share of
-- the HP we have, the clever bot takes its prize and walks away instead of standing there. Nil: always fight.
Bot.SHUN_WARDEN = 0.5

-- The warden the bot is walking away from this turn, if any: awake, slow, dear, and the only thing beside us.
function Bot.shunnedWarden(game, adj, hp)
  if not Bot.SHUN_WARDEN then return nil end
  for _, m in ipairs(game.monsters) do
    if m.def.warden and not m.statue and m.speed < 100 and game.map:isVisible(m.x, m.y)
        and (#adj == 0 or (#adj == 1 and adj[1] == m))
        and fightCost(game, { m }) >= hp * Bot.SHUN_WARDEN then
      return m
    end
  end
  return nil
end

function Bot.decideClever(game)
  local p, map = game.player, game.map
  local inv = p.inventory
  local M = mem(game)
  local onStairs = map:get(p.x, p.y) == T.STAIRS
  local tonic = findItem(inv, isEffect("heal"))
  local coupon = findItem(inv, isEffect("teleport"))
  local courage = findItem(inv, isEffect("buff_dmg"))
  local deficit = p.maxHp - p.hp
  -- poison and flames still to come count as damage already taken
  local dot = Status.pending(p)
  local hp = p.hp - dot
  local known = stairsKnown(game)
  -- on a boss floor the hatch stays shut until the boss is down: no escaping down the stairs
  local exitOpen = not game.stairsSealed

  -- a thief running off with our things is no threat: only worth a throw (it outruns us)
  local visible, runaway = {}, nil
  for _, m in ipairs(game:visibleMonsters()) do
    if m.loot then runaway = m else visible[#visible + 1] = m end
  end
  local adj = adjacentMonsters(game)
  -- (left out of both lists, so the bot goes on about its business with its back to it)
  local shunned = Bot.shunnedWarden(game, adj, hp)
  if shunned then
    for i = #visible, 1, -1 do
      if visible[i] == shunned then table.remove(visible, i) end
    end
    if adj[1] == shunned then adj = {} end
  end

  -- the way out, and whether it's time to take it
  local stairsStep, stairsLen
  if known then
    if onStairs then stairsLen = 0
    else stairsStep, stairsLen = Bot.bfs(game, function(x, y) return map:get(x, y) == T.STAIRS end, false, {}) end
  end
  local budget = game.overtime and 0 or game.floorTimer - (stairsLen or 40) - 25
  local wantLeave = game.overtime or budget <= 0
  local fleeing = (M.fleeUntil or -1) >= game.turn

  -- the poison alone could finish us: drink (it cures as well as heals)
  if tonic and Status.has(p, "poison") and hp <= 2 then return { type = "use", index = tonic } end

  local dodge = Bot.dodgeShock(game)
  if dodge then return dodge end
  local cover = Bot.behindTable(game)
  if cover then return cover end

  ---------------------------------------------------------------- in a fight
  if #adj > 0 then
    M.waited = 0
    local cost = fightCost(game, visible)
    local burst, dptAdj = 0, 0
    for _, m in ipairs(adj) do
      burst = burst + monsterBurst(game, m)
      dptAdj = dptAdj + monsterDpt(game, m)
    end
    -- what a tonic is really worth with these monsters chewing on us while we drink
    local tonicNet = math.max(0, math.min(12, deficit) - dptAdj)
    local reserve = tonicNet * countOf(inv, "heal") * 0.8
    local winnable = cost < hp + reserve

    -- next to the exit and the fight isn't worth it: leave it on this floor
    if onStairs and exitOpen and (wantLeave or not winnable or cost >= p.hp * 0.6 or p.hp <= burst) then
      return { type = "interact" }
    end

    -- losing: bail out with a coupon (not twice in a row; give the first one a chance)
    if not winnable and coupon and game.turn - (M.lastCoupon or -99) > 8 then
      M.lastCoupon, M.fleeUntil = game.turn, game.turn + 25
      return { type = "use", index = coupon }
    end

    -- could die in the next turn or two: drink if it actually outpaces the damage
    if tonic and hp <= burst * 1.5 and tonicNet >= 3 then return { type = "use", index = tonic } end
    if tonic and cost >= hp and deficit >= 12 and tonicNet >= 4 then return { type = "use", index = tonic } end

    -- big fight ahead: pop Fizzy Courage
    if courage and not p.buffs.courage then
      local tough = false
      for _, m in ipairs(adj) do if isTough(game, m) then tough = true end end
      if tough or cost >= p.hp * 0.5 then return { type = "use", index = courage } end
    end

    -- surrounded in the open by monsters that are no faster than us: back into a corridor
    -- (pointless against a shooter: it keeps firing while we back off, so stand and fight)
    local shooters = false
    for _, m in ipairs(visible) do if m.def.ranged then shooters = true end end
    if #adj >= 2 and Bot.openness(map, p.x, p.y) > 2 and not shooters then
      local slow = true
      for _, m in ipairs(adj) do if m.speed > 100 then slow = false end end
      if slow then
        local step = chokepointStep(game, visible)
        if step then return stepTo(step) end
      end
    end

    -- hit whatever dies fastest per point of damage it deals
    local target, best = nil, -1
    for _, m in ipairs(adj) do
      local score = monsterDpt(game, m) / turnsToKill(game, m)
      if score > best then target, best = m, score end
    end
    return { type = "move", dx = target.x - p.x, dy = target.y - p.y }
  end

  ---------------------------------------------------------------- monsters in view
  if #visible > 0 then
    local cost = fightCost(game, visible)
    -- top up before they arrive if the fight would hurt
    if tonic and deficit >= 12 and cost >= p.hp * 0.7 then return { type = "use", index = tonic } end
    if onStairs and exitOpen and (wantLeave or cost >= p.hp * 0.8) then return { type = "interact" } end
    -- hopeless and no healing left: get out
    if cost >= p.hp * 1.3 and not tonic and coupon and game.turn - (M.lastCoupon or -99) > 8 then
      M.lastCoupon, M.fleeUntil = game.turn, game.turn + 25
      return { type = "use", index = coupon }
    end
    -- time's up or we're running: make for the exit and only fight what blocks the way
    if (wantLeave or fleeing) and exitOpen and stairsStep then return stepTo(stairsStep) end

    local aside = Bot.dodgeHook(game, M)
    if aside then return aside end

    local pd = map:distances(p.x, p.y, 10)
    local nearest, nd = nil, 99
    for _, m in ipairs(visible) do
      local d = pd[map:idx(m.x, m.y)]
      if d and d < nd then nearest, nd = m, d end
    end

    -- someone is taking pot shots: go and get them rather than waiting to be picked off
    local shooter = shooterInRange(game, visible)
    if shooter and tonic and deficit >= 10 then
      -- could the shooters in range finish us before we reach them? top up first
      local incoming = 0
      for _, m in ipairs(visible) do
        local r = m.def.ranged
        local d = math.abs(m.x - p.x) + math.abs(m.y - p.y)
        if r and m.rangedDmg and d <= r.range then incoming = incoming + m.rangedDmg[2] end
      end
      if p.hp <= incoming * 1.5 + 2 then return { type = "use", index = tonic } end
    end
    if shooter then nearest, nd = shooter, pd[map:idx(shooter.x, shooter.y)] or nd end

    -- something to throw and something to throw it at: soften it up on the way in
    local throw = Bot.throwChoice(game)
    if throw then return throw end

    if nearest then
      -- buff up just before a tough one arrives
      if courage and nd <= 2 and not p.buffs.courage and isTough(game, nearest) then
        return { type = "use", index = courage }
      end
      -- several coming and we're in the open: find a corridor to receive them in
      local coming = 0
      for _, m in ipairs(visible) do
        local d = pd[map:idx(m.x, m.y)]
        if d and d <= 6 then coming = coming + 1 end
      end
      if coming >= 2 and not shooter and Bot.openness(map, p.x, p.y) > 2 then
        local step = chokepointStep(game, visible)
        if step then return stepTo(step) end
      end
      -- let it come to us so we get the first swing (don't stand around forever)
      if nd <= 3 and M.waited < 4 and not shooter and not nearest.dicing then
        M.waited = M.waited + 1
        return { type = "wait" }
      end
      M.waited = 0
      local occ = game:occupancy()
      local step = Bot.bfs(game, function(x, y) return x == nearest.x and y == nearest.y end, false, occ)
      if step then return stepTo(step) end
    end
  end
  M.waited = 0

  -- a thief legging it with our things: a knife in the back might bring them home
  if runaway then
    local throw = Bot.throwChoice(game)
    if throw then return throw end
  end

  ---------------------------------------------------------------- quiet moment
  local i = findItem(inv, isEffect("box"))
  if i then return { type = "use", index = i } end
  i = Bot.equipUpgrade(game)
  if i then return { type = "use", index = i } end
  if not known then
    i = findItem(inv, isEffect("reveal"))
    if i then return { type = "use", index = i } end
  end

  -- rest while it's quiet and the clock allows; resting on the stairs is safest
  local restTarget = onStairs and 0.9 or 0.7
  if #visible == 0 and not shunned and p.hp < p.maxHp * restTarget and budget > (p.maxHp * restTarget - p.hp) * 6 then
    return { type = "wait" }
  end
  if hp < p.maxHp * 0.5 and tonic and deficit >= 12 then return { type = "use", index = tonic } end

  -- out of time: a trapdoor we've found is a way down too, if it's nearer than the stairs
  if wantLeave then
    local hatch
    for _, t in ipairs(game.traps or {}) do
      if t.found and t.id == "trapdoor" then hatch = t end
    end
    if hatch then
      if hatch.x == p.x and hatch.y == p.y then return { type = "interact" } end
      local step, len = Bot.bfs(game, function(x, y) return x == hatch.x and y == hatch.y end, false, {})
      if step and (not stairsLen or not exitOpen or len < stairsLen) then return stepTo(step) end
    end
  end
  if wantLeave and known then
    if onStairs and exitOpen then return { type = "interact" } end
    if stairsStep then return stepTo(stairsStep) end
  end

  -- the merchant: pay her a visit if there's something worth having that we can afford
  local mc = game.merchant
  if mc and mc.seen and not M.shopped and not wantLeave and Bot.shopWish(game) then
    if math.abs(p.x - mc.x) + math.abs(p.y - mc.y) == 1 then
      M.shopped = true
      return { type = "move", dx = mc.x - p.x, dy = mc.y - p.y }
    end
    local step = Bot.bfs(game, function(x, y) return math.abs(x - mc.x) + math.abs(y - mc.y) == 1 end,
      false, game:occupancy())
    if step then return stepTo(step) end
    M.shopped = true      -- can't reach her: forget it
  end

  -- a vault we have the key for: go and open it
  local v = game.vault
  if v and v.locked and v.hasKey and map:isSeen(v.x, v.y) and not wantLeave then
    if p.x == v.ox and p.y == v.oy then return { type = "move", dx = v.x - p.x, dy = v.y - p.y } end
    local step = Bot.bfs(game, function(x, y) return x == v.ox and y == v.oy end, false, game:occupancy())
    if step then return stepTo(step) end
  end

  -- the Thirsty Stone: worth feeding while the torch leaves time to heal up again afterwards
  local al = game.altar
  if al and al.seen and not M.altarLost and not wantLeave and #visible == 0 then
    local price = game:altarPrice()
    local need = price and price + math.floor(p.maxHp * Bot.ALTAR_KEEP)
    if need and need <= p.maxHp and budget > (math.max(0, need - p.hp) + price) * 6 + 100 then
      if math.abs(p.x - al.x) + math.abs(p.y - al.y) == 1 then
        if hp < need then return { type = "wait" } end
        return { type = "move", dx = al.x - p.x, dy = al.y - p.y }
      end
      local step = Bot.bfs(game, function(x, y) return math.abs(x - al.x) + math.abs(y - al.y) == 1 end,
        false, game:occupancy())
      if step then return stepTo(step) end
      M.altarLost = true
    end
  end

  -- loot we can see or remember
  local occ = game:occupancy()
  -- (of a vault's one-of-three, only the best will do: mind not to tread on the others)
  local pick = Bot.bestPick(game)
  if pick then
    for _, it in ipairs(game.items) do
      if it.pick and it ~= pick then occ[map:idx(it.x, it.y)] = true end
    end
  end
  local step = Bot.bfs(game, function(x, y)
    for _, it in ipairs(game.items) do
      if it.x == x and it.y == y and it.seen and (not it.pick or it == pick) then return true end
    end
    return false
  end, false, occ)
  if step then return stepTo(step) end

  -- explore
  step = Bot.bfs(game, function(x, y) return Bot.isFrontier(map, x, y) end, false, occ)
  if step then
    -- about to open an armoury: get your breath back first, there are guards behind that door
    local a = game.armoury
    local nx, ny = p.x + step[1], p.y + step[2]
    if a and not a.entered and a.doors[map:idx(nx, ny)] and #visible == 0 and p.hp < p.maxHp
        and budget > (p.maxHp - p.hp) * 6 then
      return { type = "wait" }
    end
    return stepTo(step)
  end

  -- floor done (on a boss floor that means going to meet the boss by the stairs)
  if known then
    if onStairs and exitOpen then return { type = "interact" } end
    if stairsStep then return stepTo(stairsStep) end
  end
  -- something is blocking the only way on: push through it
  step = Bot.bfs(game, function(x, y) return Bot.isFrontier(map, x, y) end, false, {})
  if step then return stepTo(step) end
  return { type = "wait" }
end

---------------------------------------------------------------------------

-- Spore drifts (src/core/drift.lua): the clever bot steps out of one if nothing is beside it, and stops short
-- of walking into one for a while (it'll move on; if it doesn't, a little poison is better than standing about).
Bot.MIND_DRIFTS = true
Bot.DRIFT_WAIT = 12

function Bot.mindDrift(game, action)
  local p, map, M = game.player, game.map, mem(game)
  if not Bot.MIND_DRIFTS or game:perk("noPoison") == true or #adjacentMonsters(game) > 0 then return action end
  local function inOne(x, y) return game.Drift.at(game.drifts, map, x, y) ~= nil end
  if inOne(p.x, p.y) then
    if action.type ~= "move" and action.type ~= "wait" then return action end
    local step, len = Bot.bfs(game, function(x, y) return not inOne(x, y) end, false, game:occupancy())
    return step and len <= 4 and stepTo(step) or action
  end
  if action.type == "move" and inOne(p.x + action.dx, p.y + action.dy) and (M.driftWait or 0) < Bot.DRIFT_WAIT then
    M.driftWait = (M.driftWait or 0) + 1
    return { type = "wait" }
  end
  if action.type == "move" then M.driftWait = 0 end
  return action
end

function Bot.decide(game, kind)
  if (kind or Bot.DEFAULT) == "dumb" then return Bot.decideDumb(game) end
  local action = Bot.decideClever(game)
  if game.drifts then action = Bot.mindDrift(game, action) end
  return action
end

-- Shrine blessings, best first, for the clever bot (measured one by one, v0.44: see BACKLOG.md).
Bot.BLESSING_ORDER = { "heron", "bramble", "ember", "miser", "hound", "bell", "hungry", "anvil", "magpie", "moth", "pilgrim" }
Bot.WALK_PAST = {}       -- blessings the clever bot refuses (sim experiments: --only)

-- Which shrine offer to take: the dumb bot grabs the first, the clever one its favourite.
function Bot.chooseBlessing(game, kind)
  local offer = game.shrine.offer
  if (kind or Bot.DEFAULT) == "dumb" then return { type = "bless", index = 1 } end
  for _, want in ipairs(Bot.BLESSING_ORDER) do
    for i, id in ipairs(offer) do
      if id == want and not Bot.WALK_PAST[id] then return { type = "bless", index = i } end
    end
  end
  return { type = "bless", index = 0 }
end

-- At the merchant's stall (clever bot): the stock index most worth buying now, or nil.
-- Gear that beats what's worn (biggest gain first), then a Healing Potion, then anything else.
function Bot.bestBuy(game)
  local shop = game.merchant
  if not shop then return nil end
  local base = Bot.sheetValue(game:statSheet(sheetNow))
  local best, bestScore = nil, 0
  for i, e in ipairs(shop.stock) do
    if not e.sold and e.price <= game.viewers then
      local d, score = e.item.def, 0
      if d.slot then
        local gain = Bot.sheetValue(game:previewEquip(e.item, sheetTry)) - base
        if gain > 0.01 then score = 100 + gain end
      elseif d.effect == "heal" then score = 50
      elseif d.effect == "teleport" or d.effect == "buff_dmg" then score = 20
      elseif d.effect == "reveal" then score = 10 end
      if score > bestScore then best, bestScore = i, score end
    end
  end
  return best
end

-- Is there anything at the merchant's stall worth walking over for?
function Bot.shopWish(game)
  return Bot.bestBuy(game) ~= nil
end

-- What to do at the stall: the clever bot buys the best thing it can, one at a time, then leaves;
-- the dumb bot never stops to shop.
function Bot.chooseShop(game, kind)
  if (kind or Bot.DEFAULT) ~= "dumb" then
    local i = Bot.bestBuy(game)
    if i then return { type = "buy", index = i } end
  end
  return { type = "leave" }
end

-- Level-up perks, best first, for the clever bot; the dumb bot takes whatever is on the left.
Bot.PERK_ORDER = { "heavy_hands", "calluses", "light_feet", "second_wind", "thick_skin", "iron_gut", "hard_head",
  "keen_eye", "steady_hand", "strong_stomach", "knife_hand", "long_wick" }

function Bot.choosePerk(game, kind)
  local offer = game.perkOffer.offer
  if (kind or Bot.DEFAULT) == "dumb" then return { type = "perk", index = 1 } end
  for _, want in ipairs(Bot.PERK_ORDER) do
    for i, id in ipairs(offer) do
      if id == want then return { type = "perk", index = i } end
    end
  end
  return { type = "perk", index = 1 }
end

-- Plays one turn. Falls back to waiting if the chosen action didn't use a turn.
function Bot.step(game, kind)
  if game.victoryOpen then      -- a bot never knows when to stop
    game:playerAction({ type = "delve" })
    return { type = "delve" }
  end
  if game.perkOffer then
    local action = Bot.choosePerk(game, kind)
    game:playerAction(action)
    return action
  end
  if game.shrine then
    local action = Bot.chooseBlessing(game, kind)
    game:playerAction(action)
    return action
  end
  if game.shop then
    local action = Bot.chooseShop(game, kind)
    if not game:playerAction(action) then game:playerAction({ type = "leave" }) end
    return action
  end
  if game.altarOpen then
    -- (walking up to it was the decision: one drink, then think again)
    local fed = not game.altar.last and game:playerAction({ type = "offer" })
    if game.altarOpen then game:playerAction({ type = "leave" }) end
    return { type = fed and "offer" or "leave" }
  end
  local action = Bot.decide(game, kind)
  if not game:playerAction(action) and not game.altarOpen then
    game:playerAction({ type = "wait" })
  end
  return action
end

return Bot
