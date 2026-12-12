function love.conf(t)
  t.identity = "dungeonprimetime"
  t.version = "11.4"
  t.console = false

  t.window.title = "Dungeon Primetime"
  t.window.width = 1280
  t.window.height = 720
  t.window.resizable = true
  t.window.vsync = 1
  -- The PortMaster launcher sets DP_FULLSCREEN=1 on the handheld.
  t.window.fullscreen = os.getenv("DP_FULLSCREEN") == "1"

  t.modules.physics = false
  t.modules.video = false
  t.modules.touch = false
  -- test harnesses without input devices (e.g. emulated ARM runs) set DP_NOJOYSTICK=1
  if os.getenv("DP_NOJOYSTICK") == "1" then t.modules.joystick = false end
end
