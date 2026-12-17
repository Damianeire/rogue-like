-- Developer chat (F1): a note plus a screenshot, saved to <project>/.devnotes/ for Claude to pick up
-- with the /process-devnotes command. Development only:
--   * it only switches on when the game runs straight from the source folder (`love game`);
--   * src/dev/ is left out of every build, and tools/check_release.sh fails a build that has it.
-- While the window is open it takes every key, button and typed character, so nothing reaches the
-- game. The screenshot is the last finished frame, copied before the window is ever drawn.

local DevNotes = require("src.dev.devnotes")

local DevChat = {}

local W, H = 1280, 720
local PANEL = { x = 230, y = 170, w = 820, h = 380 }
local THUMB = { x = 24, y = 72, w = 320, h = 180 }
local BOX = { x = 364, y = 72, w = 432, h = 180 }
local SEND = { w = 150, h = 46 }

local cfg            -- from DevChat.init
local open = false
local text = ""
local shotData, shotImage
local openedAt = 0
local errorText
local toast, toastUntil = nil, 0
local keyRepeatWas
local output = {}    -- recent print / error lines
local selftest

---------------------------------------------------------------------------
-- where notes go
---------------------------------------------------------------------------

local function sourceDir()
  local src = love.filesystem.getSource()
  if not src or src:match("%.love$") then return nil end
  return src:gsub("[/\\]$", "")
end

-- True only when running from the source folder on a desktop (never a fused app, a .love
-- file, the handheld or the browser build). DP_NODEVCHAT=1 switches it off.
function DevChat.available()
  if os.getenv("DP_NODEVCHAT") == "1" then return false end
  if love.filesystem.isFused() then return false end
  if love.system.getOS() == "Web" then return false end
  local src = sourceDir()
  if not src then return false end
  local f = io.open(src .. "/main.lua", "r")
  if not f then return false end
  f:close()
  return true
end

-- <project>/.devnotes, the project being the folder that holds game/ (DP_DEVNOTES_DIR overrides).
function DevChat.notesDir()
  local env = os.getenv("DP_DEVNOTES_DIR")
  if env and env ~= "" then return env end
  local src = sourceDir()
  local root = src:match("^(.*)[/\\][^/\\]+$") or "."
  return root .. "/.devnotes"
end

local function mkdir(dir)
  if package.config:sub(1, 1) == "\\" then
    os.execute('mkdir "' .. dir .. '" 2>nul')
  else
    os.execute("mkdir -p '" .. dir:gsub("'", "'\\''") .. "'")
  end
end

local function exists(path)
  local f = io.open(path, "rb")
  if f then f:close() return true end
  return false
end

local function writeFile(path, data)
  local f, err = io.open(path, "wb")
  if not f then return false, err end
  f:write(data)
  f:close()
  return true
end

-- A free base name for this second: 2026-12-17_14-03-22, then _2, _3...
local function freeBase(dir, t)
  local base = DevNotes.stamp(t)
  local name, n = base, 1
  while exists(dir .. "/" .. name .. ".json") or exists(dir .. "/" .. name .. ".png") do
    n = n + 1
    name = base .. "_" .. n
  end
  return name
end

-- Writes <base>.png (if there is a shot) and <base>.json. Returns the base path or nil, error.
local function saveNote(note, image, extra)
  local dir = DevChat.notesDir()
  mkdir(dir)
  local t = os.time()
  local base = freeBase(dir, t)
  local shot
  if image then
    local ok, fileData = pcall(function() return image:encode("png") end)
    if ok and fileData and writeFile(dir .. "/" .. base .. ".png", fileData:getString()) then
      shot = base .. ".png"
    end
  end
  local ctxOk, context = pcall(cfg.context)
  if not ctxOk then context = { contextError = tostring(context) } end
  local rec = DevNotes.record(note, context, output, shot, t)
  if extra then for k, v in pairs(extra) do rec[k] = v end end
  local ok, err = writeFile(dir .. "/" .. base .. ".json", DevNotes.json(rec))
  if not ok then return nil, err end
  return dir .. "/" .. base
end

-- The last finished frame, straight from the game's canvas (nothing of this window is in it).
local function grabFrame()
  local canvas = cfg.canvas and cfg.canvas()
  if not canvas then return nil end
  if love.graphics.getCanvas() == canvas then love.graphics.setCanvas() end
  local ok, data = pcall(function() return canvas:newImageData() end)
  return ok and data or nil
end

---------------------------------------------------------------------------
-- recent output: print() and crashes
---------------------------------------------------------------------------

local function remember(line)
  output[#output + 1] = line
  if #output > DevNotes.OUTPUT_LINES * 2 then table.remove(output, 1) end
end

local function hookPrint()
  local original = print
  print = function(...)
    local parts = {}
    for i = 1, select("#", ...) do parts[#parts + 1] = tostring((select(i, ...))) end
    remember(os.date("%H:%M:%S ") .. table.concat(parts, "\t"))
    return original(...)
  end
end

-- A crash also leaves a note (status "new", kind "crash") with the error and traceback, then
-- LOVE's usual error screen takes over.
local function hookCrashes()
  local handler = love.errorhandler or love.errhand
  if not handler then return end
  love.errorhandler = function(msg)
    local trace = debug.traceback("", 2)
    pcall(function()
      remember("ERROR " .. tostring(msg))
      saveNote("(crash) " .. tostring(msg), grabFrame(), { kind = "crash", error = tostring(msg), traceback = trace })
    end)
    return handler(msg)
  end
end

---------------------------------------------------------------------------
-- open / close / send
---------------------------------------------------------------------------

function DevChat.isOpen() return open end

-- The game's context table as it would go into a note.
function DevChat.context() return cfg.context() end

local function openChat()
  shotData = grabFrame()
  shotImage = shotData and love.graphics.newImage(shotData) or nil
  if shotImage then shotImage:setFilter("linear", "linear") end
  text, errorText = "", nil
  open = true
  openedAt = love.timer.getTime()
  keyRepeatWas = love.keyboard.hasKeyRepeat()
  love.keyboard.setKeyRepeat(true)
  love.keyboard.setTextInput(true)
  if cfg.onOpen then cfg.onOpen() end
end

local function closeChat()
  open = false
  if shotImage then shotImage:release() end
  shotImage, shotData = nil, nil
  love.keyboard.setKeyRepeat(keyRepeatWas or false)
  if cfg.onClose then cfg.onClose() end
end

local function send()
  local note = DevNotes.clean(text)
  if note == "" then errorText = "Type a note first." return end
  local base, err = saveNote(note, shotData)
  if not base then errorText = "Couldn't save: " .. tostring(err) return end
  DevChat.lastSaved = base
  print("dev note saved: " .. base .. ".json")
  toast = "Note saved: " .. base:match("[^/\\]+[/\\][^/\\]+$")
  toastUntil = love.timer.getTime() + 3
  closeChat()
end

---------------------------------------------------------------------------
-- LOVE callbacks (main.lua passes these on; each returns true when it used the event)
---------------------------------------------------------------------------

-- Starts keeping recent print() output for notes. main.lua calls this as soon as the module loads.
local hooked = false
function DevChat.captureOutput()
  if hooked then return end
  hooked = true
  hookPrint()
end

-- cfg: context() -> table, canvas() -> Canvas, view -> { x, y, s }, fonts -> { small, body, med },
-- onOpen(), onClose()
function DevChat.init(c)
  cfg = c
  hookCrashes()
  local st = os.getenv("DP_DEVCHAT_SELFTEST")
  if st and st ~= "" then selftest = require("src.dev.selftest").new(DevChat, st) end
end

function DevChat.keypressed(key)
  if not open then
    if key == "f1" then openChat() return true end
    return false
  end
  if key == "escape" then closeChat()
  elseif key == "return" or key == "kpenter" then send()
  elseif key == "backspace" then
    local utf8 = require("utf8")
    local off = utf8.offset(text, -1)
    if off then text = text:sub(1, off - 1) end
  end
  return true
end

function DevChat.textinput(t)
  if not open then return false end
  -- the F1 press itself may arrive as text on some platforms: ignore anything in the first frames
  if love.timer.getTime() - openedAt < 0.05 then return true end
  if #text + #t <= DevNotes.MAX_NOTE then text = text .. t end
  return true
end

local function toPanel(x, y)
  local v = cfg.view
  return (x - v.x) / v.s - PANEL.x, (y - v.y) / v.s - PANEL.y
end

function DevChat.mousepressed(x, y, button)
  if not open then return false end
  local px, py = toPanel(x, y)
  local bx, by = PANEL.w - 24 - SEND.w, PANEL.h - 24 - SEND.h
  if button == 1 and px >= bx and px <= bx + SEND.w and py >= by and py <= by + SEND.h then send() end
  return true
end

function DevChat.update(dt)
  if selftest then selftest:update(dt) end
end

---------------------------------------------------------------------------
-- drawing (in window space, after the game's canvas is on screen)
---------------------------------------------------------------------------

local function contextLine()
  local ok, c = pcall(cfg.context)
  if not ok or type(c) ~= "table" then return "" end
  local bits = { c.screen or "?" }
  if c.floor then bits[#bits + 1] = "floor " .. c.floor end
  if c.player then bits[#bits + 1] = ("you at %d,%d"):format(c.player.x or 0, c.player.y or 0) end
  if c.turn then bits[#bits + 1] = "turn " .. c.turn end
  return table.concat(bits, "  -  ")
end

local function drawPanel()
  local f = cfg.fonts
  local x, y, w, h = PANEL.x, PANEL.y, PANEL.w, PANEL.h
  love.graphics.setColor(0, 0, 0, 0.55)
  love.graphics.rectangle("fill", 0, 0, W, H)
  love.graphics.setColor(0.10, 0.11, 0.17, 0.98)
  love.graphics.rectangle("fill", x, y, w, h, 8, 8)
  love.graphics.setLineWidth(3)
  love.graphics.setColor(1, 0.8, 0.46)
  love.graphics.rectangle("line", x, y, w, h, 8, 8)
  love.graphics.setLineWidth(1)

  love.graphics.setFont(f.med)
  love.graphics.print("DEV NOTE", x + 24, y + 18)
  love.graphics.setFont(f.small)
  love.graphics.setColor(0.58, 0.69, 0.76)
  love.graphics.printf(contextLine(), x + 200, y + 28, w - 224, "right")

  -- the screenshot, attached
  local tx, ty = x + THUMB.x, y + THUMB.y
  love.graphics.setColor(0.2, 0.24, 0.34)
  love.graphics.rectangle("fill", tx - 3, ty - 3, THUMB.w + 6, THUMB.h + 6, 3, 3)
  if shotImage then
    love.graphics.setColor(1, 1, 1)
    love.graphics.draw(shotImage, tx, ty, 0, THUMB.w / shotImage:getWidth(), THUMB.h / shotImage:getHeight())
  else
    love.graphics.setColor(0.58, 0.69, 0.76)
    love.graphics.setFont(f.body)
    love.graphics.printf("(no screenshot)", tx, ty + THUMB.h / 2 - 12, THUMB.w, "center")
  end
  love.graphics.setFont(f.small)
  love.graphics.setColor(0.58, 0.69, 0.76)
  love.graphics.print("screenshot attached", tx, ty + THUMB.h + 8)

  -- the note being typed
  local bx, by = x + BOX.x, y + BOX.y
  love.graphics.setColor(0.04, 0.05, 0.09)
  love.graphics.rectangle("fill", bx, by, BOX.w, BOX.h, 4, 4)
  love.graphics.setColor(0.25, 0.65, 0.96)
  love.graphics.rectangle("line", bx, by, BOX.w, BOX.h, 4, 4)
  love.graphics.setFont(f.body)
  local caret = (math.floor(love.timer.getTime() * 2) % 2 == 0) and "|" or ""
  if text == "" then
    love.graphics.setColor(0.4, 0.45, 0.55)
    love.graphics.printf("What's wrong? Type a short note.", bx + 12, by + 10, BOX.w - 24, "left")
    love.graphics.setColor(1, 1, 1)
    love.graphics.print(caret, bx + 10, by + 10)
  else
    love.graphics.setColor(1, 1, 1)
    love.graphics.printf(text .. caret, bx + 12, by + 10, BOX.w - 24, "left")
  end
  love.graphics.setFont(f.small)
  love.graphics.setColor(0.4, 0.45, 0.55)
  love.graphics.printf(("%d/%d"):format(#text, DevNotes.MAX_NOTE), bx, by + BOX.h + 8, BOX.w, "right")

  -- send button and hints
  local sx, sy = x + w - 24 - SEND.w, y + h - 24 - SEND.h
  love.graphics.setColor(0.22, 0.72, 0.39)
  love.graphics.rectangle("fill", sx, sy, SEND.w, SEND.h, 6, 6)
  love.graphics.setColor(1, 1, 1)
  love.graphics.setFont(f.body)
  love.graphics.printf("Send", sx, sy + 12, SEND.w, "center")
  love.graphics.setColor(0.58, 0.69, 0.76)
  love.graphics.print("Enter: send     Esc: close, back to the game", x + 24, y + h - 54)
  if errorText then
    love.graphics.setColor(0.94, 0.49, 0.34)
    love.graphics.print(errorText, x + 24, y + h - 30)
  end
end

local function drawToast()
  local f = cfg.fonts
  love.graphics.setFont(f.body)
  local tw = f.body:getWidth(toast) + 32
  local x = (W - tw) / 2
  love.graphics.setColor(0.10, 0.11, 0.17, 0.95)
  love.graphics.rectangle("fill", x, 60, tw, 40, 6, 6)
  love.graphics.setColor(0.22, 0.72, 0.39)
  love.graphics.rectangle("line", x, 60, tw, 40, 6, 6)
  love.graphics.setColor(1, 1, 1)
  love.graphics.print(toast, x + 16, 70)
end

function DevChat.draw()
  local showToast = toast and love.timer.getTime() < toastUntil
  if not open and not showToast then return end
  local v = cfg.view
  love.graphics.push("all")
  love.graphics.translate(v.x, v.y)
  love.graphics.scale(v.s)
  if open then drawPanel() elseif showToast then drawToast() end
  love.graphics.pop()
end

return DevChat
