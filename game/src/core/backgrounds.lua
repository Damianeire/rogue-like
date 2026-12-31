-- Hero backgrounds: who fell through the tavern floor. Chosen when a new descent starts.
-- Pure Lua, no LOVE.
--
-- name, sprite, tagline, good / bad (lines for the picker's cards), intro (Pell's first words),
-- lasting (what it goes on doing all run, for the pack's second page)
-- A background may carry:
--   stats    changes to the hero's base stats (attack, defence, accuracy, evasion, crit, maxHp)
--   weapon   the starting weapon's item id
--   kit      starting pack: list of { id, count }
--   groove   every Nth melee hit in a row finds an opening (a miss breaks the run)
--   opening  what an opening multiplies the hit by (a natural crit on the beat still doubles)
--   oneFoe   only hits on the same foe count (turning to another starts the count again)
--   torch    extra torch turns on every floor
--   sight    extra tiles of sight
-- Each has a strength and a weakness, so none is simply best (see the sim's --background).

local Backgrounds = {}

Backgrounds.ORDER = { "sellsword", "duellist", "lamplighter" }
Backgrounds.DEFAULT = "duellist" -- the one the benchmark bots play

Backgrounds.defs = {
  sellsword = {
    name = "Sellsword", sprite = "sword",
    tagline = "Paid to be here. Not enough.",
    lasting = "+5 Max HP",
    good = { "+5 Max HP", "Starts with a Short Sword" },
    bad = { "No throwing knives" },
    stats = { maxHp = 5 },
    weapon = "short_sword", kit = {},
    intro = "I'm Pell, your bard. You're a sellsword, I'm told. The tavern floor gave way under you all the same.",
  },
  duellist = {
    name = "Duellist", sprite = "dagger",
    tagline = "Fought for honour. Left the rapier upstairs.",
    lasting = "Every 4th hit in a row on one foe is a sure crit",
    good = { "Every 4th hit in a row on the same foe is a sure crit", "Starts with two throwing knives" },
    bad = { "No crit chance to start. Luck is for amateurs.", "A miss or a new foe breaks it" },
    stats = { crit = -8 },
    weapon = "cudgel", kit = { { "throwing_knife", 2 } }, groove = 4, opening = 2, oneFoe = true,
    intro = "I'm Pell, your bard. A duellist, down a hole, with a borrowed cudgel. The ballad writes itself.",
  },
  lamplighter = {
    name = "Lamplighter", sprite = "lantern",
    tagline = "Lit the tavern's lamps. Brought one down.",
    lasting = "Torch +75 turns, sees 2 tiles further, 5 less Max HP",
    good = { "Torch lasts 75 turns longer", "You see 2 tiles further", "Starts with an Oil Flask and a Healing Potion" },
    bad = { "5 less Max HP", "No throwing knives" },
    stats = { maxHp = -5 },
    weapon = "cudgel", kit = { { "oil_flask", 1 }, { "potion", 1 } }, torch = 75, sight = 2,
    intro = "I'm Pell, your bard. A lamplighter, down a hole. At least one of us thought to bring a light.",
  },
}

for id, d in pairs(Backgrounds.defs) do d.id = id end

function Backgrounds.get(id)
  return Backgrounds.defs[id] or Backgrounds.defs[Backgrounds.DEFAULT]
end

return Backgrounds
