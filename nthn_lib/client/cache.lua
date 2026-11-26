-- nthn_lib/client/cache.lua
-- One small loop per resource keeps the player's ped / position / vehicle / weapon, so the rest of the
-- resource reads plain Lua values instead of calling the same natives again and again.
--   NthnCache.ped, .coords (vector3), .speed, .vehicle (0 = on foot), .driver (bool), .weapon (hash), .dead
-- NthnCache.refresh() forces an update right now (e.g. right after a teleport).

NthnCache = { ped = 0, coords = vector3(0.0, 0.0, 0.0), speed = 0.0, vehicle = 0, driver = false, weapon = 0, dead = false }

function NthnCache.refresh()
  local ped = PlayerPedId()
  local c = NthnCache
  c.ped = ped
  c.coords = GetEntityCoords(ped)
  c.speed = GetEntitySpeed(ped)
  local veh = GetVehiclePedIsIn(ped, false)
  c.vehicle = veh
  c.driver = veh ~= 0 and GetPedInVehicleSeat(veh, -1) == ped
  c.weapon = GetSelectedPedWeapon(ped)
  c.dead = IsEntityDead(ped)
end

CreateThread(function()
  while true do
    NthnCache.refresh()
    Wait(200)
  end
end)
