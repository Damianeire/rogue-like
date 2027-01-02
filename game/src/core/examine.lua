-- Examine mode helpers: what the player can look at, and how dangerous a monster is.
-- Pure Lua, uses only what the player can see (visible tiles, the monster's known stats).

local Status = require("src.core.status")
local Bot = require("src.core.bot")

local Examine = {}

-- Threat levels, mildest first. `ratio` is the share of your current HP a one-on-one fight is
-- expected to cost. Kept deliberately jumpy: monsters rarely come alone, so "Harmless" is
-- reserved for things that genuinely can't hurt you.
Examine.LEVELS = {
  { label = "Harmless", ratio = 0.06, colour = "G" },
  { label = "Easy", ratio = 0.2, colour = "l" },
  { label = "Fair fight", ratio = 0.4, colour = "y" },
  { label = "Dangerous", ratio = 0.75, colour = "R" },
  { label = "Deadly", ratio = math.huge, colour = "r" },
}

local function hitChance(game, a, d)
  return game:hitChance(a, d)
end

-- Expected damage of one attack from a on d (crits double 5-8% of hits; armour soaks 0..armor).
local function perAttack(game, a, d, lo, hi)
  local crit = game:stat("crit", a) / 100
  local avg = (lo + hi) / 2 * (1 + crit) - game:armorOf(d) / 2
  return hitChance(game, a, d) * math.max(1, avg)
end

-- Returns level (1-5), the LEVELS entry, and the expected HP cost of fighting it to the death.
function Examine.threat(game, m)
  local p = game.player
  local plo, phi = game:damageRange(p)
  local mine = perAttack(game, p, m, plo, phi)
  local turns = math.ceil(m.hp / mine)
  -- its best attack (a ranged monster's arrows can outdo its bite)
  local extra = (m.bonusDmg or 0) + game:omenMod("monDmg")
  local lo, hi = m.dmg[1] + extra, m.dmg[2] + extra
  if m.rangedDmg then
    lo, hi = math.max(lo, m.rangedDmg[1] + extra), math.max(hi, m.rangedDmg[2] + extra)
  end
  local theirs = perAttack(game, m, p, lo, hi) * (m.speed or 100) / 100
  -- it swings back on all but the turn it dies
  local cost = theirs * math.max(0, turns - 1) + (m.speed and m.speed > 100 and theirs * 0.5 or 0)
  -- shooters get a volley or two in while you close the gap
  if m.rangedDmg then cost = cost + perAttack(game, m, p, m.rangedDmg[1], m.rangedDmg[2]) * 1.5 end
  local ratio = cost / math.max(1, p.hp)
  for i, lvl in ipairs(Examine.LEVELS) do
    if ratio < lvl.ratio then return i, lvl, cost end
  end
  return #Examine.LEVELS, Examine.LEVELS[#Examine.LEVELS], cost
end

-- Everything in view worth looking at: monsters first (nearest first), then the merchant,
-- a vault's door, traps, then items (nearest first). Each entry is
-- { kind = "monster"|"merchant"|"vault"|"armoury"|"altar"|"furniture"|"menhir"|"drift"|"trap"|"item", ref = the table, x = , y = }.
function Examine.targets(game)
  local p, map = game.player, game.map
  local mons, items = {}, {}
  for _, m in ipairs(game.monsters) do
    if map:isVisible(m.x, m.y) then mons[#mons + 1] = { kind = "monster", ref = m, x = m.x, y = m.y } end
  end
  for _, it in ipairs(game.items) do
    if map:isVisible(it.x, it.y) then items[#items + 1] = { kind = "item", ref = it, x = it.x, y = it.y } end
  end
  local function byDistance(a, b)
    local da = math.abs(a.x - p.x) + math.abs(a.y - p.y)
    local db = math.abs(b.x - p.x) + math.abs(b.y - p.y)
    if da ~= db then return da < db end
    if a.y ~= b.y then return a.y < b.y end
    return a.x < b.x
  end
  table.sort(mons, byDistance)
  table.sort(items, byDistance)
  local mc = game.merchant
  if mc and map:isVisible(mc.x, mc.y) then mons[#mons + 1] = { kind = "merchant", ref = mc, x = mc.x, y = mc.y } end
  local v = game.vault
  if v and v.locked and map:isVisible(v.x, v.y) then mons[#mons + 1] = { kind = "vault", ref = v, x = v.x, y = v.y } end
  local a = game.armoury
  if a and not a.entered then
    for i in pairs(a.doors) do
      if map.visible[i] then
        local x, y = map:xy(i)
        mons[#mons + 1] = { kind = "armoury", ref = a, x = x, y = y }
        break
      end
    end
  end
  local al = game.altar
  if al and map:isVisible(al.x, al.y) then mons[#mons + 1] = { kind = "altar", ref = al, x = al.x, y = al.y } end
  -- the nearest of the Landlord's tables (one is enough: they're all alike)
  local near
  for _, f in ipairs(game.furniture or {}) do
    if not f.broken and map:isVisible(f.x, f.y) and (not near or byDistance(f, near)) then near = f end
  end
  if near then mons[#mons + 1] = { kind = "furniture", ref = near, x = near.x, y = near.y } end
  near = nil
  for _, s in ipairs(game.menhirs or {}) do
    if not s.broken and map:isVisible(s.x, s.y) and (not near or byDistance(s, near)) then near = s end
  end
  if near then mons[#mons + 1] = { kind = "menhir", ref = near, x = near.x, y = near.y } end
  for _, d in ipairs(game.drifts or {}) do
    if map:isVisible(d.x, d.y) then mons[#mons + 1] = { kind = "drift", ref = d, x = d.x, y = d.y } end
  end
  -- traps you've found, nearest first, before the items
  local traps = {}
  for _, t in ipairs(game.traps or {}) do
    if t.found and map:isVisible(t.x, t.y) then traps[#traps + 1] = { kind = "trap", ref = t, x = t.x, y = t.y } end
  end
  table.sort(traps, byDistance)
  for _, t in ipairs(traps) do mons[#mons + 1] = t end
  for _, it in ipairs(items) do mons[#mons + 1] = it end
  return mons
end

-- A piece of gear against what is worn in its place, or nil for anything that isn't gear:
-- { verdict = "empty"|"better"|"worse"|"same"|"even", worn = the item there now or nil,
--   deltas = { { stat = "damage"|a Game.STATS name, by = number, lo, hi (damage only) }, ... } }
-- "even" is a trade: some stats up, some down, and nothing in it overall.
local sheetNow, sheetNew = {}, {}
function Examine.compare(game, item)
  local new = game:previewEquip(item, sheetNew)
  if not new then return nil end
  local now = game:statSheet(sheetNow)
  local worn = game.player[item.def.slot]
  local out = { worn = worn, deltas = {} }
  local dmg = (new.dmgLo + new.dmgHi) - (now.dmgLo + now.dmgHi)
  if new.dmgLo ~= now.dmgLo or new.dmgHi ~= now.dmgHi then
    out.deltas[1] = { stat = "damage", by = dmg, lo = new.dmgLo, hi = new.dmgHi }
  end
  for _, name in ipairs(game.STATS) do
    -- (attack already shows in the damage)
    if name ~= "attack" and new[name] ~= now[name] then
      out.deltas[#out.deltas + 1] = { stat = name, by = new[name] - now[name] }
    end
  end
  local gain = Bot.sheetValue(new) - Bot.sheetValue(now)
  if not worn then out.verdict = "empty"
  elseif #out.deltas == 0 and (worn.def.stuns or false) == (item.def.stuns or false) then out.verdict = "same"
  elseif gain > 0.01 then out.verdict = "better"
  elseif gain < -0.01 then out.verdict = "worse"
  else out.verdict = "even" end
  return out
end

local AFFLICTS = {
  poison = "Its sting poisons: a potion cures it",
  burning = "Its touch sets you alight",
  stun = "Heavy blows can stun you",
}

-- A few short facts about a monster's habits, for the examine panel.
function Examine.traits(m)
  local d, out = m.def, {}
  if m.vaultKey then out[#out + 1] = "Has the vault key: tougher than its kind" end
  if m.dicing then
    out[#out + 1] = "Playing dice: hasn't noticed you"
    out[#out + 1] = "Your first blow can't miss, and hurts"
  end
  if m.captain then out[#out + 1] = "The captain: tougher, and well equipped" end
  if m.dazed then out[#out + 1] = ("Dazed: loses %d turn%s"):format(m.dazed, m.dazed == 1 and "" or "s") end
  if m.statue then
    out[#out + 1] = "An empty suit of armour. Probably"
    out[#out + 1] = "Take anything here and it wakes"
    out[#out + 1] = "Slow: grab it and go, if you like"
    return out
  end
  if m.boss then
    local moves = { summon = "Calls for reinforcements", charge = "Charges in a straight line",
      shout = "Her wail stuns" }
    for _, h in ipairs(d.habits or {}) do
      if not m.sunk and not m.charge then out[#out + 1] = h end
    end
    out[#out + 1] = d.phases and "Changes tactics as " .. ((d.final or d.pole or d.leap) and "he's" or d.keen and "she's" or "it's") .. " hurt" or moves[d.move] or "A boss"
    if d.final then out[#out + 1] = "Charges: keep a table between you" end
    out[#out + 1] = "Bars the stairs while it lives"
  end
  if d.ranged then out[#out + 1] = ("Shoots from up to %d tiles"):format(d.ranged.range) end
  if d.hooks then out[#out + 1] = ("Hooks you in from %d tiles, in a line"):format(d.hooks.range) end
  if m.sunk then
    out[#out + 1] = "Strike the ripples: it can't dodge"
    out[#out + 1] = "Go beside it and it hits you first"
    out[#out + 1] = "Nothing thrown will reach it"
    return out
  end
  if d.lurks and not m.dived and not m.boss then out[#out + 1] = "Badly hurt, it dives and comes back" end
  if m.dazed then out[#out + 1] = "Dazed: free hits while it lasts" end
  if m.leap then
    out[#out + 1] = ("LEAPING in %d: get two tiles away"):format(m.charge)
  elseif m.swing then
    out[#out + 1] = (m.swing == "wide" and "SWINGING WIDE in %d: get in close" or "SWINGING SHORT in %d: step back"):format(m.charge)
  elseif m.charge and d.keen then
    out[#out + 1] = ("KEENING in %d: get behind something"):format(m.charge)
  elseif m.charge then
    out[#out + 1] = ("CHARGING: %d turn%s left. Get clear"):format(m.charge, m.charge == 1 and "" or "s")
  elseif d.shocks then
    out[#out + 1] = ("Charges, then shocks all within %d steps"):format(d.shocks.range)
    out[#out + 1] = "Its lightning hits other monsters too"
  end
  if (m.speed or 100) > 100 then out[#out + 1] = "Fast: acts more often than you"
  elseif (m.speed or 100) < 100 then out[#out + 1] = "Slow: you can outpace it" end
  if d.erratic and d.erratic >= 0.3 then out[#out + 1] = "Flits about at random" end
  if d.id == "kobold_skulker" then out[#out + 1] = "Takes the long way round to flank you" end
  if d.splits then out[#out + 1] = "Splits in two when struck" end
  if d.splits then out[#out + 1] = "Fire stops it splitting" end
  if d.bursts then out[#out + 1] = "Bursts when slain: poisons all nearby" end
  if m.heap then
    out[#out + 1] = "One blow scatters it for good"
    out[#out + 1] = ("Gets up again in %d turn%s"):format(m.heap, m.heap == 1 and "" or "s")
    return out
  end
  if d.rises and not m.risen then
    out[#out + 1] = "Gets up again once after it falls"
    out[#out + 1] = "Fire or a crit keeps it down"
  elseif d.rises then
    out[#out + 1] = "Already rose once: stays down now"
  end
  if m.loot then out[#out + 1] = "Has your " .. m.loot.name
  elseif d.thief then out[#out + 1] = "Steals from your pack, then runs" end
  if (m.armor or 0) >= 2 then out[#out + 1] = "Thick hide: shrugs off a little damage" end
  local af = d.afflicts
  if af then out[#out + 1] = AFFLICTS[af.id] end
  -- what's on it right now
  for _, s in ipairs(Status.list(m)) do
    out[#out + 1] = s.id == "stun" and "Stunned: loses its next turn" or ("%s (%d)"):format(s.def.name, s.turns)
  end
  if m.guard then out[#out + 1] = "Guards the armoury" end
  if not m.dicing then out[#out + 1] = m.awake and "Awake" or "Asleep" end
  return out
end

return Examine
