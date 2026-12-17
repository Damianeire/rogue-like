-- Dev notes (F1 dev chat): the plain-Lua half, src/dev/devnotes.lua

local DevNotes = require("src.dev.devnotes")

local t = {}

local function eq(a, b, what)
  assert(a == b, ("%s: expected %s, got %s"):format(what, tostring(b), tostring(a)))
end

function t.json_escapes_and_sorts()
  local s = DevNotes.json({ b = 'say "hi"\nnow', a = 1.5, c = { 1, 2 }, d = {}, e = true })
  eq(s, '{\n  "a": 1.5,\n  "b": "say \\"hi\\"\\nnow",\n  "c": [\n    1,\n    2\n  ],\n  "d": [],\n  "e": true\n}\n',
    "pretty JSON")
  eq(DevNotes.json("tab\there\1"), '"tab\\there\\u0001"\n', "control characters")
  eq(DevNotes.json(42), "42\n", "integers stay integers")
  eq(DevNotes.json("Pell’s ballad"), '"Pell’s ballad"\n', "UTF-8 passes through")
end

function t.json_round_trips_through_a_real_parser_shape()
  -- nested objects in arrays, the shape a note has
  local s = DevNotes.json({ context = { player = { x = 3, y = 4 }, recentLog = { "a", "b" } } })
  assert(s:find('"player": {', 1, true), "nested object")
  assert(s:find('"recentLog": [', 1, true), "nested array")
  local opens, closes = select(2, s:gsub("[{%[]", "")), select(2, s:gsub("[}%]]", ""))
  eq(opens, closes, "balanced brackets")
end

function t.clean_trims_and_caps_without_splitting_characters()
  eq(DevNotes.clean("  the bat clips the wall \n"), "the bat clips the wall", "trimmed")
  local long = string.rep("é", 300)                      -- 600 bytes
  local c = DevNotes.clean(long)
  assert(#c <= DevNotes.MAX_NOTE, "capped")
  eq(#c % 2, 0, "whole two-byte characters only")
end

function t.record_starts_new_with_context_and_recent_output()
  local out = {}
  for i = 1, 50 do out[i] = "line " .. i end
  local r = DevNotes.record(" hello ", { screen = "play", floor = 3 }, out, "x.png", 0)
  eq(r.note, "hello", "note")
  eq(r.status, "new", "status")
  eq(r.screenshot, "x.png", "screenshot")
  eq(r.context.floor, 3, "context")
  eq(#r.recentOutput, DevNotes.OUTPUT_LINES, "output trimmed")
  eq(r.recentOutput[#r.recentOutput], "line 50", "newest output kept")
end

function t.log_tail_takes_the_newest_lines_in_order()
  local log = {}
  for i = 1, 30 do log[i] = { text = "msg " .. i, kind = "info" } end
  local tl = DevNotes.logTail(log, 3)
  eq(#tl, 3, "three lines")
  eq(tl[1], "msg 28", "oldest of the three first")
  eq(tl[3], "msg 30", "newest last")
  eq(#DevNotes.logTail({}, 5), 0, "empty log")
end

function t.stamp_is_file_name_safe()
  local s = DevNotes.stamp(os.time())
  assert(s:match("^%d%d%d%d%-%d%d%-%d%d_%d%d%-%d%d%-%d%d$"), "stamp " .. s)
end

function t.release_builds_leave_the_dev_folder_out()
  for _, script in ipairs({ "tools/build_trimui.sh", "tools/build_port.sh", "tools/build_web.sh" }) do
    local f = assert(io.open(script))
    local body = f:read("*a")
    f:close()
    assert(body:find("-x 'src/dev/*'", 1, true), script .. " must exclude src/dev/")
    assert(body:find("check_release.sh", 1, true), script .. " must run tools/check_release.sh")
  end
end

return t
