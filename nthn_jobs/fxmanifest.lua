fx_version "cerulean"
game "gta5"
lua54 "yes"

name "nthn_jobs"
author "nthn"
description "NTHN Jobs - crops, animals, fishing, crabs, wood, stone, scrap; processing stations; safe zones; status panel"
version "0.1.0"

shared_scripts {
  "@es_extended/imports.lua",
  "@nthn_lib/shared/grid.lua",
  "config.lua",
  "shared.lua",
}

server_script "server.lua"
client_script "client.lua"

ui_page "html/index.html"
files { "html/index.html", "stream/jtown_jobs_props.ytyp" }

-- custom job props (17 models: zone props + hand tools), see tools/jtown_jobs
data_file "DLC_ITYP_REQUEST" "stream/jtown_jobs_props.ytyp"

dependencies {
  "es_extended",
  "nthn_progress",
}
