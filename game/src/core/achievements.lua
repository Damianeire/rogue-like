-- Feats (achievements): dry, rewarding, and the main source of treasure chests.

local A = {}

-- event: which game event triggers the check; check(game, data) -> bool (nil = always)
-- reward: chest tier given on unlock (or nil)
-- hint: what the feat gallery shows while a feat has never been earned
A.defs = {
  { id = "first_blood", name = "First Blood", event = "kill", reward = "bronze",
    text = "You killed something. Pell sharpens his quill.",
    hint = "Something has to die first. Ideally not you." },
  { id = "body_count", name = "Body Count", event = "kill", reward = "silver",
    text = "Ten kills. The local wildlife has started a support group.",
    hint = "Ten of anything, permanently.",
    check = function(g) return g.stats.kills >= 10 end },
  { id = "local_menace", name = "Local Menace", event = "kill", reward = "gold",
    text = "Twenty-five kills. Goblins draw your face on the walls as a warning.",
    hint = "Become the reason goblins lock their doors.",
    check = function(g) return g.stats.kills >= 25 end },
  { id = "overkill", name = "Overkill", event = "damage", reward = "bronze",
    text = "Ten or more damage in one hit. It was dead at four.",
    hint = "Hit something far harder than strictly necessary.",
    check = function(g, d) return d.byPlayer and d.amount >= 10 end },
  { id = "clutch", name = "Clutch", event = "kill", reward = "silver",
    text = "A kill on 3 HP or less. Pell had already found a rhyme for 'grave'.",
    hint = "Win a fight you had no business winning.",
    check = function(g) return g.player.hp <= 3 end },
  { id = "window_shopper", name = "Magpie", event = "pickup", reward = "bronze",
    text = "Picked up five items. Shiny things deserve a good home.",
    hint = "Pick things up. Five will do.",
    check = function(g) return g.stats.itemsPicked >= 5 end },
  { id = "hoarder", name = "Hoarder", event = "pickup",
    text = "Carrying fifteen items. Your pack has filed a complaint.",
    hint = "Carry more than is sensible.",
    check = function(g) return g:inventoryCount() >= 15 end },
  { id = "tonic_tourist", name = "Connoisseur", event = "use_item", reward = "bronze",
    text = "Three healing potions. Notes of cherry, with a desperate finish.",
    hint = "Develop a taste for red potions.",
    check = function(g) return g.stats.tonicsDrunk >= 3 end },
  { id = "unboxer", name = "Finders Keepers", event = "box_open",
    text = "Opened your first chest. Nobody asked whose it was.",
    hint = "Open something with a lid." },
  { id = "speedrunner", name = "In a Hurry", event = "descend", reward = "silver",
    text = "Took the stairs within 60 turns. Did you even look around?",
    hint = "Find the stairs before you find anything else.",
    check = function(g, d) return d.turnsOnFloor <= 60 end },
  { id = "pacifist", name = "Conscientious Objector", event = "descend", reward = "bronze",
    text = "Left a floor without killing anything. Pell finds this hard to rhyme.",
    hint = "Leave a floor exactly as alive as you found it.",
    check = function(g, d) return d.floorKills == 0 end },
  { id = "floor3", name = "Not Dead Yet", event = "floor_start", reward = "silver",
    text = "Reached Floor 3. The tavern's betting pool said Floor 2.",
    hint = "Go down. Then down again.",
    check = function(g) return g.depth >= 3 end },
  { id = "floor5", name = "Survivor Bias", event = "floor_start", reward = "gold",
    text = "Reached Floor 5. Statistically, you shouldn't be here.",
    hint = "Go deeper than the betting pool expected.",
    check = function(g) return g.depth >= 5 end },
  { id = "floor10", name = "Legend in Progress", event = "floor_start", reward = "gold",
    text = "Reached Floor 10. Someone in the village is carving your statue. Badly.",
    hint = "Go very deep indeed.",
    check = function(g) return g.depth >= 10 end },
  { id = "brush_with_death", name = "Brush With Death", event = "low_hp", reward = "bronze",
    text = "Dropped to a quarter health. Death waved. You didn't wave back.",
    hint = "Get dangerously close to the end." },
  { id = "overtime", name = "Burnt Out", event = "timer_out",
    text = "Let your torch burn out. Bold. Dark, but bold.",
    hint = "Let the torch have the last word." },
  { id = "headliner", name = "Close Enough", event = "boss_kill", reward = "bronze",
    text = "Beat a dungeon boss. Not a dragon, but the ballad will say dragon.",
    hint = "Beat whatever guards the third floor." },
  { id = "no_notes", name = "Bare Knuckles", event = "boss_kill", reward = "silver",
    text = "Beat a boss without a potion on that floor. Pell is almost impressed.",
    hint = "Beat a boss without reaching for a potion.",
    check = function(g, d) return d.noTonic end },
  { id = "small_print", name = "Small Print", event = "blessed",
    text = "Took a god's blessing. Pell has read the small print. He isn't saying.",
    hint = "Accept a gift from a god." },
  { id = "agnostic", name = "Agnostic", event = "shrine_skip",
    text = "Walked past a shrine. Somewhere, a god is pretending not to mind.",
    hint = "Decline a gift from a god." },
  { id = "devout", name = "Devout", event = "blessed",
    text = "Four blessings, four prices. Your soul is mostly paperwork now.",
    hint = "Accept a great many gifts from gods.",
    check = function(g) return #g.blessings >= 4 end },
  { id = "name_dropper", name = "Name Dropper", event = "buy",
    text = "Paid for something with your reputation. It was worth more yesterday.",
    hint = "Some sellers take a good name as payment." },
  { id = "glow_up", name = "Glow Up", event = "level_up", reward = "silver",
    text = "Reached level 5. You're glowing. That may be a curse.",
    hint = "Grow a little. Level 5 should do it.",
    check = function(g) return g.player.level >= 5 end },
  { id = "point_taken", name = "Point Taken", event = "throw_kill",
    text = "Killed something with a thrown weapon. Pell calls it a pointed remark. Twice.",
    hint = "Make your point from a distance." },
  -- (no chests for these: the deeds pay for themselves, and the balance is tuned without them)
  { id = "withdrawal", name = "Withdrawal", event = "vault_open",
    text = "Opened a vault. Pell says 'withdrawal'. The owner may prefer another word.",
    hint = "Someone on the floor is wearing a key." },
  { id = "call_to_arms", name = "Call to Arms", event = "armoury_cleared",
    text = "Cleared an armoury, guards and all. The racks may never feel safe again.",
    hint = "Ignore the crossed swords on the door." },
  { id = "blood_money", name = "Blood Money", event = "altar_drink",
    text = "Fed the Thirsty Stone three times. It asks after you now.",
    hint = "Stand somebody stony three drinks.",
    check = function(g) return (g.stats.altarDrinks or 0) >= 3 end },
  { id = "paid_in_full", name = "Paid in Full", event = "victory",
    text = "Settled up with the Landlord. The pint was flat, as it turns out.",
    hint = "Settle an old tab, a long way down." },
  { id = "bar_bill", name = "Bar Bill", event = "smash",
    text = "Had the Landlord charge through his own furniture. It's been added to your tab.",
    hint = "Keep a table between you and the management." },
  { id = "clearing_the_air", name = "Clearing the Air", event = "drift_burns",
    text = "Set fire to a cloud. The air is much fresher now. There's less of it.",
    hint = "In the caverns, some of the weather is flammable." },
  { id = "encore", name = "Encore", event = "floor_start",
    text = "Reached Floor 16. The ballad ended a floor ago. Pell is making this up.",
    hint = "Keep going after the ending.",
    check = function(g) return g.depth >= 16 end },
  { id = "shortcut", name = "Shortcut", event = "trap",
    text = "Fell through a trapdoor. Pell took the stairs, and a moment to laugh.",
    hint = "Let the floor decide where you're going.",
    check = function(_, d) return d.id == "trapdoor" and not d.jumped end },
  { id = "mine_actually", name = "Mine, Actually", event = "recovered",
    text = "Took your things back from a thief. Pell had already mourned them in verse.",
    hint = "Be robbed. Then object." },
  { id = "census", name = "Recount", event = "kill",
    text = "A hundred kills in one run. Somebody down here has to redo the census.",
    hint = "Thin the crowd, then keep thinning it.",
    check = function(g) return g.stats.kills >= 100 end },
  { id = "troubled_waters", name = "Troubled Waters", event = "surface",
    text = "Hit the ripples before the ripples hit you. Pell says you must have been a joy at the seaside.",
    hint = "Strike first, where the water moves.",
    check = function(_, d) return d.struck end },
  { id = "conductor", name = "Conductor", event = "shock_kill",
    text = "Let one monster's lightning kill another. The orchestra is excellent. The orchestra is dead.",
    hint = "Stand clear, and let someone else do the shocking." },
  { id = "not_on_display", name = "Please Do Not Touch", event = "kill",
    text = "Took from a vault, then took apart the suit of armour that objected.",
    hint = "Some of the furniture has opinions.",
    check = function(_, d) return d.monster.def.warden == true end },
  { id = "horse_to_water", name = "A Horse to Water", event = "boss_kill",
    text = "Beat the Kelpie. You can lead a horse to water. This one led you.",
    hint = "Something on floor 18 would like you to climb on.",
    check = function(_, d) return d.monster.def.id == "kelpie" end },
  { id = "fare_dodger", name = "Fare Dodger", event = "boss_kill",
    text = "Beat the Ferryman. He wanted a coin for your eyes. You kept both, and the coin.",
    hint = "On floor 21, somebody would like to take you across.",
    check = function(_, d) return d.monster.def.id == "ferryman" end },
  { id = "no_kissing", name = "No Kissing", event = "boss_kill",
    text = "Beat the Toad King. No prince came out. Nobody checked very hard.",
    hint = "On floor 24, royalty of a damp sort.",
    check = function(_, d) return d.monster.def.id == "toad_king" end },
  { id = "laundry_day", name = "Laundry Day", event = "boss_kill",
    text = "Beat the Washerwoman. You got your shirt back. It has shrunk.",
    hint = "On floor 27, somebody is doing your washing.",
    check = function(_, d) return d.monster.def.id == "washerwoman" end },
  { id = "well_dressed", name = "Well Dressed", event = "equip",
    text = "Something worn in all six slots. None of it matches. Pell is being kind.",
    hint = "Leave no part of yourself undressed.",
    check = function(g)
      for _, slot in ipairs(g.SLOTS) do if not g.player[slot] then return false end end
      return true
    end },
}

A.byId = {}
for _, d in ipairs(A.defs) do A.byId[d.id] = d end

function A.newTracker()
  return { unlocked = {}, order = {}, banked = {} }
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

---------------------------------------------------------------------------
-- lifetime feats (the feat gallery): which feats have ever been earned, in how many runs.
-- The record itself lives in a file kept by src/ui/featfile.lua; this half is pure Lua.
---------------------------------------------------------------------------

-- Feats earned in this run that haven't been added to the lifetime record yet, in order.
-- Runs saved before the gallery existed have no `banked`, so everything they earned counts.
function A.unbanked(game)
  local tr = game.achievements
  tr.banked = tr.banked or {}
  local out = {}
  for _, id in ipairs(tr.order) do
    if not tr.banked[id] then out[#out + 1] = id end
  end
  return out
end

-- Adds this run's new feats to `life` (id -> number of runs that earned it) and marks them
-- banked, so a feat counts once per run however often the run is saved and loaded.
-- Returns how many were added.
function A.bank(game, life)
  local ids = A.unbanked(game)
  for _, id in ipairs(ids) do
    life[id] = (life[id] or 0) + 1
    game.achievements.banked[id] = true
  end
  return #ids
end

-- The lifetime record as text: one "id count" per line, sorted, so the file diffs cleanly.
function A.encodeLifetime(life)
  local ids = {}
  for id in pairs(life) do ids[#ids + 1] = id end
  table.sort(ids)
  local lines = {}
  for i, id in ipairs(ids) do lines[i] = id .. " " .. math.floor(life[id]) end
  return table.concat(lines, "\n") .. "\n"
end

-- Reads it back; lines it can't make sense of are skipped (a damaged file loses only them).
-- Feats it doesn't know are kept, so an older build never erases a newer build's feats.
function A.decodeLifetime(text)
  local life = {}
  for line in tostring(text or ""):gmatch("[^\r\n]+") do
    local id, n = line:match("^%s*([%w_]+)%s+(%d+)%s*$")
    if id and tonumber(n) > 0 then life[id] = tonumber(n) end
  end
  return life
end

-- How many of the defined feats `life` has (unknown ids don't count).
function A.lifetimeCount(life)
  local n = 0
  for _, d in ipairs(A.defs) do if life[d.id] then n = n + 1 end end
  return n
end

return A
