-- Item definitions. Data only: effects are applied in game.lua.

local Items = {}

Items.defs = {
  -- consumables
  potion = {
    name = "Healing Potion", sprite = "potion_red", kind = "consumable", effect = "heal", amount = 12,
    desc = "Restores 12 HP and cures poison. Tastes of cherries and regret.", weight = 12, minDepth = 1,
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

  -- throwables (src/core/throwing.lua). Weight 0: they turn up on their own roll each floor, so
  -- they never thin out the potions in the ordinary item pool.
  throwing_knife = {
    name = "Throwing Knife", sprite = "throwing_knife", kind = "throwable", effect = "throw",
    dmg = { 2, 5 }, range = 6, accuracy = 1, breakChance = 0.25,
    desc = "Balanced for throwing. Lands where it hits, so go and fetch it.",
    weight = 0, minDepth = 1,
  },
  oil_flask = {
    name = "Oil Flask", sprite = "oil_flask", kind = "throwable", effect = "throw",
    dmg = { 4, 8 }, splash = { 2, 4 }, range = 5, burns = true,
    ignite = { turns = 3, dmg = 2 },     -- whatever it bursts on keeps burning (src/core/status.lua)
    desc = "Lamp oil and a lit rag. Sets its target alight. Mind the splash.",
    weight = 0, minDepth = 3,
  },

  -- weapons
  cudgel = {
    material = "soft",
    name = "Cudgel", sprite = "club", kind = "weapon", slot = "weapon", dmg = { 1, 4 }, stats = {}, stuns = true,
    desc = "A stick with ambitions.", weight = 0, minDepth = 99,
  },
  dagger = {
    name = "Dagger", sprite = "dagger", kind = "weapon", slot = "weapon", dmg = { 1, 4 },
    stats = { accuracy = 2, crit = 5 },
    desc = "Quick, quiet and rude.", weight = 3, minDepth = 1,
  },
  short_sword = {
    name = "Short Sword", sprite = "sword", kind = "weapon", slot = "weapon", dmg = { 2, 6 }, stats = {},
    desc = "Pointy end goes in the monster.", weight = 4, minDepth = 1,
  },
  spear = {
    name = "Spear", sprite = "spear", kind = "weapon", slot = "weapon", dmg = { 2, 7 },
    stats = { accuracy = 1 },
    desc = "Keeps the problem at arm's length, plus a bit.", weight = 3, minDepth = 2,
  },
  flanged_mace = {
    name = "Flanged Mace", sprite = "mace", kind = "weapon", slot = "weapon", dmg = { 3, 7 },
    stats = { accuracy = 1 }, stuns = true,
    desc = "For when subtlety has failed.", weight = 3, minDepth = 3,
  },
  longsword = {
    name = "Longsword", sprite = "longsword", kind = "weapon", slot = "weapon", dmg = { 3, 9 }, stats = {},
    desc = "A proper sword, for proper heroes.", weight = 2, minDepth = 4,
  },
  battle_axe = {
    name = "Battle Axe", sprite = "axe", kind = "weapon", slot = "weapon", dmg = { 4, 10 },
    stats = { accuracy = -1 },
    desc = "Heavy, honest, final.", weight = 2, minDepth = 5,
  },

  warhammer = {
    name = "Warhammer", sprite = "warhammer", kind = "weapon", slot = "weapon", dmg = { 5, 11 },
    stats = { accuracy = -1, crit = 3 }, stuns = true,
    desc = "Solves most problems once.", weight = 1, minDepth = 7,
  },

  -- armour
  jerkin = {
    material = "soft",
    name = "Padded Jerkin", sprite = "jerkin", kind = "armor", slot = "armor", stats = { defence = 1 },
    desc = "Quilted optimism.", weight = 4, minDepth = 1,
  },
  leather = {
    material = "soft",
    name = "Leather Armour", sprite = "leather", kind = "armor", slot = "armor", stats = { defence = 2 },
    desc = "Smells of cow. Stops a goblin.", weight = 3, minDepth = 2,
  },
  scale_mail = {
    name = "Scale Mail", sprite = "scale_mail", kind = "armor", slot = "armor", stats = { defence = 3 },
    desc = "Something's scales. Best not to ask.", weight = 2, minDepth = 3,
  },
  chainmail = {
    name = "Chain Mail", sprite = "chainmail", kind = "armor", slot = "armor", stats = { defence = 4 },
    desc = "Thirty thousand tiny rings of confidence.", weight = 1, minDepth = 5,
  },

  plate = {
    name = "Plate Armour", sprite = "plate", kind = "armor", slot = "armor", stats = { defence = 5, evasion = -1 },
    desc = "You clank. Everything knows you're coming. It doesn't help them.",
    weight = 1, minDepth = 8,
  },

  -- helmets
  leather_cap = {
    material = "soft",
    name = "Leather Cap", sprite = "cap", kind = "helmet", slot = "helmet", stats = { defence = 1 },
    desc = "Keeps the drips off.", weight = 3, minDepth = 1,
  },
  iron_helm = {
    name = "Iron Helm", sprite = "helm", kind = "helmet", slot = "helmet",
    stats = { defence = 2, evasion = -1 },
    desc = "Rings like a bell when struck.", weight = 2, minDepth = 3,
  },
  horned_helm = {
    name = "Horned Helm", sprite = "horned_helm", kind = "helmet", slot = "helmet",
    stats = { defence = 1, attack = 1 },
    desc = "Historically dubious, personally motivating.", weight = 1, minDepth = 5,
  },

  -- shields
  buckler = {
    material = "soft",
    name = "Buckler", sprite = "buckler", kind = "shield", slot = "shield",
    stats = { defence = 1, evasion = 1 },
    desc = "Small, round and slightly smug.", weight = 3, minDepth = 1,
  },
  kite_shield = {
    name = "Kite Shield", sprite = "kite_shield", kind = "shield", slot = "shield", stats = { defence = 2 },
    desc = "Shaped like a kite. Does not fly.", weight = 2, minDepth = 3,
  },
  tower_shield = {
    material = "soft",
    name = "Tower Shield", sprite = "tower_shield", kind = "shield", slot = "shield",
    stats = { defence = 3, evasion = -1 },
    desc = "Less a shield than a door you carry.", weight = 1, minDepth = 6,
  },

  -- rings
  ring_precision = {
    qstat = "accuracy",
    material = "jewel",
    name = "Ring of Precision", sprite = "ring_blue", kind = "ring", slot = "ring", stats = { accuracy = 2 },
    desc = "Steadies the hand, if not the nerves.", weight = 2, minDepth = 2,
  },
  ring_spite = {
    qstat = "crit", qstep = 2,
    material = "jewel",
    name = "Ring of Spite", sprite = "ring_red", kind = "ring", slot = "ring", stats = { crit = 5 },
    desc = "Finds the soft bits for you.", weight = 2, minDepth = 3,
  },
  eelskin_ring = {
    qstat = "evasion",
    material = "jewel",
    name = "Eel-skin Ring", sprite = "ring_green", kind = "ring", slot = "ring", stats = { evasion = 2 },
    desc = "Slippery. So are you, now.", weight = 1, minDepth = 5,
  },

  -- amulets
  amulet_vigour = {
    qstat = "maxHp", qstep = 3,
    material = "jewel",
    name = "Amulet of Vigour", sprite = "amulet_red", kind = "amulet", slot = "amulet", stats = { maxHp = 8 },
    desc = "Warm to the touch, like a good stew.", weight = 2, minDepth = 2,
  },
  wolf_tooth = {
    qstat = "crit", qstep = 2,
    material = "soft",
    name = "Wolf-tooth Charm", sprite = "wolf_tooth", kind = "amulet", slot = "amulet",
    stats = { attack = 1, crit = 3 },
    desc = "The wolf wanted it back.", weight = 2, minDepth = 4,
  },
  heartwood = {
    qstat = "maxHp", qstep = 3,
    material = "soft",
    name = "Heartwood Amulet", sprite = "amulet_green", kind = "amulet", slot = "amulet",
    stats = { defence = 1, maxHp = 5 },
    desc = "Carved from a very patient oak.", weight = 1, minDepth = 6,
  },

  -- a vault's key (src/core/vault.lua): dropped by its keeper, never goes in the pack
  vault_key = {
    name = "Vault Key", sprite = "vault_key", kind = "key", effect = "key",
    desc = "Heavy, cold and important. Somewhere on this floor is the door it fits.", weight = 0, minDepth = 99,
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
  return item and (item.stats or item.def.stats) or NO_STATS
end

-- A weapon's damage range, after its quality.
function Items.dmgOf(item)
  return item.dmg or item.def.dmg
end

-- Quality tiers for gear. A weapon's damage moves by the tier, other gear's main stat (`qstat`,
-- defence unless the item says otherwise) by tier x `qstep`. The worst tier's name depends on what
-- the thing is made of. Rolled when the item is made: deeper floors and better chests roll better.
Items.QUALITY = {
  [-1] = { prefix = { metal = "Rusty", soft = "Worn", jewel = "Tarnished" }, colour = "g" },
  [0] = { colour = "G" },
  [1] = { prefix = "Fine", colour = "c" },
  [2] = { prefix = "Masterwork", colour = "y" },
}

function Items.qualityColour(item)
  return Items.QUALITY[item.quality or 0].colour
end

-- Chances of each tier at a given depth (chests pass their bonus in as extra depth).
function Items.qualityOdds(depth)
  local rusty = math.max(0.03, 0.30 - 0.03 * depth)
  local master = math.max(0, math.min(0.2, 0.015 * (depth - 3)))
  local fine = math.min(0.4, 0.08 + 0.03 * depth)
  return rusty, fine, master
end

function Items.rollQuality(rng, depth)
  local rusty, fine, master = Items.qualityOdds(depth)
  local r = rng:float()
  if r < rusty then return -1 end
  r = r - rusty
  if r < master then return 2 end
  r = r - master
  if r < fine then return 1 end
  return 0
end
Items.tierName = { bronze = "Wooden", silver = "Iron", gold = "Gilded" }

-- stable ordered id list (pairs() order is not deterministic across Lua versions)
Items.ids = {}
for id, def in pairs(Items.defs) do
  def.id = id
  Items.ids[#Items.ids + 1] = id
end
table.sort(Items.ids)

-- quality: -1 to 2 for gear (see Items.QUALITY), ignored for anything else.
function Items.create(id, quality)
  local def = Items.defs[id]
  assert(def, "unknown item " .. tostring(id))
  local item = { def = def, id = id, name = def.name, sprite = def.sprite }
  local q = def.slot and (quality or 0) or 0
  if q == 0 then return item end
  if def.dmg then
    item.dmg = { math.max(1, def.dmg[1] + q), math.max(1, def.dmg[2] + q) }
  else
    local key, step = def.qstat or "defence", def.qstep or 1
    local base = def.stats[key] or 0
    if base + q * step < 1 then return item end   -- too flimsy to get any worse: plain after all
    item.stats = {}
    for k, v in pairs(def.stats) do item.stats[k] = v end
    item.stats[key] = base + q * step
  end
  local tier = Items.QUALITY[q]
  local prefix = type(tier.prefix) == "table" and tier.prefix[def.material or "metal"] or tier.prefix
  item.name = prefix .. " " .. def.name
  item.quality = q
  return item
end

-- How much of a mixed item roll (category nil) is gear, by depth (index min(depth, 5)) against
-- the consumables' own weights. These are the weapon and armour weights of v0.9 frozen in place,
-- so adding gear never thins out the tonics.
Items.GEAR_SHARE = { 8, 11, 14, 14, 17 }

local function pick(rng, depth, gear)
  local pool = {}
  for _, id in ipairs(Items.ids) do
    local d = Items.defs[id]
    if d.weight > 0 and d.minDepth <= depth and (d.slot ~= nil) == gear then pool[#pool + 1] = d end
  end
  local d = rng:weighted(pool)
  return Items.create(d.id, gear and Items.rollQuality(rng, depth) or nil)
end

-- category: nil (anything), "equipment" (gear for any slot), "consumable"
function Items.random(rng, depth, category)
  if category == "equipment" then return pick(rng, depth, true) end
  if category == "consumable" then return pick(rng, depth, false) end
  local consumables = 0
  for _, id in ipairs(Items.ids) do
    local d = Items.defs[id]
    if d.weight > 0 and d.minDepth <= depth and not d.slot then consumables = consumables + d.weight end
  end
  local gear = Items.GEAR_SHARE[math.max(1, math.min(depth, #Items.GEAR_SHARE))]
  return pick(rng, depth, rng:float() * (gear + consumables) < gear)
end

return Items
