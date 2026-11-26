-- nthn_lib/client/util.lua
-- NthnKey(name, description, defaultKey, fn, modifierControl)
--   A key through FiveM key mapping (players can rebind it in Settings > Key Bindings > FiveM).
--   Nothing runs until the key is pressed - no per-frame IsControlJustPressed loop.
--   modifierControl (optional) = a control that must be held too, e.g. 21 (Shift).
--   fn runs in its own thread, so it may Wait().

function NthnKey(name, description, defaultKey, fn, modifierControl)
  RegisterCommand("+" .. name, function()
    if modifierControl and not IsControlPressed(0, modifierControl) then return end
    CreateThread(fn)
  end, false)
  RegisterCommand("-" .. name, function() end, false)
  RegisterKeyMapping("+" .. name, description, "keyboard", defaultKey)
end
