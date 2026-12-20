-- Skip ahead (for testing): the clever bot plays the first floors so a test run starts deep down
-- with the gear, level and pack a careful player would have by then. The hero is warded while the
-- bot plays (a killing blow leaves them at full health instead), so the skip always arrives.
-- A skipped run is a test run: it never counts towards lifetime feats or the Hall of Legends.
-- Pure Lua: the title screen drives it a slice at a time so the handheld keeps drawing frames.

local Game = require("src.core.game")
local Bot = require("src.core.bot")

local Skip = {}

Skip.MIN, Skip.MAX = 2, 20
Skip.FLOOR_STEPS = 4000   -- a floor the bot hasn't finished in this many steps is skipped outright

function Skip.new(seed, target, background)
  target = math.max(Skip.MIN, math.min(Skip.MAX, math.floor(target)))
  local g = Game.new(seed, background)
  g.ward = true
  g.testRun = target
  return { game = g, target = target, steps = 0, floorSteps = 0, floor = g.depth, done = false }
end

-- Plays up to `maxSteps` bot turns. Returns true once the hero stands on the target floor.
function Skip.advance(job, maxSteps)
  if job.done then return true end
  local g = job.game
  for _ = 1, maxSteps or 200 do
    if g.depth >= job.target then break end
    Bot.step(g, "clever")
    job.steps = job.steps + 1
    if g.depth ~= job.floor then
      job.floor, job.floorSteps = g.depth, 0
    else
      job.floorSteps = job.floorSteps + 1
      if job.floorSteps >= Skip.FLOOR_STEPS and not g.shrine and not g.shop then g:descend() end
    end
  end
  if g.depth >= job.target then Skip.finish(job) end
  return job.done
end

-- Hands the run over: ward off, health topped up, a clean log. (A shrine on the target floor
-- stays open for the player to choose.)
function Skip.finish(job)
  local g = job.game
  g.ward = nil
  local p = g.player
  p.hp = p.maxHp
  g.popups = {}
  g.log = {}
  g:message(("Skipped ahead to Floor %d (test run: no feats or legends)."):format(g.depth), "info")
  job.done = true
end

-- 0..1 for a progress bar.
function Skip.progress(job)
  if job.done then return 1 end
  return math.min(1, (job.game.depth - 1) / (job.target - 1))
end

return Skip
