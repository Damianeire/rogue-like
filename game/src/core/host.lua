-- VOX, the show's AI host. Reacts to game events with commentary.
-- Uses the game's flavour RNG so changing lines never changes gameplay for a seed.

local Host = {}

Host.NAME = "VOX"

Host.lines = {
  intro = {
    "Good evening, galaxy! I'm VOX, and this is DUNGEON PRIMETIME. Tonight's contestant was abducted while carrying a double bass to a gig. The bass did not survive transport.",
  },
  floor_start = {
    "Floor {depth}, folks! Try not to die during the opening credits.",
    "Floor {depth}. Our contestant has outlived the network's projections. Legal is thrilled.",
    "Welcome to Floor {depth}. Every death tonight is brought to you by our sponsors.",
    "Floor {depth} is live. Somewhere, a betting pool just shifted.",
    "Ah, Floor {depth}. The carpets down here have seen things.",
    "Floor {depth}! Fresh monsters, fresh lighting, same contestant. Barely.",
  },
  kill = {
    "{monster} down! The viewers would like that in slow motion.",
    "And the {monster} is out. Its agent will be furious.",
    "Brutal. Efficient. Mildly unhygienic. Goodbye, {monster}.",
    "That {monster} had a family. Not a nice one, but still.",
    "Ooh, the crowd felt that one. So did the {monster}.",
    "Another {monster} for the highlight reel!",
  },
  crit = {
    "CRITICAL HIT! Somebody clip that!",
    "Oh, that's going on the poster.",
    "The replay booth is weeping with joy.",
    "Critical! The sponsors just loosened their ties.",
  },
  low_hp = {
    "Our contestant is looking a little translucent. Ratings are UP!",
    "Low health! Viewers, now is a great time not to change the channel.",
    "Medical has been notified. Medical has declined.",
    "Drama! Tension! Blood loss! THIS is television.",
  },
  level_up = {
    "Level up! The contestant is now slightly harder to kill. Boo.",
    "Ding! Stronger, tougher, still unpaid.",
    "A new level! The odds have been adjusted. Not in your favour.",
  },
  box_open = {
    "A Fan Box! Lovingly packed by viewers who want you alive. Mostly.",
    "Unboxing time! Merchandising hopes you enjoy it.",
    "Ooh, what's inside? Not a refund.",
  },
  timer_warn = {
    "Fifty turns until the producers get bored. You do NOT want them bored.",
    "Clock's ticking, contestant. The ad break ends soon and the network wants action.",
  },
  timer_out = {
    "That's the break! We're releasing extra talent onto the floor. Enjoy!",
    "Overtime! The producers have sent some friends. Hungry ones.",
  },
  idle = {
    "Our contestant is standing still. Riveting. Viewers are leaving in droves.",
    "Is this a nature documentary now? MOVE.",
    "We are losing the eighteen-to-nine-hundred demographic. Do SOMETHING.",
  },
  descend = {
    "Down the stairs! The audience loves commitment.",
    "And they're off to the next floor. Pack a lunch.",
    "Leaving so soon? The monsters on this floor are devastated.",
  },
  boss_seen = {
    "{intro}",
  },
  boss_kill = {
    "The {monster} is DOWN! Somebody tell the network. Actually, don't.",
    "That's the {monster} written out of the show. Brutal season.",
    "Boss defeated! The hatch is open and the sponsors are weeping with joy.",
  },
  death = {
    "And that's the show! Our contestant has been cancelled. Permanently.",
    "Oh no. Oh no no no. Anyway, back after these messages.",
    "Taken out by a {killer}. The network sends its thoughts and a modest invoice.",
    "That's a wrap! Please hold for the blooper reel.",
  },
}

-- probability that an event gets a comment
Host.chance = {
  intro = 1, floor_start = 1, kill = 0.3, crit = 0.6, low_hp = 1, level_up = 1,
  box_open = 0.7, timer_warn = 1, timer_out = 1, idle = 1, descend = 0.5, death = 1,
  boss_seen = 1, boss_kill = 1,
}

-- these ignore the cooldown between comments
Host.priority = { intro = true, floor_start = true, low_hp = true, level_up = true, timer_out = true, death = true,
  boss_seen = true, boss_kill = true }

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
