# Put sell prices on the tablet next

Research for [PLAN.md](../PLAN.md#where-its-going), 2026-12-02. The notes behind it, with every source: [fs25-new-save-next-feature/](fs25-new-save-next-feature/).

Spec **sell prices** next: for each crop, the best sell point now, its price per 1,000 l, and how far that price sits below the year's peak. Timing the sale is the biggest money lever a new save has that the dashboard doesn't cover. Guides cite wheat at **$819 per 1,000 l at harvest against up to $1,200 in January, about +47%** ([fs25.net](https://fs25.net/crop-calendar-best-prices-tutorial/)). That gap is larger than every yield step except fertilizer. Price tools are also the mod category players build most often and the dashboard still lacks: Seasonal Prices (451 ModHub ratings), Sell To The Best Bidder, Price Alert and Market Price Helper ([ModHub](https://www.farming-simulator.com/mods.php?title=fs2025&searchMod=price&page=0)). The data route is the best supported of any candidate, because the game's own PlaceableSilo code reads `getEffectiveFillTypePrice` per sell point ([LUADOC](https://github.com/umbraprior/FS25-Community-LUADOC/blob/HEAD/docs/script/Specializations/PlaceableSilo.md)). Field next steps rank first by player confusion, but the dashboard already lists each field's needs. The missing part, the crop calendar plus the order of the steps, is a smaller second spec. A likely order after prices: field plan, farm stock, attention list, money and loans, then productions, animals and forecast. Nothing below has been checked in our mod, so every game name is unverified unless it says so.

## Field steps rank first by need but are already half-built

The research notes rank the early-game needs from how often each topic comes up in guides and Steam threads and how many mods address it. There is no telemetry, and Reddit was not searchable. The top need is "what does this field need next?" Players ask about the order on Steam ([thread](https://steamcommunity.com/app/2300320/discussions/0/575995207062988102)), and every guide repeats the sequence: mulch, plow, lime, seed, fertilize, weed, roll ([itemlevel](https://itemlevel.net/how-to-maximize-yield-in-farming-simulator-25/)). Second is **when and where to sell**: one Steam player missed a rice peak that had moved to another month ([Steam](https://steamcommunity.com/app/2300320/discussions/0/4634862582207888117)). Third is **what to sow this month**, since sowing outside the window "wastes seeds and time" ([fs25.net](https://fs25.net/crop-calendar-best-prices-tutorial/)). Running costs and animal care come after that; guides tell beginners to put off livestock ([exputer](https://exputer.com/guides/farming-simulator-25-beginner-tips/)).

The codebase changes the ranking. `fieldNeeds()` in `web/src/panels/fieldInfoPanel.js` already lists Fertilizer, Lime, Plowing, Rolling, Weeding and Stones per field, and the map already tints fields that need lime or plowing. So the field gap is narrower than the notes assume. Three things are missing: a crop calendar ("what can I sow here now"), steps in work order instead of a flat list, and steps hidden when a game setting switches them off. Prices have no coverage at all; they sit only as a one-line idea in `docs/PLAN.md`.

| Rank | Candidate | Player need (new save) | Already in the dashboard | API confidence | Size |
|---|---|---|---|---|---|
| 1 | Sell prices: best point, gap to the peak | High: about 47% swing | None | High (game code and 4+ mods) | Medium |
| 2 | Field plan: calendar and step order | Highest | Needs row, lime and plow tints | High: one new call | Small |
| 3 | Farm stock: silos and pallets, value of waiting | Medium-high | None | Medium | Medium |
| 4 | Attention list (needs, ready to harvest, peaks) | High in every dashboard | Pieces | Uses the others' data | Small once 1–3 exist |
| 5 | Money: loan, daily interest, balance history | Medium | Balance only | Medium-low | Small to medium |
| 6 | Productions, greenhouse | Medium (cheap early earner) | None | Medium | Medium |
| 7 | Animals | Low early (New Farmer has cows) | None | Medium | Medium |
| 8 | Weather forecast | Low-medium | Current weather | Low (names only) | Small |

The **attention list** recurs in nearly every rival dashboard: FarmMonitor, FarmHub, Farm Operations Dashboard, sapavlisna's fs25-dashboard and leLuxo's companion ([FarmMonitor](https://github.com/Cypris2010/FS25_FarmMonitor); [leLuxo](https://github.com/leluxo75/FS25-Companion)). It only adds value once there are things to warn about, so it comes after prices, the field plan and stock. Rival dashboards are almost all read-only, so our commands remain a differentiator (FarmHub, for one, says it "does not plant, buy, repair" — [README](https://github.com/WizardlyPayload/FarmHub)). None of the candidates above needs a command, though.

## Spec 1, sell prices: one read is solid, the year's peak is not

**Goal:** for every crop the player has or could grow, show the best sell point now, its price per 1,000 l, the trend, and the gap to the year's peak ("store: +31% in Jan"). Later revisions can filter to what the player holds and add a threshold alert.

**Data from the mod (all unverified, so they go through `Api.lua`):**

| Name | Use | Support |
|---|---|---|
| `g_currentMission.storageSystem:getUnloadingStations()`, filtered on `isSellingPoint` and `owningPlaceable` | The list of sell points | GIANTS PlaceableSilo ([LUADOC](https://github.com/umbraprior/FS25-Community-LUADOC/blob/HEAD/docs/script/Specializations/PlaceableSilo.md)) |
| `station:getEffectiveFillTypePrice(fillTypeIndex)`, keyed by `acceptedFillTypes` / `fillTypePrices` | Price per litre now | GIANTS code; BetterContracts ([L624](https://github.com/Mmtrx/FS25_BetterContracts/blob/HEAD/betterContracts.lua#L624-L628)), FarmMonitor, FarmHub |
| `economyManager:getFillTypeHistoricPrice`, `getFillTypeSeasonalFactor` | The year's curve, best month | Names only, from a 1.25.1.0 scan ([atlas](https://github.com/Tim0219800/fs25-lua-atlas/blob/HEAD/stubs/1.25.1.0/releve/EconomyManager.lua)) |
| `economyManager:getHasFillTypeGreatDemand`, the table of great demands | Great demand badge | Names only; FS22's `greatDemands` field isn't confirmed for FS25 |

Poll on `MessageType.HOUR_CHANGED` and send only on change, like contracts. Sell points come from `owningPlaceable` and so can sit on the map beside the hotspots.

**What the companion computes:** a per-crop best station now; trend from its own hourly samples; % below the peak and months to the peak once the curve is known; per-crop $/ha at today's price, from the field's area and yield.

**What needs a live dump first:** the argument list and return shape of `getFillTypeHistoricPrice` and `getFillTypeSeasonalFactor`, and the keys of `g_currentMission.economyManager`. This is the main risk. Without a game curve, the companion's own samples need **a full in-game year** before they can name a peak, and a new save is exactly the case with no history. Market Price Helper draws its curves "from the game's seasonal price history" ([modland](https://www.modland.net/de/fs25-mods/gameplay/market-price-helper.html/changelog)), so a curve exists somewhere; its source is not on GitHub. Published "best month" tables disagree with each other ([BisectHosting](https://help.bisecthosting.com/hc/en-us/articles/41777965527451) against [Sportskeeda](https://www.sportskeeda.com/esports/best-crops-make-money-farming-simulator-25)), so a hard-coded table is out.

**Risks:**

- **Price mods.** MarketDynamics and RealisticMarketDemand both overwrite `getEffectiveFillTypePrice` ([PriceHook.lua](https://github.com/Realistic-Farming/FS25_MarketDynamics/blob/HEAD/src/PriceHook.lua)). Reading through that function keeps the dashboard matching the game's Prices screen. Reading `getPricePerLiter` would not. The game's own curve won't predict a modded market, so mark the peak as "the game's curve".
- **Economic difficulty** scales prices (milk 2,166 on Easy against 1,300 on Normal in one report, [Steam](https://steamcommunity.com/app/2300320/discussions/0/6589423877370159966)). Show the game's numbers, never constants.
- **Bales and pallets** reportedly pay differently from the listed price ([same thread](https://steamcommunity.com/app/2300320/discussions/0/6589423877370159966)). Leave them out of version 1.
- **Multiplayer:** history may be sent only by the server (`sendPeriodFillTypeHistory`), so a client may lack it. Untested; it belongs with the existing multiplayer item in PLAN.md.

## Spec 2, field plan: a small spec, mostly computed in the companion

**Goal:** turn the Needs row into an ordered plan per field. "Next: lime → cultivate → sow (oats, barley, …: sowable until April)." Add a farm-wide list of fields by next step, and days to harvest.

**Data:** the soil levels are already verified. The calendar is the only new read: `FruitTypeDesc:getIsPlantableInPeriod(growthMode, period)` and `getIsHarvestableInPeriod(growthMode, period)`, with the growth mode from `g_currentMission.growthSystem:getGrowthMode()` ([LUADOC FruitTypeDesc](https://github.com/umbraprior/FS25-Community-LUADOC/blob/HEAD/docs/script/Fruits/FruitTypeDesc.md)). The sowing machine calls the same function, so the companion's calendar matches the game's rule. Call it for 12 periods × every fruit once at load and again on a growth-mode change, then add it to `crop_types`. `environment.currentPeriod` (1 = March) is already verified.

**The companion computes:** the step order from field state. Mulch and plow come before lime, lime before seed, fertilizer within the growth window, rolling after sowing, and plowing after root crops ([GIANTS Ground Working 101](https://www.farming-simulator.com/newsArticle.php?news_id=291)). It also computes sowable crops for the current month and months to harvest. An optional extra is the yield bonus missing from the field. Only rolling and mulching (2.5% each) are confirmed by GIANTS; the 45/15/15/20 split for fertilizer, plowing, lime and weeds is community data ([itemlevel](https://itemlevel.net/how-to-maximize-yield-in-farming-simulator-25/)). Show percentages as "about" or leave them out.

**Open questions:**

- **The `GrowthMode` and `SeasonPeriod` enum values.** Seasonal growth off still lets prices move but makes everything sowable, so the calendar must follow the mode.
- **Settings that switch steps off.** Stones, lime and periodic plowing can each be off ([gamepressure](https://www.gamepressure.com/farming-simulator-25/order-of-field-work/ze116ae)), and weeds probably can too. The setting names are not in the research, so dump `g_currentMission.missionInfo` first. Hiding a step the game doesn't require is a correctness issue, not polish. It applies to today's Needs row too.
- **Precision Farming.** With it on, lime and fertilizer needs come from PF's pH and nitrogen maps, so vanilla `limeLevel` and `sprayLevel` can mislead. The PF API wasn't researched. Version 1 should say "PF on: see the soil map" rather than guess.
- **Rice** follows different fertilizer rules ([itemlevel](https://itemlevel.net/how-to-maximize-yield-in-farming-simulator-25/)), and docs/GAME-API.md still marks `weedState > 0` and `rollerLevel > 0` as guesses.

Spec 2 is the safer build, so it could go first: one unverified call against several for prices. It is second because it improves something the dashboard already covers in part, while prices fill an empty slot with a bigger money effect.

## Specs 3 to 5: stock, attention, money

**Farm stock.** `storageSystem:getStorages()` with `getFillLevels()` and `getCapacity()` per storage, filtered by owner farm ([atlas Storage](https://github.com/Tim0219800/fs25-lua-atlas/blob/HEAD/stubs/1.25.1.0/scripts/objects/Storage.lua)), plus pallets. The companion multiplies stock by the best price now and by the peak to get "value of waiting". Open questions: the shape of `getFillLevels()`, whether `getCapacity` takes a fill type, and leaving husbandry and production storages out so nothing is counted twice. This spec turns spec 1 from a price list into advice on what to sell, which is why it follows closely.

**Attention list.** No new data. It is a ranked feed built from specs 1–3 and existing topics: field ready or withering, step due this month, price within X% of the peak, contract deadline. It needs a rule for what makes the top five on an iPad mini.

**Money.** `farm:getLoan()` and `getEquity()` are listed for `Farm` ([LUADOC Farm](https://github.com/umbraprior/FS25-Community-LUADOC/blob/HEAD/docs/script/Farms/Farm.md)). The companion samples balance history itself, as Financial Dashboard does from balance changes ([GitHub](https://github.com/pantonFDT/FS25_Financial_Dashboard)). Income and expense categories need a dump of `farm.stats`, because FS22's `finances` and `financesHistory` aren't confirmed. A player figure of about $333/day per $100k borrowed is unverified ([digistatement](https://digistatement.com/farming-simulator-25-fs25-how-to-make-money-fast/)), so read `calculateDailyLoanInterest()` instead. A useful early figure is the farm's own lease cost per day, the same lease math contracts already use.

## Productions, animals and forecast can wait for a grown farm

The greenhouse is the cheapest passive earner: about $36k to build and about $7.2k a month on lettuce ([BisectHosting](https://www.bisecthosting.com/blog/farming-simulator-25-money-making-guide)). It stops without water, and that is easy to miss. `productionChainManager:getProductionPointsForFarmId` is confirmed in GIANTS code ([LUADOC](https://github.com/umbraprior/FS25-Community-LUADOC/blob/HEAD/docs/script/Misc/ProductionChainManager.md)), but the status constants need a dump. Animals use `getNumOfAnimals`, `getHusbandryFillLevel` and `getGlobalProductionFactor` ([LUADOC](https://github.com/umbraprior/FS25-Community-LUADOC/blob/HEAD/docs/script/Specializations/PlaceableHusbandry.md)), and Realistic Livestock replaces clusters, so every call needs a guard. Zildo's panel exists because "the base game makes you walk into every barn" ([GitHub](https://github.com/grantdv/FS25_ZildosAnimalPanel)), so this is worth doing once the farm has animals. The forecast is names only (`weather.forecast:getDailyForecast`), and `getTimeUntilRain` is the cheap fallback ([atlas Weather](https://github.com/Tim0219800/fs25-lua-atlas/blob/HEAD/stubs/1.25.1.0/releve/Weather.lua)).

## Conclusion

The research changes which question decides the order. The question is no longer "what do players need most" but "which large need has nothing on the tablet yet": field steps are partly covered, and selling isn't covered at all. Prices also carry the one risk worth settling before writing the spec: a new save has no price history, so the "store or sell" figure depends on reading the game's seasonal curve. A single live dump of `economyManager` (historic price, seasonal factor, great demands) and of `missionInfo` (the settings that switch steps off) settles the open questions for specs 1 and 2 at once. Do that dump first, then write spec 1.

The second takeaway concerns the settings themselves. Stones, lime, plowing, seasonal growth and Precision Farming each change what the correct advice is. Today's Needs row already ignores them. Every advice feature after this one depends on reading those settings correctly, so the settings reading belongs in a shared helper, not in one screen.
