-- Twists: every daily delve bends one rule, all the way down (src/core/daily.lua picks which, by the day).
-- Ordinary descents never have one.
--
-- A twist may carry:
--   text       what it does, in the player's words (the daily screen, the pause menu)
--   count      multiplier on every floor's monsters
--   monsterHp  fraction more health for every monster
--   awake      true: monsters start awake
--   traps      multiplier on every floor's hidden traps
--   items      extra finds on every floor
--   vault, armoury, merchant   the chance of one on a floor, instead of the usual
--   shrines    true: a shrine on every floor (until the gods run out of blessings)
--   omenEvery  multiplier on the wait between omens
--   and these, as for an omen (src/core/omens.lua): monDmg, heroDmg, xpMult, lootMult
-- Twists never touch potions, natural healing or the torch (see CLAUDE.md).
-- Measured with `luajit tests/sim.lua 200 --daily --twist id --bot clever` (see BACKLOG.md).

local Twists = {}

Twists.ORDER = { "market", "flagstones", "rent", "insomnia", "bruisers", "tempers", "stars", "gods", "muster" }

Twists.defs = {
  market = {
    name = "Market Day",
    text = "A quarter more monsters on every floor, and two more finds.",
    count = 1.25, items = 2,
  },
  flagstones = {
    name = "Loose Flagstones",
    text = "Three times the hidden traps. The one who laid the floor has left town.",
    traps = 3,
  },
  rent = {
    name = "Rent Day",
    text = "A locked vault on nearly every floor. Somebody down here is doing well.",
    vault = 1,
  },
  insomnia = {
    name = "Nobody Slept",
    text = "Every monster starts awake, and worth a quarter more experience.",
    awake = true, xpMult = 1.25,
  },
  bruisers = {
    name = "Big Lads Only",
    -- (v0.44, with the new hpGrowth: at 0.5, 60 days in 100; at 0.2, 85)
    text = "A third fewer monsters. The rest have a third more health.",
    count = 0.67, monsterHp = 0.33, xpMult = 1.4,
  },
  tempers = {
    name = "Short Tempers",
    -- (at 2 and 2 the clever bot reached floor 10 on 45 days in 100, against 77 with no twist)
    text = "Your blows land for 3 more. Theirs land for 1 more.",
    monDmg = 1, heroDmg = 3,
  },
  stars = {
    name = "Bad Stars",
    text = "Omens come twice as often. Pell has brought a bigger notebook.",
    omenEvery = 0.35,
  },
  gods = {
    name = "Feast of All Gods",
    text = "A shrine on every floor. The monsters have been praying too: 15% more health.",
    shrines = true, monsterHp = 0.15,      -- (v0.50, with eleven gods: 94% reached floor 10 without it)
  },
  muster = {
    name = "Muster",
    text = "An armoury on nearly every floor, wherever there's a room to suit.",
    armoury = 1, vault = 0,
  },
}
for id, d in pairs(Twists.defs) do d.id = id end

function Twists.get(id) return id and Twists.defs[id] or nil end

-- What the twist `id` does to `key`, or `default` (nil if left out).
function Twists.mod(id, key, default)
  local d = id and Twists.defs[id]
  local v = d and d[key]
  if v == nil then return default end
  return v
end

return Twists
