-- Hero stats: Game:stat, the character sheet and equip previews (src/core/game.lua)

local Game = require("src.core.game")
local Entities = require("src.core.entities")
local Items = require("src.core.items")

local t = {}

local function fresh()
  local g = Game.new(11)
  g.monsters, g.items = {}, {}
  return g
end

local function eq(a, b, what)
  assert(a == b, ("%s: expected %s, got %s"):format(what, tostring(b), tostring(a)))
end

function t.a_fresh_hero_has_the_old_numbers()
  local g = fresh()
  eq(g:stat("attack"), 0, "attack")
  eq(g:stat("defence"), 0, "defence")
  eq(g:stat("accuracy"), 0, "accuracy")
  eq(g:stat("evasion"), 0, "evasion")
  eq(g:stat("crit"), 8, "crit")
  eq(g:stat("maxHp"), 20, "max HP")
  eq(g.player.maxHp, 20, "cached max HP")
  local lo, hi = g:damageRange(g.player)
  eq(lo, 1, "cudgel low") ; eq(hi, 4, "cudgel high")
end

function t.levels_add_attack_every_second_level_and_five_hp_each()
  local g = fresh()
  local p = g.player
  for level = 1, 9 do
    p.level = level
    eq(g:stat("attack"), math.floor((level - 1) / 2), "attack at level " .. level)
    eq(g:stat("maxHp"), 20 + 5 * (level - 1), "max HP at level " .. level)
  end
end

function t.levelling_up_keeps_max_hp_and_heal_as_before()
  local g = fresh()
  local p = g.player
  p.hp = 10
  g:gainXp(p.xpNext)
  eq(p.level, 2, "level")
  eq(p.maxHp, 25, "max HP after level 2")
  eq(p.hp, 10 + math.ceil(25 * 0.3), "HP after level 2 (30% of the new max)")
end

function t.gear_adds_its_stats()
  local g = fresh()
  local p = g.player
  p.weapon = Items.create("flanged_mace")
  p.armor = Items.create("chainmail")
  eq(g:stat("accuracy"), 1, "mace accuracy")
  eq(g:stat("defence"), 4, "chain mail defence")
  eq(g:armorOf(p), 4, "armorOf agrees")
  eq(g:accuracyOf(p), 1, "accuracyOf agrees")
  local lo, hi = g:damageRange(p)
  eq(lo, 3, "mace low") ; eq(hi, 7, "mace high")
  p.weapon = Items.create("battle_axe")
  eq(g:stat("accuracy"), -1, "axe accuracy")
end

function t.courage_adds_attack_and_so_damage()
  local g = fresh()
  local p = g.player
  p.inventory = {}
  g:giveItem(Items.create("courage"), true)
  g:useItem(1)
  eq(g:stat("attack"), 3, "attack with courage")
  local lo, hi = g:damageRange(p)
  eq(lo, 4, "low with courage") ; eq(hi, 7, "high with courage")
  -- a courage buff from an old save has no stat name and still counts
  p.buffs.courage = { turns = 5, amount = 2 }
  eq(g:stat("attack"), 2, "old-save courage")
end

function t.hit_chance_uses_accuracy_and_evasion()
  local g = fresh()
  local p = g.player
  local m = Entities.monster(Entities.byId.goblin, p.x + 1, p.y, 1)
  m.eva = 0
  local base = g:hitChance(p, m)
  p.weapon = Items.create("flanged_mace")
  assert(math.abs(g:hitChance(p, m) - (base + 0.05)) < 1e-9, "+1 accuracy is +5% to hit")
  p.buffs.dodge = { stat = "evasion", amount = 2, turns = 3 }
  assert(math.abs(g:hitChance(m, p) - (g:hitChance(m, { kind = "player", level = 1, buffs = {} }) - 0.10)) < 1e-9,
    "+2 evasion is -10% for the monster")
end

function t.monsters_carry_their_own_stats()
  local g = fresh()
  local m = Entities.monster(Entities.byId.goblin, 3, 3, 1)
  eq(g:stat("defence", m), m.armor or 0, "monster defence")
  eq(g:stat("accuracy", m), m.acc or 0, "monster accuracy")
  eq(g:stat("crit", m), 5, "monster crit")
  eq(g:stat("maxHp", m), m.maxHp, "monster max HP")
end

function t.preview_shows_the_change_without_making_it()
  local g = fresh()
  local p = g.player
  local axe = Items.create("battle_axe")
  local now = g:statSheet()
  local after = g:previewEquip(axe)
  eq(p.weapon.id, "cudgel", "still holding the cudgel")
  eq(after.accuracy - now.accuracy, -1, "accuracy delta")
  eq(after.dmgLo, 4, "axe low") ; eq(after.dmgHi, 10, "axe high")
  eq(now.dmgLo, 1, "sheet low unchanged")
  assert(g:previewEquip(Items.create("potion")) == nil, "a potion isn't gear")
  local mail = g:previewEquip(Items.create("leather"))
  eq(mail.defence, 2, "leather in the armour slot")
  eq(mail.accuracy, 0, "weapon slot untouched by an armour preview")
end

function t.max_hp_gear_raises_hp_and_taking_it_off_clamps()
  local g = fresh()
  local p = g.player
  local amulet = { def = { slot = "armor", stats = { maxHp = 8 } }, name = "Test Charm" }
  p.hp = 15
  p.armor = amulet
  g:refreshStats(true)
  eq(p.maxHp, 28, "max HP with +8")
  eq(p.hp, 23, "current HP rises with it")
  p.armor = nil
  g:refreshStats(true)
  eq(p.maxHp, 20, "max HP back")
  eq(p.hp, 20, "HP clamped to the new max")
end

function t.equipping_swaps_per_slot()
  local g = fresh()
  local p = g.player
  p.inventory = {}
  g:giveItem(Items.create("short_sword"), true)
  g:giveItem(Items.create("jerkin"), true)
  g:useItem(1)
  eq(p.weapon.id, "short_sword", "sword wielded")
  eq(p.armor, nil, "armour slot still empty")
  -- the cudgel went back in the pack; the jerkin is still there
  local ids = {}
  for _, e in ipairs(p.inventory) do ids[e.def.id] = true end
  assert(ids.cudgel and ids.jerkin, "cudgel returned to the pack, jerkin kept")
  for i, e in ipairs(p.inventory) do
    if e.def.id == "jerkin" then g:useItem(i) break end
  end
  eq(p.armor.id, "jerkin", "jerkin worn")
  eq(p.weapon.id, "short_sword", "sword still wielded")
  eq(g:stat("defence"), 1, "defence from the jerkin")
end

function t.every_gear_item_has_a_slot_and_known_stats()
  local known = {}
  for _, name in ipairs(Game.STATS) do known[name] = true end
  for _, id in ipairs(Items.ids) do
    local d = Items.defs[id]
    if d.kind == "weapon" or d.kind == "armor" then
      assert(d.slot, id .. " has no slot")
      assert(d.stats, id .. " has no stats table")
    end
    for k in pairs(d.stats or {}) do assert(known[k], id .. " has an unknown stat " .. k) end
    assert(Game.STAT_LABELS, "labels exist")
  end
  for _, slot in ipairs(Game.SLOTS) do assert(type(slot) == "string") end
end

function t.stats_survive_save_and_continue()
  local g = fresh()
  local p = g.player
  p.weapon = Items.create("flanged_mace")
  p.armor = Items.create("leather")
  p.buffs.courage = { stat = "attack", turns = 9, amount = 3 }
  local before = g:statSheet()
  local h = assert(Game.deserialize(g:serialize()))
  local after = h:statSheet()
  for _, name in ipairs(Game.STATS) do eq(after[name], before[name], name .. " after loading") end
  eq(after.dmgLo, before.dmgLo, "damage low after loading")
end

return t
