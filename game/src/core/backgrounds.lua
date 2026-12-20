-- Hero backgrounds: who fell through the tavern floor. Chosen when a new descent starts.
-- Pure Lua, no LOVE.
--
-- name, sprite, tagline, good / bad (lines for the picker's cards), intro (Pell's first words)
-- A background may carry:
--   stats    changes to the hero's base stats (attack, defence, accuracy, evasion, crit, maxHp)
--   weapon   the starting weapon's item id
--   kit      starting pack: list of { id, count }
--   groove   every Nth melee hit in a row finds an opening: a sure crit (a miss breaks the run)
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
    good = { "+5 Max HP and +1 Defence", "Starts with a Short Sword" },
    bad = { "No throwing knives" },
    stats = { maxHp = 5, defence = 1 },
    weapon = "short_sword", kit = {},
    intro = "I'm Pell, your bard. You're a sellsword, I'm told. The tavern floor gave way under you all the same.",
  },
  duellist = {
    name = "Duellist", sprite = "dagger",
    tagline = "Fought for honour. Left the rapier upstairs.",
    good = { "Every 4th hit in a row finds an opening: a sure crit", "Starts with two throwing knives" },
    bad = { "A miss breaks your rhythm", "Starts with a borrowed cudgel" },
    stats = {},
    weapon = "cudgel", kit = { { "throwing_knife", 2 } }, groove = 4,
    intro = "I'm Pell, your bard. A duellist, down a hole, with a borrowed cudgel. The ballad writes itself.",
  },
  lamplighter = {
    name = "Lamplighter", sprite = "lantern",
    tagline = "Lit the tavern's lamps. Brought one down.",
    good = { "Your torch lasts 100 turns longer", "You see 2 tiles further", "Starts with 2 Oil Flasks as well" },
    bad = { "Only a cudgel to hit things with" },
    stats = {},
    weapon = "cudgel", kit = { { "throwing_knife", 2 }, { "oil_flask", 2 } }, torch = 100, sight = 2,
    intro = "I'm Pell, your bard. A lamplighter, down a hole. At least one of us thought to bring a light.",
  },
}

for id, d in pairs(Backgrounds.defs) do d.id = id end

function Backgrounds.get(id)
  return Backgrounds.defs[id] or Backgrounds.defs[Backgrounds.DEFAULT]
end

return Backgrounds
