fx_version "cerulean"
game "gta5"
lua54 "yes"

name "nthn_lib"
author "nthn"
description "NTHN Lib - shared performance helpers, included by other resources with @nthn_lib/...: spatial grid + distance based sleep, player cache, key mapping helper, server player list + time budget"
version "0.1.0"

-- nothing runs here by itself; other resources load these files into their own runtime:
--   shared_script "@nthn_lib/shared/grid.lua"
--   client_script "@nthn_lib/client/cache.lua"
--   client_script "@nthn_lib/client/util.lua"
--   server_script "@nthn_lib/server/players.lua"
--   server_script "@nthn_lib/server/budget.lua"
files {
  "shared/grid.lua",
  "client/cache.lua",
  "client/util.lua",
  "server/players.lua",
  "server/budget.lua",
}
