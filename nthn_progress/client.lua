-- nthn_progress: step progress bar. No config - the calling script sends everything.
--
-- exports.nthn_progress:Start("กำลังค้นหา...", 5000, function(ok) ... end)
-- exports.nthn_progress:Start({
--   label = "ตัดสายไฟ", duration = 12000,
--   steps = { "ตัดสาย", "ดึงสาย", "ม้วนเก็บ" },          -- optional, time split evenly
--   icon = "wrench",                                      -- optional: wrench / search / box / hand / lock / car / heal / clock
--   theme = "danger",                                     -- optional: default / danger / success / info
--   anim = { dict = "...", name = "...", flag = 1 },      -- optional (or scenario = "WORLD_HUMAN_...")
--   prop = { model = "prop_tool_pliers", bone = 57005, pos = vec3(0.1,0,0), rot = vec3(0,0,0) }, -- optional
--   canCancel = true,      -- X cancels (default true)
--   cancelOnMove = true,   -- moving more than 1 m cancels (default true)
--   disableCombat = true,  -- no shooting / punching (default true)
--   disableMove = false,   -- freeze walking (default false)
-- }, function(ok) ... end)
-- Returns at once (true = started, false = another bar is running). When the bar ends the callback gets
-- ok = true (finished) or false (cancelled). To wait for it inside a thread:
--   local p = promise.new()
--   exports.nthn_progress:Start(opts, function(ok) p:resolve(ok) end)
--   local ok = Citizen.Await(p)
-- exports.nthn_progress:IsBusy()  /  exports.nthn_progress:Cancel()
-- exports.nthn_progress:Pause("text")  -> the bar stops and shows the text (call again to change the text)
-- exports.nthn_progress:Resume()       -> the bar goes on; the paused time is added to the end

local CANCEL_KEY <const> = 73 -- X
local active = nil

local function playAnim(ped, o)
  if o.scenario then
    TaskStartScenarioInPlace(ped, o.scenario, 0, true)
  elseif o.anim and o.anim.dict then
    RequestAnimDict(o.anim.dict)
    local t = GetGameTimer() + 2000
    while not HasAnimDictLoaded(o.anim.dict) and GetGameTimer() < t do Wait(0) end
    if HasAnimDictLoaded(o.anim.dict) then
      TaskPlayAnim(ped, o.anim.dict, o.anim.name, 4.0, -4.0, -1, o.anim.flag or 1, 0.0, false, false, false)
    end
  end
end

local function attachProp(ped, p)
  if not p or not p.model then return nil end
  local hash = type(p.model) == "number" and p.model or joaat(p.model)
  RequestModel(hash)
  local t = GetGameTimer() + 2000
  while not HasModelLoaded(hash) and GetGameTimer() < t do Wait(0) end
  if not HasModelLoaded(hash) then return nil end
  local pos = GetEntityCoords(ped)
  local obj = CreateObject(hash, pos.x, pos.y, pos.z, false, false, false) -- local only, not networked
  local o, r = p.pos or vector3(0.0, 0.0, 0.0), p.rot or vector3(0.0, 0.0, 0.0)
  AttachEntityToEntity(obj, ped, GetPedBoneIndex(ped, p.bone or 57005), o.x, o.y, o.z, r.x, r.y, r.z,
    true, true, false, true, 1, true)
  SetModelAsNoLongerNeeded(hash)
  return obj
end

local function stopAnimAndProp(ped, o, prop)
  if prop and DoesEntityExist(prop) then
    DetachEntity(prop, true, true)
    DeleteEntity(prop)
  end
  if o and o.anim and o.anim.dict then
    StopAnimTask(ped, o.anim.dict, o.anim.name, 4.0)
  end
  if o and (o.anim or o.scenario) then
    ClearPedSecondaryTask(ped)
    ClearPedTasks(ped)
  end
  if o and o.anim and o.anim.dict then
    local dict = o.anim.dict
    SetTimeout(250, function()
      RemoveAnimDict(dict)
    end)
  end
end

local function run(o, me, cb)
  local duration = tonumber(o.duration) or 3000
  local ped = PlayerPedId()

  SendNUIMessage({
    action = "start",
    label = tostring(o.label or ""),
    duration = duration,
    steps = type(o.steps) == "table" and o.steps or nil,
    icon = o.icon,
    theme = o.theme or "default",
    canCancel = o.canCancel ~= false,
  })

  playAnim(ped, o)
  local prop = attachProp(ped, o.prop)
  me.prop = prop
  me.opts = o
  local startPos = GetEntityCoords(ped)
  me.started = GetGameTimer() -- Resume() moves this forward by the paused time
  local animCheck = 0

  while me.paused or GetGameTimer() - me.started < duration do
    ped = PlayerPedId()
    if me.cancelled
      or IsEntityDead(ped) or IsPedRagdoll(ped) or IsPedInAnyVehicle(ped, false)
      or (o.cancelOnMove ~= false and #(GetEntityCoords(ped) - startPos) > 1.0) then
      me.cancelled = true
      break
    end
    if o.canCancel ~= false then
      DisableControlAction(0, CANCEL_KEY, true)
      if IsDisabledControlJustPressed(0, CANCEL_KEY) then me.cancelled = true break end
    end
    if o.disableCombat ~= false then
      DisablePlayerFiring(PlayerId(), true)
      DisableControlAction(0, 24, true)
      DisableControlAction(0, 25, true)
      DisableControlAction(0, 140, true)
      DisableControlAction(0, 141, true)
      DisableControlAction(0, 142, true)
    end
    if o.disableMove then
      DisableControlAction(0, 30, true)
      DisableControlAction(0, 31, true)
      DisableControlAction(0, 21, true)
      DisableControlAction(0, 22, true)
    end
    -- keep a looped animation going if something interrupted it
    if o.anim and o.anim.dict and GetGameTimer() > animCheck then
      animCheck = GetGameTimer() + 500
      if not IsEntityPlayingAnim(ped, o.anim.dict, o.anim.name, 3) then playAnim(ped, o) end
    end
    Wait(0)
  end

  local ok = not me.cancelled
  SendNUIMessage({ action = "stop", ok = ok })
  stopAnimAndProp(ped, o, prop)
  me.prop = nil
  active = nil
  if cb then
    local fine, err = pcall(cb, ok)
    if not fine then print(("[nthn_progress] callback error: %s"):format(err)) end
  end
end

--- Start(label, duration, cb) or Start(options, cb)
local function Start(a, b, c)
  local o, cb
  if type(a) == "table" then o, cb = a, b else o, cb = { label = a, duration = b }, c end
  local duration = tonumber(o.duration) or 3000
  if active or duration <= 0 then
    if cb then CreateThread(function() cb(false) end) end
    return false
  end
  local me = { cancelled = false }
  active = me
  CreateThread(function() run(o, me, cb) end)
  return true
end

exports("Start", Start)
exports("IsBusy", function() return active ~= nil end)
exports("Cancel", function()
  if active then active.cancelled = true end
end)
exports("Pause", function(text)
  if not active then return false end
  if not active.paused then active.paused = GetGameTimer() end
  SendNUIMessage({ action = "pause", text = text and tostring(text) or nil })
  return true
end)
exports("Resume", function()
  if not active or not active.paused then return false end
  active.started = active.started + (GetGameTimer() - active.paused)
  active.paused = nil
  SendNUIMessage({ action = "resume" })
  return true
end)

AddEventHandler("onResourceStop", function(res)
  if res == GetCurrentResourceName() and active then
    active.cancelled = true
    stopAnimAndProp(PlayerPedId(), active.opts, active.prop)
  end
end)
