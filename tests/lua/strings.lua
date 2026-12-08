local parts = {}
for i = 1, tonumber(arg and arg[1]) or 20000 do parts[#parts + 1] = string.format("%05d", i * 7 % 100000) end
local s = table.concat(parts, ",")
local n = 0
for num in s:gmatch("%d+") do if num:find("7") then n = n + 1 end end
local r = s:gsub("0", "o"):upper():len()
print(#s, n, r, s:sub(1, 23))
