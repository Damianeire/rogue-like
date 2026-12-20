-- Status effects: poisoned, on fire, stunned. Pure Lua, no LOVE.
--
-- Anyone (the hero or a monster) can carry them in `e.status`, a table of id -> { turns, dmg, from }
-- that only exists once something has been inflicted. The bookkeeping lives here; the turn order
-- (who ticks when, who dies of it, the messages) is in game.lua:
--
--   poison   1 damage a turn (no armour helps). More stings add turns, up to POISON_CAP.
--            A Healing Potion cures it.
--   burning  2 damage a turn for a few turns. Catching fire again only tops the turns back up.
--   stun     the next turn is lost. Nobody can be stunned again on the turn straight after one.

local Status = {}

Status.ORDER = { "poison", "burning", "stun" }   -- the HUD and examine list them in this order
Status.POISON_CAP = 8

Status.defs = {
  poison = { name = "Poisoned", short = "POISONED", colour = "l", icon = "st_poison", ticks = true },
  burning = { name = "On fire", short = "ON FIRE", colour = "R", icon = "st_fire", ticks = true },
  stun = { name = "Stunned", short = "STUNNED", colour = "y", icon = "st_stun" },
}

function Status.get(e, id)
  local s = e.status
  return s and s[id]
end

function Status.has(e, id)
  local s = e.status
  return s ~= nil and s[id] ~= nil
end

-- Turns left of one status (0 if it's not on them).
function Status.turns(e, id)
  local s = Status.get(e, id)
  return s and s.turns or 0
end

-- Puts a status on e. Returns true if it took (a stun on someone already stunned doesn't).
--   poison: turns add up to POISON_CAP; the strongest dose sets the damage
--   burning: turns are topped up to `turns` (never stacked); the hottest flame sets the damage
--   stun: only if not already stunned
function Status.apply(e, id, turns, dmg, from)
  if not Status.defs[id] or (turns or 0) <= 0 then return false end
  e.status = e.status or {}
  local s = e.status[id]
  if id == "stun" then
    if s then return false end
    e.status.stun = { turns = turns, from = from }
    return true
  end
  if not s then
    s = { turns = 0, dmg = 0 }
    e.status[id] = s
  end
  if id == "poison" then
    s.turns = math.min(Status.POISON_CAP, s.turns + turns)
  else
    s.turns = math.max(s.turns, turns)
  end
  s.dmg = math.max(s.dmg, dmg or 1)
  s.from = from or s.from
  return true
end

function Status.clear(e, id)
  local s = e.status
  if s then s[id] = nil end
end

-- Counts one turn off a status; clears it at zero. Returns true if it just ran out.
function Status.countDown(e, id)
  local s = Status.get(e, id)
  if not s then return false end
  s.turns = s.turns - 1
  if s.turns <= 0 then
    e.status[id] = nil
    return true
  end
  return false
end

-- Damage the ticking statuses will still deal if left to run their course.
function Status.pending(e)
  local s, n = e.status, 0
  if not s then return 0 end
  for id, v in pairs(s) do
    if Status.defs[id] and Status.defs[id].ticks then n = n + (v.turns or 0) * (v.dmg or 0) end
  end
  return n
end

-- The statuses on e in display order, as a list of { id, turns, def } (reuses out).
function Status.list(e, out)
  out = out or {}
  local n = 0
  local s = e.status
  if s then
    for _, id in ipairs(Status.ORDER) do
      local v = s[id]
      if v then
        n = n + 1
        local row = out[n] or {}
        row.id, row.turns, row.def = id, v.turns, Status.defs[id]
        out[n] = row
      end
    end
  end
  for i = #out, n + 1, -1 do out[i] = nil end
  return out
end

return Status
