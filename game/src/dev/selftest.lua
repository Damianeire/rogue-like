-- End-to-end check of the F1 dev chat, driven by real LOVE events.
--   DP_DEVCHAT_SELFTEST="note text" love game --seed 3 --autoplay 50 --mode play
-- Presses F1, tries to move and open the pack (both must be ignored), types the note, takes a
-- window screenshot with the chat open (DP_DEVCHAT_SELFTEST_SHOT=/path.png), presses Enter, checks
-- the note was saved and the hero didn't move, prints "DEVCHAT SELFTEST PASS|FAIL ..." and quits.
-- With DP_DEVCHAT_SELFTEST_ESC=1 it presses Esc instead: the chat must close, save nothing, and
-- the game must not open its pause menu (Esc is the Start button in the game).
-- With DP_DEVCHAT_SELFTEST_CRASH=1 it raises an error instead, to check a crash leaves a note.

local SelfTest = {}
SelfTest.__index = SelfTest

function SelfTest.new(chat, note)
  return setmetatable({ chat = chat, note = note, frame = 0, step = 1, typed = 0, fails = {},
    esc = os.getenv("DP_DEVCHAT_SELFTEST_ESC") == "1" }, SelfTest)
end

local function push(...) love.event.push(...) end

function SelfTest:fail(msg) self.fails[#self.fails + 1] = msg end

local function playerPos(ctx)
  return ctx.player and (ctx.player.x .. "," .. ctx.player.y) or "none"
end

function SelfTest:update()
  self.frame = self.frame + 1
  local chat = self.chat
  local steps = {
    -- 1: let the game settle, note where the hero stands, press F1
    function()
      if self.frame < 20 then return false end
      if os.getenv("DP_DEVCHAT_SELFTEST_CRASH") == "1" then error("dev chat self-test: deliberate crash") end
      self.before = chat.context()
      push("keypressed", "f1", "f1", false)
      return true
    end,
    -- 2: the chat is open: game keys must do nothing
    function()
      if not chat.isOpen() then self:fail("F1 did not open the chat") return true end
      for _, k in ipairs({ "right", "down", "c", "z" }) do   -- move, move, pack, attack/confirm
        push("keypressed", k, k, false)
        push("keyreleased", k, k)
      end
      push("gamepadpressed", "selftest", "dpleft")
      return true
    end,
    -- 3: type the note a few characters a frame
    function()
      if self.typed >= #self.note then return true end
      local chunk = self.note:sub(self.typed + 1, self.typed + 3)
      self.typed = self.typed + #chunk
      push("textinput", chunk)
      return false
    end,
    -- 4: screenshot of the window, chat open
    function()
      local path = os.getenv("DP_DEVCHAT_SELFTEST_SHOT")
      if path and path ~= "" then
        love.graphics.captureScreenshot(function(img)
          local f = io.open(path, "wb")
          if f then f:write(img:encode("png"):getString()) f:close() end
        end)
      end
      self.wait = self.frame + 5
      return true
    end,
    -- 5: send (or Esc)
    function()
      if self.frame < self.wait then return false end
      local key = self.esc and "escape" or "return"
      push("keypressed", key, key, false)
      push("keyreleased", key, key)
      self.wait = self.frame + 5
      return true
    end,
    -- 6: check and quit
    function()
      if self.frame < self.wait then return false end
      if chat.isOpen() then self:fail("chat still open after " .. (self.esc and "Esc" or "Enter")) end
      if self.esc and chat.lastSaved then self:fail("Esc saved a note") end
      if not self.esc and not chat.lastSaved then self:fail("Enter saved nothing") end
      local after = chat.context()
      if playerPos(after) ~= playerPos(self.before) then
        self:fail(("hero moved while the chat was open (%s -> %s)"):format(playerPos(self.before), playerPos(after)))
      end
      if after.screen ~= self.before.screen then
        self:fail(("screen changed while the chat was open (%s -> %s)"):format(self.before.screen, after.screen))
      end
      print(("DEVCHAT SELFTEST %s %s"):format(#self.fails == 0 and "PASS" or "FAIL", table.concat(self.fails, "; ")))
      love.event.quit()
      return true
    end,
  }
  local s = steps[self.step]
  if s and s() then self.step = self.step + 1 end
end

return SelfTest
