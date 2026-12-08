local N = tonumber(arg and arg[1]) or 200000
local flags = {}
for i = 2, N do flags[i] = true end
local count = 0
for i = 2, N do
  if flags[i] then
    count = count + 1
    for j = i * i, N, i do flags[j] = false end
  end
end
print(count)
