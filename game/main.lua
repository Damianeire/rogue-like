-- Dungeon Primetime: entry point and screen state machine.
--
-- Command-line options (for testing; LOVE passes them after the game folder):
--   --seed N          fixed seed
--   --autoplay N      let the bot play N turns before the first frame
--   --mode M          start in: title | play | inventory | pause | help | log | map | gameover
--   --screenshot F    save the first frame to file F (absolute path) and quit
--   --reveal          reveal the floor layout after autoplay (map screen testing)
--   --floor N         start on floor N (boss floors are 3, 6, 9, ...)

local Game = require("src.core.game")
local Bot = require("src.core.bot")
local Input = require("src.ui.input")
local Render = require("src.ui.render")
local Settings = require("src.ui.settings")

local state = {
  mode = "title",     -- title, play, inventory, pause, help, log, map, gameover
  game = nil,
  invSel = 1,
  pauseSel = 1,
  helpReturn = "title",
  deathTimer = 0,
}

local opts = {}
local screenshotFrames = 0

local function labels()
  return Input.labels()
end

local function newGame(seed)
  state.game = Game.new(seed or (os.time() + math.floor(love.timer.getTime() * 1000)))
  Render.attach(state.game)
  state.mode = "play"
  state.deathTimer = 0
  Input.clear()
end

local function parseArgs(args)
  local i = 1
  while args and i <= #args do
    local a = args[i]
    if a == "--seed" then opts.seed = tonumber(args[i + 1]); i = i + 1
    elseif a == "--autoplay" then opts.autoplay = tonumber(args[i + 1]); i = i + 1
    elseif a == "--mode" then opts.mode = args[i + 1]; i = i + 1
    elseif a == "--screenshot" then opts.screenshot = args[i + 1]; i = i + 1
    elseif a == "--reveal" then opts.reveal = true
    elseif a == "--floor" then opts.floor = tonumber(args[i + 1]); i = i + 1
    end
    i = i + 1
  end
end

function love.load(args)
  parseArgs(args)
  Render.load()
  Settings.load()
  Input.swapAB = Settings.values.swapAB

  if opts.mode and opts.mode ~= "title" then
    newGame(opts.seed or 1)
    local g = state.game
    if opts.floor and opts.floor > 1 then g:newFloor(opts.floor) end
    if opts.mode == "gameover" then
      local n = 0
      while not g.dead and n < 20000 do Bot.step(g); n = n + 1 end
    else
      for _ = 1, opts.autoplay or 0 do
        if g.dead then break end
        Bot.step(g)
      end
    end
    if opts.reveal then g.map:revealAll() end
    -- show the end state without leftover floaters or a half-finished popup
    Render.attach(g)
    g.popups = {}
    state.mode = g.dead and "gameover" or opts.mode
    if state.mode == "help" then state.helpReturn = "play" end
    Render.update(0, g)
  end
end

---------------------------------------------------------------------------
-- input handling per screen
---------------------------------------------------------------------------

local DIR = { up = { 0, -1 }, down = { 0, 1 }, left = { -1, 0 }, right = { 1, 0 } }

local function quickTonic(g)
  for i, it in ipairs(g.player.inventory) do
    if it.def.effect == "heal" then
      g:playerAction({ type = "use", index = i })
      return
    end
  end
  g:message("No Healing Tonics. The audience leans forward.", "bad")
end

-- Pause menu entries as { id, label } so the order can change freely.
local function pauseOptions()
  return {
    { "resume", "Resume" },
    { "swap", "Swap A/B buttons: " .. (Input.swapAB and "ON" or "OFF") },
    { "minimap", "Minimap: " .. (Settings.values.minimap and "ON" or "OFF") },
    { "help", "How to play" },
    { "log", "Message log" },
    { "title", "Quit to title" },
    { "quit", "Quit game" },
  }
end

local function pauseLabels()
  local out = {}
  for i, o in ipairs(pauseOptions()) do out[i] = o[2] end
  return out
end

local handlers = {}

function handlers.title(b)
  if b == "a" then newGame(opts.seed)
  elseif b == "start" then state.helpReturn = "title"; state.mode = "help" end
end

function handlers.help()
  state.mode = state.helpReturn
end

function handlers.log()
  state.mode = "play"
end

function handlers.map()
  state.mode = "play"
  Input.cancelRepeat()
end

function handlers.play(b)
  local g = state.game
  if g.dead then return end
  local visibleBefore = #g:visibleMonsters()
  if DIR[b] then
    g:playerAction({ type = "move", dx = DIR[b][1], dy = DIR[b][2] })
  elseif b == "a" then
    g:playerAction({ type = "interact" })
  elseif b == "b" then
    g:playerAction({ type = "wait" })
  elseif b == "x" then
    state.mode = "inventory"
    state.invSel = math.max(1, math.min(state.invSel, #g.player.inventory))
    Input.cancelRepeat()
  elseif b == "y" then
    quickTonic(g)
  elseif b == "start" then
    state.mode = "pause"
    state.pauseSel = 1
    Input.cancelRepeat()
  elseif b == "select" then
    state.mode = "log"
  elseif b == "r1" then
    state.mode = "map"
    Input.cancelRepeat()
  end
  -- stop running when something new shows up
  if #g:visibleMonsters() > visibleBefore then Input.cancelRepeat() end
end

function handlers.inventory(b)
  local g = state.game
  local n = #g.player.inventory
  if b == "up" then state.invSel = state.invSel > 1 and state.invSel - 1 or math.max(1, n)
  elseif b == "down" then state.invSel = state.invSel < n and state.invSel + 1 or 1
  elseif b == "a" then
    if n > 0 then
      g:playerAction({ type = "use", index = state.invSel })
      state.invSel = math.max(1, math.min(state.invSel, #g.player.inventory))
      if g.dead then state.mode = "play" end
    end
  elseif b == "y" then
    if n > 0 then
      g:playerAction({ type = "drop", index = state.invSel })
      state.invSel = math.max(1, math.min(state.invSel, #g.player.inventory))
    end
  elseif b == "b" or b == "x" or b == "start" then
    state.mode = "play"
  end
end

function handlers.pause(b)
  local options = pauseOptions()
  if b == "up" then state.pauseSel = state.pauseSel > 1 and state.pauseSel - 1 or #options
  elseif b == "down" then state.pauseSel = state.pauseSel < #options and state.pauseSel + 1 or 1
  elseif b == "b" or b == "start" then state.mode = "play"
  elseif b == "a" then
    local id = options[state.pauseSel][1]
    if id == "resume" then state.mode = "play"
    elseif id == "swap" then
      Input.swapAB = not Input.swapAB
      Settings.values.swapAB = Input.swapAB
      Settings.save()
    elseif id == "minimap" then
      Settings.values.minimap = not Settings.values.minimap
      Settings.save()
    elseif id == "help" then state.helpReturn = "pause"; state.mode = "help"
    elseif id == "log" then state.mode = "log"
    elseif id == "title" then state.mode = "title"; state.game = nil
    elseif id == "quit" then love.event.quit() end
  end
end

function handlers.gameover(b)
  if b == "a" then newGame()
  elseif b == "b" then state.mode = "title"; state.game = nil end
end

---------------------------------------------------------------------------
-- LOVE callbacks
---------------------------------------------------------------------------

function love.update(dt)
  Input.update(dt)
  local b = Input.pop()
  while b do
    local h = handlers[state.mode]
    if h then h(b) end
    b = Input.pop()
  end

  local g = state.game
  if g and g.dead and state.mode == "play" then
    state.deathTimer = state.deathTimer + dt
    if state.deathTimer > 1.6 then state.mode = "gameover"; Input.clear() end
  end
  Render.update(dt, (state.mode ~= "title") and g or nil)
end

function love.draw()
  Render.beginFrame()
  local g = state.game
  local L = labels()
  if state.mode == "title" or (state.mode == "help" and state.helpReturn == "title") then
    Render.drawTitle(L, Game.VERSION)
  elseif g then
    Render.drawWorld(g)
    Render.drawHUD(g)
    Render.drawLog(g)
    if state.mode == "play" and Settings.values.minimap and not g.dead then Render.drawMinimap(g) end
    Render.drawPopup()
    if state.mode == "inventory" then Render.drawInventory(g, state.invSel, L)
    elseif state.mode == "pause" then Render.drawPause(state.pauseSel, pauseLabels())
    elseif state.mode == "map" then Render.drawMapScreen(g)
    elseif state.mode == "log" then Render.drawFullLog(g)
    elseif state.mode == "gameover" then Render.drawGameOver(g, L) end
  end
  if state.mode == "help" then Render.drawHelp(L) end
  Render.endFrame()

  if opts.screenshot then
    screenshotFrames = screenshotFrames + 1
    if screenshotFrames == 3 then
      love.graphics.captureScreenshot(function(img)
        local data = (Render.canvas and Render.canvas:newImageData() or img):encode("png")
        local f = assert(io.open(opts.screenshot, "wb"))
        f:write(data:getString())
        f:close()
        love.event.quit()
      end)
    end
  end
end

function love.keypressed(key) Input.keypressed(key) end
function love.focus(f) if not f then Input.releaseAll() end end
function love.keyreleased(key) Input.keyreleased(key) end
function love.gamepadpressed(_, button) Input.gamepadpressed(button) end
function love.gamepadreleased(_, button) Input.gamepadreleased(button) end
function love.gamepadaxis(_, axis, value) Input.gamepadaxis(axis, value) end

-- raw joystick fallback (pads SDL doesn't know as gamepads)
function love.joystickpressed(js, button) if not js:isGamepad() then Input.rawpressed(button) end end
function love.joystickreleased(js, button) if not js:isGamepad() then Input.rawreleased(button) end end
function love.joystickhat(js, _, direction) if not js:isGamepad() then Input.hat(direction) end end
function love.joystickaxis(js, axis, value)
  if js:isGamepad() then return end
  if axis == 1 then Input.gamepadaxis("leftx", value) elseif axis == 2 then Input.gamepadaxis("lefty", value) end
end
function love.joystickadded(js)
  print(("joystick added: %s gamepad=%s guid=%s buttons=%d hats=%d axes=%d"):format(
    js:getName(), tostring(js:isGamepad()), js:getGUID(), js:getButtonCount(), js:getHatCount(), js:getAxisCount()))
end
