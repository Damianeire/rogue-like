-- Feats (achievements): dry, rewarding, and the main source of treasure chests.

local A = {}

-- event: which game event triggers the check; check(game, data) -> bool (nil = always)
-- reward: chest tier given on unlock (or nil)
A.defs = {
  { id = "first_blood", name = "First Blood", event = "kill", reward = "bronze",
    text = "You killed something. Pell sharpens his quill." },
  { id = "body_count", name = "Body Count", event = "kill", reward = "silver",
    text = "Ten kills. The local wildlife has started a support group.",
    check = function(g) return g.stats.kills >= 10 end },
  { id = "local_menace", name = "Local Menace", event = "kill", reward = "gold",
    text = "Twenty-five kills. Goblins draw your face on the walls as a warning.",
    check = function(g) return g.stats.kills >= 25 end },
  { id = "overkill", name = "Overkill", event = "damage", reward = "bronze",
    text = "Ten or more damage in one hit. It was dead at four.",
    check = function(g, d) return d.byPlayer and d.amount >= 10 end },
  { id = "clutch", name = "Clutch", event = "kill", reward = "silver",
    text = "A kill on 3 HP or less. Pell had already found a rhyme for 'grave'.",
    check = function(g) return g.player.hp <= 3 end },
  { id = "window_shopper", name = "Magpie", event = "pickup", reward = "bronze",
    text = "Picked up five items. Shiny things deserve a good home.",
    check = function(g) return g.stats.itemsPicked >= 5 end },
  { id = "hoarder", name = "Hoarder", event = "pickup",
    text = "Carrying fifteen items. Your pack has filed a complaint.",
    check = function(g) return g:inventoryCount() >= 15 end },
  { id = "tonic_tourist", name = "Connoisseur", event = "use_item", reward = "bronze",
    text = "Three healing potions. Notes of cherry, with a desperate finish.",
    check = function(g) return g.stats.tonicsDrunk >= 3 end },
  { id = "unboxer", name = "Finders Keepers", event = "box_open",
    text = "Opened your first chest. Nobody asked whose it was." },
  { id = "speedrunner", name = "In a Hurry", event = "descend", reward = "silver",
    text = "Took the stairs within 60 turns. Did you even look around?",
    check = function(g, d) return d.turnsOnFloor <= 60 end },
  { id = "pacifist", name = "Conscientious Objector", event = "descend", reward = "bronze",
    text = "Left a floor without killing anything. Pell finds this hard to rhyme.",
    check = function(g, d) return d.floorKills == 0 end },
  { id = "floor3", name = "Not Dead Yet", event = "floor_start", reward = "silver",
    text = "Reached Floor 3. The tavern's betting pool said Floor 2.",
    check = function(g) return g.depth >= 3 end },
  { id = "floor5", name = "Survivor Bias", event = "floor_start", reward = "gold",
    text = "Reached Floor 5. Statistically, you shouldn't be here.",
    check = function(g) return g.depth >= 5 end },
  { id = "floor10", name = "Legend in Progress", event = "floor_start", reward = "gold",
    text = "Reached Floor 10. Someone in the village is carving your statue. Badly.",
    check = function(g) return g.depth >= 10 end },
  { id = "brush_with_death", name = "Brush With Death", event = "low_hp", reward = "bronze",
    text = "Dropped to a quarter health. Death waved. You didn't wave back." },
  { id = "overtime", name = "Burnt Out", event = "timer_out",
    text = "Let your torch burn out. Bold. Dark, but bold." },
  { id = "headliner", name = "Close Enough", event = "boss_kill", reward = "bronze",
    text = "Beat a dungeon boss. Not a dragon, but the ballad will say dragon." },
  { id = "no_notes", name = "Bare Knuckles", event = "boss_kill", reward = "silver",
    text = "Beat a boss without a potion on that floor. Pell is almost impressed.",
    check = function(g, d) return d.noTonic end },
  { id = "small_print", name = "Small Print", event = "blessed",
    text = "Took a god's blessing. Pell has read the small print. He isn't saying." },
  { id = "agnostic", name = "Agnostic", event = "shrine_skip",
    text = "Walked past a shrine. Somewhere, a god is pretending not to mind." },
  { id = "devout", name = "Devout", event = "blessed",
    text = "Four blessings, four prices. Your soul is mostly paperwork now.",
    check = function(g) return #g.blessings >= 4 end },
  { id = "glow_up", name = "Glow Up", event = "level_up", reward = "silver",
    text = "Reached level 5. You're glowing. That may be a curse.",
    check = function(g) return g.player.level >= 5 end },
}

A.byId = {}
for _, d in ipairs(A.defs) do A.byId[d.id] = d end

function A.newTracker()
  return { unlocked = {}, order = {} }
end

function A.onEvent(game, name, data)
  for _, def in ipairs(A.defs) do
    if def.event == name and not game.achievements.unlocked[def.id] then
      if not def.check or def.check(game, data or {}) then
        A.unlock(game, def)
      end
    end
  end
end

function A.unlock(game, def)
  local tracker = game.achievements
  tracker.unlocked[def.id] = game.turn
  tracker.order[#tracker.order + 1] = def.id
  game.popups[#game.popups + 1] = { title = def.name, text = def.text, reward = def.reward }
  game:message("FEAT: " .. def.name .. ". " .. def.text, "achievement")
  if def.reward then
    game:giveItem(game.Items.create("chest_" .. def.reward), true)
  end
  game:emit("achievement", { def = def })
end

return A
