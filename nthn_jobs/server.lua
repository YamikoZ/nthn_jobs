-- nthn_jobs server: decides everything. The client asks to start an action, the server checks the place,
-- tools, bag space and the spot, then checks the time again when the client says it finished.

-- character name (esx_identity) for logs / messages, the FiveM account name only before the character is loaded
local function charName(id)
  local x = ESX and ESX.GetPlayerFromId(id)
  local n = x and x.getName and x.getName()
  if type(n) == "string" and n ~= "" then return n end
  return GetPlayerName(id) or ("ID " .. tostring(id))
end

local T = Config.Text
local sessions = {}  -- src -> { kind = "node"|"area"|"trap"|"proc", ..., started, ms }
local regrow = {}    -- zoneId -> { [index] = os.time() it is back }
local traps = {}     -- src -> { { pos, ready } ... }

-- items ---------------------------------------------------------------------------------------------------
CreateThread(function()
  ESX.AddItems(Config.Items)
end)

local function label(item)
  local it = ESX.Items and ESX.Items[item]
  return it and it.label or item
end

local function count(x, item)
  local it = x.getInventoryItem(item)
  return it and it.count or 0
end

-- moved zones / stations (admins, /jobzone /jobstation), kept in resource KVP --------------------------------
local function loadOverrides()
  local raw = GetResourceKvpString("overrides")
  local data = raw and json.decode(raw) or {}
  for _, kind in ipairs({ "zones", "stations" }) do
    for id, p in pairs(data[kind] or {}) do Jobs.overrides[kind][id] = vec3(p.x, p.y, p.z) end
  end
  for id, list in pairs(data.spots or {}) do
    local out = {}
    for i, p in ipairs(list) do out[i] = vec3(p.x, p.y, p.z) end
    Jobs.overrides.spots[id] = out
  end
end
loadOverrides()

local function packOverrides()
  local out = { zones = {}, stations = {}, spots = {} }
  for _, kind in ipairs({ "zones", "stations" }) do
    for id, p in pairs(Jobs.overrides[kind]) do out[kind][id] = { x = p.x, y = p.y, z = p.z } end
  end
  for id, list in pairs(Jobs.overrides.spots) do
    local l = {}
    for i, p in ipairs(list) do l[i] = { x = p.x, y = p.y, z = p.z } end
    out.spots[id] = l
  end
  return out
end

local function saveOverrides()
  SetResourceKvp("overrides", json.encode(packOverrides()))
end

local function regrowLeft()
  local now, out = os.time(), {}
  for id, list in pairs(regrow) do
    for i, t in pairs(list) do
      if t > now then out[id] = out[id] or {}; out[id][tostring(i)] = t - now end
    end
  end
  return out
end

--- label + carry limit of every item a zone gives or a recipe makes (for the status panel)
local function itemInfo()
  local names = {}
  for _, z in pairs(Config.Zones) do
    if z.reward then names[z.reward.item] = true end
    for _, l in ipairs(z.loot or {}) do names[l.item] = true end
  end
  for _, st in pairs(Config.Stations) do
    for _, r in ipairs(st.recipes) do
      for item in pairs(r.outputs or {}) do names[item] = true end
      for _, l in ipairs(r.random or {}) do names[l.item] = true end
      for _, l in ipairs(r.extra or {}) do names[l.item] = true end
    end
  end
  local out = {}
  for name in pairs(names) do
    local it = ESX.Items and ESX.Items[name]
    out[name] = { label = it and it.label or name, limit = it and tonumber(it.limit) or -1 }
  end
  return out
end

-- auto-farm cards, kept per character in resource KVP: "card1:<identifier>" / "card2:<identifier>"
-- = expiry os.time or "perm". Card 2 (VIP) also counts as a card 1.
local AF = Config.AutoFarm
local AF2 = Config.AutoFarm2

--- seconds left on card `n` (1 or 2): -1 = forever, 0 = none / expired
local function cardLeft(x, n)
  if not x then return 0 end
  local v = GetResourceKvpString(("card%d:%s"):format(n or 1, x.identifier))
  if not v then return 0 end
  if v == "perm" then return -1 end
  return math.max(0, (tonumber(v) or 0) - os.time())
end

local function hasCard(x, n)
  if cardLeft(x, 2) ~= 0 then return true end -- VIP covers both
  return n == 1 and cardLeft(x, 1) ~= 0
end

local function sendCard(src, x)
  x = x or ESX.GetPlayerFromId(src)
  TriggerClientEvent("nthn_jobs:card", src, cardLeft(x, 1), cardLeft(x, 2))
end

local function registerCards(list, n, txtOn, txtPerm)
  for item, secs in pairs(list) do
    ESX.RegisterUsableItem(item, function(src)
      local x = ESX.GetPlayerFromId(src)
      if not x then return end
      local key, left = ("card%d:%s"):format(n, x.identifier), cardLeft(x, n)
      if left < 0 then return x.showNotification(txtPerm, "error") end
      x.removeInventoryItem(item, 1)
      if secs < 0 then
        SetResourceKvp(key, "perm")
      else
        SetResourceKvp(key, tostring(os.time() + left + secs)) -- extends a card that is still running
      end
      x.showNotification(txtOn:format(Jobs.fmtLeft(cardLeft(x, n))), "success")
      sendCard(src, x)
    end)
  end
end
registerCards(AF.cards, 1, T.cardOn, T.cardPerm)
registerCards(AF2.cards, 2, T.card2On, T.card2Perm)

RegisterCommand("farmcard", function(src)
  if src == 0 then return end
  local x = ESX.GetPlayerFromId(src)
  if not x then return end
  local l1, l2 = cardLeft(x, 1), cardLeft(x, 2)
  if l1 == 0 and l2 == 0 then x.showNotification(T.cardNone) end
  if l1 ~= 0 then x.showNotification(T.cardLeft:format(Jobs.fmtLeft(l1))) end
  if l2 ~= 0 then x.showNotification(T.card2Left:format(Jobs.fmtLeft(l2))) end
  sendCard(src, x)
end, false)

RegisterNetEvent("nthn_jobs:buyCard", function(i)
  local src = source
  local x = ESX.GetPlayerFromId(src)
  local entry = AF.shop.items[tonumber(i) or 0]
  local ped = GetPlayerPed(src)
  local pos = ped ~= 0 and GetEntityCoords(ped)
  if not x or not entry or not pos or Jobs.dist2d(pos, Jobs.stationPos("cardshop")) > 5.0 then return end
  if not x.canCarryItem(entry.item, 1) then return x.showNotification(T.full:format(label(entry.item)), "error") end
  local acc = x.getAccount(AF.shop.account)
  if not acc or acc.money < entry.price then return x.showNotification(T.noMoney, "error") end
  x.removeAccountMoney(AF.shop.account, entry.price, "autofarm card")
  x.addInventoryItem(entry.item, 1)
  x.showNotification(T.bought:format(label(entry.item)), "success")
end)

exports("CardLeft", function(src, n) return cardLeft(ESX.GetPlayerFromId(src), n or 1) end)

RegisterNetEvent("nthn_jobs:hello", function()
  local src = source
  TriggerClientEvent("nthn_jobs:state", src, packOverrides(), regrowLeft(), itemInfo())
  local mine = traps[src]
  if mine then TriggerClientEvent("nthn_jobs:traps", src, mine) end
  sendCard(src)
end)

local function isAdmin(src)
  local x = ESX.GetPlayerFromId(src)
  return x and Config.AdminGroups[x.getGroup()] == true
end

local function moveCmd(kind, list)
  return function(src, args)
    if src == 0 or not isAdmin(src) then return end
    local id = args[1]
    local ok = id and (list[id] or (kind == "stations" and id == "cardshop"))
    if not ok then
      local names = {}
      for k in pairs(list) do names[#names + 1] = k end
      if kind == "stations" then names[#names + 1] = "cardshop" end
      table.sort(names)
      TriggerClientEvent("chat:addMessage", src, { args = { "nthn_jobs", table.concat(names, ", ") } })
      return
    end
    local p = GetEntityCoords(GetPlayerPed(src))
    Jobs.overrides[kind][id] = vec3(p.x, p.y, p.z)
    saveOverrides()
    if kind == "zones" then regrow[id] = {} Jobs.overrides.spots[id] = nil end -- old scan is for the old place
    TriggerClientEvent("nthn_jobs:state", -1, packOverrides(), regrowLeft())
    TriggerClientEvent("esx:showNotification", src, T.moved:format(list[id] and list[id].label or Config.AutoFarm.shop.label), "success")
  end
end
RegisterCommand("jobzone", moveCmd("zones", Config.Zones), false)
RegisterCommand("jobstation", moveCmd("stations", Config.Stations), false)

-- [nthn] /jobscan [zone|all]: the admin's game visits each node zone and finds open spots (no building, roof,
-- wall, water or steep ground); they are saved and used instead of the spiral. /jobscan reset <zone|all> undoes it.
RegisterCommand("jobscan", function(src, args)
  if src == 0 or not isAdmin(src) then return end
  local what = args[1] or "all"
  if what == "reset" then
    local id = args[2] or "all"
    for zid in pairs(Config.Zones) do
      if id == "all" or id == zid then Jobs.overrides.spots[zid] = nil regrow[zid] = {} end
    end
    saveOverrides()
    TriggerClientEvent("nthn_jobs:state", -1, packOverrides(), regrowLeft())
    return TriggerClientEvent("esx:showNotification", src, "ล้างผลสแกน: " .. id, "info")
  end
  local list = {}
  for zid, z in pairs(Config.Zones) do
    if z.type == "node" and (what == "all" or what == zid) then list[#list + 1] = zid end
  end
  table.sort(list)
  if #list == 0 then
    return TriggerClientEvent("chat:addMessage", src, { args = { "nthn_jobs", "/jobscan all | <zone> | reset <zone|all>" } })
  end
  if GetResourceState("nthn_protect") == "started" then
    pcall(function()
      exports.nthn_protect:AllowGrace(src, "teleport", 20 + #list * 15)
      exports.nthn_protect:AllowGrace(src, "speed", 20 + #list * 15)
    end)
  end
  TriggerClientEvent("nthn_jobs:scan", src, list)
end, false)

RegisterNetEvent("nthn_jobs:scanResult", function(zid, spots)
  local src = source
  local z = Config.Zones[zid]
  if not isAdmin(src) or not z or z.type ~= "node" or type(spots) ~= "table" then return end
  local c, out = Jobs.zoneCenter(zid), {}
  for _, p in ipairs(spots) do
    local v = tonumber(p.x) and vec3(p.x + 0.0, p.y + 0.0, p.z + 0.0)
    if v and Jobs.dist2d(v, c) <= z.radius + 0.5 and #out < z.count then out[#out + 1] = v end
  end
  if #out == 0 then return end -- nothing open there: keep what it had (move the zone with /jobzone)
  Jobs.overrides.spots[zid] = out
  regrow[zid] = {}
  saveOverrides()
  TriggerClientEvent("nthn_jobs:state", -1, packOverrides(), regrowLeft())
  print(("[nthn_jobs] scan %s: %d / %d open spots"):format(zid, #out, z.count))
end)

-- a station whose spot can't be walked to moves itself (auto-farm found the nearest walkable place).
-- Only up to 25 m from where the config puts it, and only to where the player really stands.
RegisterNetEvent("nthn_jobs:relocate", function(stationId, p)
  local src = source
  local st = Config.Stations[stationId]
  if not st or type(p) ~= "table" then return end
  local to = vec3(tonumber(p.x) or 0.0, tonumber(p.y) or 0.0, tonumber(p.z) or 0.0)
  local ped = GetPlayerPed(src)
  if ped == 0 or #(GetEntityCoords(ped) - to) > 3.0 or Jobs.dist2d(to, st.pos) > 25.0 then return end
  Jobs.overrides.stations[stationId] = to
  saveOverrides()
  print(("[nthn_jobs] station %s moved to a walkable spot %.1f, %.1f, %.1f (found by %s)"):format(stationId, to.x, to.y, to.z, charName(src)))
  TriggerClientEvent("nthn_jobs:state", -1, packOverrides(), regrowLeft())
  TriggerClientEvent("esx:showNotification", src, T.relocated:format(st.label), "success")
end)

RegisterNetEvent("nthn_jobs:unreachable", function(stationId)
  if Config.Stations[stationId] then
    print(("[nthn_jobs] station %s can't be walked to (no walkable ground within 25 m) - fix its pos in config.lua"):format(stationId))
  end
end)

-- helpers ---------------------------------------------------------------------------------------------------
local function pedPos(src)
  local ped = GetPlayerPed(src)
  if ped == 0 then return nil end
  return GetEntityCoords(ped)
end

local function deny(src, msg)
  if msg then TriggerClientEvent("esx:showNotification", src, msg, "error") end
  TriggerClientEvent("nthn_jobs:denied", src)
end

local function rollLoot(loot)
  local r, acc = math.random(), 0.0
  for _, l in ipairs(loot) do
    acc = acc + l.chance
    if r <= acc then return l end
  end
  return nil
end

local function maxReward(z)
  if z.reward then return z.reward.item, z.reward.max end
  local best, n = nil, 0
  for _, l in ipairs(z.loot or {}) do if l.max > n then best, n = l.item, l.max end end
  return best, n
end

local function give(x, item, n)
  if n <= 0 then return false end
  if not x.canCarryItem(item, n) then
    x.showNotification(T.full:format(label(item)), "error")
    return false
  end
  x.addInventoryItem(item, n)
  x.showNotification(T.got:format(label(item), n), "success")
  return true
end

local function breakTool(x, tool, chance)
  if tool and chance and math.random() < chance then
    x.removeInventoryItem(tool, 1)
    x.showNotification(T.toolBroke:format(label(tool)), "error")
  end
end

-- gathering -------------------------------------------------------------------------------------------------
RegisterNetEvent("nthn_jobs:start", function(zoneId, index, auto)
  local src = source
  local x = ESX.GetPlayerFromId(src)
  local z = Config.Zones[zoneId]
  if not x or not z or sessions[src] then return deny(src, sessions[src] and T.busy or nil) end
  if auto and not hasCard(x, 1) then
    sendCard(src, x)
    return deny(src, T.cardExpired)
  end
  local pos = pedPos(src)
  if not pos then return deny(src) end

  if z.type == "node" then
    index = tonumber(index)
    local spot = index and Jobs.nodes(zoneId)[index]
    if not spot or Jobs.dist2d(pos, spot) > 4.5 then return deny(src) end
    if (regrow[zoneId] and regrow[zoneId][index] or 0) > os.time() then return deny(src, T.notReady) end
  elseif z.type == "area" then
    if Jobs.dist2d(pos, Jobs.zoneCenter(zoneId)) > z.radius then return deny(src) end
  else
    return deny(src)
  end

  if z.tool and count(x, z.tool) < 1 then return deny(src, T.noTool:format(label(z.tool))) end
  if z.use and count(x, z.use) < 1 then return deny(src, T.noUse:format(label(z.use))) end
  local item, n = maxReward(z)
  if item and not x.canCarryItem(item, n) then return deny(src, T.full:format(label(item))) end

  -- auto-farm is slower than gathering by hand (Config.AutoFarm.speed)
  local ms = auto and math.floor(z.ms / AF.speed) or z.ms
  -- VIP Taxi passenger farm-speed buff (+25% faster gathering)
  if (Player(src).state.taxiFarmBuffUntil or 0) > os.time() then
    ms = math.max(900, math.floor(ms * 0.75))
  end
  sessions[src] = { kind = "gather", zone = zoneId, index = index, started = GetGameTimer(), ms = ms }
  TriggerClientEvent("nthn_jobs:go", src, ms)
end)

RegisterNetEvent("nthn_jobs:cancel", function() sessions[source] = nil end)

RegisterNetEvent("nthn_jobs:finish", function()
  local src = source
  local s = sessions[src]
  sessions[src] = nil
  local x = ESX.GetPlayerFromId(src)
  if not s or not x or s.kind ~= "gather" then return end
  local z = Config.Zones[s.zone]
  if GetGameTimer() - s.started < s.ms - 400 then
    print(("[nthn_jobs] %s (%d) finished %s too fast"):format(charName(src), src, s.zone))
    return
  end
  local pos = pedPos(src)
  if not pos then return end
  if z.type == "node" then
    local spot = Jobs.nodes(s.zone)[s.index]
    if not spot or Jobs.dist2d(pos, spot) > 5.5 then return end
    if (regrow[s.zone] and regrow[s.zone][s.index] or 0) > os.time() then return x.showNotification(T.notReady, "error") end
    regrow[s.zone] = regrow[s.zone] or {}
    regrow[s.zone][s.index] = os.time() + (z.regrow or 120)
    TriggerClientEvent("nthn_jobs:regrow", -1, s.zone, s.index, z.regrow or 120)
  elseif Jobs.dist2d(pos, Jobs.zoneCenter(s.zone)) > z.radius + 3 then
    return
  end
  if z.tool and count(x, z.tool) < 1 then return x.showNotification(T.noTool:format(label(z.tool)), "error") end
  if z.use then
    if count(x, z.use) < 1 then return x.showNotification(T.noUse:format(label(z.use)), "error") end
    x.removeInventoryItem(z.use, 1)
  end

  if z.reward then
    give(x, z.reward.item, math.random(z.reward.min, z.reward.max))
  elseif z.loot then
    local l = rollLoot(z.loot)
    if l then give(x, l.item, math.random(l.min, l.max)) else x.showNotification(T.nothing) end
  end
  breakTool(x, z.tool, z.toolBreak)
end)

-- crab traps --------------------------------------------------------------------------------------------------
for id, z in pairs(Config.Zones) do
  if z.type == "trap" then
    ESX.RegisterUsableItem(z.trap, function(src)
      local x = ESX.GetPlayerFromId(src)
      local pos = pedPos(src)
      if not x or not pos then return end
      if Jobs.dist2d(pos, Jobs.zoneCenter(id)) > z.radius then return x.showNotification(T.trapZone, "error") end
      traps[src] = traps[src] or {}
      if #traps[src] >= z.maxTraps then return x.showNotification(T.trapMax:format(z.maxTraps), "error") end
      x.removeInventoryItem(z.trap, 1)
      local wait = math.random(z.waitMin, z.waitMax)
      traps[src][#traps[src] + 1] = { zone = id, pos = { x = pos.x, y = pos.y, z = pos.z }, ready = os.time() + wait }
      x.showNotification(T.trapPlaced:format(math.ceil(wait / 60)), "success")
      TriggerClientEvent("nthn_jobs:traps", src, traps[src])
    end)
  end
end

RegisterNetEvent("nthn_jobs:trapStart", function(i)
  local src = source
  local x = ESX.GetPlayerFromId(src)
  local t = traps[src] and traps[src][tonumber(i)]
  local pos = pedPos(src)
  if not x or not t or not pos or sessions[src] then return deny(src) end
  if Jobs.dist2d(pos, t.pos) > 4.0 then return deny(src) end
  local left = t.ready - os.time()
  if left > 0 then return deny(src, T.trapNotReady:format(left)) end
  local z = Config.Zones[t.zone]
  sessions[src] = { kind = "trap", i = tonumber(i), started = GetGameTimer(), ms = z.ms }
  TriggerClientEvent("nthn_jobs:go", src)
end)

RegisterNetEvent("nthn_jobs:trapFinish", function()
  local src = source
  local s = sessions[src]
  sessions[src] = nil
  local x = ESX.GetPlayerFromId(src)
  if not s or not x or s.kind ~= "trap" or GetGameTimer() - s.started < s.ms - 400 then return end
  local list = traps[src]
  local t = list and list[s.i]
  if not t then return end
  table.remove(list, s.i)
  local z = Config.Zones[t.zone]
  give(x, z.reward.item, math.random(z.reward.min, z.reward.max))
  if math.random() < (z.trapBreak or 0) then
    x.showNotification(T.toolBroke:format(label(z.trap)), "error")
  elseif x.canCarryItem(z.trap, 1) then
    x.addInventoryItem(z.trap, 1)
  end
  TriggerClientEvent("nthn_jobs:traps", src, list)
end)

-- processing ----------------------------------------------------------------------------------------------
local function recipeOf(stationId, i)
  local st = Config.Stations[stationId]
  return st, st and st.recipes[tonumber(i)]
end

local function canMake(x, r)
  for item, n in pairs(r.inputs) do
    if count(x, item) < n then return false, T.noInputs end
  end
  if r.tool and count(x, r.tool) < 1 then return false, T.noTool:format(label(r.tool)) end
  for item, n in pairs(r.outputs or {}) do
    if not x.canCarryItem(item, n) then return false, T.full:format(label(item)) end
  end
  return true
end

RegisterNetEvent("nthn_jobs:procStart", function(stationId, i)
  local src = source
  local x = ESX.GetPlayerFromId(src)
  local st, r = recipeOf(stationId, i)
  local pos = pedPos(src)
  if not x or not r or not pos or sessions[src] then return deny(src) end
  if Jobs.dist2d(pos, Jobs.stationPos(stationId)) > 5.0 then return deny(src) end
  local ok, msg = canMake(x, r)
  if not ok then return deny(src, msg) end
  sessions[src] = { kind = "proc", station = stationId, i = tonumber(i), started = GetGameTimer(), ms = r.ms or Config.ProcessMs }
  TriggerClientEvent("nthn_jobs:go", src)
end)

RegisterNetEvent("nthn_jobs:procFinish", function()
  local src = source
  local s = sessions[src]
  sessions[src] = nil
  local x = ESX.GetPlayerFromId(src)
  if not s or not x or s.kind ~= "proc" or GetGameTimer() - s.started < s.ms - 400 then return end
  local _, r = recipeOf(s.station, s.i)
  local pos = pedPos(src)
  if not r or not pos or Jobs.dist2d(pos, Jobs.stationPos(s.station)) > 6.0 then return end
  local ok, msg = canMake(x, r)
  if not ok then return x.showNotification(msg, "error") end
  for item, n in pairs(r.inputs) do x.removeInventoryItem(item, n) end
  for item, n in pairs(r.outputs or {}) do give(x, item, n) end
  if r.random then
    local l = rollLoot(r.random)
    if l then give(x, l.item, l.count) end
  end
  for _, e in ipairs(r.extra or {}) do
    if math.random() < e.chance then give(x, e.item, math.random(e.min, e.max)) end
  end
end)

-- ===========================================================================================================
-- auto-farm card 2 (VIP): the car used by the queue, its storage, rented farm trucks, protection
-- ===========================================================================================================
local R = AF2.rent
local autoRun = {}   -- src -> { veh } while a queue runs (protected: no damage from others, doors locked)
local rentals = {}   -- identifier -> { veh, plate, src, at, farSince }

-- every item the jobs give / use: only these are moved between the car and the bag
local jobItems = {}
for _, z in pairs(Config.Zones) do
  if z.reward then jobItems[z.reward.item] = true end
  for _, l in ipairs(z.loot or {}) do jobItems[l.item] = true end
end
for _, st in pairs(Config.Stations) do
  for _, r in ipairs(st.recipes) do
    for k in pairs(r.inputs or {}) do jobItems[k] = true end
    for k in pairs(r.outputs or {}) do jobItems[k] = true end
    for _, l in ipairs(r.random or {}) do jobItems[l.item] = true end
    for _, l in ipairs(r.extra or {}) do jobItems[l.item] = true end
  end
end

local function itemWeight(item)
  local it = ESX.Items and ESX.Items[item]
  return it and tonumber(it.weight) or 1
end

-- rented-truck cargo, per character: "cargo:<identifier>" = { [item] = count } (kept after the truck is gone)
local function getCargo(id)
  local raw = GetResourceKvpString("cargo:" .. id)
  local ok, t = pcall(json.decode, raw or "{}")
  return ok and type(t) == "table" and t or {}
end
local function setCargo(id, t)
  if next(t) then SetResourceKvp("cargo:" .. id, json.encode(t)) else DeleteResourceKvp("cargo:" .. id) end
end
local function cargoCount(t)
  local n = 0
  for _, c in pairs(t) do n = n + c end
  return n
end

local function isRentalOf(veh, x)
  local r = rentals[x.identifier]
  return r and r.veh == veh
end

--- move as much of `t` ({ item = count }) into the bag as fits; takeFn(item, n) -> n actually taken
local function unload(x, list, takeFn)
  local moved = 0
  for item, have in pairs(list) do
    if jobItems[item] and have > 0 then
      local n = have
      while n > 0 and not x.canCarryItem(item, n) do n = n - 1 end
      if n > 0 then
        n = takeFn(item, n)
        if n > 0 then x.addInventoryItem(item, n) moved = moved + n end
      end
    end
  end
  return moved
end

local function nearVeh(src, veh, dist)
  local ped = GetPlayerPed(src)
  return ped ~= 0 and DoesEntityExist(veh) and #(GetEntityCoords(ped) - GetEntityCoords(veh)) <= dist
end

local function charge(x, amount)
  local cash = x.getAccount("money")
  local fromCash = math.min(amount, cash and cash.money or 0)
  if fromCash > 0 then x.removeAccountMoney("money", fromCash, "farm truck fine") end
  if amount - fromCash > 0 then x.removeAccountMoney("bank", amount - fromCash, "farm truck fine") end
end

local function setProtected(src, on)
  local p = Player(src)
  if p and p.state then p.state:set("autofarm", on and true or nil, true) end
end

-- start / stop a queue ---------------------------------------------------------------------------------------
RegisterNetEvent("nthn_jobs:auto2", function(netId)
  local src = source
  local x = ESX.GetPlayerFromId(src)
  if not x then return end
  if not netId then
    local run = autoRun[src]
    autoRun[src] = nil
    setProtected(src, false)
    if run and DoesEntityExist(run.veh) then
      SetVehicleDoorsLocked(run.veh, 1) FreezeEntityPosition(run.veh, false)
      if not isRentalOf(run.veh, x) then Entity(run.veh).state:set("keepVehicle", nil, true) end
    end
    return
  end
  if not AF2.queueEnabled or not hasCard(x, 2) then sendCard(src, x) return TriggerClientEvent("nthn_jobs:auto2ok", src, false) end
  local veh = NetworkGetEntityFromNetworkId(tonumber(netId) or 0)
  local ped = GetPlayerPed(src)
  if not veh or veh == 0 or not DoesEntityExist(veh) or GetVehiclePedIsIn(ped, false) ~= veh then
    return TriggerClientEvent("nthn_jobs:auto2ok", src, false)
  end
  autoRun[src] = { veh = veh }
  Entity(veh).state:set("keepVehicle", true, true) -- the vehicle cleanup leaves it alone while farming
  setProtected(src, true)
  SetVehicleDoorsLocked(veh, 2)
  TriggerClientEvent("nthn_jobs:auto2ok", src, true)
end)

-- doors: unlocked only while the player gets in / out
RegisterNetEvent("nthn_jobs:lockCar", function(locked)
  local src = source
  local run = autoRun[src]
  if run and DoesEntityExist(run.veh) and nearVeh(src, run.veh, 12.0) then
    SetVehicleDoorsLocked(run.veh, locked and 2 or 1)
    -- locked with nobody inside = parked while the player works: frozen, so nobody can push or ram it away
    FreezeEntityPosition(run.veh, locked and GetVehiclePedIsIn(GetPlayerPed(src), false) ~= run.veh)
  end
end)

-- full bag -> the car (rented truck: cargo store; own car: nthn_trunk) ---------------------------------------
RegisterNetEvent("nthn_jobs:stash", function(item)
  local src = source
  local x = ESX.GetPlayerFromId(src)
  local run = autoRun[src]
  if not x or not run or not jobItems[item] or not nearVeh(src, run.veh, 10.0) then
    return TriggerClientEvent("nthn_jobs:stashed", src, item, 0)
  end
  local have = count(x, item)
  local moved = 0
  if have > 0 then
    if isRentalOf(run.veh, x) then
      local cargo = getCargo(x.identifier)
      local w = 0
      for k, n in pairs(cargo) do w = w + itemWeight(k) * n end
      local each = itemWeight(item)
      moved = each > 0 and math.min(have, math.floor((AF2.rentCargoWeight - w) / each)) or have
      if moved > 0 then
        cargo[item] = (cargo[item] or 0) + moved
        setCargo(x.identifier, cargo)
      end
    elseif GetResourceState("nthn_trunk") == "started" then
      moved = exports.nthn_trunk:AddTrunkItem(run.veh, item, have) or 0
    end
    moved = math.max(0, moved)
    if moved > 0 then
      x.removeInventoryItem(item, moved)
      x.showNotification(T.stashed:format(label(item), moved), "success")
    end
  end
  TriggerClientEvent("nthn_jobs:stashed", src, item, moved)
end)

-- the car -> the bag (at a processing station)
RegisterNetEvent("nthn_jobs:unstash", function()
  local src = source
  local x = ESX.GetPlayerFromId(src)
  local run = autoRun[src]
  if not x or not run or not nearVeh(src, run.veh, 12.0) then return TriggerClientEvent("nthn_jobs:unstashed", src, 0) end
  local moved = 0
  if isRentalOf(run.veh, x) then
    local cargo = getCargo(x.identifier)
    moved = unload(x, cargo, function(item, n)
      cargo[item] = cargo[item] - n
      if cargo[item] <= 0 then cargo[item] = nil end
      return n
    end)
    setCargo(x.identifier, cargo)
  elseif GetResourceState("nthn_trunk") == "started" then
    local list = exports.nthn_trunk:GetTrunkItems(run.veh) or {}
    moved = unload(x, list, function(item, n) return exports.nthn_trunk:TakeTrunkItem(run.veh, item, n) or 0 end)
  end
  if moved > 0 then x.showNotification(T.unstashed:format(moved)) end
  TriggerClientEvent("nthn_jobs:unstashed", src, moved)
end)

-- VIP jobs use nthn_shop prices and nthn_banking locations.
local SUPPLY = { shops = {}, atms = {} }

local function loadConfigOf(res, file, env)
  local src = LoadResourceFile(res, file)
  if not src then return false end
  local fn, err = load(src, ("@%s/%s"):format(res, file), "t", env)
  if not fn then print(("[nthn_jobs] can't read %s/%s: %s"):format(res, file, tostring(err))) return false end
  local ok, e = pcall(fn)
  if not ok then print(("[nthn_jobs] can't run %s/%s: %s"):format(res, file, tostring(e))) end
  return ok
end

CreateThread(function()
  local shopEnv = setmetatable({ Config = { Zones = {} } }, { __index = _G })
  if loadConfigOf("nthn_shop", "shared/config/shops.lua", shopEnv) then
    for name, z in pairs(shopEnv.Config.Zones or {}) do
      local list = {}
      for _, it in ipairs(z.Items or {}) do list[it.name] = tonumber(it.price) end
      for _, p in ipairs(z.Pos or {}) do
        SUPPLY.shops[#SUPPLY.shops + 1] = { zone = name, pos = vec3(p.x, p.y, p.z), items = list }
      end
    end
  end
  local bankEnv = setmetatable({}, { __index = _G })
  if loadConfigOf("nthn_banking", "config.lua", bankEnv) and bankEnv.Config then
    for _, p in ipairs(bankEnv.Config.AtmLocations or {}) do SUPPLY.atms[#SUPPLY.atms + 1] = vec3(p.x, p.y, p.z) end
    for _, b in pairs(bankEnv.Config.Banks or {}) do
      local p = b.Position
      if p then SUPPLY.atms[#SUPPLY.atms + 1] = vec3(p.x, p.y, p.z) end
    end
  end
  print(("[nthn_jobs] supplies: %d shop spots, %d ATMs / banks"):format(#SUPPLY.shops, #SUPPLY.atms))
end)

ESX.RegisterServerCallback("nthn_jobs:supplyData", function(_, cb) cb(SUPPLY) end)

local function supplyReply(src, ok, why) TriggerClientEvent("nthn_jobs:supplyReply", src, ok, why) end

RegisterNetEvent("nthn_jobs:buySupply", function(shopIndex, item, n)
  local src = source
  local x = ESX.GetPlayerFromId(src)
  local shop = SUPPLY.shops[tonumber(shopIndex) or 0]
  n = math.floor(tonumber(n) or 0)
  if not x or not autoRun[src] or not shop or n < 1 or n > 100 then return supplyReply(src, false, "bad") end
  local price = shop.items[item]
  local ped = GetPlayerPed(src)
  if not price or ped == 0 or #(GetEntityCoords(ped) - shop.pos) > 8.0 then return supplyReply(src, false, "far") end
  if not x.canCarryItem(item, n) then return supplyReply(src, false, "full") end
  local cash = x.getAccount("money")
  if not cash or cash.money < price * n then return supplyReply(src, false, "money") end
  x.removeAccountMoney("money", price * n, "auto-farm supplies")
  x.addInventoryItem(item, n)
  x.showNotification(T.supplyBought:format(label(item), n, ESX.Math.GroupDigits(price * n)), "success")
  supplyReply(src, true)
end)

-- rented farm truck -------------------------------------------------------------------------------------------
local function nearShop(src, dist)
  local ped = GetPlayerPed(src)
  return ped ~= 0 and Jobs.dist2d(GetEntityCoords(ped), Jobs.stationPos("cardshop")) <= dist
end

ESX.RegisterServerCallback("nthn_jobs:shopInfo", function(src, cb)
  local x = ESX.GetPlayerFromId(src)
  if not x then return cb({}) end
  cb({ renting = rentals[x.identifier] ~= nil, cargo = cargoCount(getCargo(x.identifier)) })
end)

RegisterNetEvent("nthn_jobs:rent", function()
  local src = source
  local x = ESX.GetPlayerFromId(src)
  if not x or not nearShop(src, 6.0) then return end
  if rentals[x.identifier] then return x.showNotification(T.rentHave, "error") end
  local p = R.spawn
  for _, v in ipairs(GetAllVehicles()) do
    if #(GetEntityCoords(v) - vec3(p.x, p.y, p.z)) < 4.0 then return x.showNotification(T.rentBlocked, "error") end
  end
  local cash = x.getAccount("money")
  if not cash or cash.money < R.deposit then return x.showNotification(T.noMoney, "error") end
  x.removeAccountMoney("money", R.deposit, "farm truck deposit")
  local veh = CreateVehicleServerSetter(joaat(R.model), "automobile", p.x, p.y, p.z, p.w)
  local t = GetGameTimer() + 3000
  while not DoesEntityExist(veh) and GetGameTimer() < t do Wait(50) end
  if not DoesEntityExist(veh) then
    x.addAccountMoney("money", R.deposit, "farm truck refund")
    return
  end
  local plate = ("FARM%04d"):format(math.random(0, 9999))
  SetVehicleNumberPlateText(veh, plate)
  Entity(veh).state:set("keepVehicle", true, true)
  SetEntityOrphanMode(veh, 2) -- keep it even when no player is close (the game would delete it otherwise)
  rentals[x.identifier] = { veh = veh, plate = plate, src = src, at = os.time(), farSince = nil }
  TaskWarpPedIntoVehicle(GetPlayerPed(src), veh, -1)
  x.showNotification(T.rentDone:format(plate), "success")
end)

--- end a rental: "back" (returned fine), "damaged", "lost", "abandoned"
local function endRental(identifier, how)
  local r = rentals[identifier]
  if not r then return end
  rentals[identifier] = nil
  if DoesEntityExist(r.veh) then DeleteEntity(r.veh) end
  local x = ESX.GetPlayerFromIdentifier(identifier)
  local fine = 0
  if how == "back" then
    if x then x.addAccountMoney("money", R.deposit, "farm truck deposit back") x.showNotification(T.rentBack:format(R.deposit), "success") end
  elseif how == "damaged" then
    fine = R.deposit * (R.fineDamaged - 1)
    if x then x.showNotification(T.rentBackDamaged:format(fine), "error") end
  elseif how == "lost" then
    fine = R.deposit * (R.fineLost - 1)
    if x then x.showNotification(T.rentLost:format(fine + R.deposit), "error") end
  elseif x then
    x.showNotification(T.rentAbandoned, "error")
  end
  if fine > 0 then
    if x then
      charge(x, fine)
    else
      -- renter offline: charged when they come back
      SetResourceKvpInt("fine:" .. identifier, (GetResourceKvpInt("fine:" .. identifier) or 0) + fine)
    end
  end
  if x then
    local left = cargoCount(getCargo(identifier))
    if left > 0 then x.showNotification(T.cargoLeft:format(left)) end
  end
end

RegisterNetEvent("nthn_jobs:returnRent", function()
  local src = source
  local x = ESX.GetPlayerFromId(src)
  if not x then return end
  local r = rentals[x.identifier]
  if not r then return x.showNotification(T.rentNone, "error") end
  if not DoesEntityExist(r.veh) then return endRental(x.identifier, "lost") end
  if not nearShop(src, 10.0) or Jobs.dist2d(GetEntityCoords(r.veh), Jobs.stationPos("cardshop")) > R.returnDistance then
    return x.showNotification(T.rentFar, "error")
  end
  -- what is in the truck goes to the bag first (what doesn't fit stays, collect it at the shop)
  local cargo = getCargo(x.identifier)
  unload(x, cargo, function(item, n)
    cargo[item] = cargo[item] - n
    if cargo[item] <= 0 then cargo[item] = nil end
    return n
  end)
  setCargo(x.identifier, cargo)
  local damaged = GetVehicleEngineHealth(r.veh) < R.damagedBelow or GetVehicleBodyHealth(r.veh) < R.damagedBelow
  endRental(x.identifier, damaged and "damaged" or "back")
end)

RegisterNetEvent("nthn_jobs:takeCargo", function()
  local src = source
  local x = ESX.GetPlayerFromId(src)
  if not x or not nearShop(src, 6.0) then return end
  local cargo = getCargo(x.identifier)
  local moved = unload(x, cargo, function(item, n)
    cargo[item] = cargo[item] - n
    if cargo[item] <= 0 then cargo[item] = nil end
    return n
  end)
  setCargo(x.identifier, cargo)
  x.showNotification(T.unstashed:format(moved))
end)

-- watchdog: destroyed / gone / too long = lost; renter gone or far away too long = parked elsewhere
CreateThread(function()
  while true do
    Wait(30000)
    local now = os.time()
    for identifier, r in pairs(rentals) do
      if not DoesEntityExist(r.veh) or GetVehicleEngineHealth(r.veh) <= -3999.0 or now - r.at > R.maxHours * 3600 then
        endRental(identifier, "lost")
      else
        local x = ESX.GetPlayerFromIdentifier(identifier)
        local ped = x and GetPlayerPed(x.source) or 0
        local far = ped == 0 or #(GetEntityCoords(ped) - GetEntityCoords(r.veh)) > R.abandonDistance
        if far then
          r.farSince = r.farSince or now
          if now - r.farSince > R.abandonMinutes * 60 then endRental(identifier, "abandoned") end
        else
          r.farSince = nil
        end
      end
    end
  end
end)

-- fines from while the player was offline
AddEventHandler("esx:playerLoaded", function(src, x)
  x = x or ESX.GetPlayerFromId(src)
  if not x then return end
  local fine = GetResourceKvpInt("fine:" .. x.identifier) or 0
  if fine > 0 then
    DeleteResourceKvp("fine:" .. x.identifier)
    charge(x, fine)
    x.showNotification(T.rentLost:format(fine), "error")
  end
end)

-- safe zones / auto-farm protection: hits on a player standing in a job zone, on a player running an
-- auto-farm queue, or on that player's car are cancelled ------------------------------------------------
local function protectedEntity(ent)
  if IsPedAPlayer(ent) and Jobs.inSafeZone(GetEntityCoords(ent)) then return true end
  for src, run in pairs(autoRun) do
    if ent == run.veh or ent == GetPlayerPed(src) then return true end
  end
  return false
end

-- explosions (grenade, sticky bomb, RPG, molotov...) near a player running a queue or near their car
local EXPLOSION_SAFE <const> = 12.0
AddEventHandler("explosionEvent", function(sender, ev)
  if type(ev) ~= "table" or not next(autoRun) then return end
  local at = vec3(tonumber(ev.posX) or 0.0, tonumber(ev.posY) or 0.0, tonumber(ev.posZ) or 0.0)
  for src, run in pairs(autoRun) do
    if tonumber(sender) ~= src then
      local ped = GetPlayerPed(src)
      if (ped ~= 0 and #(GetEntityCoords(ped) - at) <= EXPLOSION_SAFE)
        or (DoesEntityExist(run.veh) and #(GetEntityCoords(run.veh) - at) <= EXPLOSION_SAFE) then
        CancelEvent()
        return
      end
    end
  end
end)

AddEventHandler("weaponDamageEvent", function(sender, data)
  if type(data) ~= "table" then return end
  local ids = {}
  if tonumber(data.hitGlobalId) then ids[#ids + 1] = tonumber(data.hitGlobalId) end
  for _, v in ipairs(type(data.hitGlobalIds) == "table" and data.hitGlobalIds or {}) do ids[#ids + 1] = tonumber(v) end
  for _, netId in ipairs(ids) do
    local ent = netId and netId > 0 and NetworkGetEntityFromNetworkId(netId)
    if ent and ent ~= 0 and DoesEntityExist(ent) and protectedEntity(ent) then
      CancelEvent()
      return
    end
  end
end)

AddEventHandler("playerDropped", function()
  local src = source
  sessions[src] = nil
  traps[src] = nil
  local run = autoRun[src]
  autoRun[src] = nil
  if run and DoesEntityExist(run.veh) then SetVehicleDoorsLocked(run.veh, 1) FreezeEntityPosition(run.veh, false) end
end)

AddEventHandler("onResourceStop", function(res)
  if res ~= GetCurrentResourceName() then return end
  -- rented trucks go away with the resource; the deposit is given back (not the player's fault)
  for identifier, r in pairs(rentals) do
    if DoesEntityExist(r.veh) then DeleteEntity(r.veh) end
    local x = ESX.GetPlayerFromIdentifier(identifier)
    if x then x.addAccountMoney("money", R.deposit, "farm truck deposit back") end
  end
  for _, run in pairs(autoRun) do
    if DoesEntityExist(run.veh) then SetVehicleDoorsLocked(run.veh, 1) FreezeEntityPosition(run.veh, false) end
  end
end)

