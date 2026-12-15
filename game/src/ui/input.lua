-- Turns keyboard and gamepad input into abstract buttons:
-- up, down, left, right, a, b, x, y, l1, r1, start, select.
-- Directions auto-repeat while held. When a gamepad is connected the keyboard is
-- ignored, so PortMaster's gptokeyb (which mirrors buttons as keys) can't double up.
-- Not in the browser build: there a paired or virtual controller must not switch the keyboard off.

local Input = {}

local KEYS = {
  up = "up", down = "down", left = "left", right = "right",
  -- number pad: also what Safari on a Mac reports for the arrow keys in the browser build
  kp8 = "up", kp2 = "down", kp4 = "left", kp6 = "right",
  z = "a", space = "a",
  x = "b", backspace = "b",
  c = "x", i = "x",
  v = "y",
  ["return"] = "start", escape = "start",
  tab = "select",
  m = "r1", q = "l1",
}

local PAD = {
  dpup = "up", dpdown = "down", dpleft = "left", dpright = "right",
  a = "a", b = "b", x = "x", y = "y",
  start = "start", back = "select", guide = "select",
  leftshoulder = "l1", rightshoulder = "r1",
}

local DIRECTIONS = { up = true, down = true, left = true, right = true }
local REPEAT_DELAY, REPEAT_RATE = 0.22, 0.10
local STICK_DEADZONE = 0.55

Input.queue = {}
Input.held = {}     -- button -> seconds held (directions only)
Input.sources = {}  -- button -> { key=true, pad=true, stick=true }
Input.swapAB = false
Input.isWeb = love and love.system and love.system.getOS() == "Web" or false
-- what the player last pressed, so on-screen hints can name keyboard keys or pad buttons
Input.lastSource = Input.isWeb and "key" or "pad"

local function padConnected()
  if not love.joystick then return false end
  for _, js in ipairs(love.joystick.getJoysticks()) do
    if js:isGamepad() then return true end
  end
  return false
end

local function press(button, source)
  Input.lastSource = (source == "key") and "key" or "pad"
  if Input.swapAB then
    if button == "a" then button = "b" elseif button == "b" then button = "a" end
  end
  if DIRECTIONS[button] then
    Input.sources[button] = Input.sources[button] or {}
    local wasHeld = next(Input.sources[button]) ~= nil
    Input.sources[button][source] = true
    if wasHeld then return end
    Input.held[button] = 0
  end
  Input.queue[#Input.queue + 1] = button
end

local function release(button, source)
  if Input.swapAB then
    if button == "a" then button = "b" elseif button == "b" then button = "a" end
  end
  if DIRECTIONS[button] and Input.sources[button] then
    Input.sources[button][source] = nil
    if next(Input.sources[button]) == nil then Input.held[button] = nil end
  end
end

function Input.keypressed(key)
  if padConnected() and not Input.isWeb then return end
  local b = KEYS[key]
  if b then press(b, "key") end
end

function Input.keyreleased(key)
  local b = KEYS[key]
  if b then release(b, "key") end
end

function Input.gamepadpressed(button)
  local b = PAD[button]
  if b then press(b, "pad") end
end

function Input.gamepadreleased(button)
  local b = PAD[button]
  if b then release(b, "pad") end
end

-- Raw joystick fallback for when SDL doesn't recognise the pad as a gamepad
-- (e.g. TrimUI stock firmware). LOVE button numbers are SDL index + 1.
-- TrimUI Smart Pro layout: B=0 A=1 Y=2 X=3 L1=4 R1=5 SELECT=6 START=7 MENU=8 (SDL indices).
Input.RAW = { [2] = "a", [1] = "b", [4] = "x", [3] = "y", [5] = "l1", [6] = "r1",
  [7] = "select", [8] = "start", [9] = "start" }

function Input.rawpressed(button)
  local b = Input.RAW[button]
  print("joystick button " .. tostring(button) .. " -> " .. tostring(b))
  if b then press(b, "pad") end
end

function Input.rawreleased(button)
  local b = Input.RAW[button]
  if b then release(b, "pad") end
end

local HAT = { u = { "up" }, d = { "down" }, l = { "left" }, r = { "right" },
  lu = { "left", "up" }, ld = { "left", "down" }, ru = { "right", "up" }, rd = { "right", "down" }, c = {} }
function Input.hat(direction)
  local want = {}
  for _, d in ipairs(HAT[direction] or {}) do want[d] = true end
  for _, d in ipairs({ "up", "down", "left", "right" }) do
    local has = Input.sources[d] and Input.sources[d].hat
    if want[d] and not has then press(d, "hat") elseif not want[d] and has then release(d, "hat") end
  end
end

local stick = { x = 0, y = 0 }
function Input.gamepadaxis(axis, value)
  if axis == "leftx" then stick.x = value elseif axis == "lefty" then stick.y = value else return end
  local want = {
    left = stick.x < -STICK_DEADZONE, right = stick.x > STICK_DEADZONE,
    up = stick.y < -STICK_DEADZONE, down = stick.y > STICK_DEADZONE,
  }
  for dir, on in pairs(want) do
    local has = Input.sources[dir] and Input.sources[dir].stick
    if on and not has then press(dir, "stick") elseif not on and has then release(dir, "stick") end
  end
end

function Input.update(dt)
  for button, t in pairs(Input.held) do
    local nt = t + dt
    if t < REPEAT_DELAY and nt >= REPEAT_DELAY then
      Input.queue[#Input.queue + 1] = button
      nt = REPEAT_DELAY
    elseif t >= REPEAT_DELAY then
      local before = math.floor((t - REPEAT_DELAY) / REPEAT_RATE)
      local after = math.floor((nt - REPEAT_DELAY) / REPEAT_RATE)
      if after > before then Input.queue[#Input.queue + 1] = button end
    end
    Input.held[button] = nt
  end
end

-- Returns the next pressed button, or nil.
function Input.pop()
  return table.remove(Input.queue, 1)
end

function Input.clear()
  Input.queue = {}
end

-- Forget everything held (the window lost focus: the key-up events may never arrive).
function Input.releaseAll()
  Input.queue, Input.held, Input.sources = {}, {}, {}
  stick.x, stick.y = 0, 0
end

-- Names for the on-screen hints: pad buttons, or the matching keys when playing on a keyboard.
local PAD_LABELS = { a = "A", b = "B", x = "X", y = "Y", l1 = "L1", r1 = "R1", start = "Start", select = "Select", move = "D-pad / stick" }
local KEY_LABELS = { a = "Z", b = "X", x = "C", y = "V", l1 = "Q", r1 = "M", start = "Enter", select = "Tab", move = "Arrow keys" }
function Input.labels()
  local src = (Input.lastSource == "key") and KEY_LABELS or PAD_LABELS
  local out = {}
  for k, v in pairs(src) do out[k] = v end
  if Input.swapAB then out.a, out.b = src.b, src.a end
  return out
end

-- Stop auto-repeat (e.g. when a monster comes into view) until the direction is pressed again.
function Input.cancelRepeat()
  for b in pairs(Input.held) do Input.held[b] = -math.huge end
end

return Input
