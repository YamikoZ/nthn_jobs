-- shared by client and server: where the spots of a zone are, and moved zone / station positions.

-- spots = scanned open spots per node zone (/jobscan): id -> { vec3, ... } (used instead of the spiral)
Jobs = { overrides = { zones = {}, stations = {}, spots = {} } }

function Jobs.zoneCenter(id)
  return Jobs.overrides.zones[id] or Config.Zones[id].center
end

function Jobs.stationPos(id)
  if id == "cardshop" then return Jobs.overrides.stations.cardshop or Config.AutoFarm.shop.pos end
  return Jobs.overrides.stations[id] or Config.Stations[id].pos
end

--- seconds -> "6 วัน 4 ชม." / "3 ชม. 12 นาที" / "ถาวร"
function Jobs.fmtLeft(sec)
  if sec == nil or sec < 0 then return Config.Text.perm end
  local d, h, m = math.floor(sec / 86400), math.floor(sec % 86400 / 3600), math.floor(sec % 3600 / 60)
  if d > 0 then return ("%d วัน %d ชม."):format(d, h) end
  if h > 0 then return ("%d ชม. %d นาที"):format(h, m) end
  return ("%d นาที"):format(math.max(m, 1))
end

--- spots of a node zone, spread evenly (golden-angle spiral): index -> vec2 (z is found on the client)
local nodeCache = {} -- id -> { c = centre used, list = spots } (rebuilt when an admin moves the zone)
function Jobs.nodes(id)
  local z = Config.Zones[id]
  if not z or z.type ~= "node" then return {} end
  local scanned = Jobs.overrides.spots and Jobs.overrides.spots[id]
  if scanned and #scanned > 0 then return scanned end -- open spots found in game (no buildings / roofs)
  local c = Jobs.zoneCenter(id)
  local hit = nodeCache[id]
  if hit and hit.c == c then return hit.list end
  local out = {}
  for i = 1, z.count do
    local a = i * 2.39996
    local d = z.radius * math.sqrt((i - 0.5) / z.count)
    out[i] = vec2(c.x + math.cos(a) * d, c.y + math.sin(a) * d)
  end
  nodeCache[id] = { c = c, list = out }
  return out
end

function Jobs.dist2d(a, b)
  local dx, dy = a.x - b.x, a.y - b.y
  return math.sqrt(dx * dx + dy * dy)
end

--- is a position inside any job zone's safe area (zone radius + Config.SafeZoneExtra) or near a station
function Jobs.inSafeZone(pos)
  for id, z in pairs(Config.Zones) do
    if Jobs.dist2d(pos, Jobs.zoneCenter(id)) <= z.radius + Config.SafeZoneExtra then return true end
  end
  for id in pairs(Config.Stations) do
    if Jobs.dist2d(pos, Jobs.stationPos(id)) <= 20.0 then return true end
  end
  return false
end
