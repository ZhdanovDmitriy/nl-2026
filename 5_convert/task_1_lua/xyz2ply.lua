local input = arg[1]
local output = arg[2] or "cloud.ply"

if not input then
  io.stderr:write("usage: lua xyz2ply.lua <points.txt> [cloud.ply]\n")
  os.exit(2)
end

local fh, openError = io.open(input, "r")
if not fh then
  io.stderr:write("error: cannot open " .. input .. ": " .. tostring(openError) .. "\n")
  os.exit(2)
end

local function finite(value)
  return value == value and value ~= math.huge and value ~= -math.huge
end

local points = {}
local errors = 0
local lineno = 0

for line in fh:lines() do
  lineno = lineno + 1
  local text = line:match("^%s*(.-)%s*$")
  if text ~= "" and text:sub(1, 1) ~= "#" then
    local values = {}
    for token in text:gmatch("%S+") do
      values[#values + 1] = token
    end
    if #values ~= 3 then
      io.stderr:write(string.format("line %d: expected 3 values, got %d\n", lineno, #values))
      errors = errors + 1
    else
      local x = tonumber(values[1])
      local y = tonumber(values[2])
      local z = tonumber(values[3])
      if not x or not y or not z or not finite(x) or not finite(y) or not finite(z) then
        io.stderr:write(string.format("line %d: invalid coordinate\n", lineno))
        errors = errors + 1
      else
        points[#points + 1] = { x, y, z }
      end
    end
  end
end

fh:close()

local out, createError = io.open(output, "w")
if not out then
  io.stderr:write("error: cannot create " .. output .. ": " .. tostring(createError) .. "\n")
  os.exit(2)
end

out:write("ply\n")
out:write("format ascii 1.0\n")
out:write("comment generated from " .. input .. "\n")
out:write(string.format("element vertex %d\n", #points))
out:write("property float x\n")
out:write("property float y\n")
out:write("property float z\n")
out:write("end_header\n")
for _, point in ipairs(points) do
  out:write(string.format("%.9g %.9g %.9g\n", point[1], point[2], point[3]))
end
out:close()

print(string.format("points: %d", #points))
if #points > 0 then
  local minx, maxx = points[1][1], points[1][1]
  local miny, maxy = points[1][2], points[1][2]
  local minz, maxz = points[1][3], points[1][3]
  for _, point in ipairs(points) do
    minx = math.min(minx, point[1])
    maxx = math.max(maxx, point[1])
    miny = math.min(miny, point[2])
    maxy = math.max(maxy, point[2])
    minz = math.min(minz, point[3])
    maxz = math.max(maxz, point[3])
  end
  print(string.format("bbox x: %.9g .. %.9g", minx, maxx))
  print(string.format("bbox y: %.9g .. %.9g", miny, maxy))
  print(string.format("bbox z: %.9g .. %.9g", minz, maxz))
else
  print("bbox: empty")
end
print(string.format("errors: %d", errors))
print("wrote: " .. output)

if errors > 0 then
  os.exit(1)
end
