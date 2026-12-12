-- All drawing. Everything renders to a 1280x720 canvas that is scaled to fit the window,
-- so the game looks the same on the TrimUI Smart Pro (1280x720) and a desktop.

local Sprites = require("src.ui.sprites")
local Map = require("src.core.map")
local Items = require("src.core.items")
local Achievements = require("src.core.achievements")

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
  R.canvas = love.graphics.newCanvas(R.W, R.H)
  R.atlas, R.quads = Sprites.buildAtlas()
  R.font = {
    small = love.graphics.newFont(16),
    body = love.graphics.newFont(20),
    med = love.graphics.newFont(28),
    big = love.graphics.newFont(44),
    huge = love.graphics.newFont(76),
  }
  R.time = 0
  R.floaters = {}
  R.popup = nil
  R.cam = { x = 0, y = 0 }
  R.lastEventId = 0
  R.lastDepth = nil
end

-- Call whenever a new Game starts.
function R.attach(game)
  R.lastEventId = game.eventSeq
  R.floaters = {}
  R.popup = nil
  R.lastDepth = nil
end

---------------------------------------------------------------------------
-- update
---------------------------------------------------------------------------

local function cameraTarget(game)
  local p = game.player
  local tx = (p.x - 0.5) * R.TS - R.W / 2
  local ty = (p.y - 0.5) * R.TS - R.VIEW_H / 2
  tx = math.max(0, math.min(tx, game.map.w * R.TS - R.W))
  ty = math.max(0, math.min(ty, game.map.h * R.TS - R.VIEW_H))
  return tx, ty
end

function R.update(dt, game)
  R.time = R.time + dt
  if not game then return end

  local tx, ty = cameraTarget(game)
  if R.lastDepth ~= game.depth then
    R.cam.x, R.cam.y = tx, ty
    R.lastDepth = game.depth
  else
    local k = math.min(1, dt * 14)
    R.cam.x = R.cam.x + (tx - R.cam.x) * k
    R.cam.y = R.cam.y + (ty - R.cam.y) * k
  end

  for _, ev in ipairs(game.events) do
    if ev.id > R.lastEventId then
      R.lastEventId = ev.id
      local d = ev.data
      if ev.name == "damage" then
        local c = d.byPlayer and (d.crit and "y" or "w") or "R"
        R.floaters[#R.floaters + 1] = { x = d.x, y = d.y, text = tostring(d.amount) .. (d.crit and "!" or ""), c = c, t = 0 }
      elseif ev.name == "miss" then
        R.floaters[#R.floaters + 1] = { x = d.x, y = d.y, text = "miss", c = "g", t = 0 }
      elseif ev.name == "level_up" then
        R.floaters[#R.floaters + 1] = { x = game.player.x, y = game.player.y, text = "LEVEL UP", c = "l", t = 0, life = 1.4 }
      end
    end
  end

  for i = #R.floaters, 1, -1 do
    local f = R.floaters[i]
    f.t = f.t + dt
    if f.t > (f.life or 0.9) then table.remove(R.floaters, i) end
  end

  if R.popup then
    R.popup.t = R.popup.t + dt
    if R.popup.t > 3.2 then R.popup = nil end
  end
  if not R.popup and #game.popups > 0 then
    R.popup = table.remove(game.popups, 1)
    R.popup.t = 0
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

local function floorVariant(x, y)
  return ((x * 7 + y * 13 + x * y) % 11 == 0) and "floor2" or "floor"
end

---------------------------------------------------------------------------
-- world
---------------------------------------------------------------------------

function R.drawWorld(game)
  local map, p = game.map, game.player
  local TS = R.TS
  love.graphics.setScissor(0, R.TOP, R.W, R.VIEW_H)
  love.graphics.push()
  love.graphics.translate(-math.floor(R.cam.x), R.TOP - math.floor(R.cam.y))

  local x0 = math.max(1, math.floor(R.cam.x / TS) + 1)
  local y0 = math.max(1, math.floor(R.cam.y / TS) + 1)
  local x1 = math.min(map.w, x0 + math.ceil(R.W / TS) + 1)
  local y1 = math.min(map.h, y0 + math.ceil(R.VIEW_H / TS) + 1)

  for y = y0, y1 do
    for x = x0, x1 do
      local i = map:idx(x, y)
      if map.seen[i] then
        local t = map.tiles[i]
        local name
        if t == T.WALL then
          name = (map:get(x, y + 1) == T.WALL) and "wall_top" or "wall"
        elseif t == T.STAIRS then name = "stairs"
        else name = floorVariant(x, y) end
        if map.visible[i] then
          love.graphics.setColor(1, 1, 1)
        else
          love.graphics.setColor(0.36, 0.38, 0.52)
        end
        sprite(name, (x - 1) * TS, (y - 1) * TS)
        if t == T.STAIRS and map.visible[i] then
          local a = 0.18 + 0.12 * math.sin(R.time * 4)
          love.graphics.setColor(col("y", a))
          love.graphics.rectangle("fill", (x - 1) * TS, (y - 1) * TS, TS, TS)
        end
      end
    end
  end

  -- items (only where currently visible)
  love.graphics.setColor(1, 1, 1)
  for _, it in ipairs(game.items) do
    if map:isVisible(it.x, it.y) then
      local bob = math.floor(math.sin(R.time * 3 + it.x) * 2)
      sprite(it.sprite, (it.x - 1) * TS, (it.y - 1) * TS + bob)
    end
  end

  -- monsters
  for _, m in ipairs(game.monsters) do
    if map:isVisible(m.x, m.y) then
      love.graphics.setColor(1, 1, 1)
      sprite(m.sprite, (m.x - 1) * TS, (m.y - 1) * TS)
      if m.hp < m.maxHp then
        bar((m.x - 1) * TS + 4, (m.y - 1) * TS - 6, TS - 8, 7, m.hp / m.maxHp, "r")
      end
      if not m.awake then
        love.graphics.setFont(R.font.small)
        love.graphics.setColor(col("G", 0.8))
        love.graphics.print("z", (m.x - 1) * TS + TS - 12, (m.y - 1) * TS - 4 + math.sin(R.time * 2) * 3)
      end
    end
  end

  -- player
  love.graphics.setColor(1, 1, 1)
  if not game.dead then sprite("player", (p.x - 1) * TS, (p.y - 1) * TS) end

  -- floating numbers
  love.graphics.setFont(R.font.med)
  for _, f in ipairs(R.floaters) do
    local life = f.life or 0.9
    local a = 1 - (f.t / life) ^ 2
    local fx = (f.x - 0.5) * TS
    local fy = (f.y - 1) * TS - f.t * 40
    love.graphics.setColor(0, 0, 0, a * 0.8)
    love.graphics.printf(f.text, fx - 98, fy + 2, 200, "center")
    love.graphics.setColor(col(f.c, a))
    love.graphics.printf(f.text, fx - 100, fy, 200, "center")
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

  -- floor
  shadowText("FLOOR " .. game.depth, R.font.med, 0, 7, R.W, "center", "w")

  -- timer
  local tc, ttxt
  if game.overtime then
    tc, ttxt = "r", "OVERTIME"
  else
    tc = game.floorTimer <= 50 and "R" or "G"
    ttxt = "BREAK " .. game.floorTimer
  end
  love.graphics.setFont(R.font.body)
  love.graphics.setColor(col(tc))
  love.graphics.printf(ttxt, 760, 12, 160, "left")

  -- viewers
  local blink = (math.floor(R.time * 2) % 2 == 0)
  love.graphics.setColor(col("r", blink and 1 or 0.35))
  love.graphics.circle("fill", 968, 24, 7)
  love.graphics.setColor(col("r"))
  love.graphics.print("LIVE", 982, 12)
  love.graphics.setColor(col("y"))
  love.graphics.printf(R.formatViewers(game.viewers) .. " viewers", 1040, 12, 228, "right")

  -- buffs under the bar, top-left of the map
  if p.buffs.courage then
    love.graphics.setFont(R.font.small)
    love.graphics.setColor(col("y"))
    love.graphics.print("COURAGE " .. p.buffs.courage.turns, 16, R.TOP + 8)
  end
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
  if not pu then return end
  local slide = math.min(1, pu.t * 5)
  if pu.t > 2.9 then slide = math.max(0, 1 - (pu.t - 2.9) * 4) end
  local w, h = 700, 104
  local x = (R.W - w) / 2
  local y = R.TOP + 12 - (1 - slide) * 140
  panel(x, y, w, h, "y")
  love.graphics.setFont(R.font.small)
  love.graphics.setColor(col("y"))
  love.graphics.printf("ACHIEVEMENT UNLOCKED", x, y + 10, w, "center")
  love.graphics.setFont(R.font.med)
  love.graphics.setColor(1, 1, 1)
  love.graphics.printf(pu.title, x, y + 30, w, "center")
  love.graphics.setFont(R.font.small)
  love.graphics.setColor(col("G"))
  local reward = pu.reward and ("  Reward: " .. Items.tierName[pu.reward] .. " Fan Box") or ""
  love.graphics.printf(pu.text .. reward, x + 16, y + 68, w - 32, "center")
end

---------------------------------------------------------------------------
-- overlays
---------------------------------------------------------------------------

local function itemLine(it)
  local d = it.def
  local name = it.name
  if d.kind == "weapon" then name = ("%s  (%d-%d)"):format(name, d.dmg[1], d.dmg[2])
  elseif d.kind == "armor" then name = ("%s  (armour %d)"):format(name, d.armor) end
  if (it.count or 1) > 1 then name = name .. "   x" .. it.count end
  return name
end

R.INV_ROWS = 10

-- first visible row so that sel stays on screen
function R.inventoryScroll(sel, n)
  local rows = R.INV_ROWS
  if n <= rows then return 1 end
  local first = math.max(1, sel - math.floor(rows / 2))
  return math.min(first, n - rows + 1)
end

function R.drawInventory(game, sel, labels)
  local p = game.player
  local inv = p.inventory
  local x, y, w, h = 140, 70, 1000, 580
  panel(x, y, w, h, "c")
  local total = game:inventoryCount()
  shadowText(("POCKETS   %d item%s"):format(total, total == 1 and "" or "s"), R.font.med, x + 24, y + 16, 500, "left", "w")

  love.graphics.setFont(R.font.small)
  love.graphics.setColor(col("G"))
  love.graphics.print("Wielding: " .. (p.weapon and itemLine(p.weapon) or "your fists"), x + 560, y + 20)
  love.graphics.print("Wearing: " .. (p.armor and itemLine(p.armor) or "nothing protective"), x + 560, y + 42)

  local listY = y + 76
  if #inv == 0 then
    love.graphics.setFont(R.font.body)
    love.graphics.setColor(col("g"))
    love.graphics.print("Your pockets are empty. Much like your bank account.", x + 24, listY + 8)
  end
  local first = R.inventoryScroll(sel, #inv)
  local last = math.min(#inv, first + R.INV_ROWS - 1)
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
    love.graphics.setFont(R.font.body)
    love.graphics.setColor(i == sel and { 1, 1, 1 } or { col("G") })
    love.graphics.print(itemLine(it), x + 68, ry + 9)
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
    love.graphics.setFont(R.font.med)
    love.graphics.printf(it.name, dx + 96, listY + 22, 330, "left")
    love.graphics.setFont(R.font.body)
    love.graphics.setColor(col("G"))
    local desc = it.def.desc
    if (it.count or 1) > 1 then desc = desc .. "\n\nYou have " .. it.count .. "." end
    love.graphics.printf(desc, dx, listY + 100, 400, "left")
  end

  -- stats box
  local lo, hi = game:damageRange(p)
  love.graphics.setFont(R.font.small)
  love.graphics.setColor(col("g"))
  local sy = y + h - 150
  love.graphics.print(("Damage %d-%d    Armour %d    Level %d (%d/%d xp)"):format(lo, hi, game:armorOf(p), p.level, p.xp, p.xpNext), dx, sy)
  love.graphics.print(("Kills %d    Turn %d    Achievements %d/%d"):format(game.stats.kills, game.turn, #game.achievements.order, #Achievements.defs), dx, sy + 24)

  love.graphics.setFont(R.font.small)
  love.graphics.setColor(col("y"))
  love.graphics.printf(("%s Use / Equip one     Y Drop one     %s Back"):format(labels.a, labels.b), x, y + h - 36, w, "center")
end

function R.drawPause(sel, options)
  love.graphics.setColor(0, 0, 0, 0.6)
  love.graphics.rectangle("fill", 0, 0, R.W, R.H)
  local w, h = 520, 120 + #options * 52
  local x, y = (R.W - w) / 2, (R.H - h) / 2
  panel(x, y, w, h, "c")
  shadowText("PAUSED", R.font.big, x, y + 20, w, "center", "w")
  for i, label in ipairs(options) do
    local oy = y + 96 + (i - 1) * 52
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
  local x, y, w, h = 190, 60, 900, 600
  panel(x, y, w, h, "y")
  shadowText("HOW TO PLAY", R.font.big, x, y + 20, w, "center", "y")
  local lines = {
    "D-pad / stick     Move. Walk into a monster to attack it.",
    labels.a .. "                 Descend stairs / interact",
    labels.b .. "                 Wait a turn (you heal slowly when nothing is around)",
    "X                 Open your pockets (use, equip, drop)",
    "Y                 Quick-drink a Healing Tonic",
    "Start             Pause menu        Select     Message log",
    "",
    "Find the stairs on each floor before the commercial break ends.",
    "When the timer hits zero the producers send in extra monsters.",
    "Entertain the viewers: kills, crits and close calls grow your audience.",
    "Achievements earn Fan Boxes full of loot. Dying cancels the show.",
  }
  love.graphics.setFont(R.font.body)
  for i, l in ipairs(lines) do
    love.graphics.setColor(col(i <= 6 and "w" or "G"))
    love.graphics.print(l, x + 50, y + 96 + (i - 1) * 40)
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

function R.drawTitle(labels, version)
  tiledBackdrop()
  love.graphics.setColor(0, 0, 0, 0.55)
  love.graphics.rectangle("fill", 0, 140, R.W, 420)
  love.graphics.setColor(1, 1, 1)
  sprite("player", R.W / 2 - 48, 160, 6)
  shadowText("DUNGEON PRIMETIME", R.font.huge, 0, 270, R.W, "center", "y")
  shadowText("The galaxy's favourite dungeon game show. Survive. Entertain. Repeat.", R.font.body, 0, 365, R.W, "center", "G")
  if math.floor(R.time * 2) % 2 == 0 then
    shadowText("Press " .. labels.a .. " to go live", R.font.med, 0, 430, R.W, "center", "w")
  end
  shadowText("Start: how to play", R.font.small, 0, 490, R.W, "center", "g")
  love.graphics.setFont(R.font.small)
  love.graphics.setColor(col("g"))
  love.graphics.printf("v" .. version, 0, R.H - 30, R.W - 16, "right")
end

function R.drawGameOver(game, labels)
  love.graphics.setColor(0, 0, 0, 0.7)
  love.graphics.rectangle("fill", 0, 0, R.W, R.H)
  shadowText("CANCELLED", R.font.huge, 0, 90, R.W, "center", "r")
  local last
  for i = #game.log, 1, -1 do
    if game.log[i].kind == "host" then last = game.log[i].text break end
  end
  if last then shadowText(last, R.font.body, 160, 190, R.W - 320, "center", "C") end
  local s = game.stats
  local lines = {
    { "Killed by", game.deathCause or "?" },
    { "Floor reached", tostring(game.depth) },
    { "Level", tostring(game.player.level) },
    { "Kills", tostring(s.kills) },
    { "Peak audience", R.formatViewers(game.peakViewers) },
    { "Achievements", #game.achievements.order .. " / " .. #Achievements.defs },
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
  if math.floor(R.time * 2) % 2 == 0 then
    shadowText(labels.a .. ": new season      " .. labels.b .. ": title screen", R.font.med, 0, 590, R.W, "center", "y")
  end
end

---------------------------------------------------------------------------
-- frame
---------------------------------------------------------------------------

function R.beginFrame()
  love.graphics.setCanvas(R.canvas)
  love.graphics.clear(0.06, 0.06, 0.1, 1)
end

function R.endFrame()
  love.graphics.setCanvas()
  love.graphics.clear(0, 0, 0, 1)
  local ww, wh = love.graphics.getDimensions()
  local s = math.min(ww / R.W, wh / R.H)
  love.graphics.setColor(1, 1, 1)
  love.graphics.draw(R.canvas, math.floor((ww - R.W * s) / 2), math.floor((wh - R.H * s) / 2), 0, s, s)
end

return R
