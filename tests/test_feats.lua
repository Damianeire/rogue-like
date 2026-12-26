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

-- plays event `name` and says whether it earned `id`
local function earns(g, id, name, data)
  g:emit(name, data)
  return g.achievements.unlocked[id] ~= nil
end

function t.the_deeds_of_the_deeper_dungeon()
  local g = Game.new(11)
  assert(earns(g, "withdrawal", "vault_open"))
  assert(earns(g, "call_to_arms", "armoury_cleared"))
  assert(earns(g, "mine_actually", "recovered", { monster = g.monsters[1], item = g.player.weapon }))
  assert(earns(g, "paid_in_full", "victory", { monster = g.monsters[1] }))
  g.stats.altarDrinks = 2
  assert(not earns(g, "blood_money", "altar_drink", { id = "nothing" }))
  g.stats.altarDrinks = 3
  assert(earns(g, "blood_money", "altar_drink", { id = "nothing" }))
  g.stats.kills = 99
  assert(not earns(g, "census", "kill", { monster = g.monsters[1] }))
  g.stats.kills = 100
  assert(earns(g, "census", "kill", { monster = g.monsters[1] }))
end

function t.falling_counts_but_jumping_does_not()
  local g = Game.new(12)
  assert(not earns(g, "shortcut", "trap", { id = "spikes" }))
  assert(not earns(g, "shortcut", "trap", { id = "trapdoor", jumped = true }))
  assert(earns(g, "shortcut", "trap", { id = "trapdoor" }))
end

function t.well_dressed_wants_every_slot()
  local g = Game.new(13)
  local p = g.player
  for k, slot in ipairs(g.SLOTS) do
    assert(not g.achievements.unlocked.well_dressed)
    p[slot] = p[slot] or { name = slot }
    local now = earns(g, "well_dressed", "equip", { item = p[slot] })
    assert(now == (k == #g.SLOTS), "after " .. k .. " slots")
  end
end

function t.encore_is_for_going_past_the_last_boss()
  local g = Game.new(14)
  g.depth = 15
  assert(not earns(g, "encore", "floor_start", { depth = 15 }))
  g.depth = 16
  assert(earns(g, "encore", "floor_start", { depth = 16 }))
end

function t.the_gallery_scrolls_to_the_selected_feat()
  local R = require("src.ui.render")
  for n = 1, 60 do
    for sel = 1, n do
      local top = R.featScroll(sel, n)
      local row = math.ceil(sel / R.FEAT_COLS)
      assert(top >= 1 and row >= top and row < top + R.FEAT_ROWS, "feat off screen")
      assert(top == 1 or top + R.FEAT_ROWS - 1 <= math.ceil(n / R.FEAT_COLS), "blank rows")
    end
  end
end

return t
