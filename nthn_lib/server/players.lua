-- nthn_lib/server/players.lua
-- A player list kept up to date on join / leave, instead of GetPlayers() (which builds a new table of
-- strings every call). NthnPlayers.list = array of server ids (numbers), NthnPlayers.count.
-- NthnPlayers.has(src) -> bool

NthnPlayers = { list = {}, count = 0, set = {} }

local function rebuild()
  local list = {}
  for src in pairs(NthnPlayers.set) do list[#list + 1] = src end
  table.sort(list)
  NthnPlayers.list, NthnPlayers.count = list, #list
end

function NthnPlayers.has(src) return NthnPlayers.set[tonumber(src) or -1] == true end

CreateThread(function()
  for _, id in ipairs(GetPlayers()) do NthnPlayers.set[tonumber(id)] = true end
  rebuild()
end)

AddEventHandler("playerJoining", function()
  NthnPlayers.set[tonumber(source)] = true
  rebuild()
end)

AddEventHandler("playerDropped", function()
  NthnPlayers.set[tonumber(source)] = nil
  rebuild()
end)
