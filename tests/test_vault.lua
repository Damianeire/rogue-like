-- Vaults: placement (src/core/vault.lua), the keeper, the key and the door (game.lua)

local Game = require("src.core.game")
local Vault = require("src.core.vault")
local Items = require("src.core.items")
local Entities = require("src.core.entities")
local Examine = require("src.core.examine")
local Bot = require("src.core.bot")
local Host = require("src.core.host")
local Map = require("src.core.map")

local T = Map.T
local t = {}

-- A game on floor `depth` that has a vault of this kind (searching seeds from `from`).
local function withVault(depth, from, kind)
  for seed = from or 1, (from or 1) + 400 do
    local g = Game.new(seed)
    g:newFloor(depth)
    if g.vault and g.vault.kind == (kind or "treasury") then return g end
  end
  error("no vault found")
end

local function keeperOf(g)
  local found
  for _, m in ipairs(g.monsters) do
    if m.vaultKey then
      assert(not found, "one key, one keeper")
      found = m
    end
  end
  return found
end

-- The hero outside the vault door with nobody else about.
local function atDoor(from)
  local g = withVault(4, from)
  local v = g.vault
  g.monsters = {}
  g.traps = {}
  g.player.x, g.player.y = v.ox, v.oy
  g:updateFOV()
  return g, v, { type = "move", dx = v.x - v.ox, dy = v.y - v.oy }
end

local function hasEvent(g, name)
  for _, e in ipairs(g.events) do if e.name == name then return true end end
  return false
end

function t.vaults_turn_up_sometimes_never_on_floor_one_or_boss_floors()
  local seen, tries = 0, 150
  for seed = 1, tries do
    local g = Game.new(seed)
    assert(not g.vault, "never on floor 1")
    g:newFloor(3)
    assert(not g.vault, "never on a boss floor")
    g:newFloor(4)
    if g.vault then seen = seen + 1 end
  end
  local share = seen / tries
  assert(share > Vault.CHANCE - 0.13 and share < Vault.CHANCE + 0.13, "about as often as CHANCE: " .. share)
end

function t.a_vault_is_sealed_and_stocked()
  for k = 1, 15 do
    local g = withVault(5, k * 41)
    local v, map = g.vault, g.map
    assert(map:get(v.x, v.y) == T.LOCKED and v.locked and not v.hasKey)
    assert(map:get(v.ox, v.oy) == T.FLOOR, "you can stand in front of the door")
    local dist = map:distances(g.player.x, g.player.y)
    assert(dist[map:idx(v.ox, v.oy)], "and get there")
    assert(dist[map:idx(g.stairs.x, g.stairs.y)], "the stairs never depend on it")
    -- solid all the way round but for the door
    for y = v.y1 - 1, v.y2 + 1 do
      for x = v.x1 - 1, v.x2 + 1 do
        local i = map:idx(x, y)
        if Vault.inside(v, x, y) then
          assert(map:get(x, y) == T.FLOOR and not dist[i], "sealed off until the door opens")
        elseif not (x == v.x and y == v.y) then
          assert(map:get(x, y) == T.WALL, "walled in")
        end
      end
    end
    local inside, gear, slots = 0, 0, {}
    for _, it in ipairs(g.items) do
      if Vault.inside(v, it.x, it.y) then
        inside = inside + 1
        if it.def.slot then gear = gear + 1; slots[it.def.slot] = true end
        assert(it.def.slot or it.def.effect == "heal")
      end
    end
    assert(inside == 3 and gear == 2, "two pieces of gear and the potions")
    for _, m in ipairs(g.monsters) do assert(not Vault.inside(v, m.x, m.y), "nobody's in there") end
    for _, tr in ipairs(g.traps) do assert(not Vault.inside(v, tr.x, tr.y)) end
    assert(keeperOf(g), "somebody has the key")
  end
end

function t.the_prize_is_fine_or_better()
  local good, n = 0, 60
  for seed = 1, n do
    local prize, second, potions = Vault.stock(Vault.rng(seed, 4), 4)
    assert(prize.def.slot and second.def.slot and potions.def.effect == "heal" and potions.count == 2)
    if (prize.quality or 0) >= 1 then good = good + 1 end
  end
  assert(good >= n - 1, "nearly always Fine or Masterwork: " .. good)
end

function t.the_keeper_is_tougher_than_its_kind_and_never_a_thief()
  local def = Entities.byId.goblin
  local plain = Entities.monster(def, 1, 1, 4)
  local g = withVault(4)
  local k = keeperOf(g)
  local same = Entities.monster(k.def, 1, 1, 4)
  assert(k.maxHp > same.maxHp and k.hp == k.maxHp and k.dmg[2] == same.dmg[2] + Vault.KEEPER_DMG and k.xp > same.xp)
  local thief = Entities.monster(Entities.byId.snatchling, 1, 1, 8)
  local boss = Entities.boss(Entities.bosses[1], 1, 1, 0)
  local hooker = Entities.monster(Entities.byId.gaffling, 1, 1, 12)
  local r = Vault.rng(1, 1)
  for _ = 1, 20 do assert(Vault.pickKeeper(r, { thief, boss, plain, hooker }) == plain) end
  assert(Vault.pickKeeper(r, { thief, boss, hooker }) == nil)
  -- and one of the nearer half to the door
  local list = {}
  for x = 1, 10 do list[x] = Entities.monster(def, x, 1, 4) end
  for _ = 1, 30 do assert(Vault.pickKeeper(r, list, function(m) return 100 - m.x end).x >= 6) end
  assert(Examine.traits(k)[1]:find("vault key"), "examine says so first")
end

function t.vaults_leave_the_rest_of_the_floor_alone()
  local chance = Vault.CHANCE
  local function snapshot(p)
    Vault.CHANCE = p
    local g = Game.new(12)
    local v
    for d = 2, 5 do g:newFloor(d); v = v or g.vault end
    return g, v
  end
  local without = snapshot(0)
  local with, had = snapshot(1)
  Vault.CHANCE = chance
  assert(had, "there was one")
  local extra = with.monsters[#with.monsters].def.warden and 1 or 0
  assert(#with.monsters == #without.monsters + extra and with.rng:float() == without.rng:float(), "same dice")
  for i, m in ipairs(with.monsters) do
    if m.def.warden then break end
    local o = without.monsters[i]
    assert(m.def == o.def and m.x == o.x and m.y == o.y)
  end
end

function t.no_key_no_entry()
  local g, v, push = atDoor()
  local turn = g.turn
  assert(not g:playerAction(push), "no turn used")
  assert(g.turn == turn and g.player.x == v.ox and v.locked)
  assert(hasEvent(g, "vault_locked") and hasEvent(g, "vault_seen"))
  -- holding the button down doesn't fill the log
  local n = #g.log
  g:playerAction(push)
  assert(#g.log == n)
end

function t.kill_the_keeper_take_the_key_open_the_door()
  local g, v, push = atDoor()
  local p = g.player
  local m = Entities.monster(Entities.byId.goblin, p.x, p.y, 4)
  m.vaultKey = true
  -- somewhere the hero can step
  local step
  for _, d in ipairs(Map.DIRS) do
    if g.map:get(p.x + d[1], p.y + d[2]) == T.FLOOR and not g:hasItemAt(p.x + d[1], p.y + d[2]) then step = step or d end
  end
  m.x, m.y = p.x + step[1], p.y + step[2]
  g.monsters = { m }
  m.hp = 0
  g:killMonster(m)
  local key
  for _, it in ipairs(g.items) do if it.id == "vault_key" then key = it end end
  assert(key and key.x == m.x and key.y == m.y, "it drops the key")
  local packed = #p.inventory
  g.monsters = {}
  -- (only the key on that tile)
  for i = #g.items, 1, -1 do
    local it = g.items[i]
    if it ~= key and it.x == key.x and it.y == key.y then table.remove(g.items, i) end
  end
  assert(g:playerAction({ type = "move", dx = step[1], dy = step[2] }))
  assert(v.hasKey and #p.inventory == packed, "on the belt, not in the pack")
  assert(g:playerAction({ type = "move", dx = -step[1], dy = -step[2] }))
  local turn = g.turn
  assert(g:playerAction(push), "opening it takes a turn")
  assert(g.turn == turn + 1 and g.map:get(v.x, v.y) == T.OPEN_DOOR and not v.locked and not v.hasKey)
  assert(p.x == v.ox and p.y == v.oy, "you stay outside to admire the view")
  assert(g.map:isVisible(v.x + push.dx, v.y + push.dy), "and can see in")
  assert(hasEvent(g, "vault_open") and g.stats.vaults == 1)
  assert(g:playerAction(push) and p.x == v.x and p.y == v.y, "then walk through")
end

function t.a_grudgebones_keeps_the_key_until_it_stays_down()
  local g = atDoor()
  local p = g.player
  local m = Entities.monster(Entities.byId.grudgebones, p.x, p.y, 12)
  m.vaultKey = true
  g.monsters = { m }
  m.hp = 0
  g:killMonster(m)
  assert(m.heap and m.vaultKey and not hasEvent(g, "key_dropped"))
  g:killMonster(m)
  assert(hasEvent(g, "key_dropped"))
end

function t.nobody_teleports_into_a_locked_vault()
  local g, v = atDoor()
  -- nothing but the vault and the tile outside it: there is nowhere legal to land
  for i = 1, g.map.w * g.map.h do
    local x, y = g.map:xy(i)
    if not Vault.inside(v, x, y) and g.map.tiles[i] == T.FLOOR then g.map.tiles[i] = T.WALL end
  end
  g.player.x, g.player.y = (v.x < 40) and 70 or 5, 3
  local rnd = g.rng
  g.rng = { int = function(_, a, b) return a == 2 and (b == g.map.w - 1 and v.x1 or v.y1) or a end }
  assert(not g:teleportPlayer(), "never inside while it's locked")
  v.locked = false
  assert(g:teleportPlayer() and Vault.inside(v, g.player.x, g.player.y), "once it's open, why not")
  g.rng = rnd
end

function t.leaving_with_the_key_gets_a_remark_and_the_key_is_gone()
  local g, v = atDoor()
  v.hasKey = true
  g:descend()
  assert(hasEvent(g, "vault_missed"))
  assert(g.vault ~= v and not (g.vault and g.vault.hasKey), "it's no use on the next floor")
end

function t.map_and_examine_show_the_door()
  local g, v = atDoor()
  local info = g:exploredMap()
  assert(info.vault and info.vault.x == v.x and info.cells[g.map:idx(v.x, v.y)] == Game.CELL.VAULT)
  local listed = false
  for _, e in ipairs(Examine.targets(g)) do listed = listed or e.kind == "vault" end
  assert(listed)
  v.hasKey = true
  g:tryVault()
  assert(not g:exploredMap(info).vault, "an open vault is only a room")
end

function t.a_vault_survives_a_save()
  local g, v = atDoor()
  v.hasKey = true
  local h = assert(Game.deserialize(g:serialize()))
  assert(h.vault.locked and h.vault.hasKey and h.vault.x == v.x and h.map:get(v.x, v.y) == T.LOCKED)
  assert(h:playerAction({ type = "move", dx = v.x - v.ox, dy = v.y - v.oy }) and h.map:get(v.x, v.y) == T.OPEN_DOOR)
  -- and the key lying on the floor, and the keeper wearing it
  local k = withVault(4)
  k:placeItem(Items.create("vault_key"), k.player.x, k.player.y)
  local l = assert(Game.deserialize(k:serialize()))
  assert(keeperOf(l) and l.items[#l.items].def == Items.defs.vault_key)
end

function t.the_clever_bot_uses_the_key()
  local g, v = atDoor(60)
  v.hasKey = true
  g.items = {}
  for _ = 1, 5 do
    if not v.locked then break end
    Bot.step(g, "clever")
  end
  assert(not v.locked, "opened within a few turns of standing at the door")
end

function t.pell_has_lines_for_it()
  for _, k in ipairs({ "vault_seen", "keeper_seen", "key_found", "vault_open", "vault_missed" }) do
    assert(#Host.lines[k] >= 2 and Host.chance[k], k)
  end
end

-- What lies in the vault, and its suit of armour if it has one.
local function inside(g)
  local list, warden = {}, nil
  for _, it in ipairs(g.items) do if Vault.inside(g.vault, it.x, it.y) then list[#list + 1] = it end end
  for _, m in ipairs(g.monsters) do if m.def.warden then warden = m end end
  return list, warden
end

-- That vault open, the hero in its doorway and nobody else about but the warden.
local function opened(kind, from)
  local g = withVault(5, from, kind)
  local v = g.vault
  local items, warden = inside(g)
  g.monsters, g.traps = { warden }, {}
  v.hasKey = true
  g.player.x, g.player.y = v.ox, v.oy
  assert(g:playerAction({ type = "move", dx = v.x - v.ox, dy = v.y - v.oy }))
  g.player.x, g.player.y = v.x, v.y
  g.player.hp, g.player.maxHp = 200, 200
  g:updateFOV()
  g.playerDist = g.map:distances(v.x, v.y, 30)
  return g, items, warden
end

local function stand(g, x, y)
  g.player.x, g.player.y = x, y
  g:updateFOV()
  g:onPlayerEnter()
  g.playerDist = g.map:distances(x, y, 30)
end

function t.every_kind_turns_up()
  local n = {}
  for seed = 1, 400 do
    local k = Vault.kindFor(seed, 4)
    n[k] = (n[k] or 0) + 1
  end
  assert(n.treasury > 160 and n.choice > 70 and n.warden > 70)
end

function t.a_choice_is_three_good_things_and_you_get_one()
  for k = 1, 8 do
    local g, items = opened("choice", k * 37)
    assert(#items == 3)
    local slots = {}
    for _, it in ipairs(items) do
      assert(it.pick and it.def.slot and not slots[it.def.slot], "three slots")
      slots[it.def.slot] = true
    end
    local want = items[k % 3 + 1]
    local before = #g.items
    stand(g, want.x, want.y)
    assert(#g.items == before - 3, "one taken, two gone")
    assert(not want.pick and hasEvent(g, "vault_choice"))
    local got = 0
    for _, it in ipairs(g.player.inventory) do if it.id == want.id then got = got + 1 end end
    assert(got == 1)
  end
end

function t.the_armour_stands_still_until_you_take_something()
  local g, items, w = opened("warden")
  assert(w and w.statue and #items == 3)
  assert(#g:visibleMonsters() == 0, "it's furniture")
  local x, y = w.x, w.y
  for _ = 1, 6 do g:playerAction({ type = "wait" }) end
  assert(w.statue and w.x == x and w.y == y)
  stand(g, items[1].x, items[1].y)
  assert(g.vault.robbed and #inside(g) == 2, "the rest is still yours to take")
  for _ = 1, 4 do g:playerAction({ type = "wait" }) end
  assert(not w.statue and w.awake and w.sprite == "warden" and hasEvent(g, "warden_wakes"))
  assert(#g:visibleMonsters() == 1)
end

function t.the_armour_also_minds_being_hit()
  local g, _, w = opened("warden", 90)
  w.hp = w.hp - 1
  g:monsterAct(w)
  assert(not w.statue)
  local before = g.player.hp
  g.player.x, g.player.y = w.x, w.y
  for _, d in ipairs(Map.DIRS) do
    if g.map:isWalkable(w.x + d[1], w.y + d[2]) then g.player.x, g.player.y = w.x + d[1], w.y + d[2] end
  end
  for _ = 1, 12 do g:monsterAct(w) end
  assert(g.player.hp < before)
  g:killMonster(w)
  assert(g.achievements.unlocked.not_on_display)
end

function t.the_careful_bot_walks_away_from_a_dear_fight_with_the_armour()
  local g, _, w = opened("warden", 150)
  w.statue, w.awake, w.sprite = nil, true, w.def.sprite
  local p = g.player
  for _, d in ipairs(Map.DIRS) do
    if g.map:isWalkable(w.x + d[1], w.y + d[2]) then p.x, p.y = w.x + d[1], w.y + d[2] end
  end
  g:updateFOV()
  p.maxHp, p.hp = 20, 20
  p.inventory = {}
  w.hp, w.maxHp = 200, 200
  assert(Bot.shunnedWarden(g, { w }, p.hp) == w)
  local a = Bot.decide(g, "clever")
  assert(not (a.type == "move" and p.x + a.dx == w.x and p.y + a.dy == w.y), "no swinging at it")
  -- a nearly finished one is worth finishing, and one with company beside us is no longer the choice
  w.hp = 1
  assert(Bot.shunnedWarden(g, { w }, p.hp) == nil)
  w.hp = 200
  assert(Bot.shunnedWarden(g, { w, { def = {} } }, p.hp) == nil)
end

function t.the_armour_is_slow_and_grows_with_the_floor()
  local a, b = Vault.warden(2, 1, 1), Vault.warden(12, 1, 1)
  assert(a.speed == 50 and b.maxHp > a.maxHp * 2 and b.dmg[1] > a.dmg[1])
end

function t.the_new_kinds_save_and_load()
  for _, kind in ipairs({ "choice", "warden" }) do
    local g = withVault(5, 1, kind)
    local g2 = assert(Game.deserialize(g:serialize()))
    local items, w = inside(g2)
    assert(#items == 3 and g2.vault.kind == kind and (w ~= nil) == (kind == "warden"))
    assert(kind == "choice" and items[1].pick or kind == "warden" and items[1].warded and w.statue)
  end
end

function t.the_clever_bot_takes_the_best_of_three()
  for k = 1, 5 do
    local g, items = opened("choice", k * 31)
    local wanted, taken
    for _ = 1, 40 do
      wanted = Bot.bestPick(g) or wanted
      Bot.step(g, "clever")
      if #inside(g) == 0 then break end
    end
    for _, it in ipairs(items) do if not it.pick then taken = it end end
    assert(taken and taken == wanted, "took the one it was after")
  end
end

return t
