-- The music (src/ui/tunes.lua writes and renders it; src/ui/music.lua plays it)

local Tunes = require("src.ui.tunes")
local Music = require("src.ui.music")
local Themes = require("src.core.themes")

local t = {}

local ids = {}
for id in pairs(Tunes.defs) do ids[#ids + 1] = id end
table.sort(ids)

function t.every_theme_and_the_bosses_have_a_tune()
  for _, th in ipairs(Themes.list) do assert(Tunes.defs[th.id], "no tune for " .. th.name) end
  assert(Tunes.defs.boss)
  assert(Tunes.forDepth(1) == "cellars" and Tunes.forDepth(12) == "fungal")
end

function t.tunes_are_the_same_every_launch()
  for _, id in ipairs(ids) do
    local a, b = Tunes.compose(id), Tunes.compose(id)
    assert(#a.notes == #b.notes)
    for i, n in ipairs(a.notes) do assert(n.f == b.notes[i].f and n.at == b.notes[i].at) end
  end
end

function t.strong_beats_are_in_the_chord_and_steps_stay_in_reach()
  for _, id in ipairs(ids) do
    local tune = Tunes.compose(id)
    assert(#tune.melody > 20, id .. " hardly has a melody")
    for _, n in ipairs(tune.melody) do
      if n.slot % 4 == 0 then assert(Tunes.inChord(n.step, n.chord), id .. ": a wrong note at " .. n.slot) end
      assert(n.step >= -4 and n.step <= 12, id .. ": out of range: " .. n.step)
    end
  end
end

function t.loops_are_long_enough_not_to_nag_and_small_enough_to_keep()
  for _, id in ipairs(ids) do
    local secs = Tunes.compose(id).secs
    assert(secs >= 40 and secs <= 100, id .. " is " .. secs .. "s")
  end
end

function t.tunes_render_cleanly_and_sit_level()
  for _, id in ipairs(ids) do
    local tune = Tunes.compose(id)
    local out, peak, sum, prev, total = {}, 0, 0, nil, Tunes.samples(tune)
    local first
    for at = 0, total - 1, 4096 do
      local n = math.min(4096, total - at)
      Tunes.mix(tune, out, at, n)
      for i = 1, n do
        local v = out[i]
        assert(v == v, id .. ": NaN")
        if v > peak then peak = v elseif -v > peak then peak = -v end
        sum = sum + v * v
        if prev and math.abs(v - prev) > 0.2 then error(id .. ": a click at " .. at + i) end
        first = first or v
        prev = v
      end
    end
    assert(peak < 0.95, id .. " clips: " .. peak)
    local rms = math.sqrt(sum / total)
    assert(rms > 0.07 and rms < 0.18, id .. " is too loud or soft: " .. rms)
    assert(math.abs(first - prev) < 0.05, id .. " clicks where it loops")
  end
end

function t.pieces_join_up()
  local tune = Tunes.compose("boss")
  local whole, a, b = {}, {}, {}
  Tunes.mix(tune, whole, 30000, 1000)
  Tunes.mix(tune, a, 30000, 400)
  Tunes.mix(tune, b, 30400, 600)
  for i = 1, 1000 do
    local v = i <= 400 and a[i] or b[i - 400]
    assert(math.abs(whole[i] - v) < 1e-9, "piece boundary heard at " .. i)
  end
end

function t.the_right_tune_for_the_moment()
  assert(Music.choose(nil) == "cellars")
  assert(Music.choose({ depth = 7 }) == "crypt")
  assert(Music.choose({ depth = 7, dead = true }) == nil)
  local want, nextUp = Music.choose({ depth = 3, boss = { hp = 9 } })
  assert(want == "cellars" and nextUp == "boss", "get the boss tune ready before you meet it")
  assert(Music.choose({ depth = 3, boss = { hp = 9, seen = true } }) == "boss")
  assert(Music.choose({ depth = 3, boss = { hp = 0, seen = true } }) == "cellars")
end

function t.mother_gannet_hums_when_you_are_near()
  local g = { depth = 7, merchant = { x = 20, y = 10 }, player = { x = 20, y = 12 } }
  local want, nextUp = Music.choose(g)
  assert(want == "crypt" and nextUp == "gannet", "not before you've seen her, but have it ready")
  g.merchant.seen = true
  want, nextUp = Music.choose(g)
  assert(want == "gannet" and nextUp == "crypt", "and keep the floor's own tune for after")
  g.player.x = 40
  assert(Music.choose(g) == "crypt")
  g.player.x, g.boss = 20, { hp = 9, seen = true }
  assert(Music.choose(g) == "boss", "a boss is louder than she is")
end

function t.music_levels_cycle()
  assert(Music.nextLevel("high") == "low" and Music.nextLevel("low") == "off" and Music.nextLevel("off") == "high")
end

return t
