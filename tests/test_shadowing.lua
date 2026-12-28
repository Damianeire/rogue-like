-- No local name may hide a function of its own file. (v0.38.0 crashed on the first wounded monster
-- because a local number called `bar` hid the function `bar` that the next line called.)

local t = {}

local function lines(path)
  local out, f = {}, assert(io.open(path, "r"))
  for l in f:lines() do out[#out + 1] = l end
  f:close()
  return out
end

-- Names a line of code brings into scope: locals, loop variables and parameters.
local function declared(line)
  local names = {}
  local function add(list) for n in list:gmatch("[%a_][%w_]*") do names[#names + 1] = n end end
  line = line:gsub("%-%-.*$", ""):gsub('"[^"]*"', '""')
  for fn in line:gmatch("%f[%w_]local%s+function%s+([%a_][%w_]*)") do add(fn) end
  for list in line:gmatch("%f[%w_]local%s+([%a_][%w_,%s]*)") do
    if not list:match("^function%f[^%w_]") then add((list:gsub("%s+in%s.*$", ""):match("^[%w_]+[%s,%w_]*"))) end
  end
  for list in line:gmatch("%f[%w_]for%s+([%a_][%w_,%s]-)%s+in%f[^%w_]") do add(list) end
  for v in line:gmatch("%f[%w_]for%s+([%a_][%w_]*)%s*=") do add(v) end
  for list in line:gmatch("%f[%w_]function%s*[%w_%.:]*%(([^)]*)%)") do add(list) end
  return names
end

local function hidden(src)
  local own, bad = {}, {}
  for _, l in ipairs(src) do
    local n = l:match("^local%s+function%s+([%a_][%w_]*)")
    if n then own[n] = true end
  end
  for i, l in ipairs(src) do
    local top = l:match("^local%s+function%s+([%a_][%w_]*)")
    for _, n in ipairs(declared(l)) do
      -- (a bare `local name` at file level is a forward declaration, not a clash)
      if own[n] and n ~= top and not l:match("^local%s") then bad[#bad + 1] = i .. ": " .. n end
      if own[n] and top and n ~= top then bad[#bad + 1] = i .. ": " .. n end
    end
  end
  return bad
end

function t.the_check_itself_works()
  assert(#hidden({ "local function bar() end", "  local w, bar = 1, 2" }) == 1)
  assert(#hidden({ "local function bar() end", "for _, bar in ipairs(x) do" }) == 1)
  assert(#hidden({ "local function bar() end", "local function foo(a, bar) end" }) == 1)
  assert(#hidden({ "local function bar() end", "  local barn = bar(1)", "  -- local bar" }) == 0)
  assert(#hidden({ "local function bar(x) end", "  local x = 1" }) == 0)
end

function t.no_local_hides_a_function_of_its_file()
  local p = assert(io.popen("ls game/main.lua game/src/*/*.lua"))
  local bad = {}
  for path in p:lines() do
    for _, b in ipairs(hidden(lines(path))) do bad[#bad + 1] = path .. ":" .. b end
  end
  p:close()
  assert(#bad == 0, "names that hide a function:\n    " .. table.concat(bad, "\n    "))
end

return t
