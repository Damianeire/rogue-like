-- Omens: every so often Pell notices something ominous and the floor changes for a while.
-- An omen lasts Omens.LENGTH turns, or until the hero takes the stairs. Then the next one is due
-- Omens.EVERY turns (give or take Omens.JITTER) later. The first comes on floor Omens.FROM.
--
-- An omen may carry:
--   sight     change to the hero's view radius
--   acc       accuracy change for everyone (hero and monsters)
--   lootMult  multiplier on the chance a slain monster drops something
--   monDmg    extra damage on every monster blow
--   heroDmg   extra damage on every one of the hero's blows
--   crit      extra crit chance for the hero (percent)
--   xpMult    multiplier on XP from kills
--   spawn     true: monsters crawl out of the dark somewhere out of sight when it begins, each
--             carrying something it will drop when slain
--   short     the HUD line (22 characters at most: it sits beside the pop-ups)
-- Omens never touch tonics, natural healing or the torch (see CLAUDE.md).

local Omens = {}

Omens.EVERY = 150
Omens.JITTER = 20
Omens.LENGTH = 50
Omens.FROM = 2

Omens.defs = {
  {
    id = "gutter", name = "The Guttering", colour = "c",
    text = "Every flame in the deep shrinks to a bead. You can barely see.",
    short = "You see half as far",
    sight = -4,
  },
  {
    id = "magpie", name = "Magpie Moon", colour = "y",
    text = "Something glitters in every shadow. The slain drop loot far more often.",
    short = "More loot from kills", good = true,
    lootMult = 3,
  },
  {
    id = "feast", name = "Feast of Teeth", colour = "N",
    text = "Hungry things crawl up from below, carrying their packed lunches.",
    short = "Hunters with loot",
    spawn = true,
  },
  {
    id = "slick", name = "Weeping Stones", colour = "C",
    text = "The walls sweat and the floor turns to grease. Everyone's footing goes.",
    short = "Everyone misses more",
    acc = -2,
  },
  {
    id = "blood", name = "Blood Moon", colour = "R",
    text = "Blood in the air. Every blow lands harder, yours too. The slain teach more.",
    short = "+1 dmg all, double XP",
    monDmg = 1, heroDmg = 1, xpMult = 2,
  },
  {
    id = "star", name = "Falling Star", colour = "y",
    text = "A star falls somewhere far above. For a while, luck is on your side.",
    short = "+10% Crit", good = true,
    crit = 10,
  },
}

Omens.byId = {}
for _, d in ipairs(Omens.defs) do Omens.byId[d.id] = d end

-- An omen other than `last`, chosen with the game's RNG.
function Omens.pick(rng, last)
  local pool = {}
  for _, d in ipairs(Omens.defs) do
    if d.id ~= last and (d.weight or 1) > 0 then pool[#pool + 1] = d.id end
  end
  if #pool == 0 then return last end
  return pool[rng:int(1, #pool)]
end

return Omens
