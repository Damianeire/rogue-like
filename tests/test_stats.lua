-- Hero stats: Game:stat, the character sheet and equip previews (src/core/game.lua)

local Game = require("src.core.game")
local Entities = require("src.core.entities")
local Items = require("src.core.items")
local RNG = require("src.core.rng")
local Bot = require("src.core.bot")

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
  eq(g:stat("crit"), 0, "crit (the default hero, the Duellist, starts with none)")
  eq(Game.HERO_BASE.crit, 8, "everyone else starts on 8%")
  eq(g:stat("maxHp"), 20, "max HP")
  eq(g.player.maxHp, 20, "cached max HP")
  local lo, hi = g:damageRange(g.player)
  eq(lo, 1, "cudgel low") ; eq(hi, 4, "cudgel high")
end

function t.levels_add_five_hp_each_and_attack_comes_from_perks()
  local g = fresh()
  local p = g.player
  for level = 1, 9 do
    p.level = level
    eq(g:stat("attack"), 0, "no automatic attack at level " .. level .. " (Heavy Hands is a perk now)")
    eq(g:stat("maxHp"), 20 + 5 * (level - 1), "max HP at level " .. level)
  end
  -- the old rule is still there behind its switch
  Game.LEVEL_ATTACK = true
  p.level = 5
  local atk = g:stat("attack")
  Game.LEVEL_ATTACK = false
  eq(atk, 2, "the pre-v0.27 +1 Attack every second level")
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
    if d.kind ~= "consumable" and d.kind ~= "throwable" and d.kind ~= "key" then
      assert(d.slot, id .. " has no slot")
      assert(d.stats, id .. " has no stats table")
    end
    for k in pairs(d.stats or {}) do assert(known[k], id .. " has an unknown stat " .. k) end
    assert(Game.STAT_LABELS, "labels exist")
  end
  for _, slot in ipairs(Game.SLOTS) do assert(type(slot) == "string") end
end

function t.every_slot_has_gear_and_it_stacks_up()
  local g = fresh()
  local p = g.player
  local have = {}
  for _, id in ipairs(Items.ids) do
    local d = Items.defs[id]
    if d.slot and d.weight > 0 then have[d.slot] = (have[d.slot] or 0) + 1 end
  end
  for _, slot in ipairs(Game.SLOTS) do
    assert((have[slot] or 0) >= 2, "at least two findable items for the " .. slot .. " slot")
    assert(Game.SLOT_LABELS[slot], "a label for " .. slot)
  end
  p.armor = Items.create("chainmail")
  p.helmet = Items.create("iron_helm")
  p.shield = Items.create("buckler")
  p.ring = Items.create("ring_precision")
  p.amulet = Items.create("amulet_vigour")
  eq(g:stat("defence"), 4 + 2 + 1, "chain mail + iron helm + buckler")
  eq(g:stat("evasion"), -1 + 1, "iron helm and buckler cancel out")
  eq(g:stat("accuracy"), 2, "ring of precision")
  eq(g:stat("maxHp"), 28, "amulet of vigour")
end

function t.rings_go_on_and_come_off_by_slot()
  local g = fresh()
  local p = g.player
  p.inventory = {}
  g:giveItem(Items.create("ring_spite"), true)
  g:useItem(1)
  eq(p.ring.id, "ring_spite", "ring worn")
  eq(p.weapon.id, "cudgel", "weapon untouched")
  eq(g:stat("crit"), 5, "crit +5%")
  g:giveItem(Items.create("eelskin_ring"), true)
  g:useItem(1)
  eq(p.ring.id, "eelskin_ring", "ring swapped")
  eq(p.inventory[1].def.id, "ring_spite", "the old ring is back in the pack")
  eq(g:stat("crit"), 0, "crit back to normal")
  eq(g:stat("evasion"), 2, "evasion from the eel-skin ring")
end

function t.amulet_of_vigour_heals_what_it_adds()
  local g = fresh()
  local p = g.player
  p.inventory, p.hp = {}, 12
  g:giveItem(Items.create("amulet_vigour"), true)
  g:useItem(1)
  eq(p.maxHp, 28, "max HP")
  eq(p.hp, 20, "current HP up by 8 too")
end

function t.gear_never_thins_out_the_tonics()
  -- a mixed roll is gear with the frozen v0.9 share, whatever gear exists
  local rng = RNG.new(5)
  local n, potions, gear = 20000, 0, 0
  for _ = 1, n do
    local it = Items.random(rng, 6)
    if it.id == "potion" then potions = potions + 1 end
    if it.def.slot then gear = gear + 1 end
  end
  local consumables = 0
  for _, id in ipairs(Items.ids) do
    local d = Items.defs[id]
    if not d.slot and d.weight > 0 and d.minDepth <= 6 then consumables = consumables + d.weight end
  end
  local total = consumables + Items.GEAR_SHARE[5]
  local expectPotion = Items.defs.potion.weight / total
  assert(math.abs(potions / n - expectPotion) < 0.015,
    ("potions %.3f of finds, expected %.3f"):format(potions / n, expectPotion))
  assert(math.abs(gear / n - Items.GEAR_SHARE[5] / total) < 0.015, "gear share as frozen")
end

function t.bots_equip_by_stat_totals()
  local g = fresh()
  local p = g.player
  p.inventory = {}
  g:giveItem(Items.create("leather_cap"), true)
  eq(p.inventory[1].def.id, "leather_cap", "cap in the pack")
  eq(Bot.equipUpgrade(g), 1, "an empty helmet slot is worth filling")
  g:useItem(1)
  -- the iron helm (Def +2, Eva -1) scores the same as the cap (Def +1): no swap for nothing
  g:giveItem(Items.create("iron_helm"), true)
  assert(Bot.equipUpgrade(g) == nil, "no sideways swaps")
  g:giveItem(Items.create("horned_helm"), true)
  local i = Bot.equipUpgrade(g)
  assert(i and p.inventory[i].def.id == "horned_helm", "the horned helm (Def +1, Atk +1) is an upgrade")
  -- a worse weapon is never picked
  p.weapon = Items.create("battle_axe")
  p.inventory = {}
  g:giveItem(Items.create("short_sword"), true)
  assert(Bot.equipUpgrade(g) == nil, "keeps the axe")
end

function t.quality_shifts_damage_and_names_by_material()
  local fine = Items.create("short_sword", 1)
  eq(fine.name, "Fine Short Sword", "fine name")
  eq(Items.dmgOf(fine)[1], 3, "fine low") ; eq(Items.dmgOf(fine)[2], 7, "fine high")
  local rusty = Items.create("dagger", -1)
  eq(rusty.name, "Rusty Dagger", "metal goes rusty")
  eq(Items.dmgOf(rusty)[1], 1, "damage never below 1")
  eq(Items.dmgOf(rusty)[2], 3, "rusty high")
  eq(Items.create("leather", -1).name, "Worn Leather Armour", "leather wears")
  eq(Items.create("ring_precision", -1).name, "Tarnished Ring of Precision", "rings tarnish")
  eq(Items.create("plate", 2).name, "Masterwork Plate Armour", "masterwork")
  eq(Items.create("potion", 2).name, "Healing Potion", "consumables have no quality")
  assert(Items.create("potion", 2).quality == nil, "no quality on a potion")
  eq(Items.defs.short_sword.dmg[1], 2, "the definition is untouched")
end

function t.quality_moves_the_main_stat()
  eq(Items.statsOf(Items.create("chainmail", 2)).defence, 6, "masterwork chain mail")
  eq(Items.statsOf(Items.create("plate", -1)).evasion, -1, "other stats kept")
  eq(Items.statsOf(Items.create("ring_spite", 1)).crit, 7, "crit moves in steps of 2")
  eq(Items.statsOf(Items.create("amulet_vigour", 2)).maxHp, 14, "max HP moves in steps of 3")
  eq(Items.statsOf(Items.create("wolf_tooth", 1)).attack, 1, "wolf tooth keeps its attack")
  -- too flimsy to get worse: a worn leather cap would be Defence 0, so it stays a plain cap
  local cap = Items.create("leather_cap", -1)
  eq(cap.name, "Leather Cap", "plain after all")
  eq(Items.statsOf(cap).defence, 1, "still Defence +1")
  assert(cap.quality == nil, "no quality recorded")
  eq(Items.defs.chainmail.stats.defence, 4, "the definition is untouched")
end

function t.quality_feeds_the_stat_sheet()
  local g = fresh()
  local p = g.player
  p.weapon = Items.create("longsword", 2)
  p.armor = Items.create("scale_mail", 1)
  local lo, hi = g:damageRange(p)
  eq(lo, 5, "masterwork longsword low") ; eq(hi, 11, "masterwork longsword high")
  eq(g:stat("defence"), 4, "fine scale mail")
  local s = g:previewEquip(Items.create("longsword", -1))
  eq(s.dmgLo, 2, "a rusty one in preview")
end

function t.different_qualities_stack_apart()
  local g = fresh()
  local p = g.player
  p.inventory = {}
  g:giveItem(Items.create("spear", 1), true)
  g:giveItem(Items.create("spear"), true)
  g:giveItem(Items.create("spear", 1), true)
  eq(#p.inventory, 2, "two stacks")
  eq(p.inventory[1].count, 2, "the fine spears stack")
  local one = g:takeFromInventory(1)
  eq(one.name, "Fine Spear", "taking one keeps its quality")
  eq(Items.dmgOf(one)[2], 8, "and its damage")
end

function t.deeper_floors_roll_better_gear()
  local function avg(depth)
    local rng, total = RNG.new(9), 0
    for _ = 1, 4000 do total = total + Items.rollQuality(rng, depth) end
    return total / 4000
  end
  local a1, a5, a10 = avg(1), avg(5), avg(10)
  assert(a1 < a5 and a5 < a10, ("quality rises with depth (%.2f, %.2f, %.2f)"):format(a1, a5, a10))
  local r1, f1, m1 = Items.qualityOdds(1)
  eq(m1, 0, "no masterwork on floor 1")
  assert(r1 > 0.2, "floor 1 has plenty of rust")
  local r12, f12, m12 = Items.qualityOdds(12)
  assert(r12 + f12 + m12 < 1, "odds leave room for plain gear")
end

function t.stats_survive_save_and_continue()
  local g = fresh()
  local p = g.player
  p.weapon = Items.create("flanged_mace", 2)
  p.armor = Items.create("leather", -1)
  p.ring = Items.create("ring_spite", 1)
  p.amulet = Items.create("wolf_tooth")
  p.buffs.courage = { stat = "attack", turns = 9, amount = 3 }
  local before = g:statSheet()
  local h = assert(Game.deserialize(g:serialize()))
  local after = h:statSheet()
  for _, name in ipairs(Game.STATS) do eq(after[name], before[name], name .. " after loading") end
  eq(after.dmgLo, before.dmgLo, "damage low after loading")
end

return t
