-- Test runner. From the repo root:  luajit tests/run.lua
-- Or one part of four, to run the parts side by side:  luajit tests/run.lua 1/4
-- Each tests/test_*.lua returns a table of name -> function.

package.path = "game/?.lua;game/?/init.lua;tests/?.lua;" .. package.path

local files = {}
local p = io.popen("ls tests/test_*.lua 2>/dev/null")
for f in p:lines() do files[#files + 1] = f end
p:close()
table.sort(files)

local part, parts = tostring(arg and arg[1] or ""):match("^(%d+)/(%d+)$")
part, parts = tonumber(part) or 1, tonumber(parts) or 1
assert(part >= 1 and part <= parts, "part out of range")

local passed, failed = 0, 0
local failures = {}

local count = 0
for _, file in ipairs(files) do
  local suite = dofile(file)
  local names = {}
  for name in pairs(suite) do
    names[#names + 1] = name
  end
  table.sort(names)
  local mine = {}
  for _, name in ipairs(names) do
    count = count + 1
    if count % parts == part - 1 then mine[#mine + 1] = name end
  end
  for _, name in ipairs(mine) do
    local ok, err = xpcall(suite[name], debug.traceback)
    if ok then
      passed = passed + 1
    else
      failed = failed + 1
      failures[#failures + 1] = file .. " :: " .. name .. "\n" .. tostring(err)
    end
  end
end

for _, f in ipairs(failures) do print("FAIL " .. f .. "\n") end
print(("%d passed, %d failed"):format(passed, failed))
os.exit(failed == 0 and 0 or 1)
