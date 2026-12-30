-- Plays the tunes from src/ui/tunes.lua: one for the floor's theme, another once a boss has seen
-- you, and Mother Gannet's while you're near her. A tune is rendered a couple of milliseconds a frame and then loops as an ordinary sound,
-- so it costs nothing to play. Every audio call is guarded: no audio, no music, no crash.

local Tunes = require("src.ui.tunes")

local Music = { ok = false, level = "high", current = nil }

Music.LEVELS = { "high", "low", "off" }
local VOLUME = { high = 0.6, low = 0.28, off = 0 }

local BUDGET = 0.002       -- seconds of rendering per frame
local PIECE = 512          -- samples rendered between looks at the clock
local FADE_OUT, FADE_IN = 0.8, 1.5

local ready = {}           -- tune id -> looping source (the floor's theme and the boss at most)
local job                  -- the tune being rendered: { id, tune, data, at, total }
local buffer = {}
local fade = 0             -- 0..1, the playing tune's place in its fade

local function guard(f, ...)
  local ok, err = pcall(f, ...)
  if not ok then
    print("music disabled: " .. tostring(err))
    Music.ok, job, ready, Music.current = false, nil, {}, nil
  end
  return ok
end

function Music.load()
  Music.ok = (love.audio and love.sound) and true or false
end

function Music.nextLevel(level)
  for i, l in ipairs(Music.LEVELS) do
    if l == level then return Music.LEVELS[i % #Music.LEVELS + 1] end
  end
  return "high"
end

function Music.setLevel(level)
  Music.level = VOLUME[level] and level or "high"
end

-- How near Mother Gannet (in steps, more or less) you have to be to hear her.
Music.EARSHOT = 7

-- Which tune suits the moment, and which to have ready next. Nil: silence.
-- game: the run on screen, or nil on the title screens.
function Music.choose(game)
  if not game then return "cellars" end
  if game.dead then return nil end
  local theme, b = Tunes.forDepth(game.depth), game.boss
  if b and b.hp > 0 then
    if b.seen then return "boss", theme end
    return theme, "boss"
  end
  local mc, p = game.merchant, game.player
  if mc then
    if mc.seen and math.abs(mc.x - p.x) + math.abs(mc.y - p.y) <= Music.EARSHOT then return "gannet", theme end
    return theme, "gannet"
  end
  return theme
end

local function render(id)
  if ready[id] then return end
  if not job or job.id ~= id then
    local tune = Tunes.compose(id)
    local total = Tunes.samples(tune)
    job = { id = id, tune = tune, total = total, at = 0, data = love.sound.newSoundData(total, Tunes.RATE, 16, 1) }
  end
  local t0 = love.timer.getTime()
  local data = job.data
  repeat
    local n = math.min(PIECE, job.total - job.at)
    Tunes.mix(job.tune, buffer, job.at, n)
    for i = 1, n do data:setSample(job.at + i - 1, buffer[i]) end
    job.at = job.at + n
  until job.at >= job.total or love.timer.getTime() - t0 > BUDGET
  if job.at >= job.total then
    local src = love.audio.newSource(data, "static")
    src:setLooping(true)
    src:setVolume(0)
    ready[id] = src
    job = nil
  end
end

local function step(dt, game)
  local want, nextUp = Music.choose(game)
  if Music.level == "off" then want, nextUp = nil, nil end
  -- render what's wanted now, then what will be wanted soon
  if want and not ready[want] then render(want)
  elseif nextUp and not ready[nextUp] then render(nextUp) end

  local cur = Music.current
  if cur and cur ~= want and (not want or ready[want]) then
    -- the old tune fades (it plays on until the new one is ready)
    fade = fade - dt / FADE_OUT
    if fade <= 0 then
      ready[cur]:stop()
      Music.current, cur, fade = nil, nil, 0
    end
  elseif cur and fade < 1 then
    fade = math.min(1, fade + dt / FADE_IN)
  end
  if not cur and want and ready[want] then
    -- let go of tunes from floors gone by
    for id in pairs(ready) do
      if id ~= want and id ~= nextUp then ready[id] = nil end
    end
    ready[want]:setVolume(0)
    ready[want]:play()
    Music.current, cur, fade = want, want, 0
  end
  if cur then ready[cur]:setVolume(fade * VOLUME[Music.level]) end
end

function Music.update(dt, game)
  if Music.ok then guard(step, dt, game) end
end

return Music
