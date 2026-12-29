-- Examine mode: targets in view and threat levels (src/core/examine.lua)

local Game = require("src.core.game")
local Entities = require("src.core.entities")
local Items = require("src.core.items")
local Examine = require("src.core.examine")

local t = {}

local function arena()
  local g = Game.new(3)
  g.monsters, g.items = {}, {}
  return g
end

local function near(g, def, dx, dy, depth)
  local p = g.player
  return Entities.monster(Entities.byId[def], p.x + dx, p.y + dy, depth or g.depth)
end

function t.a_rat_is_nothing_and_a_troll_is_not()
  local g = arena()
  local rat = near(g, "giant_rat", 1, 0)
  local troll = near(g, "cave_troll", 1, 0, 9)
  local rl = Examine.threat(g, rat)
  local tl = Examine.threat(g, troll)
  assert(rl <= 2, "a rat should be harmless or easy for a fresh hero, got " .. rl)
  assert(tl >= 4, "a floor 9 troll should be dangerous or deadly for a level 1 hero, got " .. tl)
end

function t.threat_falls_as_you_get_stronger()
  local g = arena()
  local troll = near(g, "cave_troll", 1, 0, 6)
  local before = Examine.threat(g, troll)
  local p = g.player
  p.level, p.maxHp, p.hp = 9, 60, 60
  p.weapon = Items.create("longsword")
  g.perks = { "heavy_hands", "heavy_hands", "calluses", "calluses" }   -- (a level 9 hero's knacks)
  local after = Examine.threat(g, troll)
  assert(after < before, ("better kit and more HP should lower the threat (%d -> %d)"):format(before, after))
end

function t.threat_rises_when_you_are_hurt()
  local g = arena()
  local gob = near(g, "goblin", 1, 0, 4)
  local p = g.player
  p.maxHp, p.hp = 40, 40
  local healthy = Examine.threat(g, gob)
  p.hp = 4
  assert(Examine.threat(g, gob) > healthy, "the same goblin is scarier on 4 HP")
end

function t.targets_are_what_you_can_see_monsters_first_nearest_first()
  local g = arena()
  local p = g.player
  local far = near(g, "goblin", 3, 0)
  local close = near(g, "giant_rat", 1, 0)
  g.monsters = { far, close }
  g:placeItem(Items.create("potion"), p.x, p.y)
  local map = g.map
  for _, m in ipairs(g.monsters) do map:set(m.x, m.y, require("src.core.map").T.FLOOR) end
  -- make exactly these tiles visible
  for i = 1, #map.visible do map.visible[i] = false end
  map.visible[map:idx(far.x, far.y)] = true
  map.visible[map:idx(close.x, close.y)] = true
  map.visible[map:idx(p.x, p.y)] = true
  local list = Examine.targets(g)
  assert(#list == 3, "two monsters and one item, got " .. #list)
  assert(list[1].ref == close and list[2].ref == far, "nearest monster first")
  assert(list[3].kind == "item", "items after monsters")
  map.visible[map:idx(far.x, far.y)] = false
  assert(#Examine.targets(g) == 2, "out of sight, out of the list")
end

function t.traits_describe_habits()
  local g = arena()
  local archer = near(g, "skeleton_archer", 2, 0, 5)
  local found = false
  for _, s in ipairs(Examine.traits(archer)) do if s:find("Shoots") then found = true end end
  assert(found, "archers are marked as shooters")
  local bossDef = Entities.bossById.banshee
  local b = Entities.boss(bossDef, 1, 1, 0)
  local tr = Examine.traits(b)
  assert(tr[1]:find("wail") and tr[2]:find("stairs"), "bosses say what they do")
  for _, def in ipairs(Entities.defs) do
    for _, line in ipairs(Examine.traits(Entities.monster(def, 1, 1, 5))) do
      assert(#line <= 40, "trait too long for the panel: " .. line)
    end
  end
end

function t.gear_is_weighed_against_what_you_wear()
  local g = arena()
  local p = g.player
  assert(Examine.compare(g, Items.create("potion")) == nil, "nothing to weigh a potion against")
  p.armor = nil
  local c = Examine.compare(g, Items.create("leather"))
  assert(c.verdict == "empty" and not c.worn)
  p.armor = Items.create("leather")
  c = Examine.compare(g, Items.create("chainmail"))
  assert(c.verdict == "better" and c.worn == p.armor)
  assert(#c.deltas == 1 and c.deltas[1].stat == "defence" and c.deltas[1].by == 2)
  assert(Examine.compare(g, Items.create("jerkin")).verdict == "worse")
  assert(Examine.compare(g, Items.create("leather")).verdict == "same")
  p.weapon = Items.create("dagger")
  c = Examine.compare(g, Items.create("battle_axe"))
  assert(c.deltas[1].stat == "damage" and c.deltas[1].by > 0 and c.deltas[1].hi > c.deltas[1].lo)
  local acc
  for _, d in ipairs(c.deltas) do if d.stat == "accuracy" then acc = d.by end end
  assert(acc == -3, "an axe is clumsier than a dagger")
  assert(p.weapon.id == "dagger" and p.armor.id == "leather", "looking changes nothing")
end

return t
