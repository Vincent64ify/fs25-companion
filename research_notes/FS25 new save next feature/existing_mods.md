# Existing FS25/FS22 info mods and companion apps (evidence of demand)

Research date: 2026-12-02. Popularity signals: FS25 ModHub shows a star rating and a rating count, but no download count (the "most downloaded" sort shows no numbers) — [ModHub most downloaded](https://www.farming-simulator.com/mods.php?title=fs2025&filter=mostDownloaded&page=0). Rating count is used below as the popularity proxy. GitHub stars came from the GitHub search API on 2026-12-02. Game API names came from shallow clones of the public repos, grepped for `g_*` managers and `:get*()` calls.

## Which info/HUD mods are most popular on FS25 ModHub and GitHub?

### Takeaway
The most-rated FS25 info mods put more detail on the in-game info box: Additional Field Info (1,422 ratings), Info Display Extension (1,713) and Extended Game Infodisplay (1,001). Next come smaller "overview" and "alert" mods for farmland, animal feed, productions, prices and finance, at about 20–300 ratings each. The big GitHub projects are automation and realism mods (Courseplay 944 stars, AutoDrive 692, EnhancedVehicle 296, Advanced Damage System 342). Among info-only mods on GitHub, Info Display Extension leads with 100 stars.

### Cited Findings

**Info-box / HUD extensions (highest rating counts in the info category)**
- **Info Display Extension** (Achimobil), ModHub 4.8 (1,713 ratings), mod_id 303731 — [ModHub search "info"](https://www.farming-simulator.com/mods.php?title=fs2025&searchMod=info&page=0). It extends the info HUD for silos, productions (also in the production menu), animal barns, dung heaps, trees, and vehicles and implements. v1.2.3.0 shows up to 8 vehicle fill levels, up from 5 — [KingMods](https://www.kingmods.net/en/fs25/mods/58031/info-display-extension). GitHub `Achimobil/FS25_InfoDisplayExtension`: 100 stars — [GitHub](https://github.com/Achimobil/FS25_InfoDisplayExtension). FS22 version: 15 stars — [GitHub](https://github.com/Achimobil/FS22_InfoDisplayExtension).
- **Additional Field Info** (yumi), ModHub 4.9 (1,422), mod_id 304980 — [ModHub search "info"](https://www.farming-simulator.com/mods.php?title=fs2025&searchMod=info&page=0). In the field info panel it adds the area of each field in the farmland, the farmland area, price per ha/acre for land you don't own, potential harvest quantity and yield for ready fields, and crop growth stage. It also handles field area with Precision Farming — [GitHub README](https://github.com/yumi-modding/FS25_additionalFieldInfo), 74 stars. FS22 version: 16 stars.
- **Extended Game Infodisplay** (Peppie84), ModHub 4.8 (1,001), released 21.02.2025. It adds the year under the date, current temperature with a rising/steady/falling trend arrow, and the day's min/max temperature — [ModHub](https://www.farming-simulator.com/mod.php?mod_id=306015&title=fs2025). GitHub: 33 stars — [GitHub](https://github.com/Peppie84/FS25_ExtendedGameInfoDisplay).
- **Production Info Hud** (Achimobil), ModHub 4.1 (140), mod_id 313960 — [ModHub search "info"](https://www.farming-simulator.com/mods.php?title=fs2025&searchMod=info&page=0). An on-screen list of productions and husbandries that will soon run out of an input or fill an output, sorted by time left. v1.3.0 adds a menu page showing, per fill type, what productions make and use and whether it is kept, distributed or sold — [KingMods](https://www.kingmods.net/en/fs25/mods/64819/production-info-hud), [modland](https://www.modland.net/fs25-mods/gameplay/production-info-hud.html). GitHub: 40 stars (FS22: 17).
- Other "info" listings: Field Detail Hud Infos 4.6 (93); Extended Mission Info 4.5 (122); Feed Calculator 4.7 (54); Build Menu: Husbandry Storage Info 4.6 (34); Additional Vehicle Info 4.6 (22); Wildlife Feeder Infos 4.7 (33) — [ModHub search "info"](https://www.farming-simulator.com/mods.php?title=fs2025&searchMod=info&page=0).
- **Simple Inspector** (JTSage), ModHub 4.8 (169), released 20.03.2025. A HUD overlay listing owned (or all) vehicles with speed, fuel, on-field and field number, who is driving (AI, AutoDrive, Courseplay, a user), Courseplay/AutoDrive time left, fill levels of the vehicle and its implements, and a damage warning above a threshold — [ModHub](https://www.farming-simulator.com/mod.php?mod_id=307883&title=fs2025). FS22 had ProductionInspector by the same author — [GitHub](https://www.github.com/jtsage/FS22_ProductionInspector).

**Overview / dashboard menus (in game)**
- Farmland Overview (Fetty42) 4.6 (231); Animal Food Overview (Fetty42) 4.7 (140); Placeable Overview (Fetty42) 4.6 (40); Animal Storage Overview 4.4 (11); Production Advisor (NYKK3) 4.6 (93); Sell To The Best Bidder (NYKK3) 4.5 (113); Productions Manager 4.1 (69); Livestock Monitor 3.9 (39); Animal Planner 3.9 (23); Workplan 3.9 (35); Field Overview 3.3 (20) — [ModHub search "overview"](https://www.farming-simulator.com/mods.php?title=fs2025&searchMod=overview&page=0).
- **Farm Operations Dashboard** (VeteranModding), 4.5 (31), v1.1.0.0, released 20.07.2026. A menu page with these tabs: Overview (finance, owned fields, pens, productions, contracts, price opportunities, vehicles); Plan (weather/event context, work windows, task dependencies, suggested equipment); Fields (harvest-ready/growing/plowed/withered/harvested, with "Watch" then "Urgent" harvest urgency taken from the map's crop calendar); Animals (food and health); Productions (output storage and input supply); Prices (max-price alerts); Pallets (totals by product); Vehicles (fuel, wear, hours, use state) — [ModHub](https://www.farming-simulator.com/mod.php?mod_id=364188&title=fs2025).
- Production listings: Production Control 4.4 (195), Production Watcher 4.5 (16), Production Schedule 4.4 (8) — [ModHub search "production"](https://www.farming-simulator.com/mods.php?title=fs2025&searchMod=production&page=0). Multi Production Monitor (production plus livestock HUD) — [KingMods](https://www.kingmods.net/en/fs25/mods/81445/multi-production-monitor).

**Prices / economy**
- Seasonal Prices (w33zl) 4.7 (451); Guaranteed Crop Prices 4.3 (1,582); Better Placeable Sell Prices 4.8 (168); Price Alert 3.4 (41); Price Menu Filters 4.5 (15); Market Price Helper (Pat95) 2.8 (54) — [ModHub search "price"](https://www.farming-simulator.com/mods.php?title=fs2025&searchMod=price&page=0).
- **Market Price Helper** (FS25_PriceTicker) shows the best price and station per fill type, a HUD (off/mini/alarm-only), trend arrows and small curves from the game's seasonal price history, a price-quality rating, a "sell now" advice, the expected seasonal maximum, the possible gain from waiting, and green price alerts — [KingMods](https://www.kingmods.net/en/fs25/mods/79555/market-price-helper), [modland changelog](https://www.modland.net/de/fs25-mods/gameplay/market-price-helper.html/changelog).
- VehicleFruit Hud shows the best sell price and station for what the vehicle carries — noted in [search results for Market Price Helper (fs25.net)](https://fs25.net/market-price-helper-v1-0-2/) (seen only in a search snippet, not fetched).

**Finance / statistics**
- Net Worth Tracker 4.3 (71); Yield Tracker 3.9 (106); Economic History 3.8 (16); Farm Year In Review 2.1 (33); Extended Finances 4.1 (58); Bank And Credit (Squallqt) 4.3 (132); Invoices (Squallqt) 4.7 (108); Hire Purchasing (Ozz) 4.8 (494) — [ModHub search "finance"](https://www.farming-simulator.com/mods.php?title=fs2025&searchMod=finance&page=0).
- Financial Dashboard 2.0 (GitHub `pantonFDT`) adds an ESC-menu page that keeps balance history per save, with 7/30/60-day views and balance/inflow/outflow graphs. It works out transactions from sampled balance changes; single player only — [GitHub](https://github.com/pantonFDT/FS25_Financial_Dashboard).

**Crop rotation / planning**
- Crop Rotation (Chissel) 4.6 (295); Realistic Crop Rotation (Squallqt) 4.5 (116) — [ModHub search "rotation"](https://www.farming-simulator.com/mods.php?title=fs2025&searchMod=rotation&page=0). Realistic Crop Rotation keeps the last 4 rotation entries per field, and its planner warns when a crop returns too soon and checks crop-family diversity — [KingMods](https://www.kingmods.net/en/fs25/mods/83006/realistic-crop-rotation), [GitHub](https://github.com/Squallqt/FS25_RealisticCropRotation).
- Crop Rotation Pro (3–7-year planner) — [KingMods](https://www.kingmods.net/en/fs25/mods/78338/crop-rotation-pro). KTD AGRAR Crop Planner, a standalone Windows map-click planner — [KingMods](https://www.kingmods.net/en/fs25/mods/78487/crop-planner-program).

**Contracts** (we already cover these)
- Contract Boost 4.5 (904); Better Contracts (Mmtrx) 4.1 (458); Supply & Transport Contracts 3.4 (264); Refresh Contracts 3.7 (196) — [ModHub search "contract"](https://www.farming-simulator.com/mods.php?title=fs2025&searchMod=contract&page=0). GitHub: BetterContracts 140 stars, ContractBoost 112 stars.

**Animals**
- Animal Food Overview 4.7 (140), Animals Display 2.8 (40), Animal Planner 3.9 (23), Animal Storage Overview 4.4 (11) — [ModHub search "animal"](https://www.farming-simulator.com/mods.php?title=fs2025&searchMod=animal&page=0).
- Zildo's Animal Panel (GitHub, 0 stars): one line per barn with head count, days of feed (green >3, yellow ≤3, red ≤1), milk/slurry/manure storage %, daily production rates, and a red banner when a barn has ≤1 day of feed. The README says it was built because "the base game makes you walk into every barn" — [GitHub](https://github.com/grantdv/FS25_ZildosAnimalPanel).

**GitHub top FS25 repos by stars (for scale)**
- Courseplay 944, UniversalAutoload 694, AutoDrive 692, AdvancedDamageSystem 342, EnhancedVehicle 296, RealisticLivestock 250, RealisticWeather 161, BetterContracts 140, RedTape 125, MoistureSystem 124, SoilFertilizer 119, ContractBoost 112, InfoDisplayExtension 100 — [GitHub search FS25 in:name](https://github.com/search?q=FS25+in%3Aname&type=repositories&s=stars).

### Inferences
- The best-rated info mods answer the "what am I looking at right now?" question: the field, silo, barn or vehicle under the player. Players want that information without opening menus.
- Many small overview mods for prices, animal feed, production shortfalls and finance history show recurring demand. None of them stands out, so the space is fragmented.
- Rating counts may undercount mods that are on GitHub only, or on KingMods/modhoster, which ModHub does not list.

### Gaps
- ModHub shows no download numbers for FS25 mods, so ratings are the only ModHub signal.
- Not checked: whether EnhancedVehicle, Courseplay and AutoDrive are on FS25 ModHub, and their rating counts. GitHub stars are used for these instead.
- Not found: a dedicated FS25 weather forecast mod (searched indirectly). Weather appears inside the dashboards and Extended Game Infodisplay.

## Any external companion apps or web dashboards for FS22/FS25?

### Takeaway
At least 8 FS25 second-screen web or desktop dashboards exist, all young and with few stars (0–35). FarmHub/Farm Dashboard is the most developed (2,198 commits, 177 companion-mod collectors). FS25 Companion by leLuxo is the closest match to our concept: map, field next-step, sell/wait advice, contracts, to-do list and alerts on a tablet. No mainstream winner has emerged.

### Cited Findings
- **FarmHub / FS25 Farm Dashboard** (WizardlyPayload; continues Josh Walki's FarmDashboard). A free Windows app plus a mod: save overview, fields and soil, vehicles and fleet map, pastures, productions, storage, economy, weather, alerts and orchards. It is read-only ("does not plant, buy, repair…"). V5 app 5.3.0 / mod 5.2.0.0, 2 stars, 2,198 commits — [GitHub wiki](https://github.com/WizardlyPayload/FarmHub/wiki), [README](https://github.com/WizardlyPayload/FarmHub). Its mod has 177 companion-page collectors for other mods, for example BetterContracts, AdvancedDamageSystem, Animal Food Overview, Bank and Credit, Hire Purchasing, RedTape, AutoSellSilo and BaleBatchTracker — repo `FS25_FarmDashboard_Mod/src/companionPages`.
- **FS25 Companion by leLuxo** (`leluxo75/FS25-Companion`, 3 stars). A companion on a 2nd screen, tablet or phone: a game-like map, field cards with the **next step** and current work, buying fields and buildings, grouped and renamed buildings, **stock with prices and Sell/Wait/Keep advice**, contracts, a **to-do list**, alerts (including a stopped worker), who-is-doing-what, markers and teleport, and Twitch chat. In game: road GPS, a minimap and info blocks. Also an OBS stream overlay — [GitHub](https://github.com/leluxo75/FS25-Companion).
- **FS25 FarmMonitor** (`Cypris2010`, 5 stars). A Lua mod exports JSON; a Go server pushes it by SSE to a web dashboard. Views: Overview (KPI tiles and a list of alerts by priority, weather with 6 h forecast and 7-day outlook, season), Fleet (speed, fuel, AdBlue, battery, damage, driver, hours, AutoDrive state), Map, Fields, Productions, Husbandries, Goods, Silos & Storage, and Alerts sorted by severity. Export rate: vehicles every 2 s; silos, productions and animals every 10 s; weather every 30 s; fields every 60 s — [GitHub](https://github.com/Cypris2010/FS25_FarmMonitor).
- **fs25-dashboard** (`sapavlisna`, 4 stars, Czech/English). Vehicles (fuel, AdBlue, hours, condition %, AI/CP/AD jobs, implement fill with a flash on change); animals (feed, water, straw, milk/manure, low warnings); fields (owner, crop, growth %, **days to harvest**, fertilizer/lime/plow); silos and productions; **sell prices filtered to what you have in stock**; a **field calendar (Gantt) with crop rotation per field that plans the work** (plow, lime, sow, two fertilizer passes, roll, weed window, harvest); a live map; a mobile layout; **browser notifications** (low fuel, low feed, field ready to harvest, field empty for a long time, seasonal price peak) — [GitHub](https://github.com/sapavlisna/fs25-dashboard).
- **FarmDash** (`tweetgeek`, 0 stars). A FastAPI and Vue app that parses the save XMLs (careerSavegame, farms, fields, vehicles, environment, economy, storages): overview, fields, vehicles, weather forecast, crop prices with trends, storage — [GitHub](https://github.com/tweetgeek/FS25_FarmDash).
- **Project AURA / FS25-Dashboard** (`Mommers-Co`, 35 stars, marked prototype/WIP): planned features include a farm-efficiency score, live finances (cash, debt, land value), a forecast timeline against crop stages, "Top 5" priority alerts (loan due, fuel <10%), GIS layers (yield, soil, growth), per-field application history, a task Kanban, recurring checklists and notes — [GitHub](https://github.com/Mommers-Co/FS25-Dashboard).
- **FS25 Farmhand mod** (FlowKits, MIT). It streams speed, fuel, fill levels, fleet, contracts, animals, production, prices and weather, and accepts commands such as lowering the implement or setting cruise. It is the data source for a **paid Stream Deck plugin** — [GitHub](https://github.com/getflowkits/fs25-farmhand-mod).
- **In-game tablets**: FarmTablet (tisonK) v2.5.3.0 with 15 apps (dashboard and stats, fields, animals, fleet, workshop, contracts); Farm Management Tablet (balance, income, fields, vehicles, weather widgets); FarmLink RP tablet (beta, 12 apps) — [KingMods Farm Tablet](https://www.kingmods.net/en/fs25/mods/74122/farm-tablet), [modhoster](https://www.modhoster.com/mods/farm-management-tablet), [KingMods FarmLink](https://www.kingmods.net/en/fs25/mods/84733/farmlink-rp-farm-management-tablet).
- **External GPS** (KingMods WIP): controls GPS guidance from a tablet or phone browser (map, set A/B, heading, width, engage/disengage) — the same idea as our steering page — [KingMods](https://www.kingmods.net/en/fs25/work-in-progress/2033/external-gps).
- Other small repos: FarmMate, FarmSiM-manager (desktop planner), farmhand API, AgriVision-FS25, joshschools/fs25-dashboard (dedicated-server web API proxy), Fynntastisch/ls25_dashboard, AstroSimDashboard (an STM32 hardware dashboard) — [GitHub search "farming simulator dashboard"](https://github.com/search?q=farming+simulator+dashboard&type=repositories&s=stars).
- **Dedicated server**: the server exposes `/feed/dedicated-server-stats.xml` (with an access code). Discord bots poll it about once a minute — [djwoodz Discord bot](https://awesome.ecosyste.ms/projects/github.com%2Fdjwoodz%2Ffarming-simulator-discord-bot). The web interface runs on port 8080 — [ZAP-Hosting guide](https://zap-hosting.com/guides/docs/vserver-windows-fs-22).
- Caution: some "companion"/"mod menu" repos with high stars (e.g. "farming-simulator-25-mod-menu" 163 stars, "fs-companion-hub" 56) are trainer/cheat listings with very recent pushes. They look like spam or malware bait and should be ignored as demand evidence — [GitHub search](https://github.com/search?q=farming+simulator+companion&type=repositories&s=stars).

### Inferences
- The second-screen niche is crowded with hobby projects, but none has real traction (all ≤35 stars). Being polished and reliable can set a product apart.
- Almost all of them are **read-only**. Only leLuxo (buying, teleport), Farmhand (implement/cruise) and External GPS send actions back, so our control features are uncommon.
- Our feature set already exceeds most of them on the map, controls, GPS and contracts. What they have that we don't: **storage/silos, productions, animals, prices with advice, alerts, a field calendar/planner, finances/loans, and to-do lists**.

### Gaps
- No usage numbers for any companion app (downloads of GitHub releases were not checked; FarmMonitor has a downloads badge whose value was not read).
- No SimHub FS25 dashboards were found in this pass. Reddit threads did not show up in search.

## Which features recur across them (signal of demand)?

### Takeaway
The features that recur most are: (1) **alerts / "what needs attention"** lists (feed running out, production input low or output full, fuel low, field ready, price peak), (2) **storage and silo inventory**, (3) **animals at a glance** (days of feed, outputs), (4) **sell-price overview with best station and sell/wait advice**, (5) **field status with next step and harvest timing**, (6) **vehicle fleet condition** (fuel, damage, hours), and (7) **weather forecast**. Planning tools (crop rotation calendar, to-do/plan board) and finance history come next.

### Cited Findings
| Feature | Appears in |
|---|---|
| Prioritised alerts / attention list | FarmMonitor Overview+Alerts; FarmHub alerts; Production Info Hud (sorted by time left); Zildo's red banner; sapavlisna browser notifications; Farm Ops Dashboard Watch/Urgent; AURA Top-5; leLuxo alerts — sources above |
| Silo / storage / pallet inventory | Info Display Extension; FarmMonitor Silos & Goods; FarmHub storage; FarmDash storage; sapavlisna silos; Farm Ops Dashboard pallets; leLuxo stocks |
| Animal feed/health/outputs | Animal Food Overview (140 ratings); Zildo; FarmMonitor Husbandries; sapavlisna; Farm Ops Dashboard; Feed Calculator (54) |
| Production input/output status | Production Info Hud; Production Advisor (93); Production Control (195); FarmMonitor; FarmHub |
| Prices: best station, trend, sell advice, alerts | Market Price Helper; Seasonal Prices (451); Price Alert; Sell To The Best Bidder (113); sapavlisna (stock-filtered, peak notification); leLuxo Sell/Wait/Keep; FarmDash trends; Farm Ops price opportunities |
| Field state, growth, days to harvest, next step | Additional Field Info (1,422); Field Detail Hud Infos (93); Farmland Overview (231); sapavlisna; leLuxo "next step"; Farm Ops harvest urgency |
| Crop rotation / field calendar | Crop Rotation (295); Realistic Crop Rotation (116); Crop Rotation Pro; sapavlisna Gantt; leLuxo rotation in field card |
| Fleet: fuel, damage/wear, hours, who drives | Simple Inspector (169); FarmMonitor; sapavlisna; FarmDash; Farm Ops; FarmHub |
| Weather forecast / temperature trend | Extended Game Infodisplay (1,001); FarmMonitor 6 h/7-day; FarmDash; AURA |
| Finance history / net worth / loans | Net Worth Tracker (71); Financial Dashboard; Economic History; Yield Tracker (106); AURA; FarmHub finance |
| Plans / to-dos | Workplan (35); Farm Ops Plan tab; leLuxo to-do; AURA Kanban |

### Inferences
- **For a new save**, the most useful gaps for us are: a **"what to do next" / attention list**, **land purchase info** (Additional Field Info's price per ha on unowned land and leLuxo's field buying show demand), **sell prices with best station** (money is tight early on), and **field next-step and harvest timing**. Animals, productions and finance matter more later in a save.
- An alerts/attention panel is the feature that ties the others together in nearly every dashboard.

### Gaps
- No direct user surveys or Reddit threads found that rank these features. The ranking is inferred from how often features recur and from ModHub rating counts.

## For open-source ones, which game classes/functions do they read?

### Takeaway
The dashboards share a common set of reads: `g_currentMission.economyManager` with `sellingStation:getEffectiveFillTypePrice`, `g_currentMission.productionChainManager:getProductionPointsForFarmId`, `husbandrySystem` placeables (`getFoodInfo`/`getHealthInfo`/`getHusbandryFillLevel`), `getAllFillLevels`/`getFillLevels` for storage, `environment.weather.forecast`, `vehicle:getDamageAmount`/`getWearTotalAmount`, `farm:getBalance`/`getLoan`/`farm.stats.finances(History)`, and `g_fieldManager.fields`/`g_farmlandManager.farmlands`. All are from grep of the cloned source; none is confirmed live in our `docs/GAME-API.md` by this research.

### Cited Findings
(Repos: [FarmHub](https://github.com/WizardlyPayload/FarmHub), [FarmMonitor](https://github.com/Cypris2010/FS25_FarmMonitor), [fs25-dashboard](https://github.com/sapavlisna/fs25-dashboard), [farmhand-mod](https://github.com/getflowkits/fs25-farmhand-mod), [InfoDisplayExtension](https://github.com/Achimobil/FS25_InfoDisplayExtension), [ProductionInfoHud](https://github.com/Achimobil/FS25_ProductionInfoHud), [ZildosAnimalPanel](https://github.com/grantdv/FS25_ZildosAnimalPanel), [additionalFieldInfo](https://github.com/yumi-modding/FS25_additionalFieldInfo), [AdvancedDamageSystem](https://github.com/id577/FS25_AdvancedDamageSystem), [RealisticCropRotation](https://github.com/Squallqt/FS25_RealisticCropRotation))
- **Prices**: `sellingStation:getEffectiveFillTypePrice` (FarmMonitor, FarmHub, farmhand, fs25-dashboard); `sellingStation.fillTypePrices`, `sellingStation.acceptedFillTypes`; `g_currentMission.economyManager.sellingStations`; `economyManager:getPricePerLiter`/`getPriceMultiplier`/`getCostPerLiter`; `getPriceForFillType` and `getStationFillTypePrice` (FarmHub); `economyManager.greatDemands` (farmhand, with a comment that it exists in game as of 22 Oct); `getPricePerMs` (farmhand, helper/AI wage).
- **Productions**: `g_currentMission.productionChainManager:getProductionPointsForFarmId` (ProductionInfoHud, FarmHub, farmhand, fs25-dashboard); `productionPoint.storage:getFillLevels`, `getProductionStatus`, `getOutputDistributionMode` (FarmMonitor, InfoDisplayExtension).
- **Storage**: `loadingStation:getAllFillLevels` (InfoDisplayExtension, FarmHub, fs25-dashboard); `spec.storage:getFillLevels`, `getCapacity`, `getSourceStorages`; `g_fillTypeManager:getFillTypeByIndex`/`getFillTypeTitleByIndex`/`getFillTypeNameByIndex`.
- **Animals**: `g_currentMission.husbandrySystem.placeables`, `husbandrySystem:getPlaceablesByFarm`, `husbandrySystem.clusterHusbandries` (FarmHub); `placeable:getFoodInfo`, `getHealthInfo`, `getWaterInfo`, `getStrawInfo`, `getClusters`, `getFoodTotal`, `getHusbandryFillLevel`/`getHusbandryCapacity` (FarmMonitor, InfoDisplayExtension); `getClusterHeadcount` (Zildo); `getMaxNumOfAnimals`, `getReproductionFactor`, `g_currentMission.animalSystem:getSubTypeByIndex`.
- **Vehicles**: `g_currentMission.vehicleSystem.vehicles`; `getDamageAmount` (FarmMonitor, FarmHub, farmhand, fs25-dashboard, ADS); `getWearTotalAmount` (FarmMonitor, ADS); `getOperatingTime`, `getFillUnitFillLevel/Capacity/FillType`, `getIsAIActive`, `getAttachedImplements`, `getCruiseControlState`.
- **Finance**: `farm:getBalance`, `farm:getLoan`/`farm.loan` (FarmHub, farmhand); `farm.stats.finances.statisticFieldLease` and `farm.stats.financesHistory` (FarmHub `FieldLeasingCollector.lua`); `farm.stats.npcJobs`/`jobsLeft`.
- **Weather**: `g_currentMission.environment.weather.forecast` (FarmMonitor, FarmHub, farmhand, fs25-dashboard, RealisticCropRotation); `getCurrentTemperature`, `getCurrentMinMaxTemperatures`, `getCurrentWeatherType`, `getNextWeatherType`, `getWeatherTypeName`.
- **Fields / land**: `g_fieldManager.fields`, `g_fieldManager.farmlandIdFieldMapping`, `g_farmlandManager.farmlands`, `g_farmlandManager:getFarmlandIdAtWorldPosition`; `g_missionManager:testHarvestField` and `getMaxCutLiters` for expected yield (additionalFieldInfo); `getYieldPotentialBySoilTypeIndex`, `getPhValueFromInternalValue`, `getNitrogenValueFromInternalValue` (fs25-dashboard, Precision Farming); `g_currentMission.fieldGroundSystem:getDensityMapData` (RealisticCropRotation, FarmMonitor).
- **Other approaches**: FarmDash reads save XMLs only (`economy.xml`, `storages.xml`, `farms.xml`, etc.), so it updates only on save — [FarmDash](https://github.com/tweetgeek/FS25_FarmDash). FarmMonitor writes JSON files per topic at different rates (2 s to 60 s) — [FarmMonitor](https://github.com/Cypris2010/FS25_FarmMonitor).

### Inferences
- Price, production, storage, animal and forecast data come from APIs that several independent mods use. That makes them low-risk candidates for our `mod/src/Api.lua`, but each still needs our own live check.
- `getEffectiveFillTypePrice` per selling station, plus `fillTypePrices`, is the consensus route for a "best price per fill type" table.

### Gaps
- The call signatures were not opened to check argument order (for example, whether `getEffectiveFillTypePrice(fillTypeIndex, toolType?)` takes extra arguments). Read the source lines before writing the spec.
- Market Price Helper (seasonal price history API) and Animal Food Overview source were not found on GitHub, so their APIs are unknown. The price history API probably lives on `economyManager` / `fillType.economy.history` — not verified.
