-- Lua smoke test: a wide sweep of the interpreter, deterministic output.
local out = {}
local function p(...)
  local parts = {}
  for i = 1, select("#", ...) do parts[i] = tostring((select(i, ...))) end
  out[#out + 1] = table.concat(parts, " ")
end

-- numbers
p(1 + 2, 7 // 2, 7 % 3, -7 // 2, -7 % 3, 2 ^ 0.5, 1e300 * 10, 0x7fffffffffffffff + 1)
p(math.maxinteger, math.mininteger, math.huge, -math.huge, math.floor(-3.5), math.ceil(-3.5))
p(string.format("%.10f %5.2e %d %x %g", math.pi, 12345.678, -42, 255, 1/3))
p(tostring(10 / 2), tostring(3), math.type(1), math.type(1.0), math.type("1"), 3 == 3.0)
p(tonumber("0x1p4"), tonumber("  12  "), tonumber("z", 36), tonumber("1e2"), tonumber("nope"))

-- strings and patterns
local s = "The quick brown fox jumps over the lazy dog"
p(#s, s:upper():sub(5, 9), s:find("fox"), s:match("(%a+) dog"), select(2, s:gsub("o", "0")))
p(("abc"):rep(3, "-"), ("hello"):byte(1, -1))
p(string.char(72, 105), ("%d items"):format(3), ("a,b,,c"):gsub(",", ";"))
for w in s:gmatch("%a+") do if #w == 5 then p("five:", w) end end

-- tables, sorting, closures
local t = {}
for i = 1, 20 do t[i] = (i * 37) % 23 end
table.sort(t)
p(table.concat(t, ","))
table.sort(t, function(a, b) return a > b end)
p(t[1], t[#t], #t, table.unpack(t, 1, 3))
local function counter() local n = 0; return function() n = n + 1; return n end end
local c1, c2 = counter(), counter()
c1(); c1()
p(c1(), c2())
local keys = {}
for k in pairs({a = 1, b = 2, c = 3}) do keys[#keys + 1] = k end
table.sort(keys)
p(table.concat(keys))

-- metatables
local V = {}
V.__index = V
V.__add = function(a, b) return setmetatable({x = a.x + b.x, y = a.y + b.y}, V) end
V.__tostring = function(v) return "(" .. v.x .. "," .. v.y .. ")" end
V.__eq = function(a, b) return a.x == b.x and a.y == b.y end
local v = setmetatable({x = 1, y = 2}, V) + setmetatable({x = 10, y = 20}, V)
p(tostring(v), v == setmetatable({x = 11, y = 22}, V), rawequal(v, v))

-- errors (setjmp / longjmp inside the interpreter)
local ok, err = pcall(function() error({code = 7}) end)
p(ok, type(err), err.code)
ok, err = pcall(function() local x = nil; return x.field end)
p(ok, (err:gsub("^.-:%d+: ", "")))
p(select("#", pcall(error)))
p(xpcall(function() error("boom") end, function(m) return "handled " .. m:gsub("^.-: ", "") end))

-- coroutines
local co = coroutine.wrap(function(a)
  local b = coroutine.yield(a * 2)
  local c = coroutine.yield(b + 1)
  return c * 10
end)
p(co(5), co(7), co(3))
local gen = coroutine.create(function() for i = 1, 3 do coroutine.yield(i) end end)
local acc = {}
while true do local _, x = coroutine.resume(gen); if not x then break end; acc[#acc + 1] = x end
p(table.concat(acc, " "), coroutine.status(gen))

-- varargs, goto, integer for with step
local function va(...) return select("#", ...), ... end
p(va(1, nil, 3))
local i = 0
::top:: i = i + 1
if i < 5 then goto top end
p(i)
local steps = {}
for j = 10, 1, -3 do steps[#steps + 1] = j end
p(table.concat(steps, " "))

print(table.concat(out, "\n"))
