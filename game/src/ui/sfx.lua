-- Sound effects: built from src/ui/synth.lua at load, played in response to game events.
-- Every audio call is guarded: if the device has no working audio the game simply stays silent.

local Synth = require("src.ui.synth")

local Sfx = { ok = false, lastEventId = 0, lastX = nil, lastY = nil, lastDepth = nil, level = "high" }

Sfx.LEVELS = { "high", "low", "off" }
local VOLUME = { high = 0.8, low = 0.35, off = 0 }

local POOL = 3              -- copies of each sound, so quick repeats overlap instead of cutting off
local MAX_PER_FRAME = 3     -- a big turn (five monsters swinging) shouldn't become a wall of noise

local pools = {}            -- name -> { sources, next }
local queued, queuedCount = {}, 0

-- Higher wins when a frame has more sounds than MAX_PER_FRAME.
local PRIORITY = {
  death = 10, feat = 9, levelup = 8, boss = 8, stairs = 7, dark = 7, chest = 6, rattle = 6, kill = 5, door = 3,
  crit = 5, boss_move = 5, hurt = 4, drink = 4, equip = 4, pickup = 3, warn = 3, hit = 2,
  arrow = 2, miss = 1, step = 0, menu = 0, throw = 4, burst = 5, steal = 6, split = 5,
  sting = 5, sizzle = 4, daze = 5, clatter = 5, reform = 6, hook = 5, clank = 6, bell = 7, spot = 4,
  splash = 5, crackle = 6, zap = 7, wave = 8, jingle = 6, locked = 4, unlock = 9, gulp = 8, victory = 11,
  shrine = 8, blessed = 9, smash = 8, breath = 7, keen = 8,
}

-- Sounds are built one per frame (see Sfx.update) rather than all at once: the browser build
-- runs Lua slowly, and nobody needs a sword clang on the title screen.
local pending = {}

function Sfx.load()
  local ok, err = pcall(function()
    assert(love.audio and love.sound, "no audio module")
    for name in pairs(Synth.sounds) do pending[#pending + 1] = name end
    table.sort(pending, function(a, b) return (PRIORITY[a] or 0) < (PRIORITY[b] or 0) end)  -- menu first
  end)
  Sfx.ok = ok
  if not ok then print("sound disabled: " .. tostring(err)) end
  Sfx.setLevel(Sfx.level)
end

local function buildNext()
  local name = table.remove(pending, 1)
  local ok, err = pcall(function()
    local samples, count = Synth.render(Synth.sounds[name], Synth.RATE)
    local data = love.sound.newSoundData(count, Synth.RATE, 16, 1)
    for i = 1, count do data:setSample(i - 1, samples[i]) end
    local list = { love.audio.newSource(data, "static") }
    list[1]:setVolume(VOLUME[Sfx.level])   -- (clones keep it)
    for i = 2, POOL do list[i] = list[1]:clone() end
    pools[name] = { sources = list, next = 1 }
  end)
  if not ok then
    print("sound disabled: " .. tostring(err))
    Sfx.ok = false
    pending = {}
  end
end

function Sfx.setLevel(level)
  if not VOLUME[level] then level = "high" end
  Sfx.level = level
  -- each sound's own volume, not the master: the music has a level of its own
  for _, pool in pairs(pools) do
    for _, src in ipairs(pool.sources) do pcall(src.setVolume, src, VOLUME[level]) end
  end
end

-- The next level in the High -> Low -> Off cycle.
function Sfx.nextLevel(level)
  for i, l in ipairs(Sfx.LEVELS) do
    if l == level then return Sfx.LEVELS[i % #Sfx.LEVELS + 1] end
  end
  return "high"
end

-- Queue a sound for the end of this frame.
function Sfx.play(name)
  if not Sfx.ok or Sfx.level == "off" or not pools[name] or queued[name] then return end
  queued[name] = true
  queuedCount = queuedCount + 1
end

-- Call whenever a new or loaded game starts, so old events don't replay.
function Sfx.attach(game)
  Sfx.lastEventId = game.eventSeq
  Sfx.lastX, Sfx.lastY, Sfx.lastDepth = game.player.x, game.player.y, game.depth
end

local function onEvent(game, name, d)
  if name == "damage" then
    if d.status then
      -- poison and flames ticking: a soft hiss for fire, nothing for a pinprick of poison
      if d.status == "burning" then Sfx.play("sizzle") end
    elseif d.byPlayer then Sfx.play(d.crit and "crit" or "hit") else Sfx.play("hurt") end
  elseif name == "miss" then Sfx.play("miss")
  elseif name == "kill" or name == "boss_kill" then Sfx.play("kill")
  elseif name == "pickup" then Sfx.play("pickup")
  elseif name == "box_open" then Sfx.play("rattle")   -- the reveal plays "chest" as the lid opens
  elseif name == "descend" then Sfx.play("stairs")
  elseif name == "level_up" then Sfx.play("levelup")
  elseif name == "shrine" then Sfx.play("shrine")
  elseif name == "blessed" then Sfx.play("blessed")
  elseif name == "achievement" then Sfx.play("feat")
  elseif name == "death" then Sfx.play("death")
  elseif name == "equip" then Sfx.play("equip")
  elseif name == "use_item" then
    if not (d.item and d.item.def and d.item.def.effect == "box") then Sfx.play("drink") end
  elseif name == "ranged" then Sfx.play("arrow")
  elseif name == "stolen" then Sfx.play("steal")
  elseif name == "split" then Sfx.play("split")
  elseif name == "spores" then Sfx.play("burst")
  elseif name == "collapse" then Sfx.play("clatter")
  elseif name == "hook" then Sfx.play("hook")
  elseif name == "rise" then Sfx.play("reform")
  elseif name == "surface" or name == "dive" then Sfx.play("splash")
  elseif name == "ripples" then Sfx.play("spot")
  elseif name == "charging" then Sfx.play("crackle")
  elseif name == "warden_wakes" then Sfx.play("reform")
  elseif name == "vault_choice" then Sfx.play("clatter")
  elseif name == "rears" then Sfx.play("splash")
  elseif name == "wave" then Sfx.play("wave")
  elseif name == "winds_up" then Sfx.play("creak")
  elseif name == "swing" then Sfx.play("swing")
  elseif name == "crouches" then Sfx.play("croak")
  elseif name == "slam" then Sfx.play("slam")
  elseif name == "breath" then Sfx.play("breath")
  elseif name == "keen" then Sfx.play("keen")
  elseif name == "menhir_falls" then Sfx.play("smash")
  elseif name == "shock" then Sfx.play("zap")
  elseif name == "trap" then
    if d.id == "spikes" then Sfx.play("clank") elseif d.id == "alarm" then Sfx.play("bell") end
  elseif name == "trap_spotted" then Sfx.play("spot")
  elseif name == "status" then
    Sfx.play((d.id == "poison" and "sting") or (d.id == "burning" and "sizzle") or "daze")
  elseif name == "recovered" then Sfx.play("pickup")
  elseif name == "throw" then
    Sfx.play((d.item and d.item.def and d.item.def.burns) and "burst" or "throw")
  elseif name == "boss_seen" then Sfx.play("boss")
  elseif name == "boss_move" then Sfx.play("boss_move")
  elseif name == "timer_warn" then Sfx.play("warn")
  elseif name == "timer_out" then Sfx.play("dark")
  elseif name == "buy" then Sfx.play("chest")
  elseif name == "door_open" then Sfx.play("door")
  elseif name == "key_dropped" then Sfx.play("jingle")
  elseif name == "key_found" then Sfx.play("pickup")
  elseif name == "vault_locked" then Sfx.play("locked")
  elseif name == "vault_open" then Sfx.play("unlock")
  elseif name == "armoury_enter" then Sfx.play(d.kind == "dice" and "spot" or "boss_move")
  elseif name == "drift_burns" then Sfx.play("burst")
  elseif name == "drift_seen" then Sfx.play("spot")
  elseif name == "smash" then Sfx.play("smash")
  elseif name == "dice_over" then Sfx.play("clatter")
  elseif name == "armoury_cleared" then Sfx.play("chest")
  elseif name == "boss_phase" then Sfx.play("boss")
  elseif name == "victory" then Sfx.play("victory")
  elseif name == "altar_open" then Sfx.play("pickup")
  elseif name == "altar_poor" then Sfx.play("warn")
  elseif name == "altar_drink" then
    Sfx.play("gulp")
    if d.id == "company" then Sfx.play("boss_move") elseif d.id == "vigour" then Sfx.play("levelup")
    elseif d.id ~= "nothing" then Sfx.play("chest") end
  elseif name == "shop_poor" then Sfx.play("warn")
  elseif name == "shop_open" then Sfx.play("pickup")
  end
end

-- Reads new game events, then plays this frame's sounds (most important first).
function Sfx.update(game)
  if Sfx.ok and pending[1] then buildNext() end
  if game then
    for _, ev in ipairs(game.events) do
      if ev.id > Sfx.lastEventId then
        Sfx.lastEventId = ev.id
        onEvent(game, ev.name, ev.data)
      end
    end
    local p = game.player
    -- a footstep for a one-tile move (not for stairs or teleports)
    if Sfx.lastX and game.depth == Sfx.lastDepth and not game.dead
      and math.abs(p.x - Sfx.lastX) + math.abs(p.y - Sfx.lastY) == 1 then
      Sfx.play("step")
    end
    Sfx.lastX, Sfx.lastY, Sfx.lastDepth = p.x, p.y, game.depth
  end
  if queuedCount == 0 then return end
  local played = 0
  while played < MAX_PER_FRAME do
    local best, bestP
    for name in pairs(queued) do
      local pr = PRIORITY[name] or 0
      if not best or pr > bestP or (pr == bestP and name < best) then best, bestP = name, pr end
    end
    if not best then break end
    queued[best] = nil
    local pool = pools[best]
    local src = pool.sources[pool.next]
    pool.next = pool.next % #pool.sources + 1
    pcall(function() src:stop(); src:play() end)
    played = played + 1
  end
  for name in pairs(queued) do queued[name] = nil end
  queuedCount = 0
end

return Sfx
