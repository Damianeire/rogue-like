-- Separate dice streams (RNG.stream): neighbouring seeds and floors must not march in step.

local RNG = require("src.core.rng")
local t = {}

local STREAMS = { "merchant", "vault", "armoury", "throwing", "traps", "altar" }

function t.a_stream_is_repeatable_and_its_own()
  local a, b = RNG.stream("vault", 7, 4), RNG.stream("vault", 7, 4)
  for _ = 1, 20 do assert(a:next() == b:next()) end
  assert(RNG.stream("vault", 7, 4).state ~= RNG.stream("armoury", 7, 4).state)
  assert(RNG.stream("vault", 7, 4).state ~= RNG.stream("vault", 4, 7).state, "order matters")
end

function t.streams_take_any_seed()
  for _, seed in ipairs({ 0, 1, -5, 2147483647, 1766663273, 99999999999 }) do
    local r = RNG.stream("altar", seed, 3)
    assert(r.state > 0 and r.state < 2147483647 and r.state == math.floor(r.state))
  end
end

-- A 35% roll on each of 8 floors comes up empty in 3.2% of runs if the floors are independent.
-- (Before v0.35 armouries managed 20% for seeds taken from the clock.)
function t.floors_of_a_run_roll_independently()
  for _, name in ipairs(STREAMS) do
    local none, after, hits, total = 0, 0, 0, 0
    for k = 1, 3000 do
      local count, prev = 0, false
      for depth = 4, 11 do
        local hit = require("src.core." .. name).rng(1766000000 + k * 37, depth):chance(0.35)
        if hit then
          count = count + 1
          hits = hits + 1
        end
        if prev and hit then after = after + 1 end
        prev = hit
      end
      total = total + 8
      if count == 0 then none = none + 1 end
    end
    assert(math.abs(hits / total - 0.35) < 0.02, name .. " comes up as often as it should")
    assert(none / 3000 > 0.015 and none / 3000 < 0.055, name .. " runs with none: " .. none / 3000)
    local both = after / (3000 * 7)     -- two floors running: 0.35 squared
    assert(math.abs(both - 0.1225) < 0.02, name .. " two floors running: " .. both)
  end
end

return t
