-- Hollowdeep: entry point and screen state machine.
--
-- Command-line options (for testing; LOVE passes them after the game folder):
--   --seed N          fixed seed
--   --autoplay N      let the bot play N turns before the first frame
--   --mode M          start in: title | play | inventory | pause | help | log | map | gameover | chest
--                     | skipping (the skip-ahead progress screen) | daily (the daily delve; --saved
--                     pretends a try is under way, --autoplay 0 shows it with no results yet)
--   --daily           the run is today's daily delve (with --mode gameover, say)
--   --screenshot F    save the first frame to file F (absolute path) and quit
--   --reveal          reveal the floor layout after autoplay (map screen testing)
--   --floor N         start on floor N (boss floors are 3, 6, 9, ...); with --mode skipping, the
--                     floor the skip-ahead heads for
--   --saved           with --mode title: pretend the autoplayed run is saved (shows Continue)
--   --sel N           with --mode inventory: select pack row N
--   --chest TIER      with --mode chest: open a bronze | silver | gold chest from the pack
--   --at SECONDS      with --mode chest: how far into the reveal to show (default: the end)
--   (mode "feats" shows the feat gallery over the pause menu; --title with it, over the title)
--   (mode "examine" opens examine mode on the nearest thing in view)

local Game = require("src.core.game")
local Bot = require("src.core.bot")
local Examine = require("src.core.examine")
local Skip = require("src.core.skip")
local Items = require("src.core.items")
local Input = require("src.ui.input")
local Render = require("src.ui.render")
local Settings = require("src.ui.settings")
local SaveFile = require("src.ui.savefile")
local FeatFile = require("src.ui.featfile")
local LegendFile = require("src.ui.legendfile")
local TallyFile = require("src.ui.tallyfile")
local Daily = require("src.core.daily")
local DailyFile = require("src.ui.dailyfile")
local Twists = require("src.core.twists")
local Sfx = require("src.ui.sfx")
local Music = require("src.ui.music")

-- Developer chat (F1): a note and a screenshot for Claude, saved to .devnotes/. Only when running
-- from the source folder; src/dev/ is left out of every build (tools/check_release.sh).
local DevChat
do
  local ok, mod = pcall(require, "src.dev.devchat")
  if ok and mod.available() then
    DevChat = mod
    DevChat.captureOutput()
  elseif not ok and not tostring(mod):find("not found", 1, true) then
    print("dev chat failed to load: " .. tostring(mod))
  end
end

local state = {
  mode = "title",     -- title, play, inventory, pause, help, log, map, gameover
  game = nil,
  invSel = 1,
  pauseSel = 1,
  helpReturn = "title",
  deathTimer = 0,
  saved = nil,        -- the saved run, loaded and ready, while on the title screen
  titleSel = 1,
  titleConfirm = false,
  savedDepth = nil,   -- floor and turn of the last autosave
  savedTurn = 0,
  examine = nil,      -- { list = targets, idx = n } while examining
  aim = nil,          -- { index = pack index, list = targets, idx = n, kinds = n } while aiming a throw
  aimLast = nil,      -- the monster last thrown at (aiming starts on it again if it's still there)
  shrineSel = 1,      -- shrine screen: 1-3 a blessing, 4 walk on by
  perkSel = 2,        -- level-up screen: 1-3 a perk (starts on the middle card)
  originSel = 2,      -- background screen (new descent): 1-3, starts on the last one chosen
  originBack = "title", -- where B on the background screen goes back to: "title" or "gameover"
  perkWait = 0,       -- seconds since a level up's offer appeared (the screen opens after a beat)
  chest = nil,        -- the chest reveal playing (src/ui/chestreveal.lua), mode "chest"
  chestReturn = "inventory",
  chestSeen = 0,      -- id of the last game event checked for an opened chest
  featSel = 1,        -- feat gallery selection
  featsReturn = "title",
  shopSel = 1,        -- Mother Gannet's stall: which card
  reckoning = false,  -- the Hall of Legends' second page (lifetime numbers)
  legendRank = nil,   -- where the run that just ended landed in the Hall of Legends
  legendsReturn = "title",
  savedDaily = nil,   -- the daily delve under way, loaded and ready, while on the title screens
  daily = nil,        -- the daily screen: { today = day key, sel = n, confirm = bool }
  dailyBack = "title", -- where B on the daily screen goes back to: "title" or "gameover"
  dailyResult = nil,  -- how the daily run that just ended did (DailyFile.record)
  skip = nil,         -- the skip-ahead job (src/core/skip.lua) while the bot plays, mode "skipping"
  titleAction = "new", -- what the "start again?" confirmation starts: "new" or "skip"
}

local startExamine   -- defined with the screen handlers below
local startAim
local handlers = {}  -- input handling per screen (filled in below)
local openFeats

-- Autosave every this many turns (and on every new floor, and on quitting).
local AUTOSAVE_TURNS = 100

local opts = {}
local screenshotFrames = 0

local function labels()
  return Input.labels()
end

local function startPlaying(g)
  state.game = g
  Render.attach(g)
  Sfx.attach(g)
  state.mode = "play"
  state.deathTimer = 0
  state.savedDepth, state.savedTurn = nil, g.turn
  state.chest, state.chestSeen = nil, g.eventSeq
  state.legendRank, state.dailyResult = nil, nil
  Input.clear()
end

local function newGame(seed, background)
  SaveFile.delete()
  state.saved = nil
  local g = Game.new(seed or (os.time() + math.floor(love.timer.getTime() * 1000)), background)
  g.nemeses = LegendFile.nemeses()   -- monsters that keep killing you: Pell remembers
  startPlaying(g)
end

-- Opens the daily delve's screen, for whatever day it is now.
local function openDaily(back)
  state.dailyBack = back
  state.daily = { today = DailyFile.today(), sel = 1, opened = love.timer.getTime() }
  state.mode = "daily"
  Sfx.play("menu")
  Input.cancelRepeat()
end

-- A fresh try at today's dungeon. The descent's save is left alone.
local function newDaily()
  local day = DailyFile.today()
  SaveFile.delete(SaveFile.DAILY)
  state.savedDaily = nil
  DailyFile.begin(day)
  local g = Game.new(Daily.seed(day), Daily.background(day), day)
  g.nemeses = LegendFile.nemeses()
  g:message(("The daily delve for %s. The floors are the same on every try."):format(Daily.short(day)), "info")
  local tw = Twists.get(g.twist)
  if tw then g:message(("Today: %s. %s"):format(tw.name, tw.text), "achievement") end
  startPlaying(g)
end

local function continueGame(g)
  if g.daily then state.savedDaily = nil else state.saved = nil end
  g:emit("resume")
  startPlaying(g)
  FeatFile.bank(g)   -- a run saved before the gallery existed adds its feats now
  state.savedDepth = g.depth
end

-- Who falls through the floor this time: the background picker (src/core/backgrounds.lua).
local function chosenBackground()
  local id = Settings.values.background
  return Game.Backgrounds.defs[id] and id or Game.Backgrounds.DEFAULT
end

local function openOrigins(back)
  state.originBack = back
  state.originSel = 2
  for i, id in ipairs(Game.Backgrounds.ORDER) do
    if id == chosenBackground() then state.originSel = i end
  end
  state.originOpened = love.timer.getTime()
  state.mode = "origin"
  Sfx.play("menu")
  Input.cancelRepeat()
end

-- Saves the current run if there is a living one.
local function saveRun()
  local g = state.game
  if not g or g.dead or opts.screenshot then return end
  SaveFile.write(g)
  state.savedDepth, state.savedTurn = g.depth, g.turn
end

-- Skip ahead (test runs): the bot plays the first floors on a progress screen, then hands over.
local function startSkip()
  SaveFile.delete()
  state.saved = nil
  local seed = opts.seed or (os.time() + math.floor(love.timer.getTime() * 1000))
  state.skip = Skip.new(seed, Settings.values.skipFloor or 10, chosenBackground())
  state.mode = "skipping"
  Input.cancelRepeat()
end

local function toTitle()
  state.mode = "title"
  state.titleSel, state.titleConfirm = 1, false
  local g = state.game
  if g and not g.dead then
    if g.daily then state.savedDaily = g else state.saved = g end
  end
  state.game = nil
  Input.cancelRepeat()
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
    elseif a == "--saved" then opts.saved = true
    elseif a == "--daily" then opts.daily = true
    elseif a == "--sel" then opts.sel = tonumber(args[i + 1]); i = i + 1
    elseif a == "--omen" then opts.omen = args[i + 1]; i = i + 1
    elseif a == "--chest" then opts.chest = args[i + 1]; i = i + 1
    elseif a == "--at" then opts.at = tonumber(args[i + 1]); i = i + 1
    elseif a == "--title" then opts.title = true
    elseif a == "--renown" then opts.renown = tonumber(args[i + 1]); i = i + 1
    elseif a == "--throw" then opts.throw = args[i + 1]; i = i + 1
    elseif a == "--status" then opts.status = args[i + 1]; i = i + 1
    elseif a == "--traps" then opts.traps = true
    elseif a == "--spores" then opts.spores = true
    elseif a == "--drift" then opts.drift = args[i + 1]; i = i + 1
    elseif a == "--grudge" then opts.grudge = args[i + 1]; i = i + 1
    elseif a == "--hook" then opts.hook = true
    elseif a == "--reckoning" then opts.reckoning = true
    elseif a == "--flood" then opts.flood = args[i + 1]; i = i + 1
    elseif a == "--armoury" then opts.armoury = args[i + 1]; i = i + 1
    elseif a == "--kelpie" then opts.kelpie = args[i + 1]; i = i + 1
    elseif a == "--ferry" then opts.ferry = args[i + 1]; i = i + 1
    elseif a == "--parade" then opts.parade = args[i + 1]; i = i + 1
    elseif a == "--washer" then opts.washer = args[i + 1]; i = i + 1
    elseif a == "--toad" then opts.toad = args[i + 1]; i = i + 1
    elseif a == "--finale" then opts.finale = args[i + 1]; i = i + 1
    elseif a == "--altar" then opts.altar = args[i + 1]; i = i + 1
    elseif a == "--vault" then opts.vault = args[i + 1]; i = i + 1
    end
    i = i + 1
  end
end

-- What a dev note records about the moment F1 was pressed (see src/dev/).
local function devContext()
  local g = state.game
  local c = { screen = state.mode, version = Game.VERSION }
  if state.mode == "title" or not g then return c end
  local p = g.player
  c.floor, c.seed, c.turn, c.background = g.depth, g.seed, g.turn, g.background
  c.player = { x = p.x, y = p.y, hp = p.hp, maxHp = p.maxHp, level = p.level,
    weapon = p.weapon and p.weapon.name, armour = p.armor and p.armor.name }
  c.dead = g.dead or nil
  c.omen = g.omen and g.omen.id or nil
  c.shrineWaiting = g.shrine and true or nil
  c.stairsSealed = g.stairsSealed or nil
  if state.mode == "inventory" then
    local it = p.inventory[state.invSel]
    c.packSelection = it and it.name or nil
  end
  local seen = {}
  for _, m in ipairs(g:visibleMonsters()) do
    seen[#seen + 1] = ("%s at %d,%d (%d/%d HP)"):format(m.name, m.x, m.y, m.hp, m.maxHp)
  end
  c.monstersInView = seen
  c.recentLog = require("src.dev.devnotes").logTail(g.log)
  return c
end

-- The chest reveal: starts when the pack opens a chest, cues its sounds and sparks as it plays.
local chestCues = {}

local function openChestReveal(g, data, from)
  state.chest = Render.openChest(g, data)
  state.chestReturn = from
  state.mode = "chest"
  Input.cancelRepeat()
end

local function stepChest(dt)
  local rv = state.chest
  if not rv then return end
  for _, cue in ipairs(rv:update(dt, chestCues)) do
    if cue == "pop" then Sfx.play("chest"); Render.chestBurst()
    elseif cue == "land" then Sfx.play("pickup") end
  end
end

-- Looks through the game's new events for an opened chest (one per action at most).
-- New feats go into the lifetime record (the feat gallery) as they're earned.
local function checkForChest(g)
  local found, feat
  for _, ev in ipairs(g.events) do
    if ev.id > state.chestSeen then
      if ev.name == "box_open" and ev.data.items then found = ev end
      if ev.name == "achievement" then feat = true end
    end
  end
  if feat then FeatFile.bank(g) end
  state.chestSeen = g.eventSeq
  if found and not g.dead and (state.mode == "inventory" or state.mode == "play") then
    openChestReveal(g, found.data, state.mode)
  end
end

function love.load(args)
  parseArgs(args)
  Render.load()
  Settings.load()
  Input.swapAB = Settings.values.swapAB
  Sfx.level = Settings.values.volume
  Sfx.load()
  Music.setLevel(Settings.values.music)
  if not opts.screenshot then Music.load() end
  Render.setFontStyle(Settings.values.font)
  FeatFile.readOnly = opts.screenshot and true or false   -- screenshots never touch the record
  FeatFile.load()
  LegendFile.readOnly = FeatFile.readOnly
  LegendFile.load()
  TallyFile.readOnly = FeatFile.readOnly
  TallyFile.load(LegendFile.list)
  DailyFile.readOnly = FeatFile.readOnly
  DailyFile.load()

  if opts.mode == "title" and opts.saved then
    -- screenshot helper: an in-memory "saved" run, the disk is left alone
    local g = Game.new(opts.seed or 1)
    for _ = 1, opts.autoplay or 0 do
      if g.dead then break end
      Bot.step(g)
    end
    state.saved = not g.dead and g or nil
  elseif opts.mode == "daily" then
    -- screenshot helper: results from quick runs by the dumb bot, today and on days before
    local today = DailyFile.today()
    local y, m, d = Daily.parse(today)
    for k = 0, (opts.autoplay or 0) > 0 and 8 or -1 do
      local t = os.date("*t", os.time({ year = y, month = m, day = d - k, hour = 12 }))
      local day = Daily.key(t.year, t.month, t.day)
      local run = Game.new(Daily.seed(day), Daily.background(day), day)
      local steps = 0
      while not run.dead and steps < 20000 do Bot.step(run, "dumb"); steps = steps + 1 end
      DailyFile.begin(day)
      if run.dead then DailyFile.record(run) end
    end
    if opts.saved then state.savedDaily = Game.new(Daily.seed(today), Daily.background(today), today) end
    openDaily("title")
    state.daily.confirm = opts.sel == 2
  elseif opts.mode == "origin" then
    -- screenshot helper: the background picker (--sel N for the card)
    state.mode = "origin"
    state.originBack = "title"
    state.originSel = opts.sel or 2
  elseif opts.mode == "skipping" then
    -- screenshot helper: the skip-ahead progress screen, --autoplay N bot turns in
    state.skip = Skip.new(opts.seed or 1, opts.floor or 10)
    Skip.advance(state.skip, opts.autoplay or 0)
    state.mode = "skipping"
  elseif opts.mode and opts.mode ~= "title" then
    if opts.daily then
      local day = DailyFile.today()
      startPlaying(Game.new(Daily.seed(day), Daily.background(day), day))
    else
      startPlaying(Game.new(opts.seed or 1))
    end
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
    if opts.traps then
      -- screenshot helper: every trap on the floor found, and play on until one is close by
      local function close()
        local p = g.player
        for _, t in ipairs(g.traps) do
          t.found = true
          if math.abs(t.x - p.x) <= 5 and math.abs(t.y - p.y) <= 4 and g.map:isVisible(t.x, t.y) then return true end
        end
        return false
      end
      local n = 0
      while not close() and not g.dead and n < 3000 do Bot.step(g); n = n + 1 end
    end
    if opts.status then
      -- screenshot helper: play on until a monster is in view, then put these status effects on
      -- the hero and on whatever is in view
      local function near()
        local list, p = {}, g.player
        for _, m in ipairs(g:visibleMonsters()) do
          if not m.boss and math.abs(m.x - p.x) <= 5 and math.abs(m.y - p.y) <= 4 then list[#list + 1] = m end
        end
        return list
      end
      local n = 0
      while #near() == 0 and not g.dead and n < 3000 do Bot.step(g); n = n + 1 end
      local targets = near()
      table.insert(targets, 1, g.player)
      for id in opts.status:gmatch("[%w_]+") do
        for _, e in ipairs(targets) do g.Status.apply(e, id, id == "stun" and 1 or 4, 1, "Imp") end
      end
    end
    -- show the end state without leftover floaters or a half-finished popup
    Render.attach(g)
    Sfx.attach(g)
    g.popups = {}
    state.mode = g.dead and "gameover" or opts.mode
    if state.mode == "help" then state.helpReturn = "play" end
    if opts.sel then state.invSel = math.max(1, math.min(opts.sel, #g.player.inventory)) end
    if state.mode == "examine" then
      state.mode = "play"
      startExamine(g)
      local ex = state.examine
      if ex and opts.sel then
        ex.idx = math.max(1, math.min(opts.sel, #ex.list))
        Render.focus = ex.list[ex.idx]
      end
    end
    if state.mode == "aim" then
      -- screenshot helper: aim a throw (--throw oil_flask for a flask) at whatever comes into view
      -- first; with --at, throw it and show the flight that many seconds in
      local id = opts.throw or "throwing_knife"
      local it = Items.create(id)
      it.count = 3
      g:addToInventory(it)
      local n = 0
      while #(g.Throwing.targets(g, Items.defs[id])) == 0 and not g.dead and n < 3000 do Bot.step(g); n = n + 1 end
      Render.attach(g)
      g.popups = {}
      state.mode = "play"
      for i, e in ipairs(g.player.inventory) do
        if e.id == id then startAim(g, i); break end
      end
      if opts.sel and state.aim then state.aim.idx = math.min(opts.sel, #state.aim.list) end
      if opts.at and state.aim then
        handlers.aim("a")
        local dt = 1 / 60
        for _ = 1, math.floor(opts.at / dt + 0.5) do Render.update(dt, g) end
      end
    end
    if opts.grudge then
      -- screenshot helper: a Grudgebones beside you (the nearest in view, or a new one);
      -- "heap" knocks it down, "rise" knocks it down and lets it get up, --at seconds in (0.25)
      local p, gb = g.player, nil
      for _, m in ipairs(g:visibleMonsters()) do if m.def.rises then gb = m; break end end
      if not gb then
        local Entities = require("src.core.entities")
        for _, d in ipairs({ { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 }, { 1, 1 }, { -1, -1 } }) do
          local x, y = p.x + d[1], p.y + d[2]
          if g.map:isWalkable(x, y) and not g:monsterAt(x, y) then
            gb = Entities.monster(Entities.byId.grudgebones, x, y, g.depth)
            gb.awake = true
            g.monsters[#g.monsters + 1] = gb
            break
          end
        end
      end
      if gb and (opts.grudge == "heap" or opts.grudge == "rise") then
        gb.hp = 0
        g:killMonster(gb)
        if opts.grudge == "rise" then
          for _ = 1, gb.heap or 0 do g:monsterAct(gb) end
        end
      end
      Render.update(0, g)
      local dt = 1 / 60
      for _ = 1, math.floor((opts.at or 0.25) / dt + 0.5) do Render.update(dt, g) end
      -- (examining: look at it, not at whatever was nearest before it turned up)
      if opts.mode == "examine" then startExamine(g) end
    end
    if opts.hook then
      -- screenshot helper: a Gaffling three tiles off in a clear line hooks you (a sure hit),
      -- shown --at seconds in (0.1); without --at it stands there, ready to cast
      local Entities = require("src.core.entities")
      local p, gf = g.player, nil
      for _, d in ipairs({ { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } }) do
        local x, y = p.x + 3 * d[1], p.y + 3 * d[2]
        if g.map:isWalkable(x, y) and not g:monsterAt(x, y) then
          gf = Entities.monster(Entities.byId.gaffling, x, y, g.depth)
          gf.awake = true
          g.monsters[#g.monsters + 1] = gf
          if g:canHook(gf) then break end
          table.remove(g.monsters)
          gf = nil
        end
      end
      if gf and opts.at then
        g.hitChance = function() return 1 end
        g:hookAct(gf)
        g.hitChance = nil
        local dt = 1 / 60
        for _ = 1, math.floor(opts.at / dt + 0.5) do Render.update(dt, g) end
      end
      if opts.mode == "examine" then startExamine(g) end
    end
    if opts.flood then
      -- screenshot helper (use --floor 16 or deeper): "ripples" a Sump Hag lying in wait two tiles off;
      -- "ambush" she comes up; "eel" a Thunder Eel charging; "shock" it goes off (--at seconds in)
      local Entities = require("src.core.entities")
      local p = g.player
      local hag = opts.flood == "ripples" or opts.flood == "ambush"
      local want = (opts.flood == "ripples" or opts.flood == "eel") and 2 or 1
      local d = g.map:distances(p.x, p.y, 3)
      for i = 1, g.map.w * g.map.h do
        local x, y = g.map:xy(i)
        if d[i] == want and g.map:isVisible(x, y) and not g:monsterAt(x, y) then
          local m = Entities.monster(Entities.byId[hag and "sump_hag" or "thunder_eel"], x, y, g.depth)
          m.awake = not hag
          g.monsters[#g.monsters + 1] = m
          g:monsterAct(m)
          if opts.flood == "shock" then g:monsterAct(m); g:monsterAct(m) end
          break
        end
      end
      local dt = 1 / 60
      for _ = 1, math.floor((opts.at or 0.25) / dt + 0.5) do Render.update(dt, g) end
      if opts.mode == "examine" then startExamine(g) end
    end
    if opts.kelpie then
      -- screenshot helper: floor 18. "see": the Kelpie across the room; "rears": a wave on its way;
      -- "wave": it breaks (--at seconds in); "under": it has dived
      g:newFloor(18)
      local b, p = g.boss, g.player
      p.level, p.base.maxHp = 14, 60
      g:refreshStats()
      p.hp = p.maxHp
      for i = #g.monsters, 1, -1 do if g.monsters[i] ~= b then table.remove(g.monsters, i) end end
      local best, d = 99, g.map:distances(b.x, b.y, 4)
      for i = 1, g.map.w * g.map.h do
        local x, y = g.map:xy(i)
        if d[i] and (x == b.x or y == b.y) and math.abs(d[i] - 3) < best then best, p.x, p.y = math.abs(d[i] - 3), x, y end
      end
      g:updateFOV()
      Render.attach(g)
      g.popups = {}
      b.awake, b.cooldown = true, 0
      if opts.kelpie == "under" then b.hp = math.floor(b.maxHp * 0.55) end
      for _ = 1, ({ rears = 1, wave = 3, under = 1 })[opts.kelpie] or 0 do g:monsterAct(b) end
      local dt = 1 / 60
      for _ = 1, math.floor((opts.at or 0.25) / dt + 0.5) do Render.update(dt, g) end
      if opts.mode == "examine" then startExamine(g) end
    end
    if opts.ferry then
      -- screenshot helper: floor 21. "see": the Ferryman across the room; "wide" / "close": winding up;
      -- "swing": round it comes (--at seconds in); "aboard": his passengers; "guards": floor 30's boss instead
      g:newFloor(opts.ferry == "guards" and 30 or 21)
      local b, p = g.boss, g.player
      p.level, p.base.maxHp = 16, 90
      g:refreshStats()
      p.hp = p.maxHp
      if opts.ferry ~= "guards" then
        for i = #g.monsters, 1, -1 do if g.monsters[i] ~= b then table.remove(g.monsters, i) end end
      end
      local want, best, d = opts.ferry == "close" and 1 or 2, 99, g.map:distances(b.x, b.y, 5)
      for i = 1, g.map.w * g.map.h do
        local x, y = g.map:xy(i)
        if d[i] and (x == b.x or y == b.y) and not g:monsterAt(x, y) and math.abs(d[i] - want) < best then best, p.x, p.y = math.abs(d[i] - want), x, y end
      end
      g:updateFOV()
      Render.attach(g)
      g.popups = {}
      b.awake, b.cooldown = true, 0
      if opts.ferry == "aboard" then b.hp = math.floor(b.maxHp * 0.55) end
      for _ = 1, ({ wide = 1, close = 1, swing = 3, aboard = 1 })[opts.ferry] or 0 do g:monsterAct(b) end
      local dt = 1 / 60
      for _ = 1, math.floor((opts.at or 0.25) / dt + 0.5) do Render.update(dt, g) end
      if opts.mode == "examine" then startExamine(g) end
    end
    if opts.toad then
      -- screenshot helper: floor 24. "see": the Toad King across the room; "crouch": about to leap;
      -- "slam": coming down (--at seconds in); "winded": landed, with you beside him
      g:newFloor(24)
      local b, p = g.boss, g.player
      p.level, p.base.maxHp = 18, 100
      g:refreshStats()
      p.hp = p.maxHp
      for i = #g.monsters, 1, -1 do if g.monsters[i] ~= b then table.remove(g.monsters, i) end end
      local best, d = 99, g.map:distances(b.x, b.y, 5)
      for i = 1, g.map.w * g.map.h do
        local x, y = g.map:xy(i)
        if d[i] and d[i] > 0 and math.abs(d[i] - 3) < best then best, p.x, p.y = math.abs(d[i] - 3), x, y end
      end
      g:updateFOV()
      Render.attach(g)
      g.popups = {}
      b.awake, b.cooldown = true, 0
      for _ = 1, ({ crouch = 1, slam = 3, winded = 3 })[opts.toad] or 0 do g:monsterAct(b) end
      local dt = 1 / 60
      for _ = 1, math.floor((opts.at or (opts.toad == "winded" and 1 or 0.15)) / dt + 0.5) do Render.update(dt, g) end
      if opts.mode == "examine" then startExamine(g) end
    end
    if opts.washer then
      -- screenshot helper: floor 27. "see": the Washerwoman across the room; "breath": about to keen; "hide": the
      -- same, with you behind a stone; "keen": letting go (--at seconds in); "crack": the stone you hid behind falls
      g:newFloor(27)
      local b, p = g.boss, g.player
      p.level, p.base.maxHp = 20, 110
      g:refreshStats()
      p.hp = p.maxHp
      for i = #g.monsters, 1, -1 do if g.monsters[i] ~= b then table.remove(g.monsters, i) end end
      local best, d = 99, g.map:distances(b.x, b.y, 6)
      for i = 1, g.map.w * g.map.h do
        local x, y = g.map:xy(i)
        if d[i] and d[i] > 0 and math.abs(d[i] - 4) < best then
          p.x, p.y = x, y
          g:updateFOV()
          if g.map:isVisible(b.x, b.y) then best = math.abs(d[i] - 4) end
          b.sx, b.sy = best == math.abs(d[i] - 4) and x or b.sx, best == math.abs(d[i] - 4) and y or b.sy
        end
      end
      p.x, p.y, b.sx, b.sy = b.sx, b.sy, nil, nil
      g:updateFOV()
      b.awake, b.cooldown = true, 0
      if opts.washer == "crack" then b.hp, b.phase = math.floor(b.maxHp * 0.25), 3 end
      if opts.washer ~= "see" then g:monsterAct(b) end
      if opts.washer == "hide" or opts.washer == "crack" then
        local bd, bx, by = 99, nil, nil
        for _, s in ipairs(g.menhirs) do
          for i, n in pairs(g.map:distances(p.x, p.y, 20)) do
            local x, y = g.map:xy(i)
            if math.max(math.abs(x - s.x), math.abs(y - s.y)) == 1 and n <= 6 and not b.zone[i] and n < bd
                and not (x == b.x and y == b.y) and g.map:get(x, y) == 2 then bd, bx, by = n, x, y end
          end
        end
        if bx then p.x, p.y = bx, by end
        g:updateFOV()
      end
      Render.attach(g)
      g.popups = {}
      if opts.washer == "keen" or opts.washer == "crack" then for _ = 1, 4 do g:monsterAct(b) end end
      local dt = 1 / 60
      for _ = 1, math.floor((opts.at or 0.25) / dt + 0.5) do Render.update(dt, g) end
      if opts.mode == "examine" then startExamine(g) end
    end
    if opts.parade then
      -- screenshot helper, for looking at new art: the named monsters ("mud_golem,bog_ooze") stood round you, or
      -- "gannet" to stand beside Mother Gannet (on this floor or the next she visits)
      local p, map = g.player, g.map
      if opts.parade == "gannet" then
        local d = g.depth
        while not g.merchant and d < 30 do d = d + 1; g:newFloor(d) end
        map = g.map
        for _, s in ipairs({ { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } }) do
          local x, y = g.merchant.x + s[1], g.merchant.y + s[2]
          if map:isWalkable(x, y) and not g:monsterAt(x, y) then p.x, p.y = x, y break end
        end
      else
        g.monsters = {}
        local Entities = require("src.core.entities")
        local spots = {}
        for i, n in pairs(map:distances(p.x, p.y, 4)) do
          local x, y = map:xy(i)
          if n > 0 and map:isVisible(x, y) and (x + y - p.x - p.y) % 2 == 0 then spots[#spots + 1] = { x, y, n } end
        end
        table.sort(spots, function(a, b)
          if a[3] ~= b[3] then return a[3] < b[3] end
          if a[2] ~= b[2] then return a[2] < b[2] end
          return a[1] < b[1]
        end)
        for id in opts.parade:gmatch("[%w_]+") do
          local at = table.remove(spots, 1)
          if at then g.monsters[#g.monsters + 1] = Entities.monster(Entities.byId[id], at[1], at[2], g.depth) end
        end
      end
      g:updateFOV()
      Render.attach(g)
      g.popups = {}
      for _ = 1, 20 do Render.update(1 / 60, g) end
    end
    if opts.armoury then
      -- screenshot helper: an armoury on this floor (or the next that has one). "door": outside one of
      -- its doors; "in": standing in the doorway
      local d = g.depth
      -- (or "dice" / "captain": in the doorway of one of that kind)
      local kind = (opts.armoury == "dice" or opts.armoury == "captain") and opts.armoury
      while (not g.armoury or (kind and g.armoury.kind ~= kind)) and d < 300 do
        d = d + 1
        if kind then g.seed = g.seed + 1 end
        g:newFloor(kind and 5 or d)
      end
      local a, p = g.armoury, g.player
      if a then
        for i in pairs(a.doors) do
          local x, y = g.map:xy(i)
          local ox = (x < a.x and -1) or (x >= a.x + a.w and 1) or 0
          local oy = (y < a.y and -1) or (y >= a.y + a.h and 1) or 0
          p.x, p.y = x + ox, y + oy
        end
        g:updateFOV()
        Render.attach(g)
        g.popups = {}
        if opts.armoury == "in" or kind then
          for i in pairs(a.doors) do
            local x, y = g.map:xy(i)
            if math.abs(x - p.x) + math.abs(y - p.y) == 1 then g:playerAction({ type = "move", dx = x - p.x, dy = y - p.y }) break end
          end
        end
        local dt = 1 / 60
        for _ = 1, math.floor((opts.at or 0.25) / dt + 0.5) do Render.update(dt, g) end
        if opts.mode == "examine" then
          startExamine(g)
          for i, e in ipairs(state.examine and state.examine.list or {}) do
            if e.kind == "armoury" then state.examine.idx = i; Render.focus = e; break end
          end
        end
      end
    end
    if opts.finale then
      -- screenshot helper: floor 15. "see": the Landlord across the room; "table"/"smash": before and
      -- after he charges you through one; "bell"/"last": his second and
      -- third phases beginning; "won": the victory screen (--sel 2 for the other choice); "home": retired
      g:newFloor(Game.FINAL_DEPTH)
      local b, p = g.boss, g.player
      p.level, p.base.maxHp = 13, 40
      g:refreshStats()
      p.hp = p.maxHp
      for i = #g.monsters, 1, -1 do if g.monsters[i] ~= b then table.remove(g.monsters, i) end end
      local best = 99
      local d = g.map:distances(b.x, b.y, 4)
      for y = b.y - 4, b.y + 4 do
        for x = b.x - 4, b.x + 4 do
          local far = d[g.map:idx(x, y)]
          if far and math.abs(far - 3) < best then best, p.x, p.y = math.abs(far - 3), x, y end
        end
      end
      if opts.finale == "table" or opts.finale == "smash" then
        -- (him one side of a table, you the other)
        for _, f in ipairs(g.furniture) do
          if f.id == "table" and g.map:isWalkable(f.x - 1, f.y) and g.map:isWalkable(f.x + 1, f.y) then
            b.x, b.y, p.x, p.y = f.x - 1, f.y, f.x + 1, f.y
            break
          end
        end
      end
      g:updateFOV()
      Render.attach(g)
      g.popups = {}
      if opts.finale == "smash" then
        g:bossCharge(b)
        g.popups = {}
      end
      if opts.finale == "bell" or opts.finale == "last" then
        b.hp = math.floor(b.maxHp * (opts.finale == "bell" and 0.6 or 0.3))
        g:playerAction({ type = "wait" })
      elseif opts.finale == "won" or opts.finale == "home" then
        b.hp = 0
        g:killMonster(b)
        g.popups = {}
        state.mode, state.victorySel = "victory", opts.sel or 1
        if opts.finale == "home" then g:playerAction({ type = "retire" }); state.mode = "gameover" end
      end
      if opts.mode == "examine" then
        -- (at the table, if there is one between you)
        startExamine(g)
        for i, e in ipairs(state.examine and state.examine.list or {}) do
          if opts.finale == "table" and e.kind == "furniture" then state.examine.idx = i; Render.focus = e end
        end
      end
      local dt = 1 / 60
      for _ = 1, math.floor((opts.at or 0.25) / dt + 0.5) do Render.update(dt, g) end
    end
    if opts.altar then
      -- screenshot helper: the Thirsty Stone on this floor (or the next that has one). "see": two
      -- steps off; "open": its panel; "fed": the panel after one drink; "poor": can't afford it;
      -- "full": it has had enough; "last": the panel after the third
      local d = g.depth
      while not g.altar and d < 40 do d = d + 1; g:newFloor(d) end
      local al, p = g.altar, g.player
      if al then
        p.x, p.y = al.x, al.y + (opts.altar == "see" and 2 or 1)
        p.hp = opts.altar == "poor" and 3 or p.maxHp
        if opts.altar == "full" then al.drinks = Game.Altar.DRINKS end
        for i = #g.monsters, 1, -1 do
          if Game.Vault.inside({ x1 = al.room.x, y1 = al.room.y, x2 = al.room.x + al.room.w - 1, y2 = al.room.y + al.room.h - 1 },
              g.monsters[i].x, g.monsters[i].y) then table.remove(g.monsters, i) end
        end
        g:updateFOV()
        Render.attach(g)
        g.popups = {}
        if opts.altar ~= "see" and opts.altar ~= "full" then
          g:playerAction({ type = "move", dx = 0, dy = -1 })
          if opts.altar == "last" then al.drinks = Game.Altar.DRINKS - 1 end
          if opts.altar == "fed" or opts.altar == "last" then g:playerAction({ type = "offer" }) end
        end
        local dt = 1 / 60
        for _ = 1, math.floor((opts.at or 0.25) / dt + 0.5) do Render.update(dt, g) end
        if opts.mode == "examine" then
          startExamine(g)
          for i, e in ipairs(state.examine and state.examine.list or {}) do
            if e.kind == "altar" then state.examine.idx = i; Render.focus = e; break end
          end
        end
      end
    end
    if opts.vault then
      -- screenshot helper: a vault on this floor (or the next that has one). "door": outside it;
      -- "key": the same with the key in hand; "open": just opened; "keeper": beside the keeper
      local d = g.depth
      -- (or "choice" / "warden": in the middle of an open one of that kind; "wakes": the armour stirring)
      local kind = ({ choice = "choice", warden = "warden", wakes = "warden" })[opts.vault]
      while not (g.vault and (not kind or g.vault.kind == kind)) and d < 200 do
        d = d + 1
        g.seed = g.seed + (kind and 1 or 0)
        g:newFloor(kind and 5 or d)
      end
      local v, p = g.vault, g.player
      if v then
        local x, y = v.ox, v.oy
        if opts.vault == "keeper" then
          for _, m in ipairs(g.monsters) do
            if m.vaultKey then
              for _, dir in ipairs({ { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } }) do
                local nx, ny = m.x + 2 * dir[1], m.y + 2 * dir[2]
                if g.map:isWalkable(nx, ny) and g.map:isWalkable(m.x + dir[1], m.y + dir[2]) and not g:monsterAt(nx, ny) then x, y = nx, ny end
              end
            end
          end
        end
        local there = g:monsterAt(x, y)
        for i, m in ipairs(g.monsters) do if m == there then table.remove(g.monsters, i) break end end
        p.x, p.y = x, y
        v.hasKey = opts.vault == "key" or opts.vault == "open"
        g:updateFOV()
        Render.attach(g)
        g.popups = {}
        if kind then
          v.hasKey = true
          g:playerAction({ type = "move", dx = v.x - x, dy = v.y - y })
          p.x, p.y = v.x, v.y
          g:updateFOV()
          if opts.vault == "wakes" then
            for _ = 1, 2 do g:playerAction({ type = "move", dx = v.x - x, dy = v.y - y }) end
            for _, m in ipairs(g.monsters) do if m.def.warden and m.statue then g:monsterAct(m) end end
          end
        end
        if opts.vault == "open" then g:playerAction({ type = "move", dx = v.x - x, dy = v.y - y }) end
        local dt = 1 / 60
        for _ = 1, math.floor((opts.at or 0.25) / dt + 0.5) do Render.update(dt, g) end
        if opts.mode == "examine" then
          startExamine(g)
          for i, e in ipairs(state.examine and state.examine.list or {}) do
            if e.kind == "vault" or e.ref.vaultKey or (kind and (e.ref.pick or e.ref.statue)) then state.examine.idx = i; Render.focus = e; break end
          end
        end
      end
    end
    if opts.drift then
      -- screenshot helper (with --floor 11, 13 or 14): a spore drift rolling in with a troll in it. "see": from
      -- outside; "in": you're in it; "burn": a flask has just gone into it, --at seconds in; "aim" (--mode aim)
      local p, d = g.player, g.drifts[1]
      for i = #g.monsters, 1, -1 do g.monsters[i] = nil end
      local m = require("src.core.entities").monster(require("src.core.entities").byId.cave_troll, d.x, d.y, g.depth)
      m.awake = true
      g.monsters[1] = m
      local want = opts.drift == "in" and 2 or 4
      local far = g.map:distances(d.x, d.y, want)
      for i, k in pairs(far) do
        local x, y = g.map:xy(i)
        if k == want and (x == d.x or y == d.y) then p.x, p.y = x, y end
      end
      g:updateFOV()
      Render.attach(g)
      g.popups = {}
      if opts.drift == "burn" or opts.drift == "aim" then g:addToInventory(Items.create("oil_flask")) end
      local slot
      for i, it in ipairs(p.inventory) do if it.id == "oil_flask" then slot = i end end
      if opts.drift == "burn" then g:throw(slot, d.x, d.y)
      elseif opts.drift == "aim" then startAim(g, slot)
      else g:tickDrifts() end
      local dt = 1 / 60
      for _ = 1, math.floor((opts.at or 0.25) / dt + 0.5) do Render.update(dt, g) end
      if opts.mode == "examine" then
        startExamine(g)
        for i, e in ipairs(state.examine and state.examine.list or {}) do
          if e.kind == "drift" then state.examine.idx = i; Render.focus = e; break end
        end
      end
    end
    if opts.spores then
      -- screenshot helper: the nearest Bloatcap in view bursts beside you, --at seconds in (0.25)
      local p, cap, best = g.player, nil, 99
      for _, m in ipairs(g:visibleMonsters()) do
        local d = math.max(math.abs(m.x - p.x), math.abs(m.y - p.y))
        if m.def.bursts and d < best then cap, best = m, d end
      end
      if cap then
        cap.hp = 0
        g:killMonster(cap)
        local dt = 1 / 60
        for _ = 1, math.floor((opts.at or 0.25) / dt + 0.5) do Render.update(dt, g) end
      end
    end
    if opts.omen then
      -- screenshot helper: an omen beginning, its pop-up half a second in
      g:beginOmen(opts.omen)
      Render.update(0, g)
      Render.update(0.5, g)
    end
    state.chestSeen = g.eventSeq
    if state.mode == "chest" then
      -- screenshot helper: open a chest from the pack and show the reveal --at seconds in
      state.mode = "inventory"
      local id = "chest_" .. (opts.chest or "silver")
      g:addToInventory(Items.create(id))
      for i, it in ipairs(g.player.inventory) do
        if it.id == id then g:playerAction({ type = "use", index = i }); break end
      end
      checkForChest(g)
      local at = opts.at or 3
      local dt = 1 / 60
      for _ = 1, math.floor(at / dt + 0.5) do stepChest(dt); Render.update(dt, g) end
      state.invSel = 1
    end
    if state.mode == "feats" then
      -- screenshot helper: the gallery over the pause menu (or over the title with --title)
      FeatFile.bank(g)
      state.featsReturn = opts.title and "title" or "pause"
      state.featSel = opts.sel or 1
      if opts.title then state.saved, state.game = g, nil end
    end
    if state.mode == "shop" then
      -- screenshot helper: Mother Gannet on this floor (or the next floor she visits), stall open
      local d = g.depth
      while not g.merchant and d < 30 do d = d + 1; g:newFloor(d) end
      if g.merchant then
        g.merchant.seen = true
        g.shop = g.merchant
        g.viewers = opts.renown or 9000
        Render.openShop(g)
        state.shopSel = opts.sel or 1
        if opts.at then g:buy(math.floor(opts.at)); Render.openShop(g) end
      else
        state.mode = "play"
      end
    end
    if state.mode == "legends" then
      -- screenshot helper: the Hall after --sel N (default 5) quick runs by the dumb bot; the last lit
      for k = 1, opts.sel or 5 do
        local run = Game.new((opts.seed or 1) * 100 + k, Game.Backgrounds.ORDER[k % 3 + 1])
        local steps = 0
        while not run.dead and steps < 20000 do Bot.step(run, "dumb"); steps = steps + 1 end
        if run.dead then state.legendRank = LegendFile.record(run); TallyFile.record(run) end
      end
      state.reckoning = opts.reckoning
      state.legendsReturn = "gameover"
    end
    if state.mode == "perk" then
      -- screenshot helper: a level up waiting for its perk
      if not g.perkOffer then g:queuePerk() end
      state.perkSel = opts.sel or 2
    end
    if state.mode == "shrine" then
      -- screenshot helper: a shrine on the current floor
      if not g.shrine then g:offerShrine() end
      state.shrineSel = opts.sel or 1
    end
    if state.mode == "chosen" then
      -- screenshot helper: the same, a moment after taking a blessing (--sel 1-3) or walking past (0)
      g.shrine = nil
      g:offerShrine()
      g:playerAction({ type = "bless", index = opts.sel or 1 })
      g.popups = {}
      state.mode = "play"
    end
    if state.mode == "hero" and opts.sel then
      -- screenshot helper: that many blessings, and every knack there is (--sel 0-11)
      g.blessings, g.perks = {}, {}
      for i = 1, opts.sel do g.blessings[i] = g.Blessings.defs[i].id end
      for i = 1, opts.sel * 3 do
        local d = g.Perks.defs[(i - 1) % #g.Perks.defs + 1]
        if i <= #g.Perks.defs or not d.once then g.perks[#g.perks + 1] = d.id end
      end
    end
    Render.update(0, g)
  elseif not opts.screenshot then
    state.saved = SaveFile.read()
    state.savedDaily = SaveFile.read(SaveFile.DAILY)
  end
  if DevChat and not opts.screenshot then
    DevChat.init({
      context = function() return devContext() end,
      canvas = function() return Render.canvas end,
      view = Render.view,
      fonts = Render.fonts.smooth,
      onOpen = function() Input.releaseAll() end,
      onClose = function() Input.releaseAll() end,
    })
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
  g:message("No healing potions. Pell starts tuning a sad song.", "bad")
end

-- Title menu entries (only shown when there is a saved run to continue).
local function titleOptions()
  local out = {}
  local g = state.saved
  if g then
    out[#out + 1] = { "continue", ("Continue: floor %d, level %d"):format(g.depth, g.player.level) }
  end
  out[#out + 1] = { "new", "New descent" }
  local d = state.savedDaily
  out[#out + 1] = { "daily", d and ("Daily delve: %s, floor %d"):format(Daily.short(d.daily), d.depth) or "Daily delve" }
  out[#out + 1] = { "feats", "Feats" }
  out[#out + 1] = { "legends", "Hall of Legends" }
  out[#out + 1] = { "skip", ("Skip ahead (test): < Floor %d >"):format(Settings.values.skipFloor or 10) }
  return out
end

-- Pause menu entries as { id, label } so the order can change freely.
local function pauseOptions()
  return {
    { "resume", "Resume" },
    { "swap", "Swap A/B buttons: " .. (Input.swapAB and "ON" or "OFF") },
    { "minimap", "Minimap: " .. (Settings.values.minimap and "ON" or "OFF") },
    { "volume", "Sound: " .. Sfx.level:upper() },
    { "music", "Music: " .. Music.level:upper() },
    { "font", "Font: " .. Render.fontStyle:upper() },
    { "help", "How to play" },
    { "log", "Message log" },
    { "feats", "Feats" },
    { "title", "Save and quit to title" },
    { "quit", "Save and quit game" },
  }
end

local function pauseLabels()
  local out = {}
  for i, o in ipairs(pauseOptions()) do out[i] = o[2] end
  return out
end

openFeats = function(from)
  state.featsReturn = from
  state.featSel = 1
  state.mode = "feats"
  Input.cancelRepeat()
  Sfx.play("menu")
end

-- The feat gallery: a grid, R.FEAT_COLS wide. B or Start goes back where it came from.
function handlers.feats(b)
  local n = #require("src.core.achievements").defs
  local cols = Render.FEAT_COLS
  local sel = state.featSel
  if b == "left" then sel = sel - 1
  elseif b == "right" then sel = sel + 1
  elseif b == "up" then sel = sel - cols
  elseif b == "down" then sel = sel + cols
  elseif b == "b" or b == "start" or b == "a" then
    state.mode = state.featsReturn
    Input.cancelRepeat()
    return
  else return end
  if sel < 1 or sel > n then
    -- wrap to the other end of the same column (or row) rather than off the grid
    if b == "up" then sel = sel + cols * math.ceil(n / cols); while sel > n do sel = sel - cols end
    elseif b == "down" then sel = (sel - 1) % cols + 1
    elseif b == "left" then sel = n
    else sel = 1 end
  end
  state.featSel = sel
  Sfx.play("menu")
end

-- Examine mode: L1 looks at the nearest thing in view; no turn passes while you look.
local function examineTarget()
  local ex = state.examine
  return ex and ex.list[ex.idx]
end

startExamine = function(g)
  local list = Examine.targets(g)
  if #list == 0 then
    g:message("Nothing in view worth a closer look.", "info")
    return
  end
  state.examine = { list = list, idx = 1 }
  state.mode = "examine"
  Render.focus = list[1]
  Input.cancelRepeat()
  Sfx.play("menu")
end

-- Aiming a throw: the D-pad picks what to throw at (nearest first), A throws, X switches to the
-- other kind of throwable, B backs out. No turn passes until it's thrown.
local function throwables(g)
  local list = {}
  for i, it in ipairs(g.player.inventory) do
    if it.def.effect == "throw" then list[#list + 1] = i end
  end
  return list
end

startAim = function(g, index)
  local list = g:throwTargets(index)
  if not list then return false end
  if #list == 0 then
    g:message("Nothing in range to throw at.", "info")
    state.mode = "play"
    return false
  end
  local idx = 1
  for i, e in ipairs(list) do
    if e.monster == state.aimLast then idx = i end
  end
  state.aim = { index = index, list = list, idx = idx, kinds = #throwables(g) }
  state.mode = "aim"
  Input.cancelRepeat()
  Sfx.play("menu")
  return true
end

function handlers.aim(b)
  local g, aim = state.game, state.aim
  if not aim or g.dead then state.mode, state.aim = "play", nil; return end
  local n = #aim.list
  if b == "right" or b == "down" or b == "r1" then
    aim.idx = aim.idx % n + 1
    Sfx.play("menu")
  elseif b == "left" or b == "up" or b == "l1" then
    aim.idx = (aim.idx - 2) % n + 1
    Sfx.play("menu")
  elseif b == "x" then
    -- the next kind of throwable in the pack, aimed at the same monster if it can be
    local kinds = throwables(g)
    if #kinds > 1 then
      local nextIndex = kinds[1]
      for k, i in ipairs(kinds) do
        if i == aim.index then nextIndex = kinds[k % #kinds + 1] end
      end
      state.aimLast = aim.list[aim.idx].monster
      startAim(g, nextIndex)
    end
  elseif b == "a" then
    local target = aim.list[aim.idx]
    state.aimLast = target.monster
    state.mode, state.aim = "play", nil
    g:playerAction({ type = "throw", index = aim.index, x = target.hits.x, y = target.hits.y })
    Input.cancelRepeat()
  elseif b == "b" or b == "start" then
    state.mode, state.aim = "play", nil
    Input.cancelRepeat()
  end
end

-- A wayside shrine: left/right picks a blessing, down goes to "Walk on by", A accepts.
-- B also moves to "Walk on by" (never skips outright, so a stray press can't waste a shrine).
function handlers.shrine(b)
  local g = state.game
  if not g.shrine then state.mode = "play"; return end
  local n = #g.shrine.offer
  local sel = state.shrineSel
  if b == "left" then
    state.shrineSel = (sel > n) and n or (sel > 1 and sel - 1 or n)
    Sfx.play("menu")
  elseif b == "right" then
    state.shrineSel = (sel > n) and 1 or (sel < n and sel + 1 or 1)
    Sfx.play("menu")
  elseif b == "down" or b == "b" then
    if sel <= n then state.shrineLast = sel end
    state.shrineSel = n + 1
    Sfx.play("menu")
  elseif b == "up" then
    if sel > n then state.shrineSel = math.min(state.shrineLast or 1, n) end
    Sfx.play("menu")
  elseif b == "start" then
    -- the pause menu returns to play, and play hands straight back to the shrine
    state.mode = "pause"
    state.pauseSel = 1
    Input.cancelRepeat()
  elseif b == "a" then
    -- a beat to read the cards first, so a double-tap on the stairs can't take one blind
    if love.timer.getTime() - (state.shrineOpened or 0) < 0.4 then return end
    g:playerAction({ type = "bless", index = (sel <= n) and sel or 0 })
    state.mode = "play"
    Input.cancelRepeat()
  end
end

-- A level up: left/right picks one of three perks, A takes it. There's no walking away from
-- this one: every level brings a knack.
function handlers.perk(b)
  local g = state.game
  if not g.perkOffer then state.mode = "play"; return end
  local n = #g.perkOffer.offer
  local sel = math.min(state.perkSel, n)
  if b == "left" then
    state.perkSel = sel > 1 and sel - 1 or n
    Sfx.play("menu")
  elseif b == "right" then
    state.perkSel = sel < n and sel + 1 or 1
    Sfx.play("menu")
  elseif b == "start" then
    state.mode = "pause"
    state.pauseSel = 1
    Input.cancelRepeat()
  elseif b == "a" then
    -- a beat to read the cards first, so a press meant for the fight can't take one blind
    if love.timer.getTime() - (state.perkOpened or 0) < 0.4 then return end
    g:playerAction({ type = "perk", index = sel })
    state.perkSel = 2
    state.perkOpened = love.timer.getTime()
    if not g.perkOffer then state.mode = "play" end
    Input.cancelRepeat()
  end
end

-- The chest reveal: a press skips to the end; once everything has landed, A, B, X or Start
-- goes back to where the chest was opened.
function handlers.chest(b)
  local rv = state.chest
  if not rv then state.mode = state.chestReturn; return end
  if b ~= "a" and b ~= "b" and b ~= "x" and b ~= "start" then return end
  if rv:canClose() then
    state.chest = nil
    Render.closeChest()
    state.mode = state.chestReturn
    Input.cancelRepeat()
  elseif not rv:done() then
    local wasOpen = rv.popped
    rv:skip()
    if not wasOpen then Sfx.play("chest"); Render.chestBurst() end
  end
end

-- Mother Gannet's stall: left/right picks a card, A buys it, B (or Start) leaves. No turns pass.
function handlers.shop(b)
  local g = state.game
  if not g.shop then state.mode = "play"; return end
  local n = #g.shop.stock
  if b == "left" then state.shopSel = (state.shopSel - 2) % n + 1; Sfx.play("menu")
  elseif b == "right" then state.shopSel = state.shopSel % n + 1; Sfx.play("menu")
  elseif b == "a" then
    if g:playerAction({ type = "buy", index = state.shopSel }) then Render.openShop(g) end
  elseif b == "b" or b == "start" then
    g:playerAction({ type = "leave" })
    state.mode = "play"
    Input.cancelRepeat()
  end
end

-- The Thirsty Stone: A feeds it (a turn passes), B (or Start) steps away.
function handlers.altar(b)
  local g = state.game
  if not g.altarOpen then state.mode = "play"; return end
  if b == "a" and not g:altarPrice() then
    g:playerAction({ type = "leave" })   -- it's full: nothing left to press A for
  elseif b == "a" then
    -- a beat between drinks, so a held or doubled press can't bleed you dry
    if love.timer.getTime() - (state.altarOpened or 0) < 0.5 then return end
    if g:playerAction({ type = "offer" }) then state.altarOpened = love.timer.getTime() end
    Input.cancelRepeat()
  elseif b == "b" or b == "start" then
    g:playerAction({ type = "leave" })
  end
  if not g.altarOpen then
    state.mode = "play"
    Input.cancelRepeat()
  end
end

function handlers.examine(b)
  local ex = state.examine
  local n = #ex.list
  if b == "right" or b == "down" or b == "l1" or b == "r1" then
    ex.idx = ex.idx % n + 1
    Sfx.play("menu")
  elseif b == "left" or b == "up" then
    ex.idx = (ex.idx - 2) % n + 1
    Sfx.play("menu")
  else
    state.mode, state.examine = "play", nil
    Render.focus = nil
    Input.cancelRepeat()
    return
  end
  Render.focus = ex.list[ex.idx]
end

function handlers.title(b)
  if state.titleConfirm then
    -- starting afresh throws the saved run away, so ask once
    if b == "a" then
      state.titleConfirm = false
      if state.titleAction == "skip" then startSkip() else openOrigins("title") end
    elseif b == "b" then state.titleConfirm = false end
    return
  end
  local options = titleOptions()
  state.titleSel = math.max(1, math.min(state.titleSel, #options))
  if (b == "left" or b == "right") and options[state.titleSel][1] == "skip" then
    local f = (Settings.values.skipFloor or 10) + (b == "left" and -1 or 1)
    Settings.values.skipFloor = math.max(Skip.MIN, math.min(Skip.MAX, f))
    Settings.save()
    Sfx.play("menu")
  elseif b == "up" then state.titleSel = state.titleSel > 1 and state.titleSel - 1 or #options; Sfx.play("menu")
  elseif b == "down" then state.titleSel = state.titleSel < #options and state.titleSel + 1 or 1; Sfx.play("menu")
  elseif b == "a" then
    local id = options[state.titleSel][1]
    if id == "continue" then continueGame(state.saved)
    elseif id == "daily" then openDaily("title")
    elseif id == "feats" then openFeats("title")
    elseif id == "legends" then
      state.legendsReturn, state.mode, state.reckoning = "title", "legends", false
      Sfx.play("menu")
    elseif state.saved then state.titleConfirm, state.titleAction = true, id
    elseif id == "skip" then startSkip()
    else openOrigins("title") end
  elseif b == "start" then state.helpReturn = "title"; state.mode = "help" end
end

-- The daily delve's choices as { id, label }. A try from an earlier day can still be finished.
local function dailyOptions()
  local out = {}
  local g, today = state.savedDaily, state.daily.today
  if g then
    out[1] = { "continue", (g.daily == today and "Continue: floor %d, level %d" or
      "Finish " .. Daily.short(g.daily) .. ": floor %d, level %d"):format(g.depth, g.player.level) }
  end
  out[#out + 1] = { "start", (g and g.daily == today) and "Start today again" or "Descend" }
  return out
end

function handlers.daily(b)
  local v = state.daily
  -- a beat first, so mashing A on the end screen can't start a try
  if b == "a" and love.timer.getTime() - v.opened < 0.25 then return end
  if v.confirm then
    if b == "a" then newDaily() elseif b == "b" then v.confirm = false end
    return
  end
  local options = dailyOptions()
  if b == "up" or b == "down" then
    if #options > 1 then v.sel = 3 - v.sel; Sfx.play("menu") end
  elseif b == "b" then
    state.mode = state.dailyBack
    Sfx.play("menu")
    Input.cancelRepeat()
  elseif b == "a" then
    if options[v.sel][1] == "continue" then continueGame(state.savedDaily)
    elseif state.savedDaily then v.confirm = true
    else newDaily() end
  end
end

function handlers.skipping(b)
  if b == "b" then state.skip = nil; state.mode = "title"; Sfx.play("menu") end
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
  local visibleBefore, ripplesBefore = #g:visibleMonsters(), g.stats.ripples or 0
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
  elseif b == "l1" then
    startExamine(g)
    return
  end
  -- stop running when something new shows up
  if #g:visibleMonsters() > visibleBefore or (g.stats.ripples or 0) > ripplesBefore then Input.cancelRepeat() end
end

function handlers.inventory(b)
  local g = state.game
  local n = #g.player.inventory
  if b == "up" then state.invSel = state.invSel > 1 and state.invSel - 1 or math.max(1, n); Sfx.play("menu")
  elseif b == "down" then state.invSel = state.invSel < n and state.invSel + 1 or 1; Sfx.play("menu")
  elseif b == "a" then
    local it = g.player.inventory[state.invSel]
    if it and it.def.effect == "throw" then
      startAim(g, state.invSel)
    elseif n > 0 then
      g:playerAction({ type = "use", index = state.invSel })
      state.invSel = math.max(1, math.min(state.invSel, #g.player.inventory))
      if g.dead then state.mode = "play" end
    end
  elseif b == "y" then
    if n > 0 then
      g:playerAction({ type = "drop", index = state.invSel })
      state.invSel = math.max(1, math.min(state.invSel, #g.player.inventory))
    end
  elseif b == "l1" or b == "r1" then
    state.mode = "hero"
    Sfx.play("menu")
  elseif b == "b" or b == "x" or b == "start" then
    state.mode = "play"
  end
end

-- The pack's other page: your blessings and knacks, and what they do.
function handlers.hero(b)
  if b == "l1" or b == "r1" then
    state.mode = "inventory"
    Sfx.play("menu")
  elseif b == "b" or b == "x" or b == "start" then
    state.mode = "play"
  end
end

function handlers.pause(b)
  local options = pauseOptions()
  if b == "up" then state.pauseSel = state.pauseSel > 1 and state.pauseSel - 1 or #options; Sfx.play("menu")
  elseif b == "down" then state.pauseSel = state.pauseSel < #options and state.pauseSel + 1 or 1; Sfx.play("menu")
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
    elseif id == "font" then
      Render.setFontStyle(Render.fontStyle == "pixel" and "smooth" or "pixel")
      Settings.values.font = Render.fontStyle
      Settings.save()
    elseif id == "volume" then
      Sfx.setLevel(Sfx.nextLevel(Sfx.level))
      Settings.values.volume = Sfx.level
      Settings.save()
      Sfx.play("menu")
    elseif id == "music" then
      Music.setLevel(Music.nextLevel(Music.level))
      Settings.values.music = Music.level
      Settings.save()
      Sfx.play("menu")
    elseif id == "help" then state.helpReturn = "pause"; state.mode = "help"
    elseif id == "log" then state.mode = "log"
    elseif id == "feats" then openFeats("pause")
    elseif id == "title" then saveRun(); toTitle()
    elseif id == "quit" then saveRun(); love.event.quit() end
  end
end

-- The background picker: left/right picks, A starts the descent, B goes back.
function handlers.origin(b)
  local n = #Game.Backgrounds.ORDER
  local sel = state.originSel
  if b == "left" then
    state.originSel = sel > 1 and sel - 1 or n
    Sfx.play("menu")
  elseif b == "right" then
    state.originSel = sel < n and sel + 1 or 1
    Sfx.play("menu")
  elseif b == "b" then
    state.mode = state.originBack
    Sfx.play("menu")
  elseif b == "a" then
    if love.timer.getTime() - (state.originOpened or 0) < 0.25 then return end
    local id = Game.Backgrounds.ORDER[sel]
    Settings.values.background = id
    Settings.save()
    newGame(opts.seed, id)
  end
end

-- The Landlord is beaten: go home a legend, or keep delving.
function handlers.victory(b)
  local g = state.game
  if not g.victoryOpen then state.mode = "play"; return end
  if b == "left" or b == "right" then
    state.victorySel = 3 - state.victorySel
    Sfx.play("menu")
  elseif b == "a" then
    -- (a long beat: nobody should retire by mashing A at a dying boss)
    if love.timer.getTime() - (state.victoryOpened or 0) < 1.2 then return end
    if state.victorySel == 1 then
      g:playerAction({ type = "retire" })
      state.mode = "gameover"
      Input.clear()
    else
      g:playerAction({ type = "delve" })
      state.mode = "play"
      Input.cancelRepeat()
    end
  end
end

function handlers.gameover(b)
  if b == "a" then
    if state.game.daily then openDaily("gameover") else openOrigins("gameover") end
  elseif b == "b" then toTitle()
  elseif b == "x" or b == "start" then
    state.legendsReturn, state.mode, state.reckoning = "gameover", "legends", false
    Sfx.play("menu")
  end
end

function handlers.legends(b)
  -- two pages: the ten best runs, and the Reckoning (every run added up)
  if b == "x" or b == "left" or b == "right" or b == "l1" or b == "r1" then
    state.reckoning = not state.reckoning
    Input.cancelRepeat()
    Sfx.play("menu")
  elseif b == "a" or b == "b" or b == "start" then
    state.mode = state.legendsReturn
    Input.cancelRepeat()
  end
end

---------------------------------------------------------------------------
-- LOVE callbacks
---------------------------------------------------------------------------

function love.update(dt)
  if DevChat then DevChat.update(dt) end
  if not (DevChat and DevChat.isOpen()) then   -- while the dev chat is open the game takes no input
    Input.update(dt)
    local b = Input.pop()
    while b do
      local h = handlers[state.mode]
      if h then h(b) end
      b = Input.pop()
    end
  end

  if state.mode == "skipping" and state.skip then
    -- the bot plays in slices, a few milliseconds a frame, so the progress screen keeps moving
    local job, t0 = state.skip, love.timer.getTime()
    repeat
      Skip.advance(job, 20)
    until job.done or love.timer.getTime() - t0 > 0.03
    if job.done then
      state.skip = nil
      startPlaying(job.game)
    end
  end

  local g = state.game
  if g and state.mode ~= "title" then
    checkForChest(g)
    if state.mode == "chest" then stepChest(dt) end
  end
  if g and g.dead then
    -- it's a roguelike: the run is over, and so is its save
    if state.savedDepth ~= false then
      if not opts.screenshot then SaveFile.deleteFor(g) end
      state.savedDepth = false
      state.legendRank = LegendFile.record(g)
      TallyFile.record(g)
      state.dailyResult = DailyFile.record(g)
    end
  elseif g and state.mode ~= "title" then
    if g.depth ~= state.savedDepth or g.turn - state.savedTurn >= AUTOSAVE_TURNS then saveRun() end
  end
  -- the last boss has fallen: a beat to watch it, then the victory screen (before any perk cards)
  if g and g.victoryOpen and state.mode == "play" and not g.dead then
    state.victoryWait = (state.victoryWait or 0) + dt
    if state.victoryWait >= 1.2 then
      state.mode = "victory"
      state.victorySel = 1
      state.victoryOpened = love.timer.getTime()
      state.victoryWait = 0
      Input.cancelRepeat()
    end
  end
  -- a shrine has appeared (on arriving at a shrine floor, or in a loaded save)
  if g and g.shrine and state.mode == "play" and not g.dead then
    state.mode = "shrine"
    state.shrineSel, state.shrineLast = 1, 1
    state.shrineOpened = love.timer.getTime()
    Input.cancelRepeat()
  end
  -- a level up: after a beat (so "LEVEL UP" can be seen), the perk cards come up
  if g and g.perkOffer and state.mode == "play" and not g.dead and not g.victoryOpen then
    state.perkWait = state.perkWait + dt
    if state.perkWait >= 0.6 then
      state.mode = "perk"
      state.perkSel = 2
      state.perkOpened = love.timer.getTime()
      state.perkWait = 0
      Input.cancelRepeat()
    end
  else
    state.perkWait = 0
  end
  -- walked into the merchant: open her stall
  if g and g.shop and state.mode == "play" and not g.dead then
    state.mode = "shop"
    state.shopSel = 1
    Render.openShop(g)
    Input.cancelRepeat()
  end
  -- walked into the Thirsty Stone
  if g and g.altarOpen and state.mode == "play" and not g.dead then
    state.mode = "altar"
    state.altarOpened = love.timer.getTime()
    Input.cancelRepeat()
  end
  if g and g.dead and state.mode == "play" then
    state.deathTimer = state.deathTimer + dt
    if state.deathTimer > 1.6 then state.mode = "gameover"; Input.clear() end
  end
  Render.update(dt, (state.mode ~= "title") and g or nil)
  Sfx.update((state.mode ~= "title") and g or nil)
  Music.update(dt, g)
end

function love.draw()
  Render.beginFrame()
  local g = state.game
  local L = labels()
  local overTitle = (state.mode == "help" and state.helpReturn == "title")
    or (state.mode == "feats" and state.featsReturn == "title")
    or (state.mode == "legends" and state.legendsReturn == "title")
  if state.mode == "skipping" and state.skip then
    Render.drawSkipping(state.skip, L)
  elseif state.mode == "origin" and state.originBack == "title" then
    Render.drawOrigins(state.originSel, L)
  elseif state.mode == "daily" then
    local labelsList = {}
    for i, o in ipairs(dailyOptions()) do labelsList[i] = o[2] end
    Render.drawDaily({ today = state.daily.today, list = DailyFile.list, options = labelsList,
      sel = state.daily.sel, confirm = state.daily.confirm }, L)
  elseif state.mode == "title" or overTitle then
    local labelsList = {}
    for i, o in ipairs(titleOptions()) do labelsList[i] = o[2] end
    local menu = { options = labelsList, sel = state.titleSel, confirm = state.titleConfirm }
    Render.drawTitle(L, Game.VERSION, menu)
  elseif g then
    Render.drawWorld(g)
    Render.showMinimap = Settings.values.minimap
    Render.packOpen = state.mode == "inventory" or state.mode == "hero"
    Render.drawHUD(g)
    -- the log would give the chest away, and the end screen has its own summary
    if state.mode ~= "chest" and state.mode ~= "gameover" and state.mode ~= "legends" then Render.drawLog(g) end
    if state.mode == "play" and Settings.values.minimap and not g.dead then Render.drawMinimap(g) end
    if state.mode ~= "shop" and state.mode ~= "chest" and state.mode ~= "altar" and state.mode ~= "victory" then Render.drawPopup() end
    if state.mode == "inventory" then Render.drawInventory(g, state.invSel, L)
    elseif state.mode == "hero" then Render.drawHero(g, L)
    elseif state.mode == "chest" then Render.drawChestReveal(state.chest, L)
    elseif state.mode == "pause" then Render.drawPause(state.pauseSel, pauseLabels(), g.twist)
    elseif state.mode == "map" then Render.drawMapScreen(g)
    elseif state.mode == "examine" then Render.drawExamine(g, examineTarget(), L, #state.examine.list)
    elseif state.mode == "aim" then Render.drawAim(g, state.aim, L)
    elseif state.mode == "shrine" then Render.drawShrine(g, state.shrineSel, L)
    elseif state.mode == "perk" then Render.drawPerks(g, state.perkSel, L)
    elseif state.mode == "origin" then Render.drawOrigins(state.originSel, L)
    elseif state.mode == "shop" then Render.drawShop(g, state.shopSel, L)
    elseif state.mode == "altar" then Render.drawAltar(g, L)
    elseif state.mode == "victory" then Render.drawVictory(g, state.victorySel, L)
    elseif state.mode == "log" then Render.drawFullLog(g)
    elseif state.mode == "gameover" or (state.mode == "legends" and state.legendsReturn == "gameover") then
      Render.drawGameOver(g, L, state.legendRank, state.dailyResult)
    end
  end
  if state.mode == "help" then Render.drawHelp(L) end
  if state.mode == "legends" and state.reckoning then
    Render.drawReckoning(TallyFile.tally, L)
  elseif state.mode == "legends" then
    Render.drawLegends(LegendFile.list, state.legendsReturn == "gameover" and state.legendRank or nil, L)
  end
  if state.mode == "feats" then Render.drawFeats(FeatFile.life, state.featsReturn == "pause" and g or nil, state.featSel, L) end
  Render.endFrame()
  if DevChat then DevChat.draw() end   -- on top of the canvas, so it is never in a screenshot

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

function love.keypressed(key)
  if DevChat and DevChat.keypressed(key) then return end
  Input.keypressed(key)
end
function love.textinput(t) if DevChat then DevChat.textinput(t) end end
function love.mousepressed(x, y, button) if DevChat then DevChat.mousepressed(x, y, button) end end
function love.focus(f)
  if not f then
    Input.releaseAll()
    saveRun()
  end
end

-- closing the window or the app saves the run (never blocks quitting)
function love.quit()
  saveRun()
  return false
end
function love.keyreleased(key) Input.keyreleased(key) end
local function devChatOpen() return DevChat and DevChat.isOpen() end
function love.gamepadpressed(_, button) if not devChatOpen() then Input.gamepadpressed(button) end end
function love.gamepadreleased(_, button) Input.gamepadreleased(button) end
function love.gamepadaxis(_, axis, value) if not devChatOpen() then Input.gamepadaxis(axis, value) end end

-- raw joystick fallback (pads SDL doesn't know as gamepads)
function love.joystickpressed(js, button)
  if not js:isGamepad() and not devChatOpen() then Input.rawpressed(button) end
end
function love.joystickreleased(js, button) if not js:isGamepad() then Input.rawreleased(button) end end
function love.joystickhat(js, _, direction) if not js:isGamepad() and not devChatOpen() then Input.hat(direction) end end
function love.joystickaxis(js, axis, value)
  if js:isGamepad() or devChatOpen() then return end
  if axis == 1 then Input.gamepadaxis("leftx", value) elseif axis == 2 then Input.gamepadaxis("lefty", value) end
end
function love.joystickadded(js)
  print(("joystick added: %s gamepad=%s guid=%s buttons=%d hats=%d axes=%d"):format(
    js:getName(), tostring(js:isGamepad()), js:getGUID(), js:getButtonCount(), js:getHatCount(), js:getAxisCount()))
end
