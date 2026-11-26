Config = {}

-- ===========================================================================================================
-- nthn_jobs: every job is data. A "zone" is a place where something is gathered, a "station" is a place
-- where things are processed. Coordinates marked (guess) were not checked in game: stand where the zone
-- should be and use /jobzone <id> or /jobstation <id> (admin) to move it - it is saved and applied live.
-- ===========================================================================================================

Config.AdminGroups = { admin = true, superadmin = true }
Config.Key = 38              -- E
Config.SafeZoneExtra = 25.0  -- the safe zone reaches this many metres past a zone's radius
Config.SpawnDistance = 120.0 -- props / animals appear when a player is this close to a zone
Config.ProcessMs = 3500      -- default time of one processing step

-- items created in the database when the resource starts (existing ones are left alone)
Config.Items = {
  -- tools
  { name = "farm_kit", label = "ชุดเครื่องมือเกษตร", weight = 2, limit = 1 },
  { name = "milk_bucket", label = "ถังรีดนม", weight = 2, limit = 1 },
  { name = "egg_basket", label = "ตะกร้าไข่", weight = 1, limit = 1 },
  { name = "butcher_knife", label = "มีดชำแหละ", weight = 1, limit = 1 },
  { name = "fishing_rod", label = "เบ็ดตกปลา", weight = 2, limit = 2 },
  { name = "fish_bait", label = "เหยื่อตกปลา", weight = 0, limit = 50 },
  { name = "crab_trap", label = "ลอบดักปู", weight = 3, limit = 3 },
  { name = "axe", label = "ขวาน", weight = 3, limit = 1 },
  { name = "pickaxe", label = "จอบขุด", weight = 3, limit = 1 },
  { name = "work_gloves", label = "ถุงมือช่าง", weight = 1, limit = 1 },
  -- crops
  { name = "orange", label = "ส้ม", weight = 1, limit = 30 },
  { name = "orange_juice", label = "น้ำส้มคั้น", weight = 1, limit = 20 },
  { name = "orange_pack", label = "น้ำส้มแพ็คลัง", weight = 4, limit = 10 },
  { name = "corn", label = "ข้าวโพด", weight = 1, limit = 30 },
  { name = "corn_can", label = "ข้าวโพดกระป๋อง", weight = 1, limit = 20 },
  { name = "corn_box", label = "ลังข้าวโพด", weight = 4, limit = 10 },
  { name = "grape", label = "องุ่น", weight = 1, limit = 30 },
  { name = "grape_juice", label = "น้ำองุ่น", weight = 1, limit = 20 },
  { name = "wheat", label = "ข้าวสาลี", weight = 1, limit = 30 },
  { name = "flour", label = "แป้ง", weight = 1, limit = 20 },
  { name = "tomato", label = "มะเขือเทศ", weight = 1, limit = 30 },
  { name = "tomato_sauce", label = "ซอสมะเขือเทศ", weight = 1, limit = 20 },
  { name = "sauce_box", label = "ลังซอส", weight = 4, limit = 10 },
  -- animals
  { name = "milk_raw", label = "นมสด", weight = 1, limit = 20 },
  { name = "milk_bottle", label = "นมพาสเจอร์ไรส์", weight = 1, limit = 20 },
  { name = "cheese", label = "ชีส", weight = 1, limit = 20 },
  { name = "beef", label = "เนื้อวัว", weight = 2, limit = 20 },
  { name = "steak_pack", label = "สเต๊กแพ็ค", weight = 3, limit = 10 },
  { name = "pig_live", label = "หมูเป็น", weight = 5, limit = 4 },
  { name = "pork", label = "เนื้อหมู", weight = 2, limit = 20 },
  { name = "sausage", label = "ไส้กรอก", weight = 1, limit = 20 },
  { name = "egg", label = "ไข่ไก่", weight = 1, limit = 30 },
  { name = "egg_pack", label = "ไข่แผง", weight = 2, limit = 10 },
  -- sea
  { name = "fish_rare", label = "ปลาหายาก", weight = 2, limit = 10 },
  { name = "fish_fillet", label = "ปลาแล่", weight = 1, limit = 20 },
  { name = "fish_can", label = "ปลากระป๋อง", weight = 1, limit = 20 },
  { name = "crab", label = "ปู", weight = 1, limit = 30 },
  { name = "crab_boiled", label = "ปูต้ม", weight = 1, limit = 20 },
  { name = "crab_pack", label = "ปูแพ็คลัง", weight = 4, limit = 10 },
  -- materials
  { name = "scrap_metal", label = "เศษเหล็ก", weight = 2, limit = 30 },
  { name = "aluminum", label = "อะลูมิเนียม", weight = 1, limit = 30 },
  { name = "steel_plate", label = "แผ่นเหล็ก", weight = 3, limit = 10 },
  -- auto-farm cards (type 1: one zone). Using the item activates / extends the card on the character.
  { name = "autofarm_7d", label = "บัตรออโต้ฟาร์ม 7 วัน", weight = 0, limit = 5 },
  { name = "autofarm_30d", label = "บัตรออโต้ฟาร์ม 30 วัน", weight = 0, limit = 5 },
  { name = "autofarm_perm", label = "บัตรออโต้ฟาร์ม ถาวร", weight = 0, limit = 1 },
  -- auto-farm cards type 2 (queue + the car drives itself), given by admins (donation)
  { name = "autofarm2_7d", label = "บัตรออโต้ฟาร์ม VIP 7 วัน", weight = 0, limit = 5 },
  { name = "autofarm2_30d", label = "บัตรออโต้ฟาร์ม VIP 30 วัน", weight = 0, limit = 5 },
  { name = "autofarm2_perm", label = "บัตรออโต้ฟาร์ม VIP ถาวร", weight = 0, limit = 1 },
}

-- ===========================================================================================================
-- auto-farm card type 2 (VIP): a queue of up to MaxSteps steps - farm a zone N items, or go to a processing
-- station and process everything. The car drives itself between steps; a full bag goes into the car.
-- Also works as a type 1 card.
-- ===========================================================================================================
Config.AutoFarm2 = {
  queueEnabled = false,    -- the queue + self-driving car (paused while it is being finished; the VIP card
                           -- still works as a type 1 card)
  cards = { autofarm2_7d = 7 * 86400, autofarm2_30d = 30 * 86400, autofarm2_perm = -1 },
  maxSteps = 5,
  targets = { 10, 20, 30, 50, 100 }, -- amounts offered per farm step (more than the bag holds goes into the car)
  driveSpeed = "max",      -- "max" = as fast as the car can go, or a number in m/s (22.0 = ~80 km/h)
  maxSpeedKmh = 300.0,     -- "max": the AI is told to aim for at least this (the game's own estimate ignores
                           -- nthn_handling tuning); a slower car just tops out at its real top speed
  driveStyle = 524331,     -- avoids cars / peds / objects, changes lanes, does NOT stop at red lights,
                           -- NO shortcut links (shortcuts are narrow alleys / dirt tracks / dead ends)
  minEngine = 300.0,       -- engine health (0-1000) below this before a drive: stop the queue, repair first
  minFuel = 10.0,          -- fuel % below this before a drive: stop the queue, refuel first
  arriveDistance = 12.0,   -- stop this far (+ zone radius) from a zone centre / station
  stuckSeconds = 8,        -- not moving this long while driving (not at a red light) = stuck: reverse and try again
  stuckTries = 5,          -- give up after this many tries (player has to drive out by hand)
  -- items kept in a rented truck when the bag is full (weight limit)
  rentCargoWeight = 400,
  rent = {
    model = "bison",
    deposit = 500,
    spawn = vec4(2424.0, 4980.0, 46.0, 45.0), -- (guess) next to the card shop
    returnDistance = 15.0,  -- park this close to the shop to give it back
    damagedBelow = 700.0,   -- engine or body health below this = returned damaged
    fineDamaged = 2,        -- x deposit (total) when returned damaged
    fineLost = 10,          -- x deposit (total) when destroyed / lost
    maxHours = 3,           -- not given back after this many hours = lost
    abandonDistance = 600.0, -- renter further than this from the truck ...
    abandonMinutes = 15,    -- ... this long, or renter offline this long = parked elsewhere
  },
}

-- ===========================================================================================================
-- auto-farm card type 1: farm one zone by itself (walks to the next ready spot, gathers, repeats).
-- Press the AutoKey (G, players can rebind it) inside a zone, pick a target; X or G stops.
-- ===========================================================================================================
Config.AutoFarm = {
  speed = 0.6,          -- one auto gather takes ms / speed (60% of the manual speed)
  key = "G",            -- default key (RegisterKeyMapping, players can change it in settings)
  walkTimeout = 15000,  -- give up on a spot that can't be reached in this time (ms)
  -- items that activate the card: seconds (-1 = forever)
  cards = {
    autofarm_7d = 7 * 86400,
    autofarm_30d = 30 * 86400,
    autofarm_perm = -1,
  },
  -- targets offered when starting (number = that many, "full" = until the bag is full)
  targets = { 10, 20, 30, "full" },
  -- the card shop (at the farm processing plant)
  shop = {
    label = "ร้านบัตรออโต้ฟาร์ม",
    pos = vec3(2420.0, 4988.0, 46.2), -- (guess) move with /jobstation cardshop
    blip = 409,
    account = "money", -- cash
    items = {
      { item = "autofarm_7d", price = 15000 },
      { item = "autofarm_30d", price = 50000 },
      { item = "autofarm_perm", price = 250000 },
    },
  },
}

-- shared animations / hand props
local A = {
  reach = { dict = "amb@prop_human_movie_bulb@base", name = "base", flag = 49 },
  kneel = { dict = "amb@world_human_gardener_plant@male@base", name = "base", flag = 1 },
  hammer = { dict = "melee@large_wpn@streamed_core", name = "ground_attack_on_spot", flag = 1 },
  dig = { dict = "amb@prop_human_bum_bin@base", name = "base", flag = 1 },
  crouch = { dict = "amb@medic@standing@kneel@base", name = "base", flag = 1 },
  fish = { dict = "amb@world_human_stand_fishing@idle_a", name = "idle_c", flag = 49 },
  work = { dict = "mini@repair", name = "fixing_a_ped", flag = 1 },
}
local P = {
  basket = { model = "jtown_hand_basket", bone = 18905, pos = vec3(0.1, 0.0, 0.0), rot = vec3(0.0, 0.0, 0.0) },
  axe = { model = "jtown_hand_axe", bone = 57005, pos = vec3(0.09, 0.03, -0.02), rot = vec3(-78.0, 13.0, 28.0) },
  pickaxe = { model = "jtown_hand_pickaxe", bone = 57005, pos = vec3(0.09, 0.03, -0.02), rot = vec3(-78.0, 13.0, 28.0) },
  bucket = { model = "jtown_hand_milkbucket", bone = 18905, pos = vec3(0.1, 0.0, 0.0), rot = vec3(0.0, 0.0, 0.0) },
  knife = { model = "jtown_hand_knife", bone = 57005, pos = vec3(0.12, 0.02, -0.02), rot = vec3(-80.0, 0.0, 0.0) },
  rod = { model = "jtown_hand_rod", bone = 60309, pos = vec3(0.0, 0.0, 0.0), rot = vec3(0.0, 0.0, 0.0) },
  eggbasket = { model = "jtown_hand_eggbasket", bone = 18905, pos = vec3(0.1, 0.0, 0.0), rot = vec3(0.0, 0.0, 0.0) },
}

-- ===========================================================================================================
-- gathering zones
--   type "node": `count` spots spread over `radius`; each has a prop (or an animal) and grows back
--   type "area": anywhere in the zone (fishing)
--   type "trap": put a trap item down in the zone, come back later (crabs)
--   reward = fixed { item, min, max }   loot = one random pick { chance, item, min, max }
-- ===========================================================================================================
Config.Zones = {
  -- crops ------------------------------------------------------------------------------------------------
  orange = { label = "สวนส้ม", group = "crop", type = "node", center = vec3(2338.0, 4752.0, 36.0), radius = 22.0, count = 14, -- (guess)
    prop = "jtown_job_orange", tool = "farm_kit", anim = A.reach, hand = P.basket, ms = 4000,
    reward = { item = "orange", min = 2, max = 4 }, regrow = 120, steps = { "เด็ด", "ใส่ตะกร้า" }, blip = 285 },
  corn = { label = "ไร่ข้าวโพด", group = "crop", type = "node", center = vec3(2040.0, 4930.0, 41.0), radius = 26.0, count = 16, -- (guess)
    prop = "jtown_job_corn", tool = "farm_kit", anim = A.kneel, hand = P.basket, ms = 4000,
    reward = { item = "corn", min = 2, max = 3 }, regrow = 120, steps = { "หัก", "ใส่ตะกร้า" }, blip = 285 },
  grape = { label = "ไร่องุ่น", group = "crop", type = "node", center = vec3(-1880.0, 2110.0, 130.0), radius = 26.0, count = 14, -- (guess)
    prop = "jtown_job_grape", tool = "farm_kit", anim = A.kneel, hand = P.basket, ms = 4000,
    reward = { item = "grape", min = 3, max = 5 }, regrow = 120, steps = { "ตัดพวง", "ใส่ตะกร้า" }, blip = 285 },
  wheat = { label = "ทุ่งข้าวสาลี", group = "crop", type = "node", center = vec3(2140.0, 5100.0, 46.0), radius = 26.0, count = 16, -- (guess)
    prop = "jtown_job_wheat", tool = "farm_kit", anim = A.kneel, hand = P.basket, ms = 4000,
    reward = { item = "wheat", min = 3, max = 5 }, regrow = 120, steps = { "เกี่ยว", "มัดรวง" }, blip = 285 },
  tomato = { label = "แปลงมะเขือเทศ", group = "crop", type = "node", center = vec3(440.0, 6480.0, 29.0), radius = 18.0, count = 12, -- (guess)
    prop = "jtown_job_tomato", tool = "farm_kit", anim = A.kneel, hand = P.basket, ms = 4000,
    reward = { item = "tomato", min = 2, max = 4 }, regrow = 120, steps = { "เด็ด", "ใส่ตะกร้า" }, blip = 285 },

  -- animals ----------------------------------------------------------------------------------------------
  dairy = { label = "คอกวัวนม", group = "animal", type = "node", center = vec3(2440.0, 4780.0, 34.5), radius = 14.0, count = 6, -- (guess)
    ped = "a_c_cow", tool = "milk_bucket", anim = A.crouch, hand = P.bucket, ms = 5000,
    reward = { item = "milk_raw", min = 1, max = 2 }, regrow = 300, steps = { "รีดนม", "เทใส่ถัง" }, blip = 141 },
  cattle = { label = "คอกวัวเนื้อ", group = "animal", type = "node", center = vec3(2470.0, 4740.0, 34.5), radius = 12.0, count = 4, -- (guess)
    ped = "a_c_cow", tool = "butcher_knife", anim = A.crouch, hand = P.knife, ms = 7000,
    reward = { item = "beef", min = 2, max = 3 }, regrow = 600, steps = { "เชือด", "ชำแหละ", "เก็บเนื้อ" }, blip = 141 },
  pigs = { label = "คอกหมู", group = "animal", type = "node", center = vec3(2500.0, 4790.0, 34.5), radius = 10.0, count = 5, -- (guess)
    ped = "a_c_pig", anim = A.crouch, ms = 4500,
    reward = { item = "pig_live", min = 1, max = 1 }, regrow = 300, steps = { "ไล่จับ", "อุ้ม" }, blip = 141 },
  chickens = { label = "เล้าไก่", group = "animal", type = "node", center = vec3(-62.9, 6241.5, 31.1), radius = 7.0, count = 6,
    ped = "a_c_hen", anim = A.crouch, ms = 3500,
    reward = { item = "alive_chicken", min = 1, max = 2 }, regrow = 180, steps = { "ไล่จับ", "จับใส่กรง" }, blip = 141 },
  eggs = { label = "รังไข่", group = "animal", type = "node", center = vec3(-52.0, 6255.0, 31.1), radius = 6.0, count = 8, -- (guess)
    prop = "jtown_job_eggnest", tool = "egg_basket", anim = A.kneel, hand = P.eggbasket, ms = 3000,
    reward = { item = "egg", min = 2, max = 4 }, regrow = 180, steps = { "เก็บไข่" }, blip = 141 },

  -- sea --------------------------------------------------------------------------------------------------
  fishing = { label = "จุดตกปลา", group = "sea", type = "area", center = vec3(-1847.0, -1250.0, 8.6), radius = 25.0, -- (guess)
    tool = "fishing_rod", toolBreak = 0.05, use = "fish_bait", anim = A.fish, hand = P.rod, ms = 9000,
    struggle = { presses = 8, text = "ปลาติดเบ็ด! กด E รัว ๆ" },
    loot = {
      { chance = 0.70, item = "fish", min = 1, max = 1 },
      { chance = 0.10, item = "fish_rare", min = 1, max = 1 },
    }, steps = { "โยนเบ็ด", "รอปลากิน", "ดึงขึ้น" }, blip = 68 },
  crabs = { label = "หาดดักปู", group = "sea", type = "trap", center = vec3(-1740.0, -1185.0, 1.5), radius = 30.0, -- (guess)
    trap = "crab_trap", trapProp = "jtown_job_crabtrap", waitMin = 180, waitMax = 300, maxTraps = 3, trapBreak = 0.02,
    reward = { item = "crab", min = 2, max = 5 }, anim = A.crouch, ms = 3000, blip = 68 },

  -- materials --------------------------------------------------------------------------------------------
  forest = { label = "ป่าตัดไม้", group = "material", type = "node", center = vec3(-552.2, 5326.9, 72.6), radius = 35.0, count = 14,
    prop = "jtown_job_tree", fall = true, tool = "axe", toolBreak = 0.02, anim = A.hammer, hand = P.axe, ms = 7000,
    reward = { item = "wood", min = 2, max = 3 }, regrow = 240, steps = { "ฟัน", "ฟัน", "ต้นล้ม!" }, blip = 77 },
  quarry = { label = "เหมืองหิน", group = "material", type = "node", center = vec3(2962.4, 2746.2, 42.4), radius = 30.0, count = 14,
    prop = "jtown_job_rock", tool = "pickaxe", toolBreak = 0.02, anim = A.hammer, hand = P.pickaxe, ms = 7000,
    reward = { item = "stone", min = 2, max = 3 }, regrow = 240, steps = { "ทุบ", "ทุบ", "เก็บหิน" }, blip = 618 },
  scrapyard = { label = "ลานเศษเหล็ก", group = "material", type = "node", center = vec3(-460.0, -1700.0, 18.8), radius = 25.0, count = 12, -- (guess)
    prop = "jtown_job_scrap", clear = 3.0, tool = "work_gloves", anim = A.dig, ms = 6000,
    reward = { item = "scrap_metal", min = 2, max = 4 }, regrow = 240, steps = { "คุ้ย", "งัด", "เก็บเศษเหล็ก" }, blip = 527 },
}

-- ===========================================================================================================
-- processing stations. inputs / outputs: { item = count }. random = pick ONE of these by chance.
-- extra = extra outputs, each rolled on its own { item, min, max, chance }
-- ===========================================================================================================
Config.Stations = {
  farm = { label = "โรงแปรรูปไร่", pos = vec3(2416.0, 4993.0, 46.2), blip = 478, recipes = { -- (guess)
    { label = "น้ำส้มคั้น", inputs = { orange = 5, empty_bottle = 1 }, outputs = { orange_juice = 1 } },
    { label = "น้ำส้มแพ็คลัง", inputs = { orange_juice = 4 }, outputs = { orange_pack = 1 } },
    { label = "ข้าวโพดกระป๋อง", inputs = { corn = 4, tin_can = 1 }, outputs = { corn_can = 1 } },
    { label = "ลังข้าวโพด", inputs = { corn_can = 6 }, outputs = { corn_box = 1 } },
    { label = "น้ำองุ่น", inputs = { grape = 6 }, outputs = { grape_juice = 1 } },
    { label = "ไวน์", inputs = { grape_juice = 3, empty_bottle = 1 }, outputs = { wine = 1 } },
    { label = "แป้ง", inputs = { wheat = 5 }, outputs = { flour = 1 } },
    { label = "ขนมปัง", inputs = { flour = 2, water = 1 }, outputs = { bread = 2 } },
    { label = "ซอสมะเขือเทศ", inputs = { tomato = 5 }, outputs = { tomato_sauce = 1 } },
    { label = "ลังซอส", inputs = { tomato_sauce = 4 }, outputs = { sauce_box = 1 } },
    { label = "นมพาสเจอร์ไรส์", inputs = { milk_raw = 2, empty_bottle = 1 }, outputs = { milk_bottle = 1 } },
    { label = "ชีส", inputs = { milk_bottle = 4 }, outputs = { cheese = 1 } },
    { label = "ไข่แผง", inputs = { egg = 10 }, outputs = { egg_pack = 1 } },
  } },
  slaughter = { label = "โรงเชือด", pos = vec3(-78.0, 6229.1, 31.1), blip = 273, recipes = {
    { label = "ชำแหละหมู", inputs = { pig_live = 1 }, tool = "butcher_knife", outputs = { pork = 3 }, ms = 5000 },
    { label = "ไส้กรอก", inputs = { pork = 3 }, outputs = { sausage = 2 } },
    { label = "สเต๊กแพ็ค", inputs = { beef = 3 }, outputs = { steak_pack = 1 } },
    { label = "ชำแหละไก่", inputs = { alive_chicken = 1 }, tool = "butcher_knife", outputs = { slaughtered_chicken = 1 } },
    { label = "ไก่แพ็ค", inputs = { slaughtered_chicken = 4 }, outputs = { packaged_chicken = 1 } },
  } },
  dock = { label = "โรงแปรรูปท่าเรือ", pos = vec3(-1820.0, -1220.0, 13.0), blip = 356, recipes = { -- (guess)
    { label = "แล่ปลา", inputs = { fish = 1 }, tool = "butcher_knife", outputs = { fish_fillet = 2 } },
    { label = "แล่ปลาหายาก", inputs = { fish_rare = 1 }, tool = "butcher_knife", outputs = { fish_fillet = 4 } },
    { label = "ปลากระป๋อง", inputs = { fish_fillet = 5, tin_can = 1 }, outputs = { fish_can = 1 } },
    { label = "ปูต้ม", inputs = { crab = 3 }, outputs = { crab_boiled = 2 } },
    { label = "ปูแพ็คลัง", inputs = { crab_boiled = 6 }, outputs = { crab_pack = 1 } },
  } },
  sawmill = { label = "โรงเลื่อย", pos = vec3(-501.4, 5280.5, 80.6), blip = 77, recipes = {
    { label = "ไม้แปรรูป", inputs = { wood = 2 }, outputs = { cutted_wood = 1 } },
    { label = "ไม้แพ็ค", inputs = { cutted_wood = 4 }, outputs = { packaged_plank = 1 } },
  } },
  washer = { label = "จุดล้างหิน", pos = vec3(289.2, 2862.9, 43.6), blip = 618, recipes = {
    { label = "ล้างหิน", inputs = { stone = 3 }, outputs = { washed_stone = 1 } },
  } },
  smelter = { label = "โรงหลอม", pos = vec3(1109.1, -2007.9, 31.0), blip = 436, recipes = {
    { label = "หลอมแร่ (สุ่ม)", inputs = { washed_stone = 1 }, random = {
      { chance = 0.50, item = "iron", count = 1 }, { chance = 0.35, item = "copper", count = 1 },
      { chance = 0.12, item = "gold", count = 1 }, { chance = 0.03, item = "diamond", count = 1 },
    }, ms = 4500 },
    { label = "แผ่นเหล็ก", inputs = { iron = 4 }, outputs = { steel_plate = 1 }, ms = 5000 },
  } },
  scrapsort = { label = "คัดแยกเศษเหล็ก", pos = vec3(-440.0, -1690.0, 19.0), blip = 527, recipes = { -- (guess)
    { label = "คัดแยกเศษเหล็ก", inputs = { scrap_metal = 5 }, extra = {
      { item = "iron", min = 1, max = 2, chance = 1.0 }, { item = "aluminum", min = 1, max = 2, chance = 1.0 },
      { item = "copper", min = 1, max = 1, chance = 0.5 },
    }, ms = 4500 },
  } },
}

Config.Text = {
  prompt = "[E] %s",
  stationPrompt = "[E] %s",
  noTool = "ต้องมี%s",
  noUse = "ต้องมี%s",
  full = "กระเป๋าเต็ม (%s)",
  notReady = "ยังไม่พร้อม รอสักครู่",
  busy = "กำลังทำอย่างอื่นอยู่",
  got = "ได้ %s x%d",
  nothing = "ไม่ได้อะไรเลย",
  toolBroke = "%sพัง!",
  noInputs = "วัตถุดิบไม่พอ",
  trapPlaced = "วางลอบแล้ว กลับมากู้ใน %d นาที",
  trapMax = "วางลอบได้สูงสุด %d อัน",
  trapZone = "ต้องวางลอบในเขตหาดดักปู",
  trapNotReady = "ลอบยังไม่พร้อม (อีก %d วินาที)",
  trapPrompt = "[E] กู้ลอบ",
  chooseRecipe = "เลือกสิ่งที่จะทำ",
  safeZone = "เขตปลอดภัย",
  stop = "หยุด",
  moved = "ย้าย %s มาที่ตำแหน่งนี้แล้ว",
  -- auto-farm card
  noCard = "ต้องมีบัตรออโต้ฟาร์ม (ซื้อที่ร้านบัตรออโต้ฟาร์ม)",
  cardOn = "เปิดใช้บัตรออโต้ฟาร์มแล้ว (%s)",
  cardPerm = "คุณมีบัตรออโต้ฟาร์มถาวรอยู่แล้ว",
  cardLeft = "บัตรออโต้ฟาร์ม: %s",
  cardNone = "คุณยังไม่มีบัตรออโต้ฟาร์ม",
  cardExpired = "บัตรออโต้ฟาร์มหมดอายุแล้ว",
  shopPrompt = "[E] %s",
  shopTitle = "บัตรออโต้ฟาร์ม (ฟาร์มอัตโนมัติจุดเดียว)",
  bought = "ซื้อ %s แล้ว — กดใช้ในกระเป๋าเพื่อเปิดบัตร",
  noMoney = "เงินสดไม่พอ",
  autoPrompt = "[G] ออโต้ฟาร์ม",
  autoChoose = "ออโต้ฟาร์ม: เก็บกี่ชิ้น",
  autoFull = "จนเต็มกระเป๋า",
  autoStart = "เริ่มออโต้ฟาร์ม %s",
  autoDone = "ออโต้ฟาร์มครบเป้าแล้ว",
  autoStopped = "หยุดออโต้ฟาร์ม",
  autoNoZone = "ต้องอยู่ในเขตฟาร์ม",
  autoWaiting = "รอผลผลิตงอกใหม่",
  autoNextEnd = "ครบแล้วหยุด",
  perm = "ถาวร",
  -- auto-farm card type 2
  card2Left = "บัตรออโต้ฟาร์ม VIP: %s",
  card2On = "เปิดใช้บัตรออโต้ฟาร์ม VIP แล้ว (%s)",
  card2Perm = "คุณมีบัตรออโต้ฟาร์ม VIP ถาวรอยู่แล้ว",
  modeTitle = "ออโต้ฟาร์ม",
  modeHere = "ฟาร์มจุดนี้ (แบบ 1)",
  modeQueue = "ตั้งคิว + ขับรถให้ (VIP)",
  queueTitle = "คิวออโต้ฟาร์ม (%d/%d)",
  queueAddZone = "➕ เพิ่มจุดฟาร์ม",
  queueAddStation = "➕ เพิ่มไปโรงแปรรูป",
  queueRemove = "➖ ลบขั้นสุดท้าย",
  queueStart = "▶ เริ่ม (ต้องนั่งคนขับในรถ)",
  queueEmpty = "ยังไม่มีขั้นในคิว",
  queueNeedCar = "ต้องนั่งที่คนขับในรถก่อนเริ่ม",
  stepProcess = "แปรรูป: %s",
  driving = "กำลังขับไป %s",
  stuck = "รถติด กำลังถอยหาทางใหม่ (%d/%d)",
  stuckGiveUp = "รถติด ขับออกเองแล้วกด G เริ่มคิวใหม่",
  carGone = "รถหายหรือพัง หยุดออโต้ฟาร์ม",
  stashed = "เก็บ %s x%d ไว้ในรถ",
  carFull = "ที่เก็บในรถเต็ม ข้ามไปขั้นถัดไป",
  unstashed = "เอาของจากรถออกมา %d ชิ้น",
  processing = "กำลังแปรรูปที่ %s",
  queueDone = "ทำคิวออโต้ฟาร์มครบแล้ว",
  protectOn = "🛡 โหมดป้องกันระหว่างออโต้: ชน/ยิง/ลากออกจากรถไม่ได้",
  -- rented farm truck
  rentTitle = "เช่ารถไร่ (มัดจำ $%s)",
  rentDesc = "คืนที่นี่สภาพดี = ได้มัดจำคืน · พัง x%d · หาย x%d",
  rentReturn = "คืนรถเช่า",
  rentCargo = "รับของที่ค้างในรถเช่า (%d ชิ้น)",
  rentDone = "เช่ารถไร่แล้ว — ทะเบียน %s",
  rentHave = "คุณเช่ารถไร่อยู่แล้ว",
  rentBlocked = "จุดจอดรถเช่ามีรถขวางอยู่",
  rentNone = "คุณไม่ได้เช่ารถไร่อยู่",
  rentFar = "ต้องจอดรถเช่าไว้ใกล้ร้านก่อนคืน",
  rentBack = "คืนรถเรียบร้อย ได้มัดจำคืน $%s",
  rentBackDamaged = "รถเสียหาย ไม่ได้มัดจำคืน และปรับเพิ่ม $%s",
  rentLost = "รถเช่าหาย/พัง ปรับ $%s",
  rentAbandoned = "ไม่ได้คืนรถเช่า (จอดทิ้งที่อื่น) ไม่ได้มัดจำคืน",
  cargoLeft = "ของที่เหลือในรถเช่า %d ชิ้น รับได้ที่ร้านบัตรออโต้ฟาร์ม",
  unreachable = "เดินเข้า %s ไม่ได้ ข้ามขั้นนี้",
  carDamaged = "รถเสียหายหนัก ซ่อมก่อนแล้วค่อยเริ่มคิวใหม่",
  lowFuel = "น้ำมันใกล้หมด เติมก่อนแล้วค่อยเริ่มคิวใหม่",
  carWater = "รถตกน้ำ หยุดออโต้ฟาร์ม",
  autoNeed = "ของหรือเครื่องมือไม่พอ หยุดออโต้ฟาร์ม",
  goBuy = "ไปซื้อ %s x%d",
  goAtm = "ไปถอนเงิน $%s",
  supplyBought = "ซื้อ %s x%d ($%s)",
  withdrawn = "ถอนเงิน $%s",
  noMoneyFor = "เงินไม่พอซื้อ %s",
  noShopFor = "ไม่มีร้านขาย %s",
  buyFailed = "ซื้อ %s ไม่สำเร็จ",
  noRoad = "หาถนนไปจุดนี้ไม่เจอ หยุดคิว",
  relocated = "ย้ายจุด %s มาตรงที่เดินถึงได้แล้ว",
}
