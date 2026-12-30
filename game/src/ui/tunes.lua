-- The music, as numbers: one slow loop for each floor theme, a fast one for bosses and a jaunty one
-- for Mother Gannet. Pure Lua
-- (no LOVE), so it is unit tested; src/ui/music.lua plays it.
--
-- Nothing is recorded. Each tune has a mode, a pace, a chord for each bar and some habits, and
-- compose() writes the parts from those with its own fixed dice, so a tune is the same every
-- launch. The melody keeps to a rule that can't sound wrong: notes on the strong beats belong to
-- the bar's chord, and the ones between move by step within the mode. A phrase comes back several
-- times in a tune, which is what makes it a tune.
--
-- Pitches are semitones from A4, as in synth.lua.

local RNG = require("src.core.rng")
local Themes = require("src.core.themes")

local Tunes = {}

Tunes.RATE = 22050
Tunes.SLOTS = 8            -- a bar is eight quavers
Tunes.CHORD_BARS = 4       -- a phrase is four bars, one chord each

-- A: the tune. a: the tune with another ending. B: an answer, higher up. -: the lute alone.
local FORM = { "A", "a", "B", "A", "-", "a" }

-- Rhythms for one bar, in quavers; a negative number is a rest.
local GENTLE = { { 4, 4 }, { 3, 1, 4 }, { 2, 2, 4 }, { 6, 2 }, { 4, 2, 2 } }
local SPARSE = { { 8 }, { 6, 2 }, { 4, 4 }, { -2, 2, 4 }, { 4, -4 } }
local BOUNCY = { { 2, 1, 1, 2, 2 }, { 3, 1, 2, 2 }, { 2, 2, 3, 1 }, { 1, 1, 2, 4 }, { 3, 3, 2 } }
local FIERCE = { { 2, 2, 2, 2 }, { 3, 3, 2 }, { 1, 1, 2, 2, 2 }, { 4, 1, 1, 2 } }

-- root: the home note; chords: scale steps (0 = home) for the four bars of A and of B.
-- gain: louder or softer, so the tunes sit level (sparse ones would seem quiet).
-- arp: which chord notes the lute plucks on each quaver (0 rests; 4 is the first, an octave up).
Tunes.defs = {
  cellars = {   -- a tavern song remembered from further down than you'd like
    seed = 3, bpm = 88, root = -7, scale = { 0, 2, 3, 5, 7, 9, 10 }, a = { 0, 3, 0, 6 }, b = { 2, 6, 3, 0 },
    rhythms = GENTLE, arp = { 1, 3, 4, 3, 2, 3, 4, 3 }, lead = "reed", bass = "walk",
  },
  crypt = {     -- slow, with long notes and a lot of dark between them
    seed = 5, bpm = 66, root = -12, scale = { 0, 2, 3, 5, 7, 8, 10 }, gain = 1.4, a = { 0, 5, 3, 4 }, b = { 5, 6, 2, 0 },
    rhythms = SPARSE, arp = { 1, 0, 2, 0, 3, 0, 2, 0 }, lead = "chime", bass = "drone",
  },
  fungal = {    -- odd and bouncy: something with spots is watching you
    seed = 8, bpm = 100, root = -4, scale = { 0, 2, 4, 6, 7, 9, 11 }, a = { 0, 1, 0, 4 }, b = { 5, 1, 4, 0 },
    rhythms = BOUNCY, arp = { 1, 0, 3, 2, 0, 3, 4, 0 }, lead = "pluck", bass = "hop",
  },
  flooded = {   -- ripples running down over long low notes
    seed = 13, bpm = 60, root = -8, scale = { 0, 2, 3, 5, 7, 8, 10 }, gain = 1.35, a = { 0, 6, 5, 6 }, b = { 2, 6, 3, 4 },
    rhythms = SPARSE, arp = { 4, 3, 2, 1, 4, 3, 2, 3 }, lead = "reed", bass = "drone",
  },
  gannet = {    -- Mother Gannet hums while she adds up what you owe
    seed = 34, bpm = 112, root = -2, scale = { 0, 2, 4, 5, 7, 9, 10 }, a = { 0, 3, 6, 0 }, b = { 3, 0, 4, 0 },
    rhythms = BOUNCY, arp = { 1, 3, 0, 3, 2, 3, 0, 3 }, lead = "pluck", bass = "hop",
  },
  boss = {      -- drums
    seed = 21, bpm = 138, root = -7, scale = { 0, 2, 3, 5, 7, 8, 10 }, a = { 0, 0, 5, 6 }, b = { 3, 0, 5, 4 },
    rhythms = FIERCE, arp = { 1, 1, 4, 1, 1, 3, 1, 2 }, lead = "horn", bass = "drive", drums = true,
  },
}

-- How each part sounds. vol; decay (per second); attack (seconds); ring: how much longer than
-- its written length a note may sound; octave: above or below the tune's root.
Tunes.VOICES = {
  reed  = { wave = "reed", vol = 0.17, decay = 0.9, attack = 0.05, ring = 1.0, octave = 1 },
  chime = { wave = "chime", vol = 0.17, decay = 1.6, attack = 0.004, ring = 1.8, octave = 1 },
  pluck = { wave = "reed", vol = 0.21, decay = 5, attack = 0.004, ring = 1.6, octave = 1 },
  horn  = { wave = "horn", vol = 0.15, decay = 1.5, attack = 0.02, ring = 0.95, octave = 1 },
  lute  = { wave = "reed", vol = 0.11, decay = 4, attack = 0.004, ring = 2.5, octave = 0 },
  bass  = { wave = "reed", vol = 0.26, decay = 1.2, attack = 0.01, ring = 1.0, octave = -1 },
  tom   = { wave = "sine", vol = 0.40, decay = 14, attack = 0.002 },
}

-- The tune for a floor theme.
function Tunes.forDepth(depth)
  return Themes.forDepth(depth).id
end

-- Scale step (0 = home, 7 = an octave up, negatives below) -> semitones from home.
local function pitch(def, step)
  return def.scale[step % 7 + 1] + 12 * math.floor(step / 7)
end

local function inChord(step, chord)
  local d = (step - chord) % 7
  return d == 0 or d == 2 or d == 4
end
Tunes.inChord = inChord

-- The chord note nearest to `step`, never `avoid` if there's another as near.
local function toChord(step, chord, avoid)
  for d = 0, 3 do
    for _, s in ipairs({ step + d, step - d }) do
      if s ~= avoid and inChord(s, chord) then return s end
    end
  end
  return step
end

local LOW, HIGH = -1, 9    -- the melody's range in scale steps

-- Four bars of melody: a list of { slot (from the phrase's start), len, step }.
local function phrase(def, chords, rng, centre)
  local out = {}
  local at = centre
  -- the same rhythm for bars 1 and 3: a phrase that rhymes
  local r1, r2 = rng:pick(def.rhythms), rng:pick(def.rhythms)
  local bars = { r1, r2, r1, nil }
  local drift = { 1, 1, -1, -1 }         -- up, then home again
  for bar = 1, 4 do
    local chord, slot = chords[bar], 0
    local rhythm = bars[bar] or { 4, 4 }
    for k, len in ipairs(rhythm) do
      if len > 0 then
        local step
        if slot % 4 == 0 then
          step = toChord(at + drift[bar] * rng:int(0, 2), chord, out[#out] and out[#out].step)
        else
          step = at + (rng:chance(0.7) and drift[bar] or -drift[bar])
        end
        if step > HIGH then step = slot % 4 == 0 and toChord(step - 3, chord) or step - 2 end
        if step < LOW then step = slot % 4 == 0 and toChord(step + 3, chord) or step + 2 end
        if bar == 4 and k == #rhythm then step = toChord(centre, chord) end
        out[#out + 1] = { slot = (bar - 1) * Tunes.SLOTS + slot, len = len, step = step }
        at = step
      end
      slot = slot + math.abs(len)
    end
  end
  return out
end

-- The same phrase with a new last bar: one long note, back at home's end of the chord.
local function newEnding(src, chords)
  local out = {}
  for _, n in ipairs(src) do
    if n.slot < 3 * Tunes.SLOTS then out[#out + 1] = n end
  end
  out[#out + 1] = { slot = 3 * Tunes.SLOTS, len = 8, step = toChord(out[#out].step, chords[4], out[#out].step) }
  return out
end

local BASS = {   -- { slot, length, step above the chord's root }
  walk = { { 0, 4, 0 }, { 4, 2, 4 }, { 6, 2, 2 } },
  drone = { { 0, 8, 0 } },
  hop = { { 0, 2, 0 }, { 3, 1, 4 }, { 4, 2, 0 }, { 6, 1, 4 } },
  drive = { { 0, 1, 0 }, { 1, 1, 0 }, { 2, 1, 0 }, { 3, 1, 0 }, { 4, 1, 0 }, { 5, 1, 0 }, { 6, 1, 4 }, { 7, 1, 2 } },
}
local DRUMS = { { 0, 1 }, { 3, 0.6 }, { 4, 0.9 }, { 6, 0.6 }, { 7, 0.5 } }

-- Writes the tune: { secs = loop length, notes = { { at, dur, f, to, wave, vol, decay, attack, part } } }
-- in order of time. A note near the end rings on over the start (see Tunes.mix).
function Tunes.compose(id)
  local def = Tunes.defs[id]
  local rng = RNG.stream("tune", def.seed)
  local slotSecs = 30 / def.bpm
  local tune = { id = id, bars = #FORM * Tunes.CHORD_BARS, notes = {}, melody = {} }
  tune.secs = tune.bars * Tunes.SLOTS * slotSecs

  local function add(part, slot, len, semis, vol)
    local v = Tunes.VOICES[part]
    tune.notes[#tune.notes + 1] = {
      at = slot * slotSecs, dur = len * slotSecs * v.ring, part = part,
      f = 440 * 2 ^ ((def.root + 12 * v.octave + semis) / 12),
      wave = v.wave, vol = v.vol * (vol or 1) * (def.gain or 1), decay = v.decay, attack = v.attack,
    }
  end

  local A = phrase(def, def.a, rng, 2)
  local B = phrase(def, def.b, rng, 5)
  local parts = { A = A, a = newEnding(A, def.a), B = B }
  for f, kind in ipairs(FORM) do
    local base = (f - 1) * Tunes.CHORD_BARS * Tunes.SLOTS
    local chords = kind == "B" and def.b or def.a
    for _, n in ipairs(parts[kind] or {}) do
      add(def.lead, base + n.slot, n.len, pitch(def, n.step))
      -- the walls answer, three quavers late
      add(def.lead, base + n.slot + 3, n.len, pitch(def, n.step), 0.28)
      tune.melody[#tune.melody + 1] = { slot = base + n.slot, len = n.len, step = n.step,
        chord = chords[math.floor(n.slot / Tunes.SLOTS) + 1] }
    end
    for bar = 1, Tunes.CHORD_BARS do
      local chord, start = chords[bar], base + (bar - 1) * Tunes.SLOTS
      for slot = 0, Tunes.SLOTS - 1 do
        local k = def.arp[slot + 1]
        if k > 0 then
          add("lute", start + slot, 1, pitch(def, chord + (k == 4 and 7 or (k - 1) * 2)), slot == 0 and 1.15 or 0.9)
        end
      end
      for _, b in ipairs(BASS[def.bass]) do add("bass", start + b[1], b[2], pitch(def, chord + b[3])) end
      if def.drums then
        for _, d in ipairs(DRUMS) do
          local v = Tunes.VOICES.tom
          tune.notes[#tune.notes + 1] = { at = (start + d[1]) * slotSecs, dur = 0.22, part = "tom", f = 130, to = 48,
            wave = v.wave, vol = v.vol * d[2], decay = v.decay, attack = v.attack }
        end
      end
    end
  end
  -- the echo of the last bar belongs at the start of the loop
  for _, n in ipairs(tune.notes) do
    if n.at >= tune.secs then n.at = n.at - tune.secs end
  end
  table.sort(tune.notes, function(x, y)
    if x.at ~= y.at then return x.at < y.at end
    if x.part ~= y.part then return x.part < y.part end
    return x.f < y.f
  end)
  return tune
end

---------------------------------------------------------------------------
-- rendering, a piece at a time (the handheld draws frames in between)
---------------------------------------------------------------------------

function Tunes.samples(tune)
  return math.floor(tune.secs * Tunes.RATE + 0.5)
end

local floor, exp, sin, TWO_PI = math.floor, math.exp, math.sin, math.pi * 2

-- Adds samples j0..j1 of a note (counted from its start) to out[o + j].
local function mixNote(n, out, o, j0, j1)
  local rate, wave = Tunes.RATE, n.wave
  local len = floor(n.dur * rate)
  if j1 > len - 1 then j1 = len - 1 end
  if j1 < j0 then return end
  local inc = n.f / rate
  local bend = n.to and (n.to - n.f) / rate / (2 * len) or 0
  local env, fall = n.vol * exp(-n.decay * j0 / rate), exp(-n.decay / rate)
  local attack = floor(n.attack * rate) + 1
  local fade = math.min(floor(len / 3), 900)     -- soft end, so nothing clicks
  for j = j0, j1 do
    local p = (inc + bend * j) * j
    p = p - floor(p)
    local s
    if wave == "sine" then
      s = sin(p * TWO_PI)
    elseif wave == "chime" then
      s = 0.75 * sin(p * TWO_PI) + 0.25 * sin(p * 3 * TWO_PI)
    else
      s = p < 0.5 and (p * 4 - 1) or (3 - p * 4)   -- triangle: a reed pipe, or a lute when it fades fast
      if wave == "horn" then
        local q = p * 2
        if q >= 1 then q = q - 1 end
        s = 0.6 * s + 0.4 * (q < 0.5 and (q * 4 - 1) or (3 - q * 4))
      end
    end
    local v = s * env
    if j < attack then v = v * j / attack end
    if len - j < fade then v = v * (len - j) / fade end
    out[o + j] = out[o + j] + v
    env = env * fall
  end
end

-- Fills out[1..count] with the loop's samples from `first` (0-based).
function Tunes.mix(tune, out, first, count)
  for i = 1, count do out[i] = 0 end
  local total = Tunes.samples(tune)
  local last = first + count - 1
  for _, n in ipairs(tune.notes) do
    local start = floor(n.at * Tunes.RATE)
    local stop = start + floor(n.dur * Tunes.RATE) - 1
    if start <= last and stop >= first then
      mixNote(n, out, 1 - first + start, math.max(0, first - start), last - start)
    end
    if stop >= total then       -- rings on past the end: that part is heard over the start
      start, stop = start - total, stop - total
      if stop >= first then mixNote(n, out, 1 - first + start, math.max(0, first - start), last - start) end
    end
  end
  for i = 1, count do
    local v = out[i]
    if v > 1 then out[i] = 1 elseif v < -1 then out[i] = -1 end
  end
end

return Tunes
