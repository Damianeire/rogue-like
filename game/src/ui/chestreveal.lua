-- The chest reveal: what plays when you open a chest from the pack. The chest rattles, the lid
-- bursts open and each item arcs out to its own card. Pure Lua (no LOVE) so the timeline and the
-- layout are unit tested; src/ui/render.lua draws it and main.lua plays the sounds it cues.

local C = {}

C.SHAKE = 0.7       -- seconds of rattling before the lid flies open
C.STAGGER = 0.2     -- gap between one item leaving the chest and the next
C.FLIGHT = 0.45     -- seconds each item spends in the air
C.SETTLE = 0.2      -- a card's words fade in over this long after its item lands
C.GUARD = 0.3       -- after everything has landed (or a skip), presses are ignored this long,
                    -- so mashing A in the pack can't close the reveal and use the next item

-- Layout on the 1280x720 screen.
C.CHEST_X, C.CHEST_Y = 640, 222        -- centre of the chest
C.CHEST_SCALE = 8                      -- 16 px sprite -> 128 px
C.CARD_W, C.CARD_H, C.CARD_GAP = 340, 240, 28
C.CARD_Y = 370
C.ITEM_SCALE = 5                       -- item sprite on its card: 80 px
C.ARC = 150                            -- how high an item rises above the straight line

-- Chest name, sprite and accent colour (palette key) per tier.
C.LOOK = {
  bronze = { sprite = "chest_wood", open = "chest_wood_open", colour = "N" },
  silver = { sprite = "chest_iron", open = "chest_iron_open", colour = "G" },
  gold = { sprite = "chest_gold", open = "chest_gold_open", colour = "y" },
}

-- tier: bronze | silver | gold; items: the items that came out, in order.
function C.new(tier, items)
  local r = { tier = tier, items = items or {}, t = 0, popped = false, landed = 0, skipped = false }
  r.look = C.LOOK[tier] or C.LOOK.bronze
  return setmetatable(r, { __index = C })
end

-- When the last item lands (seconds from the start).
function C:landTime(i)
  return C.SHAKE + (i - 1) * C.STAGGER + C.FLIGHT
end

function C:endTime()
  return C.SHAKE + math.max(0, #self.items - 1) * C.STAGGER + C.FLIGHT + C.SETTLE
end

-- Advances the clock. Returns the cues that happened this step, in order, as a list of
-- "pop" (the lid opens) and "land" (an item reaches its card); `out` is reused if given.
function C:update(dt, out)
  out = out or {}
  for i = #out, 1, -1 do out[i] = nil end
  self.t = self.t + dt
  if not self.popped and self.t >= C.SHAKE then
    self.popped = true
    out[#out + 1] = "pop"
  end
  while self.landed < #self.items and self.t >= self:landTime(self.landed + 1) do
    self.landed = self.landed + 1
    out[#out + 1] = "land"
  end
  return out
end

-- Everything has landed and the cards are readable.
function C:done()
  return self.t >= self:endTime()
end

-- A button press closes the reveal only once it is done and the guard time has passed.
function C:canClose()
  return self.t >= self:endTime() + C.GUARD
end

-- Jumps to the end (a press while it is still playing). The guard still applies afterwards.
function C:skip()
  if self:done() then return end
  self.skipped = true
  self.popped = true
  self.landed = #self.items
  self.t = self:endTime()
end

-- Rattle offset in pixels while shaking (0 once open): it builds up toward the pop.
function C:rattle()
  if self.popped then return 0, 0 end
  local k = self.t / C.SHAKE
  local mag = 1 + 6 * k * k
  return math.sin(self.t * 70) * mag, -math.abs(math.sin(self.t * 35)) * mag * 0.6
end

-- Top-left x of card i of n (cards are centred as a row).
function C.cardX(i, n)
  local total = n * C.CARD_W + (n - 1) * C.CARD_GAP
  return (1280 - total) / 2 + (i - 1) * (C.CARD_W + C.CARD_GAP)
end

-- Where item i's sprite sits on its card (top-left, at ITEM_SCALE).
function C.slotPos(i, n)
  local size = 16 * C.ITEM_SCALE
  return C.cardX(i, n) + (C.CARD_W - size) / 2, C.CARD_Y + 18
end

-- Item i's state now: nil before it leaves the chest; otherwise x, y (top-left), scale, and
-- `flying` (true while in the air). It starts small at the chest's mouth and grows as it arcs out.
function C:itemPos(i)
  local n = #self.items
  local start = C.SHAKE + (i - 1) * C.STAGGER
  if self.t < start then return nil end
  local tx, ty = C.slotPos(i, n)
  local p = (self.t - start) / C.FLIGHT
  if p >= 1 then return tx, ty, C.ITEM_SCALE, false end
  local e = 1 - (1 - p) * (1 - p)            -- ease out
  local scale = 2 + (C.ITEM_SCALE - 2) * e
  local half = 8 * scale
  local cx0, cy0 = C.CHEST_X, C.CHEST_Y - 24
  local cx1, cy1 = tx + 8 * C.ITEM_SCALE, ty + 8 * C.ITEM_SCALE
  local cx = cx0 + (cx1 - cx0) * e
  local cy = cy0 + (cy1 - cy0) * e - C.ARC * 4 * p * (1 - p)
  return cx - half, cy - half, scale, true
end

-- 0..1: how far card i's panel and words have faded in.
function C:cardAlpha(i)
  local landAt = self:landTime(i)
  if self.t < landAt - C.FLIGHT * 0.5 then return 0 end
  return math.min(1, (self.t - (landAt - C.FLIGHT * 0.5)) / (C.FLIGHT * 0.5 + C.SETTLE))
end

-- 0..1: the white flash as the lid opens.
function C:flash()
  if not self.popped or self.skipped then return 0 end
  local s = self.t - C.SHAKE
  if s < 0 or s > 0.35 then return 0 end
  return 1 - s / 0.35
end

return C
