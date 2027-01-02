-- Core game state and turn logic. Pure Lua: no LOVE calls, so it runs in tests and the simulator.

local RNG = require("src.core.rng")
local Map = require("src.core.map")
local MapGen = require("src.core.mapgen")
local FOV = require("src.core.fov")
local Entities = require("src.core.entities")
local Items = require("src.core.items")
local Host = require("src.core.host")
local Achievements = require("src.core.achievements")
local Merchant = require("src.core.merchant")
local Blessings = require("src.core.blessings")
local Omens = require("src.core.omens")
local Throwing = require("src.core.throwing")
local Status = require("src.core.status")
local Traps = require("src.core.traps")
local Vault = require("src.core.vault")
local Armoury = require("src.core.armoury")
local Altar = require("src.core.altar")
local Taproom = require("src.core.taproom")
local Menhirs = require("src.core.menhirs")
local Drift = require("src.core.drift")
local Perks = require("src.core.perks")
local Backgrounds = require("src.core.backgrounds")
local Themes = require("src.core.themes")
local Daily = require("src.core.daily")
local Twists = require("src.core.twists")
local Version = require("src.core.version")

local T = Map.T
local DIRS = Map.DIRS
local DIRS8 = { { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 }, { 1, 1 }, { -1, 1 }, { 1, -1 }, { -1, -1 } }

local Game = {}
Game.__index = Game

Game.VERSION = Version
Game.VIEW_RADIUS = 8
-- Floors were 60x36 with 9-13 rooms until v0.13; items, torch time and monster counts scale with
-- the area (about 1.8 times as big).
Game.MAP_W = 80
Game.MAP_H = 48
Game.ROOMS = { 13, 18 }
Game.MAX_LOG = 120
Game.FINAL_DEPTH = Entities.FINAL_DEPTH
Game.EXTRA_GEAR = 0.6    -- chance of one extra piece of gear on each floor
Game.MAX_EVENTS = 200
Game.Items = Items
Game.Status = Status
Game.Traps = Traps
Game.Perks = Perks
Game.Blessings = Blessings
Game.Drift = Drift
Game.Backgrounds = Backgrounds

-- background: a hero background id (src/core/backgrounds.lua); the Duellist if left out.
-- daily: the day ("2026-12-26") of a daily delve, whose floors are laid out the same on every try.
function Game.new(seed, background, daily)
  local self = setmetatable({}, Game)
  self.seed = math.floor(tonumber(seed) or os.time())
  self.rng = RNG.new(self.seed)
  self.flavor = RNG.new(self.seed + 7777)
  self.daily = daily
  self.twist = daily and Daily.twist(daily) or nil      -- one bent rule (src/core/twists.lua)
  self.turn = 0
  self.depth = 0
  self.viewers = 1200
  self.peakViewers = self.viewers
  self.log = {}
  self.popups = {}
  self.events = {}
  self.eventSeq = 0
  self.hostQuietUntil = 0
  self.stats = {
    kills = 0, damageDealt = 0, damageTaken = 0, itemsPicked = 0, tonicsDrunk = 0,
    boxesOpened = 0, floorKills = 0, floorStartTurn = 0, maxHit = 0, idleTurns = 0,
    bossKills = 0, floorTonics = 0,
  }
  self.achievements = Achievements.newTracker()
  self.blessings = {}     -- ids of shrine blessings taken, in order
  self.shrine = nil       -- { offer = {ids} } while a shrine waits for the hero's choice
  self.perks = {}         -- ids of level-up perks taken, in order (src/core/perks.lua)
  self.perkOffer = nil    -- { offer = {ids}, level } while a level up waits for the hero's choice
  self.perkPending = 0    -- more level ups still to choose for (several at once)
  self.omen = nil         -- { id, turns } while an omen hangs over the floor (src/core/omens.lua)
  self.omenNext = math.floor(Omens.EVERY * Twists.mod(self.twist, "omenEvery", 1))
  local bg = Backgrounds.get(background)
  self.background = bg.id
  local p = Entities.player()
  p.base = {}
  for k, v in pairs(Game.HERO_BASE) do p.base[k] = v + ((bg.stats or {})[k] or 0) end
  p.weapon = Items.create(bg.weapon or "cudgel")
  for _, e in ipairs(bg.kit or {}) do
    local it = Items.create(e[1])
    it.count = e[2]
    p.inventory[#p.inventory + 1] = it
  end
  self.player = p
  self:refreshStats()
  p.hp = p.maxHp
  self.dead = false
  self:newFloor(1)
  return self
end

---------------------------------------------------------------------------
-- save and continue
---------------------------------------------------------------------------

-- The whole run as a string (see src/core/save.lua).
function Game:serialize()
  self.savedVersion = Version
  return require("src.core.save").encode(self)
end

-- Fields added by a newer version than the save: copy the defaults from a fresh game.
-- Named fields only: list entries (monsters, log lines) belong to the saved run.
local function fillMissing(into, from, depth)
  for k, v in pairs(from) do
    if type(k) ~= "string" then
      -- skip
    elseif into[k] == nil then
      into[k] = v
    elseif depth > 0 and type(v) == "table" and type(into[k]) == "table" and getmetatable(v) == nil then
      fillMissing(into[k], v, depth - 1)
    end
  end
end

-- Returns a Game, or nil and a reason. Never throws on a bad or old save.
function Game.deserialize(str)
  local g, err = require("src.core.save").decode(str)
  if not g then return nil, err end
  if getmetatable(g) ~= Game or type(g.player) ~= "table" or getmetatable(g.map) ~= Map then
    return nil, "not a saved game"
  end
  local hadTraps = g.traps ~= nil
  fillMissing(g, Game.new(g.seed or 1), 1)
  -- a save from before traps: this floor has none (a fresh game's would be in the wrong places)
  if not hadTraps then g.traps = {} end
  -- before v0.25 a stun was a plain counter on the hero
  local p = g.player
  if type(p.stunned) == "number" then
    if p.stunned > 0 then Status.apply(p, "stun", p.stunned) end
    p.stunned = nil
  end
  return g
end

---------------------------------------------------------------------------
-- shrine blessings (src/core/blessings.lua)
---------------------------------------------------------------------------

-- Sum of a blessing modifier over everything taken (or true/false for a flag).
function Game:bless(key)
  return Blessings.total(self.blessings, key)
end

-- A monster made after the hero took a blessing gets the catches applied.
function Game:applyCatches(m)
  local hp = self:bless("monsterHp") + self:twistMod("monsterHp", 0)
  if hp ~= 0 then
    m.maxHp = math.max(1, math.floor(m.maxHp * (1 + hp) + 0.5))
    m.hp = m.maxHp
  end
  if (self:bless("awake") == true or self:twistMod("awake")) and not m.boss then m.awake = true end
end

-- On arriving at a shrine floor (by descending, not by newFloor directly).
Game.BOSS_UNDER = 12    -- its own actions a boss stays under water (Game:lurkAct) before coming up anyway
Game.CLEAN_STREAK = 5   -- kills in a row without being hit before Pell remarks on it

function Game:offerShrine()
  local offer = Blessings.offer(self.rng, self.blessings)
  if #offer == 0 then return end
  self.shrine = { offer = offer }
  self.stone = self:shrineSpot()
  self:message("A wayside shrine glows in the dark. Choose a blessing, or walk on by.", "info")
  self:emit("shrine", { offer = offer })
end

-- Where the shrine itself stands: a niche in the wall above the hero, or as near as can be found.
-- { x, y } of a wall tile with floor in front of it, or nil. Looks only (render.lua): nothing is in the way.
function Game:shrineSpot()
  local p, map = self.player, self.map
  local best, bestD
  for y = p.y - 6, p.y do
    for x = p.x - 6, p.x + 6 do
      if map:get(x, y) == T.WALL and map:get(x, y + 1) == T.FLOOR and map:isVisible(x, y + 1) then
        local d = math.abs(x - p.x) + math.abs(y - p.y)
        -- (it looks best in a stretch of wall, not on the end of one)
        if map:get(x - 1, y) ~= T.WALL or map:get(x + 1, y) ~= T.WALL or map:get(x, y - 1) ~= T.WALL then d = d + 4 end
        if not best or d < bestD then best, bestD = { x = x, y = y }, d end
      end
    end
  end
  return best
end

-- index 1..3 takes that blessing; 0 (or nil) walks on by. Returns true if a choice was made.
function Game:chooseBlessing(index)
  local sh = self.shrine
  if not sh then return false end
  self.shrine = nil
  local id = index and sh.offer[index]
  if not id then
    self:message("You walk past the shrine. Somewhere, a god sulks.", "info")
    self:emit("shrine_skip")
    return true
  end
  local d = Blessings.byId[id]
  self.blessings[#self.blessings + 1] = id
  if self.stone then self.stone.god = id end      -- (that god has the shrine now)
  self:refreshStats(true)
  -- catches reach the monsters already on this floor too
  for _, m in ipairs(self.monsters) do
    if d.monsterHp then
      m.maxHp = math.max(1, math.floor(m.maxHp * (1 + d.monsterHp) + 0.5))
      m.hp = math.min(m.maxHp, math.floor(m.hp * (1 + d.monsterHp) + 0.5))
    end
    if d.awake and not m.boss then m.awake = true end
  end
  self:message(("%s blesses you: %s. %s."):format(d.god:gsub("^%l", string.upper), d.name, d.boon), "good")
  self:emit("blessed", { id = id })
  return true
end

---------------------------------------------------------------------------
-- level-up perks (src/core/perks.lua)
---------------------------------------------------------------------------

-- A number from the hero's background (0 if it has none).
function Game:bgMod(key)
  local v = Backgrounds.get(self.background)[key]
  return type(v) == "number" and v or 0
end

-- Sum of a perk modifier over everything taken (or true/false for a flag).
function Game:perk(key)
  return Perks.total(self.perks, key)
end

-- A level up: offer three perks now, or queue the choice if one is already waiting.
function Game:queuePerk()
  self.perkPending = (self.perkPending or 0) + 1
  if not self.perkOffer then self:offerPerk() end
end

function Game:offerPerk()
  if (self.perkPending or 0) <= 0 then return end
  self.perkPending = self.perkPending - 1
  local offer = Perks.offer(self.rng, self.perks)
  if #offer == 0 then return end
  self.perkOffer = { offer = offer, level = self.player.level }
  self:emit("perk_offer", { offer = offer })
end

-- index 1..3 takes that perk. Returns true if a choice was made (no turn passes).
function Game:choosePerk(index)
  local po = self.perkOffer
  local id = po and index and po.offer[index]
  if not id then return false end
  self.perkOffer = nil
  local d = Perks.byId[id]
  self.perks[#self.perks + 1] = id
  self:refreshStats(true)
  if d.noPoison then Status.clear(self.player, "poison") end
  self:message(("New knack: %s. %s."):format(d.name, d.text), "good")
  self:emit("perk", { id = id })
  if (self.perkPending or 0) > 0 then self:offerPerk() end
  return true
end

---------------------------------------------------------------------------
-- the wandering merchant (src/core/merchant.lua)
---------------------------------------------------------------------------

-- Walking into her opens her stall. No turn passes while you browse.
function Game:openShop()
  local mc = self.merchant
  if not mc then return false end
  self.shop = mc
  mc.visits = mc.visits + 1
  self:emit("shop_open", { merchant = mc })
  return false
end

-- Buys stock entry `index` with renown. Returns true if it was bought.
function Game:buy(index)
  local mc = self.shop
  local entry = mc and mc.stock[index]
  if not entry or entry.sold then return false end
  if self.viewers < entry.price then
    self:message(("%s looks you up and down. \"Come back when you're somebody.\""):format(mc.name), "bad")
    self:emit("shop_poor", { price = entry.price })
    return false
  end
  self.viewers = self.viewers - entry.price
  entry.sold = true
  self.stats.bought = (self.stats.bought or 0) + 1
  self:giveItem(entry.item, true)
  self:message(("You trade %d renown for the %s."):format(entry.price, entry.item.name), "loot")
  self:emit("buy", { item = entry.item, price = entry.price })
  return true
end

function Game:leaveShop()
  if not self.shop then return false end
  self.shop = nil
  self:emit("shop_close")
  return true
end

---------------------------------------------------------------------------
-- omens (src/core/omens.lua)
---------------------------------------------------------------------------

-- What the day's twist does to `key` (src/core/twists.lua), or `default`: always that off a daily delve.
function Game:twistMod(key, default)
  return Twists.mod(self.twist, key, default)
end

-- A modifier of the omen in force, and of the day's twist with it: added together, or multiplied for
-- the multipliers (the ones with a default of 1). `default` (0 if left out) when there's neither.
function Game:omenMod(key, default)
  default = default or 0
  local o = self.omen and Omens.byId[self.omen.id]
  local v = o and o[key]
  if v == nil then v = default end
  local tw = self.twist and self:twistMod(key)
  if tw == nil then return v end
  if default == 1 then return v * tw end
  return v + tw
end

function Game:beginOmen(id)
  local d = Omens.byId[id]
  self.omen = { id = id, turns = Omens.LENGTH }
  self.lastOmen = id
  self:message(("OMEN: %s. %s"):format(d.name, d.text), d.good and "good" or "bad")
  self.popups[#self.popups + 1] = { title = d.name, text = d.text, omen = true, colour = d.colour }
  if d.spawn then self:spawnFeast() end
  if d.sight then self:updateFOV() end
  self:emit("omen", { id = id })
end

-- quiet: leaving the floor (no message, the new floor speaks for itself)
function Game:endOmen(quiet)
  local d = self.omen and Omens.byId[self.omen.id]
  self.omen = nil
  self.omenNext = self.turn + math.floor(Omens.EVERY * self:twistMod("omenEvery", 1)) + self.rng:int(-Omens.JITTER, Omens.JITTER)
  if d and not quiet then
    self:message(("The %s passes."):format(d.name:gsub("^The ", "")), "info")
    if d.sight then self:updateFOV() end
    self:emit("omen_end", { id = d.id })
  end
end

-- Once a turn: count the omen down, or start the next when it's due.
function Game:tickOmen()
  if self.omen then
    self.omen.turns = self.omen.turns - 1
    if self.omen.turns <= 0 then self:endOmen() end
  elseif self.turn >= self.omenNext and self.depth >= Omens.FROM and not self.shrine then
    self:beginOmen(Omens.pick(self.rng, self.lastOmen))
  end
end

-- Feast of Teeth: hungry monsters come up somewhere out of sight, already hunting.
function Game:spawnFeast()
  local map, p = self.map, self.player
  local dist = map:distances(p.x, p.y, 30)
  local spots = {}
  for i, d in pairs(dist) do
    if d >= 12 and d <= 26 then
      local x, y = map:xy(i)
      if map.tiles[i] == T.FLOOR and not map:isBlocked(x, y) and not map:isVisible(x, y) and not self:monsterAt(x, y) then
        spots[#spots + 1] = { x, y }
      end
    end
  end
  table.sort(spots, function(a, b) return a[2] * 1000 + a[1] < b[2] * 1000 + b[1] end)
  self.rng:shuffle(spots)
  local n = 1 + math.floor(self.depth / 5)
  for k = 1, math.min(n, #spots) do
    local m = Entities.monster(Entities.pick(self.rng, self.depth), spots[k][1], spots[k][2], self.depth)
    self:applyCatches(m)
    m.awake = true
    m.lost = 0
    m.carrying = true
    self.monsters[#self.monsters + 1] = m
  end
end

---------------------------------------------------------------------------
-- messages and events
---------------------------------------------------------------------------

-- kind: info, good, bad, host, achievement, loot
function Game:message(text, kind)
  self.log[#self.log + 1] = { text = text, kind = kind or "info", turn = self.turn }
  if #self.log > self.MAX_LOG then table.remove(self.log, 1) end
end

local VIEWER_DELTA = {
  crit = 80, descend = 250, achievement = 600, level_up = 300,
  low_hp = 400, box_open = 100, timer_out = 200, armoury_cleared = 500, vault_open = 300,
  altar_drink = 150, victory = 5000,
}

function Game:addViewers(n)
  if n > 0 and self.blessings and #self.blessings > 0 then n = n * (1 + self:bless("renown")) end
  self.viewers = math.max(0, math.floor(self.viewers + n))
  if self.viewers > self.peakViewers then self.peakViewers = self.viewers end
end

function Game:emit(name, data)
  data = data or {}
  self.eventSeq = self.eventSeq + 1
  self.events[#self.events + 1] = { id = self.eventSeq, name = name, data = data, turn = self.turn }
  if #self.events > self.MAX_EVENTS then table.remove(self.events, 1) end

  if name == "kill" then
    self:addViewers(data.monster.xp * 35 * (1 + self.depth * 0.15))
  elseif VIEWER_DELTA[name] then
    self:addViewers(VIEWER_DELTA[name])
  end

  Achievements.onEvent(self, name, data)
  Host.onEvent(self, name, data)
end

---------------------------------------------------------------------------
-- floors
---------------------------------------------------------------------------

function Game:newFloor(depth)
  self.depth = depth
  if self.daily then self.rng = Daily.floorRng(self.seed, depth) end
  local map, rooms, start, stairs = MapGen.generate(self.rng, self.MAP_W, self.MAP_H, Game.ROOMS[1], Game.ROOMS[2])
  self.map, self.rooms, self.stairs = map, rooms, stairs
  self.monsters, self.items = {}, {}
  local p = self.player
  p.x, p.y = start.x, start.y

  local startDist = map:distances(start.x, start.y)
  local far, any = {}, {}
  for y = 1, map.h do
    for x = 1, map.w do
      local i = map:idx(x, y)
      if map.tiles[i] == T.FLOOR and startDist[i] and startDist[i] > 0 then
        any[#any + 1] = { x, y }
        if startDist[i] >= 7 then far[#far + 1] = { x, y } end
      end
    end
  end
  self.rng:shuffle(far)
  self.rng:shuffle(any)

  -- boss floors: the boss guards the stairs room and the stairs stay barred until it falls
  self.boss, self.stairsSealed = nil, false
  local bossDef, lap = Entities.bossFor(depth)
  if bossDef then
    local bx, by = self:bossSpot()
    if bx then
      self.boss = Entities.boss(bossDef, bx, by, lap, depth)
      self.monsters[1] = self.boss
      if Entities.deepBoss(bossDef, depth) then self:bodyguards(self.boss) end
      self.stairsSealed = true
    end
  end

  local tune = Entities.TUNING
  local nMon = math.min(tune.countBase + math.floor(depth * tune.countPerFloor) + self.rng:int(0, 2), tune.countCap)
  if depth > Entities.FINAL_DEPTH then nMon = math.floor(nMon * tune.deepCount + 0.5) end
  if self.boss then nMon = math.floor(nMon * (bossDef.floorCount or tune.bossFloorCount) + 0.5) end
  nMon = math.floor(nMon * self:twistMod("count", 1) + 0.5) + self:bless("monsters")
  local placed, k = 0, 0
  while placed < nMon and k < #far do
    k = k + 1
    local pos = far[k]
    if not self:monsterAt(pos[1], pos[2]) then
      local def = Entities.pick(self.rng, depth)
      self.monsters[#self.monsters + 1] = Entities.monster(def, pos[1], pos[2], depth)
      placed = placed + 1
      -- some monsters bring friends: same kind, right next to them
      if depth >= tune.packFrom and not def.solo and self.rng:chance(tune.packChance) then
        local friends = self.rng:int(1, 2)
        for _, d in ipairs(DIRS) do
          if friends == 0 or placed >= nMon then break end
          local fx, fy = pos[1] + d[1], pos[2] + d[2]
          local fi = map:idx(fx, fy)
          if map.tiles[fi] == T.FLOOR and startDist[fi] and startDist[fi] >= 7 and not self:monsterAt(fx, fy) then
            self.monsters[#self.monsters + 1] = Entities.monster(def, fx, fy, depth)
            placed = placed + 1
            friends = friends - 1
          end
        end
      end
      -- and some lurk beside others (a Gaffling with a troll to haul you to), over the count
      if not def.solo then
        for _, e in ipairs(Entities.escorts) do
          if depth >= e.minDepth and depth <= e.maxDepth and self.rng:chance(e.escort) then
            for _, d in ipairs(DIRS8) do
              local fx, fy = pos[1] + d[1], pos[2] + d[2]
              local fi = map:idx(fx, fy)
              if map.tiles[fi] == T.FLOOR and startDist[fi] and startDist[fi] >= 7 and not self:monsterAt(fx, fy) then
                self.monsters[#self.monsters + 1] = Entities.monster(e, fx, fy, depth)
                break
              end
            end
          end
        end
      end
    end
  end

  for _, m in ipairs(self.monsters) do self:applyCatches(m) end

  local nItems = 5 + self.rng:int(0, 4) + self:bless("items") + self:twistMod("items", 0)
  local k = 1
  for _ = 1, nItems do
    local pos = any[k]
    if not pos then break end
    k = k + 1
    self:placeItem(Items.random(self.rng, depth + self:bless("findDepth")), pos[1], pos[2])
  end
  -- and often one extra piece of gear, on top of the usual finds
  if self.rng:chance(Game.EXTRA_GEAR) and any[k] then
    self:placeItem(Items.random(self.rng, depth + self:bless("findDepth"), "equipment"), any[k][1], any[k][2])
    k = k + 1
  end
  if self.rng:chance(0.45) and any[k] then
    local tier = (depth >= 4 and self.rng:chance(0.35)) and "chest_silver" or "chest_bronze"
    self:placeItem(Items.create(tier), any[k][1], any[k][2])
  end

  -- the wandering merchant (her own dice: see src/core/merchant.lua)
  self.merchant, self.shop = nil, nil
  if not self.boss then
    self.merchant = Merchant.place(self.seed, depth, rooms, start, stairs, function(x, y)
      return map:get(x, y) == T.FLOOR and not self:monsterAt(x, y) and not self:hasItemAt(x, y)
    end, self:twistMod("merchant"))
    if self.merchant then map:block(self.merchant.x, self.merchant.y) end
  end

  -- throwing knives or oil flasks lying about (their own dice: see src/core/throwing.lua)
  local stack = Throwing.floorStack(self.seed, depth, any, function(x, y)
    local mc = self.merchant
    return not self:hasItemAt(x, y) and not self:monsterAt(x, y) and not (mc and mc.x == x and mc.y == y)
  end)
  if stack then self:placeItem(stack, stack.x, stack.y) end

  -- hidden traps, away from where you arrive (their own dice too: see src/core/traps.lua)
  self.traps = Traps.place(self.seed, depth, far, function(x, y)
    local mc = self.merchant
    return map:get(x, y) == T.FLOOR and not self:hasItemAt(x, y) and not self:monsterAt(x, y)
      and not (mc and mc.x == x and mc.y == y)
  end, self.boss ~= nil, self:twistMod("traps"))

  -- a locked vault, its key on some monster's belt (its own dice: see src/core/vault.lua)
  self.vault = nil
  if not self.boss then
    local contents, warden
    self.vault, contents, warden = Vault.place(self.seed, depth, map, rooms, self.monsters, function(x, y)
      return map:get(x, y) == T.FLOOR and not map:isBlocked(x, y)
    end, self:twistMod("vault"))
    for _, c in ipairs(contents or {}) do self:placeItem(c.item, c.x, c.y) end
    if warden then self.monsters[#self.monsters + 1] = warden end
  end

  -- or an armoury: a room of good steel with guards in it (its own dice: see src/core/armoury.lua)
  self.armoury = nil
  if not self.boss and not self.vault then
    local gear, guards
    self.armoury, gear, guards = Armoury.place(self.seed, depth, map, rooms, start, stairs, function(x, y)
      return not map:isBlocked(x, y) and not self:monsterAt(x, y) and not self:hasItemAt(x, y) and not self:trapAt(x, y)
    end, self:twistMod("armoury"))
    for _, c in ipairs(gear or {}) do self:placeItem(c.item, c.x, c.y) end
    if guards and self.armoury.kind == "dice" then
      -- (anything else that happened to be in there has been dealt in)
      for _, m in ipairs(self.monsters) do
        if Armoury.inside(self.armoury, m.x, m.y) then m.dicing, m.awake, m.sunk = true, true, nil end
      end
    end
    for _, m in ipairs(guards or {}) do
      self:applyCatches(m)
      self.monsters[#self.monsters + 1] = m
    end
  end

  -- or the Thirsty Stone (its own dice: see src/core/altar.lua)
  self.altar, self.altarOpen = nil, false
  if not self.boss and not self.vault and not self.armoury then
    self.altar = Altar.place(self.seed, depth, rooms, start, stairs, function(x, y)
      return map:get(x, y) == T.FLOOR and not map:isBlocked(x, y) and not self:monsterAt(x, y)
        and not self:hasItemAt(x, y) and not self:trapAt(x, y)
    end)
    if self.altar then map:block(self.altar.x, self.altar.y) end
  end

  -- the Fungal Caverns: clouds of spores adrift (their own dice: see src/core/drift.lua)
  self.drifts = Drift.place(self.seed, depth, map, rooms, start)

  -- the last boss's floor: tables and stools about his taproom (its own dice: see src/core/taproom.lua)
  self.stone = nil
  self.furniture = nil
  local tap = self:taproom()
  if tap then
    self.furniture = Taproom.place(self.seed, depth, tap, function(x, y)
      return map:get(x, y) == T.FLOOR and not map:isBlocked(x, y) and not self:monsterAt(x, y)
        and not self:hasItemAt(x, y) and not self:trapAt(x, y)
    end, function(x, y) return map:isWalkable(x, y) end)
    for _, f in ipairs(self.furniture) do map:block(f.x, f.y) end
  end

  -- the Washerwoman's floor: standing stones to get behind (their own dice: see src/core/menhirs.lua)
  self.menhirs = nil
  if self.boss and self.boss.def.menhirs then
    local p = self.player
    self.menhirs = Menhirs.place(self.seed, depth, rooms, function(x, y)
      return map:get(x, y) == T.FLOOR and not map:isBlocked(x, y) and not self:monsterAt(x, y)
        and not self:hasItemAt(x, y) and not self:trapAt(x, y) and not (x == p.x and y == p.y)
    end, function(x, y) return map:isWalkable(x, y) end)
    for _, s in ipairs(self.menhirs) do map:set(s.x, s.y, T.WALL) end
  end

  self.floorTimer = 450 + depth * 30 + (self.boss and 75 or 0) + self:perk("torch") + self:bgMod("torch")
  self.overtime = false
  self.stats.floorKills = 0
  self.stats.floorTonics = 0
  self.stats.floorStartTurn = self.turn
  self.stats.idleTurns = 0
  self:updateFOV()
  -- every five floors the stone changes (src/core/themes.lua; looks only)
  if Themes.entering(depth) then self:message("You enter " .. Themes.forDepth(depth).name .. ".", "good") end
  self:emit("floor_start", { depth = depth })
end

-- Trolls on the payroll, beside a boss who has come round again a long way down.
function Game:bodyguards(boss)
  local tune, map = Entities.BOSS_TUNING, self.map
  local left = tune.guards
  for _, d in ipairs(DIRS8) do
    if left == 0 then return end
    local x, y = boss.x + d[1], boss.y + d[2]
    if map:get(x, y) == T.FLOOR and not self:monsterAt(x, y) then
      self.monsters[#self.monsters + 1] = Entities.monster(Entities.byId[tune.guard], x, y, self.depth)
      left = left - 1
    end
  end
end

-- A floor tile in the stairs room one or two steps from the stairs, for the boss to guard.
function Game:bossSpot()
  local map, s = self.map, self.stairs
  local room
  for _, r in ipairs(self.rooms or {}) do
    if s.x >= r.x and s.x < r.x + r.w and s.y >= r.y and s.y < r.y + r.h then room = r break end
  end
  if not room then return nil end
  local near, any = {}, {}
  for y = room.y, room.y + room.h - 1 do
    for x = room.x, room.x + room.w - 1 do
      if map:get(x, y) == T.FLOOR then
        local d = math.abs(x - s.x) + math.abs(y - s.y)
        if d >= 1 and d <= 2 then near[#near + 1] = { x, y } end
        any[#any + 1] = { x, y }
      end
    end
  end
  local pool = #near > 0 and near or any
  if #pool == 0 then return nil end
  local pos = pool[self.rng:int(1, #pool)]
  return pos[1], pos[2]
end

function Game:placeItem(item, x, y)
  item.x, item.y = x, y
  self.items[#self.items + 1] = item
end

function Game:updateFOV()
  local map = self.map
  map:clearVisible()
  local radius = math.max(2, self.VIEW_RADIUS + self:omenMod("sight") + self:bgMod("sight"))
  FOV.compute(map, self.player.x, self.player.y, radius, function(x, y)
    map:markVisible(x, y)
  end)
  -- the player remembers items they have laid eyes on (shown on the map screen)
  for _, it in ipairs(self.items) do
    if map:isVisible(it.x, it.y) then it.seen = true end
  end
  local mc = self.merchant
  if mc and not mc.seen and map:isVisible(mc.x, mc.y) then
    mc.seen = true
    self:emit("merchant_seen", { merchant = mc })
  end
  -- the vault's door, and the monster with its key, the first time each comes into view
  local v = self.vault
  if v and v.locked then
    if not v.seen and map:isVisible(v.x, v.y) then
      v.seen = true
      if not v.hasKey then
        self:message("A locked iron door. Something on this floor will have the key.", "info")
      end
      self:emit("vault_seen", { x = v.x, y = v.y })
    end
    if not v.holderSeen then
      for _, m in ipairs(self.monsters) do
        if m.vaultKey and map:isVisible(m.x, m.y) then
          v.holderSeen = true
          self:message(("The %s has a big iron key round its neck."):format(m.name), "info")
          self:emit("keeper_seen", { monster = m, x = m.x, y = m.y })
        end
      end
    end
  end
  self:lookForArmoury()
  local al = self.altar
  if al and not al.seen and map:isVisible(al.x, al.y) then
    al.seen = true
    self:message("Candles, and a stone face with its mouth open. Walk into it to see what it wants.", "info")
    self:emit("altar_seen", { x = al.x, y = al.y })
  end
  -- a kind of monster that has killed you in recent runs (game.nemeses, set from outside):
  -- Pell remarks on it the first time one comes into view this run
  local nem = self.nemeses
  if nem and next(nem) then
    self.nemesisSeen = self.nemesisSeen or {}
    for _, m in ipairs(self.monsters) do
      if nem[m.name] and not self.nemesisSeen[m.name] and map:isVisible(m.x, m.y) then
        self.nemesisSeen[m.name] = true
        self:emit("nemesis_seen", { monster = m, deaths = nem[m.name] })
      end
    end
  end
  -- the boss makes an entrance the first time the player lays eyes on it
  local b = self.boss
  if b and not b.seen and b.hp > 0 and map:isVisible(b.x, b.y) then
    b.seen = true
    b.awake = true
    self:emit("boss_seen", { monster = b })
  end
end

---------------------------------------------------------------------------
-- map screen / minimap data
---------------------------------------------------------------------------

-- Cell codes returned by Game:exploredMap.
Game.CELL = { UNKNOWN = 0, WALL = 1, FLOOR = 2, STAIRS = 3, DOOR = 4, VAULT = 5 }

-- What the player knows about this floor, flattened for the renderer.
-- Returns { w, h, depth, rev, cells, lit, items, player, stairs } where
--   cells[i]  CELL code (UNKNOWN for tiles never seen), i = (y - 1) * w + x
--   lit[i]    true if the tile is in view right now
--   items     list of { x, y, sprite } for items seen and still lying on the floor
--   player    { x, y }
--   stairs    { x, y } once the stairs tile has been seen, else nil
--   vault     { x, y } of a vault's locked door once it has been seen, else nil
--   armoury   { x, y } of an armoury's middle once a door of it has been seen, until it's cleared
--   altar     { x, y } of the Thirsty Stone once seen, until it has drunk its fill
-- Pass the previous result as `out` to reuse its tables (no allocation per call).
function Game:exploredMap(out)
  local map, C = self.map, Game.CELL
  out = out or { cells = {}, lit = {}, items = {}, player = {} }
  local n = map.w * map.h
  out.w, out.h, out.depth, out.rev = map.w, map.h, self.depth, map.rev
  local cells, lit, tiles, seen, vis = out.cells, out.lit, map.tiles, map.seen, map.visible
  for i = 1, n do
    if seen[i] then
      local t = tiles[i]
      cells[i] = (t == T.WALL and C.WALL) or (t == T.STAIRS and C.STAIRS) or (t == T.DOOR and C.DOOR)
        or (t == T.LOCKED and C.VAULT) or C.FLOOR
    else
      cells[i] = C.UNKNOWN
    end
    lit[i] = vis[i] and true or false
  end
  for i = #cells, n + 1, -1 do cells[i] = nil; lit[i] = nil end

  local items, k = out.items, 0
  for _, it in ipairs(self.items) do
    if it.seen then
      k = k + 1
      local e = items[k] or {}
      e.x, e.y, e.sprite = it.x, it.y, it.sprite
      items[k] = e
    end
  end
  for i = #items, k + 1, -1 do items[i] = nil end

  out.player.x, out.player.y = self.player.x, self.player.y
  out.sealed = self.stairsSealed
  local mc = self.merchant
  if mc and mc.seen then
    out.merchant = out.merchant or {}
    out.merchant.x, out.merchant.y = mc.x, mc.y
  else
    out.merchant = nil
  end
  local v = self.vault
  if v and v.locked and map:isSeen(v.x, v.y) then
    out.vault = out.vault or {}
    out.vault.x, out.vault.y = v.x, v.y
  else
    out.vault = nil
  end
  local a = self.armoury
  if a and a.seen and not a.cleared then
    out.armoury = out.armoury or {}
    out.armoury.x, out.armoury.y = a.x + (a.w - 1) / 2, a.y + (a.h - 1) / 2
  else
    out.armoury = nil
  end
  local al = self.altar
  if al and al.seen and al.drinks < Altar.DRINKS then
    out.altar = out.altar or {}
    out.altar.x, out.altar.y = al.x, al.y
  else
    out.altar = nil
  end
  local s = self.stairs
  if s and map:isSeen(s.x, s.y) then
    out.stairs = out.stairs or {}
    out.stairs.x, out.stairs.y = s.x, s.y
  else
    out.stairs = nil
  end
  return out
end

---------------------------------------------------------------------------
-- queries
---------------------------------------------------------------------------

function Game:monsterAt(x, y)
  for _, m in ipairs(self.monsters) do
    if m.x == x and m.y == y then return m end
  end
  return nil
end

function Game:hasItemAt(x, y)
  for _, it in ipairs(self.items) do
    if it.x == x and it.y == y then return true end
  end
  return false
end

-- Monsters in view, bar the ones under water (all you can see of those is ripples) and a vault's
-- suit of armour that hasn't moved yet.
function Game:visibleMonsters()
  local list = {}
  for _, m in ipairs(self.monsters) do
    if not m.sunk and not m.statue and self.map:isVisible(m.x, m.y) then list[#list + 1] = m end
  end
  return list
end

-- idx -> true for every monster-occupied tile
function Game:occupancy()
  local occ = {}
  for _, m in ipairs(self.monsters) do occ[self.map:idx(m.x, m.y)] = true end
  return occ
end

---------------------------------------------------------------------------
-- hero stats
---------------------------------------------------------------------------

-- Equipment slots, in the order the pack lists them.
Game.SLOTS = { "weapon", "armor", "helmet", "shield", "ring", "amulet" }
Game.SLOT_LABELS = {
  weapon = "Weapon", armor = "Armour", helmet = "Helmet", shield = "Shield", ring = "Ring", amulet = "Amulet",
}

-- The hero's stat line. Attack adds to weapon damage, Defence soaks 0..N of each hit, Accuracy and
-- Evasion each move hit chance 5% a point, Crit is a percentage, Max HP is Max HP.
Game.STATS = { "attack", "defence", "accuracy", "evasion", "crit", "maxHp" }
Game.STAT_LABELS = {
  attack = "Attack", defence = "Defence", accuracy = "Accuracy", evasion = "Evasion",
  crit = "Crit", maxHp = "Max HP",
}
Game.HERO_BASE = { attack = 0, defence = 0, accuracy = 0, evasion = 0, crit = 8, maxHp = 20 }
Game.MONSTER_CRIT = 5

-- What levelling adds: +5 Max HP a level, and a perk (src/core/perks.lua). Before v0.27 it also
-- added +1 Attack every second level; Heavy Hands is that now, if you want it (LEVEL_ATTACK).
Game.LEVEL_ATTACK = false
local function levelBonus(name, level)
  if name == "attack" then return Game.LEVEL_ATTACK and math.floor((level - 1) / 2) or 0 end
  if name == "maxHp" then return 5 * (level - 1) end
  return 0
end

-- One stat for e (the player by default): base + level + every equipped item + buffs.
-- Monsters carry theirs as plain fields.
function Game:stat(name, e)
  e = e or self.player
  if e.kind ~= "player" then
    if name == "attack" then return e.bonusDmg or 0 end
    if name == "defence" then return e.armor or 0 end
    if name == "accuracy" then return (e.acc or 0) + self:omenMod("acc") end
    if name == "evasion" then return e.eva or 0 end
    if name == "crit" then return Game.MONSTER_CRIT end
    if name == "maxHp" then return e.maxHp end
    return 0
  end
  local v = (e.base or Game.HERO_BASE)[name] or 0
  v = v + levelBonus(name, e.level)
  for _, slot in ipairs(Game.SLOTS) do
    local it = e[slot]
    if it then v = v + (Items.statsOf(it)[name] or 0) end
  end
  v = v + Blessings.stat(self.blessings, name) + Perks.stat(self.perks, name)
  if name == "accuracy" then v = v + self:omenMod("acc")
  elseif name == "attack" then v = v + self:omenMod("heroDmg")
  elseif name == "crit" then v = v + self:omenMod("crit") end
  for key, b in pairs(e.buffs) do
    -- saves from before v0.10 have a courage buff without a stat name
    if (b.stat or (key == "courage" and "attack")) == name then v = v + b.amount end
  end
  return v
end

-- Re-derive the cached p.maxHp after gear, level or buffs change. With gainHp a higher maximum
-- also raises current HP by the same amount (putting on gear); HP never ends above the maximum.
function Game:refreshStats(gainHp)
  local p = self.player
  local new = self:stat("maxHp")
  if gainHp and new > p.maxHp then p.hp = p.hp + (new - p.maxHp) end
  p.maxHp = new
  if p.hp > new then p.hp = new end
end

-- Every stat plus the damage range, in out (or a new table). For the character sheet.
function Game:statSheet(out)
  out = out or {}
  for _, name in ipairs(Game.STATS) do out[name] = self:stat(name) end
  out.dmgLo, out.dmgHi = self:damageRange(self.player)
  return out
end

-- The sheet as it would be with item equipped in place of whatever is in its slot, or nil if the
-- item isn't gear. Nothing changes.
function Game:previewEquip(item, out)
  local slot = item and item.def.slot
  if not slot then return nil end
  local p = self.player
  local worn = p[slot]
  p[slot] = item
  out = self:statSheet(out)
  p[slot] = worn
  return out
end

local FISTS = { 1, 2 }

function Game:damageRange(e)
  if e.kind == "player" then
    local w = e.weapon and Items.dmgOf(e.weapon) or FISTS
    local bonus = self:stat("attack", e)
    return w[1] + bonus, w[2] + bonus
  end
  local b = (e.bonusDmg or 0) + self:omenMod("monDmg")
  local dmg = (e.ranging and e.rangedDmg) or e.dmg
  return dmg[1] + b, dmg[2] + b
end

function Game:armorOf(e) return self:stat("defence", e) end
function Game:accuracyOf(e) return self:stat("accuracy", e) end
function Game:evasionOf(e) return self:stat("evasion", e) end

-- Chance that a hits d, 35% to 97%.
function Game:hitChance(a, d)
  if d.heap or d.sunk or d.dicing then return 1 end   -- (a heap of bones doesn't dodge, nor does a hag who thinks she's hidden)
  if a.pounce then return 1 end           -- (and nobody sees a lurker coming)
  local c = 0.85 + 0.05 * (self:stat("accuracy", a) - self:stat("evasion", d))
  return math.max(0.35, math.min(0.97, c))
end

function Game:turnsLeftOnFloor()
  return self.floorTimer
end

---------------------------------------------------------------------------
-- player actions
---------------------------------------------------------------------------

-- action: {type="move", dx, dy} | {type="wait"} | {type="interact"}
--         {type="use", index} | {type="drop", index}
-- Returns true if the action used a turn.
function Game:playerAction(action)
  if self.dead then return false end
  -- the last boss is down: retire a legend, or carry on (no turn passes)
  if self.victoryOpen then
    if action.type == "retire" then return self:retire() end
    if action.type == "delve" then
      self.victoryOpen = false
      self:message("You look at the stairs. They go down. Of course they do.", "info")
      self:emit("delve_on")
      return true
    end
    return false
  end
  -- a shrine is waiting: choosing is the only thing to do (no turn passes)
  if self.shrine then
    if action.type == "bless" then return self:chooseBlessing(action.index) end
    return false
  end
  -- a level up waits for a perk to be chosen (no turn passes)
  if self.perkOffer then
    if action.type == "perk" then return self:choosePerk(action.index) end
    return false
  end
  -- at the merchant's stall: buying and leaving are all there is (no turn passes)
  if self.shop then
    if action.type == "buy" then return self:buy(action.index) end
    if action.type == "leave" then return self:leaveShop() end
    return false
  end
  -- at the Thirsty Stone: feed it (that's a turn) or step back (that isn't)
  if self.altarOpen then
    if action.type == "offer" then return self:feedAltar() end
    if action.type == "leave" then return self:leaveAltar() end
    return false
  end
  local p = self.player
  local acted = false
  local idle = false

  -- stunned: whatever you tried, the turn is lost (and no stun lands on the turn straight after)
  if Status.has(p, "stun") then
    if Status.countDown(p, "stun") then p.stunSafe = self.turn + 1 end
    self:message("You're still seeing stars. You lose a turn.", "bad")
    self.stats.idleTurns = 0
    self:endPlayerTurn()
    return true
  end

  if action.type == "move" then
    local nx, ny = p.x + action.dx, p.y + action.dy
    local m = self:monsterAt(nx, ny)
    local mc = self.merchant
    if mc and mc.x == nx and mc.y == ny then
      return self:openShop()
    elseif self.altar and self.altar.x == nx and self.altar.y == ny then
      return self:openAltar()
    elseif m then
      self:attack(p, m)
      acted = true
    elseif self.map:get(nx, ny) == T.LOCKED then
      acted = self:tryVault()
    elseif self.map:isWalkable(nx, ny) then
      p.x, p.y = nx, ny
      acted = true
      if self.map:openDoor(nx, ny) then self:emit("door_open", { x = nx, y = ny }) end
      -- (through a trapdoor: the turn ends on the floor below)
      if self:onPlayerEnter() == "fell" then return true end
    end
  elseif action.type == "wait" then
    acted = true
    idle = true
  elseif action.type == "interact" then
    if self.map:get(p.x, p.y) == T.STAIRS then
      if self.stairsSealed then
        self:message(self:sealedText(), "bad")
        return false
      end
      self:descend()
      return true
    end
    local t = self:trapAt(p.x, p.y)
    if t and t.found and t.id == "trapdoor" then
      self:message("You lower yourself through the trapdoor and let go.", "info")
      self:emit("trap", { id = "trapdoor", x = p.x, y = p.y, jumped = true })
      self:descend(true)
      return true
    end
    self:message("Nothing here but dust and broken dreams.", "info")
  elseif action.type == "use" then
    acted = self:useItem(action.index)
  elseif action.type == "drop" then
    acted = self:dropItem(action.index)
  elseif action.type == "throw" then
    acted = self:throw(action.index, action.x, action.y)
  end

  if acted then
    if idle then
      self.stats.idleTurns = self.stats.idleTurns + 1
    else
      self.stats.idleTurns = 0
    end
    self:endPlayerTurn()
  end
  return acted
end

function Game:onPlayerEnter()
  local p = self.player
  local lifted
  for i = #self.items, 1, -1 do
    local it = self.items[i]
    if it.x == p.x and it.y == p.y then
      table.remove(self.items, i)
      if it.def.effect == "key" then
        self:takeKey()
      else
        local entry = self:addToInventory(it)
        self.stats.itemsPicked = self.stats.itemsPicked + 1
        local suffix = entry.count > 1 and (" (x" .. entry.count .. ")") or ""
        self:message("You pick up the " .. it.name .. suffix .. ".", "loot")
        self:emit("pickup", { item = it })
        if it.pick or it.warded then lifted = it end
      end
    end
  end
  if lifted then self:liftVaultItem(lifted) end
  if self.map:get(p.x, p.y) == T.STAIRS then
    if self.stairsSealed then
      self:message(self:sealedText(), "bad")
    else
      self:message("Stairs down. Press A to descend.", "info")
    end
  end
  local t = self:trapAt(p.x, p.y)
  if t then
    if not t.found then return self:springTrap(t) end
    if t.id == "trapdoor" then self:message("A trapdoor. Press A to jump down it.", "info") end
  end
end

function Game:sealedText()
  local name = self.boss and ("the " .. self.boss.name) or "the boss"
  return "Iron bars block the stairs. Beat " .. name .. " first."
end

---------------------------------------------------------------------------
-- vaults (where they go and what's in them: src/core/vault.lua)
---------------------------------------------------------------------------

Game.Vault = Vault

-- The key goes on the hero's belt, not in the pack: it's no use anywhere but this floor.
function Game:takeKey()
  local v = self.vault
  if not v then return end
  v.hasKey, v.floorKey = true, false
  self:message(v.seen and "You take the vault key. You know just the door." or
    "You take the vault key. Somewhere on this floor is a door it fits.", "loot")
  self:emit("key_found", { x = self.player.x, y = self.player.y })
end

-- Walking into the vault's door: with the key it swings open (that's your turn); without, it
-- doesn't, and no turn passes. Returns true if a turn was used.
function Game:tryVault()
  local v = self.vault
  if not v or not v.locked then return false end
  if not v.hasKey then
    local text = v.floorKey and "Locked. You left the key lying on the floor somewhere."
      or "Locked, and solid iron. Something on this floor has the key."
    local last = self.log[#self.log]
    if not (last and last.text == text) then self:message(text, "bad") end
    self:emit("vault_locked", { x = v.x, y = v.y })
    return false
  end
  v.locked, v.hasKey = false, false
  self.map:unlock(v.x, v.y)
  self.stats.vaults = (self.stats.vaults or 0) + 1
  self:message("The key turns. The iron door swings open.", "good")
  if v.kind == "choice" then self:message("Three treasures on the shelves. The sign says: ONE EACH.", "info")
  elseif v.kind == "warden" then self:message("A suit of armour stands at the back. It looks empty.", "info") end
  self:emit("vault_open", { x = v.x, y = v.y })
  return true
end

-- Something lifted off a vault's shelf: in a choice vault the other two crumble, and where a suit of
-- armour stands guard it has seen you do it (Game:wardenAct).
function Game:liftVaultItem(it)
  if it.pick then
    it.pick = nil
    local gone = {}
    for i = #self.items, 1, -1 do
      local o = self.items[i]
      if o.pick then
        gone[#gone + 1] = { x = o.x, y = o.y }
        table.remove(self.items, i)
      end
    end
    if #gone > 0 then
      self:message("The others crumble to dust. One each, it seems.", "info")
      self:emit("vault_choice", { item = it, gone = gone })
    end
  end
  if it.warded then
    it.warded = nil
    if self.vault then self.vault.robbed = true end
  end
end

-- An empty suit of armour (m.statue) stands there until something is taken or something hits it.
-- Waking uses up its action.
function Game:wardenAct(m)
  if m.hp >= m.maxHp and not (self.vault and self.vault.robbed) then return end
  m.statue, m.sprite = nil, m.def.sprite
  m.awake, m.lost = true, 0
  if self.map:isVisible(m.x, m.y) then
    self:message("The suit of armour turns its head. There is nobody in it.", "bad")
    self:emit("warden_wakes", { monster = m, x = m.x, y = m.y })
  end
end

---------------------------------------------------------------------------
-- armouries (where they go, the gear and the guards: src/core/armoury.lua)
---------------------------------------------------------------------------

-- The first sight of one of its doors, and the first step inside.
function Game:lookForArmoury()
  local a = self.armoury
  if not a or a.entered then return end
  local map, p = self.map, self.player
  if a.doors[map:idx(p.x, p.y)] or Armoury.inside(a, p.x, p.y) then
    a.seen, a.entered, a.since = true, true, self.turn
    if a.kind == "captain" then
      local captain
      for _, m in ipairs(self.monsters) do
        if m.guard then
          m.awake, m.lost = true, 0
          if m.captain then captain = m end
        end
      end
      if captain then self:message(("\"On your feet!\" The guard captain has seen you. The %s, with the medal."):format(captain.name), "bad") end
    elseif a.kind == "dice" then
      self:message("The guards are playing dice. Nobody has looked up yet.", "info")
    end
    self:emit("armoury_enter", { x = p.x, y = p.y, kind = a.kind })
    return
  end
  if a.seen then return end
  for i in pairs(a.doors) do
    if map.visible[i] then
      a.seen = true
      self:message("A door with crossed swords on it: an armoury. Armouries have guards.", "info")
      self:emit("armoury_seen")
      return
    end
  end
end

-- A guard at the dice (m.dicing): sees nothing until somebody is hit, or you've stood about too long.
function Game:diceAct(m)
  local a = self.armoury
  if m.hp < m.maxHp or not a or (a.entered and self.turn - (a.since or 0) >= Armoury.DICE_TURNS) then self:upFromDice() end
end

function Game:upFromDice()
  local seen = false
  for _, o in ipairs(self.monsters) do
    if o.dicing then
      o.dicing, o.awake, o.lost = nil, true, 0
      seen = seen or self.map:isVisible(o.x, o.y)
    end
  end
  if seen then
    self:message("Somebody looks up. There are dice everywhere.", "bad")
    self:emit("dice_over", { x = self.player.x, y = self.player.y })
  end
end

-- The Landlord's taproom: the room with the stairs on the last boss's floor. It has a wooden floor and a
-- stocked back wall (looks only, see render.lua), and tables (src/core/taproom.lua). Nil anywhere else.
function Game:taproom()
  if self.depth ~= Game.FINAL_DEPTH then return nil end
  local s = self.stairs
  for _, r in ipairs(self.rooms) do
    if s.x >= r.x and s.x < r.x + r.w and s.y >= r.y and s.y < r.y + r.h then return r end
  end
end

-- The table or stool standing at x, y (not one that's been through a charge), or nil.
function Game:furnitureAt(x, y)
  for _, f in ipairs(self.furniture or {}) do
    if f.x == x and f.y == y and not f.broken then return f end
  end
end

-- A charging boss meets the furniture: it breaks, and he's left standing in it, dazed.
function Game:smashFurniture(m, f)
  f.broken = true
  self.map:unblock(f.x, f.y)
  self.map.rev = self.map.rev + 1
  m.x, m.y = f.x, f.y
  m.dazed = Taproom.DAZE
  self:message(("The %s charges straight through a %s! He's dazed."):format(m.name, f.id), "good")
  self:emit("smash", { monster = m, x = f.x, y = f.y, id = f.id })
end

-- A guard has fallen: was that the last of them?
function Game:guardDown(m)
  local a = self.armoury
  if not a or a.cleared then return end
  for _, o in ipairs(self.monsters) do
    if o.guard and o ~= m then return end
  end
  a.cleared = true
  self.stats.armouries = (self.stats.armouries or 0) + 1
  self:message("That was the last of the guards. The armoury is yours.", "good")
  self:emit("armoury_cleared", { x = m.x, y = m.y })
end

---------------------------------------------------------------------------
-- the Thirsty Stone (where it stands, prices and odds: src/core/altar.lua)
---------------------------------------------------------------------------

Game.Altar = Altar

-- Walking into it. No turn passes until you feed it.
function Game:openAltar()
  local al = self.altar
  if al.drinks >= Altar.DRINKS then
    local text = "The stone is full. It looks at you fondly, which is worse."
    local last = self.log[#self.log]
    if not (last and last.text == text) then self:message(text, "info") end
    return false
  end
  self.altarOpen = true
  al.last = nil
  self:emit("altar_open")
  return false
end

function Game:leaveAltar()
  if not self.altarOpen then return false end
  self.altarOpen = false
  return true
end

-- HP the stone wants next (nil once it's full), and whether you can spare it: it never takes your
-- last point, counting the poison or flames still to come.
function Game:altarPrice()
  local p = self.player
  local price = self.altar and Altar.price(self.altar, p.maxHp)
  return price, price ~= nil and p.hp - Status.pending(p) > price
end

-- Pays the price and rolls. Uses a turn. The panel stays up for another go unless something has
-- come to join you.
function Game:feedAltar()
  local al, p = self.altar, self.player
  local price, enough = self:altarPrice()
  if not price then return false end
  if not enough then
    self:emit("altar_poor")
    return false
  end
  p.hp = p.hp - price
  al.drinks = al.drinks + 1
  self.stats.altarDrinks = (self.stats.altarDrinks or 0) + 1
  self:message(("The stone drinks %d HP."):format(price), "bad")
  local r = Altar.drinkRng(self.seed, self.depth, al.drinks)
  local id = Altar.roll(r, p)
  local last = { id = id }
  if id == "gear" then
    last.item = Altar.gear(r, self.depth)
    last.text = ("It coughs up a %s."):format(last.item.name)
    self:giveItem(last.item, true)
  elseif id == "temper" then
    local slot = r:pick(Altar.temperable(p))
    local old = p[slot]
    p[slot] = Items.create(old.id, (old.quality or 0) + 1)
    self:refreshStats(true)
    last.item = p[slot]
    last.text = ("Your %s is now a %s."):format(old.name, p[slot].name)
  elseif id == "vigour" then
    p.base.maxHp = p.base.maxHp + Altar.MAX_HP
    self:refreshStats(true)
    last.text = ("You feel sturdier. +%d Max HP."):format(Altar.MAX_HP)
  elseif id == "nothing" then
    last.text, last.bad = "It belches. Nothing else happens.", true
  else
    self:altarCompany(r)
    last.text, last.bad = "The floor cracks. Something heard it slurping!", true
  end
  al.last = last
  self:message(last.text, last.bad and "bad" or "loot")
  self:emit("altar_drink", { id = id, price = price, item = last.item, x = al.x, y = al.y })
  self.stats.idleTurns = 0
  self:endPlayerTurn()
  if self.dead or #self:visibleMonsters() > 0 then self.altarOpen = false end
  return true
end

-- Two monsters (three from floor 9) climb out of the floor of the stone's room, awake, never
-- right beside you.
function Game:altarCompany(r)
  local al, p, map = self.altar, self.player, self.map
  local room, spots = al.room, {}
  for y = room.y, room.y + room.h - 1 do
    for x = room.x, room.x + room.w - 1 do
      if map:get(x, y) == T.FLOOR and not map:isBlocked(x, y) and not self:monsterAt(x, y)
          and math.max(math.abs(x - p.x), math.abs(y - p.y)) >= 2 then
        spots[#spots + 1] = { x, y }
      end
    end
  end
  r:shuffle(spots)
  for k = 1, math.min(self.depth >= 9 and 3 or 2, #spots) do
    local def
    for _ = 1, 20 do
      def = Entities.pick(r, self.depth)
      if not def.solo then break end
    end
    local m = Entities.monster(def, spots[k][1], spots[k][2], self.depth)
    self:applyCatches(m)
    m.awake, m.lost, m.sunk = true, 0, nil
    self.monsters[#self.monsters + 1] = m
  end
end

---------------------------------------------------------------------------
-- inventory: unlimited, identical items (same kind and quality) stack (entry.count)
---------------------------------------------------------------------------

-- Adds an item, merging it into an existing stack with the same id. Returns the stack.
function Game:addToInventory(item)
  local inv = self.player.inventory
  item.x, item.y = nil, nil
  for _, entry in ipairs(inv) do
    if entry.id == item.id and (entry.quality or 0) == (item.quality or 0) then
      entry.count = entry.count + (item.count or 1)
      return entry
    end
  end
  item.count = item.count or 1
  inv[#inv + 1] = item
  return item
end

-- Removes one item from the stack at index and returns it as a single item.
function Game:takeFromInventory(index)
  local inv = self.player.inventory
  local entry = inv[index]
  if not entry then return nil end
  if entry.count > 1 then
    entry.count = entry.count - 1
    local one = Items.create(entry.id, entry.quality)
    one.count = 1
    return one
  end
  table.remove(inv, index)
  entry.count = 1
  return entry
end

-- Total number of items carried, counting every item in every stack.
function Game:inventoryCount()
  local n = 0
  for _, entry in ipairs(self.player.inventory) do n = n + entry.count end
  return n
end

-- Put an item in the inventory (there is no size limit).
function Game:giveItem(item, quiet)
  local entry = self:addToInventory(item)
  if not quiet then
    local suffix = entry.count > 1 and (" (x" .. entry.count .. ")") or ""
    self:message("You get: " .. item.name .. suffix .. ".", "loot")
  end
end

function Game:useItem(index)
  local p = self.player
  local entry = p.inventory[index]
  if not entry then return false end
  local d = entry.def

  if d.slot then
    local slot = d.slot
    local it = self:takeFromInventory(index)
    if p[slot] then self:addToInventory(p[slot]) end
    p[slot] = it
    self:refreshStats(true)
    local verb = (slot == "weapon" and "You wield the ") or (slot == "shield" and "You take up the ")
      or (slot == "ring" and "You slip on the ") or "You put on the "
    self:message(verb .. it.name .. ".", "good")
    self:emit("equip", { item = it })
    return true
  end

  -- consumables
  if d.effect == "heal" and p.hp >= p.maxHp and not Status.has(p, "poison") then
    self:message("You're already at full health. Save it for the drama.", "info")
    return false
  end
  local it = self:takeFromInventory(index)

  if d.effect == "heal" then
    self.stats.floorTonics = self.stats.floorTonics + 1
    local before = p.hp
    p.hp = math.min(p.maxHp, p.hp + d.amount + self:perk("tonic"))
    self.stats.tonicsDrunk = self.stats.tonicsDrunk + 1
    if Status.has(p, "poison") then
      Status.clear(p, "poison")
      self:message(("You drink the %s. +%d HP, and the poison's gone."):format(it.name, p.hp - before), "good")
    else
      self:message(("You drink the %s. +%d HP."):format(it.name, p.hp - before), "good")
    end
  elseif d.effect == "buff_dmg" then
    p.buffs.courage = { stat = "attack", turns = d.turns, amount = d.amount, endText = "Your courage wears off. Back to normal amounts of terror." }
    self:message("A Draught of Courage! You feel dangerously heroic.", "good")
  elseif d.effect == "teleport" then
    self:teleportPlayer()
    self:message("The scroll crumbles to dust. You're somewhere else.", "info")
  elseif d.effect == "reveal" then
    self.map:revealAll()
    self:message("The Scroll of Mapping unrolls. Now you know where everything is.", "good")
  elseif d.effect == "box" then
    self:openBox(d.tier)
  end
  self:emit("use_item", { item = it })
  return true
end

-- Drops one item from the stack at index.
function Game:dropItem(index)
  local p = self.player
  local it = self:takeFromInventory(index)
  if not it then return false end
  self:placeItem(it, p.x, p.y)
  self:message("You drop the " .. it.name .. ".", "info")
  return true
end

---------------------------------------------------------------------------
-- throwing (lines of flight and targets: src/core/throwing.lua)
---------------------------------------------------------------------------

Game.Throwing = Throwing

-- What the throwable at pack index can be thrown at (see Throwing.targets), or nil if it isn't
-- one.
function Game:throwTargets(index)
  local entry = self.player.inventory[index]
  if not Throwing.isThrowable(entry) then return nil end
  return Throwing.targets(self, entry.def)
end

-- Chance a thrown item hits monster m (an oil flask always bursts on it).
function Game:throwHitChance(def, m)
  if def.burns then return 1 end
  local c = self:hitChance(self.player, m) + 0.05 * (def.accuracy or 0)
  return math.max(0.35, math.min(0.97, c))
end

-- Damage range of a thrown item: a knife adds the hero's Attack, a flask burns the same for all.
function Game:throwDamage(def)
  if def.burns then return def.dmg[1], def.dmg[2] end
  local bonus = self:stat("attack") + self:perk("knife")
  return def.dmg[1] + bonus, def.dmg[2] + bonus
end

-- Burning oil on whoever stands at (x, y): no armour helps. Returns true if it killed them.
function Game:burn(e, dmg, splash)
  local p = self.player
  e.hp = e.hp - dmg
  if e == p then
    self.stats.damageTaken = self.stats.damageTaken + dmg
    self.stats.cleanKills = 0
    self:message(("Burning oil splashes you for %d. Pell winces."):format(dmg), "bad")
    self:emit("damage", { x = e.x, y = e.y, amount = dmg, byPlayer = false, ranged = true, thrown = true })
    if e.hp <= 0 then
      self:die({ name = "Oil Flask" })
      return self.dead
    end
    return false
  end
  self.stats.damageDealt = self.stats.damageDealt + dmg
  if dmg > self.stats.maxHit then self.stats.maxHit = dmg end
  e.awake = true
  self:message(splash and ("The burning oil catches the %s for %d."):format(e.name, dmg)
    or ("The flask bursts over the %s. It burns for %d!"):format(e.name, dmg), "info")
  self:emit("damage", { x = e.x, y = e.y, amount = dmg, byPlayer = true, ranged = true, thrown = true, monster = e })
  if e.hp <= 0 then
    self:killMonster(e, "fire")
    self:emit("throw_kill", { monster = e, item = "oil_flask" })
    return true
  end
  return false
end

-- Throws one of the pack entry at index toward the monster at (tx, ty). It flies along a straight
-- line and hits the first monster on it. Returns true if a turn was used.
function Game:throw(index, tx, ty)
  local p = self.player
  local entry = p.inventory[index]
  if not Throwing.isThrowable(entry) or not tx or not ty then return false end
  local d = entry.def
  local target = self:monsterAt(tx, ty)
  if not target or not self.map:isVisible(tx, ty) or Throwing.distance(p.x, p.y, tx, ty) > d.range then
    self:message("Nothing there to throw at.", "info")
    return false
  end
  local m, flown, line = Throwing.flight(self, tx, ty)
  if not m then
    self:message("No clear line to throw along.", "info")
    return false
  end
  local it = self:takeFromInventory(index)
  local path = {}
  for k = 1, 2 * flown do path[k] = line[k] end
  self:emit("throw", { item = it, monster = m, sx = p.x, sy = p.y, x = m.x, y = m.y, path = path })

  if d.burns then
    local cx, cy = m.x, m.y
    -- the one it bursts on keeps burning for a few turns
    if not self:burn(m, self.rng:int(d.dmg[1], d.dmg[2])) and d.ignite and m.hp > 0 then
      self:inflict(m, "burning", d.ignite.turns, d.ignite.dmg, it.name)
    end
    -- the splash: everyone on the eight tiles around (the hero included, if stood too close), and
    -- everyone in the spore drift it lands in, if it lands in one
    local caught = Throwing.heroInSplash(self, cx, cy)
    local zone = self:igniteDrift(cx, cy) or {}
    -- (the one it burst on is in the middle of it as well)
    if next(zone) and m.hp > 0 then self:burn(m, self.rng:int(Drift.BLAZE[1], Drift.BLAZE[2]), true) end
    local hit = {}
    for _, o in ipairs(self.monsters) do
      if o.hp > 0 and not o.sunk and (zone[self.map:idx(o.x, o.y)] or (math.abs(o.x - cx) <= 1 and math.abs(o.y - cy) <= 1)) and not (o.x == cx and o.y == cy) then
        hit[#hit + 1] = o
      end
    end
    for _, o in ipairs(hit) do
      local by = zone[self.map:idx(o.x, o.y)] and Drift.BLAZE or d.splash
      if not self.dead and o.hp > 0 then self:burn(o, self.rng:int(by[1], by[2]), true) end
    end
    if not self.dead and caught then
      local by = zone[self.map:idx(p.x, p.y)] and Drift.BLAZE or d.splash
      self:burn(p, self.rng:int(by[1], by[2]), true)
    end
    if self.dead then return true end
  else
    m.awake = true
    if self.rng:chance(self:throwHitChance(d, m)) then
      local lo, hi = self:throwDamage(d)
      local dmg = self.rng:int(lo, hi)
      local crit = self.rng:chance(self:stat("crit") / 100)
      if crit then dmg = dmg * 2 end
      local armor = self:armorOf(m)
      if armor > 0 then dmg = dmg - self.rng:int(0, armor) end
      dmg = math.max(1, dmg)
      m.hp = m.hp - dmg
      self.stats.damageDealt = self.stats.damageDealt + dmg
      if dmg > self.stats.maxHit then self.stats.maxHit = dmg end
      self:message(("Your knife %s the %s for %d."):format(crit and "buries itself in" or "hits", m.name, dmg),
        crit and "good" or "info")
      self:emit("damage", { x = m.x, y = m.y, amount = dmg, crit = crit, byPlayer = true, ranged = true, thrown = true,
        monster = m })
      if crit then self:emit("crit", { monster = m }) end
      if m.hp <= 0 then
        self:killMonster(m, crit and "crit" or nil)
        if m.hp <= 0 then self:emit("throw_kill", { monster = m, item = it.id }) end
      else
        self:split(m)
      end
    else
      self:message("Your knife sails past the " .. m.name .. ".", "info")
      self:emit("miss", { x = m.x, y = m.y, byPlayer = true, ranged = true, thrown = true })
    end
    -- it lands where it was aimed, to be fetched back, unless it snaps
    if self.rng:chance(d.breakChance or 0) then
      self:message("The knife snaps on landing.", "info")
    else
      it.count = nil
      self:placeItem(it, m.x, m.y)
      if self.map:isVisible(m.x, m.y) then it.seen = true end
    end
  end
  self.stats.thrown = (self.stats.thrown or 0) + 1
  return true
end

function Game:teleportPlayer()
  local map, p = self.map, self.player
  for _ = 1, 500 do
    local x, y = self.rng:int(2, map.w - 1), self.rng:int(2, map.h - 1)
    if map:get(x, y) == T.FLOOR and not map:isBlocked(x, y) and not self:monsterAt(x, y)
        and not (self.vault and self.vault.locked and Vault.inside(self.vault, x, y))   -- (no way out of there)
        and math.abs(x - p.x) + math.abs(y - p.y) > 10 then
      p.x, p.y = x, y
      self:updateFOV()
      return true
    end
  end
  return false
end

function Game:openBox(tier)
  local n, bonus = 1, 0
  if tier == "silver" then n, bonus = 2, 1 elseif tier == "gold" then n, bonus = 3, 3 end
  self.stats.boxesOpened = self.stats.boxesOpened + 1
  self:message(("You open the %s Chest..."):format(Items.tierName[tier]), "loot")
  local got = {}
  for k = 1, n do
    local category = (k == 1 and tier ~= "bronze") and "equipment" or nil
    local item = Items.random(self.rng, self.depth + bonus, category)
    got[k] = item
    self:giveItem(item)
  end
  -- the items ride along so the pack screen can show them flying out (src/ui/chestreveal.lua)
  self:emit("box_open", { tier = tier, items = got })
end

-- dropped: through a trapdoor rather than down the stairs (you land somewhere else entirely)
function Game:descend(dropped)
  local data = {
    turnsOnFloor = self.turn - self.stats.floorStartTurn,
    floorKills = self.stats.floorKills,
    depth = self.depth,
    dropped = dropped,
  }
  self:message((dropped and "You drop to Floor " or "You descend to Floor ") .. (self.depth + 1) .. ".", "info")
  self:emit("descend", data)
  if self.vault and self.vault.hasKey then self:emit("vault_missed") end
  self.turn = self.turn + 1
  if self.omen then self:endOmen(true) end
  self:newFloor(self.depth + 1)
  if dropped then self:teleportPlayer() end
  if Blessings.FLOORS[self.depth] or self:twistMod("shrines") then self:offerShrine() end
end

---------------------------------------------------------------------------
-- turn processing
---------------------------------------------------------------------------

function Game:endPlayerTurn()
  local p = self.player
  self.turn = self.turn + 1
  self:updateFOV()

  for name, b in pairs(p.buffs) do
    b.turns = b.turns - 1
    if b.turns <= 0 then
      p.buffs[name] = nil
      self:refreshStats()
      self:message(b.endText or "An effect wears off.", "info")
    end
  end
  -- poison and flames bite at the end of the hero's turn
  if p.status then
    self:tickStatuses(p)
    if self.dead then return end
  end
  self:searchTraps()
  if self.drifts then self:tickDrifts() end

  self.playerDist = self.map:distances(p.x, p.y, 30)
  local list = {}
  for i, m in ipairs(self.monsters) do list[i] = m end
  local doorOpened = false
  for _, m in ipairs(list) do
    if m.hp > 0 and not self.dead and m.status then self:tickStatuses(m) end
    if m.hp > 0 and not self.dead then
      if Status.has(m, "stun") then
        -- stunned: it loses this turn (and can't be stunned again on the next)
        if Status.countDown(m, "stun") then m.stunSafe = self.turn end
      else
        m.energy = m.energy + m.speed
        while m.energy >= 100 and m.hp > 0 and not self.dead do
          m.energy = m.energy - 100
          self:monsterAct(m)
          -- monsters open doors by walking into them too
          if self.map:openDoor(m.x, m.y) then
            doorOpened = true
            if self.map:isSeen(m.x, m.y) then self:emit("door_open", { x = m.x, y = m.y, monster = m }) end
          end
        end
      end
    end
  end
  if self.dead then return end
  if doorOpened then self:updateFOV() end   -- a door swung open: what's behind it may be in view now

  local anyVisible = #self:visibleMonsters() > 0
  if not anyVisible and self.turn % 6 == 0 and p.hp < p.maxHp then
    p.hp = p.hp + 1
  end

  if self.stats.idleTurns >= 8 and not anyVisible then
    self:addViewers(-self.viewers * 0.01)
    if self.stats.idleTurns == 8 then self:emit("idle") end
    -- the crowd drifting off while you dawdle: Pell says so once, and again only after it came back
    if not self.renownLow and self.viewers < self.peakViewers * 0.5 then
      self.renownLow = true
      self:emit("renown_low")
    end
  end
  if self.renownLow and self.viewers >= self.peakViewers * 0.75 then self.renownLow = false end

  if p.hp <= p.maxHp * 0.25 and not p.lowWarned then
    p.lowWarned = true
    self:emit("low_hp")
  elseif p.hp > p.maxHp * 0.5 then
    p.lowWarned = false
  end

  self:tickTimer()
  self:tickOmen()
end

-- Once a turn: the spore drifts poison whoever is standing in them, then move on (so when one rolls over
-- you there's a turn to step out of it). Only monsters awake and in view breathe any: nothing dies of
-- it out of sight, and the cavern's own Bloatcaps don't mind it.
function Game:tickDrifts()
  local p, map, dose = self.player, self.map, Drift.POISON
  if Drift.at(self.drifts, map, p.x, p.y) and self:perk("noPoison") ~= true then
    local had = Status.has(p, "poison")
    self:inflict(p, "poison", dose.turns, dose.dmg, "Spore Drift", true)
    if not had then self:message("You're breathing spores! Get out of the cloud.", "bad") end
  end
  for _, m in ipairs(self.monsters) do
    if m.awake and not m.sunk and not m.boss and not m.def.bursts and m.hp > 0 and map:isVisible(m.x, m.y)
        and Drift.at(self.drifts, map, m.x, m.y) then
      self:inflict(m, "poison", dose.turns, dose.dmg, "Spore Drift", true)
    end
  end
  for _, d in ipairs(self.drifts) do
    Drift.advance(d, self.seed, self.depth, map, self.rooms)
    if not self.drifts.seen and map:isVisible(d.x, d.y) then
      self.drifts.seen = true
      self:message("A cloud of spores drifts through the dark. Don't stand in it.", "info")
      self:emit("drift_seen", { x = d.x, y = d.y })
    end
  end
end

-- Fire in the spores: the whole cloud goes up, and is gone. Returns the tiles it covered, or nil if there's
-- no drift at x, y.
function Game:igniteDrift(x, y)
  local d, k = Drift.at(self.drifts, self.map, x, y)
  if not d then return nil end
  table.remove(self.drifts, k)
  self:message("The spores catch. The whole cloud goes up!", "good")
  self:emit("drift_burns", { x = d.x, y = d.y, zone = d.zone })
  return d.zone
end

function Game:tickTimer()
  self.floorTimer = self.floorTimer - 1
  if self.floorTimer == 50 and not self.overtime then
    self:message("Your torch is burning low. 50 turns of light left.", "bad")
    self:emit("timer_warn")
  end
  if self.floorTimer <= 0 then
    self.overtime = true
    self.floorTimer = 60
    self:spawnWave()
    self:emit("timer_out")
  end
end

function Game:spawnWave()
  local map, p = self.map, self.player
  local dist = self.playerDist or map:distances(p.x, p.y, 30)
  local spots = {}
  for i, d in pairs(dist) do
    if d >= 6 and d <= 14 then
      local x, y = map:xy(i)
      if map.tiles[i] == T.FLOOR and not map:isBlocked(x, y) and not self:monsterAt(x, y) then spots[#spots + 1] = { x, y } end
    end
  end
  table.sort(spots, function(a, b) return a[2] * 1000 + a[1] < b[2] * 1000 + b[1] end)
  self.rng:shuffle(spots)
  local n = 2 + math.floor(self.depth / 3)
  for k = 1, math.min(n, #spots) do
    local m = Entities.monster(Entities.pick(self.rng, self.depth + 1, self.depth), spots[k][1], spots[k][2], self.depth + 1)
    self:applyCatches(m)
    m.awake = true
    if m.sunk then m.hunting = true end
    self.monsters[#self.monsters + 1] = m
  end
  self:message("Monsters crawl out of the dark!", "bad")
end

-- A monster that spots the player wakes sleeping monsters close to it (they gang up).
function Game:alertNearby(m)
  local r = Entities.TUNING.alertRadius
  if r <= 0 or self.depth < Entities.TUNING.alertFrom then return end
  if self:bless("noAlert") == true then return end
  local woke = 0
  for _, o in ipairs(self.monsters) do
    if o ~= m and not o.awake and not o.boss and not o.sunk and not o.statue and math.abs(o.x - m.x) + math.abs(o.y - m.y) <= r then
      o.awake = true
      o.lost = 0
      woke = woke + 1
    end
  end
  if woke > 0 then self:message(m.def.alert or ("The " .. m.name .. " shouts for backup!"), "bad") end
end

function Game:monsterStepRandom(m)
  local d = DIRS[self.rng:int(1, 4)]
  local nx, ny = m.x + d[1], m.y + d[2]
  local p = self.player
  if self.map:isWalkable(nx, ny) and not self:monsterAt(nx, ny) and not (nx == p.x and ny == p.y) then
    m.x, m.y = nx, ny
  end
end

function Game:monsterAct(m)
  local p, map = self.player, self.map
  if m.heap then
    -- a heap of bones only lies there, counting down to getting up again
    m.heap = m.heap - 1
    if m.heap <= 0 then self:rise(m) end
    return
  end
  if m.statue then return self:wardenAct(m) end
  if m.dicing then return self:diceAct(m) end
  if m.loot then return self:thiefFlee(m) end
  if m.sunk then return self:lurkAct(m) end
  if map:isVisible(m.x, m.y) then
    if not m.awake then self:alertNearby(m) end
    m.awake = true
    m.lost = 0
  elseif m.awake and not m.boss then
    -- (bosses never lose interest once they've seen you)
    m.lost = m.lost + 1
    if m.lost > 15 then m.awake = false end
  end

  if not m.awake then
    -- bosses stay at their post; everyone else shuffles about in their sleep
    if not m.boss and self.rng:chance(0.25) then self:monsterStepRandom(m) end
    return
  end

  if m.boss and self:bossMove(m) then return end
  if m.def.ranged and self:rangedAct(m) then return end
  if m.def.hooks and self:hookAct(m) then return end
  if m.def.shocks and self:shockAct(m) then return end
  if m.def.lurks and not m.boss and self:dive(m) then return end

  if math.abs(m.x - p.x) + math.abs(m.y - p.y) == 1 then
    self:attack(m, p)
    return
  end

  if m.def.erratic and self.rng:chance(m.def.erratic) then
    self:monsterStepRandom(m)
    return
  end

  local dist = self.playerDist
  local here = dist[map:idx(m.x, m.y)]
  if not here then
    -- out of tracking range: drift toward the player
    local dx = (p.x > m.x and 1) or (p.x < m.x and -1) or 0
    local dy = (p.y > m.y and 1) or (p.y < m.y and -1) or 0
    if dx ~= 0 and map:isWalkable(m.x + dx, m.y) and not self:monsterAt(m.x + dx, m.y) then
      m.x = m.x + dx
    elseif dy ~= 0 and map:isWalkable(m.x, m.y + dy) and not self:monsterAt(m.x, m.y + dy) then
      m.y = m.y + dy
    end
    return
  end

  -- flankers path around other monsters (so a queue in a corridor sends them the long way)
  if m.def.flanks and here <= m.def.flanks and self:flankStep(m) then return end

  local best, bestD = {}, here
  for _, d in ipairs(DIRS) do
    local nx, ny = m.x + d[1], m.y + d[2]
    local nd = dist[map:idx(nx, ny)]
    if nd and nd < here and not self:monsterAt(nx, ny) and not (nx == p.x and ny == p.y) then
      if nd < bestD then
        best, bestD = { d }, nd
      elseif nd == bestD then
        best[#best + 1] = d
      end
    end
  end
  if #best > 0 then
    local d = best[self.rng:int(1, #best)]
    m.x, m.y = m.x + d[1], m.y + d[2]
  end
end

-- Shortest route to a free tile next to the player that doesn't go through any other monster;
-- takes its first step. Returns false if there's no such route within def.flanks steps.
function Game:flankStep(m)
  local map, p = self.map, self.player
  local occ = self:occupancy()
  local limit = m.def.flanks
  local start = map:idx(m.x, m.y)
  local first = { [start] = 0 }
  local dist = { [start] = 0 }
  local qx, qy, head = { m.x }, { m.y }, 1
  while head <= #qx do
    local x, y = qx[head], qy[head]
    head = head + 1
    local ci = map:idx(x, y)
    if ci ~= start and math.abs(x - p.x) + math.abs(y - p.y) == 1 then
      local fx, fy = map:xy(first[ci])
      m.x, m.y = fx, fy
      return true
    end
    if dist[ci] < limit then
      for k = 1, 4 do
        local nx, ny = x + DIRS[k][1], y + DIRS[k][2]
        local ni = map:idx(nx, ny)
        if dist[ni] == nil and map:isWalkable(nx, ny) and not occ[ni] and not (nx == p.x and ny == p.y) then
          dist[ni] = dist[ci] + 1
          first[ni] = (ci == start) and ni or first[ci]
          qx[#qx + 1], qy[#qy + 1] = nx, ny
        end
      end
    end
  end
  return false
end

---------------------------------------------------------------------------
-- splitters (def.splits): struck and not killed, half of it becomes a second one
---------------------------------------------------------------------------

Game.SPLIT_MIN = 6        -- HP it needs left to split (so each half has at least 3)

local SPLIT_SPOTS = { { 0, -1 }, { 1, 0 }, { 0, 1 }, { -1, 0 }, { 1, -1 }, { 1, 1 }, { -1, 1 }, { -1, -1 } }

-- Splits m if it can: the new half goes on a free tile next to it (straight neighbours first).
-- Returns the new monster, or nil.
function Game:split(m)
  if not m.def.splits or m.hp < Game.SPLIT_MIN then return nil end
  local map, p = self.map, self.player
  local sx, sy
  for _, d in ipairs(SPLIT_SPOTS) do
    local x, y = m.x + d[1], m.y + d[2]
    if map:get(x, y) == T.FLOOR and not map:isBlocked(x, y) and not self:monsterAt(x, y)
        and not (x == p.x and y == p.y) then
      sx, sy = x, y
      break
    end
  end
  if not sx then return nil end
  local half = math.floor(m.hp / 2)
  m.hp = m.hp - half
  m.maxHp = math.max(m.hp, math.ceil(m.maxHp / 2))
  local o = Entities.monster(m.def, sx, sy, self.depth)
  o.hp, o.maxHp = half, m.maxHp
  o.dmg = { m.dmg[1], m.dmg[2] }
  m.xp = math.max(1, math.ceil(m.xp / 2))
  o.acc, o.eva, o.armor, o.speed, o.xp = m.acc, m.eva, m.armor, m.speed, m.xp
  o.awake, o.lost = true, 0
  o.energy = 0
  self.monsters[#self.monsters + 1] = o
  self.stats.splits = (self.stats.splits or 0) + 1
  if map:isVisible(m.x, m.y) then
    self:message(("The %s splits in two!"):format(m.name), "bad")
  end
  self:emit("split", { monster = m, new = o, x = sx, y = sy })
  return o
end

---------------------------------------------------------------------------
-- thieves (def.thief): a hit grabs something from the pack, then it runs for it
---------------------------------------------------------------------------

Game.THIEF_ESCAPE = 10    -- its own actions out of your sight before it gets away for good

-- Takes one item from a random stack in the pack (worn gear is safe). Returns it, or nil.
function Game:steal(m)
  local inv = self.player.inventory
  if #inv == 0 then return nil end
  local it = self:takeFromInventory(self.rng:int(1, #inv))
  m.loot, m.unseen = it, 0
  self.stats.stolen = (self.stats.stolen or 0) + 1
  self:message(("The %s snatches your %s and legs it!"):format(m.name, it.name), "bad")
  self:emit("stolen", { monster = m, item = it, x = m.x, y = m.y })
  return it
end

-- A thief with your things runs: each action it steps to the free tile furthest from you, and if
-- it stays out of sight long enough it's gone, and so is your item. Cornered, it bites.
function Game:thiefFlee(m)
  local p, map = self.player, self.map
  if map:isVisible(m.x, m.y) then
    m.unseen = 0
  else
    m.unseen = (m.unseen or 0) + 1
    if m.unseen >= Game.THIEF_ESCAPE then
      for i, o in ipairs(self.monsters) do
        if o == m then table.remove(self.monsters, i) break end
      end
      self:message(("Somewhere, a %s cackles. Your %s is gone for good."):format(m.name, m.loot.name), "bad")
      self:emit("thief_escaped", { monster = m, item = m.loot })
      m.hp = 0                -- off the floor: no more turns for it this round
      return
    end
  end
  m.awake = true
  local dist = self.playerDist or map:distances(p.x, p.y, 30)
  local FAR = 99
  local here = dist[map:idx(m.x, m.y)] or FAR
  local best, bestD = {}, here
  for _, d in ipairs(DIRS) do
    local nx, ny = m.x + d[1], m.y + d[2]
    if map:isWalkable(nx, ny) and not self:monsterAt(nx, ny) and not (nx == p.x and ny == p.y) then
      local nd = dist[map:idx(nx, ny)] or FAR
      if nd > bestD then
        best, bestD = { d }, nd
      elseif nd == bestD and nd > here then
        best[#best + 1] = d
      end
    end
  end
  if #best > 0 then
    local d = best[self.rng:int(1, #best)]
    m.x, m.y = m.x + d[1], m.y + d[2]
  elseif math.abs(m.x - p.x) + math.abs(m.y - p.y) == 1 then
    self:attack(m, p)
  end
end

---------------------------------------------------------------------------
-- ranged monsters
---------------------------------------------------------------------------

-- In range with a clear view: fire, or hold position while reloading. Adjacent or out of
-- range: returns false and the monster melees or closes in like anyone else.
function Game:rangedAct(m)
  local r, p = m.def.ranged, self.player
  m.reload = (m.reload or 0) - 1
  local d = math.abs(p.x - m.x) + math.abs(p.y - m.y)
  if d <= 1 or d > r.range or not self.map:isVisible(m.x, m.y) then return false end
  if m.reload <= 0 then
    m.reload = r.reload
    self:emit("ranged", { monster = m, x = m.x, y = m.y })
    m.ranging = true
    self:attack(m, p)
    m.ranging = nil
  end
  return true
end

-- Whether m could hook the hero from where it stands: same row or column, 2 to range tiles off,
-- and nothing but open floor between (no wall, closed door, monster or Mother Gannet).
-- (hx, hy: as if the hero stood there instead)
function Game:canHook(m, hx, hy)
  local h, p, map = m.def.hooks, self.player, self.map
  if not h then return false end
  local dx, dy = (hx or p.x) - m.x, (hy or p.y) - m.y
  if dx ~= 0 and dy ~= 0 then return false end
  local d = math.abs(dx) + math.abs(dy)
  if d < 2 or d > h.range then return false end
  local sx, sy = (dx > 0 and 1) or (dx < 0 and -1) or 0, (dy > 0 and 1) or (dy < 0 and -1) or 0
  local mc = self.merchant
  for k = 1, d - 1 do
    local x, y = m.x + sx * k, m.y + sy * k
    if not map:isWalkable(x, y) or map:get(x, y) == T.DOOR or self:monsterAt(x, y) then return false end
    if mc and mc.x == x and mc.y == y then return false end
  end
  return true
end

-- A hooker's go (def.hooks): if the line is clear and the hook is ready, it casts. On a hit the
-- hero is hauled one tile toward it. Returns true if that used its action.
function Game:hookAct(m)
  local h, p = m.def.hooks, self.player
  m.hookWait = (m.hookWait or 0) - 1
  if m.hookWait > 0 or not self.map:isVisible(m.x, m.y) or not self:canHook(m) then return false end
  m.hookWait = h.reload
  local fx, fy = p.x, p.y
  local caught = self.rng:chance(self:hitChance(m, p))
  local tx = caught and fx + ((m.x > fx and 1) or (m.x < fx and -1) or 0) or fx
  local ty = caught and fy + ((m.y > fy and 1) or (m.y < fy and -1) or 0) or fy
  -- (the line is drawn to where you end up)
  self:emit("hook", { monster = m, x = m.x, y = m.y, hx = tx, hy = ty, caught = caught })
  if not caught then
    self:message(("The %s's hook clatters past you."):format(m.name), "info")
    return true
  end
  p.x, p.y = tx, ty
  self.stats.hooked = (self.stats.hooked or 0) + 1
  -- the hook bites as well (armour helps, as against any blow)
  local dmg = self.rng:int(m.dmg[1], m.dmg[2])
  local armor = self:armorOf(p)
  if armor > 0 then dmg = dmg - self.rng:int(0, armor) end
  dmg = math.max(1, dmg)
  p.hp = p.hp - dmg
  self.stats.damageTaken = self.stats.damageTaken + dmg
  self.stats.cleanKills = 0
  self:message(("The %s's hook bites for %d and hauls you in!"):format(m.name, dmg), "bad")
  self:emit("damage", { x = p.x, y = p.y, amount = dmg, byPlayer = false, ax = m.x, ay = m.y, ranged = true })
  self:emit("hooked", { monster = m, x = p.x, y = p.y, fx = fx, fy = fy })
  if p.hp <= 0 then
    self:die(m)
    if self.dead then return true end
  end
  -- the world from where you've landed (and the others close in on that, not where you were)
  self:updateFOV()
  self.playerDist = self.map:distances(p.x, p.y, 30)
  return true
end

---------------------------------------------------------------------------
-- the Flooded Halls: things under the water, and things that crackle
---------------------------------------------------------------------------

-- What a monster's own special blow is called in the log.
local function blowName(m)
  return (m.def.waves and "wave") or (m.def.pole and "pole") or (m.def.keen and "keening") or "lightning"
end

-- Something other than a hero's blow hurts e (the hero or a monster): the hero's armour soaks some of it
-- as it would any hit. `by` is the monster to blame. Returns true if it killed e for good.
function Game:zap(e, dmg, by)
  local p = self.player
  local armor = self:armorOf(e)
  if armor > 0 then dmg = dmg - self.rng:int(0, armor) end
  dmg = math.max(1, dmg)
  e.hp = e.hp - dmg
  if e == p then
    self.stats.damageTaken = self.stats.damageTaken + dmg
    self.stats.cleanKills = 0
    if by.def.leap then self:message(("The %s comes down on you for %d!"):format(by.name, dmg), "bad")
    else self:message(((by.def.waves or by.def.pole) and "The %s's %s slams into you for %d!" or "The %s's %s goes through you for %d!")
      :format(by.name, blowName(by), dmg), "bad") end
  elseif self.map:isVisible(e.x, e.y) then
    if by.def.leap then self:message(("The %s lands on the %s for %d."):format(by.name, e.name, dmg), "info")
    else self:message(("The %s hits the %s for %d."):format(blowName(by), e.name, dmg), "info") end
  end
  self:emit("damage", { x = e.x, y = e.y, amount = dmg, byPlayer = e ~= p, ranged = true, monster = e ~= p and e or nil })
  if e.hp > 0 then return false end
  if e == p then
    self:die(by)
    return self.dead
  end
  self:killMonster(e)
  if e.hp <= 0 and by.def.shocks then self:emit("shock_kill", { monster = e, by = by }) end
  return e.hp <= 0
end

-- A shocker's go (def.shocks). It charges where it stands: m.charge counts down its own actions and
-- m.zone holds the tiles it will catch (index -> steps away). Returns true if that used its action.
function Game:shockAct(m)
  local s, p, map = m.def.shocks, self.player, self.map
  m.shockWait = (m.shockWait or 0) - 1
  if m.charge then
    m.charge = m.charge - 1
    if m.charge <= 0 then self:discharge(m) end
    return true
  end
  if m.shockWait > 0 or not map:isVisible(m.x, m.y) then return false end
  local zone = map:distances(m.x, m.y, s.range)
  if not zone[map:idx(p.x, p.y)] then return false end
  m.charge, m.zone, m.shockWait = s.charge, zone, s.reload + s.charge
  self:message(("The %s begins to crackle. Get clear!"):format(m.name), "bad")
  self:emit("charging", { monster = m, x = m.x, y = m.y })
  return true
end

-- Everything standing in the zone is hit, bar other eels. (It pulls up anything hiding down there, too.)
function Game:discharge(m)
  local p, map, zone = self.player, self.map, m.zone or {}
  m.charge, m.zone = nil, nil
  self:emit("shock", { monster = m, x = m.x, y = m.y, zone = zone })
  local hit = {}
  if zone[map:idx(p.x, p.y)] then hit[1] = p end
  for _, o in ipairs(self.monsters) do
    if o ~= m and o.hp > 0 and not o.def.shocks and zone[map:idx(o.x, o.y)] then hit[#hit + 1] = o end
  end
  if #hit == 0 and map:isVisible(m.x, m.y) then
    self:message(("The %s's lightning hits nothing but water."):format(m.name), "good")
  end
  for _, e in ipairs(hit) do
    if self.dead then return end
    if e.hp > 0 and not self:zap(e, self.rng:int(m.shockDmg[1], m.shockDmg[2]), m) and e.sunk then self:surface(e, true) end
  end
end

-- Up it comes. struck: it was hauled up by a blow (or a shock) rather than choosing its moment.
function Game:surface(m, struck)
  m.sunk, m.hunting, m.away = nil, nil, nil
  m.awake, m.lost = true, 0
  if self.map:isVisible(m.x, m.y) then
    self:message((struck and "%s %s comes up spluttering!" or "%s %s bursts out of the water!"):format(m.boss and "The" or "A", m.name),
      struck and "good" or "bad")
    self:emit("surface", { monster = m, x = m.x, y = m.y, struck = struck })
  end
end

-- Badly hurt, a lurker goes under again, once (a boss once a phase), to come at you from somewhere
-- else. True if it did.
function Game:dive(m)
  local l = m.def.lurks
  if m.dived == (m.boss and m.phase or true) or m.hp > m.maxHp * l.dive or self.map:get(m.x, m.y) ~= T.FLOOR then return false end
  m.dived, m.sunk, m.hunting, m.away = m.boss and m.phase or true, true, true, l.away
  m.under = 0
  if m.status then m.status.burning = nil end      -- (that's one way to put it out)
  if self.map:isVisible(m.x, m.y) then
    self:message(("The %s slips under the water."):format(m.name), "bad")
    self:emit("dive", { monster = m, x = m.x, y = m.y })
  end
  return true
end

-- A lurker under the water. Until it has been hurt it only waits; after that it swims: away from you
-- while m.away lasts, then back. Next to you, up it comes, and that blow always lands.
function Game:lurkAct(m)
  local p, map = self.player, self.map
  if not m.noted and map:isVisible(m.x, m.y) then
    m.noted = true
    self.stats.ripples = (self.stats.ripples or 0) + 1
    self:message("Ripples. Something is lying under the water there.", "bad")
    self:emit("ripples", { x = m.x, y = m.y })
  end
  local away = (m.away or 0) > 0
  if away then m.away = m.away - 1
  elseif math.abs(m.x - p.x) + math.abs(m.y - p.y) == 1 then
    self:surface(m)
    m.pounce = true
    self:attack(m, p)
    m.pounce = nil
    return
  end
  if m.boss then
    -- a boss won't sulk down there: if you've gone where the water doesn't, it comes up and walks
    m.under = (m.under or 0) + 1
    if m.under > Game.BOSS_UNDER then return self:surface(m) end
  end
  if not m.hunting then return end
  local dist = self.playerDist or map:distances(p.x, p.y, 30)
  local here = dist[map:idx(m.x, m.y)]
  if not here then
    m.hunting = away or m.boss or nil       -- lost you: it settles down to wait again
    return
  end
  local bx, by, best
  for _, d in ipairs(DIRS) do
    local x, y = m.x + d[1], m.y + d[2]
    local nd = dist[map:idx(x, y)]
    -- (it keeps to the water: no doorways, no stairs)
    if nd and map:get(x, y) == T.FLOOR and map:isWalkable(x, y) and not self:monsterAt(x, y)
        and not (x == p.x and y == p.y) then
      local gain = away and nd - here or here - nd
      if gain > 0 and (not best or gain > best) then bx, by, best = x, y, gain end
    end
  end
  if bx then m.x, m.y = bx, by end
end

---------------------------------------------------------------------------
-- boss special moves
---------------------------------------------------------------------------

local NEIGHBOURS8 = { { 0, -1 }, { 1, 0 }, { 0, 1 }, { -1, 0 }, { 1, -1 }, { 1, 1 }, { -1, 1 }, { -1, -1 } }

-- Tries the boss's special move. Returns true if it used the boss's action.
function Game:bossMove(m)
  local def = m.def
  if m.dazed then
    -- picking splinters out of himself
    m.dazed = m.dazed > 1 and m.dazed - 1 or nil
    return true
  end
  if m.charge then
    m.charge = m.charge - 1
    if m.charge <= 0 then
      if m.swing then self:landSwing(m)
      elseif m.leap then self:landLeap(m)
      elseif m.def.keen then self:letKeen(m)
      else self:breakWave(m) end
    end
    return true
  end
  m.cooldown = (m.cooldown or 0) - 1
  local n, phase = Entities.phaseOf(m)
  if n and n > (m.phase or 1) then
    -- a new phase: he says so, and makes his move at once
    m.phase = n
    m.cooldown = 0
    self:message(phase.say, "bad")
    self:emit("boss_phase", { monster = m, phase = n, x = m.x, y = m.y })
  end
  if m.cooldown > 0 then return false end
  if not phase then
    local used = self:bossTry(m, def.move)
    if used then m.cooldown = def.cooldown end
    return used
  end
  for _, move in ipairs(phase.moves) do
    if self:bossTry(m, move) then
      m.cooldown = phase.cooldown
      return true
    end
  end
  return false
end

function Game:bossTry(m, move)
  if move == "summon" then return self:bossSummon(m)
  elseif move == "charge" then return self:bossCharge(m)
  elseif move == "shout" then return self:bossShout(m)
  elseif move == "dive" then return self:dive(m)
  elseif move == "wave" then return self:bossWave(m)
  elseif move == "swing" then return self:bossSwing(m)
  elseif move == "leap" then return self:bossLeap(m)
  elseif move == "keen" then return self:bossKeen(m) end
  return false
end

-- What the log says as a boss makes its move: its own words, or the usual ones.
local function moveText(m, move, usual)
  return m.def.text and m.def.text[move] or usual
end

-- Calls up to two minions onto free tiles next to the boss (while the player can see it).
function Game:bossSummon(m)
  local def, map, p = m.def, self.map, self.player
  if not map:isVisible(m.x, m.y) then return false end
  if m.summoned >= (def.summons or def.maxMinions * 2) then return false end
  local alive = 0
  for _, o in ipairs(self.monsters) do
    if o.minionOf == m then alive = alive + 1 end
  end
  local room = math.min(2, def.maxMinions - alive)
  if room <= 0 then return false end
  local made = 0
  for _, d in ipairs(NEIGHBOURS8) do
    if made >= room then break end
    local x, y = m.x + d[1], m.y + d[2]
    if map:get(x, y) == T.FLOOR and not map:isBlocked(x, y) and not self:monsterAt(x, y) and not (x == p.x and y == p.y) then
      local minion = Entities.monster(Entities.byId[def.minion], x, y, self.depth)
      self:applyCatches(minion)
      minion.awake = true
      minion.minionOf = m
      if def.minionHp then
        minion.maxHp = math.floor(minion.maxHp * def.minionHp + 0.5)
        minion.hp = minion.maxHp
      end
      minion.xp = 1                       -- no farming the warlord for XP
      self.monsters[#self.monsters + 1] = minion
      made = made + 1
    end
  end
  if made == 0 then return false end
  m.summoned = m.summoned + made
  self:message(moveText(m, "summon", ("The %s bellows. %s!"):format(m.name,
    made == 1 and "A goblin comes running" or "Two goblins come running")), "bad")
  self:emit("boss_move", { monster = m, move = "summon", x = m.x, y = m.y })
  return true
end

-- From two or three tiles away in a straight, clear line: charge up to the player and hit hard.
-- Furniture doesn't count as in the way until he's in it.
function Game:bossCharge(m)
  local p, map = self.player, self.map
  local dx, dy = p.x - m.x, p.y - m.y
  if dx ~= 0 and dy ~= 0 then return false end
  local dist = math.abs(dx) + math.abs(dy)
  if dist < 2 or dist > 3 then return false end
  if not map:isVisible(m.x, m.y) then return false end
  local sx, sy = (dx > 0 and 1) or (dx < 0 and -1) or 0, (dy > 0 and 1) or (dy < 0 and -1) or 0
  for k = 1, dist - 1 do
    local x, y = m.x + sx * k, m.y + sy * k
    if self:monsterAt(x, y) then return false end
    if not map:isWalkable(x, y) then
      local f = self:furnitureAt(x, y)
      if not f then return false end
      self:smashFurniture(m, f)
      return true
    end
  end
  m.x, m.y = p.x - sx, p.y - sy
  self:message(moveText(m, "charge", ("The %s charges across the room!"):format(m.name)), "bad")
  self:emit("boss_move", { monster = m, move = "charge", x = m.x, y = m.y })
  m.bonusDmg = 3
  self:attack(m, p)
  m.bonusDmg = nil
  return true
end

-- A note so loud it stuns the player for a turn (in view and within range).
function Game:bossShout(m)
  local p, map = self.player, self.map
  if not map:isVisible(m.x, m.y) then return false end
  if math.abs(p.x - m.x) + math.abs(p.y - m.y) > (m.def.shoutRange or 4) then return false end
  if not self:inflict(p, "stun", 1, nil, m.name, true) then return false end
  self:message(moveText(m, "shout", ("The %s wails. Your skull rings. You're stunned!"):format(m.name)), "bad")
  self:emit("boss_move", { monster = m, move = "shout", x = p.x, y = p.y })
  return true
end

-- Rears up for a wave (def.waves) if you're in reach. m.zone holds the tiles it will roll over (index ->
-- how far along), m.sweep the way it goes; it breaks when m.charge, its own actions, has run down.
function Game:bossWave(m)
  local w, p, map = m.def.waves, self.player, self.map
  if not map:isVisible(m.x, m.y) then return false end
  local dx, dy = p.x - m.x, p.y - m.y
  local sx, sy = 0, 0
  if math.abs(dx) >= math.abs(dy) then sx = dx > 0 and 1 or -1 else sy = dy > 0 and 1 or -1 end
  local zone = {}
  for lane = -1, 1 do
    for k = 1, w.length do
      -- (each lane stops at the first wall, so a doorway lets only the middle one through)
      local x, y = m.x + sx * k + sy * lane, m.y + sy * k + sx * lane
      if not map:isWalkable(x, y) then break end
      zone[map:idx(x, y)] = k
    end
  end
  if not zone[map:idx(p.x, p.y)] then return false end
  m.charge, m.zone, m.sweep = w.charge, zone, { sx, sy }
  self:message(("The %s rears, and the water rises behind it. Get out of its way!"):format(m.name), "bad")
  self:emit("rears", { monster = m, x = m.x, y = m.y })
  return true
end

-- The wave rolls: everything in its path is hurt and swept along with it, the furthest first.
function Game:breakWave(m)
  local p, map, w = self.player, self.map, m.def.waves
  local zone, sx, sy = m.zone or {}, m.sweep[1], m.sweep[2]
  m.charge, m.zone, m.sweep = nil, nil, nil
  self:emit("wave", { monster = m, x = m.x, y = m.y, zone = zone, sx = sx, sy = sy })
  local hit = {}
  if zone[map:idx(p.x, p.y)] then hit[1] = p end
  for _, o in ipairs(self.monsters) do
    if o ~= m and o.hp > 0 and not o.sunk and zone[map:idx(o.x, o.y)] then hit[#hit + 1] = o end
  end
  if #hit == 0 and map:isVisible(m.x, m.y) then self:message("The wave thunders past and breaks on nothing.", "good") end
  table.sort(hit, function(a, b)
    local da, db = zone[map:idx(a.x, a.y)], zone[map:idx(b.x, b.y)]
    if da ~= db then return da > db end
    return map:idx(a.x, a.y) < map:idx(b.x, b.y)
  end)
  for _, e in ipairs(hit) do
    if e.hp > 0 and not self:zap(e, self.rng:int(m.waveDmg[1], m.waveDmg[2]), m) then
      for _ = 1, e.boss and 0 or w.push do
        local x, y = e.x + sx, e.y + sy
        if not map:isWalkable(x, y) or self:monsterAt(x, y) or (x == p.x and y == p.y) then break end
        e.x, e.y = x, y
      end
    end
    if self.dead then return end
  end
  if hit[1] then
    self:updateFOV()
    self.playerDist = map:distances(p.x, p.y, 30)
  end
end

-- The tiles a swing of the pole (def.pole) will catch from where m stands: the ones close to it, or
-- ("wide") the ring beyond them. Walls stop it: only tiles it can be walked to in a few steps count.
function Game:swingZone(m, kind)
  local pole, map = m.def.pole, self.map
  local zone = {}
  for i, d in pairs(map:distances(m.x, m.y, 2 * pole.far)) do
    local x, y = map:xy(i)
    local off = math.max(math.abs(x - m.x), math.abs(y - m.y))
    if d > 0 and off <= pole.far and (off > pole.near) == (kind == "wide") then zone[i] = off end
  end
  return zone
end

-- Winds up a swing at whichever ring the hero is standing in (m.swing: "wide" or "close"). The safe place
-- is the other one. Lands when m.charge, its own actions, has run down.
function Game:bossSwing(m, kind, charge)
  local p, pole = self.player, m.def.pole
  if not kind then
    if not self.map:isVisible(m.x, m.y) then return false end
    kind = math.max(math.abs(p.x - m.x), math.abs(p.y - m.y)) > pole.near and "wide" or "close"
  end
  local zone = self:swingZone(m, kind)
  if not charge and not zone[self.map:idx(p.x, p.y)] then return false end
  m.charge, m.zone, m.swing = charge or pole.charge, zone, kind
  if self.map:isVisible(m.x, m.y) then
    self:message((kind == "wide" and "The %s draws his pole back for a wide swing. Get in close!"
      or "The %s shortens his grip on the pole. Step back!"):format(m.name), "bad")
  end
  self:emit("winds_up", { monster = m, x = m.x, y = m.y, kind = kind })
  return true
end

-- Round it comes. In a phase with `again` it comes straight back, the other way in or out.
function Game:landSwing(m)
  local p, map = self.player, self.map
  local zone, kind = m.zone or {}, m.swing
  m.charge, m.zone, m.swing = nil, nil, nil
  self:emit("swing", { monster = m, x = m.x, y = m.y, zone = zone, kind = kind })
  local hit = {}
  if zone[map:idx(p.x, p.y)] then hit[1] = p end
  for _, o in ipairs(self.monsters) do
    if o ~= m and o.hp > 0 and not o.sunk and zone[map:idx(o.x, o.y)] then hit[#hit + 1] = o end
  end
  if hit[1] ~= p and map:isVisible(m.x, m.y) then
    self:message(kind == "wide" and "The pole goes over your head." or "The pole whistles past your nose.", "good")
  end
  for _, e in ipairs(hit) do
    if e.hp > 0 then self:zap(e, self.rng:int(m.poleDmg[1], m.poleDmg[2]), m) end
    if self.dead then return end
  end
  local _, phase = Entities.phaseOf(m)
  if phase and phase.again and not m.swungBack then
    m.swungBack = true
    self:bossSwing(m, kind == "wide" and "close" or "wide", m.def.pole.back)
  else
    m.swungBack = nil
  end
end

-- Crouches for a leap (def.leap) at the tile the hero is on now (m.leap), with m.zone the tiles it will
-- come down on. Lands when m.charge, its own actions, has run down. `again`: the second hop of a pair.
function Game:bossLeap(m, again)
  local p, map, leap = self.player, self.map, m.def.leap
  if not again then
    if not map:isVisible(m.x, m.y) then return false end
    if math.max(math.abs(p.x - m.x), math.abs(p.y - m.y)) > leap.range then return false end
  end
  local zone = {}
  for y = p.y - leap.radius, p.y + leap.radius do
    for x = p.x - leap.radius, p.x + leap.radius do
      if map:isWalkable(x, y) then zone[map:idx(x, y)] = math.max(math.abs(x - p.x), math.abs(y - p.y)) end
    end
  end
  m.charge, m.zone, m.leap = leap.charge, zone, { x = p.x, y = p.y }
  if map:isVisible(m.x, m.y) then
    self:message(again and ("The %s is up again before the splash settles. Move!"):format(m.name)
      or ("The %s crouches, eyeing the spot you're standing on. Get well clear!"):format(m.name), "bad")
  end
  self:emit("crouches", { monster = m, x = m.x, y = m.y })
  return true
end

-- Where a leaping boss comes to rest: the tile it aimed at, or the nearest free floor beside it.
function Game:landingSpot(m, tx, ty)
  local p, map = self.player, self.map
  local function free(x, y)
    local o = self:monsterAt(x, y)
    return map:get(x, y) == T.FLOOR and not map:isBlocked(x, y) and (not o or o == m) and not (x == p.x and y == p.y)
  end
  if free(tx, ty) then return tx, ty end
  for _, d in ipairs(NEIGHBOURS8) do
    if free(tx + d[1], ty + d[2]) then return tx + d[1], ty + d[2] end
  end
  return m.x, m.y
end

-- Down it comes: everything in the zone is hurt.
function Game:landLeap(m)
  local p, map, leap = self.player, self.map, m.def.leap
  local zone, aim = m.zone or {}, m.leap
  m.charge, m.zone, m.leap = nil, nil, nil
  local fx, fy = m.x, m.y
  m.x, m.y = self:landingSpot(m, aim.x, aim.y)
  self:emit("slam", { monster = m, x = m.x, y = m.y, fx = fx, fy = fy, zone = zone })
  local hit = {}
  if zone[map:idx(p.x, p.y)] then hit[1] = p end
  for _, o in ipairs(self.monsters) do
    if o ~= m and o.hp > 0 and not o.sunk and zone[map:idx(o.x, o.y)] then hit[#hit + 1] = o end
  end
  if hit[1] ~= p and map:isVisible(m.x, m.y) then
    self:message(("The %s lands with an almighty splat, right where you aren't."):format(m.name), "good")
  end
  for _, e in ipairs(hit) do
    if e.hp > 0 then self:zap(e, self.rng:int(m.leapDmg[1], m.leapDmg[2]), m) end
    if self.dead then return end
  end
  local _, phase = Entities.phaseOf(m)
  if phase and phase.again and not m.hoppedAgain then
    m.hoppedAgain = true
    self:bossLeap(m, true)
  else
    m.hoppedAgain = nil
    m.dazed = leap.winded
    if map:isVisible(m.x, m.y) then self:message(("The %s lies there, winded. Now's your chance."):format(m.name), "good") end
  end
end

-- Draws breath to keen (def.keen) if the hero is where she can see them. m.zone is every floor tile she has
-- a clear view of from there (index -> steps off); the safe places are all the others, and the lee of a stone.
function Game:bossKeen(m)
  local p, map, keen = self.player, self.map, m.def.keen
  if not map:isVisible(m.x, m.y) then return false end
  local zone = {}
  FOV.compute(map, m.x, m.y, keen.range, function(x, y)
    if map:isWalkable(x, y) and not (x == m.x and y == m.y) then
      zone[map:idx(x, y)] = math.max(math.abs(x - m.x), math.abs(y - m.y))
    end
  end)
  for _, s in ipairs(self.menhirs or {}) do
    if not s.broken then Menhirs.lee(s, m.x, m.y, function(x, y) zone[map:idx(x, y)] = nil end) end
  end
  if not zone[map:idx(p.x, p.y)] then return false end
  m.charge, m.zone = keen.charge, zone
  self:message(("The %s draws a long, long breath. Get behind something!"):format(m.name), "bad")
  self:emit("breath", { monster = m, x = m.x, y = m.y })
  return true
end

-- And out it comes. Late in the fight the stone that sheltered the hero doesn't survive it (`cracks`).
function Game:letKeen(m)
  local p, map = self.player, self.map
  local zone = m.zone or {}
  m.charge, m.zone = nil, nil
  self:emit("keen", { monster = m, x = m.x, y = m.y, zone = zone })
  local hit = {}
  if zone[map:idx(p.x, p.y)] then hit[1] = p end
  for _, o in ipairs(self.monsters) do
    if o ~= m and o.hp > 0 and not o.sunk and zone[map:idx(o.x, o.y)] then hit[#hit + 1] = o end
  end
  if hit[1] ~= p then
    self:message("The keening goes by on either side of you, and takes the warmth with it.", "good")
    local _, phase = Entities.phaseOf(m)
    if phase and phase.cracks then self:crackMenhir(m) end
  end
  for _, e in ipairs(hit) do
    if e.hp > 0 then self:zap(e, self.rng:int(m.keenDmg[1], m.keenDmg[2]), m) end
    if self.dead then return end
  end
  m.dazed = m.def.keen.winded
end

-- The standing stone at x, y (not one that has fallen), or nil.
function Game:menhirAt(x, y)
  for _, s in ipairs(self.menhirs or {}) do
    if s.x == x and s.y == y and not s.broken then return s end
  end
end

-- The stone nearest the hero, if they're right beside one, comes down: the one on her side of them first.
function Game:crackMenhir(m)
  local p, map = self.player, self.map
  local best, bestD
  for _, d in ipairs(NEIGHBOURS8) do
    local s = self:menhirAt(p.x + d[1], p.y + d[2])
    if s then
      local off = (s.x - m.x) ^ 2 + (s.y - m.y) ^ 2
      if not best or off < bestD then best, bestD = s, off end
    end
  end
  if not best then return end
  best.broken = true
  map:set(best.x, best.y, T.FLOOR)
  self:updateFOV()
  self:message("The stone you hid behind shivers, and falls to bits.", "bad")
  self:emit("menhir_falls", { x = best.x, y = best.y })
end

---------------------------------------------------------------------------
-- traps (placement and kinds: src/core/traps.lua)
---------------------------------------------------------------------------

function Game:trapAt(x, y)
  for _, t in ipairs(self.traps or {}) do
    if t.x == x and t.y == y then return t end
  end
  return nil
end

-- Each turn, a chance of noticing each hidden trap next to the hero.
function Game:searchTraps()
  local p = self.player
  for _, t in ipairs(self.traps or {}) do
    if not t.found and math.abs(t.x - p.x) <= 1 and math.abs(t.y - p.y) <= 1
        and not (t.x == p.x and t.y == p.y) and self.rng:chance(Traps.SPOT_CHANCE) then
      t.found = true
      local d = Traps.defs[t.id]
      local what = d.name:lower()
      self:message(("You spot %s %s. You'll step round it."):format(what:find("^[aeiou]") and "an" or "a", what), "good")
      if t.id == "trapdoor" then self:message("Or jump down it: stand on it and press A.", "info") end
      self.stats.trapsFound = (self.stats.trapsFound or 0) + 1
      self:emit("trap_spotted", { id = t.id, x = t.x, y = t.y })
    end
  end
end

-- The hero has stepped on hidden trap t. Returns "fell" if it dropped them a floor.
function Game:springTrap(t)
  local p = self.player
  t.found = true
  self.stats.trapsSprung = (self.stats.trapsSprung or 0) + 1
  self:emit("trap", { id = t.id, x = t.x, y = t.y })
  if t.id == "spikes" then
    local dmg = Traps.spikeDamage(self.rng, self.depth)
    p.hp = p.hp - dmg
    self.stats.damageTaken = self.stats.damageTaken + dmg
    self.stats.cleanKills = 0
    self:message(("Click. Spikes shoot up through your boots! -%d HP."):format(dmg), "bad")
    self:emit("damage", { x = p.x, y = p.y, amount = dmg, byPlayer = false, trap = true })
    if p.hp <= 0 then self:die({ name = "Spike Plate" }) end
  elseif t.id == "alarm" then
    -- spent once it rings
    for i, o in ipairs(self.traps) do
      if o == t then table.remove(self.traps, i) break end
    end
    local woke = 0
    for _, m in ipairs(self.monsters) do
      if not m.boss and not m.loot then
        if not m.awake then woke = woke + 1 end
        m.awake, m.lost, m.dicing = true, 0, nil
      end
    end
    self:message("A rune flares under your foot and a bell tolls. Everything on this floor is awake now.", "bad")
    self.stats.alarmsRung = (self.stats.alarmsRung or 0) + 1
  elseif t.id == "trapdoor" then
    local dmg = self.rng:int(2, 4)
    p.hp = math.max(1, p.hp - dmg)
    self.stats.damageTaken = self.stats.damageTaken + dmg
    self:message(("The floor gives way! You fall, and land hard. -%d HP."):format(dmg), "bad")
    self:descend(true)
    return "fell"
  end
  return nil
end

---------------------------------------------------------------------------
-- status effects (bookkeeping in src/core/status.lua)
---------------------------------------------------------------------------

local HERO_HIT = {
  poison = "The %s's sting poisons you!",
  burning = "The %s sets you alight!",
  stun = "The %s's blow leaves you seeing stars!",
}
local MONSTER_HIT = {
  poison = "The %s is poisoned.",
  burning = "The %s catches fire!",
  stun = "The %s reels, stunned!",
}

-- Puts status `id` on e (the hero or a monster) for `turns`, with `dmg` a turn for the ticking
-- ones; `from` names the source (for the message, and the death notice). Bosses can't be stunned,
-- and nobody can be stunned on the turn straight after a stun. Returns true if it took.
function Game:inflict(e, id, turns, dmg, from, quiet)
  local p = self.player
  if e.heap then return false end   -- (a heap of bones feels nothing; a blow scatters it)
  if id == "stun" and ((e.boss and e ~= p) or (e.stunSafe or -1) >= self.turn) then return false end
  if e == p and ((id == "poison" and self:perk("noPoison") == true) or (id == "stun" and self:perk("noStun") == true)) then
    return false
  end
  if not Status.apply(e, id, turns, dmg, from) then return false end
  local key = (e == p) and "afflicted" or "inflicted"
  self.stats[key] = (self.stats[key] or 0) + 1
  if not quiet then
    if e == p then
      self:message(HERO_HIT[id]:format(from or "dungeon"), "bad")
    elseif self.map:isVisible(e.x, e.y) then
      self:message(MONSTER_HIT[id]:format(e.name), "info")
    end
  end
  self:emit("status", { id = id, hero = (e == p), monster = e ~= p and e or nil, x = e.x, y = e.y, from = from })
  return true
end

local TICKING = { "poison", "burning" }

-- Poison and flames take their bite: once a turn for each, then count down. Returns true if e
-- died of it.
function Game:tickStatuses(e)
  local p = self.player
  local hero = (e == p)
  for _, id in ipairs(TICKING) do
    local v = Status.get(e, id)
    if v and e.hp > 0 and not self.dead then
      local dmg = v.dmg or 1
      e.hp = e.hp - dmg
      if hero then
        self.stats.damageTaken = self.stats.damageTaken + dmg
        self.stats.statusDamage = (self.stats.statusDamage or 0) + dmg
        self.stats.cleanKills = 0
        self:message(id == "poison" and ("The poison stings. -%d HP."):format(dmg)
          or ("You burn for %d."):format(dmg), "bad")
      else
        self.stats.damageDealt = self.stats.damageDealt + dmg
        if self.map:isVisible(e.x, e.y) then
          self:message(("The %s %s for %d."):format(e.name, id == "poison" and "suffers" or "burns", dmg), "info")
        end
      end
      self:emit("damage", { x = e.x, y = e.y, amount = dmg, byPlayer = not hero, status = id,
        monster = (not hero) and e or nil })
      local over = Status.countDown(e, id)
      if e.hp <= 0 then
        if hero then
          self:die({ name = v.from or Status.defs[id].name, status = id })
          if self.dead then return true end
        else
          self:killMonster(e, id == "burning" and "fire" or nil)
          if e.hp > 0 then return false end     -- (it only collapsed: see Game:collapse)
          self:emit("status_kill", { monster = e, id = id })
          return true
        end
      elseif over and hero then
        self:message(id == "poison" and "The poison wears off." or "The flames go out. You smell of bacon.", "info")
      end
    end
  end
  return false
end

---------------------------------------------------------------------------
-- combat
---------------------------------------------------------------------------

function Game:attack(a, d)
  local rng, p = self.rng, self.player
  local hitChance = self:hitChance(a, d)
  local byPlayer = (a == p)

  if not rng:chance(hitChance) then
    if byPlayer then
      p.groove = 0      -- (a miss breaks the rhythm)
      self:message("You miss the " .. d.name .. ".", "info")
    else
      self:message("The " .. a.name .. " misses you.", "info")
    end
    self:emit("miss", { x = d.x, y = d.y, byPlayer = byPlayer, ax = a.x, ay = a.y, ranged = a.ranging })
    return
  end

  local lo, hi = self:damageRange(a)
  local dmg = rng:int(lo, hi)
  local crit = rng:chance(self:stat("crit", a) / 100) or d.dicing == true     -- (never saw it coming)
  -- the Duellist's rhythm: every Nth hit in a row finds an opening
  local beat = false
  local groove = byPlayer and self:bgMod("groove") or 0
  if groove > 0 then
    -- (a duellist reads one foe at a time: turning to another starts the count again)
    if Backgrounds.get(self.background).oneFoe and p.grooveFoe ~= d then p.groove = 0 end
    p.grooveFoe = d
    p.groove = (p.groove or 0) + 1
    if p.groove >= groove then
      p.groove = 0
      beat = true
    end
  end
  if crit then dmg = dmg * 2
  elseif beat then dmg = math.floor(dmg * Backgrounds.get(self.background).opening + 0.5) end
  local armor = self:armorOf(d)
  if armor > 0 then dmg = dmg - rng:int(0, armor) end
  dmg = math.max(1, dmg)
  if byPlayer and d.hp >= d.maxHp then dmg = dmg + self:bless("firstBlow") end     -- the Patient Heron
  d.hp = d.hp - dmg

  if byPlayer then
    self.stats.damageDealt = self.stats.damageDealt + dmg
    if dmg > self.stats.maxHit then self.stats.maxHit = dmg end
    if beat and not crit then
      self:message(("You find an opening: the %s takes %d."):format(d.name, dmg), "good")
    else
      self:message(("You %s the %s for %d."):format(crit and "CRUSH" or "hit", d.name, dmg), crit and "good" or "info")
    end
    if beat then self:emit("beat", { x = d.x, y = d.y }) end
  else
    self.stats.damageTaken = self.stats.damageTaken + dmg
    self.stats.cleanKills = 0
    local verb = crit and "wallops" or "hits"
    if a.ranging then verb = a.def.ranged.verb or "shoots" end
    self:message(("The %s %s you for %d."):format(a.name, verb, dmg), "bad")
  end
  self:emit("damage", { x = d.x, y = d.y, amount = dmg, crit = crit, byPlayer = byPlayer,
    ax = a.x, ay = a.y, ranged = a.ranging })
  if crit and byPlayer then self:emit("crit", { monster = d }) end

  if d.hp <= 0 then
    if d == p then
      self:die(a)
    else
      -- (a crit or an opening is a telling blow: it keeps a Grudgebones down)
      self:killMonster(d, (crit or beat) and "crit" or nil)
    end
  elseif d == p then
    if a.def and a.def.thief and not a.loot then self:steal(a) end
    -- a sting, a scorch or a heavy blow: some monsters leave something behind
    local af = a.def and a.def.afflicts
    if af and not a.ranging and rng:chance(af.chance) then self:inflict(p, af.id, af.turns, af.dmg, a.name) end
    local thorns = self:bless("thorns")
    if thorns > 0 and not a.ranging then self:prick(a, thorns) end
  else
    -- a crushing blow from a blunt weapon leaves it reeling
    -- (an opening from the rhythm isn't a crit, so it doesn't)
    if crit and byPlayer and p.weapon and p.weapon.def.stuns then self:inflict(d, "stun", 1) end
    if d.sunk then self:surface(d, true) end
    if d.def.splits then self:split(d) end
  end
end

-- The Bramble Mother's blessing: m has just hit the hero, and wishes it hadn't.
function Game:prick(m, dmg)
  m.hp = m.hp - dmg
  self.stats.damageDealt = self.stats.damageDealt + dmg
  self:emit("damage", { x = m.x, y = m.y, amount = dmg, byPlayer = true, ranged = true, monster = m })
  if m.hp <= 0 then
    self:message(("The %s dies on your thorns."):format(m.name), "good")
    self:killMonster(m)
  end
end

-- cause: "fire" or "crit" for a killing blow by flame or a telling hit (nil otherwise). A monster
-- that rises (def.rises) and dies the ordinary way for the first time only collapses (Game:collapse).
function Game:killMonster(m, cause)
  if m.def.rises and not m.risen and not m.heap and cause ~= "fire" and cause ~= "crit" then
    return self:collapse(m)
  end
  -- (a heap smashed: Pell has a word, then it's slain like anything else)
  if m.heap and self.map:isVisible(m.x, m.y) then self:emit("scattered", { monster = m, x = m.x, y = m.y }) end
  m.heap = nil
  for i, o in ipairs(self.monsters) do
    if o == m then table.remove(self.monsters, i) break end
  end
  self.stats.kills = self.stats.kills + 1
  self.stats.floorKills = self.stats.floorKills + 1
  local slain = self.stats.slain or {}      -- by kind, for the Reckoning (src/core/tally.lua)
  self.stats.slain = slain
  slain[m.name] = (slain[m.name] or 0) + 1
  self:message("The " .. m.name .. " is slain.", "good")
  self:emit("kill", { monster = m, x = m.x, y = m.y })
  if m.def.bursts then self:burst(m) end
  if m.loot then
    -- a thief caught: whatever it took lands where it fell
    local it = m.loot
    m.loot = nil
    self:placeItem(it, m.x, m.y)
    if self.map:isVisible(m.x, m.y) then it.seen = true end
    self:message(("It drops your %s."):format(it.name), "loot")
    self:emit("recovered", { monster = m, item = it })
    self.stats.recovered = (self.stats.recovered or 0) + 1
  end
  if m.vaultKey then
    -- the vault's keeper: the key lands where it fell
    m.vaultKey = nil
    local key = Items.create("vault_key")
    self:placeItem(key, m.x, m.y)
    if self.map:isVisible(m.x, m.y) then key.seen = true end
    if self.vault then self.vault.floorKey = true end
    self:message("Its key clatters to the floor.", "loot")
    self:emit("key_dropped", { monster = m, x = m.x, y = m.y })
  end
  if m.prize then
    -- a guard captain's own kit
    local it = m.prize
    m.prize = nil
    self:placeItem(it, m.x, m.y)
    if self.map:isVisible(m.x, m.y) then it.seen = true end
    self:message(("The captain drops the %s."):format(it.name), "loot")
  end
  if m.guard then
    if m.dicing then m.dicing = nil; self:upFromDice() end
    self:guardDown(m)
  end
  -- a run of kills without a scratch (Pell notices at five)
  self.stats.cleanKills = (self.stats.cleanKills or 0) + 1
  if self.stats.cleanKills == Game.CLEAN_STREAK then self:emit("untouched", { kills = self.stats.cleanKills }) end
  local heal, p = self:bless("killHeal") + self:perk("killHeal"), self.player
  if heal > 0 and p.hp > 0 and p.hp < p.maxHp then p.hp = math.min(p.maxHp, p.hp + heal) end
  self:gainXp(m.xp * self:omenMod("xpMult", 1))
  if m.boss then
    self.stats.bossKills = self.stats.bossKills + 1
    self.stairsSealed = false
    local tier = self.depth >= 6 and "chest_gold" or "chest_silver"
    self:placeItem(Items.create(tier), m.x, m.y)
    self:message("The iron bars grind open. Something shiny drops.", "good")
    self:emit("boss_kill", { monster = m, noTonic = self.stats.floorTonics == 0 })
    if m.def.final then self:win(m) end
  elseif m.carrying or self.rng:chance(0.12 * self:omenMod("lootMult", 1)) then
    self:placeItem(Items.random(self.rng, self.depth, "consumable"), m.x, m.y)
  end
end

-- The last boss is dead and the run is won. The regulars left standing slip away, and the victory
-- screen waits for a choice: retire a legend, or keep going down (see Game:playerAction).
function Game:win(boss)
  for i = #self.monsters, 1, -1 do
    if self.monsters[i].minionOf == boss then
      self.monsters[i].hp = 0          -- (gone: it takes no more turns this turn either)
      table.remove(self.monsters, i)
    end
  end
  self.player.status = nil
  self.won = { turn = self.turn, depth = self.depth }
  self.victoryOpen = true
  self:message("The Landlord falls. Your tab is settled.", "good")
  self:emit("victory", { monster = boss })
end

-- Home, alive. Ends the run like a death does (records, no save), but on your own terms.
function Game:retire()
  self.victoryOpen = false
  self.dead, self.retired = true, true
  self.deathCause = "Nobody. Retired."
  self:emit("retired")
  return true
end

-- A rising monster's first death: it falls into a heap of bones that does nothing but count down
-- (Game:monsterAct) and then gets up again. Any blow on the heap finishes it (see Game:hitChance).
function Game:collapse(m)
  local r = m.def.rises
  m.heap = r.turns
  m.hp = 1
  m.status = nil
  m.energy = 0
  m.sprite = "bone_heap"
  if self.map:isVisible(m.x, m.y) then
    self:message(("The %s falls apart. The bones twitch."):format(m.name), "info")
    self:emit("collapse", { monster = m, x = m.x, y = m.y })
  end
end

-- The heap pulls itself back together: back on its feet with part of its HP, never to rise again.
function Game:rise(m)
  m.heap = nil
  m.risen = true
  m.sprite = m.def.sprite
  m.hp = math.max(1, math.floor(m.maxHp * m.def.rises.hp + 0.5))
  m.awake = true
  if self.map:isVisible(m.x, m.y) then
    self:message(("The %s pulls itself back together. It looks annoyed."):format(m.name), "bad")
    self:emit("rise", { monster = m, x = m.x, y = m.y })
  end
end

-- A bursting monster's last gift (def.bursts): everything on the eight tiles around it, the hero
-- included, gets the status. Returns how many it caught.
function Game:burst(m)
  local b = m.def.bursts
  local p, caught = self.player, 0
  if self.map:isVisible(m.x, m.y) then
    self:message(("The %s bursts in a cloud of spores!"):format(m.name), "bad")
    self:emit("spores", { monster = m, x = m.x, y = m.y })
  end
  local near = {}
  if not self.dead and math.abs(p.x - m.x) <= 1 and math.abs(p.y - m.y) <= 1 then near[1] = p end
  for _, o in ipairs(self.monsters) do
    if o ~= m and o.hp > 0 and math.abs(o.x - m.x) <= 1 and math.abs(o.y - m.y) <= 1 then near[#near + 1] = o end
  end
  for _, e in ipairs(near) do
    if self:inflict(e, b.id, b.turns, b.dmg, m.name) then caught = caught + 1 end
  end
  return caught
end

function Game:gainXp(n)
  local p = self.player
  p.xp = p.xp + n
  while p.xp >= p.xpNext do
    p.xp = p.xp - p.xpNext
    p.level = p.level + 1
    p.xpNext = math.floor(p.xpNext * 1.45 + 4)
    self:refreshStats()
    p.hp = math.min(p.maxHp, p.hp + math.ceil(p.maxHp * 0.3))
    self:message("You reach level " .. p.level .. "!", "good")
    self:emit("level_up", { level = p.level })
    if p.level % Perks.EVERY == 0 then self:queuePerk() end
  end
end

function Game:die(killer)
  local p = self.player
  if self.ward then
    -- skip ahead (src/core/skip.lua): the bot playing for you can't lose the run
    p.hp = p.maxHp
    return
  end
  if self.victoryOpen then
    -- nothing gets to spoil the turn you won on
    p.hp = 1
    return
  end
  p.hp = 0
  self.dead = true
  self.deathCause = killer and killer.name or "mysterious causes"
  if killer and killer.status == "poison" then
    self:message(("The %s's poison finishes you."):format(self.deathCause), "bad")
  elseif killer and killer.status == "burning" then
    self:message(("You burn to death. The %s did that."):format(self.deathCause), "bad")
  else
    self:message("You have been killed by the " .. self.deathCause .. ".", "bad")
  end
  self:emit("death", { killer = killer })
end

return Game
