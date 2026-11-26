-- nthn_jobs client: props / animals at the spots, prompts, the actions with nthn_progress, the status panel
-- (middle left: item, count / limit, [X] stop), blips and the safe zones. The server decides the results.

local T = Config.Text
local regrow = {}      -- zoneId -> { [index] = GetGameTimer() it is back }
local items = {}       -- item -> { label, limit }
local spawned = {}     -- zoneId -> { [index] = { ent, ped = bool, z } }
local myTraps = {}     -- { { zone, pos, ready } }  (ready = server os.time, shown as countdown)
local trapProps = {}
local blips = {}
local busy = false
local answer = nil
local shownText = nil

local function prompt(text)
  if text == shownText then return end
  shownText = text
  if text then ESX.TextUI(text) else ESX.HideUI() end
end

local function countOf(item)
  for _, it in ipairs(ESX.PlayerData.inventory or {}) do
    if it.name == item then return it.count end
  end
  return 0
end

-- auto-farm cards ------------------------------------------------------------------------------------------------
-- card 1: farm one zone by itself. card 2 (VIP): a queue, the car drives itself; also counts as a card 1.
local cardUntil = { 0, 0 } -- per card: GetGameTimer() it runs out; -1 = forever; 0 = none
local auto = nil           -- running auto-farm: { title, item, start, target, status, next, card }
local autoStop = false
local ghostAuto = false    -- the safe-zone thread keeps the player ghosted while this is on

local function cardSeconds(n)
  local u = cardUntil[n]
  if u < 0 then return -1 end
  return math.max(0, math.floor((u - GetGameTimer()) / 1000))
end
local function hasCardN(n) return cardUntil[n] < 0 or cardSeconds(n) > 0 end
--- card 1 abilities: a card 1 or a VIP card
local function hasCard() return hasCardN(1) or hasCardN(2) end

RegisterNetEvent("nthn_jobs:card", function(sec1, sec2)
  for n, sec in ipairs({ tonumber(sec1) or 0, tonumber(sec2) or 0 }) do
    cardUntil[n] = sec < 0 and -1 or (sec > 0 and GetGameTimer() + sec * 1000 or 0)
  end
end)

-- status panel ------------------------------------------------------------------------------------------------
local panelItem = nil
local function panel(item, title)
  if item ~= panelItem or title then
    panelItem = item
  end
  if auto then
    -- auto-farm: gathered this step / target, card time left, what comes next
    local got = auto.item and math.max(0, countOf(auto.item) - auto.start) or 0
    SendNUIMessage({
      action = "panel", show = true, title = "🤖 " .. (auto.title or ""),
      count = got, limit = auto.target or 0, stopKey = "X",
      auto = { left = Jobs.fmtLeft(cardSeconds(auto.card or 1)), next = auto.next or T.autoNextEnd, status = auto.status },
    })
    return
  end
  if not item then
    SendNUIMessage({ action = "panel", show = false })
    return
  end
  local info = items[item] or {}
  SendNUIMessage({
    action = "panel", show = true, title = title or info.label or item,
    count = countOf(item), limit = info.limit or -1, stopKey = "X",
  })
end

-- state from the server ---------------------------------------------------------------------------------------
local function deleteSpot(zoneId, i)
  local s = spawned[zoneId] and spawned[zoneId][i]
  if s and DoesEntityExist(s.ent) then DeleteEntity(s.ent) end
  if spawned[zoneId] then spawned[zoneId][i] = nil end
end

local function clearAll()
  for id, list in pairs(spawned) do
    for i in pairs(list) do deleteSpot(id, i) end
  end
  spawned = {}
end

local function makeBlips()
  for _, b in ipairs(blips) do RemoveBlip(b) end
  blips = {}
  local function add(pos, sprite, name, icon)
    local b = AddBlipForCoord(pos.x, pos.y, pos.z)
    SetBlipSprite(b, sprite or 1)
    SetBlipScale(b, 0.7)
    SetBlipColour(b, 27)
    SetBlipAsShortRange(b, true)
    -- [nthn_thaifont] Thai-capable blip name (font + English->Thai names)
    if GetResourceState("nthn_thaifont") == "started" then
      exports.nthn_thaifont:SetBlipName(b, name)
    else
      BeginTextCommandSetBlipName("STRING")
      AddTextComponentSubstringPlayerName(name)
      EndTextCommandSetBlipName(b)
    end
    -- [nthn_blipicons] our own picture for this place (falls back to the GTA sprite)
    if icon and GetResourceState("nthn_blipicons") == "started" then exports.nthn_blipicons:Apply(b, icon) end
    blips[#blips + 1] = b
  end
  -- Thai names from the config (nthn_thaifont draws them); "งาน" = a place to work, stations keep their own name
  for id, z in pairs(Config.Zones) do add(Jobs.zoneCenter(id), z.blip, "งาน" .. (z.label or id), "job_" .. id) end
  for id, st in pairs(Config.Stations) do add(Jobs.stationPos(id), st.blip, st.label or id, "station_" .. id) end
  add(Jobs.stationPos("cardshop"), Config.AutoFarm.shop.blip, "Auto-farm card", "autofarm")
end

RegisterNetEvent("nthn_jobs:state", function(overrides, left, info)
  Jobs.overrides = { zones = {}, stations = {}, spots = {} }
  for _, kind in ipairs({ "zones", "stations" }) do
    for id, p in pairs((overrides or {})[kind] or {}) do Jobs.overrides[kind][id] = vec3(p.x, p.y, p.z) end
  end
  for id, list in pairs((overrides or {}).spots or {}) do
    local l = {}
    for i, p in ipairs(list) do l[i] = vec3(p.x, p.y, p.z) end
    Jobs.overrides.spots[id] = l
  end
  regrow = {}
  local now = GetGameTimer()
  for id, list in pairs(left or {}) do
    regrow[id] = {}
    for i, sec in pairs(list) do regrow[id][tonumber(i)] = now + sec * 1000 end
  end
  if info then items = info end
  clearAll()
  makeBlips()
end)

RegisterNetEvent("nthn_jobs:regrow", function(zoneId, i, sec)
  regrow[zoneId] = regrow[zoneId] or {}
  regrow[zoneId][i] = GetGameTimer() + sec * 1000
  local s = spawned[zoneId] and spawned[zoneId][i]
  local z = Config.Zones[zoneId]
  if s and z.fall and DoesEntityExist(s.ent) then
    -- the tree falls over, then goes
    local ent = s.ent
    spawned[zoneId][i] = nil
    CreateThread(function()
      local heading = GetEntityHeading(ent)
      for step = 1, 45 do
        SetEntityRotation(ent, step * 2.0, 0.0, heading, 2, true)
        Wait(25)
      end
      Wait(1500)
      if DoesEntityExist(ent) then DeleteEntity(ent) end
    end)
  else
    deleteSpot(zoneId, i)
  end
end)

RegisterNetEvent("nthn_jobs:traps", function(list)
  for _, e in ipairs(trapProps) do if DoesEntityExist(e) then DeleteEntity(e) end end
  trapProps = {}
  myTraps = {}
  for i, t in ipairs(type(list) == "table" and list or {}) do
    myTraps[i] = t
    local z = Config.Zones[t.zone]
    local hash = joaat(z.trapProp)
    RequestModel(hash)
    local w = GetGameTimer() + 2000
    while not HasModelLoaded(hash) and GetGameTimer() < w do Wait(0) end
    if HasModelLoaded(hash) then
      local e = CreateObject(hash, t.pos.x, t.pos.y, t.pos.z - 1.0, false, false, false)
      PlaceObjectOnGroundProperly(e)
      FreezeEntityPosition(e, true)
      trapProps[i] = e
    end
  end
end)

local answerMs = nil
RegisterNetEvent("nthn_jobs:go", function(ms) answerMs = tonumber(ms) answer = "go" end)
RegisterNetEvent("nthn_jobs:denied", function() answer = "denied" end)

local function hello()
  ClearPedTasks(PlayerPedId())
  TriggerServerEvent("nthn_jobs:hello")
end
RegisterNetEvent("esx:playerLoaded", function() Wait(2000) hello() end)
AddEventHandler("onClientResourceStart", function(res)
  if res == GetCurrentResourceName() and ESX.IsPlayerLoaded() then hello() end
end)

-- spawning props / animals near the player ------------------------------------------------------------------
-- ground under a spot, searched from just above the zone's height first (from 40 m up it would land on cliff
-- tops / overhangs). Returns nil when the only ground is far above or below the zone: that spot is not used.
local MAX_RISE <const> = 4.0
local function groundZ(x, y, hint)
  for _, up in ipairs({ 3.0, 8.0, 40.0 }) do
    local found, z = GetGroundZFor_3dCoord(x, y, hint + up, false)
    if found and math.abs(z - hint) <= MAX_RISE then return z end
  end
  return nil
end

local function spawnSpot(zoneId, i, spot)
  local z = Config.Zones[zoneId]
  local gz = groundZ(spot.x, spot.y, Jobs.zoneCenter(zoneId).z)
  if not gz then
    -- up on a rock / cliff, or the ground isn't loaded yet: no prop here (looked at again in 10 s)
    spawned[zoneId] = spawned[zoneId] or {}
    spawned[zoneId][i] = { ent = 0, bad = true, retry = GetGameTimer() + 10000 }
    return
  end
  local hash = joaat(z.ped or z.prop or "")
  if z.ped or z.prop then
    RequestModel(hash)
    local w = GetGameTimer() + 1500
    while not HasModelLoaded(hash) and GetGameTimer() < w do Wait(0) end
  end
  if (z.ped or z.prop) and not HasModelLoaded(hash) then
    -- [nthn fix] model still streaming: try again in 5 s (before, the spot stayed empty for good)
    spawned[zoneId] = spawned[zoneId] or {}
    spawned[zoneId][i] = { ent = 0, bad = true, retry = GetGameTimer() + 5000 }
    return
  end
  local ent = 0
  if z.ped and HasModelLoaded(hash) then
    ent = CreatePed(28, hash, spot.x, spot.y, gz, math.random(0, 359) + 0.0, false, true)
    SetEntityInvincible(ent, true)
    SetBlockingOfNonTemporaryEvents(ent, true)
    TaskWanderInArea(ent, spot.x, spot.y, gz, 2.5, 2.0, 5.0)
  elseif z.prop and HasModelLoaded(hash) then
    ent = CreateObject(hash, spot.x, spot.y, gz, false, false, false)
    PlaceObjectOnGroundProperly(ent)
    SetEntityHeading(ent, math.random(0, 359) + 0.0)
    FreezeEntityPosition(ent, true)
  end
  if hash ~= 0 then SetModelAsNoLongerNeeded(hash) end
  spawned[zoneId] = spawned[zoneId] or {}
  spawned[zoneId][i] = { ent = ent, z = gz, snapped = z.ped ~= nil }
end

-- [nthn fix] props are made ~120 m away, before the ground there has streamed in, so they could end up under
-- the ground or floating. Once the player is close and the collision is loaded, put the prop on the real
-- ground once; a spot that can't be reached (in water, too steep, far off the zone's height) is dropped.
local scanning = false -- /jobscan running: no job props (they would block the scan's rays)
local SNAP_DIST <const> = 50.0
local MIN_NORMAL_Z <const> = 0.85 -- ground steeper than ~30 degrees: no prop there
local RAY_FLAGS <const> = 1 | 16  -- map (buildings, walls, roofs, rocks, trees of the map) + objects

local function rayHits(x1, y1, z1, x2, y2, z2, ignore)
  local h = StartExpensiveSynchronousShapeTestLosProbe(x1, y1, z1, x2, y2, z2, RAY_FLAGS, ignore or 0, 7)
  local _, hit = GetShapeTestResult(h)
  return hit == 1 or hit == true
end

--- room a prop needs around it (a wrecked car needs more than a plant)
local function clearRadius(z)
  if z.clear then return z.clear end
  if z.prop and z.prop:find("carwreck") then return 3.0 end
  if z.ped then return 1.2 end
  return 1.5
end

--- is (x, y) an open place for a job prop next to the zone height `hint`? -> ground z or nil, why
--- open = ground found near the zone height, not steep, not under water, nothing above it (roof / deck /
--- bridge) and no wall / building / object within `r` metres around it at chest height
local function openSpot(x, y, hint, r, ignore)
  local gz, normal
  for _, up in ipairs({ 3.0, 8.0 }) do
    local found, z, n = GetGroundZAndNormalFor_3dCoord(x, y, hint + up)
    if found and math.abs(z - hint) <= MAX_RISE then gz, normal = z, n break end
  end
  if not gz then return nil, "ground" end
  if normal.z < MIN_NORMAL_Z then return nil, "steep" end
  local wet, wz = GetWaterHeight(x, y, gz + 2.0)
  if wet and wz > gz + 0.3 then return nil, "water" end
  if rayHits(x, y, gz + 0.5, x, y, gz + 30.0, ignore) then return nil, "roof" end
  for k = 0, 7 do
    local a = k * math.pi / 4
    if rayHits(x, y, gz + 1.5, x + math.cos(a) * r, y + math.sin(a) * r, gz + 1.5, ignore) then return nil, "blocked" end
  end
  return gz
end

local function snapSpot(zoneId, i, spot, s)
  RequestCollisionAtCoord(spot.x, spot.y, s.z)
  if not HasCollisionLoadedAroundEntity(s.ent) then return end -- try again next second
  local z = Config.Zones[zoneId]
  local gz = openSpot(spot.x, spot.y, Jobs.zoneCenter(zoneId).z, clearRadius(z), s.ent)
  if not gz then
    DeleteEntity(s.ent)
    spawned[zoneId][i] = { ent = 0, bad = true, retry = GetGameTimer() + 120000 } -- unreachable spot
    return
  end
  SetEntityCoordsNoOffset(s.ent, spot.x, spot.y, gz, false, false, false)
  PlaceObjectOnGroundProperly(s.ent)
  FreezeEntityPosition(s.ent, true)
  s.z, s.snapped = gz, true
end

CreateThread(function()
  while true do
    local pos = GetEntityCoords(PlayerPedId())
    local now = GetGameTimer()
    for id, z in pairs(Config.Zones) do
      if z.type == "node" and not scanning then
        local near = Jobs.dist2d(pos, Jobs.zoneCenter(id)) < Config.SpawnDistance + z.radius
        for i, spot in ipairs(Jobs.nodes(id)) do
          local gone = regrow[id] and (regrow[id][i] or 0) > now
          local s = spawned[id] and spawned[id][i]
          if s and s.bad and now >= s.retry then spawned[id][i], s = nil, nil end -- ground may have loaded now
          if near and not gone and not s then
            spawnSpot(id, i, spot)
          elseif s and (not near or gone) then
            deleteSpot(id, i)
          elseif s and not s.snapped and s.ent ~= 0 and DoesEntityExist(s.ent)
              and Jobs.dist2d(pos, spot) < SNAP_DIST then
            snapSpot(id, i, spot, s)
          end
        end
      end
    end
    Wait(1000)
  end
end)

-- what is the player standing at ----------------------------------------------------------------------------
local function spotPos(id, i, spot)
  local s = spawned[id] and spawned[id][i]
  if s and s.ent ~= 0 and DoesEntityExist(s.ent) and Config.Zones[id].ped then return GetEntityCoords(s.ent) end
  return spot
end

-- spatial grid (nthn_lib): zones / stations, rebuilt when an admin moves one (new Jobs.overrides table)
local areaGrid, safeGrid, gridFor = nil, nil, nil
local function grids()
  if gridFor ~= Jobs.overrides then
    gridFor = Jobs.overrides
    areaGrid, safeGrid = NthnGrid.new(128.0), NthnGrid.new(128.0)
    for id, z in pairs(Config.Zones) do
      local c = Jobs.zoneCenter(id)
      areaGrid:add("z:" .. id, c.x, c.y, z.radius + 4.0, { zone = id })
      safeGrid:add("z:" .. id, c.x, c.y, z.radius + Config.SafeZoneExtra)
    end
    for id in pairs(Config.Stations) do
      local p = Jobs.stationPos(id)
      areaGrid:add("s:" .. id, p.x, p.y, 3.0, { station = id })
      safeGrid:add("s:" .. id, p.x, p.y, 20.0)
    end
    local sp = Jobs.stationPos("cardshop")
    areaGrid:add("s:cardshop", sp.x, sp.y, 3.0, { shop = true })
  end
  return areaGrid, safeGrid
end

local nextFind, foundTarget = 0, nil
local function findTarget(pos)
  local now = GetGameTimer()
  -- own crab traps
  for i, t in ipairs(myTraps) do
    if Jobs.dist2d(pos, t.pos) < 2.0 then return { kind = "trap", i = i, text = T.trapPrompt } end
  end
  -- only the zones / stations whose area covers this spot (grid look-up instead of all of them)
  local area = grids()
  local near = {}
  area:each(pos.x, pos.y, function(e, d) if d <= e.r then near[#near + 1] = e.data end end)
  if #near == 0 then return nil end
  -- card shop
  for _, n in ipairs(near) do
    if n.shop and #(pos - Jobs.stationPos("cardshop")) < 2.5 then
      return { kind = "shop", text = T.shopPrompt:format(Config.AutoFarm.shop.label) }
    end
  end
  -- stations
  for _, n in ipairs(near) do
    local id = n.station
    if id and #(pos - Jobs.stationPos(id)) < 2.5 then
      return { kind = "station", id = id, text = T.stationPrompt:format(Config.Stations[id].label) }
    end
  end
  -- zones
  for _, n in ipairs(near) do
    local id = n.zone
    local z = id and Config.Zones[id]
    if z then
      if z.type == "area" then
        return { kind = "area", id = id, text = T.prompt:format(z.label), item = (z.loot and z.loot[1].item) }
      elseif z.type == "node" then
        local best, bd = nil, 2.2
        for i, spot in ipairs(Jobs.nodes(id)) do
          local s = spawned[id] and spawned[id][i]
          if not (regrow[id] and (regrow[id][i] or 0) > now) and s and not s.bad then
            local sp = spotPos(id, i, spot)
            local d = Jobs.dist2d(pos, sp)
            -- [nthn fix] also within reach up / down (not a prop on a ledge above the head or below a drop)
            local sz = (type(sp) == "vector3" and sp.z) or s.z
            if d < bd and (not sz or math.abs((pos.z - 1.0) - sz) < 2.5) then best, bd = i, d end
          end
        end
        if best then return { kind = "node", id = id, i = best, text = T.prompt:format(z.label), item = z.reward.item } end
        return { kind = "zone", id = id, item = z.reward and z.reward.item }
      elseif z.type == "trap" then
        return { kind = "zone", id = id, item = z.reward.item }
      end
    end
  end
  return nil
end

-- actions ------------------------------------------------------------------------------------------------------
local function waitAnswer()
  answer = nil
  local t = GetGameTimer() + 5000
  while answer == nil and GetGameTimer() < t do Wait(0) end
  return answer == "go"
end

--- run nthn_progress; `struggle` = the bar stops once and the player has to mash E
local function progress(opts, struggle)
  local p, st = promise.new(), {}
  local started = exports.nthn_progress:Start(opts, function(ok) st.done = true p:resolve(ok) end)
  if not started then return false end
  if struggle then
    CreateThread(function()
      Wait(math.floor(opts.duration * (0.35 + math.random() * 0.25)))
      if st.done then return end
      local n = 0
      exports.nthn_progress:Pause(("%s (%d/%d)"):format(struggle.text, n, struggle.presses))
      while n < struggle.presses and not st.done do
        if IsControlJustPressed(0, Config.Key) then
          n = n + 1
          exports.nthn_progress:Pause(("%s (%d/%d)"):format(struggle.text, n, struggle.presses))
        end
        Wait(0)
      end
      if not st.done then exports.nthn_progress:Resume() end
    end)
  end
  return Citizen.Await(p)
end

--- one gather; returns "ok", "denied" or "cancel". isAuto = auto-farm (slower, no E mashing)
local function doGather(target, isAuto)
  local z = Config.Zones[target.id]
  TriggerServerEvent("nthn_jobs:start", target.id, target.i, isAuto == true)
  if not waitAnswer() then return "denied" end
  local ped = PlayerPedId()
  if target.i then
    local spot = spotPos(target.id, target.i, Jobs.nodes(target.id)[target.i])
    TaskTurnPedToFaceCoord(ped, spot.x, spot.y, GetEntityCoords(ped).z, 500)
    Wait(500)
  end
  local ok = progress({
    label = z.label, duration = answerMs or z.ms, steps = z.steps, icon = "hand", theme = "default",
    anim = z.anim, prop = z.hand,
  }, not isAuto and z.struggle or nil)
  TriggerServerEvent(ok and "nthn_jobs:finish" or "nthn_jobs:cancel")
  return ok and "ok" or "cancel"
end

-- menus ---------------------------------------------------------------------------------------------------------
--- open an ESX context menu and wait for the pick (nil = closed). On a pick: mark it, close this menu, THEN
--- answer - answering first would let the caller open the next menu straight away, and the close that
--- follows would shut that new menu (its onClose answering "nothing chosen").
local function menuPick(elements)
  local chosen, picked = promise.new(), false
  ESX.OpenContext("right", elements, function(_, el)
    picked = true
    ESX.CloseContext()
    chosen:resolve(el.value)
  end, function() if not picked then picked = true chosen:resolve(nil) end end)
  return Citizen.Await(chosen)
end

-- card shop + rented farm truck -----------------------------------------------------------------------------------
local function doShop()
  local S, R = Config.AutoFarm.shop, Config.AutoFarm2.rent
  local info = promise.new()
  ESX.TriggerServerCallback("nthn_jobs:shopInfo", function(d) info:resolve(d or {}) end)
  local d = Citizen.Await(info)
  local elements = { { unselectable = true, icon = "fas fa-id-card", title = S.label, description = T.shopTitle } }
  for i, e in ipairs(S.items) do
    elements[#elements + 1] = {
      icon = "fas fa-robot", title = (items[e.item] and items[e.item].label) or e.item,
      description = ("$%s"):format(ESX.Math.GroupDigits(e.price)), value = "buy" .. i,
    }
  end
  if d.renting then
    elements[#elements + 1] = { icon = "fas fa-truck-pickup", title = T.rentReturn, value = "return" }
  else
    elements[#elements + 1] = {
      icon = "fas fa-truck-pickup", title = T.rentTitle:format(ESX.Math.GroupDigits(R.deposit)),
      description = T.rentDesc:format(R.fineDamaged, R.fineLost), value = "rent",
    }
  end
  if (d.cargo or 0) > 0 then
    elements[#elements + 1] = { icon = "fas fa-boxes-stacked", title = T.rentCargo:format(d.cargo), value = "cargo" }
  end
  local l1, l2 = hasCardN(1) and Jobs.fmtLeft(cardSeconds(1)) or "-", hasCardN(2) and Jobs.fmtLeft(cardSeconds(2)) or "-"
  elements[#elements + 1] = { icon = "fas fa-clock", title = T.cardLeft:format(l1), description = T.card2Left:format(l2), unselectable = true }
  local v = menuPick(elements)
  if not v then return end
  if v:sub(1, 3) == "buy" then TriggerServerEvent("nthn_jobs:buyCard", tonumber(v:sub(4)))
  elseif v == "rent" then TriggerServerEvent("nthn_jobs:rent")
  elseif v == "return" then TriggerServerEvent("nthn_jobs:returnRent")
  elseif v == "cargo" then TriggerServerEvent("nthn_jobs:takeCargo") end
end

-- auto-farm: walking + farming one zone (both cards) ---------------------------------------------------------------
--- nearest spot that is grown, has a prop on reachable ground, and isn't being skipped (couldn't reach it)
local function nearestReady(zoneId, pos, skip)
  local best, bd, now = nil, 1e9, GetGameTimer()
  for i, spot in ipairs(Jobs.nodes(zoneId)) do
    local s = spawned[zoneId] and spawned[zoneId][i]
    if s and not s.bad and not (regrow[zoneId] and (regrow[zoneId][i] or 0) > now)
      and not (skip[i] and skip[i] > now) and math.abs((s.z or pos.z) - pos.z) <= MAX_RISE + 2.0 then
      local d = Jobs.dist2d(pos, spotPos(zoneId, i, spot))
      if d < bd then best, bd = i, d end
    end
  end
  return best
end

local function stopPressed()
  if not autoStop and (IsControlJustPressed(0, 73) or IsDisabledControlJustPressed(0, 73)) then autoStop = true end
  return autoStop
end

--- wait `ms`, watching the stop key; true = stopped
local function waitOrStop(ms)
  local t = GetGameTimer() + ms
  while GetGameTimer() < t do
    if stopPressed() then return true end
    Wait(0)
  end
  return stopPressed()
end

--- walk to a point (`getPos()` is read again every frame, animals move). true = there, false = stopped,
--- nil = no way there (stuck 3 s / timeout)
local function walkTo(getPos, z, near)
  local ped = PlayerPedId()
  local p0 = getPos()
  local far = Jobs.dist2d(GetEntityCoords(ped), p0)
  -- long way (car parked on the road, the spot inside a building): jog, and allow time for the distance
  local speed = far > 25.0 and 2.0 or 1.0
  local timeout = math.max(Config.AutoFarm.walkTimeout, math.floor(far / speed * 1000 * 1.6) + 5000)
  TaskFollowNavMeshToCoord(ped, p0.x, p0.y, z, speed, timeout, near or 1.2, true, 0.0)
  local giveUp = GetGameTimer() + timeout
  local lastPos, lastMove = GetEntityCoords(ped), GetGameTimer()
  while GetGameTimer() < giveUp do
    if stopPressed() then ClearPedTasks(ped) return false end
    local p = GetEntityCoords(ped)
    if Jobs.dist2d(p, getPos()) < (near or 1.2) + 0.4 then ClearPedTasks(ped) return true end
    if #(p - lastPos) > 0.5 then
      lastPos, lastMove = p, GetGameTimer()
    elseif GetGameTimer() - lastMove > 3000 then
      break
    end
    Wait(0)
  end
  ClearPedTasks(ped)
  return nil
end

local function zoneItem(z) return z.reward and z.reward.item or (z.loot and z.loot[1].item) end

-- the car of a running queue: full bag -> car, car -> bag
local stashReply, unstashReply = nil, nil
RegisterNetEvent("nthn_jobs:stashed", function(_, n) stashReply = tonumber(n) or 0 end)
RegisterNetEvent("nthn_jobs:unstashed", function(n) unstashReply = tonumber(n) or 0 end)

local function serverReply(send, get)
  send()
  local t = GetGameTimer() + 5000
  while get() == nil and GetGameTimer() < t do Wait(50) end
  return get() or 0
end

--- walk to the car, put `item` in it; returns how many went in (nil = stopped / couldn't reach the car)
local function stashInCar(veh, item)
  local ok = walkTo(function() return GetEntityCoords(veh) end, GetEntityCoords(veh).z, 2.5)
  if ok == false then return nil end
  stashReply = nil
  local n = serverReply(function() TriggerServerEvent("nthn_jobs:stash", item) end, function() return stashReply end)
  Wait(800) -- inventory update
  return n
end

--- farm one zone until the target. opt = { veh = car of a queue (full bag goes there), margin = how far out
--- of the zone still counts }. Returns "done", "full", "carfull", "stop", "card", "zone", "dead"
local function farmZone(zoneId, target, opt)
  opt = opt or {}
  local z = Config.Zones[zoneId]
  local item = zoneItem(z)
  auto.item, auto.start, auto.target, auto.status = item, countOf(item), target, nil
  local skip = {}
  while true do
    local ped = PlayerPedId()
    panel(item)
    if not (auto.card == 2 and hasCardN(2) or auto.card == 1 and hasCard()) then return "card" end
    if IsEntityDead(ped) or IsPedInAnyVehicle(ped, false) then return "dead" end
    if (z.tool and countOf(z.tool) < 1) or (z.use and countOf(z.use) < 1) then return "need" end
    local pos = GetEntityCoords(ped)
    if Jobs.dist2d(pos, Jobs.zoneCenter(zoneId)) > z.radius + (opt.margin or 6.0) then return "zone" end
    if countOf(item) - auto.start >= auto.target then return "done" end
    if stopPressed() then return "stop" end
    local lim = items[item] and items[item].limit or -1
    if lim > 0 and countOf(item) >= lim then
      if not opt.veh then return "full" end
      -- bag full: put it in the car and carry on (the gathered count keeps counting what went in)
      auto.status = T.stashed:format(items[item].label, countOf(item))
      local n = stashInCar(opt.veh, item)
      if n == nil then return "stop" end
      if n <= 0 then return "carfull" end
      auto.start = auto.start - n
      auto.status = nil
      -- the car may be parked out on the road: walk back into the zone before carrying on
      local zc = Jobs.zoneCenter(zoneId)
      if walkTo(function() return zc end, zc.z, z.radius * 0.5) == false then return "stop" end
      goto continue
    end

    do
      local tgt
      if z.type == "node" then
        local i = nearestReady(zoneId, pos, skip) -- skipped spots are left out, so it goes on to the next one
        if not i then
          auto.status = T.autoWaiting
          panel(item)
          if waitOrStop(2000) then return "stop" end
          goto continue
        end
        auto.status = nil
        local s = spawned[zoneId][i]
        local reached = walkTo(function() return spotPos(zoneId, i, Jobs.nodes(zoneId)[i]) end, s.z or pos.z, 1.2)
        if reached == false then return "stop" end
        if reached == nil then skip[i] = GetGameTimer() + 300000 goto continue end -- unreachable: 5 min
        tgt = { id = zoneId, i = i }
      else
        tgt = { id = zoneId } -- fishing: stay and repeat
      end
      local res = doGather(tgt, true)
      if res == "cancel" then return "stop" end
      if res == "denied" then
        -- spot taken by someone else / regrowing: try another; a missing tool ends it
        if z.type ~= "node" then return "stop" end
        skip[tgt.i] = GetGameTimer() + 10000
        Wait(500)
      end
      Wait(600)
    end
    ::continue::
  end
end

local REASON = { done = "autoDone", stop = "autoStopped", card = "cardExpired", zone = "autoNoZone", dead = "autoStopped", carfull = "carFull",
  need = "autoNeed" }

-- card 1: farm the zone the player stands in
local function runAuto(zoneId, target)
  local z = Config.Zones[zoneId]
  auto = { title = z.label, card = hasCardN(1) and 1 or 2 }
  autoStop = false
  ESX.ShowNotification(T.autoStart:format(z.label), "success")
  local why = farmZone(zoneId, target)
  ClearPedTasks(PlayerPedId())
  auto, autoStop = nil, false
  panel(nil)
  if why == "full" then
    local item = zoneItem(z)
    ESX.ShowNotification(T.full:format(items[item] and items[item].label or item))
  else
    ESX.ShowNotification(T[REASON[why]] or T.autoStopped)
  end
end

local function chooseTarget(zoneId, list, ignoreRoom)
  local z = Config.Zones[zoneId]
  local item = zoneItem(z)
  local lim = items[item] and items[item].limit or -1
  local room = lim > 0 and math.max(0, lim - countOf(item)) or 999
  local elements = { { unselectable = true, icon = "fas fa-robot", title = z.label, description = T.autoChoose } }
  for _, t in ipairs(list or Config.AutoFarm.targets) do
    if t == "full" then
      elements[#elements + 1] = { icon = "fas fa-box", title = T.autoFull .. (lim > 0 and (" (" .. room .. ")") or ""), value = room }
    elseif ignoreRoom or t <= room then
      elements[#elements + 1] = { icon = "fas fa-hashtag", title = tostring(t), value = t }
    end
  end
  local n = menuPick(elements)
  if n and n > 0 then return n end
  if n == 0 then ESX.ShowNotification(T.full:format(items[item] and items[item].label or item), "error") end
  return nil
end

--- zone the player is standing in that auto-farm works for (node / area zones)
local function autoZoneAt(pos)
  local area = grids()
  local found
  area:each(pos.x, pos.y, function(e, d)
    local id = e.data and e.data.zone
    local z = id and Config.Zones[id]
    if not found and z and (z.type == "node" or z.type == "area") and d <= z.radius + 2.0 then found = id end
  end)
  return found
end

-- auto-farm card 2: driving ------------------------------------------------------------------------------------------
local A2 = Config.AutoFarm2
local NO_DRIVE <const> = { 59, 60, 61, 62, 63, 64, 71, 72, 75, 76 } -- steer / gas / brake / exit / handbrake

local function carOk(veh)
  return DoesEntityExist(veh) and not IsEntityDead(veh) and GetVehicleEngineHealth(veh) > 0.0
end

--- target speed: the car's own top speed (no cap) unless the config sets a number
local function driveSpeed(veh)
  if type(A2.driveSpeed) == "number" then return A2.driveSpeed end
  -- the estimate is the stock model's; tuned cars (nthn_handling) are faster, so aim for at least maxSpeedKmh
  local top = GetVehicleEstimatedMaxSpeed(veh) or 0.0
  return math.max(top, (A2.maxSpeedKmh or 300.0) / 3.6)
end

local function reissue(ped, veh, dest, within)
  local speed = driveSpeed(veh)
  SetDriverAbility(ped, 1.0)        -- best driving line
  SetDriverAggressiveness(ped, 1.0) -- keeps the speed up instead of dawdling
  TaskVehicleDriveToCoordLongrange(ped, veh, dest.x, dest.y, dest.z, speed, A2.driveStyle, within)
  SetDriveTaskMaxCruiseSpeed(ped, speed)
  SetDriveTaskCruiseSpeed(ped, speed)
end

--- things in front of the car (barrier arms, fences, cones, parked NPC cars) -> added to `pass`; the car then
--- drives through them on this client only (the map is not changed for anyone else)
local function scanAhead(veh, pass)
  -- three rays (left / middle / right of the bonnet), 8 m ahead, at bumper and at barrier-arm height
  for _, x in ipairs({ -0.9, 0.0, 0.9 }) do
    for _, z in ipairs({ 0.0, 0.6 }) do
      local from = GetOffsetFromEntityInWorldCoords(veh, x, 1.5, z)
      local to = GetOffsetFromEntityInWorldCoords(veh, x, 8.0, z)
      local h = StartExpensiveSynchronousShapeTestLosProbe(from.x, from.y, from.z, to.x, to.y, to.z, 2 | 16 | 256, veh, 7)
      local _, hit, _, _, ent = GetShapeTestResult(h)
      if hit == 1 and ent and ent ~= 0 and DoesEntityExist(ent) then
        local kind = GetEntityType(ent)
        if kind == 3 then
          pass[ent] = true
        elseif kind == 2 then
          local driver = GetPedInVehicleSeat(ent, -1)
          if driver == 0 or not IsPedAPlayer(driver) then pass[ent] = true end -- players' cars: ghost mode already
        end
      end
    end
  end
end

--- a road point near the car (a way round when the planned route is blocked)
local function detourPoint(veh)
  local p = GetOffsetFromEntityInWorldCoords(veh, 0.0, -12.0, 0.0)
  local ok, node = GetClosestVehicleNode(p.x, p.y, p.z, 0, 3.0, 0) -- 0 = main roads only
  if ok then return node end
  return nil
end

--- drive to a point (backing out / detour), driving through what was found in the way; up to `ms`
local function driveShort(ped, veh, to, pass, ms)
  TaskVehicleDriveToCoord(ped, veh, to.x, to.y, to.z, 10.0, 0, GetEntityModel(veh), A2.driveStyle, 4.0, true)
  local t = GetGameTimer() + ms
  while GetGameTimer() < t and Jobs.dist2d(GetEntityCoords(veh), to) > 5.0 do
    for i = 1, #NO_DRIVE do DisableControlAction(0, NO_DRIVE[i], true) end
    for ent in pairs(pass) do
      if DoesEntityExist(ent) then SetEntityNoCollisionEntity(veh, ent, true) SetEntityNoCollisionEntity(ent, veh, true) end
    end
    if stopPressed() then return false end
    Wait(0)
  end
  return true
end

--- drive to `dest` and stop within `within` m. true = there, false = stopped, nil = stuck (gave up), "gone"
local function driveTo(veh, dest, within, title, final)
  local ped = PlayerPedId()
  final = final or dest
  auto.status = T.driving:format(title)
  panel(nil)
  reissue(ped, veh, dest, within)
  local pass = {}
  local crumbs = {} -- points the car drove through at speed, every ~40 m (the way back out of a dead end)
  local tries, still, nextScan = 0, GetGameTimer(), 0
  local best, bestAt = Jobs.dist2d(GetEntityCoords(veh), dest), GetGameTimer()
  while true do
    for i = 1, #NO_DRIVE do DisableControlAction(0, NO_DRIVE[i], true) end
    -- drive through what was found in the way (every frame: the setting only lasts a frame)
    for ent in pairs(pass) do
      if DoesEntityExist(ent) then
        SetEntityNoCollisionEntity(veh, ent, true)
        SetEntityNoCollisionEntity(ent, veh, true)
      else
        pass[ent] = nil
      end
    end
    local now = GetGameTimer()
    if now >= nextScan then
      nextScan = now + 200
      scanAhead(veh, pass)
      local here = GetEntityCoords(veh)
      local last = crumbs[#crumbs]
      if GetEntitySpeed(veh) > 6.0 and (not last or #(here - last) > 40.0) then
        crumbs[#crumbs + 1] = here
        if #crumbs > 30 then table.remove(crumbs, 1) end
      end
      SetDriveTaskCruiseSpeed(ped, driveSpeed(veh)) -- keep aiming at full speed after slowing for traffic / a turn
    end
    if stopPressed() then
      TaskVehicleTempAction(ped, veh, 6, 2000) -- brake
      Wait(1500)
      ClearPedTasks(ped)
      return false
    end
    if not carOk(veh) or GetVehiclePedIsIn(ped, false) ~= veh then return "gone" end
    -- water: wheels going in -> brake and back out; sinking -> give up
    if IsEntityInWater(veh) then
      if GetEntitySubmergedLevel(veh) > 0.5 then ClearPedTasks(ped) return "water" end
      TaskVehicleTempAction(ped, veh, 6, 800)
      Wait(800)
      TaskVehicleTempAction(ped, veh, 3, 2500) -- brake + reverse
      Wait(2500)
      if IsEntityInWater(veh) and GetEntitySubmergedLevel(veh) > 0.3 then ClearPedTasks(ped) return "water" end
      reissue(ped, veh, dest, within)
      still, bestAt = GetGameTimer(), GetGameTimer()
    end
    local dist = Jobs.dist2d(GetEntityCoords(veh), dest)
    -- close to where we're going (60 m) but not getting any closer for 5 s: good enough, park and walk
    local nearFinal = Jobs.dist2d(GetEntityCoords(veh), final) <= 60.0 and now - bestAt > 5000
    if dist <= within or nearFinal then
      TaskVehicleTempAction(ped, veh, 6, 3000)
      local t = GetGameTimer() + 3000
      while GetEntitySpeed(veh) > 0.5 and GetGameTimer() < t do Wait(100) end
      ClearPedTasks(ped)
      return true
    end
    -- progress: getting closer to the destination (going round a corner is fine, circling isn't)
    if dist < best - 5.0 then best, bestAt = dist, now end
    if GetEntitySpeed(veh) > 1.0 or IsVehicleStoppedAtTrafficLights(veh) then still = now end
    local stuck = (now - still > A2.stuckSeconds * 1000) or (now - bestAt > 25000)
    if stuck then
      tries = tries + 1
      if tries > A2.stuckTries then ClearPedTasks(ped) return nil end
      ESX.ShowNotification(T.stuck:format(tries, A2.stuckTries))
      -- back off a bit, then go back the way it came (a crumb further back each try, out of the alley /
      -- dead end); no crumbs yet: the nearest main road
      TaskVehicleTempAction(ped, veh, tries % 2 == 0 and 14 or 13, 2500)
      Wait(2600)
      local back = #crumbs - tries
      local to = (back >= 1 and crumbs[back]) or detourPoint(veh)
      if to then
        if back >= 1 then for k = #crumbs, back, -1 do crumbs[k] = nil end end -- don't come back here
        if driveShort(ped, veh, to, pass, 20000) == false then ClearPedTasks(ped) return false end
      end
      reissue(ped, veh, dest, within)
      still, bestAt = GetGameTimer(), GetGameTimer()
      best = Jobs.dist2d(GetEntityCoords(veh), dest)
    end
    Wait(0)
  end
end

--- fasten / unfasten the seatbelt (esx_cruisecontrol); it only works once that script sees the player in the car
local function seatbelt(on)
  if GetResourceState("esx_cruisecontrol") ~= "started" then return end
  local t = GetGameTimer() + 2000
  repeat
    local ok, done = pcall(function() return exports.esx_cruisecontrol:SetSeatbelt(on) end)
    if not ok or done then return end
    Wait(100)
  until GetGameTimer() > t
end

local function getOut(veh)
  local ped = PlayerPedId()
  seatbelt(false)
  TriggerServerEvent("nthn_jobs:lockCar", false)
  TaskLeaveVehicle(ped, veh, 0)
  local t = GetGameTimer() + 5000
  while IsPedInAnyVehicle(ped, false) and GetGameTimer() < t do Wait(100) end
  TriggerServerEvent("nthn_jobs:lockCar", true)
  return not IsPedInAnyVehicle(ped, false)
end

--- walk back to the car and get in the driver seat. true = in, false = stopped, nil = couldn't
local function getIn(veh)
  local ped = PlayerPedId()
  if GetVehiclePedIsIn(ped, false) == veh then seatbelt(true) return true end
  local ok = walkTo(function() return GetEntityCoords(veh) end, GetEntityCoords(veh).z, 3.0)
  if ok == false then return false end
  TriggerServerEvent("nthn_jobs:lockCar", false)
  Wait(300)
  TaskEnterVehicle(ped, veh, 10000, -1, 2.0, 1, 0)
  local t = GetGameTimer() + 10000
  while GetVehiclePedIsIn(ped, false) ~= veh and GetGameTimer() < t do
    if stopPressed() then ClearPedTasks(ped) return false end
    Wait(100)
  end
  TriggerServerEvent("nthn_jobs:lockCar", true)
  if GetVehiclePedIsIn(ped, false) ~= veh then return nil end
  seatbelt(true)
  return true
end

-- auto-farm card 2: processing ------------------------------------------------------------------------------------
local function canMakeHere(r)
  for item, n in pairs(r.inputs) do if countOf(item) < n then return false end end
  if r.tool and countOf(r.tool) < 1 then return false end
  return true
end

--- one processing step at a station: "ok", "denied", "cancel"
local function processOnce(stationId, i)
  local r = Config.Stations[stationId].recipes[i]
  TriggerServerEvent("nthn_jobs:procStart", stationId, i)
  if not waitAnswer() then return "denied" end
  local ok = progress({ label = r.label, duration = r.ms or Config.ProcessMs, icon = "wrench", anim = { dict = "mini@repair", name = "fixing_a_ped" } })
  if not ok then TriggerServerEvent("nthn_jobs:cancel") return "cancel" end
  TriggerServerEvent("nthn_jobs:procFinish")
  Wait(700) -- inventory update
  return "ok"
end

--- nearest point a ped can actually stand on / walk to (not inside a wall or a building with a fake door)
local function walkable(p)
  local ok, c = GetSafeCoordForPed(p.x, p.y, p.z, true, 0)
  if ok and c then return c end
  return nil
end

--- walk to a processing station. If its spot can't be reached (behind a wall, inside a building that
--- can't be entered), the station moves to the nearest place that can, for everyone (server checks it).
--- "ok", "stop", "unreachable"
local function reachStation(stationId)
  local spos = Jobs.stationPos(stationId)
  local target = walkable(spos) or spos
  if walkTo(function() return target end, target.z, 1.0) == false then return "stop" end
  local here = GetEntityCoords(PlayerPedId())
  if Jobs.dist2d(here, spos) <= 4.0 and math.abs(here.z - spos.z) < 3.0 then return "ok" end
  if Jobs.dist2d(here, Config.Stations[stationId].pos) <= 25.0 then
    TriggerServerEvent("nthn_jobs:relocate", stationId, { x = here.x, y = here.y, z = here.z })
    local t = GetGameTimer() + 4000
    while GetGameTimer() < t do
      local now = Jobs.stationPos(stationId)
      if Jobs.dist2d(here, now) <= 2.0 then return "ok" end
      Wait(100)
    end
  end
  TriggerServerEvent("nthn_jobs:unreachable", stationId)
  ESX.ShowNotification(T.unreachable:format(Config.Stations[stationId].label), "error")
  return "unreachable"
end

--- take what the car carries, process everything possible, repeat while the car still has something.
--- Returns "done" or "stop"
--- what to buy so the recipes of this station can run with what the player carries: { [item] = count }.
--- `sold` = items the shops sell (supplies); the other inputs must already be there.
local function stationNeeds(st, sold)
  local need = {}
  for _, r in ipairs(st.recipes) do
    local batches = math.huge
    for item, n in pairs(r.inputs) do
      if not sold[item] then batches = math.min(batches, math.floor(countOf(item) / n)) end
    end
    if batches ~= math.huge and batches > 0 then
      for item, n in pairs(r.inputs) do
        if sold[item] then
          local short = batches * n - countOf(item)
          if short > 0 then need[item] = math.max(need[item] or 0, short) end
        end
      end
      if r.tool and countOf(r.tool) < 1 then need[r.tool] = 1 end
    end
  end
  return need
end

local supplyCache = nil
local function supplyData()
  if supplyCache then return supplyCache end
  local p = promise.new()
  ESX.TriggerServerCallback("nthn_jobs:supplyData", function(d) p:resolve(d or { shops = {}, atms = {} }) end)
  supplyCache = Citizen.Await(p)
  return supplyCache
end

local function soldItems()
  local sold = {}
  for _, shop in ipairs(supplyData().shops) do
    for item in pairs(shop.items) do sold[item] = true end
  end
  return sold
end

local function processAll(stationId, veh)
  local st = Config.Stations[stationId]
  auto.item, auto.target = nil, 0
  for _ = 1, 20 do
    -- car -> bag
    local okCar = walkTo(function() return GetEntityCoords(veh) end, GetEntityCoords(veh).z, 2.5)
    if okCar == false then return "stop" end
    unstashReply = nil
    local moved = serverReply(function() TriggerServerEvent("nthn_jobs:unstash") end, function() return unstashReply end)
    Wait(800)
    -- bag -> products
    local reach = reachStation(stationId)
    if reach == "stop" then return "stop" end
    if reach == "unreachable" then return "done" end -- skip this step, go on with the queue
    local made = 0
    local denied = {}
    local again = true
    while again do
      again = false
      for i, r in ipairs(st.recipes) do
        while not denied[i] and canMakeHere(r) do
          auto.status = T.processing:format(st.label) .. " · " .. r.label
          panel(nil)
          local res = processOnce(stationId, i)
          if res == "cancel" or stopPressed() then return "stop" end
          if res == "denied" then denied[i] = true break end
          made, again = made + 1, true
        end
      end
    end
    -- something blocked only by a missing bottle / can / knife: go and buy it, then come back
    local need = stationNeeds(st, soldItems())
    if next(need) then return "need", need end
    if moved == 0 then return "done" end -- the car is empty (or nothing came out): finished here
    if made == 0 then return "done" end  -- what came out of the car can't be processed here
  end
  return "done"
end

--- where the car parks for a zone / station: the road point nearest the destination (the AI can't find its
--- way into buildings / fenced yards; the rest is done on foot)
--- is there water over this point (sea / lake / river surface above the ground)?
local function wet(p)
  local ok, h = GetWaterHeight(p.x, p.y, p.z + 2.0)
  return ok and h > p.z - 0.5
end

--- always a road point, never the marker itself (markers can be on a pier / inside a building / by the water):
--- main roads within 250 m first, then any road within 250 m, then the nearest road at any distance. Points
--- under water are skipped.
local function parkPoint(id, dest)
  for _, pass in ipairs({ { type = 0, max = 250.0 }, { type = 1, max = 250.0 }, { type = 1, max = 1e9 } }) do
    for n = 1, 12 do
      local ok, node = GetNthClosestVehicleNode(dest.x, dest.y, dest.z, n, pass.type, 3.0, 0)
      if not ok or not node then break end
      if Jobs.dist2d(node, dest) > pass.max then break end
      if not wet(node) then return node, 8.0 end
    end
  end
  return nil
end

-- auto-farm card 2: the queue -----------------------------------------------------------------------------------
local function stepLabel(s)
  if s.zone then return ("%s %d"):format(Config.Zones[s.zone].label, s.target) end
  return T.stepProcess:format(Config.Stations[s.station].label)
end

local startOk = nil
RegisterNetEvent("nthn_jobs:auto2ok", function(ok) startOk = ok == true end)

local function protect(on, veh)
  local ped = PlayerPedId()
  -- ghost: others drive / walk through, can't ram or push. The safe-zone thread applies it (it also keeps it
  -- on inside safe zones), so ending the queue never switches off a safe zone's ghost.
  ghostAuto = on
  if on then SetLocalPlayerAsGhost(true) end
  SetPedCanBeDraggedOut(ped, not on)
  SetPedConfigFlag(ped, 32, not on) -- not thrown through the windscreen
  if veh and DoesEntityExist(veh) then SetVehicleTyresCanBurst(veh, not on) end
end

--- get in, check the car, drive to the road next to `final`, get out. true or a reason ("stop", "gone", ...)
local function travel(veh, final, name)
  local dest, within = parkPoint(name, final)
  if not dest then return "noroad" end
  local inCar = getIn(veh)
  if inCar == false then return "stop" end
  if inCar == nil then return "gone" end
  if GetVehicleEngineHealth(veh) < A2.minEngine then return "damaged" end
  -- (electric cars have no tank and read 0)
  if GetVehicleHandlingFloat(veh, "CHandlingData", "fPetrolTankVolume") > 0.0 and GetVehicleFuelLevel(veh) < A2.minFuel then return "fuel" end
  local d = driveTo(veh, dest, within, name, final)
  if d == false then return "stop" end
  if d == "gone" or d == "water" then return d end
  if d == nil then return "stuck" end
  if not getOut(veh) then return "stop" end
  return true
end

local supplyAnswer = nil
RegisterNetEvent("nthn_jobs:supplyReply", function(ok, why) supplyAnswer = { ok = ok == true, why = why } end)

local function cashNow()
  for _, a in ipairs(ESX.PlayerData.accounts or {}) do
    if a.name == "money" then return a.money or 0 end
  end
  return 0
end

--- index of the nearest entry of a list of { pos = ... }
local function nearestOf(list, pos)
  local best, bd
  for i, e in ipairs(list) do
    local p = e.pos
    local d = #(pos - vector3(p.x, p.y, p.z))
    if not bd or d < bd then best, bd = i, d end
  end
  return best
end

--- drive to a place, walk to the nearest standable point next to it. true or a reason
local function goOnFoot(veh, pos, name)
  local t = travel(veh, pos, name)
  if t ~= true then return t end
  local spot = walkable(pos) or pos
  if walkTo(function() return spot end, spot.z, 1.0) == false then return "stop" end
  return true
end

local function askServer(send)
  supplyAnswer = nil
  send()
  local t = GetGameTimer() + 5000
  while not supplyAnswer and GetGameTimer() < t do Wait(50) end
  return supplyAnswer or { ok = false, why = "timeout" }
end

--- buy everything in `need` ({ [item] = count }) at the nearest shops, withdrawing cash at an ATM first
--- when there isn't enough. true, or a reason that ends the queue
local function fetchSupplies(veh, need)
  local data = supplyData()
  for item, n in pairs(need) do
    local label = (items[item] and items[item].label) or item
    -- shops that sell it, nearest first
    local selling = {}
    for i, shop in ipairs(data.shops) do
      if shop.items[item] then selling[#selling + 1] = { i = i, pos = shop.pos, price = shop.items[item] } end
    end
    if #selling == 0 then ESX.ShowNotification(T.noShopFor:format(label), "error") return "noshop" end
    local pick = selling[nearestOf(selling, GetEntityCoords(PlayerPedId()))]
    local cost = pick.price * n
    -- not enough cash: the nearest ATM / bank first
    if cashNow() < cost then
      local amount = math.ceil((cost - cashNow()) * 1.1) + 50
      auto.status = T.goAtm:format(ESX.Math.GroupDigits(amount))
      panel(nil)
      local atms = {}
      for _, p in ipairs(data.atms) do atms[#atms + 1] = { pos = p } end
      local ai = nearestOf(atms, GetEntityCoords(PlayerPedId()))
      local atm = ai and atms[ai].pos
      if not atm then ESX.ShowNotification(T.noMoneyFor:format(label), "error") return "money" end
      local g = goOnFoot(veh, vector3(atm.x, atm.y, atm.z), "ATM")
      if g ~= true then return g end
      auto.status = "กด E ที่ธนาคารหรือ ATM แล้วถอนเงินสำหรับซื้ออุปกรณ์"
      panel(nil)
      ESX.ShowNotification(auto.status, "info")
      while cashNow() < cost do
        if waitOrStop(250) then return "stop" end
      end
    end
    auto.status = T.goBuy:format(label, n)
    panel(nil)
    local g = goOnFoot(veh, vector3(pick.pos.x, pick.pos.y, pick.pos.z), label)
    if g ~= true then return g end
    local b = askServer(function() TriggerServerEvent("nthn_jobs:buySupply", pick.i, item, n) end)
    if not b.ok then
      ESX.ShowNotification((b.why == "money" and T.noMoneyFor or T.buyFailed):format(label), "error")
      return b.why == "money" and "money" or "buyfail"
    end
    Wait(800) -- inventory update
  end
  auto.status = nil
  return true
end

local function runQueue(steps, veh)
  startOk = nil
  serverReply(function() TriggerServerEvent("nthn_jobs:auto2", VehToNet(veh)) end, function() return startOk end)
  if not startOk then return ESX.ShowNotification(T.noCard, "error") end
  auto = { card = 2, title = "", next = nil }
  autoStop = false
  protect(true, veh)
  ESX.ShowNotification(T.protectOn, "success")
  local why = "queue"
  for n, s in ipairs(steps) do
    auto.title = ("%d/%d %s"):format(n, #steps, stepLabel(s))
    auto.next = steps[n + 1] and stepLabel(steps[n + 1]) or T.autoNextEnd
    auto.item, auto.target, auto.status = nil, s.target or 0, nil
    if s.zone then auto.item, auto.start = zoneItem(Config.Zones[s.zone]), countOf(zoneItem(Config.Zones[s.zone])) end
    if not hasCardN(2) then why = "card" break end
    local res
    if s.zone then
      local z = Config.Zones[s.zone]
      local item = zoneItem(z)
      local remaining = s.target
      for _ = 1, 4 do
        -- tool / bait first (bought on the way if missing or used up)
        local need = {}
        if z.tool and countOf(z.tool) < 1 then need[z.tool] = 1 end
        if z.use then
          local lim = items[z.use] and items[z.use].limit or 50
          local want = math.min(remaining, lim > 0 and lim or remaining) - countOf(z.use)
          if want > 0 then need[z.use] = want end
        end
        if next(need) then
          local f = fetchSupplies(veh, need)
          if f ~= true then res = f break end
        end
        local t = travel(veh, Jobs.zoneCenter(s.zone), z.label)
        if t ~= true then res = t break end
        -- walk into the zone first (the car stops on the road)
        local zc = Jobs.zoneCenter(s.zone)
        if walkTo(function() return zc end, zc.z, z.radius * 0.5) == false then res = "stop" break end
        auto.status = nil
        res = farmZone(s.zone, remaining, { veh = veh, margin = 15.0 })
        remaining = remaining - math.max(0, countOf(item) - auto.start)
        if res ~= "need" then break end
        if remaining <= 0 then res = "done" break end
      end
      if res == "carfull" then ESX.ShowNotification(T.carFull) res = "done" end
      if res == "zone" then res = "done" end
    else
      local st = Config.Stations[s.station]
      for _ = 1, 3 do
        local t = travel(veh, Jobs.stationPos(s.station), st.label)
        if t ~= true then res = t break end
        local need
        res, need = processAll(s.station, veh)
        if res ~= "need" then break end
        local f = fetchSupplies(veh, need)
        if f ~= true then res = f break end
      end
      if res == "need" then res = "done" end -- bought twice and still short: go on with the queue
    end
    if res ~= "done" then why = res break end
  end
  if why == "queue" then getIn(veh) end -- end in the car
  if why == "water" then
    -- don't leave the player sitting in a sinking car
    TriggerServerEvent("nthn_jobs:lockCar", false)
    TaskLeaveVehicle(PlayerPedId(), veh, 16)
  end
  protect(false, veh)
  TriggerServerEvent("nthn_jobs:auto2", nil)
  ClearPedTasks(PlayerPedId())
  auto, autoStop = nil, false
  panel(nil)
  local msg = ({ queue = T.queueDone, stuck = T.stuckGiveUp, gone = T.carGone, damaged = T.carDamaged, fuel = T.lowFuel,
    water = T.carWater, noroad = T.noRoad, money = T.autoStopped, noshop = T.autoStopped, buyfail = T.autoStopped })[why] or T[REASON[why] or "autoStopped"]
  ESX.ShowNotification(msg or T.autoStopped, why == "queue" and "success" or nil)
end

--- queue editor: returns the steps, or nil when closed
local function buildQueue()
  local steps = {}
  while true do
    local el = { { unselectable = true, icon = "fas fa-list-ol", title = T.queueTitle:format(#steps, A2.maxSteps) } }
    if #steps == 0 then el[#el + 1] = { unselectable = true, title = T.queueEmpty } end
    for n, s in ipairs(steps) do el[#el + 1] = { unselectable = true, icon = "fas fa-angle-right", title = ("%d. %s"):format(n, stepLabel(s)) } end
    if #steps < A2.maxSteps then
      el[#el + 1] = { icon = "fas fa-seedling", title = T.queueAddZone, value = "zone" }
      el[#el + 1] = { icon = "fas fa-industry", title = T.queueAddStation, value = "station" }
    end
    if #steps > 0 then
      el[#el + 1] = { icon = "fas fa-trash", title = T.queueRemove, value = "remove" }
      el[#el + 1] = { icon = "fas fa-play", title = T.queueStart, value = "start" }
    end
    local v = menuPick(el)
    if not v then return nil end
    if v == "start" then return steps end
    if v == "remove" then steps[#steps] = nil end
    if v == "zone" then
      local list = { { unselectable = true, icon = "fas fa-seedling", title = T.queueAddZone } }
      local ids = {}
      for id, z in pairs(Config.Zones) do if z.type == "node" or z.type == "area" then ids[#ids + 1] = id end end
      table.sort(ids, function(a, b) return Config.Zones[a].label < Config.Zones[b].label end)
      for _, id in ipairs(ids) do list[#list + 1] = { icon = "fas fa-location-dot", title = Config.Zones[id].label, value = id } end
      local id = menuPick(list)
      local n = id and chooseTarget(id, A2.targets, true)
      if n then steps[#steps + 1] = { zone = id, target = n } end
    elseif v == "station" then
      local list = { { unselectable = true, icon = "fas fa-industry", title = T.queueAddStation } }
      for id, st in pairs(Config.Stations) do list[#list + 1] = { icon = "fas fa-gears", title = st.label, value = id } end
      local id = menuPick(list)
      if id then steps[#steps + 1] = { station = id } end
    end
  end
end

-- G: start / stop ------------------------------------------------------------------------------------------------
RegisterCommand("+nthn_autofarm", function()
  if auto then autoStop = true return end
  if busy then return end
  local ped = PlayerPedId()
  if IsEntityDead(ped) then return end
  local inCar = IsPedInAnyVehicle(ped, false)
  local zoneId = not inCar and autoZoneAt(GetEntityCoords(ped)) or nil
  if not hasCard() then
    if zoneId then ESX.ShowNotification(T.noCard, "error") end
    return
  end
  local queueOk = hasCardN(2) and Config.AutoFarm2.queueEnabled
  if not queueOk and not zoneId then return end
  busy = true
  prompt(nil)
  CreateThread(function()
    local mode = "here"
    if queueOk then
      local el = { { unselectable = true, icon = "fas fa-robot", title = T.modeTitle } }
      if zoneId then el[#el + 1] = { icon = "fas fa-location-dot", title = T.modeHere, value = "here" } end
      el[#el + 1] = { icon = "fas fa-route", title = T.modeQueue, value = "queue" }
      mode = menuPick(el)
    end
    if mode == "here" and zoneId then
      local target = chooseTarget(zoneId)
      if target then runAuto(zoneId, target) end
    elseif mode == "queue" then
      local steps = buildQueue()
      if steps and #steps > 0 then
        local p = PlayerPedId()
        local veh = GetVehiclePedIsIn(p, false)
        if veh == 0 or GetPedInVehicleSeat(veh, -1) ~= p then
          ESX.ShowNotification(T.queueNeedCar, "error")
        else
          runQueue(steps, veh)
        end
      end
    end
    busy = false
    nextFind, foundTarget = 0, nil
  end)
end, false)
RegisterCommand("-nthn_autofarm", function() end, false)
RegisterKeyMapping("+nthn_autofarm", "ออโต้ฟาร์ม (บัตรออโต้ฟาร์ม)", "keyboard", Config.AutoFarm.key)

local function doTrap(target)
  local t = myTraps[target.i]
  local z = Config.Zones[t.zone]
  TriggerServerEvent("nthn_jobs:trapStart", target.i)
  if not waitAnswer() then return end
  local ok = progress({ label = "กู้ลอบ", duration = z.ms, icon = "box", anim = z.anim })
  TriggerServerEvent(ok and "nthn_jobs:trapFinish" or "nthn_jobs:cancel")
end

local function firstOutput(r)
  for item in pairs(r.outputs or {}) do return item end
  if r.random then return r.random[1].item end
  if r.extra then return r.extra[1].item end
end

local function doStation(stationId)
  local st = Config.Stations[stationId]
  local elements = { { unselectable = true, icon = "fas fa-industry", title = st.label, description = T.chooseRecipe } }
  for i, r in ipairs(st.recipes) do
    local parts = {}
    for item, n in pairs(r.inputs) do parts[#parts + 1] = ("%s x%d"):format((items[item] and items[item].label) or item, n) end
    elements[#elements + 1] = { icon = "fas fa-gears", title = r.label, description = table.concat(parts, " + "), value = i }
  end
  -- resolve before closing: CloseContext runs the onClose callback, which would answer "nothing chosen" first
  local chosen, picked = promise.new(), false
  ESX.OpenContext("right", elements, function(menu, el)
    picked = true
    ESX.CloseContext()
    chosen:resolve(el.value)
  end, function() if not picked then picked = true chosen:resolve(nil) end end)
  local i = Citizen.Await(chosen)
  if not i then return end
  local r = st.recipes[i]
  -- keep going until the inputs run out, the bag is full or the player presses X
  while true do
    TriggerServerEvent("nthn_jobs:procStart", stationId, i)
    if not waitAnswer() then break end
    panel(firstOutput(r), r.label)
    local ok = progress({ label = r.label, duration = r.ms or Config.ProcessMs, icon = "wrench", anim = { dict = "mini@repair", name = "fixing_a_ped" } })
    if not ok then TriggerServerEvent("nthn_jobs:cancel") break end
    TriggerServerEvent("nthn_jobs:procFinish")
    Wait(300)
  end
end

-- main loop: prompt + E + status panel ----------------------------------------------------------------------
CreateThread(function()
  -- [nthn fix] performance: ped / vehicle / dead checks and the prompt text are worked out on the search step
  -- (4 times a second); next to a spot only the E key is read every frame
  local shown, onFoot = nil, false
  while true do
    local sleep = 500
    if not busy then
      local now = GetGameTimer()
      if now >= nextFind then
        local ped = PlayerPedId()
        onFoot = not IsPedInAnyVehicle(ped, false) and not IsEntityDead(ped)
        if onFoot then
          local pos = GetEntityCoords(ped)
          foundTarget = findTarget(pos)
          if foundTarget then
            nextFind = now + 250
            -- card holders standing in a farm zone also see the auto-farm key
            local text = foundTarget.text
            local tz = foundTarget.id and Config.Zones[foundTarget.id]
            if tz and (tz.type == "node" or tz.type == "area") and hasCard() then
              text = text and (text .. "  |  " .. T.autoPrompt) or T.autoPrompt
            end
            shown = text
          else
            -- nothing here: sleep until we could have reached the nearest zone / station
            nextFind = now + NthnSleep(grids():clearance(pos.x, pos.y), GetEntitySpeed(ped), 250, 3000)
            shown = nil
          end
        else
          foundTarget, shown = nil, nil
          nextFind = now + 500 -- in a vehicle / dead: look again soon
        end
      end
      local target = onFoot and foundTarget
      if target then
        sleep = target.text and 0 or 250
        prompt(shown)
        if target.item and target.item ~= panelItem then panel(target.item) end
        if target.text and IsControlJustPressed(0, Config.Key) then
          busy = true
          prompt(nil)
          if target.kind == "node" or target.kind == "area" then doGather(target)
          elseif target.kind == "trap" then doTrap(target)
          elseif target.kind == "station" then doStation(target.id)
          elseif target.kind == "shop" then doShop() end
          busy = false
          nextFind, foundTarget = 0, nil
          Wait(250)
        end
      else
        prompt(nil)
        if panelItem then panel(nil) end
      end
    end
    Wait(sleep)
  end
end)

-- keep the count on the panel fresh
CreateThread(function()
  while true do
    Wait(700)
    if panelItem then panel(panelItem) end
  end
end)

-- safe zones: no attacking, and players / their vehicles pass through each other (ghost) -------------------
-- (the zone check runs twice a second; every frame only while holding a weapon inside -
--  bare-hand hits are already cancelled by the server, so unarmed costs nothing)
local NO_ATTACK <const> = { 24, 25, 140, 141, 142, 257, 263, 264 }
CreateThread(function()
  local inside, nextCheck, armed, ghosted = false, 0, false, false
  while true do
    local t = GetGameTimer()
    if t >= nextCheck then
      local ped = PlayerPedId()
      local pos = GetEntityCoords(ped)
      local _, safe = grids()
      local now = safe:nearest(pos.x, pos.y) ~= nil
      -- inside: check twice a second; outside: sleep until the nearest safe zone could be reached
      nextCheck = t + (now and 500 or NthnSleep(safe:clearance(pos.x, pos.y), GetEntitySpeed(ped), 250, 3000))
      if now ~= inside then
        inside = now
        SendNUIMessage({ action = "safe", show = now, text = T.safeZone })
      end
      local wantGhost = now or ghostAuto
      if wantGhost ~= ghosted then
        ghosted = wantGhost
        SetLocalPlayerAsGhost(wantGhost)
      end
      armed = inside and GetSelectedPedWeapon(ped) ~= `WEAPON_UNARMED`
    end
    if armed then
      DisablePlayerFiring(PlayerId(), true)
      for i = 1, #NO_ATTACK do DisableControlAction(0, NO_ATTACK[i], true) end
      Wait(0)
    else
      Wait(inside and 250 or math.max(250, math.min(1000, nextCheck - GetGameTimer())))
    end
  end
end)

AddEventHandler("onResourceStop", function(res)
  if res ~= GetCurrentResourceName() then return end
  autoStop = true
  ghostAuto = false
  SetPedCanBeDraggedOut(PlayerPedId(), true)
  SetPedConfigFlag(PlayerPedId(), 32, true)
  pcall(function() exports.nthn_progress:Cancel() end)
  ClearPedTasks(PlayerPedId())
  clearAll()
  for _, e in ipairs(trapProps) do if DoesEntityExist(e) then DeleteEntity(e) end end
  for _, b in ipairs(blips) do RemoveBlip(b) end
  SetLocalPlayerAsGhost(false)
  if shownText then ESX.HideUI() end
end)

-- [nthn] /jobscan (admin): visit each node zone, test a 2 m grid over it and keep open spots (openSpot: no
-- building / roof / wall / object / water / steep ground), spread out evenly. The server saves them and every
-- player then uses them instead of the spiral. The admin is brought back to where the scan started.
local function scanZone(zid)
  local z = Config.Zones[zid]
  local c = Jobs.zoneCenter(zid)
  local ped = PlayerPedId()
  SetEntityCoords(ped, c.x, c.y, c.z + 1.0, false, false, false, false)
  FreezeEntityPosition(ped, true)
  RequestCollisionAtCoord(c.x, c.y, c.z)
  local t = GetGameTimer() + 5000
  while not HasCollisionLoadedAroundEntity(ped) and GetGameTimer() < t do Wait(0) end
  Wait(2500) -- map objects (sheds, fences, piers) stream in after the ground

  local r, cand, why = z.radius, {}, {}
  local clear, step, n = clearRadius(z), 2.0, 0
  for dx = -r, r, step do
    for dy = -r, r, step do
      if dx * dx + dy * dy <= r * r then
        local x, y = c.x + dx, c.y + dy
        RequestCollisionAtCoord(x, y, c.z)
        local gz, bad = openSpot(x, y, c.z, clear, ped)
        if gz then cand[#cand + 1] = vec3(x, y, gz) else why[bad] = (why[bad] or 0) + 1 end
        n = n + 1
        if n % 25 == 0 then Wait(0) end
      end
    end
  end

  -- spread: keep spots at least `gap` apart, nearest to the centre first; loosen the gap if too few fit
  table.sort(cand, function(a, b) return Jobs.dist2d(a, c) < Jobs.dist2d(b, c) end)
  local pick = {}
  local gap = math.max(clear * 2.0 + 1.0, math.sqrt(math.pi * r * r / z.count) * 0.8)
  while gap >= clear * 2.0 do
    pick = {}
    for _, p in ipairs(cand) do
      local ok = true
      for _, q in ipairs(pick) do if Jobs.dist2d(p, q) < gap then ok = false break end end
      if ok then pick[#pick + 1] = p if #pick >= z.count then break end end
    end
    if #pick >= z.count then break end
    gap = gap * 0.8
  end
  return pick, #cand, why
end

RegisterNetEvent("nthn_jobs:scan", function(list)
  if scanning or type(list) ~= "table" then return end
  scanning = true
  clearAll()
  local ped = PlayerPedId()
  local back, heading = GetEntityCoords(ped), GetEntityHeading(ped)
  local lines = {}
  for k, zid in ipairs(list) do
    local z = Config.Zones[zid]
    if z then
      ESX.ShowNotification(("สแกนจุดงาน %d/%d: %s"):format(k, #list, z.label), "info")
      local pick, open, why = scanZone(zid)
      TriggerServerEvent("nthn_jobs:scanResult", zid, pick)
      local reasons = {}
      for w, c in pairs(why) do reasons[#reasons + 1] = w .. "=" .. c end
      lines[#lines + 1] = ("%s (%s): ใช้ได้ %d/%d จุด | ที่โล่ง %d | ตัดทิ้ง %s"):format(
        zid, z.label, #pick, z.count, open, table.concat(reasons, " "))
      print("[nthn_jobs scan] " .. lines[#lines])
    end
  end
  SetEntityCoords(ped, back.x, back.y, back.z, false, false, false, false)
  SetEntityHeading(ped, heading)
  FreezeEntityPosition(ped, false)
  scanning = false
  ESX.ShowNotification(("สแกนเสร็จ %d โซน (ดูผลใน F8)"):format(#lines), "success")
end)
