-- Achievements: sarcastic, rewarding, and the main source of Fan Boxes.

local A = {}

-- event: which game event triggers the check; check(game, data) -> bool (nil = always)
-- reward: Fan Box tier given on unlock (or nil)
A.defs = {
  { id = "first_blood", name = "First Blood", event = "kill", reward = "bronze",
    text = "You killed something. The audience is cautiously optimistic." },
  { id = "body_count", name = "Body Count", event = "kill", reward = "silver",
    text = "Ten kills. You're officially a problem.",
    check = function(g) return g.stats.kills >= 10 end },
  { id = "local_menace", name = "Local Menace", event = "kill", reward = "gold",
    text = "Twenty-five kills. Monster HR is drafting a memo about you.",
    check = function(g) return g.stats.kills >= 25 end },
  { id = "overkill", name = "Overkill", event = "damage", reward = "bronze",
    text = "Ten or more damage in one hit. It was dead at four.",
    check = function(g, d) return d.byPlayer and d.amount >= 10 end },
  { id = "clutch", name = "Clutch Performance", event = "kill", reward = "silver",
    text = "Got a kill on 3 HP or less. Your cardiologist would like a word.",
    check = function(g) return g.player.hp <= 3 end },
  { id = "window_shopper", name = "Window Shopper", event = "pickup", reward = "bronze",
    text = "Picked up five items. Hoarding is a valid lifestyle.",
    check = function(g) return g.stats.itemsPicked >= 5 end },
  { id = "hoarder", name = "Hoarder", event = "pickup",
    text = "Carrying fifteen items at once. Your trousers have structural concerns.",
    check = function(g) return g:inventoryCount() >= 15 end },
  { id = "tonic_tourist", name = "Tonic Tourist", event = "use_item", reward = "bronze",
    text = "Three Healing Tonics. Your liver has filed a complaint.",
    check = function(g) return g.stats.tonicsDrunk >= 3 end },
  { id = "unboxer", name = "Professional Unboxer", event = "box_open",
    text = "Opened your first Fan Box. Please like and subscribe." },
  { id = "speedrunner", name = "Speedrunner", event = "descend", reward = "silver",
    text = "Took the stairs within 60 turns. Did you even look around?",
    check = function(g, d) return d.turnsOnFloor <= 60 end },
  { id = "pacifist", name = "Conscientious Objector", event = "descend", reward = "bronze",
    text = "Left a floor without killing anything. The audience demands a refund.",
    check = function(g, d) return d.floorKills == 0 end },
  { id = "floor3", name = "Not Dead Yet", event = "floor_start", reward = "silver",
    text = "Reached Floor 3. The over/under was Floor 2.",
    check = function(g) return g.depth >= 3 end },
  { id = "floor5", name = "Survivor Bias", event = "floor_start", reward = "gold",
    text = "Reached Floor 5. Statistically, you shouldn't be here.",
    check = function(g) return g.depth >= 5 end },
  { id = "floor10", name = "Prime Time Player", event = "floor_start", reward = "gold",
    text = "Reached Floor 10. They're making action figures. Unlicensed ones.",
    check = function(g) return g.depth >= 10 end },
  { id = "brush_with_death", name = "Brush With Death", event = "low_hp", reward = "bronze",
    text = "Dropped to a quarter health. Death waved. You didn't wave back." },
  { id = "overtime", name = "Overtime", event = "timer_out",
    text = "Let the floor timer run out. The producers aren't angry, just disappointed." },
  { id = "headliner", name = "Headliner", event = "boss_kill", reward = "bronze",
    text = "Beat a floor boss. Your dressing room now has a window. It's painted on." },
  { id = "no_notes", name = "No Notes", event = "boss_kill", reward = "silver",
    text = "Beat a boss without a tonic on that floor. The director has nothing to add.",
    check = function(g, d) return d.noTonic end },
  { id = "glow_up", name = "Glow Up", event = "level_up", reward = "silver",
    text = "Reached level 5. You're glowing. That might be radiation.",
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
  game:message("ACHIEVEMENT: " .. def.name .. ". " .. def.text, "achievement")
  if def.reward then
    game:giveItem(game.Items.create("box_" .. def.reward), true)
  end
  game:emit("achievement", { def = def })
end

return A
