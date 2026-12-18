-- Pell, the bard who follows you down. Reacts to game events with commentary.
-- Uses the game's flavour RNG so changing lines never changes gameplay for a seed.

local Host = {}

Host.NAME = "Pell"

Host.lines = {
  intro = {
    "I'm Pell, your bard. You go down, I write it up. You were a travelling bass player until the tavern floor gave way.",
  },
  floor_start = {
    "Floor {depth}. The air smells of mildew and poor decisions.",
    "Floor {depth}. You've outlived the tavern's predictions. They're furious.",
    "Floor {depth}. I've started the verse. Please don't make it the last one.",
    "Floor {depth}. Somewhere down here, something just smelled you.",
    "Ah, Floor {depth}. The stonework is lovely. Shame about the residents.",
    "Floor {depth}. Fresh monsters, same hero. Barely.",
  },
  kill = {
    "Down goes the {monster}. That's a couplet at least.",
    "And the {monster} is no more. Its mother will be furious.",
    "Brutal. Efficient. Mildly unhygienic. Farewell, {monster}.",
    "That {monster} had a family. Not a nice one, but still.",
    "Ooh. Even I felt that one. So did the {monster}.",
    "Another {monster} for the ballad.",
  },
  crit = {
    "A mighty blow! I'm writing that one down twice.",
    "Oh, that's going on the tapestry.",
    "Critical! The ballad just gained a chorus.",
    "Now THAT rhymes with victory. Nearly.",
  },
  low_hp = {
    "You're looking a bit translucent. Very dramatic. Keep it up.",
    "Low on health! I've pencilled in a tragic ending, just in case.",
    "The healers have been notified. The healers are in another kingdom.",
    "Tension! Peril! Blood loss! THIS is what sells ballads.",
  },
  level_up = {
    "Level up! Slightly harder to kill. I'll need longer words.",
    "Ding. Stronger, tougher, still unpaid.",
    "A new level! The odds have been adjusted. Not in your favour.",
  },
  box_open = {
    "A chest! Probably not a trap. Probably.",
    "Treasure! I'll describe it as 'a hoard'. Artistic licence.",
    "Ooh, what's inside? Not a refund.",
  },
  timer_warn = {
    "Your torch is burning low. Fifty turns, then the dark gets ideas.",
    "Torch is guttering. Things down here like the dark. They like you less.",
  },
  timer_out = {
    "Torch's out. Hear that skittering? That's company.",
    "Darkness! More monsters, fewer witnesses. Mostly just me.",
  },
  idle = {
    "Standing still. Riveting. My audience is leaving.",
    "Is this a ballad or a still life? MOVE.",
    "I can't rhyme 'waiting'. Please stop waiting.",
  },
  descend = {
    "Down the stairs! Commitment. I like it.",
    "And down we go. Pack a lunch.",
    "Leaving so soon? The monsters here are devastated.",
  },
  death = {
    "And so our hero fell. I'll make it sound braver than it was.",
    "Oh no. Oh no no no. Right, I'll need a sadder tune.",
    "Felled by a {killer}. I'll say it was a dragon.",
    "That's the end of the tale. Tip your bard on the way out.",
  },
  boss_seen = {
    "{intro}",
  },
  shrine = {
    "A shrine. Choose carefully. Gods keep receipts.",
    "Free gifts from strangers in a cave. What could possibly go wrong?",
    "A shrine! I'll wait here. Gods and bards don't mix.",
  },
  blessed = {
    "Blessed! The small print is your problem.",
    "Divine favour. I'll put it in verse three, near the miracles.",
    "A blessing. Somewhere a god is writing your name in a ledger.",
  },
  shrine_skip = {
    "Walking past free power. Bold. Unwise, but bold.",
    "Fine, keep your soul. I'm sure you'll find a use for it.",
  },
  omen = {
    "An omen. In my professional opinion, that's bad.",
    "Did you feel that? Verse twelve just got a minor key.",
    "Omens. The dungeon's way of saying 'try the stairs'.",
    "I've seen this before. Not in a good song.",
  },
  omen_end = {
    "And it's gone. I'll tell the crowd you saw it off.",
    "Omen over. I've written it as a narrow escape.",
  },
  resume = {
    "Ah, you're back. I'd only got to verse nine.",
    "Where were we? Underground, in mortal danger. Lovely.",
    "Welcome back. The monsters kept your seat warm.",
    "Back already? I'd started a ballad about your retirement.",
  },
  merchant_seen = {
    "Mother Gannet, the pedlar. She takes payment in renown. Yours, ideally.",
    "Is that Mother Gannet? She sells to anyone who's anyone. Briefly, that's you.",
    "A pedlar, this deep? Mother Gannet goes where the desperate are. So, here.",
  },
  buy = {
    "Spent on credit of your name. I'll write you back up in the next verse.",
    "A fine purchase. Your fame is now slightly smaller and much better armed.",
    "She'll tell everyone she robbed you. She'll be right.",
  },
  shop_poor = {
    "Turns out your name isn't worth that much yet. Go and do something heroic.",
  },
  boss_kill = {
    "The {monster} falls! That's the third verse sorted.",
    "The {monster} is done for. I'm rhyming it with 'glorious'. Somehow.",
    "A boss, slain! The stairs are open and my quill is on fire.",
  },
}

-- probability that an event gets a comment
Host.chance = {
  intro = 1, floor_start = 1, kill = 0.3, crit = 0.6, low_hp = 1, level_up = 1,
  box_open = 0.7, timer_warn = 1, timer_out = 1, idle = 1, descend = 0.5, death = 1,
  boss_seen = 1, boss_kill = 1, resume = 1, shrine = 1, blessed = 1, shrine_skip = 1,
  omen = 1, omen_end = 0.6, merchant_seen = 1, buy = 0.6, shop_poor = 1,
}

-- these ignore the cooldown between comments
Host.priority = { intro = true, floor_start = true, low_hp = true, level_up = true, timer_out = true, death = true,
  boss_seen = true, boss_kill = true, resume = true, shrine = true, blessed = true, shrine_skip = true,
  omen = true, merchant_seen = true }

Host.COOLDOWN = 5

local function fill(text, game, data)
  return (text:gsub("{(%w+)}", function(key)
    if key == "depth" then return tostring(game.depth) end
    if key == "monster" and data.monster then return data.monster.name end
    if key == "killer" and data.killer then return data.killer.name end
    if key == "viewers" then return tostring(game.viewers) end
    if key == "intro" and data.monster and data.monster.def.intro then return data.monster.def.intro end
    return "{" .. key .. "}"
  end))
end

function Host.onEvent(game, name, data)
  local lines = Host.lines[name]
  if not lines then return end
  if name == "floor_start" and game.depth == 1 then lines = Host.lines.intro end
  if not Host.priority[name] and game.turn < (game.hostQuietUntil or 0) then return end
  if not game.flavor:chance(Host.chance[name] or 1) then return end
  local line = fill(game.flavor:pick(lines), game, data or {})
  game:message(Host.NAME .. ": " .. line, "host")
  game.hostQuietUntil = game.turn + Host.COOLDOWN
end

return Host
