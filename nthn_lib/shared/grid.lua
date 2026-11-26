-- nthn_lib/shared/grid.lua
-- Spatial grid: points (zones, NPCs, stations, ...) are filed into square cells, so "what is near me?"
-- only looks at the 3 x 3 cells around a position instead of every point on the map.
--
--   local g = NthnGrid.new(64.0)                 -- cell size in metres
--   g:add(id, x, y, radius, data)                -- radius = how far the point "reaches"
--   g:remove(id)
--   local hit, dist = g:nearest(x, y)            -- closest point whose reach covers (x, y)?  dist = 2D distance
--   local free = g:clearance(x, y)               -- metres to the edge of the nearest reach (>= 0, big = far away)
--   g:each(x, y, fn)                             -- fn(entry, dist) for every point in the 3 x 3 cells
--
-- NthnSleep(clearance, speed, minMs, maxMs): how long a loop may sleep and still not miss the moment
-- the player reaches a point - distance left / speed, with a safety factor.

NthnGrid = {}
NthnGrid.__index = NthnGrid

local floor, sqrt = math.floor, math.sqrt

function NthnGrid.new(cell)
  return setmetatable({ cell = cell or 64.0, cells = {}, byId = {}, maxR = 0.0 }, NthnGrid)
end

local function key(cx, cy) return cx * 100000 + cy end

function NthnGrid:add(id, x, y, radius, data)
  self:remove(id)
  radius = radius or 0.0
  local e = { id = id, x = x, y = y, r = radius, data = data, keys = {} }
  -- a point is filed in every cell its reach touches, so a 3 x 3 look-up never misses it
  local c = self.cell
  for cx = floor((x - radius) / c), floor((x + radius) / c) do
    for cy = floor((y - radius) / c), floor((y + radius) / c) do
      local k = key(cx, cy)
      local list = self.cells[k]
      if not list then list = {} self.cells[k] = list end
      list[#list + 1] = e
      e.keys[#e.keys + 1] = k
    end
  end
  self.byId[id] = e
  if radius > self.maxR then self.maxR = radius end
  return e
end

function NthnGrid:remove(id)
  local e = self.byId[id]
  if not e then return end
  for _, k in ipairs(e.keys) do
    local list = self.cells[k]
    if list then
      for i = #list, 1, -1 do if list[i] == e then table.remove(list, i) end end
      if #list == 0 then self.cells[k] = nil end
    end
  end
  self.byId[id] = nil
end

function NthnGrid:each(x, y, fn)
  local c = self.cell
  local cx, cy = floor(x / c), floor(y / c)
  local seen = nil
  for dx = -1, 1 do
    for dy = -1, 1 do
      local list = self.cells[key(cx + dx, cy + dy)]
      if list then
        for i = 1, #list do
          local e = list[i]
          -- big points sit in several cells: report each once
          if #e.keys == 1 or not (seen and seen[e]) then
            if #e.keys > 1 then seen = seen or {} seen[e] = true end
            local ex, ey = e.x - x, e.y - y
            fn(e, sqrt(ex * ex + ey * ey))
          end
        end
      end
    end
  end
end

--- closest point whose reach covers (x, y), and its distance
function NthnGrid:nearest(x, y)
  local best, bestD = nil, math.huge
  self:each(x, y, function(e, d)
    if d <= e.r and d < bestD then best, bestD = e, d end
  end)
  return best, best and bestD or nil
end

--- metres from (x, y) to the edge of the nearest point's reach (0 = inside one).
--- Points outside the 3 x 3 cells are at least one cell away.
function NthnGrid:clearance(x, y)
  local free = self.cell
  self:each(x, y, function(e, d)
    local f = d - e.r
    if f < free then free = f end
  end)
  return free > 0 and free or 0.0
end

--- sleep for a loop that waits for the player to reach something `clearance` metres away
function NthnSleep(clearance, speed, minMs, maxMs)
  minMs, maxMs = minMs or 250, maxMs or 3000
  if clearance <= 0 then return minMs end
  local v = math.max(speed or 0.0, 8.0) -- never assume slower than a sprint (a car can start any moment)
  local ms = clearance / v * 1000 * 0.5  -- half the time it would take to get there
  if ms < minMs then return minMs end
  if ms > maxMs then return maxMs end
  return floor(ms)
end
