-- Draws real frames with a pretend `love` (every drawing call does nothing), so a mistake in the drawing
-- code fails here instead of on the handheld. Added after v0.38.0 crashed on every wounded monster.

local Game = require("src.core.game")
local Entities = require("src.core.entities")
local Items = require("src.core.items")
local Examine = require("src.core.examine")
local Bot = require("src.core.bot")

local t = {}

local LABELS = setmetatable({}, { __index = function(_, k) return tostring(k):upper() end })

-- A do-nothing object: any method can be called on it. The few whose answers matter are filled in.
local function dummy(methods)
  return setmetatable(methods or {}, { __index = function() return function() end end })
end

local function font()
  return dummy({
    getWidth = function(_, s) return #tostring(s) * 10 end,
    getHeight = function() return 20 end,
    getWrap = function(_, s, w)
      local lines = {}
      for i = 1, math.max(1, math.ceil(#tostring(s) * 10 / w)) do lines[i] = tostring(s) end
      return w, lines
    end,
  })
end

local function image(w, h)
  return dummy({
    getDimensions = function() return w or 16, h or 16 end,
    getWidth = function() return w or 16 end,
    getHeight = function() return h or 16 end,
  })
end

local function fakeLove()
  local graphics = {
    getCanvasFormats = function() return {} end,
    getDimensions = function() return 1280, 720 end,
    newFont = font, newImageFont = font,
    newImage = function(d) return image(d and d:getWidth(), d and d:getHeight()) end,
    newQuad = function() return dummy() end,
  }
  for _, name in ipairs({ "circle", "clear", "ellipse", "line", "polygon", "rectangle", "pop", "push", "scale",
    "setBlendMode", "setColorMask", "setDefaultFilter", "setLineWidth", "setScissor", "translate", "setCanvas" }) do
    graphics[name] = function() end
  end
  -- (these complain about nil, as the real ones do)
  graphics.draw = function(d, q) assert(d ~= nil and q ~= nil, "drawing nothing") end
  graphics.print = function(s) assert(s ~= nil, "printing nothing") end
  graphics.printf = function(s, _, _, w) assert(s ~= nil and type(w) == "number", "printing nothing") end
  graphics.setFont = function(f) assert(f ~= nil, "no such font") end
  graphics.setColor = function(c) assert(c ~= nil, "no such colour") end
  return {
    graphics = graphics,
    image = { newImageData = image },
    math = { random = math.random },
    timer = { getTime = function() return 0 end },
  }
end

-- Runs fn(Render, frame) with the pretend love in place, and puts everything back afterwards.
local function withRender(fn)
  local before, loaded = rawget(_G, "love"), package.loaded["src.ui.render"]
  rawset(_G, "love", fakeLove())
  package.loaded["src.ui.render"] = nil
  local ok, err = xpcall(function()
    local R = require("src.ui.render")
    R.load()
    local function frame(g)
      R.update(1 / 60, g)
      R.beginFrame()
      R.drawWorld(g)
      R.drawHUD(g)
      R.drawLog(g)
      R.drawMinimap(g)
      R.drawPopup()
      R.endFrame()
    end
    fn(R, frame)
  end, debug.traceback)
  rawset(_G, "love", before)
  package.loaded["src.ui.render"] = loaded
  if not ok then error(err, 0) end
end

-- A monster of this kind beside the hero, awake and half dead.
local function beside(g, id)
  local p = g.player
  for _, d in ipairs({ { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } }) do
    local x, y = p.x + d[1], p.y + d[2]
    if g.map:isWalkable(x, y) and not g:monsterAt(x, y) then
      local m = Entities.monster(Entities.byId[id], x, y, g.depth)
      m.awake, m.hp = true, math.ceil(m.maxHp / 2)
      g.monsters[#g.monsters + 1] = m
      return m
    end
  end
end

function t.a_wounded_monster_of_every_kind()
  withRender(function(R, frame)
    for _, def in ipairs(Entities.defs) do
      local g = Game.new(5)
      R.attach(g)
      local m = assert(beside(g, def.id))
      frame(g)
      for _, id in ipairs({ "poison", "burning", "stun" }) do g.Status.apply(m, id, 3, 1, "a test") end
      frame(g)
      R.drawExamine(g, Examine.targets(g)[1], LABELS, 1)
    end
  end)
end

function t.every_floor_as_it_is_played()
  withRender(function(R, frame)
    for floor = 1, 24 do
      local g = Game.new(floor)
      R.attach(g)
      g.ward = true
      g:newFloor(floor)
      for i = 1, 60 do
        Bot.step(g, "clever")
        if i % 6 == 0 then frame(g) end
      end
      R.drawInventory(g, 1, LABELS)
      R.drawMapScreen(g)
      R.drawFullLog(g)
    end
  end)
end

function t.the_bosses_wounded()
  withRender(function(R, frame)
    for _, floor in ipairs({ 3, 6, 9, 15, 18, 21, 24 }) do
      local g = Game.new(3)
      R.attach(g)
      g:newFloor(floor)
      g.boss.hp = math.ceil(g.boss.maxHp / 3)
      g.player.x, g.player.y = g.boss.x, g.boss.y + 1
      g:updateFOV()
      frame(g)
    end
  end)
end

function t.the_landlords_furniture_whole_and_broken()
  withRender(function(R, frame)
    local g = Game.new(7)
    R.attach(g)
    g:newFloor(15)
    local b, f = g.boss, g.furniture[1]
    b.x, b.y, g.player.x, g.player.y = f.x - 1, f.y, f.x + 1, f.y
    g:updateFOV()
    frame(g)
    for _, e in ipairs(Examine.targets(g)) do R.drawExamine(g, e, LABELS, 2) end
    assert(g:bossCharge(b))
    frame(g)
    R.drawExamine(g, { kind = "monster", ref = b, x = b.x, y = b.y }, LABELS, 1)
  end)
end

function t.a_spore_drift_and_a_flask_into_it()
  withRender(function(R, frame)
    local g = Game.new(4)
    R.attach(g)
    g:newFloor(11)
    local d, p = g.drifts[1], g.player
    p.x, p.y = d.x, d.y
    g:updateFOV()
    frame(g)
    for _, e in ipairs(Examine.targets(g)) do R.drawExamine(g, e, LABELS, 2) end
    for i in pairs(d.zone) do
      local x, y = g.map:xy(i)
      if d.zone[i] == 2 and not g:monsterAt(x, y) then
        local m = Entities.monster(Entities.byId.cave_troll, x, y, 11)
        g.monsters = { m }
        g:addToInventory(Items.create("oil_flask"))
        for k, it in ipairs(p.inventory) do
          if it.id == "oil_flask" then
            R.drawAim(g, { index = k, idx = 1, list = g:throwTargets(k), kinds = 1 }, LABELS)
            assert(g:throw(k, x, y))
            break
          end
        end
        break
      end
    end
    assert(#g.drifts < 2)
    for _ = 1, 10 do frame(g) end
  end)
end

function t.the_hero_page_from_nothing_to_everything()
  withRender(function(R, frame)
    for n = 0, #Game.Blessings.defs do
      local g = Game.new(5)
      R.attach(g)
      for i = 1, n do g.blessings[i] = Game.Blessings.defs[i].id end
      for i = 1, n * 3 do g.perks[i] = Game.Perks.defs[(i - 1) % #Game.Perks.defs + 1].id end
      R.drawHero(g, LABELS)
      -- and the shrine in the wall, before and after
      g:offerShrine()
      frame(g)
      if g.shrine then g:chooseBlessing(1) end
      frame(g)
    end
  end)
end

function t.gear_looked_at_and_in_the_pack()
  withRender(function(R)
    local g = Game.new(5)
    R.attach(g)
    for _, id in ipairs(Items.ids) do
      local it = Items.create(id, 1)
      R.drawExamine(g, { kind = "item", ref = it, x = g.player.x, y = g.player.y }, LABELS, 1)
      if id ~= "vault_key" then g:addToInventory(it) end
    end
    g.player.weapon = Items.create("longsword")
    for i = 1, #g.player.inventory do R.drawInventory(g, i, LABELS) end
    for _, id in ipairs({ "dagger", "battle_axe", "longsword" }) do
      R.drawExamine(g, { kind = "item", ref = Items.create(id), x = 1, y = 1 }, LABELS, 1)
    end
  end)
end

function t.the_flooded_halls()
  withRender(function(R, frame)
    local g = Game.new(5)
    R.attach(g)
    g:newFloor(16)
    g.player.hp, g.player.maxHp = 900, 900
    local eel, hag = assert(beside(g, "thunder_eel")), assert(beside(g, "sump_hag"))
    frame(g)
    R.drawExamine(g, { kind = "monster", ref = hag, x = hag.x, y = hag.y }, LABELS, 2)
    g:monsterAct(eel)
    assert(eel.charge, "crackling")
    frame(g)
    R.drawExamine(g, { kind = "monster", ref = eel, x = eel.x, y = eel.y }, LABELS, 2)
    g:monsterAct(eel)
    g:monsterAct(eel)
    frame(g)
    hag.hp = 10
    hag.dived = nil
    g:surface(hag)
    frame(g)
    g:dive(hag)
    frame(g)
  end)
end

function t.the_vaults()
  withRender(function(R, frame)
    local done = {}
    for seed = 1, 300 do
      local g = Game.new(seed)
      g:newFloor(5)
      local v = g.vault
      if v and not done[v.kind] then
        done[v.kind] = true
        R.attach(g)
        local warden
        for _, m in ipairs(g.monsters) do if m.def.warden then warden = m end end
        g.monsters = { warden }
        v.hasKey = true
        g.player.x, g.player.y = v.ox, v.oy
        g:playerAction({ type = "move", dx = v.x - v.ox, dy = v.y - v.oy })
        g.player.x, g.player.y = v.x, v.y
        g:updateFOV()
        frame(g)
        for _, e in ipairs(Examine.targets(g)) do R.drawExamine(g, e, LABELS, 1) end
        for _, it in ipairs(g.items) do
          if it.pick or it.warded then g.player.x, g.player.y = it.x, it.y break end
        end
        g:onPlayerEnter()
        if warden then g:monsterAct(warden) assert(not warden.statue) end
        frame(g)
      end
    end
    assert(done.treasury and done.choice and done.warden)
  end)
end

function t.the_armouries()
  withRender(function(R, frame)
    local done = {}
    for seed = 1, 300 do
      local g = Game.new(seed)
      g:newFloor(5)
      local a = g.armoury
      if a and not done[a.kind] then
        done[a.kind] = true
        R.attach(g)
        local x, y = g.map:xy((next(a.doors)))
        g.player.x, g.player.y, g.player.hp = x, y, 900
        g:updateFOV()
        frame(g)
        for _, e in ipairs(Examine.targets(g)) do R.drawExamine(g, e, LABELS, 1) end
        g:upFromDice()
        frame(g)
      end
    end
    assert(done.asleep and done.dice and done.captain)
  end)
end

function t.the_kelpie()
  withRender(function(R, frame)
    for _, d in ipairs({ { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } }) do
      local g = Game.new(5)
      R.attach(g)
      g:newFloor(18)
      local b, p = g.boss, g.player
      g.monsters = { b }
      g.map:set(b.x + d[1], b.y + d[2], 2)
      p.x, p.y, p.hp, p.maxHp = b.x + d[1], b.y + d[2], 900, 900
      g:updateFOV()
      b.awake, b.cooldown = true, 0
      frame(g)
      g:monsterAct(b)
      assert(b.charge, "rearing")
      frame(g)
      R.drawExamine(g, { kind = "monster", ref = b, x = b.x, y = b.y }, LABELS, 1)
      g:monsterAct(b)
      g:monsterAct(b)
      for _ = 1, 8 do frame(g) end
      b.hp, b.cooldown = 60, 0
      g:monsterAct(b)
      assert(b.sunk, "under")
      frame(g)
      R.drawExamine(g, { kind = "monster", ref = b, x = b.x, y = b.y }, LABELS, 1)
    end
  end)
end

function t.the_ferryman()
  withRender(function(R, frame)
    for _, d in ipairs({ 1, 2 }) do
      local g = Game.new(5)
      R.attach(g)
      g:newFloor(21)
      local b, p = g.boss, g.player
      g.monsters = { b }
      for k = 1, 2 do g.map:set(b.x + k, b.y, 2) end
      p.x, p.y, p.hp, p.maxHp = b.x + d, b.y, 900, 900
      g:updateFOV()
      b.awake, b.cooldown, b.phase, b.hp = true, 0, 3, 40
      g:monsterAct(b)
      assert(b.swing == (d == 1 and "close" or "wide"), "winding up")
      frame(g)
      R.drawExamine(g, { kind = "monster", ref = b, x = b.x, y = b.y }, LABELS, 1)
      for _ = 1, 3 do g:monsterAct(b) frame(g) end
      for _ = 1, 8 do frame(g) end
    end
  end)
end

function t.the_toad_king()
  withRender(function(R, frame)
    local g = Game.new(5)
    R.attach(g)
    g:newFloor(24)
    local b, p = g.boss, g.player
    g.monsters = { b }
    for k = 1, 3 do g.map:set(b.x + k, b.y, 2) end
    p.x, p.y, p.hp, p.maxHp = b.x + 3, b.y, 900, 900
    g:updateFOV()
    b.awake, b.cooldown = true, 0
    g:monsterAct(b)
    assert(b.leap, "crouching")
    frame(g)
    R.drawExamine(g, { kind = "monster", ref = b, x = b.x, y = b.y }, LABELS, 1)
    for _ = 1, 3 do g:monsterAct(b) frame(g) end
    for _ = 1, 8 do frame(g) end
  end)
end

function t.the_washerwoman_and_her_stones()
  withRender(function(R, frame)
    local g = Game.new(5)
    R.attach(g)
    g:newFloor(27)
    local b, p, s = g.boss, g.player, g.menhirs[1]
    g.monsters = { b }
    g.map:revealAll()
    b.x, b.y, p.x, p.y, p.hp, p.maxHp = s.x - 1, s.y - 1, s.x - 1, s.y + 1, 900, 900
    g:updateFOV()
    b.awake, b.cooldown, b.phase, b.hp = true, 0, 3, 60
    g:monsterAct(b)
    assert(b.zone, "drawing breath")
    frame(g)
    R.drawExamine(g, { kind = "monster", ref = b, x = b.x, y = b.y }, LABELS, 1)
    R.drawExamine(g, { kind = "menhir", ref = s, x = s.x, y = s.y }, LABELS, 1)
    p.x, p.y = s.x + 1, s.y + 1
    g:updateFOV()
    for _ = 1, 4 do g:monsterAct(b) frame(g) end
    assert(s.broken, "the stone fell")
    for _ = 1, 8 do frame(g) end
  end)
end

function t.the_daily_screen_and_every_twist()
  withRender(function(R)
    local Daily = require("src.core.daily")
    local list = {}
    for d = 1, 9 do
      local day = Daily.key(2026, 5, d)
      Daily.begin(list, day)
      if d % 2 == 0 then
        Daily.finish(list, day, { renown = 5000, floor = 5, level = 4, kills = 20, turns = 1000, feats = 6,
          cause = "Cave Troll", date = "26 Dec", background = "duellist", won = d == 4 })
      end
    end
    for d = 1, 20 do
      local day = Daily.key(2026, 5, d)
      R.drawDaily({ today = day, list = list, options = { "Descend" }, sel = 1 }, LABELS)
      R.drawPause(1, { "Resume" }, Daily.twist(day))
    end
    R.drawPause(1, { "Resume" })
  end)
end

function t.the_end_and_the_records()
  withRender(function(R)
    local g = Game.new(5)
    g.dead, g.deathCause = true, "Imp"
    R.drawGameOver(g, LABELS, 1, nil)
    R.drawFeats({ first_blood = 2 }, nil, 1, LABELS)
    R.drawLegends({}, nil, LABELS)
    local Tally = require("src.core.tally")
    R.drawReckoning(Tally.new(), LABELS)
    R.drawReckoning(Tally.add(Tally.new(), g), LABELS)
    R.drawHelp(LABELS)
    R.drawTitle(LABELS, "0", { options = { "One", "Two" }, sel = 1 })
  end)
end

return t
