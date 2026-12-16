-- Item definitions. Data only: effects are applied in game.lua.

local Items = {}

Items.defs = {
  -- consumables
  potion = {
    name = "Healing Potion", sprite = "potion_red", kind = "consumable", effect = "heal", amount = 12,
    desc = "Restores 12 HP. Tastes of cherries and regret.", weight = 12, minDepth = 1,
  },
  courage = {
    name = "Draught of Courage", sprite = "potion_yellow", kind = "consumable", effect = "buff_dmg",
    amount = 3, turns = 25,
    desc = "+3 damage for 25 turns. Mostly fermented bravado.", weight = 6, minDepth = 1,
  },
  teleport_scroll = {
    name = "Scroll of Teleport", sprite = "scroll", kind = "consumable", effect = "teleport",
    desc = "Sends you somewhere else on this floor. Somewhere.", weight = 5, minDepth = 1,
  },
  mapping_scroll = {
    name = "Scroll of Mapping", sprite = "mapscroll", kind = "consumable", effect = "reveal",
    desc = "Reveals the whole floor. A cartographer died for this.", weight = 4, minDepth = 2,
  },

  -- weapons
  cudgel = {
    name = "Cudgel", sprite = "club", kind = "weapon", slot = "weapon", dmg = { 1, 4 }, stats = {},
    desc = "A stick with ambitions. Damage 1-4.", weight = 0, minDepth = 99,
  },
  short_sword = {
    name = "Short Sword", sprite = "sword", kind = "weapon", slot = "weapon", dmg = { 2, 6 }, stats = {},
    desc = "Pointy end goes in the monster. Damage 2-6.", weight = 4, minDepth = 1,
  },
  flanged_mace = {
    name = "Flanged Mace", sprite = "mace", kind = "weapon", slot = "weapon", dmg = { 3, 7 },
    stats = { accuracy = 1 },
    desc = "For when subtlety has failed. Damage 3-7, Accuracy +1.", weight = 3, minDepth = 3,
  },
  battle_axe = {
    name = "Battle Axe", sprite = "axe", kind = "weapon", slot = "weapon", dmg = { 4, 10 },
    stats = { accuracy = -1 },
    desc = "Heavy, honest, final. Damage 4-10, Accuracy -1.", weight = 2, minDepth = 5,
  },

  -- armour
  jerkin = {
    name = "Padded Jerkin", sprite = "jerkin", kind = "armor", slot = "armor", stats = { defence = 1 },
    desc = "Quilted optimism. Defence +1.", weight = 4, minDepth = 1,
  },
  leather = {
    name = "Leather Armour", sprite = "leather", kind = "armor", slot = "armor", stats = { defence = 2 },
    desc = "Smells of cow. Stops a goblin. Defence +2.", weight = 3, minDepth = 2,
  },
  chainmail = {
    name = "Chain Mail", sprite = "chainmail", kind = "armor", slot = "armor", stats = { defence = 4 },
    desc = "Thirty thousand tiny rings of confidence. Defence +4.", weight = 1, minDepth = 5,
  },

  -- treasure chests (rewarded for feats, occasionally found)
  chest_bronze = {
    name = "Wooden Chest", sprite = "chest_wood", kind = "consumable", effect = "box", tier = "bronze",
    desc = "A gift from an admirer. Contains one item.", weight = 0, minDepth = 99,
  },
  chest_silver = {
    name = "Iron Chest", sprite = "chest_iron", kind = "consumable", effect = "box", tier = "silver",
    desc = "Word of you is spreading. Two items, one of them gear.", weight = 0, minDepth = 99,
  },
  chest_gold = {
    name = "Gilded Chest", sprite = "chest_gold", kind = "consumable", effect = "box", tier = "gold",
    desc = "Someone important likes you. Three items, including better gear.", weight = 0, minDepth = 99,
  },
}

-- Equipment: `slot` says where it is worn and `stats` what it adds to the hero's stat line
-- (keys from Game.STATS: attack, defence, accuracy, evasion, crit, maxHp). A weapon's `dmg` is its
-- base damage range, before the hero's Attack is added.
local NO_STATS = {}

-- What an item adds to the hero's stats (an empty table for anything that isn't gear).
function Items.statsOf(item)
  return item and item.def.stats or NO_STATS
end

Items.tierName = { bronze = "Wooden", silver = "Iron", gold = "Gilded" }

-- stable ordered id list (pairs() order is not deterministic across Lua versions)
Items.ids = {}
for id, def in pairs(Items.defs) do
  def.id = id
  Items.ids[#Items.ids + 1] = id
end
table.sort(Items.ids)

function Items.create(id)
  local def = Items.defs[id]
  assert(def, "unknown item " .. tostring(id))
  return { def = def, id = id, name = def.name, sprite = def.sprite }
end

-- category: nil (anything), "equipment" (weapons and armour), "consumable"
function Items.random(rng, depth, category)
  local pool = {}
  for _, id in ipairs(Items.ids) do
    local d = Items.defs[id]
    local isEquip = d.slot ~= nil
    local ok = d.weight > 0 and d.minDepth <= depth
    if category == "equipment" then ok = ok and isEquip end
    if category == "consumable" then ok = ok and not isEquip end
    if ok then pool[#pool + 1] = d end
  end
  local d = rng:weighted(pool)
  return Items.create(d.id)
end

return Items
