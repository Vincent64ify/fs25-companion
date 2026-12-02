# FS25 early-game economy: where money is made and lost (besides contracts)

Scope: Farming Simulator 25 base game, as of late 2026. Sources are mostly community wikis and third-party guides; GIANTS' own pages give mechanics but almost no numbers. FS13/15/19/22 material is marked as such. Many "how to make money" sites copy each other, so a figure repeated on several sites is not necessarily confirmed.

## Selling: how prices work, and how much timing and place matter

### Takeaway
Crop prices in FS25 follow a yearly seasonal curve (they still move by month even with seasonal growth off), and each sell point posts its own price. The one wheat example found shows a ~47% swing between harvest month and peak month. I could not confirm FS25 numbers for the size of "great demand" events or for any price drop after a big sale. The Prices screen shows current prices per sell point, an up/down trend arrow, and the best time to sell, so a companion that turns this into "sell now vs. store" advice addresses one of the largest levers a player controls.

### Cited Findings
- Prices change with the time of year, and the prices screen shows what each business pays. — [FS25 Manual (wiki.gg)](https://farmingsimulator.wiki.gg/wiki/Farming_Simulator_25/Manual)
- Prices are dynamic and depend on season, demand, production chains and map supply. The price table shows the best selling time, the average price and the current real-time value. — [GameServerCheck: Economic System & Finance in FS25](https://gameservercheck.com/en/wiki/economic-system-finances-in-fs25)
- Wheat example: $819 per 1,000 L in August (harvest) vs. up to $1,200 in January, i.e. about 47% more (the article itself says "50%"). Wheat is planted Sep–Oct and harvested Jul–Aug. — [fs25.net Crop Calendar & Best Prices Tutorial](https://fs25.net/crop-calendar-best-prices-tutorial/)
- Red/green arrows next to a price on the Prices screen show whether it is rising or falling. This comes from a reader reply on the same page, not from the article. — [fs25.net](https://fs25.net/crop-calendar-best-prices-tutorial/)
- With seasonal growth turned off you can plant and harvest any time, but prices still fluctuate through the in-game year. — summary of [fs25modhub tutorial](https://www.fs25modhub.com/?p=2435) and [fs25.net](https://fs25.net/?p=2058), as returned by search (not fetched)
- "Best month" tables disagree between guides: BisectHosting puts wheat at its best in January, sunflowers in March and sugarcane in July; Sportskeeda puts barley and corn in January and canola in December. — [BisectHosting help](https://help.bisecthosting.com/hc/en-us/articles/41777965527451); [Sportskeeda](https://www.sportskeeda.com/esports/best-crops-make-money-farming-simulator-25) (as returned by search)
- Crops can be sold at sell points or factories, or stored in silos and sold later. — [FS25 Manual](https://farmingsimulator.wiki.gg/wiki/Farming_Simulator_25/Manual)
- Out of season you can still sell, but you get less. — [Sportskeeda "How to sell products in FS25"](https://sportskeeda.com/esports/how-sell-products-farming-simulator-25) (search snippet)
- Prices are per 1,000 L for liquids and bulk goods, or per 1,000 units for countable items. Players report bale payouts that don't match the listed price (24 silage bales at a listed 220 expected 29,040 but paid 10,018), which they put down to bugs. — [Steam FS25 discussion](https://steamcommunity.com/app/2300320/discussions/0/6589423877370159966)
- Economic difficulty scales sell prices: one player saw milk listed at 2,166€ on Easy and 1,300€ on Normal (ratio ~1.67). — [Steam FS25 discussion](https://steamcommunity.com/app/2300320/discussions/0/6589423877370159966)
- FS19 (not FS25): sell price multiplier Hard 1.0 / Normal 1.8 / Easy 3.0. — [yekbot FS19 economy](https://www.yekbot.com/farming-simulator-19-economy-system/) (search snippet)
- FS13 (not FS25): a "great demand" ran at one station at 1.5×–2× the market price for 6–48 hours. FS19 guide: about once a day a random product gets a fixed boost at a random station, often no better than normal swings. FS15: a popup announced the demand. — [Great Demand / FS13 wiki](https://farmingsimulator.wiki.gg/wiki/Great_Demand/Farming_Simulator_13); [yekbot FS19](https://www.yekbot.com/farming-simulator-19-economy-system/); [gamepressure FS15](https://www.gamepressure.com/farmingsimulator2015/buying-and-selling/zf6ab6)
- The FS25 mods that add these features ("High Demand", "Dynamic Market" sales pressure with recovery over time, "Volatile Economy" ±10% index per sell point, "Universal Sell Bunker" price drop after 200,000 L with recovery in 48 h) show that players miss them, but they are mod behaviour, not base-game. — [fs25.net High Demand](https://fs25.net/high-demand-v1-0/); [Dynamic Market changelog](https://www.modland.net/de/fs25-mods/gameplay/dynamic-market.html/changelog); [Volatile Economy](https://www.kingmods.net/en/fs25/mods/75735/volatile-economy)
- One guide says selling large quantities at once slightly lowers the price at that sell point. Not confirmed elsewhere for the base game. — [Modland "Sell Prices FS25"](https://www.modland.net/fs25-mods/guides/sell-prices-fs25-how-to-maximize-your-farming-profits.html) (search snippet; page returned 403)

### Inferences
- The swing between harvest month and peak month (~47% for wheat) is larger than most yield steps (rolling and mulching are 2.5% each) and comparable to a full fertilizer program (45%). For a new player, knowing "store it, it's worth X% more in month Y at sell point Z" is probably the most valuable sell-side number.
- Because the base game exposes per-sell-point prices and a yearly curve, the mod could read current prices per station and the "best time" data (EconomyManager / fill type price history; API names not verified) and show: best sell point now, % below the yearly peak, and months until the peak.
- Sell-side numbers depend on economic difficulty, so the dashboard should show the game's actual prices, never a hard-coded table.

### Gaps
- No confirmed source on whether FS25 has a base-game "great demand / high demand" event, or what it pays.
- No FS25 source for how large the price gap between sell points usually is.
- No confirmed base-game mechanic for a price drop after big sales, or for recovery.
- No FS25 table of sell-price multipliers per economic difficulty (only one data point, ~1.67× Easy vs Normal, and FS19 values).
- No source on whether the distance to a sell point matters beyond travel time (no evidence that it does).

## Crop choice and calendar

### Takeaway
FS25 has 25 field crops (plus DLC ones). The new FS25 crops are rice, long grain rice, spinach, peas and green beans. By the wiki's yield and average price, cereals gross about $18k/ha, oilseeds/corn/soy about $21k/ha, peas/green beans/spinach/long grain rice about $29–30k/ha, cotton ~$37k/ha, rice ~$44k/ha, and root crops $42–61k/ha. Root and vegetable crops need special, expensive harvesters and much more hauling. Wheat/barley/oats with basic machines are the usual safe start; rice and the new vegetables are the frequently cited "best early value."

### Cited Findings
- Crop table (yield/ha, average selling price per 1,000 L, seed per ha, planting months, harvest months). Selection: — [Crops / FS25 (wiki.gg)](https://farmingsimulator.wiki.gg/wiki/Crops/Farming_Simulator_25)
  - Wheat 17,800 / $1,011 / 308 L / plant 09–10 / harvest 07–08
  - Barley 19,200 / $938 / 265 / 09–10 / 06–08
  - Oats 11,400 / $1,596 / 340 / 03–04 / 07–08
  - Canola 11,600 / $1,808 / 7 / 08–09 / 07–08
  - Corn 18,400 / $1,139 / 53 / 04–05 / 08–11
  - Sorghum 16,400 / $1,290 / 35 / 04–05 / 08–09
  - Soybeans 9,000 / $2,333 / 214 / 04–05 / 10–11
  - Sunflowers 10,400 / $2,018 / 143 / 03–04 / 10–11
  - Rice 13,200 / $3,300 / 156 / 04–05 / 08–09
  - Long Grain Rice 18,000 / $1,589 / 500 / 04 / 09
  - Peas 9,600 / $3,119 / 250 / 03–04 / 07–09
  - Green Beans 13,950 / $2,160 / 280 / 04–06 / 08–11
  - Spinach 46,200 / $659 / 10 / 03–05 / harvest 01–12
  - Cotton 9,940 / $3,755 / 50 / 02–03 / 10–11
  - Potatoes 82,600 / $666 / 3,733 / 03–04 / 08–10
  - Sugar Beet 115,600 / $516 / 34 / 03–04 / 10–11
  - Carrots 154,000 / $395 / 10 / 04–07 / 08–11
  - Parsnips 139,000 / $392 / 10 / 04–06 / 08–11
  - Red Beets 115,600 / $366 / 40 / 04–06 / 08–11
  - Sugarcane 226,800 / $357 / 12,000 / 03–04 / 10–11
  - Grass 87,400 / $135 / 160 / 03–11 / 01–12
  - Poplar 56,400 / $119 / 1,500 / 03–08 / 01–12
  - Oilseed radish: catch crop, not sold; it gives one fertilizer stage. Grapes/olives are planted in build mode. Coffee/bananas come with the Beans & Alpacas DLC, onions with Highlands Fishing.
- The same numbers are in the manual table. — [FS25 Manual](https://farmingsimulator.wiki.gg/wiki/Farming_Simulator_25/Manual)
- Other guides give half those yields: wheat ~8,900 L/ha at $1,011, barley 9,600 L/ha at $939, rice ~13,200 L/ha at ~$3,300. — [itechguides / positioniseverything / sportskeeda, per search summary](https://www.itechguides.com/which-fs25-crops-pay-best-and-which-are-worth-the-work/)
- One guide grosses sugarcane at ~$80,968/ha "on Easy" (= 226,800 × $357, the wiki numbers). — [patchcrazy most-profitable crops](https://patchcrazy.co.uk/most-profitable-crops-in-farming-simulator-25-money-making-crops/) (search summary)
- Wheat, barley and oats are called the most forgiving starter crops because they work with the basic grain setup. — [positioniseverything](https://www.positioniseverything.net/the-best-crops-to-grow-first-in-fs25/) (search summary)
- Players on Steam argue rice is one of the most profitable crops once the cheap equipment needed is factored in. — [Steam FS25 discussion](https://steamcommunity.com/app/2300320/discussions/0/596263244409138865)
- Growth times per guide: spinach ~3 months, soybeans ~6, cotton ~8. Average prices quoted: spinach $650, soybeans $2,300, cotton $3,200. — [BisectHosting money guide](https://www.bisecthosting.com/blog/farming-simulator-25-money-making-guide)
- Harvest equipment is only worth buying if it can cover at least 2–3 fields. — [GameServerCheck](https://gameservercheck.com/en/wiki/economic-system-finances-in-fs25)

### Inferences
- The wiki yields are exactly 2× the yields quoted by other guides (wheat 17,800 vs 8,900; barley 19,200 vs 9,600). Most likely the wiki lists yield at a 100% bonus (fully fertilized, limed, plowed, etc.) and the guides list base yield. Unconfirmed, but if so, full field work doubles revenue/ha. That fits the "up to 100%" bonus below.
- My gross $/ha from the wiki figures (yield × price ÷ 1000, before seed, fertilizer, fuel, wear): wheat ~$18.0k, barley ~$18.0k, oats ~$18.2k, canola ~$21.0k, corn ~$21.0k, sorghum ~$21.2k, soybeans ~$21.0k, sunflowers ~$21.0k, long grain rice ~$28.6k, peas ~$29.9k, green beans ~$30.1k, spinach ~$30.4k, cotton ~$37.3k, red beets ~$42.3k, rice ~$43.6k, parsnips ~$54.5k, potatoes ~$55.0k, sugar beet ~$59.7k, carrots ~$60.8k, sugarcane ~$81.0k, grass ~$11.8k (per cut), poplar ~$6.7k. If the wiki yields are at 100% bonus, halve these for an untreated field. The figures seem tuned so most grains gross about the same per ha; the real early-game differences are machine cost, seed cost (potatoes 3,733 L/ha, sugarcane 12,000 L/ha), hauling volume and how many months the field is busy.
- Calendar facts a planner needs: winter crops (wheat, barley, canola) are sown Aug–Oct and harvested Jun–Aug, so a new spring save can't sow them until autumn. Spring crops (oats, peas, sunflowers, potatoes, sugar beet, cotton Feb–Mar) are sown Mar–Apr. Corn, soy, sorghum and rice are sown Apr–May. Spinach and grass can be harvested all year.
- Useful companion numbers: "what can I sow on this field this month", expected $/ha at today's price and at the peak price, months to harvest, and the field's current yield-bonus %.

### Gaps
- Not confirmed whether the wiki yields include the 100% bonus.
- No FS25 data on seed prices per 1,000 L, so no net $/ha.
- No source on crop rotation bonuses in FS25. The GIANTS yield article doesn't mention rotation. FS22 Precision Farming had rotation effects; I found nothing for the FS25 base game.
- Rice needs flooded fields and rice-specific machines (saplings from a greenhouse); no costs found.

## Field work steps that affect yield

### Takeaway
The yield bonus reaches up to +100% (field info shows e.g. "+87%"). Community figures (not confirmed by GIANTS) are: fertilizer 45% (2 × 22.5%), plowing 15%, lime 15% (decaying 15→10→5→0 over three harvests), weed-free up to 20%, rolling 2.5%, mulching 2.5%. GIANTS confirms only rolling 2.5% and mulching 2.5%. Herbicide carries a small penalty, and stones only cause wear.

### Cited Findings
- GIANTS: fertilizing is the most impactful step, up to two times per crop cycle with one growth stage in between. Oilseed radish counts as one fertilizer stage. Weeds lower yield "quite heavily": weed early with a mechanical weeder (hoe for potatoes and row crops), later with herbicide, which has a small yield penalty. Lime after every three harvests. Plowing is required after root crops (corn, potatoes, sugar beet, sugarcane). Mulch stubble before cultivating: +2.5%. Rolling after sowing: +2.5%. Rolling pushes small stones back into the soil so they don't damage machines (no yield effect). — [GIANTS "Ground Working 101: Introduction to Yield Improvement"](https://www.farming-simulator.com/newsArticle.php?news_id=291)
- Manual: rolling +2.5%. Fertilize at least once per crop cycle, "up to 100%". Lime after every third harvest when field info says it's needed. Beehives next to canola, sunflowers or potatoes raise their yield. Herbicide carries a yield penalty. — [FS25 Manual](https://farmingsimulator.wiki.gg/wiki/Farming_Simulator_25/Manual)
- Per-step table: mulching 2.5–3%, plowing 15%, rolling 2.5–3%, lime 15% (then 10%, then 5%; re-lime every three harvests), fertilizing 45% total (2 × 22.5%; the table notes an exception for rice), weeding up to 20%. Stone picking 0% yield but stones add wear. Order: mulch → plow → lime → seed → fertilize → weed → harvest. — [itemlevel.net](https://itemlevel.net/how-to-maximize-yield-in-farming-simulator-25/)
- Lime: 2nd harvest 10%, 3rd 5%, 4th 0%. — [digistatement](https://digistatement.com/farming-simulator-25-fs25-how-to-maximize-yield) (search summary)
- Players' results: "+87%" on corn after plow, stone pick, roll, sow with fertilizer, roll, second fertilizer, no mulching; 90–95% with plowing turned off; 97% with no weeds present. Lime "tops it back up to 100% again, each application." Some players saw lime not counted (reported bug). — [Steam FS25 discussion](https://steamcommunity.com/app/2300320/discussions/0/4634862385195221212)
- FS22 (Precision Farming DLC) yield pages exist but are FS22. — [FS22 PF: Improving Yield](https://farmingsimulator.wiki.gg/wiki/Precision_Farming_DLC/Farming_Simulator_22/Improving_Yield)

### Inferences
- Sum of the community figures: 45 + 15 + 15 + 20 + 2.5 + 2.5 = 100%, which matches the "up to 100%" GIANTS/manual cap. That consistency makes the breakdown fairly plausible, though only 2.5% + 2.5% is officially confirmed.
- For a new player the biggest single steps are: fertilize twice (45%), keep weeds out (20%), plow or keep plowing done (15%), lime when due (15%). Skipping the second fertilizer pass (−22.5%) on a $20k/ha crop costs about $4.5k/ha.
- Companion value: per field, show which bonus parts are missing (needs 2nd fertilizer now, lime due, weeds present, not rolled) and the $ that each missing part costs at today's price. The FS25 game keeps these as field states (sprayLevel, limeLevel, plowLevel, weedState, rollerLevel, stubbleShredLevel; names unverified, not in docs/GAME-API.md).

### Gaps
- No GIANTS-confirmed percentages for fertilizer, lime, plowing or weeds in FS25.
- No FS25 numbers for the herbicide penalty or the growth-stage window for the second fertilizer pass.
- No numbers for how much the beehive or swathing bonus adds.
- Whether the "plowing" option in game settings removes the plow requirement (players imply it does) is not confirmed by an official source.

## Running costs: loans, leasing, wear, land

### Takeaway
FS25 shows income and expenses on the Finances screen for the current month and the previous four months. Loans are drawn and repaid at any time; interest accrues daily and is charged at month end. Players quote about $333/day per $100k borrowed, which is very expensive if left for long. Leasing has an up-front fee plus daily and per-operating-hour charges (FS19/22 rules of thumb: about 2% up front, 1% of price per day). There is no farmland leasing in the base game: land is only bought or sold.

### Cited Findings
- Finance screen: income and expenses for the current month and the previous four, plus bank loans. Extra loans are available; loan interest is paid at month end; repaying quickly reduces interest. Farm Manager mode starts with money and a loan to repay. — [FS25 Manual](https://farmingsimulator.wiki.gg/wiki/Farming_Simulator_25/Manual)
- Loans can be taken or repaid any time; interest is calculated daily; the maximum loan depends on difficulty. — [GameServerCheck](https://gameservercheck.com/en/wiki/economic-system-finances-in-fs25)
- "For every $100,000 borrowed, you'll only pay around $333 per day in interest." — [digistatement "FS25 how to make money fast"](https://digistatement.com/farming-simulator-25-fs25-how-to-make-money-fast/) (search snippet). FS22: one player reported ~$280/day on $100,000. — [Steam FS22 discussion](https://steamcommunity.com/app/1248130/discussions/0/3203744275145686027) (search summary). FS13: 0.38%/day; starting debt Easy 50k, Normal 100k, Hard 150k. — [FS13 Loans wiki](https://farmingsimulator.wiki.gg/wiki/Loans/Farming_Simulator_13)
- Start modes: "Start from Scratch" has a Hard economy, $500,000 cash and a $250,000 starting debt; Farm Manager uses a Normal economy. Start money and start loan can be set for a new save. Default starting cash $100,000 (as stated by another guide; conflicts by mode). — [Modland game modes guide](https://www.modland.net/fs25-mods/guides/game-modes-in-farming-simulator-25-fs25-what-beginners-need-to-know.html) (search snippet); [BisectHosting](https://www.bisecthosting.com/blog/farming-simulator-25-money-making-guide)
- Leasing: a starting fee plus a continuing leasing fee; suggested for expensive machines. The used-vehicle sale sells machines at reduced prices. — [FS25 Manual](https://farmingsimulator.wiki.gg/wiki/Farming_Simulator_25/Manual)
- Lease charges are a base fee, a per-day fee and a per-operating-hour fee. FS19: 2% of the value up front and 1% per day. FS22: 1.00% of the price per game day. — [gamepressure FS19 leasing](https://gamepressure.com/farming-simulator-19/leasing-how-does-it-work/zbb997); [steamah FS22 leasing guide](https://steamah.com/farming-simulator-22-hourly-leasing-cost-of-vehicles-guide/) (search summaries). I found no FS25 base-game figures.
- Wear: machines wear over time; worn ones lose speed or power. Repair at the dealer or your workshop; repaint removes the look of use. — [FS25 Manual](https://farmingsimulator.wiki.gg/wiki/Farming_Simulator_25/Manual)
- New machines are expensive but have a full warranty; used machines are cheaper but need more maintenance. Value drops with use and age; repairing before selling raises the price slightly. — [GameServerCheck](https://gameservercheck.com/en/wiki/economic-system-finances-in-fs25)
- Starting equipment sells for about $200–$50,000 each; selling unused vehicles and buildings can raise $20k–$50k early. — [BisectHosting](https://www.bisecthosting.com/blog/farming-simulator-25-money-making-guide); [g-portal/holy.gg, per search summary](https://g-portal.com/en/blog/farming-simulator-25-ways-to-earn-lots-of-money)
- Land: buy land for fields, buildings, pens or forest; sell land you own; you can't work others' land except on contracts. Buying small adjacent fields and merging them is recommended early. — [FS25 Manual](https://farmingsimulator.wiki.gg/wiki/Farming_Simulator_25/Manual)
- All leasing and loan "systems" with set rates (4%/yr, 8%/yr + 10% down, hire purchase) are mods. — [Vehicle Leasing mod](https://www.kingmods.net/en/fs25/mods/82737/vehicle-leasing); [Realistic Leasing](https://www.kingmods.net/en/fs25/work-in-progress/2208/realistic-leasing); [Hire Purchasing](https://www.farming-simulator.com/mod.php?mod_id=327821)

### Inferences
- $333/day per $100k is ~0.33%/day. That is simple arithmetic, not a source claim, and if a "day" is one in-game day with several days per month (a setting), real cost per month depends on the days-per-period setting. Either way a loan held for a year is very expensive compared with crop margins, so "interest paid this month" and "cost of keeping this loan another month" are useful numbers.
- If FS25 leasing follows FS19/22 (~1% of price per day plus per-hour), a lease held for more than a few weeks costs more than buying used. The dashboard could show each leased vehicle's running lease cost and a "buy vs keep leasing" break-even.
- Since contracts already show "net after lease", the same lease cost could apply to the farm's own leased vehicles.

### Gaps
- No official FS25 loan interest rate, maximum loan, or how either varies by difficulty.
- No FS25 base-game lease percentages (up-front, per day, per hour).
- No FS25 numbers on maintenance cost per hour or the wear rate. Finance categories on the screen were not listed in any source I could read.
- No FS25 land prices per ha.

## Storage and production chains; animals early

### Takeaway
Storing harvest in silos to sell at the seasonal peak is the simplest sell-side lever (see wheat +47%). Production chains raise value but cost a lot up front. The greenhouse, especially lettuce, is the most-cited cheap production start: about $36k to build and about $7.2k profit per month, roughly a 5-month payback. Animals have medium cost and high profit but need feed and care, so guides treat them as mid-game.

### Cited Findings
- Harvest can be stored in silos and sold later. Production chains raise value: sawmill (planks, wood chips) → carpentry (furniture); dairy; bakery (flour, sugar, milk, eggs, butter, strawberries → bread, cake). The 1 MW biogas plant makes digestate fertilizer. Greenhouses (strawberries, tomatoes, lettuce), mushroom greenhouses and rice sapling greenhouses. An extra water tank next to a greenhouse raises its water capacity. — [FS25 Manual](https://farmingsimulator.wiki.gg/wiki/Farming_Simulator_25/Manual)
- Greenhouses grow garlic, chilies, spring onions, tomatoes, lettuce, strawberries and more. Input: water. Output: pallets, which can be sold, processed, or put in farm shops. New factories in FS25: paper, cement, cooper, rope maker, dairy, canning. Farmer's markets in Riverbend Springs and Hutan Pantai pay more for larger deliveries; Hutan Pantai stores close if you don't deliver in time. — [GIANTS preview: Farm Shops, Farmer's Markets, Greenhouses](https://www.farming-simulator.com/newsArticle.php?news_id=577)
- Large Tarp Greenhouse: 36,000 in the build menu, about 7,151 profit/month on lettuce, 5-month payback (Normal). — [search summary of FS25 money guides (bloxodes / holy.gg)](https://bloxodes.com/articles/farming-simulator-25-how-to-make-money)
- Lettuce about $7,200/month or $40,000/year, depending on how much is sold. — [BisectHosting](https://www.bisecthosting.com/blog/farming-simulator-25-money-making-guide)
- Income categories rated by one guide: grain sales low expense / medium profit; animal products medium / high (needs feed and care); production chains high / very high; forestry medium / medium-high (depends on owning machines); missions low / medium. — [GameServerCheck](https://gameservercheck.com/en/wiki/economic-system-finances-in-fs25)
- Animals: chickens (eggs), horses (training/riding raises sale value), sheep (wool to the spinnery), cows (milk; TMR raises productivity), water buffalo and goats (milk), pigs (sale, manure), bees (honey; beehives also raise yield of nearby canola, sunflowers, potatoes). Feed can be bought or made on the farm. — [FS25 Manual](https://farmingsimulator.wiki.gg/wiki/Farming_Simulator_25/Manual)
- Contracts are great early for cash flow, but production chains outpace them once the farm grows. — [Steam FS25 discussion (search summary)](https://steamcommunity.com/app/2300320/discussions/0/4634862878162222831)

### Inferences
- The greenhouse is the clearest "passive" early money maker with a known payback. A companion could show production buildings' monthly profit, fill levels (water low = production stops) and pallets waiting to be sold. Running out of water or leaving pallets unsold are easy-to-miss losses.
- Silo contents × (peak price − today's price) is a concrete "value of waiting" figure.

### Gaps
- No FS25 numbers for bakery/dairy/other production input and output ratios or profit per month (the GIANTS preview has them only in images).
- No FS25 animal profit per head or per month.
- No figure for silo storage costs (none appear to exist in the base game, but this isn't confirmed).

## Other early income

### Takeaway
Besides contracts: sell unused starting equipment ($20–50k), greenhouses, forestry (lowest investment; wood doesn't spoil; processed wood pays more), collectibles ($250k per map), grass/silage (regrows up to 3 times a year, but a ~$200k mower/baler/wrapper setup), and wind/solar for steady income at high up-front cost. No FS25 figures found for straw bales.

### Cited Findings
- Passive income from wind turbines, solar collectors and other generators: high initial cost, steady income. — [FS25 Manual](https://farmingsimulator.wiki.gg/wiki/Farming_Simulator_25/Manual)
- Farm shops pay steadily once you stock them. — [FS25 Manual](https://farmingsimulator.wiki.gg/wiki/Farming_Simulator_25/Manual); [GIANTS preview](https://www.farming-simulator.com/newsArticle.php?news_id=577)
- Collectibles: Riverbend Springs and Hutan Pantai $10,000 each × 25 = $250,000; Zielonka $5,000 × 50 = $250,000. Silage setup (mower, baler, wrapper) ~$200,000; grass regrows up to three times a year. — [BisectHosting](https://www.bisecthosting.com/blog/farming-simulator-25-money-making-guide)
- Forestry needs the least investment; wood doesn't spoil, so you can wait for good prices; processed wood sells for more. — [patchcrazy forestry guide](https://patchcrazy.co.uk/fs25-forestry-guide-how-to-make-money-via-forestry-in-farming-simulator-25/); [g-portal](https://g-portal.com/en/blog/farming-simulator-25-ways-to-earn-lots-of-money) (search summaries)
- Contracts can bring $5,000–$10,000 per task. Wood transport contracts need no extra purchases such as fertilizer pallets. — [search summary of FS25 money guides](https://sportskeeda.com/esports/10-ways-quickly-make-money-farming-simulator-25)
- FS19 only: one player made +51,000 € from canola straw (modded game). — [Steam FS19 discussion](https://steamcommunity.com/app/787860/discussions/0/2961643452369565430) (search summary)

### Inferences
- For a new save, the highest-leverage non-contract information is probably, in order: (1) when and where to sell stored crops (seasonal swing ~47%); (2) which yield steps each field is missing (up to +100%); (3) what to sow now, given the calendar; (4) what loans and leases cost per day/month; (5) the state of production buildings and greenhouses (water, output pallets, monthly profit).
- Collectibles are worth $250k per map, a large sum early. A collected/remaining count could be useful if the mod can read it (not verified).

### Gaps
- No FS25 straw or bale prices.
- No FS25 figures for wind/solar cost or income.
- No FS25 numbers on tree planting or poplar profitability beyond the crop table ($119 per 1,000 L, 56,400 L/ha).
- I did not watch the YouTube money guides (e.g. "How to get 100% yield bonus, and is it worth it?" linked in a Steam thread), so their numbers are not included.
