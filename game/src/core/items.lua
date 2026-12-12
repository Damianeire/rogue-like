-- Item definitions. Data only: effects are applied in game.lua.

local Items = {}

Items.defs = {
  -- consumables
  tonic = {
    name = "Healing Tonic", sprite = "potion_red", kind = "consumable", effect = "heal", amount = 12,
    desc = "Restores 12 HP. Tastes like regret and cherries.", weight = 12, minDepth = 1,
  },
  courage = {
    name = "Fizzy Courage", sprite = "potion_yellow", kind = "consumable", effect = "buff_dmg",
    amount = 3, turns = 25,
    desc = "+3 damage for 25 turns. Not approved by any medical body.", weight = 6, minDepth = 1,
  },
  coupon = {
    name = "Teleport Coupon", sprite = "coupon", kind = "consumable", effect = "teleport",
    desc = "Sends you somewhere else on this floor. Terms and conditions apply.", weight = 5, minDepth = 1,
  },
  floorplan = {
    name = "Leaked Floor Plan", sprite = "floorplan", kind = "consumable", effect = "reveal",
    desc = "Reveals the whole floor. Someone in production is getting fired.", weight = 4, minDepth = 2,
  },

  -- weapons
  chair = {
    name = "Folding Chair", sprite = "chair", kind = "weapon", dmg = { 1, 4 }, acc = 0,
    desc = "A classic. Damage 1-4.", weight = 0, minDepth = 99,
  },
  micstand = {
    name = "Mic Stand", sprite = "micstand", kind = "weapon", dmg = { 2, 6 }, acc = 0,
    desc = "Heavy base, long reach, great feedback. Damage 2-6.", weight = 4, minDepth = 1,
  },
  clipboard = {
    name = "Spiked Clipboard", sprite = "clipboard", kind = "weapon", dmg = { 3, 7 }, acc = 1,
    desc = "Middle management, weaponised. Damage 3-7.", weight = 3, minDepth = 3,
  },
  fireaxe = {
    name = "Fire Axe", sprite = "fireaxe", kind = "weapon", dmg = { 4, 10 }, acc = -1,
    desc = "In case of emergency. This counts. Damage 4-10.", weight = 2, minDepth = 5,
  },

  -- armour
  hivis = {
    name = "Hi-Vis Vest", sprite = "vest", kind = "armor", armor = 1,
    desc = "Everyone assumes you're meant to be here. Armour 1.", weight = 4, minDepth = 1,
  },
  sequins = {
    name = "Sequined Jacket", sprite = "jacket", kind = "armor", armor = 2,
    desc = "Deflects blows and attention. Armour 2.", weight = 3, minDepth = 2,
  },
  riotgear = {
    name = "Riot Gear", sprite = "riot", kind = "armor", armor = 4,
    desc = "Left over from the season finale. Armour 4.", weight = 1, minDepth = 5,
  },

  -- loot boxes (given by achievements, occasionally found)
  box_bronze = {
    name = "Bronze Fan Box", sprite = "box_bronze", kind = "consumable", effect = "box", tier = "bronze",
    desc = "A gift from the fans. Contains one item.", weight = 0, minDepth = 99,
  },
  box_silver = {
    name = "Silver Fan Box", sprite = "box_silver", kind = "consumable", effect = "box", tier = "silver",
    desc = "The fans like you. Contains two items, one of them gear.", weight = 0, minDepth = 99,
  },
  box_gold = {
    name = "Gold Fan Box", sprite = "box_gold", kind = "consumable", effect = "box", tier = "gold",
    desc = "The fans love you. Three items, including better gear.", weight = 0, minDepth = 99,
  },
}

Items.tierName = { bronze = "Bronze", silver = "Silver", gold = "Gold" }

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
    local isEquip = d.kind == "weapon" or d.kind == "armor"
    local ok = d.weight > 0 and d.minDepth <= depth
    if category == "equipment" then ok = ok and isEquip end
    if category == "consumable" then ok = ok and not isEquip end
    if ok then pool[#pool + 1] = d end
  end
  local d = rng:weighted(pool)
  return Items.create(d.id)
end

return Items
