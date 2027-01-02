-- All drawing. Everything renders to a 1280x720 canvas that is scaled to fit the window,
-- so the game looks the same on the TrimUI Smart Pro (1280x720) and a desktop.

local Sprites = require("src.ui.sprites")
local PixelFont = require("src.ui.pixelfont")
local Map = require("src.core.map")
local Items = require("src.core.items")
local Twists = require("src.core.twists")
local Daily = require("src.core.daily")
local Achievements = require("src.core.achievements")
local Examine = require("src.core.examine")
local Blessings = require("src.core.blessings")
local Taproom = require("src.core.taproom")
local Menhirs = require("src.core.menhirs")
local Drift = require("src.core.drift")
local Omens = require("src.core.omens")
local Game = require("src.core.game")
local Bot = require("src.core.bot")
local Skip = require("src.core.skip")
local Tally = require("src.core.tally")
local Entities = require("src.core.entities")
local Reveal = require("src.ui.chestreveal")
local Throwing = require("src.core.throwing")
local Altar = require("src.core.altar")
local Themes = require("src.core.themes")
local Status = require("src.core.status")
local Traps = require("src.core.traps")
local Perks = require("src.core.perks")

local T = Map.T
local R = {}

R.W, R.H = 1280, 720
R.SCALE = 3
R.TS = 48            -- on-screen tile size
R.TOP = 48           -- HUD bar height
R.BOTTOM = 96        -- message log height
R.VIEW_H = R.H - R.TOP - R.BOTTOM

local P = Sprites.palette
local function col(key, a)
  local c = P[key]
  return c[1] / 255, c[2] / 255, c[3] / 255, a or 1
end

R.LOG_COLOURS = { info = "G", good = "l", bad = "R", host = "C", achievement = "y", loot = "c" }

function R.load()
  love.graphics.setDefaultFilter("nearest", "nearest")
  -- Normally the game draws into a 1280x720 canvas that is then scaled to the window. Where an
  -- 8-bit canvas isn't available (the browser build: WebGL falls back to 4 bits per channel,
  -- which wrecks translucent panels) it draws straight to the screen under a scale transform.
  local formats = love.graphics.getCanvasFormats()
  R.direct = not formats.rgba8
  R.canvas = (not R.direct) and love.graphics.newCanvas(R.W, R.H, { format = "rgba8" }) or nil
  R.view = { s = 1, x = 0, y = 0 }
  R.atlas, R.quads = Sprites.buildAtlas()
  R.fonts = {
    smooth = {
      small = love.graphics.newFont(16),
      body = love.graphics.newFont(20),
      med = love.graphics.newFont(28),
      big = love.graphics.newFont(44),
      huge = love.graphics.newFont(76),
    },
  }
  -- the pixel font at whole-number scales picked to match the smooth sizes above
  local ok, err = pcall(function()
    R.fonts.pixel = {
      small = R.pixelFont(2, 1, 0),
      body = R.pixelFont(2, 1, 1),
      med = R.pixelFont(3, 1, 1),
      big = R.pixelFont(5, 1, 1),
      huge = R.pixelFont(8, 1, 1),
    }
  end)
  if not ok then print("pixel font unavailable: " .. tostring(err)) end
  R.font = {}
  R.setFontStyle("pixel")
  R.time = 0
  R.floaters = {}
  R.popup = nil
  R.cam = { x = 0, y = 0 }
  R.lastEventId = 0
  R.lastDepth = nil
  R.vis = setmetatable({}, { __mode = "k" })
  R.shake = { t = 0, dur = 1, mag = 0 }
  R.sparks = {}
  R.missiles = {}
  R.flames = {}
end

-- A LOVE image font from src/ui/pixelfont.lua, each font pixel scale x scale screen pixels.
function R.pixelFont(scale, padTop, padBottom)
  local r = PixelFont.raster(scale, padTop, padBottom)
  local data = love.image.newImageData(r.w, r.h)
  for _, x in ipairs(r.seps) do
    for y = 0, r.h - 1 do data:setPixel(x, y, 1, 0, 1, 1) end
  end
  local ink = r.ink
  for i = 1, #ink, 2 do data:setPixel(ink[i], ink[i + 1], 1, 1, 1, 1) end
  local font = love.graphics.newImageFont(data, r.glyphs, scale)   -- one font pixel between letters
  font:setFilter("nearest", "nearest")
  return font
end

-- "pixel" or "smooth" (falls back to smooth if the pixel font couldn't be built).
function R.setFontStyle(style)
  if not R.fonts[style] then style = "smooth" end
  R.fontStyle = style
  for k, f in pairs(R.fonts[style]) do R.font[k] = f end
end

-- Call whenever a new Game starts.
-- A green arrow on gear that beats what you're wearing: in the pack, and lying on the floor.
local function betterMark(x, y)
  love.graphics.setColor(col("k"))
  love.graphics.polygon("fill", x - 10, y + 10, x, y - 10, x + 10, y + 10)
  love.graphics.setColor(col("l"))
  love.graphics.polygon("fill", x - 6, y + 7, x, y - 6, x + 6, y + 7)
end

-- Does this gear beat what's worn? Worked out once a turn for each piece, not once a frame.
local better, betterTurn, betterGame = setmetatable({}, { __mode = "k" }), nil, nil
local betterNow, betterNew = {}, {}
local function isBetter(game, it)
  if not it.def.slot then return false end
  if betterTurn ~= game.turn or betterGame ~= game then
    betterTurn, betterGame = game.turn, game
    for k in pairs(better) do better[k] = nil end
  end
  if better[it] == nil then
    local gain = Bot.sheetValue(game:previewEquip(it, betterNew)) - Bot.sheetValue(game:statSheet(betterNow))
    better[it] = gain > 0.01
  end
  return better[it]
end

function R.attach(game)
  R.focus = nil
  R.chest = nil
  R.lastEventId = game.eventSeq
  R.floaters = {}
  R.popup = nil
  R.lastDepth = nil
  R.vis = setmetatable({}, { __mode = "k" })
  R.shake = { t = 0, dur = 1, mag = 0 }
  R.sparks = {}
  R.missiles = {}
  R.flames = {}
end

---------------------------------------------------------------------------
-- smooth movement: where each creature is drawn, gliding after where it really is
---------------------------------------------------------------------------

R.GLIDE = 12.5        -- tiles per second: a one-tile step takes 80 ms
R.SNAP = 3.5          -- further than this (teleport, new floor) jumps straight there
R.LUNGE_TIME = 0.14   -- seconds for an attack lunge out and back
R.LUNGE_DIST = 0.28   -- how far toward the target, in tiles

-- The visual state for a creature, created on first sight at its real tile.
local function visOf(e)
  local v = R.vis[e]
  if not v then
    v = { x = e.x, y = e.y, lt = 1, ldx = 0, ldy = 0, flash = 0 }
    R.vis[e] = v
  end
  return v
end

local function glide(e, dt)
  local v = visOf(e)
  local dx, dy = e.x - v.x, e.y - v.y
  local d = math.sqrt(dx * dx + dy * dy)
  if v.hold then
    -- something thrown at it is still in the air: it stays put on screen until that lands
    v.hold = v.hold - dt
    if v.hold <= 0 then
      v.hold = nil
      if v.flashOnLanding then v.flash, v.flashOnLanding = R.FLASH_TIME, nil end
    end
    d = 0
  end
  if d > R.SNAP then
    v.x, v.y = e.x, e.y
  elseif d > 0 then
    -- faster when far behind (held D-pad, charges) so it never lags more than a step
    local step = dt * math.max(R.GLIDE, d * 10)
    if step >= d then v.x, v.y = e.x, e.y
    else v.x, v.y = v.x + dx / d * step, v.y + dy / d * step end
  end
  if v.lt < 1 then v.lt = math.min(1, v.lt + dt / R.LUNGE_TIME) end
  if v.flash > 0 then v.flash = math.max(0, v.flash - dt) end
end

-- Attacks in the same turn take turns on screen: the n-th lunge waits for the ones before it.
local function lunge(e, tx, ty, order)
  if not e then return end
  local v = visOf(e)
  local dx, dy = tx - e.x, ty - e.y
  local d = math.sqrt(dx * dx + dy * dy)
  if d == 0 or d > 1.5 then return end
  v.ldx, v.ldy, v.lt = dx / d, dy / d, -0.8 * math.min(order, 4)
end

-- Pixel position (top-left of its tile) to draw a creature at.
function R.drawPos(e)
  local v = R.vis[e]
  if not v then return (e.x - 1) * R.TS, (e.y - 1) * R.TS end
  local l = 0
  if v.lt > 0 and v.lt < 1 then l = math.sin(v.lt * math.pi) * R.LUNGE_DIST end
  -- whole pixels, so the pixel art stays crisp mid-glide
  return math.floor((v.x - 1 + v.ldx * l) * R.TS + 0.5), math.floor((v.y - 1 + v.ldy * l) * R.TS + 0.5)
end

local function monsterAt(game, x, y)
  for _, m in ipairs(game.monsters) do
    if m.x == x and m.y == y then return m end
  end
end

---------------------------------------------------------------------------
-- screen juice: shake, hit flashes, the gold burst for a Feat
---------------------------------------------------------------------------

R.FLASH_TIME = 0.12

-- A stronger shake replaces a weaker one; a weaker one never cuts a strong one short.
local function shake(mag, dur)
  local cur = R.shake
  local left = cur.t > 0 and cur.mag * (cur.t / cur.dur) or 0
  if mag >= left then cur.mag, cur.t, cur.dur = mag, dur, dur end
end

local SPARK_COLOURS = { "y", "y", "y", "w", "R" }

-- Gold sparks and coins fountaining out of both sides of the Feat pop-up. They always move
-- outward, so they frame the panel without ever crossing its words.
local function burst(x, y, halfW)
  local rnd = love.math.random
  for i = 1, 44 do
    local s = {}
    local side = (i % 2 == 0) and 1 or -1
    s.x, s.y = x + side * (halfW - rnd(0, 12)), y + rnd(-30, 30)
    s.vx, s.vy = side * rnd(60, 340), rnd(-420, -60)
    s.life = 0.8 + rnd() * 0.7
    s.age = 0
    s.size = rnd() < 0.3 and 8 or 4         -- the big ones are coins
    s.c = SPARK_COLOURS[rnd(1, #SPARK_COLOURS)]
    s.spin = rnd() * 6
    R.sparks[#R.sparks + 1] = s
  end
end

local function updateJuice(dt)
  local sh = R.shake
  if sh.t > 0 then sh.t = math.max(0, sh.t - dt) end
  local sp = R.sparks
  local i = 1
  while i <= #sp do
    local s = sp[i]
    s.age = s.age + dt
    if s.age >= s.life then
      sp[i] = sp[#sp]; sp[#sp] = nil           -- swap-remove, no garbage
    else
      s.vy = s.vy + 900 * dt
      s.x, s.y = s.x + s.vx * dt, s.y + s.vy * dt
      i = i + 1
    end
  end
end

-- Current shake offset in pixels (0, 0 when still).
function R.shakeOffset()
  local sh = R.shake
  if not sh or sh.t <= 0 then return 0, 0 end
  local k = sh.mag * (sh.t / sh.dur)
  return math.floor(math.sin(R.time * 93) * k + 0.5), math.floor(math.cos(R.time * 71) * k + 0.5)
end

---------------------------------------------------------------------------
-- update
---------------------------------------------------------------------------

-- The camera follows the player, or whatever examine mode is looking at (R.focus, with x and y).
local function cameraTarget(game)
  local p = R.focus or game.player
  local tx = (p.x - 0.5) * R.TS - R.W / 2
  local ty = (p.y - 0.5) * R.TS - R.VIEW_H / 2
  tx = math.max(0, math.min(tx, game.map.w * R.TS - R.W))
  ty = math.max(0, math.min(ty, game.map.h * R.TS - R.VIEW_H))
  return tx, ty
end

function R.update(dt, game)
  R.time = R.time + dt
  updateJuice(dt)
  if not game then return end

  local tx, ty = cameraTarget(game)
  if R.lastDepth ~= game.depth then
    -- new floor: everyone starts where they stand
    for k in pairs(R.vis) do R.vis[k] = nil end
    R.cam.x, R.cam.y = tx, ty
    R.lastDepth = game.depth
  else
    local k = math.min(1, dt * 14)
    R.cam.x = R.cam.x + (tx - R.cam.x) * k
    R.cam.y = R.cam.y + (ty - R.cam.y) * k
  end

  glide(game.player, dt)
  for _, m in ipairs(game.monsters) do glide(m, dt) end

  local lunges = 0
  local throwDelay = 0
  for _, ev in ipairs(game.events) do
    if ev.id > R.lastEventId then
      R.lastEventId = ev.id
      local d = ev.data
      if (ev.name == "damage" or ev.name == "miss") and d.ax and not d.ranged then
        lunge(d.byPlayer and game.player or monsterAt(game, d.ax, d.ay), d.x, d.y, lunges)
        lunges = lunges + 1
      end
      if ev.name == "damage" then
        if d.byPlayer then
          local hit = d.monster or monsterAt(game, d.x, d.y)
          if hit then
            local v = visOf(hit)
            if v.hold then v.flashOnLanding = true else v.flash = R.FLASH_TIME end
          end
          if d.crit then shake(5, 0.18) end
        elseif d.amount >= 5 then
          shake(math.min(12, 2 + d.amount * 0.6), 0.22)
        end
        local c = d.byPlayer and (d.crit and "y" or "w") or "R"
        if d.status then c = Status.defs[d.status].colour end
        -- a thrown thing's damage shows when it lands, not when it leaves the hand
        local t0 = d.thrown and -throwDelay or 0
        R.floaters[#R.floaters + 1] = { x = d.x, y = d.y, text = tostring(d.amount) .. (d.crit and "!" or ""), c = c, t = t0 }
      elseif ev.name == "miss" then
        R.floaters[#R.floaters + 1] = { x = d.x, y = d.y, text = "miss", c = "g", t = d.thrown and -throwDelay or 0 }
      elseif ev.name == "throw" then
        throwDelay = R.throwMissile(d)
      elseif ev.name == "split" and d.new and d.monster then
        -- the new half oozes out of the old one rather than appearing next to it
        local v = visOf(d.new)
        v.x, v.y = d.monster.x, d.monster.y
        local pv = R.vis[d.monster]
        if pv and pv.hold then v.hold = pv.hold end     -- (a thrown knife is still on its way)
        R.floaters[#R.floaters + 1] = { x = d.x, y = d.y - 0.4, text = "SPLIT!", c = "C", t = -throwDelay, life = 0.8 }
      elseif ev.name == "status" then
        local sd = Status.defs[d.id]
        R.floaters[#R.floaters + 1] = { x = d.x, y = d.y - 0.5, text = sd.short .. "!", c = sd.colour,
          t = d.hero and 0 or -throwDelay, life = 1.1 }
      elseif ev.name == "trap" and not d.jumped then
        R.floaters[#R.floaters + 1] = { x = d.x, y = d.y - 0.5, text = "TRAP!", c = "R", t = 0, life = 1.2 }
        if d.id == "spikes" then shake(6, 0.2) end
      elseif ev.name == "spores" then
        R.flames[#R.flames + 1] = { x = d.x, y = d.y, t = 0, spores = true, life = 0.8 }
        R.floaters[#R.floaters + 1] = { x = d.x, y = d.y - 0.7, text = "SPORES!", c = "l", t = 0, life = 1.1 }
      elseif ev.name == "hook" then
        -- the line flies out from the Gaffling to where you stood
        R.flames[#R.flames + 1] = { x = d.x, y = d.y, hx = d.hx, hy = d.hy, t = 0, hook = true, life = 0.5 }
      elseif ev.name == "hooked" then
        R.floaters[#R.floaters + 1] = { x = d.x, y = d.y - 0.6, text = "HOOKED!", c = "R", t = 0, life = 1.0 }
        shake(4, 0.15)
      elseif ev.name == "collapse" then
        R.floaters[#R.floaters + 1] = { x = d.x, y = d.y - 0.6, text = "DOWN...", c = "G", t = -throwDelay, life = 1.1 }
      elseif ev.name == "rise" then
        R.floaters[#R.floaters + 1] = { x = d.x, y = d.y - 0.6, text = "RISES!", c = "R", t = 0, life = 1.2 }
        shake(4, 0.15)
      elseif ev.name == "surface" then
        R.flames[#R.flames + 1] = { x = d.x, y = d.y, t = 0, splash = true, life = 0.5 }
        if not d.struck then
          R.floaters[#R.floaters + 1] = { x = d.x, y = d.y - 0.6, text = "AMBUSH!", c = "R", t = 0, life = 1.1 }
          shake(4, 0.15)
        end
      elseif ev.name == "dive" then
        R.flames[#R.flames + 1] = { x = d.x, y = d.y, t = 0, splash = true, life = 0.5 }
        R.floaters[#R.floaters + 1] = { x = d.x, y = d.y - 0.6, text = "DIVES", c = "c", t = 0, life = 1.0 }
      elseif ev.name == "charging" then
        R.floaters[#R.floaters + 1] = { x = d.x, y = d.y - 0.6, text = "CRACKLE!", c = "C", t = 0, life = 1.2 }
      elseif ev.name == "shock" then
        R.flames[#R.flames + 1] = { x = d.x, y = d.y, t = 0, zone = d.zone, w = game.map.w, life = 0.45 }
        shake(6, 0.2)
      elseif ev.name == "vault_choice" then
        for _, g in ipairs(d.gone) do
          R.floaters[#R.floaters + 1] = { x = g.x, y = g.y - 0.2, text = "DUST", c = "G", t = 0, life = 1.2 }
        end
      elseif ev.name == "drift_burns" then
        R.flames[#R.flames + 1] = { x = d.x, y = d.y, t = 0, zone = d.zone, w = game.map.w, fire = true, life = 0.7 }
        R.floaters[#R.floaters + 1] = { x = d.x, y = d.y - 0.6, text = "WHOOMPH!", c = "y", t = 0, life = 1.3 }
        shake(9, 0.35)
      elseif ev.name == "smash" then
        R.floaters[#R.floaters + 1] = { x = d.x, y = d.y - 0.6, text = "CRASH!", c = "y", t = 0, life = 1.3 }
        shake(8, 0.3)
      elseif ev.name == "dice_over" then
        R.floaters[#R.floaters + 1] = { x = d.x, y = d.y - 1, text = "OI!", c = "R", t = 0, life = 1.2 }
      elseif ev.name == "warden_wakes" then
        R.floaters[#R.floaters + 1] = { x = d.x, y = d.y - 0.6, text = "IT WAKES!", c = "R", t = 0, life = 1.4 }
        shake(4, 0.2)
      elseif ev.name == "rears" then
        R.floaters[#R.floaters + 1] = { x = d.x, y = d.y - 1, text = "IT REARS!", c = "C", t = 0, life = 1.3 }
      elseif ev.name == "winds_up" then
        R.floaters[#R.floaters + 1] = { x = d.x, y = d.y - 1.3, text = d.kind == "wide" and "GET IN!" or "GET BACK!",
          c = d.kind == "wide" and "C" or "R", t = 0, life = 1.3 }
      elseif ev.name == "swing" then
        R.flames[#R.flames + 1] = { x = d.x, y = d.y, t = 0, zone = d.zone, w = game.map.w, swing = d.kind, life = 0.4 }
        shake(6, 0.2)
      elseif ev.name == "breath" then
        R.floaters[#R.floaters + 1] = { x = d.x, y = d.y - 1.3, text = "HIDE!", c = "R", t = 0, life = 1.3 }
      elseif ev.name == "keen" then
        R.flames[#R.flames + 1] = { x = d.x, y = d.y, t = 0, zone = d.zone, w = game.map.w, keen = true, life = 0.7 }
        shake(7, 0.5)
      elseif ev.name == "menhir_falls" then
        R.flames[#R.flames + 1] = { x = d.x, y = d.y, t = 0, splash = true, life = 0.5 }
        R.floaters[#R.floaters + 1] = { x = d.x, y = d.y - 0.6, text = "CRACK!", c = "G", t = 0, life = 1.3 }
      elseif ev.name == "slam" then
        R.flames[#R.flames + 1] = { x = d.x, y = d.y, t = 0, zone = d.zone, w = game.map.w, slam = true, life = 0.45 }
        shake(10, 0.32)
      elseif ev.name == "wave" then
        R.flames[#R.flames + 1] = { x = d.x, y = d.y, t = 0, zone = d.zone, w = game.map.w, sx = d.sx, sy = d.sy, life = 0.6 }
        shake(7, 0.3)
      elseif ev.name == "beat" then
        R.floaters[#R.floaters + 1] = { x = d.x, y = d.y - 0.6, text = "OPENING!", c = "y", t = 0, life = 1.0 }
      elseif ev.name == "trap_spotted" then
        R.floaters[#R.floaters + 1] = { x = d.x, y = d.y - 0.3, text = "SPOTTED", c = "y", t = 0, life = 1.2 }
      elseif ev.name == "key_dropped" then
        R.floaters[#R.floaters + 1] = { x = d.x, y = d.y - 0.6, text = "KEY!", c = "y", t = -throwDelay, life = 1.4 }
      elseif ev.name == "vault_open" then
        R.floaters[#R.floaters + 1] = { x = d.x, y = d.y - 0.6, text = "UNLOCKED!", c = "y", t = 0, life = 1.3 }
        shake(4, 0.2)
      elseif ev.name == "altar_drink" then
        R.floaters[#R.floaters + 1] = { x = game.player.x, y = game.player.y - 0.3, text = "-" .. d.price, c = "r", t = 0, life = 1.2 }
        if d.id == "company" then
          R.floaters[#R.floaters + 1] = { x = d.x, y = d.y - 0.6, text = "COMPANY!", c = "R", t = 0, life = 1.4 }
        end
        shake(d.id == "company" and 6 or 3, 0.2)
      elseif ev.name == "level_up" then
        R.floaters[#R.floaters + 1] = { x = game.player.x, y = game.player.y, text = "LEVEL UP", c = "l", t = 0, life = 1.4 }
      elseif ev.name == "ranged" then
        R.floaters[#R.floaters + 1] = { x = d.x, y = d.y - 0.6, text = "ARROW", c = "w", t = 0, life = 0.7 }
      elseif ev.name == "boss_move" then
        local cry = d.monster and d.monster.def.cry
        local text = cry and cry[d.move] or R.BOSS_MOVE_TEXT[d.move] or "!"
        -- (a shout's floater goes over the one shouting: "STUNNED!" is already over you)
        local at = (d.move == "shout" and d.monster) or d
        R.floaters[#R.floaters + 1] = { x = at.x, y = at.y - 0.6, text = text, c = "y", t = 0, life = 1.3 }
      end
    end
  end

  for i = #R.floaters, 1, -1 do
    local f = R.floaters[i]
    f.t = f.t + dt
    if f.t > (f.life or 0.9) then table.remove(R.floaters, i) end
  end
  R.updateMissiles(dt)

  if R.popup and not R.chest and not game.shop and not game.altarOpen then   -- a pop-up waits behind the chest or the stall
    R.popup.t = R.popup.t + dt
    if R.popup.t > 3.2 then R.popup = nil end
  end
  -- a feat waits until the chest reveal or the merchant's stall is out of the way
  if not R.popup and #game.popups > 0 and not R.chest and not game.shop and not game.altarOpen then
    R.popup = table.remove(game.popups, 1)
    R.popup.t = 0
  end
  -- the sparks fly once the pop-up has slid into place
  if R.popup and not R.popup.burst and R.popup.t >= 0.2 and not R.popup.omen then
    R.popup.burst = true
    burst(R.W / 2, R.TOP + 60, 350)
  end
end

---------------------------------------------------------------------------
-- thrown things in flight, and the flash of a burst oil flask
---------------------------------------------------------------------------

R.MISSILE_SPEED = 22    -- tiles per second
R.FLAME_TIME = 0.45

-- Starts a thrown item flying for a "throw" event. Returns how long it takes to land.
function R.throwMissile(d)
  local dist = math.max(math.abs(d.x - d.sx), math.abs(d.y - d.sy))
  local dur = 0.06 + dist / R.MISSILE_SPEED
  local burns = d.item and d.item.def and d.item.def.burns
  if d.monster then visOf(d.monster).hold = dur end
  R.missiles[#R.missiles + 1] = { item = d.item, sprite = d.item and d.item.sprite or "throwing_knife",
    sx = d.sx, sy = d.sy, x = d.x, y = d.y, t = 0, dur = dur, burns = burns,
    spin = burns and 7 or 22 * ((d.x >= d.sx) and 1 or -1) }
  return dur
end

function R.updateMissiles(dt)
  local ms = R.missiles
  local i = 1
  while i <= #ms do
    local m = ms[i]
    m.t = m.t + dt
    if m.t >= m.dur then
      if m.burns then R.flames[#R.flames + 1] = { x = m.x, y = m.y, t = 0 } ; shake(4, 0.2) end
      table.remove(ms, i)
    else
      i = i + 1
    end
  end
  local fl = R.flames
  i = 1
  while i <= #fl do
    fl[i].t = fl[i].t + dt
    if fl[i].t >= (fl[i].life or R.FLAME_TIME) then table.remove(fl, i) else i = i + 1 end
  end
end

-- Whether item is still in the air (a thrown knife isn't drawn on the floor until it lands).
function R.inFlight(item)
  for _, m in ipairs(R.missiles) do
    if m.item == item then return true end
  end
  return false
end

-- Drawn inside the world transform (tile coordinates times R.TS).
function R.drawMissiles()
  local TS = R.TS
  for _, f in ipairs(R.flames) do
    local k = f.t / (f.life or R.FLAME_TIME)
    local a = (1 - k) ^ 1.5
    local cx, cy = (f.x - 0.5) * TS, (f.y - 0.5) * TS
    if f.hook then
      -- a Gaffling's boathook: a taut line from it to you, with the hook on the end
      local hx, hy = (f.hx - 0.5) * TS, (f.hy - 0.5) * TS
      local reach = math.min(1, f.t / 0.12)
      local ex, ey = cx + (hx - cx) * reach, cy + (hy - cy) * reach
      love.graphics.setLineWidth(3)
      love.graphics.setColor(col("N", 0.95 * a))
      love.graphics.line(cx, cy, ex, ey)
      love.graphics.setColor(col("G", a))
      love.graphics.circle("line", ex, ey, 6)
      love.graphics.setLineWidth(1)
    elseif f.zone and f.sx then
      -- the Kelpie's wave: a crest of foam rolling along its three lanes, water sinking away behind it
      local front = f.t / f.life * 9
      for i, along in pairs(f.zone) do
        local zx, zy = ((i - 1) % f.w) * TS, math.floor((i - 1) / f.w) * TS
        local behind = front - along
        if behind >= 0 then
          love.graphics.setColor(col(behind < 1 and "c" or "B", math.max(0, 0.85 - behind * 0.16)))
          love.graphics.rectangle("fill", zx, zy, TS, TS)
          if behind < 1.4 then
            -- the crest, on the side the wave is heading for
            love.graphics.setColor(col("w", 0.95 - behind * 0.5))
            for n = 0, 3 do
              local off = (n * 5 + i) % 3 * 3
              if f.sx ~= 0 then love.graphics.rectangle("fill", zx + (f.sx > 0 and TS - 14 + off or 2 + off), zy + n * TS / 4, 9, TS / 4 - 2)
              else love.graphics.rectangle("fill", zx + n * TS / 4, zy + (f.sy > 0 and TS - 14 + off or 2 + off), TS / 4 - 2, 9) end
            end
          end
        end
      end
    elseif f.keen then
      -- the Washerwoman keening: a pale ring running out over every tile she can see, and no others
      local front = k * 10
      for i, off in pairs(f.zone) do
        local behind = front - off
        if behind >= 0 and behind < 4 then
          love.graphics.setColor(col(behind < 1.2 and "w" or "C", math.max(0, 0.7 - behind * 0.17) * math.min(1, 3 * (1 - k))))
          love.graphics.rectangle("fill", ((i - 1) % f.w) * TS, math.floor((i - 1) / f.w) * TS, TS, TS)
        end
      end
    elseif f.slam then
      -- the Toad King landing: the water thrown out of every tile under him, and two rings running off it
      love.graphics.setColor(col("O", 0.55 * a))
      for i in pairs(f.zone) do
        love.graphics.rectangle("fill", ((i - 1) % f.w) * TS + 1, math.floor((i - 1) / f.w) * TS + 1, TS - 2, TS - 2)
      end
      love.graphics.setLineWidth(5)
      love.graphics.setColor(col("C", a))
      love.graphics.ellipse("line", cx, cy + TS * 0.25, TS * (0.4 + k * 1.8), TS * (0.25 + k * 1.1))
      love.graphics.setColor(col("w", 0.7 * a))
      love.graphics.ellipse("line", cx, cy + TS * 0.25, TS * (0.2 + k * 1.3), TS * (0.1 + k * 0.8))
      love.graphics.setLineWidth(1)
    elseif f.swing then
      -- the Ferryman's pole going round once: the tiles it swept, and the pole with its tail of spray
      love.graphics.setColor(col("O", 0.45 * a))
      for i in pairs(f.zone) do
        love.graphics.rectangle("fill", ((i - 1) % f.w) * TS + 1, math.floor((i - 1) / f.w) * TS + 1, TS - 2, TS - 2)
      end
      local from, to = 0.5 * TS, (f.swing == "wide" and 3.4 or 1.4) * TS
      if f.swing == "wide" then from = 1.5 * TS end
      for n = 5, 0, -1 do
        local ang = math.min(1, k * 1.25) * math.pi * 2 - n * 0.16
        local c, s = math.cos(ang), math.sin(ang)
        love.graphics.setLineWidth(n == 0 and 7 or 5)
        love.graphics.setColor(col(n == 0 and "N" or "C", (n == 0 and 1 or 0.5 - n * 0.08) * math.min(1, 2 - 2 * k)))
        love.graphics.line(cx + c * from, cy + s * from, cx + c * to, cy + s * to)
      end
      love.graphics.setLineWidth(1)
    elseif f.fire then
      -- a spore drift going up: every tile of it alight, tongues climbing out of each
      for i in pairs(f.zone) do
        local zx, zy = (i - 1) % f.w, math.floor((i - 1) / f.w)
        love.graphics.setColor(col("R", 0.6 * a))
        love.graphics.rectangle("fill", zx * TS, zy * TS, TS, TS)
        for n = 0, 2 do
          local sz = math.floor((20 - 5 * ((i + n) % 3)) * (1 - k)) + 3
          love.graphics.setColor(col((i + n) % 2 == 0 and "y" or "R", a))
          love.graphics.rectangle("fill", (zx + 0.2 + 0.3 * n) * TS - sz / 2, (zy + 0.9) * TS - k * TS * (0.5 + 0.2 * n) - sz * 2, sz, sz * 2)
        end
      end
    elseif f.zone then
      -- a Thunder Eel letting go: every tile it reaches lights up, a jagged bolt across each
      for i in pairs(f.zone) do
        local zx, zy = (i - 1) % f.w, math.floor((i - 1) / f.w)
        love.graphics.setColor(col("C", 0.55 * a))
        love.graphics.rectangle("fill", zx * TS + 1, zy * TS + 1, TS - 2, TS - 2)
        love.graphics.setLineWidth(3)
        love.graphics.setColor(1, 1, 1, a)
        local j = (i * 7 + math.floor(f.t * 30) * 5) % 13 - 6
        love.graphics.line(zx * TS + 4, (zy + 0.5) * TS + j, (zx + 0.35) * TS, (zy + 0.5) * TS - j - 6,
          (zx + 0.65) * TS, (zy + 0.5) * TS + j + 6, (zx + 1) * TS - 4, (zy + 0.5) * TS - j)
        love.graphics.setLineWidth(1)
      end
    elseif f.splash then
      -- something breaking the surface: a spreading ring and drops flung up
      love.graphics.setLineWidth(3)
      love.graphics.setColor(col("O", a))
      love.graphics.ellipse("line", cx, cy + TS * 0.25, TS * (0.35 + 0.5 * k), TS * (0.16 + 0.24 * k))
      love.graphics.setLineWidth(1)
      love.graphics.setColor(col("C", a))
      for n = -2, 2 do
        love.graphics.rectangle("fill", cx + n * TS * (0.12 + 0.22 * k) - 3,
          cy - math.sin(k * math.pi) * TS * (0.7 - 0.12 * math.abs(n)), 6, 6)
      end
    elseif f.spores then
      -- a Bloatcap's last breath: a green cloud over the eight tiles round it, puffs drifting up
      love.graphics.setColor(col("l", 0.3 * a))
      love.graphics.rectangle("fill", (f.x - 2) * TS + 4, (f.y - 2) * TS + 4, TS * 3 - 8, TS * 3 - 8, 14, 14)
      for dy = -1, 1 do
        for dx = -1, 1 do
          local px = cx + dx * TS * (0.5 + 0.5 * k) + ((dx * 5 + dy * 11) % 7 - 3) * 2
          local py = cy + dy * TS * (0.5 + 0.5 * k) - k * TS * 0.4
          love.graphics.setColor(col((dx + dy) % 2 == 0 and "y" or "l", 0.85 * a))
          love.graphics.circle("fill", px, py, TS * (0.12 + 0.18 * k))
        end
      end
    else
      love.graphics.setColor(col("R", 0.35 * a))
      love.graphics.rectangle("fill", (f.x - 2) * TS + 4, (f.y - 2) * TS + 4, TS * 3 - 8, TS * 3 - 8, 10, 10)
      love.graphics.setColor(col("R", 0.75 * a))
      love.graphics.circle("fill", cx, cy, TS * (0.4 + 0.7 * k))
      love.graphics.setColor(col("y", 0.9 * a))
      love.graphics.circle("fill", cx, cy, TS * (0.22 + 0.3 * k))
      -- tongues of flame licking up from each tile of the splash
      for dy = -1, 1 do
        for dx = -1, 1 do
          local fx = cx + dx * TS + ((dx * 7 + dy * 13) % 9 - 4) * 2
          local fy = cy + dy * TS - k * TS * 0.6 + 8
          local sz = math.floor(14 * (1 - k)) + 2
          love.graphics.setColor(col((dx + dy) % 2 == 0 and "y" or "R", a))
          love.graphics.rectangle("fill", fx - sz / 2, fy - sz, sz, sz * 2)
        end
      end
    end
  end
  love.graphics.setColor(1, 1, 1)
  for _, m in ipairs(R.missiles) do
    local k = m.t / m.dur
    local x = (m.sx + (m.x - m.sx) * k - 0.5) * TS
    local y = (m.sy + (m.y - m.sy) * k - 0.5) * TS - math.sin(k * math.pi) * TS * 0.35
    local q = R.quads[m.sprite]
    if q then love.graphics.draw(R.atlas, q, math.floor(x + 0.5), math.floor(y + 0.5), m.t * m.spin, R.SCALE, R.SCALE, 8, 8) end
  end
end

---------------------------------------------------------------------------
-- helpers
---------------------------------------------------------------------------

local function sprite(name, x, y, scale)
  scale = scale or R.SCALE
  local q = R.quads[name]
  if q then love.graphics.draw(R.atlas, q, x, y, 0, scale, scale) end
end

-- Draws a creature's sprite again, added on top, while it is flashing from a hit.
local function drawFlash(e, name, x, y, scale)
  local v = R.vis[e]
  if not v or v.flash <= 0 then return end
  love.graphics.setBlendMode("add")
  love.graphics.setColor(1, 1, 1, 0.85 * v.flash / R.FLASH_TIME)
  sprite(name, x, y, scale)
  sprite(name, x, y, scale)
  love.graphics.setBlendMode("alpha")
  love.graphics.setColor(1, 1, 1)
end

local function drawSparks()
  for _, s in ipairs(R.sparks) do
    local a = 1 - (s.age / s.life) ^ 2
    local w = s.size
    if s.size > 4 then w = math.max(2, math.floor(math.abs(math.cos(s.spin + s.age * 9)) * s.size + 0.5)) end
    love.graphics.setColor(col(s.c, a))
    love.graphics.rectangle("fill", math.floor(s.x - w / 2), math.floor(s.y - s.size / 2), w, s.size)
  end
end


-- Small icons in the top-right corner of a tile for whatever is afflicting e (hero or monster).
local iconRows = {}
function R.drawStatusIcons(e, x, y)
  local list = Status.list(e, iconRows)
  for k, st in ipairs(list) do
    local bob = math.floor(math.sin(R.time * 5 + k) * 1.5)
    love.graphics.setColor(1, 1, 1)
    sprite(st.def.icon, x + R.TS - 18, y - 2 + (k - 1) * 18 + bob, 1.25)
  end
end

local function shadowText(text, font, x, y, limit, align, c)
  love.graphics.setFont(font)
  love.graphics.setColor(0, 0, 0, 0.8)
  love.graphics.printf(text, x + 2, y + 2, limit, align)
  love.graphics.setColor(c and { col(c) } or { 1, 1, 1 })
  love.graphics.printf(text, x, y, limit, align)
end

local function panel(x, y, w, h, border)
  love.graphics.setColor(col("k", 0.94))
  love.graphics.rectangle("fill", x, y, w, h, 6, 6)
  love.graphics.setLineWidth(3)
  love.graphics.setColor(col(border or "g"))
  love.graphics.rectangle("line", x, y, w, h, 6, 6)
  love.graphics.setLineWidth(1)
end

local function bar(x, y, w, h, frac, fg, bg)
  love.graphics.setColor(col(bg or "k"))
  love.graphics.rectangle("fill", x, y, w, h, 3, 3)
  love.graphics.setColor(col(fg))
  love.graphics.rectangle("fill", x + 2, y + 2, math.max(0, (w - 4) * math.max(0, math.min(1, frac))), h - 4, 2, 2)
end

function R.formatViewers(n)
  if n >= 1000000 then return ("%.2fM"):format(n / 1000000) end
  if n >= 10000 then return ("%.1fK"):format(n / 1000) end
  if n >= 1000 then return ("%.2fK"):format(n / 1000) end
  return tostring(n)
end

-- Turns until an eel (or a wave) goes off, over the monster's shoulder.
function R.drawCharge(m, x, y)
  love.graphics.setFont(R.font.med)
  love.graphics.setColor(0, 0, 0, 0.8)
  love.graphics.print(tostring(m.charge), x + R.TS - 12, y - 14)
  love.graphics.setColor(col("y"))
  love.graphics.print(tostring(m.charge), x + R.TS - 14, y - 16)
end

R.BOSS_MOVE_TEXT = { summon = "GOBLINS!", charge = "CHARGE!", shout = "WAIL!" }

-- tiles: a theme's sprite names (Themes.list[n].tiles); the cellars' when left out
local function floorVariant(x, y, tiles)
  tiles = tiles or Themes.list[1].tiles
  return ((x * 7 + y * 13 + x * y) % 11 == 0) and tiles.floor2 or tiles.floor
end

---------------------------------------------------------------------------
-- world
---------------------------------------------------------------------------

local NONE = {}
local ALTAR_RING = {}   -- the ring round the Thirsty Stone, by place in the 3 x 3 (the stone is on 5)
for i = 1, 9 do ALTAR_RING[i] = i ~= 5 and ("altar_ring" .. i) or false end

function R.drawWorld(game)
  local map, p = game.map, game.player
  local TS = R.TS
  R.clip(0, R.TOP, R.W, R.VIEW_H)
  love.graphics.push()
  local sx, sy = R.shakeOffset()
  love.graphics.translate(-math.floor(R.cam.x) + sx, R.TOP - math.floor(R.cam.y) + sy)

  local x0 = math.max(1, math.floor(R.cam.x / TS) + 1)
  local y0 = math.max(1, math.floor(R.cam.y / TS) + 1)
  local x1 = math.min(map.w, x0 + math.ceil(R.W / TS) + 1)
  local y1 = math.min(map.h, y0 + math.ceil(R.VIEW_H / TS) + 1)

  local tiles = Themes.forDepth(game.depth).tiles
  local vault, arms, altar, tap = game.vault, game.armoury, game.altar, game:taproom()
  for y = y0, y1 do
    for x = x0, x1 do
      local i = map:idx(x, y)
      if map.seen[i] then
        local t = map.tiles[i]
        local name
        if t == T.WALL then
          name = (map:get(x, y + 1) == T.WALL) and tiles.wall_top or tiles.wall
        elseif t == T.STAIRS then name = game.stairsSealed and tiles.grate or tiles.stairs
        elseif t == T.DOOR then name = (arms and arms.doors[i]) and tiles.door_arms or tiles.door
        elseif t == T.OPEN_DOOR then
          name = (vault and vault.x == x and vault.y == y) and tiles.door_unlocked or tiles.door_open
        elseif t == T.LOCKED then name = tiles.door_locked
        elseif vault and x >= vault.x1 and x <= vault.x2 and y >= vault.y1 and y <= vault.y2 then name = "floor_vault"
        elseif tap and x >= tap.x and x < tap.x + tap.w and y >= tap.y and y < tap.y + tap.h then name = "floor_boards"
        else name = floorVariant(x, y, tiles) end
        if map.visible[i] then
          love.graphics.setColor(1, 1, 1)
        else
          love.graphics.setColor(0.36, 0.38, 0.52)
        end
        sprite(name, (x - 1) * TS, (y - 1) * TS)
        -- the Thirsty Stone: a ring cut in the floor round it, candles along the back wall
        if altar then
          local ar = altar.room
          local rx, ry = x - altar.x, y - altar.y
          if rx >= -1 and rx <= 1 and ry >= -1 and ry <= 1 then
            local ring = ALTAR_RING[ry * 3 + rx + 5]
            if ring then sprite(ring, (x - 1) * TS, (y - 1) * TS) end
          elseif t == T.WALL and y == ar.y - 1 and x >= ar.x and x < ar.x + ar.w and (x - ar.x) % 2 == 0
              and map.seen[i + map.w] then
            sprite("candles", (x - 1) * TS, (y - 1) * TS)
            if map.visible[i] then
              love.graphics.setColor(col("y", 0.06 + 0.03 * math.sin(R.time * 7 + x * 2)))
              love.graphics.circle("fill", (x - 0.5) * TS, (y - 0.62) * TS, TS * 0.7)
              love.graphics.circle("fill", (x - 0.5) * TS, (y - 0.62) * TS, TS * 0.45)
            end
          end
        end
        -- the Landlord's back wall: his sign in the middle, shelves and kegs either side
        if tap and t == T.WALL and y == tap.y - 1 and x >= tap.x and x < tap.x + tap.w and map.seen[i + map.w] then
          local off = x - (tap.x + math.floor(tap.w / 2))
          sprite(off == 0 and "bar_sign" or (off % 2 == 0 and "bar_keg" or "bar_shelf"), (x - 1) * TS, (y - 1) * TS)
        end
        -- an armoury's racks hang along its back wall (once you've seen the floor in front of them)
        if t == T.WALL and arms and map.seen[i + map.w] and y == arms.y - 1 and x >= arms.x and x < arms.x + arms.w and (x - arms.x) % 2 == 0 then
          sprite((x - arms.x) % 4 == 0 and "rack_swords" or "rack_shield", (x - 1) * TS, (y - 1) * TS)
        end
        if t == T.STAIRS and map.visible[i] then
          local a = 0.18 + 0.12 * math.sin(R.time * 4)
          love.graphics.setColor(col(game.stairsSealed and "r" or "y", a))
          love.graphics.rectangle("fill", (x - 1) * TS, (y - 1) * TS, TS, TS)
        end
      end
    end
  end

  -- the wayside shrine, in the wall where you arrived; lit, and with its god's sign over it, if you took a blessing
  local st = game.stone
  if st and map:isSeen(st.x, st.y) then
    local vis = map:isVisible(st.x, st.y)
    local px, py = (st.x - 1) * TS, (st.y - 1) * TS
    if vis then love.graphics.setColor(1, 1, 1) else love.graphics.setColor(0.36, 0.38, 0.52) end
    sprite("shrine", px, py)
    if vis and st.god then
      love.graphics.setColor(col("C", 0.07 + 0.04 * math.sin(R.time * 2)))
      love.graphics.circle("fill", px + TS / 2, py + TS / 2, TS * 0.95)
      love.graphics.circle("fill", px + TS / 2, py + TS / 2, TS * 0.6)
      love.graphics.setColor(1, 1, 1)
      sprite("god_" .. st.god, px + TS / 2 - 16, py - 34 + math.floor(math.sin(R.time * 2) * 3), 2)
    end
  end

  -- traps you've found stay marked, like the walls (dim when out of view)
  for _, t in ipairs(game.traps or {}) do
    if t.found and t.x >= x0 and t.x <= x1 and t.y >= y0 and t.y <= y1 and map:isSeen(t.x, t.y) then
      if map:isVisible(t.x, t.y) then love.graphics.setColor(1, 1, 1) else love.graphics.setColor(0.36, 0.38, 0.52) end
      sprite(Traps.defs[t.id].sprite, (t.x - 1) * TS, (t.y - 1) * TS)
    end
  end

  -- the Landlord's tables and stools, remembered like the walls (flat on the floor once he's been through one)
  for _, f in ipairs(game.furniture or NONE) do
    if map:isSeen(f.x, f.y) then
      if map:isVisible(f.x, f.y) then love.graphics.setColor(1, 1, 1) else love.graphics.setColor(0.36, 0.38, 0.52) end
      sprite(f.broken and "bar_wreck" or Taproom.defs[f.id].sprite, (f.x - 1) * TS, (f.y - 1) * TS)
    end
  end

  -- the standing stones round the Washerwoman's ford: each on a bit of floor (the map has them as wall)
  for _, s in ipairs(game.menhirs or NONE) do
    if map:isSeen(s.x, s.y) then
      if map:isVisible(s.x, s.y) then love.graphics.setColor(1, 1, 1) else love.graphics.setColor(0.36, 0.38, 0.52) end
      local px, py = (s.x - 1) * TS, (s.y - 1) * TS
      sprite(floorVariant(s.x, s.y, tiles), px, py)
      if s.broken then sprite("menhir_rubble", px, py)
      else sprite(Menhirs.SPRITE, px - 3, py - 9, R.SCALE * 1.125) end
    end
  end

  -- items (only where currently visible)
  love.graphics.setColor(1, 1, 1)
  for _, it in ipairs(game.items) do
    if map:isVisible(it.x, it.y) and not R.inFlight(it) then
      local bob = math.floor(math.sin(R.time * 3 + it.x) * 2)
      if it.pick then
        -- one of three in a vault: a ring of light under each
        love.graphics.setColor(col("y", 0.30 + 0.12 * math.sin(R.time * 3 + it.x + it.y)))
        love.graphics.ellipse("fill", (it.x - 0.5) * TS, it.y * TS - 6, TS * 0.48, TS * 0.18)
        love.graphics.setColor(1, 1, 1)
      end
      sprite(it.sprite, (it.x - 1) * TS, (it.y - 1) * TS + bob)
      if isBetter(game, it) then
        betterMark(it.x * TS - 10, it.y * TS - 12 + bob)
        love.graphics.setColor(1, 1, 1)
      end
    end
  end

  -- the merchant stays put, so she's remembered like the walls (dim when out of view)
  local mc = game.merchant
  if mc and map:isSeen(mc.x, mc.y) then
    local vis = map:isVisible(mc.x, mc.y)
    -- her rug, spread a little over the tiles either side (flat: you can walk on it)
    if vis then love.graphics.setColor(1, 1, 1) else love.graphics.setColor(0.36, 0.38, 0.52) end
    sprite("gannet_rug", (mc.x - 0.5) * TS - 40, mc.y * TS - 70, 5)
    if vis then
      love.graphics.setColor(col("m", 0.22 + 0.08 * math.sin(R.time * 2)))
      love.graphics.ellipse("fill", (mc.x - 0.5) * TS, mc.y * TS - 6, TS * 0.5, TS * 0.18)
      love.graphics.setColor(1, 1, 1)
    else
      love.graphics.setColor(0.36, 0.38, 0.52)
    end
    sprite("merchant", (mc.x - 1) * TS, (mc.y - 1) * TS)
  end

  -- the Thirsty Stone, likewise (a red glow until it has had its fill)
  local al = game.altar
  if al and map:isSeen(al.x, al.y) then
    local full = al.drinks >= Altar.DRINKS
    local vis = map:isVisible(al.x, al.y)
    if vis then love.graphics.setColor(1, 1, 1) else love.graphics.setColor(0.36, 0.38, 0.52) end
    sprite(full and "altar_full" or "altar", (al.x - 1) * TS, (al.y - 1) * TS)
    if vis and not full then
      love.graphics.setColor(col("R", 0.07 + 0.05 * math.sin(R.time * 3)))
      love.graphics.circle("fill", (al.x - 0.5) * TS, (al.y - 0.5) * TS, TS * 0.95)
      love.graphics.circle("fill", (al.x - 0.5) * TS, (al.y - 0.5) * TS, TS * 0.65)
    end
  end

  -- spore drifts: what you can see of each cloud (it's gone from the map the moment you look away)
  for _, d in ipairs(game.drifts or NONE) do
    for i, far in pairs(d.zone) do
      if map.visible[i] then
        local zx, zy = map:xy(i)
        local sway = math.floor(math.sin(R.time * 1.3 + i) * 4)
        love.graphics.setColor(1, 1, 1, (far >= 2 and 0.20 or 0.27) + 0.05 * math.sin(R.time * 2 + i * 1.7))
        -- (each puff half as big again as its tile, so they run together)
        sprite(i % 2 == 0 and "drift_puff" or "drift_puff2", (zx - 1) * TS - 16 + sway, (zy - 1) * TS - 16, 5)
      end
    end
  end

  -- a crackling eel, a rearing Kelpie, the Ferryman's pole, a leaping Toad King or the Washerwoman drawing breath: every tile its shock will reach, brighter as the moment gets near
  for _, m in ipairs(game.monsters) do
    if m.charge and m.zone and (m.def.keen or map:isVisible(m.x, m.y)) then
      local soon = m.charge <= 1
      local a = (soon and 0.42 or 0.26) + 0.12 * math.sin(R.time * (soon and 16 or 8))
      for i in pairs(m.zone) do
        if map.visible[i] then
          local zx, zy = map:xy(i)
          love.graphics.setColor(col("C", a))
          love.graphics.rectangle("fill", (zx - 1) * TS + 2, (zy - 1) * TS + 2, TS - 4, TS - 4, 4, 4)
        end
      end
    end
  end

  -- the Toad King's shadow, growing on the spot he's about to come down on
  for _, m in ipairs(game.monsters) do
    if m.leap and map.visible[map:idx(m.leap.x, m.leap.y)] then
      local grow = m.charge <= 1 and 1.15 or 0.75
      love.graphics.setColor(col("k", 0.6))
      love.graphics.ellipse("fill", (m.leap.x - 0.5) * TS, (m.leap.y - 0.5) * TS + 6, TS * 0.65 * grow, TS * 0.4 * grow)
    end
  end

  -- monsters: bosses first so the neighbours their big sprite spills onto stay readable
  for _, m in ipairs(game.monsters) do
    if m.boss and not m.sunk and map:isVisible(m.x, m.y) then
      -- bosses: a pulsing spotlight on the floor and a sprite half again as big,
      -- standing on its own tile and spilling a little over the neighbours
      local bx, by = R.drawPos(m)
      local a = 0.25 + 0.15 * math.sin(R.time * 3)
      love.graphics.setColor(col("y", a))
      love.graphics.ellipse("fill", bx + TS / 2, by + TS - 6, TS * 0.62, TS * 0.22)
      love.graphics.setColor(1, 1, 1)
      local s = R.SCALE * 1.5
      sprite(m.sprite, bx + TS / 2 - 8 * s, by + TS - 16 * s, s)
      drawFlash(m, m.sprite, bx + TS / 2 - 8 * s, by + TS - 16 * s, s)
      if m.charge then R.drawCharge(m, bx + TS * 0.25, by - TS * 0.4) end
      if m.dazed then
        -- winded or picking out splinters: stars going round its head
        love.graphics.setColor(1, 1, 1)
        for k = 0, 1 do
          local ang = R.time * 3 + k * math.pi
          sprite("st_stun", bx + TS / 2 - 16 + math.cos(ang) * 22, by - TS * 0.55 + math.sin(ang) * 7, 2)
        end
      end
    end
  end
  for _, m in ipairs(game.monsters) do
    if m.sunk then
      -- under the water: ripples, and nothing else to go on
      if map:isVisible(m.x, m.y) then
        local mx, my = R.drawPos(m)
        love.graphics.setColor(1, 1, 1)
        sprite(math.floor(R.time * 2.5 + m.x) % 2 == 0 and "ripples" or "ripples2", mx, my)
      end
    elseif not m.boss and map:isVisible(m.x, m.y) then
      local mx, my = R.drawPos(m)
      love.graphics.setColor(1, 1, 1)
      sprite(m.sprite, mx, my)
      drawFlash(m, m.sprite, mx, my)
      if m.heap then
        -- a heap of bones: how many turns until it gets up again, twitching above it
        love.graphics.setFont(R.font.small)
        love.graphics.setColor(col("R", 0.9))
        love.graphics.print(tostring(m.heap), mx + TS - 14, my + 2 + math.floor(math.sin(R.time * 6) * 2))
      elseif m.hp < m.maxHp then
        bar(mx + 4, my - 6, TS - 8, 7, m.hp / m.maxHp, "r")
      end
      if m.charge then R.drawCharge(m, mx, my) end
      if m.status then R.drawStatusIcons(m, mx, my) end
      if m.loot then
        -- a thief holds your stolen thing up for all to see
        love.graphics.setColor(1, 1, 1)
        sprite(m.loot.sprite, mx + TS / 2 - 16, my - 36 + math.floor(math.sin(R.time * 8) * 2), 2)
      end
      if m.vaultKey then
        -- the keeper of the vault: its key swings above its head
        love.graphics.setColor(1, 1, 1)
        sprite("vault_key", mx + TS / 2 - 16, my - 36 + math.floor(math.sin(R.time * 4) * 2), 2)
      end
      if m.captain then
        -- a guard captain wears a medal, and it swings
        love.graphics.setColor(1, 1, 1)
        sprite("medal", mx + TS / 2 - 16, my - 34 + math.floor(math.sin(R.time * 4) * 2), 2)
      elseif m.dicing then
        -- a die, thrown up and caught
        local dy = my - 14 - math.abs(math.sin(R.time * 4 + m.x)) * 12
        love.graphics.setColor(col("k"))
        love.graphics.rectangle("fill", mx + TS / 2 - 9, dy - 9, 18, 18, 3, 3)
        love.graphics.setColor(col("w"))
        love.graphics.rectangle("fill", mx + TS / 2 - 7, dy - 7, 14, 14, 2, 2)
        love.graphics.setColor(col("r"))
        for n = -1, 1 do love.graphics.rectangle("fill", mx + TS / 2 - 1.5 + n * 4, dy - 1.5 + n * 4, 3, 3) end
      end
      if not m.awake and not m.statue then
        love.graphics.setFont(R.font.small)
        love.graphics.setColor(col("G", 0.8))
        love.graphics.print("z", mx + TS - 12, my - 4 + math.sin(R.time * 2) * 3)
      end
    end
  end

  -- player
  love.graphics.setColor(1, 1, 1)
  if not game.dead then
    local px, py = R.drawPos(p)
    sprite("player", px, py)
    if p.status then R.drawStatusIcons(p, px, py) end
  end

  -- floating numbers
  love.graphics.setFont(R.font.med)
  R.drawMissiles()
  for _, f in ipairs(R.floaters) do
    if f.t >= 0 then     -- (a thrown thing's number waits for it to land)
      local life = f.life or 0.9
      local a = 1 - (f.t / life) ^ 2
      local fx = (f.x - 0.5) * TS
      local fy = (f.y - 1) * TS - f.t * 40
      love.graphics.setColor(0, 0, 0, a * 0.8)
      love.graphics.printf(f.text, fx - 98, fy + 2, 200, "center")
      love.graphics.setColor(col(f.c, a))
      love.graphics.printf(f.text, fx - 100, fy, 200, "center")
    end
  end

  love.graphics.pop()
  love.graphics.setScissor()

  -- low health vignette
  if not game.dead and p.hp <= p.maxHp * 0.25 then
    local a = 0.25 + 0.15 * math.sin(R.time * 5)
    love.graphics.setColor(col("r", a))
    love.graphics.setLineWidth(18)
    love.graphics.rectangle("line", 9, R.TOP + 9, R.W - 18, R.VIEW_H - 18)
    love.graphics.setLineWidth(1)
  end
end

---------------------------------------------------------------------------
-- HUD
---------------------------------------------------------------------------

local statusRows = {}

function R.drawHUD(game)
  local p = game.player
  love.graphics.setColor(col("k"))
  love.graphics.rectangle("fill", 0, 0, R.W, R.TOP)
  love.graphics.setColor(col("K"))
  love.graphics.rectangle("fill", 0, R.TOP - 3, R.W, 3)

  love.graphics.setFont(R.font.body)
  -- HP
  love.graphics.setColor(col("G"))
  love.graphics.print("HP", 16, 12)
  local hpc = (p.hp <= p.maxHp * 0.25) and "r" or "e"
  bar(52, 12, 200, 24, p.hp / p.maxHp, hpc, "K")
  love.graphics.setColor(1, 1, 1)
  love.graphics.printf(math.max(0, p.hp) .. " / " .. p.maxHp, 52, 13, 200, "center")

  -- level + xp
  love.graphics.setColor(col("G"))
  love.graphics.print("LV " .. p.level, 274, 12)
  bar(340, 18, 110, 12, p.xp / p.xpNext, "c", "K")

  -- the Duellist's rhythm: a pip lights for each hit in a row; the last one finds the opening
  local groove = game:bgMod("groove")
  if groove > 0 then
    local n = p.groove or 0
    for k = 1, groove do
      if k <= n then love.graphics.setColor(1, 1, 1)
      elseif k == groove then love.graphics.setColor(col("y", 0.8))
      else love.graphics.setColor(1, 1, 1, 0.28) end
      sprite("pip", 458 + (k - 1) * 27, 10, 1.5)
    end
  end

  -- floor
  shadowText("FLOOR " .. game.depth, R.font.med, 0, 7, R.W, "center", "w")

  -- timer
  local tc, ttxt
  if game.overtime then
    tc, ttxt = "r", "DARKNESS"
  else
    tc = game.floorTimer <= 50 and "R" or "G"
    ttxt = "TORCH " .. game.floorTimer
  end
  love.graphics.setFont(R.font.body)
  love.graphics.setColor(col(tc))
  love.graphics.printf(ttxt, 760, 12, 160, "left")

  -- renown (how famous the ballad is making you)
  local renown = R.formatViewers(game.viewers)
  local rw = R.font.body:getWidth(renown)
  love.graphics.setColor(col("y"))
  love.graphics.printf(renown, 1060, 12, 208, "right")
  love.graphics.setColor(col("G"))
  love.graphics.printf("RENOWN", 868, 12, 400 - rw - 10, "right")

  -- buffs under the bar, top-left of the map
  local by = R.TOP + 8
  love.graphics.setFont(R.font.body)
  if p.buffs.courage then
    shadowText("COURAGE " .. p.buffs.courage.turns, R.font.body, 16, by, 300, "left", "y")
    by = by + 26
  end
  -- status effects: an icon each, with the turns left
  for _, st in ipairs(Status.list(p, statusRows)) do
    love.graphics.setColor(1, 1, 1)
    sprite(st.def.icon, 14, by - 4, 2)
    local text = st.id == "stun" and st.def.short or (st.def.short .. " " .. st.turns)
    shadowText(text, R.font.body, 52, by, 300, "left", st.def.colour)
    by = by + 34
  end
  if game.vault and game.vault.hasKey then
    love.graphics.setColor(1, 1, 1)
    sprite("vault_key", 12, by - 6, 2)
    shadowText("VAULT KEY", R.font.body, 52, by, 300, "left", "y")
    by = by + 34
  end
  local omen = game.omen and Omens.byId[game.omen.id]
  if omen then
    shadowText(omen.name:upper() .. "  " .. game.omen.turns, R.font.body, 16, by, 600, "left", omen.colour)
    shadowText(omen.short, R.font.body, 16, by + 24, 600, "left", "G")
  end

  R.drawBlessings(game)
  R.drawBossBar(game)
end

-- Shrine blessings taken, top-right under the minimap (or in its place when it's hidden).
function R.drawBlessings(game)
  local bl = game.blessings
  if not bl or #bl == 0 or R.packOpen then return end   -- (their names would stick out from behind the pack)
  local ry = R.TOP + (R.showMinimap and (R.MINIMAP_H + 36) or 14)
  for _, id in ipairs(bl) do
    local d = Blessings.byId[id]
    if d then
      love.graphics.setColor(1, 1, 1)
      sprite("god_" .. id, R.W - 46, ry - 4, 2)
      shadowText(d.name, R.font.body, R.W - 424, ry, 368, "right", "C")
      ry = ry + 36
    end
  end
end

-- The stat changes a blessing would make, as { label, from, to } rows.
local function blessingPreview(game, d)
  local out = {}
  if d.stats then
    for _, name in ipairs(Game.STATS) do
      local delta = d.stats[name]
      if delta then
        local now = game:stat(name)
        out[#out + 1] = { Game.STAT_LABELS[name], now, now + delta, delta > 0 }
      end
    end
  end
  table.sort(out, function(a, b) return a[4] and not b[4] end)   -- the gift before the price
  return out
end

-- The shrine: three blessings as cards, plus walking on by. sel: 1-3 a card, n + 1 walk past.
function R.drawShrine(game, sel, labels)
  local sh = game.shrine
  if not sh then return end
  love.graphics.setColor(0, 0, 0, 0.78)
  love.graphics.rectangle("fill", 0, 0, R.W, R.H)
  love.graphics.setColor(1, 1, 1)
  shadowText("A WAYSIDE SHRINE", R.font.big, 0, 54, R.W, "center", "y")
  shadowText("Three old gods want a word. Every gift has a price.", R.font.body, 0, 108, R.W, "center", "G")
  love.graphics.setColor(1, 1, 1)
  sprite("shrine", R.W / 2 - 340, 62, 4)
  sprite("shrine", R.W / 2 + 276, 62, 4)
  local n = #sh.offer
  local cw, ch, gap = 372, 380, 26
  local x0 = (R.W - (n * cw + (n - 1) * gap)) / 2
  local top = 152
  for i, id in ipairs(sh.offer) do
    local d = Blessings.byId[id]
    local x = x0 + (i - 1) * (cw + gap)
    local on = (sel == i)
    panel(x, top, cw, ch, on and "y" or "K")
    if on then
      love.graphics.setColor(col("y", 0.10))
      love.graphics.rectangle("fill", x + 3, top + 3, cw - 6, ch - 6)
    end
    -- the god, dimmed until you look their way
    local lit = on and 1 or 0.7
    love.graphics.setColor(lit, lit, lit)
    sprite("god_" .. id, x + cw / 2 - 48, top + 18, 6)
    local y = top + 112
    love.graphics.setFont(R.font.small)
    love.graphics.setColor(col("G"))
    love.graphics.printf("from " .. d.god, x + 16, y + 16, cw - 32, "center")
    love.graphics.setFont(R.font.med)
    love.graphics.setColor(on and { 1, 1, 1 } or { col("w", 0.85) })
    love.graphics.printf(d.name, x + 12, y + 42, cw - 24, "center")
    love.graphics.setFont(R.font.body)
    love.graphics.setColor(col("G"))
    love.graphics.print("Gift", x + 20, y + 94)
    love.graphics.print("Price", x + 20, y + 152)
    love.graphics.setColor(col("l"))
    love.graphics.printf(d.boon, x + 92, y + 94, cw - 112, "left")
    love.graphics.setColor(col("R"))
    love.graphics.printf(d.catch, x + 92, y + 152, cw - 112, "left")
    -- what it does to the stat sheet, in numbers
    local rows = blessingPreview(game, d)
    local py = y + (#rows > 2 and 184 or 206)
    for _, row in ipairs(rows) do
      local fmt = (row[1] == "Crit") and "%s  %d%% > %d%%" or "%s  %d > %d"
      love.graphics.setColor(col(row[4] and "l" or "R"))
      love.graphics.printf(fmt:format(row[1], row[2], row[3]), x + 20, py, cw - 40, "center")
      py = py + 26
    end
  end
  -- walk on by
  local wy = top + ch + 26
  local ww = 320
  local wx = (R.W - ww) / 2
  if sel == n + 1 then
    love.graphics.setColor(col("b"))
    love.graphics.rectangle("fill", wx, wy - 6, ww, 44, 4, 4)
  end
  love.graphics.setFont(R.font.med)
  love.graphics.setColor(sel == n + 1 and { 1, 1, 1 } or { col("G") })
  love.graphics.printf("Walk on by", wx, wy, ww, "center")
  shadowText(labels.move .. ": choose      " .. labels.a .. ": accept", R.font.body, 0, wy + 58, R.W, "center", "y")
end

-- A level up: three perks as cards. sel: 1-3.
function R.drawPerks(game, sel, labels)
  local po = game.perkOffer
  if not po then return end
  love.graphics.setColor(0, 0, 0, 0.78)
  love.graphics.rectangle("fill", 0, 0, R.W, R.H)
  shadowText("LEVEL " .. (po.level or game.player.level), R.font.big, 0, 74, R.W, "center", "l")
  shadowText("Pick a knack. Pell will claim he taught you it.", R.font.body, 0, 134, R.W, "center", "G")
  local counts = Perks.counts(game.perks)
  local n = #po.offer
  local cw, ch, gap = 372, 300, 26
  local x0 = (R.W - (n * cw + (n - 1) * gap)) / 2
  local y = 188
  for i, id in ipairs(po.offer) do
    local d = Perks.byId[id]
    local x = x0 + (i - 1) * (cw + gap)
    local on = (sel == i)
    panel(x, y, cw, ch, on and "l" or "K")
    if on then
      love.graphics.setColor(col("l", 0.08))
      love.graphics.rectangle("fill", x + 3, y + 3, cw - 6, ch - 6)
    end
    love.graphics.setFont(R.font.med)
    love.graphics.setColor(on and { 1, 1, 1 } or { col("w", 0.85) })
    love.graphics.printf(d.name, x + 12, y + 22, cw - 24, "center")
    love.graphics.setFont(R.font.body)
    love.graphics.setColor(col("l"))
    love.graphics.printf(d.text, x + 20, y + 76, cw - 40, "center")
    love.graphics.setColor(col("C"))
    love.graphics.printf(d.flavour, x + 24, y + 134, cw - 48, "center")
    -- what it does to the stat sheet, in numbers
    local py = y + 214
    for _, row in ipairs(blessingPreview(game, d)) do
      local fmt = (row[1] == "Crit") and "%s  %d%% > %d%%" or "%s  %d > %d"
      love.graphics.setColor(col(row[4] and "l" or "R"))
      love.graphics.printf(fmt:format(row[1], row[2], row[3]), x + 20, py, cw - 40, "center")
      py = py + 28
    end
    if (counts[id] or 0) > 0 then
      love.graphics.setColor(col("G"))
      local n = counts[id]
      love.graphics.printf(n == 1 and "Taken once already" or ("Taken %d times already"):format(n),
        x + 20, y + ch - 40, cw - 40, "center")
    end
  end
  local more = (game.perkPending or 0) > 0 and ("      (" .. game.perkPending .. " more to come)") or ""
  shadowText(labels.move .. ": choose      " .. labels.a .. ": take it" .. more, R.font.body, 0, y + ch + 30, R.W, "center", "y")
end

-- Big HP bar across the top of the play view while the floor boss is in view.
function R.drawBossBar(game)
  local b = game.boss
  if not b or b.hp <= 0 then return end
  -- (hidden from the Washerwoman you can still hear her breathing in, so the count stays up)
  local vis, keening = game.map:isVisible(b.x, b.y), b.charge and b.def.keen
  if not vis and not keening then return end
  local w, h = 560, 58
  local x, y = (R.W - w) / 2, R.TOP + 8
  -- keep the bar on the opposite side of the screen from the boss so it never hides it
  local bossY = ((vis and b.y or game.player.y) - 0.5) * R.TS + R.TOP - math.floor(R.cam.y)
  if bossY < R.TOP + R.VIEW_H / 2 then y = R.H - R.BOTTOM - h - 8 end
  love.graphics.setColor(col("k", 0.85))
  love.graphics.rectangle("fill", x, y, w, h, 6, 6)
  love.graphics.setLineWidth(2)
  love.graphics.setColor(col("r"))
  love.graphics.rectangle("line", x, y, w, h, 6, 6)
  love.graphics.setLineWidth(1)
  shadowText(keening and ("%s: KEENS IN %d"):format(b.name:upper(), b.charge) or b.name:upper(), R.font.body, x, y + 4, w, "center", keening and "R" or "y")
  bar(x + 16, y + 32, w - 32, 18, b.hp / b.maxHp, "r", "K")
  -- notches where he changes tactics
  local phases = b.def.phases
  for i = 2, phases and #phases or 0 do
    love.graphics.setColor(col("y"))
    love.graphics.rectangle("fill", x + 16 + math.floor((w - 32) * phases[i].below), y + 29, 3, 24)
  end
  love.graphics.setFont(R.font.small)
  love.graphics.setColor(1, 1, 1)
  love.graphics.printf(math.max(0, b.hp) .. " / " .. b.maxHp, x + 16, y + 32, w - 32, "center")
end

function R.drawLog(game, lines)
  lines = lines or 4
  local y0 = R.H - R.BOTTOM
  love.graphics.setColor(col("k"))
  love.graphics.rectangle("fill", 0, y0, R.W, R.BOTTOM)
  love.graphics.setColor(col("K"))
  love.graphics.rectangle("fill", 0, y0, R.W, 3)
  local font = R.font.small
  love.graphics.setFont(font)
  local lineH = 21
  -- draw newest at the bottom, working upwards, respecting wrapped lines
  local y = R.H - 8
  local n = #game.log
  for i = n, math.max(1, n - lines + 1), -1 do
    local m = game.log[i]
    local _, wrapped = font:getWrap(m.text, R.W - 32)
    local h = #wrapped * lineH
    if y - h < y0 + 6 then break end
    y = y - h
    local age = game.turn - m.turn
    local a = (i == n or age <= 1) and 1 or 0.6
    love.graphics.setColor(col(R.LOG_COLOURS[m.kind] or "G", a))
    love.graphics.printf(m.text, 16, y, R.W - 32, "left")
  end
end

function R.drawPopup()
  local pu = R.popup
  if pu then R.drawPopupPanel(pu) end
  drawSparks()
end

function R.drawPopupPanel(pu)
  local w = 700
  local x = (R.W - w) / 2
  -- tall enough for however many lines the feat text wraps to, plus the reward line
  local font = R.font.small
  local lh = font:getHeight()
  local _, lines = font:getWrap(pu.text, w - 32)
  local reward = pu.reward and ("Reward: " .. Items.tierName[pu.reward] .. " Chest") or nil
  local h = 72 + (#lines + (reward and 1 or 0)) * lh + 12
  local slide = math.min(1, pu.t * 5)
  if pu.t > 2.9 then slide = math.max(0, 1 - (pu.t - 2.9) * 4) end
  local y = R.TOP + 12 - (1 - slide) * (h + 40)
  local accent = pu.colour or "y"
  panel(x, y, w, h, accent)
  love.graphics.setFont(R.font.small)
  love.graphics.setColor(col(accent))
  love.graphics.printf(pu.omen and "OMEN" or "FEAT", x, y + 10, w, "center")
  love.graphics.setFont(R.font.med)
  love.graphics.setColor(1, 1, 1)
  love.graphics.printf(pu.title, x, y + 30, w, "center")
  love.graphics.setFont(font)
  love.graphics.setColor(col("G"))
  love.graphics.printf(pu.text, x + 16, y + 72, w - 32, "center")
  if reward then
    love.graphics.setColor(col("y"))
    love.graphics.printf(reward, x, y + 72 + #lines * lh, w, "center")
  end
end

---------------------------------------------------------------------------
-- overlays
---------------------------------------------------------------------------

local STAT_SHORT = { attack = "Atk", defence = "Def", accuracy = "Acc", evasion = "Eva", crit = "Crit", maxHp = "HP" }

-- An item's stats as "Def +2, Acc +1" (long: "Defence +2, Accuracy +1"), or "" if it has none.
local function statBits(it, long)
  local stats = Items.statsOf(it)
  local parts = {}
  for _, name in ipairs(Game.STATS) do
    local v = stats[name]
    if v and v ~= 0 then
      local label = long and Game.STAT_LABELS[name] or STAT_SHORT[name]
      parts[#parts + 1] = ("%s %+d%s"):format(label, v, name == "crit" and "%" or "")
    end
  end
  if it.def.stuns then parts[#parts + 1] = long and "Crits stun" or "Stuns" end
  return table.concat(parts, ", ")
end
R.statBits = statBits

local function itemLine(it, short)
  local d = it.def
  local name = it.name
  local bits = short and "" or statBits(it)
  if d.dmg and not short then
    local dmg = Items.dmgOf(it)
    bits = ("%d-%d"):format(dmg[1], dmg[2]) .. (bits ~= "" and (", " .. bits) or "")
  end
  if bits ~= "" then name = ("%s  (%s)"):format(name, bits) end
  if (it.count or 1) > 1 then name = name .. "   x" .. it.count end
  return name
end

-- The character sheet: every stat, and when `it` is gear, what equipping it would change
-- (green for better, red for worse). Tables reused so the pack screen allocates little per frame.
local sheetNow, sheetNew = {}, {}
local SHEET_ROWS = { { "attack", "defence" }, { "accuracy", "evasion" }, { "crit", "maxHp" } }

local function statValue(name, v)
  if name == "crit" then return v .. "%" end
  return tostring(v)
end

local function deltaText(d, suffix)
  if d == 0 then return nil end
  return ("%+d%s"):format(d, suffix or ""), d > 0 and "l" or "R"
end

function R.drawCharacterSheet(game, it, x, y, w)
  local p = game.player
  local now = game:statSheet(sheetNow)
  local new = it and game:previewEquip(it, sheetNew)
  love.graphics.setColor(col("g"))
  love.graphics.rectangle("fill", x, y, w, 2)
  shadowText(("HERO   Level %d   %d/%d xp"):format(p.level, p.xp, p.xpNext), R.font.body, x, y + 12, w, "left", "y")
  local font = R.font.body
  love.graphics.setFont(font)
  local rowH = 30
  local ry = y + 48
  -- damage across the whole row, with the new range if it changes
  love.graphics.setColor(col("G"))
  love.graphics.print("Damage", x, ry)
  love.graphics.setColor(col("w"))
  local dmg = ("%d-%d"):format(now.dmgLo, now.dmgHi)
  love.graphics.printf(dmg, x, ry, 150, "right")
  if new and (new.dmgLo ~= now.dmgLo or new.dmgHi ~= now.dmgHi) then
    local better = (new.dmgLo + new.dmgHi) - (now.dmgLo + now.dmgHi)
    love.graphics.setColor(col(better >= 0 and "l" or "R"))
    love.graphics.print(("> %d-%d"):format(new.dmgLo, new.dmgHi), x + 160, ry)
  end
  for _, pair in ipairs(SHEET_ROWS) do
    ry = ry + rowH
    for c, name in ipairs(pair) do
      local cx = x + (c - 1) * (w / 2 + 6)
      love.graphics.setColor(col("G"))
      love.graphics.print(Game.STAT_LABELS[name], cx, ry)
      love.graphics.setColor(col("w"))
      love.graphics.printf(statValue(name, now[name]), cx, ry, 150, "right")
      if new then
        local text, c2 = deltaText(new[name] - now[name], name == "crit" and "%" or nil)
        if text then
          love.graphics.setColor(col(c2))
          love.graphics.print(text, cx + 160, ry)
        end
      end
    end
  end
  return ry + rowH
end

R.INV_ROWS = 10

-- first visible row so that sel stays on screen
function R.inventoryScroll(sel, n)
  local rows = R.INV_ROWS
  if n <= rows then return 1 end
  local first = math.max(1, sel - math.floor(rows / 2))
  return math.min(first, n - rows + 1)
end

-- What each slot shows when nothing is worn there, as a dim outline.
local SLOT_GHOST = {
  weapon = "sword", armor = "jerkin", helmet = "cap", shield = "buckler", ring = "ring_blue", amulet = "amulet_red",
}

-- One box per equipment slot with what is worn there; the slot `hot` (the selected item's) is lit.
function R.drawSlots(game, x, y, hot)
  local p = game.player
  for i, slot in ipairs(Game.SLOTS) do
    local bx = x + (i - 1) * 68
    love.graphics.setColor(col("b", 0.6))
    love.graphics.rectangle("fill", bx, y, 56, 56, 4, 4)
    love.graphics.setLineWidth(slot == hot and 3 or 1)
    love.graphics.setColor(col(slot == hot and "y" or "g"))
    love.graphics.rectangle("line", bx, y, 56, 56, 4, 4)
    love.graphics.setLineWidth(1)
    local worn = p[slot]
    if worn then
      love.graphics.setColor(1, 1, 1)
      sprite(worn.sprite, bx + 4, y + 4, 3)
    else
      love.graphics.setColor(0.25, 0.3, 0.45, 0.5)
      sprite(SLOT_GHOST[slot], bx + 4, y + 4, 3)
    end
  end
end

function R.drawInventory(game, sel, labels)
  local p = game.player
  local inv = p.inventory
  local x, y, w, h = 140, 70, 1000, 580
  panel(x, y, w, h, "c")
  local total = game:inventoryCount()
  shadowText(("PACK   %d item%s"):format(total, total == 1 and "" or "s"), R.font.med, x + 24, y + 16, 500, "left", "w")

  local cur = inv[sel]
  R.drawSlots(game, x + 570, y + 14, cur and cur.def.slot)

  local listY = y + 76
  if #inv == 0 then
    love.graphics.setFont(R.font.body)
    love.graphics.setColor(col("g"))
    love.graphics.print("Your pack is empty. Even the moths have moved out.", x + 24, listY + 8)
  end
  local first = R.inventoryScroll(sel, #inv)
  local last = math.min(#inv, first + R.INV_ROWS - 1)
  local wearing = Bot.sheetValue(game:statSheet(sheetNow))
  for i = first, last do
    local it = inv[i]
    local ry = listY + (i - first) * 44
    if i == sel then
      love.graphics.setColor(col("b"))
      love.graphics.rectangle("fill", x + 16, ry, 520, 42, 4, 4)
      love.graphics.setColor(col("c"))
      love.graphics.rectangle("line", x + 16, ry, 520, 42, 4, 4)
    end
    love.graphics.setColor(1, 1, 1)
    sprite(it.sprite, x + 24, ry + 5, 2)
    -- a green arrow on gear that beats what you're wearing
    if it.def.slot and Bot.sheetValue(game:previewEquip(it, sheetNew)) - wearing > 0.01 then
      betterMark(x + 50, ry + 28)
    end
    love.graphics.setFont(R.font.body)
    local q = it.quality or 0
    if q ~= 0 then love.graphics.setColor(col(Items.qualityColour(it)))
    else love.graphics.setColor(i == sel and { 1, 1, 1 } or { col("G") }) end
    local line = itemLine(it)
    if R.font.body:getWidth(line) > 460 then line = itemLine(it, true) end   -- the panel has the stats
    love.graphics.print(line, x + 68, ry + 9)
  end
  -- scroll hints
  love.graphics.setFont(R.font.small)
  love.graphics.setColor(col("y"))
  if first > 1 then love.graphics.printf("more above", x + 16, listY - 22, 520, "right") end
  if last < #inv then love.graphics.printf("more below", x + 16, listY + R.INV_ROWS * 44 + 2, 520, "right") end

  local it = inv[sel]
  local dx = x + 570
  if it then
    love.graphics.setColor(1, 1, 1)
    sprite(it.sprite, dx, listY, 5)
    if (it.count or 1) > 1 then
      shadowText("x" .. it.count, R.font.body, dx, listY + 62, 80, "right", "w")
    end
    love.graphics.setFont(R.font.med)
    if (it.quality or 0) ~= 0 then love.graphics.setColor(col(Items.qualityColour(it))) end
    love.graphics.printf(it.name, dx + 96, listY + 22, 330, "left")
    love.graphics.setFont(R.font.body)
    local descY = listY + 100
    local slot = it.def.slot
    if slot then
      -- what this one actually does (quality included), then what it would replace
      local bits = statBits(it, true)
      if it.def.dmg then
        local dmg = Items.dmgOf(it)
        bits = ("Damage %d-%d"):format(dmg[1], dmg[2]) .. (bits ~= "" and (", " .. bits) or "")
      end
      love.graphics.setColor(col("w"))
      local _, wrapped = R.font.body:getWrap(bits, 400)
      love.graphics.printf(bits, dx, descY, 400, "left")
      descY = descY + #wrapped * R.font.body:getHeight() + 6
      local worn = p[slot]
      love.graphics.setColor(col("y"))
      local note
      if not worn then note = "Goes in your empty " .. Game.SLOT_LABELS[slot]:lower() .. " slot."
      elseif worn.def == it.def then note = "The same as the one you have on."
      else note = "Replaces your " .. worn.name .. "." end
      love.graphics.print(note, dx, descY)
      descY = descY + 30
    elseif Throwing.isThrowable(it) then
      local lo, hi = game:throwDamage(it.def)
      local sp = it.def.splash
      love.graphics.setColor(col("w"))
      love.graphics.print(sp and ("Thrown: burns %d-%d, splash %d-%d"):format(lo, hi, sp[1], sp[2])
        or ("Thrown: damage %d-%d, range %d"):format(lo, hi, it.def.range), dx, descY)
      love.graphics.setColor(col("y"))
      love.graphics.print(labels.a .. " to aim it at something in view.", dx, descY + 28)
      descY = descY + 62
    end
    love.graphics.setColor(col("G"))
    love.graphics.printf(it.def.desc, dx, descY, 400, "left")
  end

  -- character sheet, with what the selected item would change
  local after = R.drawCharacterSheet(game, it, dx, y + 300, 410)
  love.graphics.setFont(R.font.body)
  love.graphics.setColor(col("g"))
  love.graphics.print(("Kills %d   Turn %d   Feats %d/%d"):format(game.stats.kills, game.turn, #game.achievements.order, #Achievements.defs), dx, after + 6)
  -- the knacks picked at level ups, as many as fit on one line
  if #game.perks > 0 then
    local counts, order = Perks.counts(game.perks), {}
    for _, id in ipairs(game.perks) do
      if counts[id] then
        local name = Perks.byId[id].name
        order[#order + 1] = counts[id] > 1 and (name .. " x" .. counts[id]) or name
        counts[id] = nil
      end
    end
    local font, line = R.font.body, "Knacks: " .. order[1]
    for i = 2, #order do
      local try = line .. ", " .. order[i]
      if font:getWidth(try .. ", ...") > 410 and i < #order then line = line .. ", ..."; break end
      if font:getWidth(try) > 410 then line = line .. ", ..."; break end
      line = try
    end
    love.graphics.setColor(col("l"))
    love.graphics.print(line, dx, after + 34)
  end

  love.graphics.setFont(R.font.small)
  love.graphics.setColor(col("y"))
  love.graphics.printf(("%s Use / Equip / Throw     %s Drop one     %s / %s Blessings and knacks     %s Back"):format(labels.a, labels.y, labels.l1, labels.r1, labels.b), x, y + h - 36, w, "center")
end

-- The pack's other page (L1 / R1): each blessing with its gift and its price, and each knack.
function R.drawHero(game, labels)
  local p = game.player
  local bl = game.blessings
  local x, y, w, h = 140, 70, 1000, 580
  -- (four shrines as a rule, but the daily delve can have more: a taller panel, and they close up)
  if #bl > 4 then y, h = 28, 664 end
  panel(x, y, w, h, "c")
  local bg = Game.Backgrounds.get(game.background)
  shadowText(("%s   Level %d"):format(bg.name:upper(), p.level), R.font.med, x + 24, y + 16, w - 48, "left", "w")
  shadowText(bg.lasting, R.font.body, x + 24, y + 22, w - 48, "right", "G")
  local top, room = y + 104, h - 104 - 48
  local lx, rx, cw = x + 24, x + 500, 440
  shadowText("KNACKS", R.font.body, rx, y + 66, cw, "left", "y")

  if #bl == 0 then
    love.graphics.setFont(R.font.body)
    love.graphics.setColor(col("G"))
    love.graphics.printf("No god has taken an interest in you yet. There's a shrine on floors 2, 4, 6 and 8.", lx, top, cw, "left")
  end
  local pitch = math.min(104, math.floor(room / math.max(1, #bl)))
  local font = pitch >= 72 and R.font.body or R.font.small
  local lh = font:getHeight()
  -- (only the daily delve with a shrine on every floor gets past eight: then it's names and gifts)
  local prices = pitch >= 3 * lh - 4
  shadowText(prices and "BLESSINGS" or "BLESSINGS (and their prices, take it as read)", R.font.body, lx, y + 66, cw + 60, "left", "y")
  for i, id in ipairs(bl) do
    local d = Blessings.byId[id]
    local ry = top + (i - 1) * pitch
    if d then
      love.graphics.setColor(1, 1, 1)
      sprite("god_" .. id, lx, ry + 2, pitch >= 72 and 4 or 3)
      love.graphics.setFont(font)
      love.graphics.setColor(col("C"))
      love.graphics.print(d.name, lx + 78, ry)
      love.graphics.setColor(col("l"))
      love.graphics.print(d.boon, lx + 78, ry + lh)
      if prices then
        love.graphics.setColor(col("R"))
        love.graphics.print(d.catch, lx + 78, ry + 2 * lh)
      end
    end
  end

  local counts, order = Perks.counts(game.perks), {}
  for _, id in ipairs(game.perks) do
    if counts[id] and Perks.byId[id] then
      order[#order + 1] = { d = Perks.byId[id], n = counts[id] }
      counts[id] = nil
    end
  end
  if #order == 0 then
    love.graphics.setFont(R.font.body)
    love.graphics.setColor(col("G"))
    love.graphics.printf("None yet. You pick one up at every new level.", rx, top, cw, "left")
  end
  -- two lines each while there's room, then one
  local roomy = #order <= 7
  pitch = roomy and 60 or 34
  love.graphics.setFont(R.font.body)
  lh = R.font.body:getHeight()
  for i, k in ipairs(order) do
    local ry = top + (i - 1) * pitch
    local name = k.n > 1 and (k.d.name .. " x" .. k.n) or k.d.name
    love.graphics.setColor(col("w"))
    love.graphics.print(name, rx, ry)
    love.graphics.setColor(col("l"))
    if roomy then love.graphics.print(k.d.text .. (k.n > 1 and ", each" or ""), rx, ry + lh)
    else love.graphics.print(k.d.text, rx + R.font.body:getWidth(name .. "  "), ry) end
  end

  love.graphics.setFont(R.font.small)
  love.graphics.setColor(col("y"))
  love.graphics.printf(("%s / %s Pack     %s Back"):format(labels.l1, labels.r1, labels.b), x, y + h - 36, w, "center")
end

---------------------------------------------------------------------------
-- the chest reveal (timeline and layout in src/ui/chestreveal.lua)
---------------------------------------------------------------------------

-- What a card says about an item: name (quality colour), real stats or description, and for gear
-- whether it fills an empty slot or beats what's worn. Text is wrapped here for a card `w` wide,
-- once, so drawing allocates nothing per frame.
function R.itemCard(game, it, w, name)
  local c = { name = name or it.name, colour = ((it.quality or 0) ~= 0) and Items.qualityColour(it) or "w" }
  local slot = it.def.slot
  if slot then
    local bits = statBits(it, false)
    if it.def.dmg then
      local dmg = Items.dmgOf(it)
      bits = ("Damage %d-%d"):format(dmg[1], dmg[2]) .. (bits ~= "" and (", " .. bits) or "")
    end
    c.info, c.infoColour = bits, "w"
    local worn = game.player[slot]
    local base = Bot.sheetValue(game:statSheet(sheetNow))
    local gain = Bot.sheetValue(game:previewEquip(it, sheetNew)) - base
    if not worn then c.tag, c.tagColour = "For your empty " .. Game.SLOT_LABELS[slot]:lower() .. " slot", "y"
    elseif gain > 0.01 then c.tag, c.tagColour = "Better than your " .. worn.def.name, "l" end
  else
    c.info, c.infoColour = it.def.desc, "G"
  end
  c.nameLines = select(2, R.font.med:getWrap(c.name, w - 24))
  c.infoLines = (c.info and c.info ~= "") and select(2, R.font.body:getWrap(c.info, w - 28)) or {}
  c.tagLines = c.tag and select(2, R.font.body:getWrap(c.tag, w - 20)) or {}
  return c
end

-- Starts the reveal for a box_open event's data. Works out each card's words once, here,
-- so drawing allocates nothing per frame. Returns the reveal (main.lua drives its clock).
function R.openChest(game, data)
  -- two of the same potion share one card ("Healing Potion x2"); gear always gets its own
  local shown, counts = {}, {}
  for _, it in ipairs(data.items or {}) do
    local dup
    if not it.def.slot then
      for k, prev in ipairs(shown) do if prev.id == it.id and not prev.def.slot then dup = k end end
    end
    if dup then counts[dup] = counts[dup] + 1
    else shown[#shown + 1] = it; counts[#shown] = 1 end
  end
  local rv = Reveal.new(data.tier, shown)
  rv.cards = {}
  for i, it in ipairs(rv.items) do
    local name = counts[i] > 1 and (it.name .. " x" .. counts[i]) or it.name
    rv.cards[i] = R.itemCard(game, it, Reveal.CARD_W, name)
  end
  R.chest = rv
  return rv
end

function R.closeChest()
  R.chest = nil
end

-- A card from R.itemCard: panel (border in the item's quality colour, else `accent`), name from
-- `textTop` down, then whole lines of info, and the tag along the bottom. `a` fades it all.
local function drawItemCard(c, x, y, w, h, a, accent, textTop)
  local bodyH = R.font.body:getHeight()
  love.graphics.setColor(col("k", 0.94 * a))
  love.graphics.rectangle("fill", x, y, w, h, 6, 6)
  love.graphics.setLineWidth(3)
  love.graphics.setColor(col(c.colour == "w" and accent or c.colour, a))
  love.graphics.rectangle("line", x, y, w, h, 6, 6)
  love.graphics.setLineWidth(1)
  love.graphics.setFont(R.font.med)
  love.graphics.setColor(col(c.colour, a))
  local ty = y + textTop
  for k = 1, #c.nameLines do
    love.graphics.printf(c.nameLines[k], x + 12, ty, w - 24, "center")
    ty = ty + R.font.med:getHeight()
  end
  ty = ty + 4
  -- the tag sits at the bottom; the info gets whole lines in what is left between
  local tagY = y + h - 10 - #c.tagLines * bodyH - (c.bottom or 0)
  love.graphics.setFont(R.font.body)
  love.graphics.setColor(col(c.infoColour, a))
  for k = 1, #c.infoLines do
    if ty + bodyH > tagY - 4 then break end
    love.graphics.printf(c.infoLines[k], x + 14, ty, w - 28, "center")
    ty = ty + bodyH
  end
  love.graphics.setColor(col(c.tagColour or "y", a))
  for k = 1, #c.tagLines do
    love.graphics.printf(c.tagLines[k], x + 10, tagY + (k - 1) * bodyH, w - 20, "center")
  end
end

-- Light rays turning slowly behind the open chest.
local function chestRays(cx, cy, colour, a)
  love.graphics.setColor(col(colour, a))
  local n = 10
  for i = 0, n - 1 do
    local ang = R.time * 0.6 + i * (2 * math.pi / n)
    local w = 0.13
    love.graphics.polygon("fill", cx, cy,
      cx + math.cos(ang - w) * 300, cy + math.sin(ang - w) * 300,
      cx + math.cos(ang + w) * 300, cy + math.sin(ang + w) * 300)
  end
end

function R.drawChestReveal(rv, labels)
  if not rv then return end
  local look = rv.look
  love.graphics.setColor(0, 0, 0, 0.9)
  love.graphics.rectangle("fill", 0, 0, R.W, R.H)
  local cx, cy = Reveal.CHEST_X, Reveal.CHEST_Y

  -- glow and rays once open (the rays stay behind the cards)
  if rv.popped then
    local pulse = 0.5 + 0.5 * math.sin(R.time * 3)
    chestRays(cx, cy - 20, look.colour, 0.07 + 0.03 * pulse)
    for r = 3, 1, -1 do
      love.graphics.setColor(col(look.colour, 0.06 + 0.02 * pulse))
      love.graphics.circle("fill", cx, cy - 10, 40 + r * 26)
    end
  end

  local title = (Items.tierName[rv.tier] or "Wooden") .. " Chest"
  shadowText(title:upper(), R.font.big, 0, 40, R.W, "center", look.colour)
  local sub = rv.popped and "Finders keepers." or "Something inside is rattling."
  shadowText(sub, R.font.body, 0, 96, R.W, "center", "G")

  -- the chest: rattling, then thrown open with a little hop
  local rx, ry = rv:rattle()
  local hop = rv:flash() * 14
  local size = 16 * Reveal.CHEST_SCALE
  love.graphics.setColor(1, 1, 1)
  sprite(rv.popped and look.open or look.sprite, math.floor(cx - size / 2 + rx), math.floor(cy - size / 2 + ry - hop),
    Reveal.CHEST_SCALE)

  -- the flash as the lid goes
  local fl = rv:flash()
  if fl > 0 then
    love.graphics.setBlendMode("add")
    love.graphics.setColor(col("w", 0.55 * fl))
    love.graphics.circle("fill", cx, cy - 30, 60 + 140 * (1 - fl))
    love.graphics.setBlendMode("alpha")
  end

  -- cards fade in as their item arrives
  local n = #rv.items
  for i = 1, n do
    local a = rv:cardAlpha(i)
    if a > 0 then
      drawItemCard(rv.cards[i], Reveal.cardX(i, n), Reveal.CARD_Y, Reveal.CARD_W, Reveal.CARD_H, a, look.colour, 104)
    end
  end

  -- the items themselves, in flight or resting on their cards
  love.graphics.setColor(1, 1, 1)
  for i, it in ipairs(rv.items) do
    local x, y, s = rv:itemPos(i)
    if x then sprite(it.sprite, math.floor(x), math.floor(y), s) end
  end

  drawSparks()

  if rv:canClose() then
    shadowText(labels.a .. ": into the pack", R.font.body, 0, R.H - 52, R.W, "center", "y")
  else
    shadowText(labels.a .. ": skip", R.font.body, 0, R.H - 52, R.W, "center", "g")
  end
end

-- The reveal's own sparks: a fountain from the chest as the lid opens.
function R.chestBurst()
  burst(Reveal.CHEST_X, Reveal.CHEST_Y - 30, 46)
end

---------------------------------------------------------------------------
-- the feat gallery: every feat ever earned, across runs (record in src/ui/featfile.lua)
---------------------------------------------------------------------------

R.FEAT_COLS = 3
R.FEAT_ROWS = 8      -- on screen at once; the gallery scrolls

-- The first row on screen, with feat `sel` of `n` selected.
function R.featScroll(sel, n)
  local rows = math.ceil(n / R.FEAT_COLS)
  local row = math.ceil(sel / R.FEAT_COLS)
  return math.max(1, math.min(row - math.floor(R.FEAT_ROWS / 2), rows - R.FEAT_ROWS + 1))
end

-- life: id -> runs that earned it; game: the run in progress (or nil from the title screen).
function R.drawFeats(life, game, sel, labels)
  local defs = Achievements.defs
  love.graphics.setColor(0, 0, 0, 0.96)
  love.graphics.rectangle("fill", 0, 0, R.W, R.H)
  local x, y, w, h = 40, 24, 1200, 672
  panel(x, y, w, h, "y")
  shadowText("FEATS", R.font.big, x + 28, y + 14, 400, "left", "y")
  local earned = Achievements.lifetimeCount(life)
  shadowText(("%d of %d earned, across every run"):format(earned, #defs), R.font.body, x, y + 32, w - 28, "right", "G")

  local cols = R.FEAT_COLS
  local gap = 12
  local tw, th = (w - 48 - (cols - 1) * gap) / cols, 46
  local gx, gy = x + 24, y + 84
  local thisRun = game and game.achievements.unlocked
  local top = R.featScroll(sel, #defs)
  for i = (top - 1) * cols + 1, math.min(#defs, (top - 1 + R.FEAT_ROWS) * cols) do
    local d = defs[i]
    local c = (i - 1) % cols
    local r = math.floor((i - 1) / cols) - (top - 1)
    local tx, ty = gx + c * (tw + gap), gy + r * (th + 6)
    local have = life[d.id]
    love.graphics.setColor(col(i == sel and "b" or "k", i == sel and 1 or 0.6))
    love.graphics.rectangle("fill", tx, ty, tw, th, 4, 4)
    if i == sel then
      love.graphics.setLineWidth(2)
      love.graphics.setColor(col("c"))
      love.graphics.rectangle("line", tx, ty, tw, th, 4, 4)
      love.graphics.setLineWidth(1)
    end
    if have then love.graphics.setColor(1, 1, 1) else love.graphics.setColor(0.22, 0.25, 0.36) end
    sprite("medal", tx + 6, ty + 7, 2)
    love.graphics.setFont(R.font.body)
    love.graphics.setColor(col(have and "w" or "g"))
    love.graphics.print(have and d.name or "???", tx + 46, ty + 12)
    if thisRun and thisRun[d.id] then
      -- a green pip: earned in the run you're on
      love.graphics.setColor(col("l"))
      love.graphics.circle("fill", tx + tw - 18, ty + th / 2, 6)
    end
  end

  local rows = math.ceil(#defs / cols)
  if rows > R.FEAT_ROWS then
    -- how far down the gallery you are
    local sh = R.FEAT_ROWS * (th + 6) - 6
    love.graphics.setColor(col("g", 0.35))
    love.graphics.rectangle("fill", x + w - 16, gy, 6, sh, 3, 3)
    love.graphics.setColor(col("G"))
    love.graphics.rectangle("fill", x + w - 16, gy + sh * (top - 1) / rows, 6, sh * R.FEAT_ROWS / rows, 3, 3)
  end

  -- the selected feat, in full (or its hint)
  local d = defs[sel]
  if d then
    local dy = gy + math.min(rows, R.FEAT_ROWS) * (th + 6) + 10
    love.graphics.setColor(col("g"))
    love.graphics.rectangle("fill", x + 24, dy, w - 48, 2)
    local have = life[d.id]
    love.graphics.setFont(R.font.med)
    love.graphics.setColor(col(have and "y" or "G"))
    love.graphics.print(have and d.name or "???", x + 28, dy + 14)
    love.graphics.setFont(R.font.body)
    love.graphics.setColor(col(have and "w" or "G"))
    love.graphics.printf(have and d.text or ("Hint: " .. d.hint), x + 28, dy + 56, w - 56, "left")
    local bits = {}
    if d.reward then bits[#bits + 1] = "Reward: " .. Items.tierName[d.reward] .. " Chest" end
    if have then
      bits[#bits + 1] = have == 1 and "Earned in 1 run" or ("Earned in " .. have .. " runs")
    else
      bits[#bits + 1] = "Not yet earned"
    end
    love.graphics.setColor(col("g"))
    love.graphics.print(table.concat(bits, "      "), x + 28, dy + 90)
  end
  shadowText(labels.move .. ": choose      " .. labels.b .. ": back", R.font.body, x, y + h - 40, w, "center", "y")
  if thisRun then
    love.graphics.setColor(col("l"))
    love.graphics.circle("fill", x + w - 190, y + h - 28, 6)
    love.graphics.setFont(R.font.body)
    love.graphics.print("this run", x + w - 172, y + h - 40)
  end
end

---------------------------------------------------------------------------
-- the Hall of Legends: the ten best runs by peak renown (src/core/legends.lua)
---------------------------------------------------------------------------

-- Who fell, for a run that recorded it (runs before v0.34.1 didn't).
local function legendHero(e)
  return e.background and Game.Backgrounds.defs[e.background]
end

-- Columns: header, x offset, width, alignment, and how to show an entry's value.
local LEGEND_COLS = {
  { "", 0, 44, "right", function(e, i) return i .. "." end },
  { "Renown", 52, 110, "right", function(e) return R.formatViewers(e.renown) end },
  { "Floor", 176, 70, "right", function(e) return tostring(e.floor) end },
  { "Level", 260, 70, "right", function(e) return tostring(e.level) end },
  { "Kills", 344, 70, "right", function(e) return tostring(e.kills) end },
  { "Hero", 446, 200, "left", function(e) return legendHero(e) and ("      " .. legendHero(e).name) or "-" end },
  { "Slain by", 652, 270, "left", function(e) return e.cause end },
  { "", 910, 210, "right", function(e) return e.date end },
}

-- list: the Hall; fresh: the rank of the run that just ended (lit up), or nil.
function R.drawLegends(list, fresh, labels)
  love.graphics.setColor(0, 0, 0, 0.96)
  love.graphics.rectangle("fill", 0, 0, R.W, R.H)
  local x, y, w, h = 40, 24, 1200, 672
  panel(x, y, w, h, "y")
  shadowText("HALL OF LEGENDS", R.font.big, x + 28, y + 14, 700, "left", "y")
  shadowText("The ten best runs, by peak renown", R.font.body, x, y + 32, w - 28, "right", "G")
  local tx, ty = x + 40, y + 100
  love.graphics.setFont(R.font.body)
  love.graphics.setColor(col("g"))
  for _, c in ipairs(LEGEND_COLS) do love.graphics.printf(c[1], tx + c[2], ty, c[3], c[4]) end
  love.graphics.rectangle("fill", x + 24, ty + 32, w - 48, 2)
  if #list == 0 then
    love.graphics.setColor(col("G"))
    love.graphics.printf("No legends yet. Somebody has to go first.", x, ty + 180, w, "center")
  end
  for i, e in ipairs(list) do
    local ry = ty + 44 + (i - 1) * 44
    if i == fresh then
      love.graphics.setColor(col("b"))
      love.graphics.rectangle("fill", x + 24, ry - 8, w - 48, 40, 4, 4)
      love.graphics.setColor(col("c"))
      love.graphics.rectangle("line", x + 24, ry - 8, w - 48, 40, 4, 4)
    end
    for k, c in ipairs(LEGEND_COLS) do
      local colour = (k == 2) and "y" or ((k == #LEGEND_COLS) and "g" or "w")
      if i == fresh and k ~= 2 then colour = "w" end
      love.graphics.setColor(col(colour))
      love.graphics.printf(c[5](e, i), tx + c[2], ry, c[3], c[4])
    end
    if e.won then
      love.graphics.setColor(1, 1, 1)
      sprite("crown", tx - 16, ry - 7, 2)
    end
    local hero = legendHero(e)
    if hero then
      love.graphics.setColor(1, 1, 1)
      sprite(hero.sprite, tx + 442, ry - 5, 2)
    end
  end
  shadowText(labels.x .. ": the Reckoning      " .. labels.b .. ": back", R.font.body, x, y + h - 40, w, "center", "y")
end

-- The Hall's second page: every run added up (src/core/tally.lua).
local function thousands(n)
  local s = tostring(math.floor(n))
  local k
  repeat s, k = s:gsub("^(%d+)(%d%d%d)", "%1,%2") until k == 0
  return s
end

local RECKONING = {
  { "Runs finished", "runs" }, { "Beat the Landlord", "won" }, { "Deepest floor", "deepest" },
  { "Highest level", "level" }, { "Kills", "kills" }, { "Most in one run", "bestKills" },
  { "Bosses beaten", "bosses" }, { "Biggest hit", "maxHit" }, { "Chests opened", "chests" },
  { "Potions drunk", "potions" }, { "Vaults opened", "vaults" }, { "Damage dealt", "dealt" },
  { "Damage taken", "taken" }, { "Turns survived", "turns" },
}

local spriteByName
local function monsterSprite(name)
  if not spriteByName then
    spriteByName = {}
    for _, d in ipairs(Entities.defs) do spriteByName[d.name] = d.sprite end
    for _, d in pairs(Entities.bossById) do spriteByName[d.name] = d.sprite end
    spriteByName["Spike Plate"] = "trap_spikes"
    spriteByName["Oil Flask"] = "oil_flask"
    spriteByName["Spore Drift"] = "drift_puff"
  end
  return spriteByName[name]
end

-- One list of names and counts, a bar behind each.
local function tallyList(title, rows, x, y, w, colour, empty)
  shadowText(title, R.font.body, x, y, w, "left", "c")
  love.graphics.setFont(R.font.body)
  if #rows == 0 then
    love.graphics.setColor(col("g"))
    love.graphics.printf(empty, x, y + 40, w, "left")
  end
  for i, row in ipairs(rows) do
    local ry = y + 34 + (i - 1) * 40
    love.graphics.setColor(col(colour, 0.28))
    love.graphics.rectangle("fill", x + 42, ry, math.max(6, (w - 42) * row[2] / rows[1][2]), 34, 4, 4)
    local spr = monsterSprite(row[1])
    love.graphics.setColor(1, 1, 1)
    if spr then sprite(spr, x, ry + 1, 2) end
    love.graphics.print(row[1], x + 52, ry + 6)
    love.graphics.setColor(col("y"))
    love.graphics.printf(thousands(row[2]), x + 42, ry + 6, w - 52, "right")
  end
end

local reckoned = {}      -- the sorted lists, kept until another run is counted
function R.drawReckoning(tally, labels)
  if reckoned.tally ~= tally or reckoned.runs ~= tally.runs then
    reckoned = { tally = tally, runs = tally.runs, by = Tally.top(tally.by, 5), slain = Tally.top(tally.slain, 5) }
  end
  love.graphics.setColor(0, 0, 0, 0.96)
  love.graphics.rectangle("fill", 0, 0, R.W, R.H)
  local x, y, w, h = 40, 24, 1200, 672
  panel(x, y, w, h, "y")
  shadowText("THE RECKONING", R.font.big, x + 28, y + 14, 700, "left", "y")
  shadowText("Every run you've finished, added up", R.font.body, x, y + 32, w - 28, "right", "G")
  love.graphics.setColor(col("g"))
  love.graphics.rectangle("fill", x + 24, y + 78, w - 48, 2)
  love.graphics.setFont(R.font.body)
  for i, row in ipairs(RECKONING) do
    local ry = y + 98 + (i - 1) * 34
    love.graphics.setColor(col("G"))
    love.graphics.print(row[1], x + 40, ry)
    love.graphics.setColor(col(i <= 3 and "y" or "w"))
    love.graphics.printf(thousands(tally[row[2]]), x + 40, ry, 460, "right")
  end
  local rx, rw = x + 580, 580
  tallyList("KILLED YOU MOST", reckoned.by, rx, y + 98, rw, "r", "Nothing yet. Give it time.")
  tallyList("YOU KILLED MOST", reckoned.slain, rx, y + 346, rw, "e", "Counted from your next run on.")
  shadowText("Pell: " .. Tally.verdict(tally), R.font.body, x, y + h - 78, w, "center", "C")
  shadowText(labels.x .. ": the ten best runs      " .. labels.b .. ": back", R.font.body, x, y + h - 40, w, "center", "y")
end

---------------------------------------------------------------------------
-- Mother Gannet's stall (src/core/merchant.lua)
---------------------------------------------------------------------------

R.SHOP_CARD_W, R.SHOP_CARD_H, R.SHOP_GAP = 286, 312, 18

-- Card text for the stall, made when it opens (main.lua calls this, and again after a purchase).
function R.openShop(game)
  local mc = game.shop or game.merchant
  R.shopCards = {}
  if not mc then return end
  for i, e in ipairs(mc.stock) do
    local c = R.itemCard(game, e.item, R.SHOP_CARD_W)
    c.bottom = 40          -- room for the price under the tag
    R.shopCards[i] = c
  end
end

function R.drawShop(game, sel, labels)
  local mc = game.shop
  if not mc then return end
  if not R.shopCards or #R.shopCards ~= #mc.stock then R.openShop(game) end
  love.graphics.setColor(0, 0, 0, 0.82)
  love.graphics.rectangle("fill", 0, 0, R.W, R.H)
  love.graphics.setColor(1, 1, 1)
  sprite("merchant", R.W / 2 - 40, 26, 5)
  shadowText(mc.name:upper() .. "'S WARES", R.font.big, 0, 112, R.W, "center", "m")
  local renown = "Your renown: " .. R.formatViewers(game.viewers)
  shadowText("She trades on your name. " .. renown, R.font.body, 0, 166, R.W, "center", "G")
  local n = #mc.stock
  local cw, ch, gap = R.SHOP_CARD_W, R.SHOP_CARD_H, R.SHOP_GAP
  local x0 = (R.W - (n * cw + (n - 1) * gap)) / 2
  local y = 212
  for i, e in ipairs(mc.stock) do
    local x = x0 + (i - 1) * (cw + gap)
    local c = R.shopCards[i]
    local a = e.sold and 0.35 or 1
    drawItemCard(c, x, y, cw, ch, a, "K", 96)
    if i == sel then
      love.graphics.setLineWidth(4)
      love.graphics.setColor(col("y"))
      love.graphics.rectangle("line", x - 4, y - 4, cw + 8, ch + 8, 8, 8)
      love.graphics.setLineWidth(1)
    end
    love.graphics.setColor(1, 1, 1, a)
    sprite(e.item.sprite, x + cw / 2 - 32, y + 18, 4)
    local afford = game.viewers >= e.price
    love.graphics.setFont(R.font.med)
    if e.sold then
      love.graphics.setColor(col("G"))
      love.graphics.printf("SOLD", x, y + ch - 42, cw, "center")
    else
      love.graphics.setColor(col(afford and "y" or "R"))
      love.graphics.printf(R.formatViewers(e.price) .. " renown", x, y + ch - 42, cw, "center")
    end
  end
  local e = mc.stock[sel]
  local note
  if e and e.sold then note = "Already yours."
  elseif e and game.viewers < e.price then note = "Your name isn't worth that much. Yet."
  else note = labels.a .. ": buy      " .. labels.move .. ": choose" end
  shadowText(note, R.font.body, 0, y + ch + 26, R.W, "center", (e and not e.sold and game.viewers >= e.price) and "y" or "R")
  shadowText(labels.b .. ": leave her stall", R.font.body, 0, y + ch + 62, R.W, "center", "G")
end

---------------------------------------------------------------------------
-- the Thirsty Stone (src/core/altar.lua)
---------------------------------------------------------------------------

function R.drawAltar(game, labels)
  local al, p = game.altar, game.player
  if not al then return end
  love.graphics.setColor(0, 0, 0, 0.88)
  love.graphics.rectangle("fill", 0, 0, R.W, R.H)
  local price, enough = game:altarPrice()
  love.graphics.setColor(1, 1, 1)
  sprite(price and "altar" or "altar_full", R.W / 2 - 48, 14, 6)
  shadowText(Altar.NAME:upper(), R.font.big, 0, 112, R.W, "center", "R")
  shadowText("It drinks blood, and sometimes it says thank you.", R.font.body, 0, 164, R.W, "center", "G")

  local x, w = 240, 800
  -- what the last drink did
  local last = al.last
  local y = 206
  panel(x, y, w, 60, last and (last.bad and "r" or "l") or "g")
  if last then
    local tx = 24
    if last.item then
      love.graphics.setColor(1, 1, 1)
      sprite(last.item.sprite, x + 18, y + 6, 3)
      tx = 82
    end
    shadowText(last.text, R.font.body, x + tx, y + 17, w - tx - 20, "left", last.bad and "R" or "l")
  else
    shadowText("Its mouth is open. Waiting.", R.font.body, x, y + 17, w, "center", "w")
  end

  -- the odds, all of them
  y = 282
  local rows = Altar.odds(p)
  local h = 24 + #rows * 38
  panel(x, y, w, h, "R")
  for i, row in ipairs(rows) do
    local ry = y + 14 + (i - 1) * 38
    love.graphics.setColor(1, 1, 1)
    sprite(row.def.sprite, x + 22, ry, 2)
    love.graphics.setFont(R.font.body)
    love.graphics.setColor(col(row.def.bad and "R" or "w"))
    love.graphics.print(row.def.text, x + 72, ry + 3)
    love.graphics.printf(row.pct .. "%", x, ry + 3, w - 28, "right")
  end

  -- your health, with the bite it wants marked on it
  y = y + h + 18
  local bw, bh = w, 34
  love.graphics.setColor(col("k"))
  love.graphics.rectangle("fill", x - 3, y - 3, bw + 6, bh + 6, 4, 4)
  love.graphics.setColor(col("K"))
  love.graphics.rectangle("fill", x, y, bw, bh)
  local hpW = bw * p.hp / p.maxHp
  love.graphics.setColor(col("e"))
  love.graphics.rectangle("fill", x, y, hpW, bh)
  if price then
    local bite = math.min(hpW, bw * price / p.maxHp)
    love.graphics.setColor(col("r", 0.75 + 0.25 * math.sin(R.time * 5)))
    love.graphics.rectangle("fill", x + hpW - bite, y, bite, bh)
  end
  shadowText(("HP %d/%d"):format(p.hp, p.maxHp), R.font.body, x, y + 4, bw, "center", "w")

  y = y + bh + 18
  local n = al.drinks + 1
  if enough then
    shadowText(("%s: feed it %d HP  (drink %d of %d)"):format(labels.a, price, n, Altar.DRINKS), R.font.med,
      0, y, R.W, "center", "y")
  elseif price then
    shadowText(("It wants %d HP. You can't spare it: come back when you're rested."):format(price), R.font.body,
      0, y + 4, R.W, "center", "R")
  else
    shadowText("It has drunk its fill.", R.font.med, 0, y, R.W, "center", "l")
  end
  shadowText(labels.b .. ": step away", R.font.body, 0, y + 46, R.W, "center", "G")
end

-- twist: the day's twist id on a daily delve, shown beside the menu (or nil).
function R.drawPause(sel, options, twist)
  love.graphics.setColor(0, 0, 0, 0.6)
  love.graphics.rectangle("fill", 0, 0, R.W, R.H)
  local step = #options > 10 and 48 or 52
  local w, h = 520, 120 + #options * step
  local x, y = (R.W - w) / 2, (R.H - h) / 2
  panel(x, y, w, h, "c")
  shadowText("PAUSED", R.font.big, x, y + 20, w, "center", "w")
  local tw = Twists.get(twist)
  if tw then
    panel(24, y, 332, 190, "m")
    shadowText("Today's twist", R.font.body, 40, y + 14, 300, "left", "G")
    love.graphics.setFont(R.font.body)
    love.graphics.setColor(col("y"))
    love.graphics.print(tw.name, 40, y + 44)
    love.graphics.setColor(col("w"))
    love.graphics.printf(tw.text, 40, y + 78, 300, "left")
  end
  for i, label in ipairs(options) do
    local oy = y + 96 + (i - 1) * step
    if i == sel then
      love.graphics.setColor(col("b"))
      love.graphics.rectangle("fill", x + 40, oy - 6, w - 80, 44, 4, 4)
    end
    love.graphics.setFont(R.font.body)
    love.graphics.setColor(i == sel and { 1, 1, 1 } or { col("G") })
    love.graphics.printf(label, x, oy + 4, w, "center")
  end
end

function R.drawHelp(labels)
  love.graphics.setColor(0, 0, 0, 0.75)
  love.graphics.rectangle("fill", 0, 0, R.W, R.H)
  local x, y, w, h = 190, 36, 900, 648
  panel(x, y, w, h, "y")
  shadowText("HOW TO PLAY", R.font.big, x, y + 20, w, "center", "y")
  -- { button, what it does } pairs print in two columns; plain strings span the panel
  local lines = {
    { labels.move, "Move. Walk into a monster to attack it." },
    { labels.a, "Descend stairs / interact" },
    { labels.b, "Wait a turn (you heal slowly when nothing is around)" },
    { labels.x, "Open your pack (use, equip, throw, drop)" },
    { labels.y, "Quick-drink a Healing Potion" },
    { labels.r1, "Floor map (hide the minimap in the pause menu)" },
    { labels.l1, "Examine what you can see: threat, health, habits" },
    { labels.start .. " / " .. labels.select, "Pause menu / Message log" },
    "",
    "Find the stairs before your torch burns out, or monsters crawl out of the dark.",
    "Every third floor has a boss on the stairs. Beat the one on floor 15 to win.",
    "Daring deeds grow your renown. Feats earn treasure chests.",
    "Wayside shrines on floors 2, 4, 6 and 8 offer blessings, at a price.",
    "Mother Gannet the pedlar, when you meet her, sells for renown.",
    "An iron door is a vault. Some monster on the floor has the key: take it off them.",
    "Crossed swords on a door: an armoury, with guards. Fight in the doorway.",
    "A stone face among candles takes HP for a roll of the dice. It shows the odds.",
    "Knives and oil flasks: pick one in the pack, aim with the D-pad, A throws.",
    "Stings poison, flames burn, heavy blows stun. A Healing Potion cures poison.",
    "Traps hide from floor 2. Stand beside one and you may spot it.",
  }
  love.graphics.setFont(R.font.body)
  for i, l in ipairs(lines) do
    local ly = y + 78 + (i - 1) * 26
    if type(l) == "table" then
      love.graphics.setColor(col("y"))
      love.graphics.print(l[1], x + 50, ly)
      love.graphics.setColor(col("w"))
      love.graphics.print(l[2], x + 230, ly)
    else
      love.graphics.setColor(col("G"))
      love.graphics.print(l, x + 50, ly)
    end
  end
  love.graphics.setFont(R.font.small)
  love.graphics.setColor(col("y"))
  love.graphics.printf("Press any button", x, y + h - 36, w, "center")
end

function R.drawFullLog(game)
  love.graphics.setColor(0, 0, 0, 0.75)
  love.graphics.rectangle("fill", 0, 0, R.W, R.H)
  local x, y, w, h = 80, 40, 1120, 640
  panel(x, y, w, h, "g")
  shadowText("MESSAGE LOG", R.font.med, x, y + 14, w, "center", "w")
  local font = R.font.small
  love.graphics.setFont(font)
  local ly = y + h - 16
  for i = #game.log, 1, -1 do
    local m = game.log[i]
    local _, wrapped = font:getWrap(m.text, w - 40)
    local mh = #wrapped * 22
    if ly - mh < y + 56 then break end
    ly = ly - mh
    love.graphics.setColor(col(R.LOG_COLOURS[m.kind] or "G"))
    love.graphics.printf(m.text, x + 20, ly, w - 40, "left")
  end
end

---------------------------------------------------------------------------
-- map: one pixel per tile, rebuilt only when the explored state changes
---------------------------------------------------------------------------

local CELL = require("src.core.game").CELL
local MAP_COLOURS = {
  -- [cell] = { remembered, in view }
  [CELL.WALL] = { "g", "G" },
  [CELL.FLOOR] = { "b", "B" },
  [CELL.STAIRS] = { "y", "y" },
  [CELL.DOOR] = { "n", "N" },
  [CELL.VAULT] = { "C", "C" },
}
-- walls on the map take the region's stone (src/core/themes.lua); floors stay blue so it reads
local MAP_WALLS = { cellars = { "g", "G" }, crypt = { "h", "H" }, fungal = { "u", "U" }, flooded = { "o", "O" } }
local mapCache = { data = nil, image = nil, map = nil, rev = -1, info = nil }

local function mapImage(game)
  local map = game.map
  if mapCache.map == map and mapCache.rev == map.rev then return mapCache.image, mapCache.info end
  local info = game:exploredMap(mapCache.info)
  mapCache.info = info
  local data = mapCache.data
  if not data or data:getWidth() ~= info.w or data:getHeight() ~= info.h then
    data = love.image.newImageData(info.w, info.h)
    mapCache.data = data
    mapCache.image = nil
  end
  local cells, lit, w = info.cells, info.lit, info.w
  local walls = MAP_WALLS[Themes.forDepth(game.depth).id] or MAP_COLOURS[CELL.WALL]
  for i = 1, w * info.h do
    local x, y = (i - 1) % w, math.floor((i - 1) / w)
    local cell = cells[i]
    local pair = (cell == CELL.WALL) and walls or MAP_COLOURS[cell]
    if pair then
      local c = P[pair[lit[i] and 2 or 1]]
      data:setPixel(x, y, c[1] / 255, c[2] / 255, c[3] / 255, 1)
    else
      data:setPixel(x, y, 0, 0, 0, 0)
    end
  end
  if mapCache.image then
    mapCache.image:replacePixels(data)
  else
    mapCache.image = love.graphics.newImage(data)
    mapCache.image:setFilter("nearest", "nearest")
  end
  mapCache.map, mapCache.rev = map, map.rev
  return mapCache.image, info
end

R.MINIMAP_W, R.MINIMAP_H = 180, 108

-- Small always-on map in the top-right corner of the play view. Fades right down when
-- the player walks underneath it so it never hides the action.
function R.drawMinimap(game)
  local img, info = mapImage(game)
  local s = math.min(R.MINIMAP_W / info.w, R.MINIMAP_H / info.h)
  local w, h = info.w * s, info.h * s
  local x, y = R.W - w - 14, R.TOP + 14

  local p = game.player
  local psx = (p.x - 0.5) * R.TS - math.floor(R.cam.x)
  local psy = (p.y - 0.5) * R.TS + R.TOP - math.floor(R.cam.y)
  local under = psx > x - R.TS and psy < y + h + R.TS
  local fade = under and 0.3 or 1

  love.graphics.setColor(col("k", 0.6 * fade))
  love.graphics.rectangle("fill", x - 6, y - 6, w + 12, h + 12, 4, 4)
  love.graphics.setColor(col("K", 0.9 * fade))
  love.graphics.setLineWidth(2)
  love.graphics.rectangle("line", x - 6, y - 6, w + 12, h + 12, 4, 4)
  love.graphics.setLineWidth(1)
  love.graphics.setColor(1, 1, 1, 0.85 * fade)
  love.graphics.draw(img, x, y, 0, s, s)

  -- markers are bigger than a tile so they read on a 5" screen
  if info.stairs then
    love.graphics.setColor(col(info.sealed and "r" or "y", fade))
    love.graphics.rectangle("fill", x + (info.stairs.x - 1) * s - 2, y + (info.stairs.y - 1) * s - 2, s + 4, s + 4)
  end
  if info.merchant then
    love.graphics.setColor(col("m", fade))
    love.graphics.rectangle("fill", x + (info.merchant.x - 1) * s - 2, y + (info.merchant.y - 1) * s - 2, s + 4, s + 4)
  end
  if info.vault then
    love.graphics.setColor(col("C", fade))
    love.graphics.rectangle("fill", x + (info.vault.x - 1) * s - 2, y + (info.vault.y - 1) * s - 2, s + 4, s + 4)
  end
  if info.altar then
    love.graphics.setColor(col("R", fade))
    love.graphics.rectangle("fill", x + (info.altar.x - 1) * s - 2, y + (info.altar.y - 1) * s - 2, s + 4, s + 4)
  end
  local px, py = x + (p.x - 1) * s + s / 2, y + (p.y - 1) * s + s / 2
  love.graphics.setColor(col("k", fade))
  love.graphics.rectangle("fill", px - 4, py - 4, 8, 8)
  love.graphics.setColor(col("w", fade))
  love.graphics.rectangle("fill", px - 3, py - 3, 6, 6)
end

-- Full-screen map of everything explored on this floor (R1).
---------------------------------------------------------------------------
-- examine mode
---------------------------------------------------------------------------

local ARMOURY_DOOR = { name = "Armoury Door", sprite = "door_arms" }
local MENHIR = { name = Menhirs.NAME, sprite = Menhirs.SPRITE, desc = Menhirs.DESC }
local RIPPLES = { name = "Ripples", sprite = "ripples" }
local STONE = { name = "Thirsty Stone", sprite = "altar" }
local DRIFT = { name = "Spore Drift", sprite = "drift_puff" }
local VAULT_DOOR = { name = "Vault Door", sprite = "door_locked" }

-- How a piece of gear measures up to what you're wearing (Examine.compare), in a word and a colour.
local VERDICTS = {
  empty = { "You have nothing on there", "l" }, better = { "Better than yours", "l" },
  worse = { "Worse than yours", "R" }, same = { "Same as yours", "G" }, even = { "Different, not better", "y" },
}

-- What would change, as coloured text for printf: green for better, red for worse.
local function deltaLine(cmp)
  local out = {}
  for _, d in ipairs(cmp.deltas) do
    local text
    if d.stat == "damage" then text = ("Damage %d-%d"):format(d.lo, d.hi)
    else text = ("%s %+d%s"):format(Game.STAT_LABELS[d.stat], d.by, d.stat == "crit" and "%" or "") end
    out[#out + 1] = { col(d.by > 0 and "l" or (d.by < 0 and "R" or "y")) }
    out[#out + 1] = text .. "    "
  end
  return out
end

-- target: an entry from Examine.targets; count: how many there are to cycle through.
function R.drawExamine(game, target, labels, count)
  if not target then return end
  local TS = R.TS
  local e = target.ref
  -- cursor on the target's tile (follows the camera as it glides over)
  local sx = (target.x - 1) * TS - math.floor(R.cam.x)
  local sy = R.TOP + (target.y - 1) * TS - math.floor(R.cam.y)
  local pulse = 0.6 + 0.4 * math.sin(R.time * 6)
  love.graphics.setLineWidth(3)
  love.graphics.setColor(col("y", pulse))
  love.graphics.rectangle("line", sx - 3, sy - 3, TS + 6, TS + 6, 4, 4)
  love.graphics.setLineWidth(1)

  -- the body: { text, colour, font, gap above } rows, measured before the panel is drawn
  local w = 470
  local rows = {}
  if target.kind == "trap" then e = Traps.defs[e.id] end
  if target.kind == "furniture" then e = Taproom.defs[e.id] end
  if target.kind == "menhir" then e = MENHIR end
  local ripples = target.kind == "monster" and e.sunk
  local function add(text, c, font, gap) rows[#rows + 1] = { text, c, font or R.font.body, gap or 0 } end
  local lvl, cmp
  if ripples then
    add("Something is lying in wait under the water.", "w")
    for i, t in ipairs(Examine.traits(e)) do add("- " .. t, "G", R.font.small, i == 1 and 6 or 0) end
    add("It thinks you can't see it. Let it go on thinking that.", "C", nil, 10)
    e = RIPPLES
  elseif target.kind == "monster" then
    local _, l = Examine.threat(game, e)
    lvl = l
    local extra = (e.bonusDmg or 0) + game:omenMod("monDmg")
    local lo, hi = e.dmg[1] + extra, e.dmg[2] + extra
    local stats = ("HP %d/%d    Hits %d-%d"):format(e.hp, e.maxHp, lo, hi)
    if e.heap then stats = ("A heap of bones    Hits %d-%d when up"):format(lo, hi) end
    if e.shockDmg then stats = stats .. ("    Shock %d-%d"):format(e.shockDmg[1], e.shockDmg[2]) end
    if e.rangedDmg then stats = stats .. ("    Arrows %d-%d"):format(e.rangedDmg[1], e.rangedDmg[2]) end
    add(stats, "w")
    for i, t in ipairs(Examine.traits(e)) do add("- " .. t, "G", R.font.small, i == 1 and 6 or 0) end
    add(e.def.desc or "", "C", nil, 10)
  elseif target.kind == "trap" or target.kind == "furniture" or target.kind == "menhir" then
    add(e.desc, "w")
  elseif target.kind == "drift" then
    e = DRIFT
    add("Poisons anyone standing in it, monsters too. It wanders from room to room, slower than you walk.", "w")
    add("Spores burn. An oil flask thrown into it would light the lot.", "C", nil, 10)
  elseif target.kind == "vault" then
    e = VAULT_DOOR
    add(target.ref.hasKey and "You have the key. Walk into the door to open it."
      or "Locked. One of this floor's monsters wears the key round its neck.", "w")
    add("Whatever is in there, somebody went to a lot of trouble over it.", "C", nil, 10)
  elseif target.kind == "armoury" then
    e = ARMOURY_DOOR
    add("Good gear inside, and guards beside it. You can go round.", "w")
    add("Fight from the doorway and they have to take turns.", "C", nil, 10)
  elseif target.kind == "altar" then
    e = STONE
    if target.ref.drinks >= Altar.DRINKS then
      add("It has drunk its fill, and looks unbearably pleased.", "w")
    else
      add("Walk into it to feed it some of your HP. It may give you something back. Or not.", "w")
    end
    add("Nobody remembers carving it. Nobody remembers lighting the candles either.", "C", nil, 10)
  elseif target.kind == "merchant" then
    add("Walk into her to see her wares. She takes renown, not coin.", "w")
    add("She has been down here longer than the stairs. Nobody asks how.", "C", nil, 10)
  else
    local d = e.def
    local bits = statBits(e, true)
    if d.slot == "weapon" then
      local dmg = Items.dmgOf(e)
      add(("Weapon: damage %d-%d"):format(dmg[1], dmg[2]) .. (bits ~= "" and (", " .. bits) or ""), "y")
    elseif d.slot then
      add((Game.SLOT_LABELS[d.slot] or "Gear") .. ": " .. (bits ~= "" and bits or "no stats"), "y")
    else add("Walk over it to pick it up.", "G", R.font.small) end
    cmp = Examine.compare(game, e)
    if cmp and cmp.worn then
      add("Wearing: " .. itemLine(cmp.worn), "G", nil, 10)
      if #cmp.deltas > 0 then add(deltaLine(cmp), "w", nil, 4) end
    end
    if e.pick then add("One of three: take it, and the others are gone.", "R", nil, 10) end
    if e.warded then add("That suit of armour is watching it.", "R", nil, 10) end
    add(d.desc or "", "C", nil, 10)
  end
  local headH = 96
  local bodyH = 0
  for _, r in ipairs(rows) do
    local _, wrapped = r[3]:getWrap(r[1], w - 40)
    r[5] = #wrapped * r[3]:getHeight()
    bodyH = bodyH + r[4] + r[5]
  end
  local h = headH + bodyH + 56

  -- the panel goes on the side away from the target
  local x = (sx + TS / 2 > R.W / 2) and 24 or (R.W - w - 24)
  local y = R.TOP + math.max(8, (R.VIEW_H - h) / 2)
  panel(x, y, w, h, lvl and lvl.colour or "c")
  love.graphics.setColor(1, 1, 1)
  sprite(e.sprite, x + 20, y + 20, e.boss and 3 or 4)
  love.graphics.setFont(R.font.med)
  if (e.quality or 0) ~= 0 then love.graphics.setColor(col(Items.qualityColour(e))) end
  love.graphics.printf(e.name, x + 96, y + 18, w - 112, "left")
  love.graphics.setFont(R.font.body)
  if cmp then
    local v = VERDICTS[cmp.verdict]
    love.graphics.setColor(col(v[2]))
    love.graphics.printf(v[1], x + 96, y + 56, w - 112, "left")
  elseif lvl then
    love.graphics.setColor(col(lvl.colour))
    love.graphics.printf("Threat: " .. lvl.label, x + 96, y + 56, w - 112, "left")
  else
    local tag = (ripples and "Trouble") or (target.kind == "merchant" and "Pedlar") or (target.kind == "vault" and "Vault")
      or (target.kind == "armoury" and "Dangerous") or (target.kind == "trap" and "Trap")
      or (target.kind == "altar" and "A gamble") or (target.kind == "furniture" and "Furniture") or (target.kind == "menhir" and "Cover") or (target.kind == "drift" and "Trouble") or "Item"
    love.graphics.setColor(col((target.kind == "merchant" and "m") or ((target.kind == "trap" or ripples) and "R")
      or (target.kind == "vault" and "C") or ((target.kind == "armoury" or target.kind == "altar") and "R") or "G"))
    love.graphics.printf(tag, x + 96, y + 56, w - 112, "left")
  end

  local ly = y + headH
  for _, r in ipairs(rows) do
    ly = ly + r[4]
    love.graphics.setFont(r[3])
    love.graphics.setColor(col(r[2]))
    love.graphics.printf(r[1], x + 20, ly, w - 40, "left")
    ly = ly + r[5]
  end

  love.graphics.setFont(R.font.small)
  love.graphics.setColor(col("y"))
  local hint = (count > 1) and (labels.l1 .. " / D-pad: next (" .. count .. " in view)    " .. labels.b .. ": back")
    or (labels.b .. ": back")
  love.graphics.printf(hint, x, y + h - 34, w, "center")
end

-- Aiming a throw (main.lua's "aim" mode): the line of flight, the monster it will hit, an oil
-- flask's splash, and a panel with the odds. aim = { index = pack index, list = targets, idx = n }.
local aimLine = {}
function R.drawAim(game, aim, labels)
  local entry = aim and game.player.inventory[aim.index]
  local target = aim and aim.list[aim.idx]
  if not entry or not target then return end
  local TS, d = R.TS, entry.def
  local m = target.hits
  local ox, oy = -math.floor(R.cam.x), R.TOP - math.floor(R.cam.y)
  local pulse = 0.6 + 0.4 * math.sin(R.time * 6)
  R.clip(0, R.TOP, R.W, R.VIEW_H)

  -- the other things it could be thrown at: small corner marks (red on the one aimed at, when
  -- something else is in the way)
  love.graphics.setLineWidth(2)
  for i, e in ipairs(aim.list) do
    if i ~= aim.idx or e.hits ~= e.monster then
      love.graphics.setColor(col(i == aim.idx and "R" or "y", i == aim.idx and pulse or 0.55))
      local sx, sy = ox + (e.monster.x - 1) * TS, oy + (e.monster.y - 1) * TS
      love.graphics.line(sx, sy + 10, sx, sy, sx + 10, sy)
      love.graphics.line(sx + TS - 10, sy + TS, sx + TS, sy + TS, sx + TS, sy + TS - 10)
    end
  end

  -- a flask's splash: the eight tiles around where it bursts
  local splashHero, drift = false, nil
  if d.burns then
    splashHero = Throwing.heroInSplash(game, m.x, m.y)
    for _, a in ipairs(Throwing.AROUND) do
      local x, y = m.x + a[1], m.y + a[2]
      if game.map:isVisible(x, y) and game.map:isWalkable(x, y) then
        local hero = (x == game.player.x and y == game.player.y)
        love.graphics.setColor(col(hero and "r" or "R", (hero and 0.45 or 0.22) * pulse))
        love.graphics.rectangle("fill", ox + (x - 1) * TS + 2, oy + (y - 1) * TS + 2, TS - 4, TS - 4, 4, 4)
      end
    end
    -- (and the whole of a spore drift, if it lands in one)
    drift = Drift.at(game.drifts, game.map, m.x, m.y)
    for i in pairs(drift and drift.zone or NONE) do
      if game.map.visible[i] then
        local x, y = game.map:xy(i)
        love.graphics.setColor(col("R", 0.35 * pulse))
        love.graphics.rectangle("fill", ox + (x - 1) * TS + 2, oy + (y - 1) * TS + 2, TS - 4, TS - 4, 4, 4)
      end
    end
  end

  -- the line of flight, as dots
  local line, n = Throwing.line(game.player.x, game.player.y, m.x, m.y, aimLine)
  love.graphics.setColor(col("y", 0.85))
  for k = 1, n - 1 do
    local cx, cy = ox + (line[2 * k - 1] - 0.5) * TS, oy + (line[2 * k] - 0.5) * TS
    love.graphics.rectangle("fill", cx - 4, cy - 4, 8, 8)
  end

  -- the reticle on whatever it will hit
  local sx, sy = ox + (m.x - 1) * TS, oy + (m.y - 1) * TS
  love.graphics.setLineWidth(3)
  love.graphics.setColor(col(d.burns and "R" or "y", pulse))
  love.graphics.rectangle("line", sx - 3, sy - 3, TS + 6, TS + 6, 4, 4)
  love.graphics.line(sx + TS / 2, sy - 12, sx + TS / 2, sy + 6)
  love.graphics.line(sx + TS / 2, sy + TS - 6, sx + TS / 2, sy + TS + 12)
  love.graphics.line(sx - 12, sy + TS / 2, sx + 6, sy + TS / 2)
  love.graphics.line(sx + TS - 6, sy + TS / 2, sx + TS + 12, sy + TS / 2)
  love.graphics.setLineWidth(1)
  love.graphics.setScissor()

  -- the panel, on the side away from the target
  local inWay = m ~= target.monster
  local w, h = 470, d.burns and 226 or 198
  if splashHero then h = h + 30 end
  if inWay then h = h + 28 end
  local x = (sx + TS / 2 > R.W / 2) and 24 or (R.W - w - 24)
  local y = R.TOP + math.max(8, (R.VIEW_H - h) / 2)
  panel(x, y, w, h, d.burns and "R" or "y")
  love.graphics.setColor(1, 1, 1)
  sprite(entry.sprite, x + 20, y + 18, 4)
  love.graphics.setFont(R.font.med)
  love.graphics.setColor(col("w"))
  love.graphics.printf(("%s  x%d"):format(entry.name, entry.count or 1), x + 96, y + 16, w - 112, "left")
  love.graphics.setFont(R.font.body)
  love.graphics.setColor(col("G"))
  love.graphics.printf("at the " .. m.name, x + 96, y + 54, w - 112, "left")

  local ly = y + 100
  if inWay then
    love.graphics.setColor(col("R"))
    love.graphics.printf(("It's in the way of the %s behind it."):format(target.monster.name), x + 20, ly - 4, w - 40, "left")
    ly = ly + 28
  end
  local lo, hi = game:throwDamage(d)
  love.graphics.setColor(col("w"))
  if d.burns then
    love.graphics.printf(("Burns %d-%d, armour or not"):format(lo, hi), x + 20, ly, w - 40, "left")
    local blast = drift and Drift.BLAZE or d.splash
    love.graphics.printf((drift and "Lights the spores: %d-%d to all in them" or "Splash %d-%d to everything next to it"):format(blast[1], blast[2]),
      x + 20, ly + 28, w - 40, "left")
    ly = ly + 56
  else
    local hit = math.floor(game:throwHitChance(d, m) * 100 + 0.5)
    love.graphics.printf(("Hit %d%%    Damage %d-%d"):format(hit, lo, hi), x + 20, ly, w - 40, "left")
    ly = ly + 28
  end
  love.graphics.setColor(col("G"))
  local dist = Throwing.distance(game.player.x, game.player.y, m.x, m.y)
  love.graphics.printf(("HP %d/%d    %d tile%s away"):format(m.hp, m.maxHp, dist, dist == 1 and "" or "s"),
    x + 20, ly, w - 40, "left")
  ly = ly + 28
  if splashHero then
    love.graphics.setColor(col("R", 0.75 + 0.25 * pulse))
    love.graphics.printf("Too close: the splash will reach you too!", x + 20, ly, w - 40, "left")
  end

  love.graphics.setFont(R.font.small)
  love.graphics.setColor(col("y"))
  local hint = labels.a .. ": throw    " .. labels.b .. ": cancel"
  if #aim.list > 1 then hint = "D-pad: next (" .. #aim.list .. ")    " .. hint end
  if aim.kinds and aim.kinds > 1 then hint = hint .. "    " .. labels.x .. ": switch" end
  love.graphics.printf(hint, x, y + h - 34, w, "center")
end

local MAP_LEGEND = {
  { "w", "You" }, { "y", "Stairs" }, { "B", "In view" }, { "b", "Explored", spare = true }, { "r", "Monster" },
  { "m", "Pedlar", when = "merchant" }, { "C", "Vault", when = "vault" },
  { "R", "Stone", when = "altar" },
}

function R.drawMapScreen(game)
  local img, info = mapImage(game)
  love.graphics.setColor(0, 0, 0, 0.8)
  love.graphics.rectangle("fill", 0, 0, R.W, R.H)

  local s = math.floor(math.min(1180 / info.w, 590 / info.h))
  local w, h = info.w * s, info.h * s
  local x = math.floor((R.W - w) / 2)
  local y = 70
  panel(x - 16, 12, w + 32, h + 108, "c")
  shadowText("FLOOR " .. info.depth .. " MAP", R.font.med, x, 22, w, "left", "w")
  love.graphics.setFont(R.font.body)
  local legendY = 27
  -- legend, right-aligned in the title row (laid out from the right; "Explored" gives way when
  -- there's both a pedlar and a vault or a stone to list)
  local rx = x + w
  for i = #MAP_LEGEND, 1, -1 do
    local e = MAP_LEGEND[i]
    local show = (not e.when or info[e.when]) and not (e.spare and info.merchant and (info.vault or info.altar))
    if show then
      rx = rx - R.font.body:getWidth(e[2])
      love.graphics.setColor(col("G"))
      love.graphics.print(e[2], rx, legendY)
      rx = rx - 24
      love.graphics.setColor(col(e[1]))
      love.graphics.rectangle("fill", rx, legendY + 4, 16, 16)
      rx = rx - 22
    end
  end

  love.graphics.setColor(1, 1, 1)
  love.graphics.draw(img, x, y, 0, s, s)

  -- remembered items, drawn as their sprites at 1x
  local spr = math.min(1, s / 16)
  local off = (s - 16 * spr) / 2
  love.graphics.setColor(1, 1, 1)
  for _, it in ipairs(info.items) do
    sprite(it.sprite, x + (it.x - 1) * s + off, y + (it.y - 1) * s + off, spr)
  end
  -- traps you've found
  local map = game.map
  for _, t in ipairs(game.traps or {}) do
    if t.found and map:isSeen(t.x, t.y) then
      sprite(Traps.defs[t.id].sprite, x + (t.x - 1) * s + off, y + (t.y - 1) * s + off, spr)
    end
  end
  -- monsters only while they are actually in view
  for _, m in ipairs(game.monsters) do
    if map:isVisible(m.x, m.y) then
      love.graphics.setColor(col("r"))
      love.graphics.rectangle("fill", x + (m.x - 1) * s - 1, y + (m.y - 1) * s - 1, s + 2, s + 2)
      love.graphics.setColor(1, 1, 1)
      sprite(m.sprite, x + (m.x - 1) * s + off, y + (m.y - 1) * s + off, spr)
    end
  end
  if info.stairs then
    -- a solid yellow cell with a pulsing ring: the sprite is unreadable this small
    local sx, sy = x + (info.stairs.x - 1) * s, y + (info.stairs.y - 1) * s
    local sc = info.sealed and "r" or "y"
    love.graphics.setColor(col(sc))
    love.graphics.rectangle("fill", sx - 2, sy - 2, s + 4, s + 4, 2, 2)
    local ring = 5 + 3 * math.sin(R.time * 4)
    love.graphics.setColor(col(sc, 0.7))
    love.graphics.setLineWidth(3)
    love.graphics.rectangle("line", sx - ring, sy - ring, s + ring * 2, s + ring * 2, 3, 3)
    love.graphics.setLineWidth(1)
  end
  if info.merchant then
    local mx, my = x + (info.merchant.x - 1) * s, y + (info.merchant.y - 1) * s
    love.graphics.setColor(col("m"))
    love.graphics.rectangle("fill", mx - 2, my - 2, s + 4, s + 4, 2, 2)
    love.graphics.setColor(1, 1, 1)
    sprite("merchant", mx + off, my + off, spr)
  end
  if info.vault then
    local vx, vy = x + (info.vault.x - 1) * s, y + (info.vault.y - 1) * s
    love.graphics.setColor(col("C"))
    love.graphics.rectangle("fill", vx - 2, vy - 2, s + 4, s + 4, 2, 2)
    love.graphics.setColor(1, 1, 1)
    sprite("door_locked", vx + off, vy + off, spr)
  end
  if info.altar then
    local ax, ay = x + (info.altar.x - 1) * s, y + (info.altar.y - 1) * s
    love.graphics.setColor(col("R"))
    love.graphics.rectangle("fill", ax - 2, ay - 2, s + 4, s + 4, 2, 2)
    love.graphics.setColor(1, 1, 1)
    sprite("altar", ax + off, ay + off, spr)
  end
  if info.armoury then
    -- crossed swords in the middle of an armoury still to be taken
    love.graphics.setColor(1, 1, 1)
    sprite("pip", x + (info.armoury.x - 0.5) * s - 16, y + (info.armoury.y - 0.5) * s - 16, 2)
  end
  -- the player: a pulsing ring that is always there, and a blinking sprite
  local p = game.player
  local px, py = x + (p.x - 1) * s, y + (p.y - 1) * s
  local pulse = 4 + 3 * math.sin(R.time * 6)
  love.graphics.setColor(col("w", 0.9))
  love.graphics.setLineWidth(3)
  love.graphics.rectangle("line", px - pulse, py - pulse, s + pulse * 2, s + pulse * 2, 3, 3)
  love.graphics.setLineWidth(1)
  if math.floor(R.time * 3) % 3 ~= 2 then
    love.graphics.setColor(1, 1, 1)
    sprite("player", px + off, py + off, spr)
  end

  love.graphics.setFont(R.font.body)
  love.graphics.setColor(col("y"))
  local hint = "Any button: back to the dungeon"
  if not info.stairs then hint = "Stairs not found yet.   " .. hint
  elseif info.sealed then hint = "The stairs (red) are barred until the boss falls.   " .. hint end
  love.graphics.printf(hint, x, y + h + 14, w, "center")
end

---------------------------------------------------------------------------
-- screens
---------------------------------------------------------------------------

local function tiledBackdrop()
  love.graphics.setColor(0.45, 0.47, 0.6)
  local TS = R.TS
  local ox = (R.time * 12) % TS
  for y = 0, math.ceil(R.H / TS) do
    for x = -1, math.ceil(R.W / TS) do
      local wx = x + math.floor(R.time * 12 / TS)
      local name = ((wx * 3 + y * 5) % 9 == 0 or y == 0 or y == 14) and "wall" or floorVariant(wx, y)
      sprite(name, x * TS - ox, y * TS)
    end
  end
end

-- New descent: who fell through the floor. Three cards; sel 1-3.
function R.drawOrigins(sel, labels)
  local Backgrounds = Game.Backgrounds
  love.graphics.setColor(1, 1, 1)
  tiledBackdrop()
  love.graphics.setColor(0, 0, 0, 0.72)
  love.graphics.rectangle("fill", 0, 0, R.W, R.H)
  shadowText("WHO FELL THROUGH THE FLOOR?", R.font.big, 0, 40, R.W, "center", "y")
  shadowText("Pell needs to know how to start the ballad.", R.font.body, 0, 100, R.W, "center", "G")
  local n = #Backgrounds.ORDER
  local cw, ch, gap = 380, 390, 22
  local x0 = (R.W - (n * cw + (n - 1) * gap)) / 2
  local y = 156
  for i, id in ipairs(Backgrounds.ORDER) do
    local d = Backgrounds.defs[id]
    local x = x0 + (i - 1) * (cw + gap)
    local on = (sel == i)
    panel(x, y, cw, ch, on and "y" or "K")
    if on then
      love.graphics.setColor(col("y", 0.08))
      love.graphics.rectangle("fill", x + 3, y + 3, cw - 6, ch - 6)
    end
    love.graphics.setColor(1, 1, 1)
    sprite(d.sprite, x + cw / 2 - 32, y + 18, 4)
    love.graphics.setFont(R.font.med)
    love.graphics.setColor(on and { 1, 1, 1 } or { col("w", 0.85) })
    love.graphics.printf(d.name, x + 12, y + 92, cw - 24, "center")
    love.graphics.setFont(R.font.body)
    love.graphics.setColor(col("C"))
    love.graphics.printf(d.tagline, x + 20, y + 132, cw - 40, "center")
    local ly = y + 200
    for _, list in ipairs({ { d.good, "l" }, { d.bad, "R" } }) do
      for _, line in ipairs(list[1] or {}) do
        love.graphics.setColor(col(list[2]))
        local _, wrapped = R.font.body:getWrap(line, cw - 40)
        love.graphics.printf(line, x + 20, ly, cw - 40, "center")
        ly = ly + #wrapped * R.font.body:getHeight() + 10
      end
    end
  end
  shadowText(labels.move .. ": choose      " .. labels.a .. ": descend      " .. labels.b .. ": back",
    R.font.body, 0, y + ch + 28, R.W, "center", "y")
end

---------------------------------------------------------------------------
-- the daily delve (src/core/daily.lua): today's hero, today's best, and the days before
---------------------------------------------------------------------------

R.DAILY_ROWS = 4

-- view: { today = day key, list = results, options = {labels}, sel = n, confirm = bool }
function R.drawDaily(view, labels)
  tiledBackdrop()
  love.graphics.setColor(0, 0, 0, 0.72)
  love.graphics.rectangle("fill", 0, 0, R.W, R.H)
  shadowText("DAILY DELVE", R.font.big, 0, 26, R.W, "center", "y")
  shadowText(Daily.long(view.today) .. ". The same dungeon for every try today.", R.font.body, 0, 84, R.W, "center", "G")

  local y, h = 126, 412
  local x, w = 60, 560
  local hero = Game.Backgrounds.get(Daily.background(view.today))
  local rec = Daily.find(view.list, view.today)
  local best = rec and rec.best
  panel(x, y, w, h, "y")
  love.graphics.setColor(1, 1, 1)
  sprite(hero.sprite, x + 28, y + 22, 5)
  shadowText("Today's hero", R.font.body, x + 130, y + 22, w - 150, "left", "G")
  shadowText(hero.name, R.font.med, x + 130, y + 50, w - 150, "left", "w")
  love.graphics.setFont(R.font.body)
  love.graphics.setColor(col("C"))
  love.graphics.printf(hero.tagline, x + 28, y + 116, w - 56, "left")
  love.graphics.setColor(col("g"))
  love.graphics.rectangle("fill", x + 24, y + 176, w - 48, 2)
  local rows
  if best then
    rows = {
      { "Best today", R.formatViewers(best.renown) .. " renown", "y" },
      { "Floor", tostring(best.floor) },
      best.won and { "Beaten", "The Landlord" } or { "Slain by", best.cause },
      { "Level", tostring(best.level) },
      { "Kills", tostring(best.kills) },
      { "Tries", tostring(rec.tries) },
    }
  else
    rows = {
      { "Best today", "Nothing yet" },
      { "Tries", tostring(rec and rec.tries or 0) },
    }
  end
  love.graphics.setFont(R.font.body)
  for i, r in ipairs(rows) do
    local ry = y + 192 + (i - 1) * 35
    love.graphics.setColor(col("G"))
    love.graphics.print(r[1], x + 28, ry)
    love.graphics.setColor(col(r[3] or "w"))
    love.graphics.print(r[2], x + 200, ry)
  end
  if not best then
    -- nothing to beat yet: what this hero brings instead (as on the background cards)
    local ly = y + 282
    for _, side in ipairs({ { hero.good, "l" }, { hero.bad, "R" } }) do
      love.graphics.setColor(col(side[2]))
      for _, line in ipairs(side[1] or {}) do
        local _, wrapped = R.font.body:getWrap(line, w - 56)
        love.graphics.printf(line, x + 28, ly, w - 56, "left")
        ly = ly + #wrapped * R.font.body:getHeight() + 4
      end
    end
  end

  -- the day's twist: the one rule that's different
  x = 660
  local tw = Twists.get(Daily.twist(view.today))
  if tw then
    panel(x, y, w, 146, "m")
    shadowText("Today's twist", R.font.body, x + 28, y + 14, w - 56, "left", "G")
    shadowText(tw.name, R.font.med, x + 28, y + 42, w - 56, "left", "y")
    love.graphics.setFont(R.font.body)
    love.graphics.setColor(col("w"))
    love.graphics.printf(tw.text, x + 28, y + 84, w - 56, "left")
    y, h = y + 160, h - 160
  end
  panel(x, y, w, h, "K")
  shadowText("Days before", R.font.body, x + 28, y + 18, 300, "left", "y")
  local streak = Daily.streak(view.list, view.today)
  if streak > 1 then
    shadowText(streak .. " days in a row", R.font.body, x, y + 18, w - 28, "right", "l")
  end
  love.graphics.setColor(col("g"))
  love.graphics.rectangle("fill", x + 24, y + 48, w - 48, 2)
  love.graphics.setFont(R.font.body)
  local n = 0
  for _, r in ipairs(view.list) do
    local b = r.best
    if b and r.day ~= view.today and n < R.DAILY_ROWS then
      n = n + 1
      local ry = y + 66 + (n - 1) * 48
      love.graphics.setColor(col("G"))
      love.graphics.print(Daily.short(r.day), x + 28, ry)
      love.graphics.setColor(1, 1, 1)
      local bh = legendHero(b)
      if bh then sprite(bh.sprite, x + 132, ry - 6, 2) end
      love.graphics.print("Floor " .. b.floor, x + 184, ry)
      if b.won then sprite("crown", x + 306, ry - 8, 2) end
      love.graphics.setColor(col("y"))
      love.graphics.printf(R.formatViewers(b.renown), x, ry, w - 28, "right")
    end
  end
  if n == 0 then
    love.graphics.setColor(col("G"))
    love.graphics.printf("Nothing here yet. Pell has left room for it.", x + 28, y + 130, w - 56, "center")
  end

  if view.confirm then
    shadowText("Start afresh? Your saved try will be lost.", R.font.med, 0, 566, R.W, "center", "w")
    shadowText(labels.a .. ": yes, start again      " .. labels.b .. ": no, keep it", R.font.med, 0, 616, R.W, "center", "y")
    return
  end
  local bw = 620
  local bx = (R.W - bw) / 2
  local top = #view.options > 1 and 560 or 584
  for i, label in ipairs(view.options) do
    local oy = top + (i - 1) * 48
    if i == view.sel then
      love.graphics.setColor(col("b"))
      love.graphics.rectangle("fill", bx, oy - 6, bw, 44, 4, 4)
    end
    love.graphics.setFont(R.font.med)
    love.graphics.setColor(i == view.sel and { 1, 1, 1 } or { col("G") })
    love.graphics.printf(label, bx, oy, bw, "center")
  end
  shadowText(labels.a .. ": choose      " .. labels.b .. ": back", R.font.body, 0, 672, R.W, "center", "y")
end

-- menu: nil for the plain "press A" title, or { options = {labels}, sel = n, confirm = bool }
-- when there is a saved run to continue.
function R.drawTitle(labels, version, menu)
  tiledBackdrop()
  local count = menu and not menu.confirm and #menu.options or 2
  local step = count > 3 and 44 or 50
  love.graphics.setColor(0, 0, 0, 0.55)
  love.graphics.rectangle("fill", 0, 140, R.W, 380 + count * step)
  love.graphics.setColor(1, 1, 1)
  sprite("player", R.W / 2 - 48, 160, 6)
  shadowText("HOLLOWDEEP", R.font.huge, 0, 270, R.W, "center", "y")
  shadowText("A torch, a bard, and a very long way down.", R.font.body, 0, 365, R.W, "center", "G")
  if menu and menu.confirm then
    shadowText("Start a new descent? Your saved run will be lost.", R.font.med, 0, 418, R.W, "center", "w")
    shadowText(labels.a .. ": yes, start again      " .. labels.b .. ": no, keep it", R.font.med, 0, 468, R.W, "center", "y")
  elseif menu then
    local w = 560
    local x = (R.W - w) / 2
    for i, label in ipairs(menu.options) do
      local oy = 408 + (i - 1) * step
      if i == menu.sel then
        love.graphics.setColor(col("b"))
        love.graphics.rectangle("fill", x, oy - 6, w, 44, 4, 4)
      end
      love.graphics.setFont(R.font.med)
      love.graphics.setColor(i == menu.sel and { 1, 1, 1 } or { col("G") })
      love.graphics.printf(label, x, oy, w, "center")
    end
  elseif math.floor(R.time * 2) % 2 == 0 then
    shadowText("Press " .. labels.a .. " to begin the descent", R.font.med, 0, 430, R.W, "center", "w")
  end
  if not (menu and menu.confirm) then
    shadowText(labels.start .. ": how to play", R.font.small, 0, menu and (408 + count * step + 7) or 490, R.W, "center", "g")
  end
  love.graphics.setFont(R.font.small)
  love.graphics.setColor(col("g"))
  love.graphics.printf("v" .. version, 0, R.H - 30, R.W - 16, "right")
end

-- Skip ahead (test runs): the bot playing the first floors, with a progress bar.
function R.drawSkipping(job, labels)
  tiledBackdrop()
  local g = job.game
  love.graphics.setColor(0, 0, 0, 0.7)
  love.graphics.rectangle("fill", 0, 170, R.W, 380)
  shadowText("SKIPPING AHEAD", R.font.huge, 0, 200, R.W, "center", "y")
  shadowText("Pell plays the first floors for you. He'll take the credit.", R.font.body, 0, 290, R.W, "center", "G")
  local bw, bh = 640, 28
  local bx, by = (R.W - bw) / 2, 350
  love.graphics.setColor(col("g"))
  love.graphics.rectangle("line", bx, by, bw, bh, 4, 4)
  love.graphics.setColor(col("y"))
  local fill = math.floor((bw - 8) * Skip.progress(job))
  if fill > 0 then love.graphics.rectangle("fill", bx + 4, by + 4, fill, bh - 8, 2, 2) end
  local p = g.player
  shadowText(("Floor %d of %d    Level %d    Turn %d"):format(g.depth, job.target, p.level, g.turn),
    R.font.med, 0, 400, R.W, "center", "w")
  shadowText(labels.b .. ": cancel", R.font.body, 0, 470, R.W, "center", "g")
end

-- The Landlord is beaten. sel: 1 retire, 2 keep delving.
R.VICTORY_CHOICES = {
  { "Go home a legend", "Ends the run here, alive. Into the Hall it goes." },
  { "Keep delving", "The stairs go on down. So does the danger." },
}

function R.drawVictory(game, sel, labels)
  love.graphics.setColor(0, 0, 0, 0.93)
  love.graphics.rectangle("fill", 0, 0, R.W, R.H)
  local bob = math.floor(math.sin(R.time * 2.5) * 4)
  love.graphics.setColor(col("y", 0.10 + 0.04 * math.sin(R.time * 3)))
  love.graphics.circle("fill", R.W / 2, 92, 96)
  love.graphics.circle("fill", R.W / 2, 92, 66)
  love.graphics.setColor(1, 1, 1)
  sprite("player", R.W / 2 - 40, 60, 5)
  sprite("crown", R.W / 2 - 32, 6 + bob, 4)
  shadowText("TAB SETTLED", R.font.huge, 0, 150, R.W, "center", "y")
  local said
  for i = #game.log, 1, -1 do
    if game.log[i].kind == "host" then said = game.log[i].text break end
  end
  if said then shadowText(said, R.font.body, 120, 240, R.W - 240, "center", "C") end
  local s, p = game.stats, game.player
  local rows = {
    { "Hero", ("Level %d %s"):format(p.level, Game.Backgrounds.get(game.background).name) },
    { "Turns", tostring(game.won and game.won.turn or game.turn) },
    { "Kills", tostring(s.kills) },
    { "Bosses", tostring(s.bossKills) },
    { "Potions", tostring(s.tonicsDrunk) },
    { "Biggest hit", tostring(s.maxHit) },
    { "Peak renown", R.formatViewers(game.peakViewers) },
    { "Feats", #game.achievements.order .. " / " .. #Achievements.defs },
  }
  local x, y, w = 200, 300, 880
  panel(x, y, w, 172, "y")
  love.graphics.setFont(R.font.body)
  for i, r in ipairs(rows) do
    local cx = x + 32 + ((i - 1) % 2) * (w / 2)
    local cy = y + 16 + math.floor((i - 1) / 2) * 36
    love.graphics.setColor(col("G"))
    love.graphics.print(r[1], cx, cy)
    love.graphics.setColor(1, 1, 1)
    love.graphics.print(r[2], cx + 170, cy)
  end
  local bw, bh, by = 430, 88, 500
  for i, c in ipairs(R.VICTORY_CHOICES) do
    local bx = x + (i - 1) * (bw + 20)
    panel(bx, by, bw, bh, i == sel and "y" or "K")
    if i == sel then
      love.graphics.setLineWidth(4)
      love.graphics.setColor(col("y"))
      love.graphics.rectangle("line", bx - 3, by - 3, bw + 6, bh + 6, 8, 8)
      love.graphics.setLineWidth(1)
    end
    shadowText(c[1], R.font.med, bx, by + 24, bw, "center", i == sel and "w" or "G")
  end
  shadowText(R.VICTORY_CHOICES[sel][2], R.font.body, 0, by + bh + 18, R.W, "center", "w")
  shadowText(labels.move .. ": choose      " .. labels.a .. ": decide", R.font.body, 0, by + bh + 56, R.W, "center", "y")
end

-- legendRank: where this run landed in the Hall of Legends, or nil.
-- daily: for a daily delve, { result = "first" | "best" | nil, record = the day's record }.
function R.drawGameOver(game, labels, legendRank, daily)
  love.graphics.setColor(0, 0, 0, 0.7)
  love.graphics.rectangle("fill", 0, 0, R.W, R.H)
  shadowText(game.retired and "HOME ALIVE" or "SLAIN", R.font.huge, 0, 90, R.W, "center", game.retired and "y" or "r")
  local last
  for i = #game.log, 1, -1 do
    if game.log[i].kind == "host" then last = game.log[i].text break end
  end
  if last then shadowText(last, R.font.body, 160, 190, R.W - 320, "center", "C") end
  local s = game.stats
  local lines = {
    game.retired and { "Beaten", "The Landlord, over a pint" } or { "Killed by", game.deathCause or "?" },
    { "Floor reached", tostring(game.depth) },
    { "Hero", ("Level %d %s"):format(game.player.level, Game.Backgrounds.get(game.background).name) },
    { "Kills", tostring(s.kills) },
    { "Peak renown", R.formatViewers(game.peakViewers) },
    { "Feats", #game.achievements.order .. " / " .. #Achievements.defs },
    { "Turns survived", tostring(game.turn) },
  }
  love.graphics.setFont(R.font.body)
  for i, l in ipairs(lines) do
    local y = 280 + (i - 1) * 38
    love.graphics.setColor(col("G"))
    love.graphics.printf(l[1], 0, y, R.W / 2 - 20, "right")
    love.graphics.setColor(1, 1, 1)
    love.graphics.printf(l[2], R.W / 2 + 20, y, R.W / 2 - 20, "left")
  end
  if daily then
    local day, text = Daily.short(game.daily), nil
    if daily.result then
      text = daily.result == "first" and ("Your first result for " .. day .. ".") or ("Your best yet for " .. day .. "!")
      if legendRank then text = text .. " Number " .. legendRank .. " in the Hall of Legends." end
    else
      local b = daily.record.best
      text = ("Your best for %s: %s renown, floor %d."):format(day, R.formatViewers(b.renown), b.floor)
    end
    shadowText(text, R.font.body, 0, 548, R.W, "center", daily.result and "l" or "G")
  elseif legendRank then
    local text = legendRank == 1 and "A new best! First in the Hall of Legends." or
      ("Into the Hall of Legends at number " .. legendRank .. ".")
    shadowText(text, R.font.body, 0, 548, R.W, "center", "l")
  end
  if math.floor(R.time * 2) % 2 == 0 then
    shadowText(labels.a .. (daily and ": daily delve      " or ": delve again      ") .. labels.b .. ": title screen", R.font.med, 0, 590, R.W, "center", "y")
  end
  shadowText(labels.x .. ": Hall of Legends", R.font.body, 0, 646, R.W, "center", "G")
end

---------------------------------------------------------------------------
-- frame
---------------------------------------------------------------------------

-- Scissor in game coordinates (works for both the canvas and the direct-to-screen path).
function R.clip(x, y, w, h)
  local v = R.view
  if R.direct then
    love.graphics.setScissor(math.floor(v.x + x * v.s), math.floor(v.y + y * v.s), math.ceil(w * v.s), math.ceil(h * v.s))
  else
    love.graphics.setScissor(x, y, w, h)
  end
end

local function fitWindow()
  local ww, wh = love.graphics.getDimensions()
  local s = math.min(ww / R.W, wh / R.H)
  R.view.s, R.view.x, R.view.y = s, math.floor((ww - R.W * s) / 2), math.floor((wh - R.H * s) / 2)
  return ww, wh
end

function R.beginFrame()
  if R.direct then
    fitWindow()
    love.graphics.clear(0, 0, 0, 1)
    love.graphics.push()
    love.graphics.translate(R.view.x, R.view.y)
    love.graphics.scale(R.view.s)
    love.graphics.setColor(0.06, 0.06, 0.1, 1)
    love.graphics.rectangle("fill", 0, 0, R.W, R.H)
  else
    love.graphics.setCanvas(R.canvas)
    love.graphics.clear(0.06, 0.06, 0.1, 1)
  end
end

-- Forces the screen fully opaque: in a browser, translucent drawing also lowers the alpha
-- of the WebGL surface and the web page would show through.
local function opaque(ww, wh)
  love.graphics.setColorMask(false, false, false, true)
  love.graphics.setColor(1, 1, 1, 1)
  love.graphics.rectangle("fill", 0, 0, ww, wh)
  love.graphics.setColorMask()
end

function R.endFrame()
  if R.direct then
    love.graphics.pop()
    opaque(love.graphics.getDimensions())
    return
  end
  love.graphics.setCanvas()
  love.graphics.clear(0, 0, 0, 1)
  local ww, wh = fitWindow()
  love.graphics.setColor(1, 1, 1)
  love.graphics.setBlendMode("replace")
  love.graphics.draw(R.canvas, R.view.x, R.view.y, 0, R.view.s, R.view.s)
  love.graphics.setBlendMode("alpha")
  opaque(ww, wh)
end

return R
