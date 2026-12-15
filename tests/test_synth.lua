-- Sound synthesis (src/ui/synth.lua is pure Lua; src/ui/sfx.lua plays its output in LOVE)

local Synth = require("src.ui.synth")

local t = {}

function t.every_sound_renders_cleanly()
  local n = 0
  for name, spec in pairs(Synth.sounds) do
    n = n + 1
    local s, count = Synth.render(spec)
    assert(count == #s and count > 0, name .. ": no samples")
    local secs = count / Synth.RATE
    assert(secs <= 2, name .. " is too long for a sound effect: " .. secs .. "s")
    local peak = 0
    for i = 1, count do
      local v = s[i]
      assert(v == v, name .. ": NaN sample")
      assert(v >= -1 and v <= 1, name .. ": sample out of range")
      if math.abs(v) > peak then peak = math.abs(v) end
    end
    assert(peak > 0.05, name .. " is silent")
    -- starts and ends near zero, so it never clicks
    assert(math.abs(s[1]) < 0.05 and math.abs(s[count]) < 0.05, name .. " clicks at an edge")
  end
  assert(n >= 10, "the backlog asked for at least ten sounds")
end

function t.sounds_are_the_same_every_launch()
  local a = Synth.render(Synth.sounds.hit)
  local b = Synth.render(Synth.sounds.hit)
  for i = 1, #a do assert(a[i] == b[i], "noise must be deterministic") end
end

function t.notes_can_overlap_as_chords()
  local spec = { { wave = "square", f = 440, dur = 0.1, vol = 0.3 }, { wave = "square", f = 660, dur = 0.1, vol = 0.3, at = 0 } }
  assert(math.abs(Synth.length(spec) - 0.1) < 1e-9, "a note with at = 0 plays alongside, not after")
  assert(math.abs(Synth.length({ { f = 1, dur = 0.1 }, { f = 1, dur = 0.2 } }) - 0.3) < 1e-9, "notes follow on")
end

function t.sound_levels_cycle()
  local Sfx = require("src.ui.sfx")
  assert(Sfx.nextLevel("high") == "low" and Sfx.nextLevel("low") == "off" and Sfx.nextLevel("off") == "high")
  assert(Sfx.nextLevel("nonsense") == "high")
end

return t
