-- Test runner. From the repo root:  luajit tests/run.lua
-- Each tests/test_*.lua returns a table of name -> function.

package.path = "game/?.lua;game/?/init.lua;tests/?.lua;" .. package.path

local files = {}
local p = io.popen("ls tests/test_*.lua 2>/dev/null")
for f in p:lines() do files[#files + 1] = f end
p:close()
table.sort(files)

local passed, failed = 0, 0
local failures = {}

for _, file in ipairs(files) do
  local suite = dofile(file)
  local names = {}
  for name in pairs(suite) do names[#names + 1] = name end
  table.sort(names)
  for _, name in ipairs(names) do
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
