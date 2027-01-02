-- Tiny chiptune synthesiser: renders sound specs into sample arrays. Pure Lua (no LOVE), so the
-- sounds are built at load time from these numbers alone (no audio files) and are unit tested.
--
-- A sound is a list of notes, played one after another (or from `at` seconds, for chords):
--   { wave = "square"|"triangle"|"saw"|"noise", f = start Hz, to = end Hz (slide), dur = seconds,
--     vol = 0..1, duty = 0..1 (square), at = start time, decay = how fast it fades (default 4) }

local Synth = {}

Synth.RATE = 22050

local TWO_PI = math.pi * 2

-- Deterministic noise (cosmetic, but the same sound every launch is nicer).
-- Park-Miller: the product stays below 2^53, so doubles keep it exact.
local function noiseGen(seed)
  local s = seed % 2147483647
  if s <= 0 then s = s + 2147483646 end
  return function()
    s = (s * 16807) % 2147483647
    return s / 1073741823.5 - 1
  end
end

local function wave(kind, phase, duty, noise)
  if kind == "square" then return (phase < (duty or 0.5)) and 1 or -1
  elseif kind == "triangle" then return phase < 0.5 and (phase * 4 - 1) or (3 - phase * 4)
  elseif kind == "saw" then return phase * 2 - 1
  elseif kind == "sine" then return math.sin(phase * TWO_PI)
  end
  return noise()
end

-- Total length of a sound in seconds.
function Synth.length(spec)
  local t, finish = 0, 0
  for _, n in ipairs(spec) do
    local start = n.at or t
    finish = math.max(finish, start + n.dur)
    t = start + n.dur
  end
  return finish
end

-- Returns an array of samples in [-1, 1] (and the sample count).
function Synth.render(spec, rate)
  rate = rate or Synth.RATE
  local count = math.max(1, math.floor(Synth.length(spec) * rate + 0.5))
  local out = {}
  for i = 1, count do out[i] = 0 end
  local t = 0
  for idx, n in ipairs(spec) do
    local start = n.at or t
    t = start + n.dur
    local first = math.floor(start * rate) + 1
    local len = math.floor(n.dur * rate)
    local noise = noiseGen(idx * 7919 + 17)
    local phase, vol = 0, n.vol or 0.5
    local f0, f1 = n.f or 440, n.to or n.f or 440
    local attack = math.min(len, math.floor(rate * 0.004))
    local decay = n.decay or 4
    -- noise is held for a few samples per "cycle" so its pitch follows f
    local held, holdLeft = 0, 0
    for j = 0, len - 1 do
      local k = first + j
      if k > count then break end
      local p = j / math.max(1, len)
      local f = f0 + (f1 - f0) * p
      local s
      if n.wave == "noise" then
        if holdLeft <= 0 then held = noise(); holdLeft = math.max(1, math.floor(rate / math.max(f, 1))) end
        holdLeft = holdLeft - 1
        s = held
      else
        s = wave(n.wave, phase, n.duty, noise)
        phase = phase + f / rate
        phase = phase - math.floor(phase)
      end
      local env = math.exp(-decay * p)
      if j < attack then env = env * (j / attack) end
      -- short fade at the very end so nothing clicks
      local tail = len - j
      if tail < 64 then env = env * (tail / 64) end
      out[k] = out[k] + s * vol * env
    end
  end
  for i = 1, count do
    local v = out[i]
    if v > 1 then out[i] = 1 elseif v < -1 then out[i] = -1 end
  end
  return out, count
end

-- Note frequency from semitones above A4 (440 Hz).
local function note(semi) return 440 * 2 ^ (semi / 12) end
Synth.note = note

-- The game's sounds. Short, mid-volume and soft-edged: they will play constantly.
Synth.sounds = {
  step = { { wave = "noise", f = 900, to = 500, dur = 0.035, vol = 0.15, decay = 6 } },
  hit = {
    { wave = "noise", f = 2400, to = 600, dur = 0.07, vol = 0.45, decay = 5 },
    { wave = "square", f = 220, to = 110, dur = 0.06, vol = 0.25, duty = 0.3, at = 0 },
  },
  crit = {
    { wave = "noise", f = 3200, to = 500, dur = 0.12, vol = 0.55, decay = 4 },
    { wave = "square", f = 520, to = 130, dur = 0.12, vol = 0.30, duty = 0.25, at = 0 },
  },
  hurt = {
    { wave = "square", f = 180, to = 70, dur = 0.14, vol = 0.40, duty = 0.5, decay = 3 },
    { wave = "noise", f = 1200, to = 300, dur = 0.08, vol = 0.25, at = 0 },
  },
  miss = { { wave = "noise", f = 5000, to = 2500, dur = 0.09, vol = 0.18, decay = 5 } },
  kill = {
    { wave = "square", f = 330, to = 90, dur = 0.16, vol = 0.35, duty = 0.5, decay = 3 },
    { wave = "noise", f = 900, to = 120, dur = 0.20, vol = 0.30, at = 0.02, decay = 4 },
  },
  pickup = {
    { wave = "square", f = note(3), dur = 0.05, vol = 0.25, duty = 0.25, decay = 2 },
    { wave = "square", f = note(10), dur = 0.08, vol = 0.25, duty = 0.25, decay = 3 },
  },
  drink = {
    { wave = "sine", f = 300, to = 700, dur = 0.08, vol = 0.35, decay = 1 },
    { wave = "sine", f = 400, to = 900, dur = 0.08, vol = 0.30, decay = 1 },
    { wave = "sine", f = 500, to = 1100, dur = 0.10, vol = 0.25, decay = 2 },
  },
  equip = {
    { wave = "noise", f = 6000, to = 3000, dur = 0.05, vol = 0.30, decay = 6 },
    { wave = "square", f = 880, dur = 0.06, vol = 0.15, duty = 0.15, at = 0.03, decay = 5 },
  },
  chest = {
    { wave = "square", f = note(3), dur = 0.07, vol = 0.22, duty = 0.25, decay = 1 },
    { wave = "square", f = note(7), dur = 0.07, vol = 0.22, duty = 0.25, decay = 1 },
    { wave = "square", f = note(10), dur = 0.07, vol = 0.22, duty = 0.25, decay = 1 },
    { wave = "square", f = note(15), dur = 0.16, vol = 0.24, duty = 0.25, decay = 3 },
  },
  -- a locked chest rattling: wooden knocks coming faster and faster (the chest reveal's shake)
  rattle = {
    { wave = "noise", f = 1400, to = 500, dur = 0.05, vol = 0.30, at = 0.00, decay = 6 },
    { wave = "noise", f = 1500, to = 500, dur = 0.05, vol = 0.32, at = 0.17, decay = 6 },
    { wave = "noise", f = 1600, to = 550, dur = 0.05, vol = 0.34, at = 0.31, decay = 6 },
    { wave = "noise", f = 1700, to = 550, dur = 0.05, vol = 0.36, at = 0.42, decay = 6 },
    { wave = "noise", f = 1800, to = 600, dur = 0.05, vol = 0.38, at = 0.51, decay = 6 },
    { wave = "noise", f = 1900, to = 600, dur = 0.05, vol = 0.40, at = 0.58, decay = 6 },
    { wave = "square", f = 110, to = 80, dur = 0.05, vol = 0.18, duty = 0.5, at = 0.00, decay = 5 },
    { wave = "square", f = 110, to = 80, dur = 0.05, vol = 0.18, duty = 0.5, at = 0.31, decay = 5 },
    { wave = "square", f = 110, to = 80, dur = 0.05, vol = 0.18, duty = 0.5, at = 0.51, decay = 5 },
  },
  -- a heavy door creaking open: a low groan sliding up, and a thud
  door = {
    { wave = "saw", f = 70, to = 140, dur = 0.22, vol = 0.18, decay = 1.5 },
    { wave = "noise", f = 500, to = 200, dur = 0.08, vol = 0.25, at = 0.16, decay = 5 },
  },
  -- a vault key landing: a bright jingle
  jingle = {
    { wave = "square", f = note(22), dur = 0.05, vol = 0.12, duty = 0.25, decay = 3 },
    { wave = "square", f = note(27), dur = 0.05, vol = 0.12, duty = 0.25, at = 0.06, decay = 3 },
    { wave = "square", f = note(24), dur = 0.05, vol = 0.12, duty = 0.25, at = 0.12, decay = 3 },
    { wave = "sine", f = note(31), dur = 0.18, vol = 0.14, at = 0.18, decay = 3 },
  },
  -- a vault door shut fast: two dull iron thumps
  locked = {
    { wave = "square", f = 150, to = 90, dur = 0.07, vol = 0.22, duty = 0.4, decay = 4 },
    { wave = "square", f = 150, to = 90, dur = 0.07, vol = 0.20, duty = 0.4, at = 0.11, decay = 4 },
  },
  -- and opening: tumblers clicking over, a bolt drawn back, a long iron groan and a glint of gold
  unlock = {
    { wave = "noise", f = 5000, to = 3000, dur = 0.03, vol = 0.28, decay = 6 },
    { wave = "noise", f = 4500, to = 2500, dur = 0.03, vol = 0.30, at = 0.09, decay = 6 },
    { wave = "square", f = 190, to = 80, dur = 0.12, vol = 0.30, duty = 0.4, at = 0.18, decay = 4 },
    { wave = "saw", f = 60, to = 120, dur = 0.40, vol = 0.18, at = 0.28, decay = 1.5 },
    { wave = "sine", f = note(15), dur = 0.12, vol = 0.18, at = 0.60, decay = 2 },
    { wave = "sine", f = note(19), dur = 0.12, vol = 0.18, at = 0.70, decay = 2 },
    { wave = "sine", f = note(22), dur = 0.35, vol = 0.20, at = 0.80, decay = 2 },
  },
  -- the Thirsty Stone drinking: three wet gulps, each lower, and a contented rumble
  gulp = {
    { wave = "sine", f = 520, to = 190, dur = 0.11, vol = 0.38, decay = 2 },
    { wave = "sine", f = 440, to = 160, dur = 0.11, vol = 0.38, at = 0.16, decay = 2 },
    { wave = "sine", f = 370, to = 130, dur = 0.13, vol = 0.40, at = 0.32, decay = 2 },
    { wave = "saw", f = 75, to = 52, dur = 0.35, vol = 0.18, at = 0.48, decay = 2 },
  },
  stairs = {
    { wave = "triangle", f = note(3), dur = 0.09, vol = 0.40, decay = 1 },
    { wave = "triangle", f = note(-2), dur = 0.09, vol = 0.40, decay = 1 },
    { wave = "triangle", f = note(-6), dur = 0.09, vol = 0.40, decay = 1 },
    { wave = "triangle", f = note(-9), dur = 0.22, vol = 0.40, decay = 3 },
  },
  levelup = {
    { wave = "square", f = note(3), dur = 0.08, vol = 0.22, duty = 0.5, decay = 1 },
    { wave = "square", f = note(7), dur = 0.08, vol = 0.22, duty = 0.5, decay = 1 },
    { wave = "square", f = note(10), dur = 0.08, vol = 0.22, duty = 0.5, decay = 1 },
    { wave = "square", f = note(15), dur = 0.30, vol = 0.24, duty = 0.5, decay = 2 },
    { wave = "triangle", f = note(-9), dur = 0.54, vol = 0.30, at = 0, decay = 2 },
  },
  -- a wayside shrine: a low bell in an empty chapel, and something humming a fifth above it
  shrine = {
    { wave = "sine", f = note(-17), dur = 1.5, vol = 0.30, decay = 1.4 },
    { wave = "sine", f = note(-5), dur = 1.5, vol = 0.16, at = 0, decay = 1.8 },
    { wave = "triangle", f = note(2), dur = 1.0, vol = 0.13, at = 0.35, decay = 1.6 },
    { wave = "triangle", f = note(7), dur = 0.9, vol = 0.11, at = 0.55, decay = 1.8 },
  },
  -- a god saying yes: the same bell, and the hum resolves upwards
  blessed = {
    { wave = "sine", f = note(-12), dur = 1.3, vol = 0.28, decay = 1.6 },
    { wave = "triangle", f = note(2), dur = 0.5, vol = 0.14, at = 0, decay = 2 },
    { wave = "triangle", f = note(7), dur = 0.5, vol = 0.14, at = 0.14, decay = 2 },
    { wave = "triangle", f = note(12), dur = 1.0, vol = 0.16, at = 0.28, decay = 2 },
    { wave = "sine", f = note(19), dur = 0.9, vol = 0.09, at = 0.42, decay = 2.5 },
  },
  -- a little fanfare: up a major arpeggio and a held chord
  feat = {
    { wave = "square", f = note(-2), dur = 0.09, vol = 0.20, duty = 0.25, decay = 1 },
    { wave = "square", f = note(2), dur = 0.09, vol = 0.20, duty = 0.25, decay = 1 },
    { wave = "square", f = note(5), dur = 0.09, vol = 0.20, duty = 0.25, decay = 1 },
    { wave = "square", f = note(10), dur = 0.40, vol = 0.20, duty = 0.25, decay = 2 },
    { wave = "square", f = note(14), dur = 0.40, vol = 0.14, duty = 0.5, at = 0.27, decay = 2 },
    { wave = "triangle", f = note(-14), dur = 0.67, vol = 0.32, at = 0, decay = 1.5 },
  },
  -- the last boss down: a slow brass-band climb to a big held chord
  victory = {
    { wave = "square", f = note(-9), dur = 0.16, vol = 0.18, duty = 0.5, at = 0.0, decay = 1 },
    { wave = "square", f = note(-5), dur = 0.16, vol = 0.18, duty = 0.5, at = 0.16, decay = 1 },
    { wave = "square", f = note(-2), dur = 0.16, vol = 0.18, duty = 0.5, at = 0.32, decay = 1 },
    { wave = "square", f = note(3), dur = 0.30, vol = 0.20, duty = 0.5, at = 0.48, decay = 1 },
    { wave = "square", f = note(1), dur = 0.15, vol = 0.18, duty = 0.5, at = 0.80, decay = 1 },
    { wave = "square", f = note(3), dur = 0.90, vol = 0.18, duty = 0.25, at = 0.96, decay = 1.5 },
    { wave = "square", f = note(7), dur = 0.90, vol = 0.14, duty = 0.25, at = 0.96, decay = 1.5 },
    { wave = "square", f = note(10), dur = 0.90, vol = 0.12, duty = 0.25, at = 0.96, decay = 1.5 },
    { wave = "triangle", f = note(-21), dur = 0.46, vol = 0.34, at = 0.0, decay = 1 },
    { wave = "triangle", f = note(-14), dur = 0.46, vol = 0.34, at = 0.48, decay = 1 },
    { wave = "triangle", f = note(-21), dur = 0.90, vol = 0.36, at = 0.96, decay = 1.5 },
  },
  -- a sad descending line, low down
  death = {
    { wave = "triangle", f = note(-17), dur = 0.28, vol = 0.55, decay = 1 },
    { wave = "triangle", f = note(-18), dur = 0.28, vol = 0.55, decay = 1 },
    { wave = "triangle", f = note(-19), dur = 0.28, vol = 0.55, decay = 1 },
    { wave = "triangle", f = note(-24), dur = 0.80, vol = 0.60, decay = 2 },
    { wave = "square", f = note(-12), to = note(-13), dur = 0.80, vol = 0.10, duty = 0.5, at = 0.84, decay = 3 },
  },
  arrow = { { wave = "noise", f = 7000, to = 2000, dur = 0.12, vol = 0.22, decay = 3 } },
  -- something whisked out of your pack: two quick plucks up, then scampering feet
  steal = {
    { wave = "square", f = note(10), dur = 0.04, vol = 0.18, duty = 0.25, decay = 3 },
    { wave = "square", f = note(17), dur = 0.05, vol = 0.18, duty = 0.25, at = 0.05, decay = 3 },
    { wave = "noise", f = 1200, to = 800, dur = 0.03, vol = 0.18, at = 0.14, decay = 6 },
    { wave = "noise", f = 1200, to = 800, dur = 0.03, vol = 0.16, at = 0.20, decay = 6 },
    { wave = "noise", f = 1200, to = 800, dur = 0.03, vol = 0.14, at = 0.26, decay = 6 },
  },
  -- a jelly coming apart: a wet wobble down, and a plop
  split = {
    { wave = "sine", f = 420, to = 160, dur = 0.16, vol = 0.40, decay = 2 },
    { wave = "sine", f = 260, to = 520, dur = 0.08, vol = 0.30, at = 0.15, decay = 3 },
  },
  -- a boathook cast and yanked: a whip of line out, a thunk, a heave back
  hook = {
    { wave = "noise", f = 2500, to = 6000, dur = 0.10, vol = 0.20, decay = 2 },
    { wave = "square", f = 300, to = 180, dur = 0.05, vol = 0.18, duty = 0.3, at = 0.10, decay = 5 },
    { wave = "saw", f = 140, to = 220, dur = 0.14, vol = 0.16, at = 0.15, decay = 3 },
  },
  -- something coming up out of the water: a slap and a wash of spray
  splash = {
    { wave = "noise", f = 900, to = 2600, dur = 0.10, vol = 0.32, decay = 2 },
    { wave = "noise", f = 2200, to = 500, dur = 0.28, vol = 0.22, at = 0.08, decay = 2.5 },
    { wave = "sine", f = 220, to = 110, dur = 0.12, vol = 0.28, at = 0, decay = 3 },
  },
  -- a Thunder Eel charging (ticks, climbing) and letting go (a crack and a buzz)
  crackle = {
    { wave = "noise", f = 5000, dur = 0.03, vol = 0.20, decay = 5 },
    { wave = "square", f = 180, dur = 0.05, vol = 0.12, duty = 0.2, at = 0.06, decay = 3 },
    { wave = "noise", f = 6000, dur = 0.03, vol = 0.22, at = 0.13, decay = 5 },
    { wave = "square", f = 240, dur = 0.05, vol = 0.13, duty = 0.2, at = 0.19, decay = 3 },
    { wave = "noise", f = 7000, dur = 0.04, vol = 0.24, at = 0.26, decay = 5 },
    { wave = "square", f = 320, to = 480, dur = 0.12, vol = 0.14, duty = 0.2, at = 0.31, decay = 2 },
  },
  zap = {
    { wave = "noise", f = 8000, to = 1200, dur = 0.16, vol = 0.38, decay = 2 },
    { wave = "saw", f = 520, to = 70, dur = 0.24, vol = 0.24, at = 0.01, decay = 2 },
    { wave = "square", f = 100, to = 60, dur = 0.26, vol = 0.14, duty = 0.2, at = 0.12, decay = 2 },
  },
  -- the Kelpie's wave: a rumble gathering, then a long wash of water
  wave = {
    { wave = "sine", f = 60, to = 110, dur = 0.22, vol = 0.40, decay = 1 },
    { wave = "noise", f = 500, to = 2400, dur = 0.20, vol = 0.28, at = 0.04, decay = 1 },
    { wave = "noise", f = 2600, to = 350, dur = 0.50, vol = 0.34, at = 0.20, decay = 2 },
  },
  -- the Ferryman's pole: the creak of it going back, and the long whoosh and knock of it coming round
  creak = {
    { wave = "saw", f = 90, to = 150, dur = 0.16, vol = 0.22, decay = 1 },
    { wave = "square", f = 210, to = 300, dur = 0.12, vol = 0.10, duty = 0.15, at = 0.12, decay = 2 },
  },
  swing = {
    { wave = "noise", f = 700, to = 3400, dur = 0.16, vol = 0.34, decay = 1 },
    { wave = "noise", f = 3400, to = 500, dur = 0.20, vol = 0.32, at = 0.14, decay = 2 },
    { wave = "square", f = 140, to = 70, dur = 0.10, vol = 0.26, duty = 0.4, at = 0.16, decay = 3 },
  },
  -- the Toad King: a wet two-part croak as he crouches, and the belly-flop when he lands
  croak = {
    { wave = "saw", f = 120, to = 85, dur = 0.10, vol = 0.30, decay = 1 },
    { wave = "square", f = 95, to = 150, dur = 0.18, vol = 0.22, duty = 0.2, at = 0.12, decay = 2 },
  },
  slam = {
    { wave = "square", f = 110, to = 40, dur = 0.22, vol = 0.40, duty = 0.5, decay = 2 },
    { wave = "noise", f = 1500, to = 200, dur = 0.34, vol = 0.40, at = 0.02, decay = 3 },
  },
  -- the Washerwoman: a long rising breath, and the keening itself, two voices sliding apart and down
  breath = {
    { wave = "noise", f = 300, to = 2600, dur = 0.55, vol = 0.26, decay = 0.5 },
  },
  keen = {
    { wave = "sine", f = 820, to = 1250, dur = 0.18, vol = 0.26, decay = 0.5 },
    { wave = "sine", f = 1250, to = 560, dur = 0.55, vol = 0.30, at = 0.17, decay = 1.5 },
    { wave = "saw", f = 620, to = 265, dur = 0.55, vol = 0.10, at = 0.17, decay = 1.5 },
  },
  -- a skeleton falling apart: a clatter of bones (short dry knocks, tumbling down)
  clatter = {
    { wave = "noise", f = 3200, to = 2400, dur = 0.03, vol = 0.30, decay = 6 },
    { wave = "square", f = 620, to = 520, dur = 0.03, vol = 0.12, duty = 0.2, at = 0.05, decay = 6 },
    { wave = "noise", f = 2600, to = 1800, dur = 0.03, vol = 0.26, at = 0.10, decay = 6 },
    { wave = "square", f = 480, to = 400, dur = 0.03, vol = 0.10, duty = 0.2, at = 0.17, decay = 6 },
    { wave = "noise", f = 2000, to = 1200, dur = 0.04, vol = 0.22, at = 0.25, decay = 6 },
  },
  -- and pulling itself back together: knocks climbing up, then a low groan
  reform = {
    { wave = "square", f = 400, dur = 0.03, vol = 0.12, duty = 0.2, decay = 6 },
    { wave = "square", f = 520, dur = 0.03, vol = 0.12, duty = 0.2, at = 0.06, decay = 6 },
    { wave = "square", f = 680, dur = 0.03, vol = 0.12, duty = 0.2, at = 0.12, decay = 6 },
    { wave = "saw", f = 110, to = 82, dur = 0.40, vol = 0.22, at = 0.18, decay = 2 },
  },
  -- a knife leaving the hand: a quick rising whoosh
  throw = {
    { wave = "noise", f = 1800, to = 6500, dur = 0.10, vol = 0.24, decay = 2 },
    { wave = "square", f = 900, to = 1400, dur = 0.04, vol = 0.06, duty = 0.2, at = 0.02, decay = 4 },
  },
  -- an oil flask bursting: glass, then a low roar of flame
  burst = {
    { wave = "noise", f = 7000, to = 4000, dur = 0.05, vol = 0.25, at = 0.18, decay = 5 },
    { wave = "noise", f = 900, to = 250, dur = 0.40, vol = 0.40, at = 0.20, decay = 2 },
    { wave = "saw", f = 90, to = 55, dur = 0.35, vol = 0.18, at = 0.20, decay = 2 },
  },
  -- a large man going through an oak table: the crack, the crash, the bits landing
  smash = {
    { wave = "square", f = 260, to = 70, dur = 0.08, vol = 0.30, duty = 0.4, decay = 3 },
    { wave = "noise", f = 1400, to = 200, dur = 0.30, vol = 0.42, at = 0.02, decay = 2.5 },
    { wave = "square", f = 520, to = 420, dur = 0.03, vol = 0.12, duty = 0.2, at = 0.30, decay = 6 },
    { wave = "square", f = 390, to = 320, dur = 0.03, vol = 0.10, duty = 0.2, at = 0.38, decay = 6 },
  },
  -- status effects: a sickly two-note sting, a hiss of flame, a ringing head
  sting = {
    { wave = "sine", f = note(4), to = note(-2), dur = 0.10, vol = 0.30, decay = 2 },
    { wave = "sine", f = note(-1), to = note(-8), dur = 0.14, vol = 0.26, at = 0.09, decay = 2 },
  },
  sizzle = {
    { wave = "noise", f = 6000, to = 3000, dur = 0.30, vol = 0.22, decay = 2 },
    { wave = "noise", f = 700, to = 300, dur = 0.25, vol = 0.18, at = 0.03, decay = 3 },
  },
  daze = {
    { wave = "sine", f = note(19), dur = 0.35, vol = 0.18, decay = 2.5 },
    { wave = "sine", f = note(20), dur = 0.35, vol = 0.14, at = 0, decay = 2.5 },
    { wave = "square", f = 140, to = 70, dur = 0.08, vol = 0.22, duty = 0.5, at = 0, decay = 3 },
  },
  -- traps: a spring and a clank of spikes; an alarm bell tolling; a little "aha" on spotting one
  clank = {
    { wave = "square", f = 900, to = 300, dur = 0.05, vol = 0.25, duty = 0.2, decay = 4 },
    { wave = "noise", f = 6000, to = 1500, dur = 0.12, vol = 0.35, at = 0.04, decay = 3 },
  },
  bell = {
    { wave = "sine", f = note(-5), dur = 0.9, vol = 0.35, decay = 1.2 },
    { wave = "sine", f = note(7), dur = 0.9, vol = 0.15, at = 0, decay = 1.6 },
    { wave = "sine", f = note(-5), dur = 0.9, vol = 0.25, at = 0.5, decay = 1.2 },
  },
  spot = {
    { wave = "square", f = note(12), dur = 0.05, vol = 0.15, duty = 0.25, decay = 3 },
    { wave = "square", f = note(19), dur = 0.08, vol = 0.15, duty = 0.25, at = 0.06, decay = 3 },
  },
  boss = {
    { wave = "saw", f = note(-33), dur = 0.6, vol = 0.30, decay = 1.5 },
    { wave = "saw", f = note(-27), dur = 0.6, vol = 0.22, at = 0, decay = 1.5 },
    { wave = "square", f = note(-21), to = note(-22), dur = 0.6, vol = 0.10, duty = 0.3, at = 0, decay = 2 },
  },
  boss_move = {
    { wave = "saw", f = 160, to = 60, dur = 0.25, vol = 0.35, decay = 2 },
    { wave = "noise", f = 700, to = 150, dur = 0.25, vol = 0.25, at = 0, decay = 2 },
  },
  warn = {
    { wave = "square", f = note(7), dur = 0.07, vol = 0.18, duty = 0.5, decay = 1 },
    { wave = "square", f = note(7), dur = 0.07, vol = 0.18, duty = 0.5, at = 0.14, decay = 1 },
  },
  dark = {
    { wave = "saw", f = 110, to = 55, dur = 0.7, vol = 0.30, decay = 1.5 },
    { wave = "noise", f = 300, to = 80, dur = 0.7, vol = 0.18, at = 0, decay = 2 },
  },
  menu = { { wave = "square", f = note(15), dur = 0.03, vol = 0.12, duty = 0.25, decay = 3 } },
}

return Synth
