-- Skip ahead (src/core/skip.lua): the bot plays the first floors of a test run.

local Skip = require("src.core.skip")
local Save = require("src.core.save")
local Game = require("src.core.game")

local t = {}

local function eq(a, b, msg)
  if a ~= b then error((msg or "values differ") .. ": " .. tostring(a) .. " ~= " .. tostring(b), 2) end
end

local function run(seed, target)
  local job = Skip.new(seed, target)
  local slices = 0
  while not Skip.advance(job, 250) do
    slices = slices + 1
    assert(slices < 2000, "skip never finished")
    assert(not job.game.dead, "hero died during the skip")
  end
  return job
end

function t.arrives_on_the_target_floor_alive_and_geared()
  local job = run(3, 6)
  local g = job.game
  eq(g.depth, 6, "depth")
  assert(not g.dead, "dead")
  eq(g.player.hp, g.player.maxHp, "full health on arrival")
  assert(g.player.level > 1, "the bot should have levelled up on the way")
  assert(g.ward == nil, "ward still on after the skip")
  eq(g.testRun, 6, "marked as a test run")
  eq(Skip.progress(job), 1)
end

function t.ward_keeps_the_hero_alive_while_the_bot_plays()
  local job = Skip.new(1, 5)
  local g = job.game
  g.player.hp = 1
  g:die({ name = "test" })
  assert(not g.dead, "ward should stop death")
  eq(g.player.hp, g.player.maxHp)
  g.ward = nil
  g:die({ name = "test" })
  assert(g.dead, "without the ward the hero dies")
end

function t.target_is_clamped()
  eq(Skip.new(1, 1).target, Skip.MIN)
  eq(Skip.new(1, 99).target, Skip.MAX)
end

function t.same_seed_same_result()
  local a, b = run(7, 4).game, run(7, 4).game
  eq(a.turn, b.turn, "turns")
  eq(a.player.level, b.player.level, "level")
end

function t.test_run_mark_survives_a_save()
  local g = run(2, 3).game
  local back = assert(Game.deserialize(g:serialize()))
  eq(back.testRun, 3)
  assert(not back.ward, "ward must not come back from a save")
  assert(Save ~= nil)
end

return t
