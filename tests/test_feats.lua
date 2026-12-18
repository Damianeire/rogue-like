-- Lifetime feats for the feat gallery (src/core/achievements.lua; the file is src/ui/featfile.lua)

local Game = require("src.core.game")
local A = require("src.core.achievements")

local t = {}

local function unlock(g, id) A.unlock(g, A.byId[id]) end

function t.every_feat_has_a_short_hint()
  for _, d in ipairs(A.defs) do
    assert(type(d.hint) == "string" and #d.hint > 0, d.id .. " has no hint")
    assert(#d.hint <= 60, d.id .. "'s hint is too long for the gallery")
    assert(d.hint ~= d.text, d.id .. ": the hint shouldn't give the text away")
  end
end

function t.banking_counts_each_feat_once_per_run()
  local life = {}
  local g = Game.new(5)
  unlock(g, "first_blood")
  unlock(g, "overkill")
  assert(A.bank(g, life) == 2)
  assert(A.bank(g, life) == 0, "banking twice adds nothing")
  unlock(g, "clutch")
  assert(A.bank(g, life) == 1)
  assert(life.first_blood == 1 and life.overkill == 1 and life.clutch == 1)
  local g2 = Game.new(6)
  unlock(g2, "first_blood")
  A.bank(g2, life)
  assert(life.first_blood == 2, "a second run earning it counts again")
end

function t.banked_survives_save_and_load()
  local life = {}
  local g = Game.new(8)
  unlock(g, "first_blood")
  A.bank(g, life)
  local g2 = Game.deserialize(g:serialize())
  unlock(g2, "overkill")
  assert(A.bank(g2, life) == 1, "a loaded run only banks what's new")
  assert(life.first_blood == 1 and life.overkill == 1)
end

function t.runs_saved_before_the_gallery_bank_everything()
  local life = {}
  local g = Game.new(9)
  unlock(g, "first_blood")
  unlock(g, "unboxer")
  g.achievements.banked = nil      -- as in an older save
  local ids = A.unbanked(g)
  assert(#ids == 2 and ids[1] == "first_blood")
  assert(A.bank(g, life) == 2)
end

function t.lifetime_text_round_trips()
  local life = { first_blood = 3, overkill = 1, glow_up = 12 }
  local back = A.decodeLifetime(A.encodeLifetime(life))
  for k, v in pairs(life) do assert(back[k] == v, k) end
  for k in pairs(back) do assert(life[k], "extra " .. k) end
  assert(A.encodeLifetime(life) == "first_blood 3\nglow_up 12\noverkill 1\n", "sorted, one per line")
end

function t.damaged_lifetime_text_keeps_what_it_can()
  local life = A.decodeLifetime("first_blood 2\n\ngarbage line here\nclutch x\r\noverkill 1\r\nfuture_feat 4\n")
  assert(life.first_blood == 2 and life.overkill == 1)
  assert(life.clutch == nil)
  assert(life.future_feat == 4, "feats from a newer build are kept")
  assert(A.lifetimeCount(life) == 2, "but only known feats count")
  assert(next(A.decodeLifetime(nil)) == nil)
  assert(next(A.decodeLifetime("")) == nil)
end

return t
