-- Pell's context-aware lines (src/core/host.lua) and the rivalries kept in src/core/legends.lua

local Game = require("src.core.game")
local Host = require("src.core.host")
local Legends = require("src.core.legends")
local Entities = require("src.core.entities")
local Map = require("src.core.map")

local t = {}

local function lastHost(g)
  for i = #g.log, 1, -1 do
    if g.log[i].kind == "host" then return g.log[i].text end
  end
end

local function fromSet(text, set)
  for _, l in ipairs(Host.lines[set]) do
    local pattern = "^" .. Host.NAME .. ": " .. l:gsub("[%^%$%(%)%%%.%[%]%*%+%-%?]", "%%%0"):gsub("{%w+}", ".-") .. "$"
    if text:match(pattern) then return true end
  end
  return false
end

function t.pell_has_plenty_to_say()
  local n = 0
  for _, lines in pairs(Host.lines) do n = n + #lines end
  assert(n >= 210, "three times the 70 lines of v0.19: " .. n)
  for _, key in ipairs({ "floor_start", "kill", "death", "resume", "omen" }) do
    assert(#Host.lines[key] >= 12, key .. " should have a dozen lines or more")
  end
end

function t.every_line_fits_on_a_handheld()
  for name, lines in pairs(Host.lines) do
    for _, l in ipairs(lines) do assert(#l <= 120, name .. " line too long: " .. l) end
  end
end

function t.recent_killers_make_nemeses()
  local list = {}
  for _, k in ipairs({ "Goblin", "Cave Troll", "Goblin", "Imp", "Imp", "Imp" }) do Legends.pushRecent(list, k) end
  assert(#list == Legends.RECENT, "only the last few runs")
  local nem = Legends.nemeses(list)
  assert(nem.Imp == 3 and nem["Cave Troll"] == nil, "Imp three times; the troll once")
  assert(nem.Goblin == nil, "the first Goblin death has dropped off the list")
  local back = Legends.decodeRecent(Legends.encodeRecent(list))
  assert(#back == #list and back[1] == "Imp")
  assert(next(Legends.nemeses({ "mysterious causes", "mysterious causes" })) == nil)
end

function t.death_to_a_nemesis_gets_a_rivalry_line()
  local g = Game.new(3)
  local m = g.monsters[1]
  g.nemeses = { [m.name] = 2 }
  g:die(m)
  assert(fromSet(lastHost(g), "death_nemesis"), "rivalry line: " .. tostring(lastHost(g)))
  local h = Game.new(3)
  h:die(h.monsters[1])
  assert(fromSet(lastHost(h), "death"), "an ordinary death line otherwise")
end

function t.spotting_a_nemesis_gets_a_line_once()
  local g = Game.new(5)
  local m = g.monsters[1]
  g.monsters = { m }
  g.nemeses = { [m.name] = 2 }
  -- put it right next to the hero, in plain view
  for _, d in ipairs(Map.DIRS) do
    local x, y = g.player.x + d[1], g.player.y + d[2]
    if g.map:isWalkable(x, y) then m.x, m.y = x, y break end
  end
  g.hostQuietUntil = 0
  g:updateFOV()
  local seen = 0
  for _, e in ipairs(g.events) do if e.name == "nemesis_seen" then seen = seen + 1 end end
  assert(seen == 1)
  g:updateFOV()
  seen = 0
  for _, e in ipairs(g.events) do if e.name == "nemesis_seen" then seen = seen + 1 end end
  assert(seen == 1, "only the first time this run")
end

function t.five_clean_kills_get_noticed()
  local g = Game.new(8)
  local function kill()
    local m = Entities.monster(Entities.byId.rat or Entities.defs[1], 2, 2, 1)
    g.monsters[#g.monsters + 1] = m
    g:killMonster(m)
  end
  local function count()
    local n = 0
    for _, e in ipairs(g.events) do if e.name == "untouched" then n = n + 1 end end
    return n
  end
  for _ = 1, 4 do kill() end
  assert(count() == 0)
  kill()
  assert(count() == 1, "the fifth clean kill")
  kill()
  assert(count() == 1, "once per streak")
  g.stats.cleanKills = 0                 -- what a hit on the hero does
  for _ = 1, 5 do kill() end
  assert(count() == 2, "a new streak counts again")
end

function t.the_crowd_drifting_off_while_you_dawdle()
  local g = Game.new(9)
  g.monsters = {}
  g.peakViewers, g.viewers = 10000, 5200
  local fired = 0
  for _ = 1, 40 do
    g:playerAction({ type = "wait" })
    for _, e in ipairs(g.events) do if e.name == "renown_low" and e.turn == g.turn - 1 then fired = fired + 1 end end
  end
  local n = 0
  for _, e in ipairs(g.events) do if e.name == "renown_low" then n = n + 1 end end
  assert(n == 1, "said once: " .. n)
  assert(g.renownLow)
end

function t.pell_says_an_before_a_vowel()
  local g = Game.new(1)
  local saved = Host.lines.kill
  Host.lines.kill = { "Was that a {monster}? Past tense now." }
  g.hostQuietUntil = 0
  g.flavor.chance = function() return true end
  local imp = Entities.monster(Entities.byId.imp, 1, 1, 3)
  Host.onEvent(g, "kill", { monster = imp })
  Host.lines.kill = saved
  local text = g.log[#g.log].text
  assert(text:find("an Imp", 1, true), text)
end

return t
