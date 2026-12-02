# FS25 game-script Lua API for candidate dashboard features (a)-(h)

Method and source quality, read first:
- GIANTS ships most of `dataS/scripts` in the SDK, but several core classes (EconomyManager, Farm, FarmStats, FinanceStats, Weather, WeatherForecast, Environment, StorageSystem, HusbandrySystem, GrowthSystem, PricingDynamics, GreatDemandSpecs, AnimalCluster) are **not** in the SDK sources. For these the only evidence is the **name list** from an in-game scan of globals in game version 1.25.1.0. That gives the class and function names but no signatures, return shapes or field names. Source: [fs25-lua-atlas README](https://github.com/Tim0219800/fs25-lua-atlas/blob/HEAD/README.md), with the scanned stubs in [stubs/1.25.1.0/releve/](https://github.com/Tim0219800/fs25-lua-atlas/tree/HEAD/stubs/1.25.1.0/releve).
- Classes that are in the SDK sources come with code in the community mirror of the official LUADOC: [umbraprior/FS25-Community-LUADOC](https://github.com/umbraprior/FS25-Community-LUADOC/tree/HEAD/docs/script). In that mirror, Farm.md and FarmManager.md list function names but have no code.
- The official GDN LUADOC index (gdn.giants-software.com/documentation_scripting_fs25.php) fetched with only a partial class list. I could not use it directly.
- The repo [Dukefarming/FS25-lua-scripting](https://github.com/Dukefarming/FS25-lua-scripting) ("FS25 dataS folder", Apr 2025) has only 267 Lua files and is incomplete. Of the files I looked for, it has the husbandry placeables, FieldState and FruitTypeDesc.
- Open-source FS25 mods cloned and grepped on 2026-12-02:
  - [Mmtrx/FS25_BetterContracts](https://github.com/Mmtrx/FS25_BetterContracts)
  - [Achimobil/FS25_InfoDisplayExtension](https://github.com/Achimobil/FS25_InfoDisplayExtension)
  - [Realistic-Farming/FS25_MarketDynamics](https://github.com/Realistic-Farming/FS25_MarketDynamics)
  - [HLLMR-VENTURES/FS25_RealisticMarketDemand](https://github.com/HLLMR-VENTURES/FS25_RealisticMarketDemand)
  - [rittermod/FS25_TransactionLog](https://github.com/rittermod/FS25_TransactionLog)
- **None of the names below is verified live in our mod.** All of them belong in the spec's Data contract table as "unverified". A name that appears both in GIANTS code (LUADOC) and in a working mod is the strongest candidate.

## (a) Sell prices per sell point and fill type, trends/history, great demands

### Takeaway
Two names are well supported: `g_currentMission.storageSystem:getUnloadingStations()` filtered on `isSellingPoint`, and `station:getEffectiveFillTypePrice(fillTypeIndex)`, which gives the price per liter and is what the game and several mods use. `sellingStation.fillTypePrices[fillType]` (nil when the fill type is not accepted) also exists. EconomyManager has functions for history and great demands, but their signatures and data shapes are unknown. `getAppropriatePrice`, `priceMultipliers`, `getCurrentPricingTrend` and `greatDemands` were not found anywhere.

### Cited Findings
- GIANTS' own PlaceableSilo code uses the sell-point pattern: it loops `g_currentMission.storageSystem:getUnloadingStations()`, filters on `unloadingStation.owningPlaceable ~= nil and unloadingStation.isSellingPoint and unloadingStation.acceptedFillTypes[fillTypeIndex]`, then calls `unloadingStation:getEffectiveFillTypePrice(fillTypeIndex)` (price > 0) — [LUADOC PlaceableSilo.md ~L66-76](https://github.com/umbraprior/FS25-Community-LUADOC/blob/HEAD/docs/script/Specializations/PlaceableSilo.md)
- BetterContracts checks `sellingStation.fillTypePrices[fillType] ~= nil` and then calls `sellingStation:getEffectiveFillTypePrice(fillType)` — [betterContracts.lua L624-628](https://github.com/Mmtrx/FS25_BetterContracts/blob/HEAD/betterContracts.lua#L624-L628)
- MarketDynamics and RealisticMarketDemand both hook `SellingStation.getEffectiveFillTypePrice` with `Utils.overwrittenFunction`, so price mods change what it returns. MarketDynamics notes the sell price goes through this function, not `EconomyManager.getPricePerLiter` — [MarketDynamics src/PriceHook.lua L10-87](https://github.com/Realistic-Farming/FS25_MarketDynamics/blob/HEAD/src/PriceHook.lua); [RealisticMarketDemand scripts/MarketDemandHooks.lua L9-71](https://github.com/HLLMR-VENTURES/FS25_RealisticMarketDemand/blob/HEAD/scripts/MarketDemandHooks.lua)
- MarketDynamics reads a base (vanilla) price with `economyManager:getPricePerLiter(fillTypeIndex, 0)`. The second argument's meaning is not documented — [PriceHook.lua L133-137](https://github.com/Realistic-Farming/FS25_MarketDynamics/blob/HEAD/src/PriceHook.lua)
- EconomyManager runtime functions (in-game scan, names only):
  - prices: `getPricePerLiter`, `getSellPrice`, `getBuyPrice`, `getPriceMultiplier`, `getCostPerLiter`
  - history: `getFillTypeHistoricPrice`, `getFillTypeSeasonalFactor`, `updateFillTypeHistory`, `sendPeriodFillTypeHistory`
  - great demands: `getGreatDemandById`, `getHasFillTypeGreatDemand`, `manageGreatDemands`, `startGreatDemand`, `stopGreatDemand`, `restartGreatDemands`, `updateGreatDemandsPDASpots`
  - selling stations: `addSellingStation`, `removeSellingStation`, `updateSellingStations`
  - time hooks: `hourChanged`, `dayChanged`, `periodChanged`, `minuteChanged`
  - Source: [releve/EconomyManager.lua](https://github.com/Tim0219800/fs25-lua-atlas/blob/HEAD/stubs/1.25.1.0/releve/EconomyManager.lua)
- `PricingDynamics` exists at runtime with `evaluate`, `evaluateForTrend`, `getBaseCurveTrend`, `evaluateCurve`, `update`, `startNewCycle` — [releve/PricingDynamics.lua](https://github.com/Tim0219800/fs25-lua-atlas/blob/HEAD/stubs/1.25.1.0/releve/PricingDynamics.lua)
- `GreatDemandSpecs` exists, with `setUpRandomDemand` and `getIsDateEarlier`. A network event `GreatDemandsEvent` also exists — [releve/GreatDemandSpecs.lua](https://github.com/Tim0219800/fs25-lua-atlas/blob/HEAD/stubs/1.25.1.0/releve/GreatDemandSpecs.lua); [releve/GreatDemandsEvent.lua](https://github.com/Tim0219800/fs25-lua-atlas/blob/HEAD/stubs/1.25.1.0/releve/GreatDemandsEvent.lua)
- In the SDK, SellingStation.lua shows only `loadFromXMLFile`, `registerXMLPaths`, `registerSavegameXMLPaths`, `loadSpecValueFillTypes` and `getSpecValueFillTypes`. The price methods that mods call at runtime are not in the SDK copy — [stubs/scripts/objects/SellingStation.lua](https://github.com/Tim0219800/fs25-lua-atlas/blob/HEAD/stubs/1.25.1.0/scripts/objects/SellingStation.lua)
- StorageSystem runtime functions: `getUnloadingStations`, `getLoadingStations`, `getStorages`, `getPalletBuyingStations`, `hasStorage` — [releve/StorageSystem.lua](https://github.com/Tim0219800/fs25-lua-atlas/blob/HEAD/stubs/1.25.1.0/releve/StorageSystem.lua)
- `getAppropriatePrice`, `priceMultipliers`, `getCurrentPricingTrend`, `greatDemands`, `fillTypePriceInfo` and `originalFillTypePrices` had **zero hits** in the atlas stubs, the LUADOC mirror and the five mods (grep, 2026-12-02).

### Inferences
- Per-station price list: iterate `storageSystem:getUnloadingStations()`, keep stations with `isSellingPoint` (and `owningPlaceable` for a display name), and for each `fillTypeIndex` in `acceptedFillTypes` or `fillTypePrices`, call `getEffectiveFillTypePrice`. Multiply by 1000 for the usual per-1000 L display.
- Getting the price through `getEffectiveFillTypePrice` keeps the dashboard in line with price mods (MarketDynamics, RMD), because they hook that function.
- Price trend: neither the SDK nor the mods show a trend getter. Candidates are `EconomyManager:getFillTypeHistoricPrice(fillTypeIndex, period?)` (signature unknown) or keeping our own history in the companion by sampling on HOUR_CHANGED / PERIOD_CHANGED. The second needs no unverified history API.
- Great demand: try `economyManager:getHasFillTypeGreatDemand(...)` and the EconomyManager table holding the demands. The field name is unknown, so log `pairs(g_currentMission.economyManager)` keys on a live check.
- Cost: the station list changes rarely, but prices move with time. Polling once per in-game hour (MessageType.HOUR_CHANGED, which BetterContracts and MarketDynamics subscribe to) is plenty. Send only on change, as with contracts.

### Gaps
- Exact signatures of `getFillTypeHistoricPrice`, `getHasFillTypeGreatDemand` and `getGreatDemandById`, and the field that holds active great demands (FS22 used `economyManager.greatDemands`, which I could not confirm for FS25).
- Whether `SellingStation.getCurrentPricingTrend` exists in FS25. Not found.
- Whether a client in multiplayer gets the full price history. `sendPeriodFillTypeHistory` suggests the server sends it, which is not confirmed.

## (b) Farm finances (income/expense categories, loans, balance history)

### Takeaway
`g_farmManager:getFarmById(id)` returns a `Farm` with `getBalance()`, `getLoan()`, `getEquity()`, `calculateDailyLoanInterest()` and `updateMaxLoan()`. The per-category finances live in `FarmStats` and `FinanceStats`, but their field names (FS22's `farm.stats.finances`, `financesHistory`, `FinanceStats.statNames`) are **not confirmed** for FS25. Mods that track money hook money-change events rather than reading the stats tables.

### Cited Findings
- FarmManager functions include `getFarmById`, `getFarms`, `getFarmByUserId` and `transferMoney` — [LUADOC FarmManager.md](https://github.com/umbraprior/FS25-Community-LUADOC/blob/HEAD/docs/script/Farms/FarmManager.md)
- Farm functions include `getBalance`, `getLoan`, `getEquity`, `changeBalance`, `calculateDailyLoanInterest`, `updateMaxLoan`, `getId` and `periodChanged` — [LUADOC Farm.md](https://github.com/umbraprior/FS25-Community-LUADOC/blob/HEAD/docs/script/Farms/Farm.md); [releve/Farm.lua](https://github.com/Tim0219800/fs25-lua-atlas/blob/HEAD/stubs/1.25.1.0/releve/Farm.lua)
- FarmStats runtime functions:
  - finances: `archiveFinances`, `changeFinanceStats`
  - statistics: `getStatisticData`, `getTotalValue`, `getSessionValue`, `addStatistic`, `updateStats`
  - missions: `getCompletedMissions`
  - Source: [releve/FarmStats.lua](https://github.com/Tim0219800/fs25-lua-atlas/blob/HEAD/stubs/1.25.1.0/releve/FarmStats.lua)
- `FinanceStats` exists with only `new`, `merge`, `loadFromXMLFile` and `saveToXMLFile` visible, plus a `FinanceStatsEvent` (multiplayer sync) — [releve/FinanceStats.lua](https://github.com/Tim0219800/fs25-lua-atlas/blob/HEAD/stubs/1.25.1.0/releve/FinanceStats.lua); [releve/FinanceStatsEvent.lua](https://github.com/Tim0219800/fs25-lua-atlas/blob/HEAD/stubs/1.25.1.0/releve/FinanceStatsEvent.lua)
- MarketDynamics reads the balance as the field `farm.money` — [src/gui/MarketScreen.lua L504-517](https://github.com/Realistic-Farming/FS25_MarketDynamics/blob/HEAD/src/gui/MarketScreen.lua)
- TransactionLog builds a per-transaction log with categories by hooking where money changes, not by reading FarmStats:
  - `sellFillType` is overwritten
  - `AnimalBuyEvent.run` and `AnimalSellEvent.run` are prepended
  - `ProductionPoint.claimProductionCosts` is prepended
  - money types carry `id`, `title` and `statistic`
  - it uses `g_currentMission.environment.currentPeriod + 2` for the month
  - it subscribes to MessageType.DAY_CHANGED
  - Source: [scripts/RmTransactionLog.lua L256, 682, 803-814, 1294](https://github.com/rittermod/FS25_TransactionLog/blob/HEAD/scripts/RmTransactionLog.lua); [scripts/RmTransactionBatcher.lua L24-170](https://github.com/rittermod/FS25_TransactionLog/blob/HEAD/scripts/RmTransactionBatcher.lua)
- `financesHistory` and `statNames` had zero hits in the atlas, the LUADOC mirror and the mods.

### Inferences
- Balance and loan are cheap reads, and money per farm is already verified. Add `farm:getLoan()` (or field `farm.loan`) and `farm:getEquity()`, sampled on change or hourly.
- Balance history can be built in the companion from samples. No game history API is needed.
- Income and expense categories by day: dump `farm.stats` keys on a live check to find the FS25 names (FS22 had `stats.finances` (today) and `stats.financesHistory[1..n]`, keyed by `FinanceStats.statNames`). That is the cheap route once confirmed. An alternative that is robust but more work is to hook `g_currentMission:addMoney` or `Farm.changeBalance` with `MoneyType` / `.statistic`, as TransactionLog does.

### Gaps
- FS25 field names for per-day finance categories, and for how many days of history are kept.
- Whether `getLoan` is a method on `Farm` instances (it is listed in LUADOC Farm.md, signature not shown).

## (c) Per-field "what needs doing next" and crop calendar

### Takeaway
Field work state is already covered by our verified `fieldState`. FS25 has no `plantPeriods` / `harvestPeriods` tables. The crop calendar comes from methods on `FruitTypeDesc`: `getIsPlantableInPeriod(growthMode, seasonPeriod)`, `getIsHarvestableInPeriod(growthMode, seasonPeriod)` and `getSeasonalGrowthData()`. The growth mode comes from `g_currentMission.growthSystem:getGrowthMode()`.

### Cited Findings
- FruitTypeDesc methods have these signatures:
  - `getIsHarvestableInPeriod(integer growthMode, integer seasonPeriod)`, returning isHarvestable
  - `getIsPlantableInPeriod(integer growthMode, integer seasonPeriod)`
  - `getIsWithered(growthState)`
  - `getIsHarvestReady(growthState)`
  - `getMinHarvestingGrowthState()`
  - `getSeasonalGrowthData()`
  - `getNonSeasonalGrowthData()`
  - `getIsWeedable`, `getIsPreparable`
  - Source: [LUADOC FruitTypeDesc.md L22-45, 259-320, 379, 467](https://github.com/umbraprior/FS25-Community-LUADOC/blob/HEAD/docs/script/Fruits/FruitTypeDesc.md)
- `growthMode` is "one of enum GrowthMode" and `seasonPeriod` is "one of enum SeasonPeriod" — [same file, L265-271](https://github.com/umbraprior/FS25-Community-LUADOC/blob/HEAD/docs/script/Fruits/FruitTypeDesc.md)
- SowingMachine calls `getIsPlantableInPeriod` — [atlas stubs grep: scripts/vehicles/specializations/SowingMachine.lua](https://github.com/Tim0219800/fs25-lua-atlas/blob/HEAD/stubs/1.25.1.0/scripts/vehicles/specializations/SowingMachine.lua)
- GrowthSystem runtime functions are `getGrowthMode`, `setGrowthMode`, `onPeriodChanged`, `getIsGrowingInProgress` and `triggerGrowth`. `g_currentMission.growthSystem` is used by MissionManager — [releve/GrowthSystem.lua](https://github.com/Tim0219800/fs25-lua-atlas/blob/HEAD/stubs/1.25.1.0/releve/GrowthSystem.lua); [LUADOC MissionManager.md L189, 246](https://github.com/umbraprior/FS25-Community-LUADOC/blob/HEAD/docs/script/Missions/MissionManager.md)
- `g_currentMission.environment.currentPeriod` is used by TransactionLog and RealisticMarketDemand. TransactionLog adds 2 to turn it into a calendar month, which suggests period 1 = March — [RmTransactionLog.lua L256](https://github.com/rittermod/FS25_TransactionLog/blob/HEAD/scripts/RmTransactionLog.lua)
- Environment runtime functions include `getPeriodFromDay`, `getPeriodAndAlphaIntoPeriod`, `getDaysPerSeason`, `getDayInPeriodFromDay` and `setPlannedDaysPerPeriod` — [releve/Environment.lua](https://github.com/Tim0219800/fs25-lua-atlas/blob/HEAD/stubs/1.25.1.0/releve/Environment.lua)
- `plantPeriods`, `harvestPeriods` and `growthDataSeasonal` had zero hits.
- Precision Farming is shipped as an internal mod (`internalMods/FS25_precisionFarming`) — [atlas descriptions tree](https://github.com/Tim0219800/fs25-lua-atlas/tree/HEAD/descriptions/1.25.1.0/internalMods/FS25_precisionFarming)

### Inferences
- Crop calendar: for each fruit type and for periods 1-12, call `getIsPlantableInPeriod(mode, p)` and `getIsHarvestableInPeriod(mode, p)` once at load and again when the growth mode changes. The result is static, so the cost is negligible. Send it once.
- "Next job" can be worked out in the companion from the verified fieldState (sprayLevel / limeLevel / plowLevel / rollerLevel / stubbleShredLevel / weedState / stoneLevel / growthState against minHarvest, maxHarvest and withered) plus the period. No new game API is needed except the calendar.
- With Precision Farming active, lime and fertilizer needs come from PF's own soil maps (pH, N), so vanilla `limeLevel` / `sprayLevel` "needs" may be misleading. The spec should note this as a pitfall.

### Gaps
- Enum values of `GrowthMode` (for example seasonal, non-seasonal, paused) and whether `SeasonPeriod` is 1-12. Not confirmed.
- The PF API for per-field soil pH and N. Not researched here.

## (d) Storage: fill levels in the farm's silos and placeables

### Takeaway
`g_currentMission.storageSystem:getStorages()` lists `Storage` objects. Each has `getFillLevels()`, `getFillLevel(fillType)`, `getCapacity(...)`, `getFreeCapacity`, `getSupportedFillTypes` and `addFillLevelChangedListeners`. PlaceableSilo keeps them in `spec_silo.storages`, each with a `.fillLevels` table.

### Cited Findings
- Storage SDK methods:
  - `getFillLevel`, `getFillLevels`, `getCapacity`, `getFreeCapacity`, `getSupportedFillTypes`, `getIsFillTypeSupported`
  - `addFillLevelChangedListeners` / `removeFillLevelChangedListeners`
  - `hourChanged`, `farmDestroyed`
  - Source: [stubs/scripts/objects/Storage.lua](https://github.com/Tim0219800/fs25-lua-atlas/blob/HEAD/stubs/1.25.1.0/scripts/objects/Storage.lua); [doc Storage.md](https://github.com/Tim0219800/fs25-lua-atlas/blob/HEAD/doc/1.25.1.0/scripts/objects/Storage.md)
- PlaceableSilo iterates `spec.storages[1].fillLevels` (fillTypeIndex → fillLevel) — [LUADOC PlaceableSilo.md ~L62](https://github.com/umbraprior/FS25-Community-LUADOC/blob/HEAD/docs/script/Specializations/PlaceableSilo.md)
- InfoDisplayExtension reads `spec.storage:getFillLevels()` on constructible placeables — [scripts/InfoDisplayPlaceableConstructibleExtension.lua L43](https://github.com/Achimobil/FS25_InfoDisplayExtension/blob/HEAD/scripts/InfoDisplayPlaceableConstructibleExtension.lua)
- `StorageSystem:getStorages()` exists at runtime — [releve/StorageSystem.lua](https://github.com/Tim0219800/fs25-lua-atlas/blob/HEAD/stubs/1.25.1.0/releve/StorageSystem.lua)

### Inferences
- Filter storages by `storage:getOwnerFarmId()` (Storage is an Object) or by the placeable's owner. Sum per fill type, and also list them per placeable.
- `addFillLevelChangedListeners` gives change events without polling. Otherwise, polling every few seconds is cheap (a handful of tables).
- Husbandry and production storages also appear in `getStorages()`. Decide whether to exclude them so they are not counted twice with (e) and (f).

### Gaps
- The argument order of `getCapacity` (per fillType or total) and the shape of the `getFillLevels()` return (map vs two tables) are not shown in the stubs.

## (e) Production points

### Takeaway
`g_currentMission.productionChainManager:getProductionPointsForFarmId(farmId)` returns the farm's ProductionPoints. These are confirmed by GIANTS code. Each point has `activeProductions` (with `.id`), `getProductionStatus(id)` mapped via `ProductionPoint.PROD_STATUS_TO_L10N`, `inputFillTypeIdsArray`, and a `storage` with the fill levels.

### Cited Findings
- `ProductionChainManager:getProductionPointsForFarmId(farmId)` returns `self.farmIds[farmId].productionPoints or {}` — [LUADOC ProductionChainManager.md L238-256](https://github.com/umbraprior/FS25-Community-LUADOC/blob/HEAD/docs/script/Misc/ProductionChainManager.md)
- InfoDisplayExtension uses:
  - `self.activeProductions[i]`
  - `self:getProductionStatus(activeProduction.id)` with `ProductionPoint.PROD_STATUS_TO_L10N`
  - `self.inputFillTypeIdsArray`
  - Source: [InfoDisplayExtension.lua L218-250](https://github.com/Achimobil/FS25_InfoDisplayExtension/blob/HEAD/InfoDisplayExtension.lua)
- Status changes go through the network event `ProductionPointProductionStatusEvent.new(productionPoint, productionIndex, status)`, with status in `ProductionPoint.PROD_STATUS_NUM_BITS` bits. The related events `ProductionPointProductionStateEvent` and `ProductionPointOutputModeEvent` also exist — [LUADOC ProductionPointProductionStatusEvent.md L70-103](https://github.com/umbraprior/FS25-Community-LUADOC/blob/HEAD/docs/script/Events/ProductionPointProductionStatusEvent.md)
- TransactionLog hooks `ProductionPoint.claimProductionCosts`, which charges production costs — [RmTransactionLog.lua L1294](https://github.com/rittermod/FS25_TransactionLog/blob/HEAD/scripts/RmTransactionLog.lua)
- `getIsProductionEnabled` had no hits.

### Inferences
- Poll each production point every few seconds for: name (owningPlaceable), `productions` / `activeProductions`, the status of each, and the input and output storage fill levels via `pp.storage:getFillLevel(ft)` / `getCapacity(ft)`. Expect a few points per farm, so the cost is low.
- The status values (running, missing inputs, no space) come from `ProductionPoint.PROD_STATUS` constants. Send the numbers and map them in the dashboard after a live check.

### Gaps
- Exact names of `ProductionPoint.PROD_STATUS.*` and whether the storage field is `pp.storage`. Inferred from the sell-price code pattern, not seen directly.
- The output mode field (sell, store, distribute).

## (f) Animals

### Takeaway
`g_currentMission.husbandrySystem:getPlaceablesByFarm(farmId)` (runtime name) lists husbandries. Per husbandry, these are confirmed in GIANTS code:
- `spec_husbandryAnimals.clusterSystem:getClusters()` (with `cluster.numAnimals`)
- `getNumOfAnimals()`
- `getHusbandryFillLevel(fillTypeIndex, farmId)` for water, straw, milk and other fill types
- `getFoodInfos()`
- `getGlobalProductionFactor()` (productivity)

### Cited Findings
- `PlaceableHusbandryAnimals:getNumOfAnimals()` sums `cluster.numAnimals` over `spec.clusterSystem:getClusters()` — [LUADOC PlaceableHusbandryAnimals.md L639-648](https://github.com/umbraprior/FS25-Community-LUADOC/blob/HEAD/docs/script/Specializations/PlaceableHusbandryAnimals.md)
- `PlaceableHusbandry:getHusbandryFillLevel(fillTypeIndex, farmId)` reads `spec.unloadingStation:getFillLevel(...)`. `getGlobalProductionFactor()` returns `spec_husbandry.globalProductionFactor`. `getFoodInfos()` returns `{}` in the base class and is overridden by PlaceableHusbandryFood and Meadow — [LUADOC PlaceableHusbandry.md L247-321](https://github.com/umbraprior/FS25-Community-LUADOC/blob/HEAD/docs/script/Specializations/PlaceableHusbandry.md)
- HusbandrySystem runtime functions: `getPlaceablesByFarm`, `getClusterHusbandryById`, `getNumOfFreeAnimalSlots`, `getLimitReached` — [releve/HusbandrySystem.lua](https://github.com/Tim0219800/fs25-lua-atlas/blob/HEAD/stubs/1.25.1.0/releve/HusbandrySystem.lua)
- AnimalCluster runtime functions: `getNumAnimals`, `getHealthFactor`, `getAge`, `getReproductionFactor`, `getSellPrice`, `getSubTypeIndex` — [releve/AnimalCluster.lua](https://github.com/Tim0219800/fs25-lua-atlas/blob/HEAD/stubs/1.25.1.0/releve/AnimalCluster.lua)
- InfoDisplayExtension calls `self:getHusbandryFillLevel(spec.fillType)` for the water, straw and liquid manure specs, and `cluster:getSellPrice()` — [InfoDisplayExtension.lua L477, 639-704](https://github.com/Achimobil/FS25_InfoDisplayExtension/blob/HEAD/InfoDisplayExtension.lua)
- `PlaceableHusbandryFood.getTotalFood` exists in the SDK — [stubs/.../PlaceableHusbandryFood.lua](https://github.com/Tim0219800/fs25-lua-atlas/blob/HEAD/stubs/1.25.1.0/scripts/animals/husbandry/placeables/PlaceableHusbandryFood.lua)

### Inferences
- Per husbandry: animal count, a capacity method (getHusbandryCapacity is in the LUADOC list), `getTotalFood()` and `getFoodInfos()` (food per group), water and straw via `getHusbandryFillLevel(spec_husbandryWater.fillType)` / `spec_husbandryStraw.fillType`, and `getGlobalProductionFactor()` as productivity. Polling every 10-30 s is plenty.
- Realistic Livestock replaces clusters with per-animal objects. Guard every call.

### Gaps
- The shape of the `getFoodInfos()` entries (title, value, capacity?) is not shown. Check it live.
- Whether `getPlaceablesByFarm` takes a farmId and returns a list. Name only.

## (g) Vehicle wear, damage, fuel and costs

### Takeaway
These are confirmed in the SDK:
- Wearable: `getDamageAmount()`, `getWearTotalAmount()`, `getRepairPrice()`, `getRepaintPrice()`
- Vehicle: `getSellPrice()`, `getDailyUpkeep()`
- Motorized: `getConsumerFillUnitIndex(fillType)`, then `getFillUnitFillLevel(idx)` / `getFillUnitFillLevelPercentage` for fuel

Precision Farming ships an `ExtendedWearable`.

### Cited Findings
- Wearable methods: `getWearTotalAmount`, `getDamageAmount`, `getDamageShowOnHud`, `getRepairPrice`, `getRepaintPrice`, `getVehicleDamage`, `repairVehicle`, `getUsageCausesDamage` — [stubs/scripts/vehicles/specializations/Wearable.lua](https://github.com/Tim0219800/fs25-lua-atlas/blob/HEAD/stubs/1.25.1.0/scripts/vehicles/specializations/Wearable.lua)
- `Vehicle:getDailyUpkeep()` = `Vehicle.calculateDailyUpkeep(storeItem, self.age, self.operatingTime, self.configurations)`. `Vehicle:getSellPrice()` = `Vehicle.calculateSellPrice(storeItem, age, operatingTime, price, repairPrice, repaintPrice)` — [LUADOC Vehicle.md L1522-1524, L2628-2630](https://github.com/umbraprior/FS25-Community-LUADOC/blob/HEAD/docs/script/Vehicles/Vehicle.md)
- `Motorized:getConsumerFillUnitIndex` exists — [LUADOC Motorized.md L847-853](https://github.com/umbraprior/FS25-Community-LUADOC/blob/HEAD/docs/script/Specializations/Motorized.md)
- `getFillUnitFillLevelPercentage` is in FillUnit — [stubs FillUnit.lua](https://github.com/Tim0219800/fs25-lua-atlas/blob/HEAD/stubs/1.25.1.0/scripts/vehicles/specializations/FillUnit.lua)
- Precision Farming's `ExtendedWearable` specialization overrides wear — [stubs .../FS25_precisionFarming/.../ExtendedWearable.lua](https://github.com/Tim0219800/fs25-lua-atlas/blob/HEAD/stubs/1.25.1.0/scripts/internalMods/FS25_precisionFarming/scripts/specializations/ExtendedWearable.lua)
- `EconomyManager.vehicleOperatingHourChanged` exists, so operating costs are charged per operating hour — [releve/EconomyManager.lua](https://github.com/Tim0219800/fs25-lua-atlas/blob/HEAD/stubs/1.25.1.0/releve/EconomyManager.lua)

### Inferences
- Fuel: `idx = v:getConsumerFillUnitIndex(FillType.DIESEL)` (also try ELECTRICCHARGE and METHANE), then `v:getFillUnitFillLevel(idx)` and `v:getFillUnitCapacity(idx)`. Guard with `v.spec_motorized`.
- Damage and wear change slowly. Poll every 10-30 s and send on change (rounded to 1 %).
- `getSellPrice` and `getDailyUpkeep` call `g_storeManager` each time. Poll them hourly, not every tick.

### Gaps
- How `getConsumerFillUnitIndex` takes its fill type argument is not shown in the snippet.

## (h) Weather forecast

### Takeaway
`g_currentMission.environment.weather` (verified for "now") has a runtime `Weather.getForecast` and a `forecast` object of class `WeatherForecast`, with `getHourlyForecast`, `getDailyForecast` and `getCurrentWeather`. These are names only, with no signatures or return shapes.

### Cited Findings
- Weather runtime functions:
  - forecast: `getForecast`, `fillWeatherForecast`, `addWeatherForecast`, `getWeatherTypeAtTime`, `getNextWeatherType`
  - rain: `getTimeUntilRain`, `getTimeSinceLastRain`, `getGroundWetness`
  - temperature: `getCurrentMinMaxTemperatures`, `getCurrentTemperatureTrend`
  - Source: [releve/Weather.lua](https://github.com/Tim0219800/fs25-lua-atlas/blob/HEAD/stubs/1.25.1.0/releve/Weather.lua)
- WeatherForecast runtime functions: `getHourlyForecast`, `getDailyForecast`, `getCurrentWeather`, `dataForTime`, `getTemperatureAtTimeForCurve` — [releve/WeatherForecast.lua](https://github.com/Tim0219800/fs25-lua-atlas/blob/HEAD/stubs/1.25.1.0/releve/WeatherForecast.lua)

### Inferences
- Likely access path: `weather.forecast:getDailyForecast(...)` / `getHourlyForecast(...)`, or `weather:getForecast(day, timeOffset?)`. On a live check, dump the returned tables' keys (expected: weatherType, temperature min/max, rain chance or wind) before writing the contract.
- `getTimeUntilRain()` and `getWeatherTypeAtTime()` are simpler fallbacks for a "rain in N hours" tile.
- Poll hourly (HOUR_CHANGED). The forecast is rebuilt on DAY_CHANGED (`Weather.onDayChanged`).

### Gaps
- The field holding the forecast instance on Weather (`weather.forecast`?) and all argument and return shapes are unknown. This needs a live key dump.

## Cross-cutting: change hooks, cost, multiplayer, Precision Farming

### Takeaway
Use MessageType HOUR_CHANGED, DAY_CHANGED and PERIOD_CHANGED subscriptions (used by BetterContracts, MarketDynamics and TransactionLog) as cheap triggers. Most of these values are server state that is synced to clients through events.

### Cited Findings
- `g_messageCenter` subscriptions to `MessageType.HOUR_CHANGED`, `DAY_CHANGED`, `PERIOD_CHANGED` and `FARMLAND_OWNER_CHANGED` are used in BetterContracts and MarketDynamics. TransactionLog uses `DAY_CHANGED`, `PLAYER_FARM_CHANGED` and `CURRENT_MISSION_START` — grep of [BetterContracts](https://github.com/Mmtrx/FS25_BetterContracts), [MarketDynamics](https://github.com/Realistic-Farming/FS25_MarketDynamics), [TransactionLog](https://github.com/rittermod/FS25_TransactionLog)
- These network events exist: FinanceStatsEvent, GreatDemandsEvent, ProductionPointProductionStatusEvent, plus Farm `readStream` / `writeUpdateStream` — [atlas releve/](https://github.com/Tim0219800/fs25-lua-atlas/tree/HEAD/stubs/1.25.1.0/releve); [LUADOC Events/](https://github.com/umbraprior/FS25-Community-LUADOC/tree/HEAD/docs/script/Events)
- The atlas messages index lists publishers and subscribers for each MessageType — [doc/1.25.1.0/messages.md](https://github.com/Tim0219800/fs25-lua-atlas/blob/HEAD/doc/1.25.1.0/messages.md)

### Inferences
- Our mod runs on the host or single-player PC, so server state is present. On a multiplayer client, values the server sends by event (finances, great demands, production status) should arrive, but price history and forecast detail may not. This is not verified.
- Price mods and Precision Farming both change values through hooks (`getEffectiveFillTypePrice`, ExtendedWearable, soil maps). Reading through the public methods rather than raw fields keeps the dashboard consistent with what the player sees.

### Gaps
- No FS25 dedicated-server stats XML field list was found in this pass.
