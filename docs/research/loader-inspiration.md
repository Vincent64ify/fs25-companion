# Loader page: inspiration

Research for a fresh look at the Vehicle tab's Loader page (2026-12-05),
done before the directions on the board
[Loader: four directions](https://claude.ai/artifact/V8wFr9H8EvYr1wTbpsaJEK)
(private, on claude.ai). Unlike the Harvester round
([harvester-inspiration.md](harvester-inspiration.md)), the page stays in
New Holland style: its colours, type, icons and finish are fixed, and the
layout is free. Each line is **the idea worth stealing**, not the look to
copy. Brand names are named only to say where an idea comes from.

What the driver needs to know, from
[spec 0002](../../specs/0002-vehicle-screen.md), in order:

1. what's on the loader (a bucket's fill type and litres, a pallet, a bag,
   or nothing);
2. what am I filling, and how full is it (the target, its unit and its
   weight against the limit);
3. how many more loads it takes ("≈ n more loads", or Full);
4. what I've moved so far (the tally: loads and tonnes, per fill type).

## Loader and telehandler cabs

1. **Cat Payload for wheel loaders.** The monitor shows the bucket, the
   truck and the target weight, the pass count and the progress at once.
   An "oops" key takes the last pass back before it's locked in. *Steal:*
   the target as passes: "pass 4 of 6" beats a percentage, and the count
   is the page's spine.
   ([Cat: hit load targets](https://www.cat.com/en_US/articles/for-owners/hit-exact-load-weights-using-payload-for-wheel-loaders.html),
   [Cat: Payload for wheel loaders](https://www.cat.com/en_GB/products/new/technology/payload/payload/113101.html))
2. **Cat Advanced Payload, tip-off.** With a target locked in, the last
   bucket tips off only what the truck still takes, into the truck or back
   onto the pile. *Steal:* the last load is different: show what the
   target still takes against what's in the bucket, so "this one won't
   fit" is visible before you lift.
   ([Cat: Advanced Payload with Assist](https://www.cat.com/en_US/articles/for-owners/how-to-use-cat-advanced-payload-with-assist.html))
3. **Loadrite scales (Trimble).** The target figure counts down by each
   bucket's weight, so the big number is always "left to load". There are
   two tip-off modes, truck and pile. *Steal:* count down, not up: the
   biggest number is what's left, and it reaches zero.
   ([Loadrite quick reference](https://aptella.com/wp-content/uploads/2021/06/UK761150_English_Rev-1-5_Quick-Reference-Guide.pdf),
   [weighing brochure](https://aptella.com/wp-content/uploads/2024/04/Weighing-Brochure-2024-Web.pdf))
4. **Volvo Load Assist, On-Board Weighing.** It weighs while the machine
   moves, so work never stops for a reading. A Load Ticket app turns each
   finished load into a digital ticket sent to the office. *Steal:* a
   finished target becomes a ticket, a row in a log with its fill type,
   tonnes and time, instead of the tally being only one sum.
   ([Volvo: On-Board Weighing](https://www.volvoce.com/europe/en/volvo-services/load-assist/on-board-weighing/),
   [Volvo: Load Assist features](https://www.volvoce.com/united-states/en-us/about-us/news/2022/volvo-construction-equipment-expands-load-assist-features-for-wheel-loaders))
5. **Komatsu SubMonitor.** A second touchscreen beside the main monitor
   that does weighing and shows productivity. *Steal:* our page is that
   second screen: it can afford one job done big.
   ([Komatsu: SubMonitor](https://www.komatsu.eu/en/news/komatsu-submonitor-for-wheel-loader),
   [WA485-11 brochure](https://www.komatsu.com/content/dam/komatsu/websites/oceania/documents/brochures/wheel-loaders/wa485-11-brochure.pdf))
6. **Merlo ASCS.** The 10-inch screen recognises the tool on the boom and
   redraws the load chart for it, showing the load, where it is, and the
   tool. *Steal:* the page changes shape with the tool: a bucket gets a
   level, forks get "what's mounted", a lifter gets its bags.
   ([Merlo: ASCS](https://www.merlo.com/bra/en/news-events/ascs-merlo-innovation-at-the-service-of-safety/))
7. **JCB IntelliWeigh and the load moment indicator.** The weight shows
   in the Loadall's own information display, beside a load moment bar that
   lights up as the limit gets closer. *Steal:* the weight limit as a bar
   with a zone, not a second fraction to read.
   ([JCB: boom automation with weighing](https://www.jcb.com/en-GB/explore/insight/news/2025/11/jcb-launches-loadall-boom-automation-with-weighing/),
   [KHL: EN15000](https://www.khl.com/news/all-jcbs-ce-telehandlers-meet-en15000/1059687.article))

## Scales, yards and loadouts

8. **Truck scale remote displays.** One large weight readout for the
   driver, plus a stop / go light, sequenced with the gate. *Steal:* one
   number big enough for arm's length, and one state that says go.
   ([Mettler-Toledo: truck scale guide](https://online.flippingbook.com/view/840368066),
   [Rice Lake: traffic light kits](https://ricelake.com/products/traffic-light-kits))
9. **Haul-road signs (MSHA).** Drivers pass a sign at 15–20 mph and have no
   time for dense text: the key fact gets its own sign. *Steal:* one fact
   per area, readable at a glance; no paragraph on the page.
   ([MSHA: surface haulage slide](https://arlweb.msha.gov/TRAINING/surfhaul/slide65.htm))
10. **Train loadout systems.** Each car has its own target, worked out from
    its maximum gross weight minus its empty weight. Each car's real weight
    is logged for the manifest. *Steal:* every target has its own target,
    from its own limit. The session is a row of targets, each filled and
    logged.
    ([Rockwell: MRA train load-out](https://www.rockwellautomation.com/en-au/company/news/case-studies/mra-pioneers-industry-leading-train-load-out-automation-technology.html),
    [Apex Loadout manual](https://www.scribd.com/document/648484880/Apex-Loadout-Manual))
11. **ABB QuayPro (ship-to-shore cranes).** A live view of the bay with the
    work still to do, and moves per hour, average and slowest move.
    *Steal:* the target's room drawn as slots: done, this one, still to
    do. Plus a pace figure (loads per hour).
    ([ABB: QuayPro](https://new.abb.com/ports/solutions-for-marine-terminals/our-offerings/container-terminal-automation/crane-ocr/quaypro))
12. **Forklift vehicle-mounted terminals.** They say what to pick and where
    it goes, and have the driver confirm it. Voice systems aim for
    "eyes-up" work. *Steal:* "from → to" as the page's grammar: the load on
    the left, where it goes on the right, and the move between them.
    ([Logistics Management: tech on lift trucks](https://www.logisticsmgmt.com/article/technology_on_lift_trucks/Warehouse),
    [Honeywell: voice for forklifts](https://automation.honeywell.com/content/dam/pss/en/documents/software/guided-work/why-brady/2026-advancing-forklift-operations-through-voice-enabled-technology-solution-brief.pdf))
13. **Machine control cut / fill (Leica iCON, Trimble Earthworks).** The
    panel shows how much is left to cut or fill, so no grade checks are
    needed. *Steal:* the target as a level with a line where it's done, and
    the gap between them labelled.
    ([Leica: iCON iGW3](https://leica-geosystems.com/en-gb/products/machine-control-systems/loaders/leica-icon-igw3---3d-wheel-loader-system),
    [Trimble Earthworks brochure](https://frontierprecision.com/wp-content/uploads/2026/02/Frontier-Precision-Civil-Construction-Trimble-Earthworks-Grade-Control-Platform-for-Wheel-Loaders-Brochure.pdf))

## Weight against a limit

14. **Aircraft load and trim sheet.** Weight is plotted inside an envelope,
    and "inside or outside" is the answer, not the numbers. *Steal:* the
    target's two limits (volume and weight) as one chart: a dot that has
    to stay inside the box.
    ([SKYbrary: load and trim](https://skybrary.aero/articles/aircraft-load-and-trim),
    [Airbus Safety First: weight and balance](https://safetyfirst.airbus.com/understanding-weight-and-balance/amp/))

## Game HUDs and live screens

15. **Factory-game rate tools (Factorio mods, after Satisfactory).** Rates
    are always given in the same unit of time, with averaging windows to
    pick from. *Steal:* the session as a rate, "t per hour", over one
    fixed window, so the number stays steady.
    ([Rate Calculator Tooltip](https://mods.factorio.com/mod/factorio-rate-calculator-tooltip),
    [Tiny Production UI](https://mods.factorio.com/mod/tiny-production-ui))
16. **Apple's Activity rings.** Progress toward one goal per ring. Closing
    it is the event, and the rings mean only that. *Steal:* the target
    "closes" (Full) as a clear end state; the shape means one thing only.
    ([HIG: activity rings](https://developer.apple.com/design/human-interface-guidelines/activity-rings))

From the Harvester list, still worth stealing here: the interval (12,
"room for n more"), the dark cockpit (9, quiet while normal), shape follows
the moment (16), and Tesla's vignette (14, the target as a place beside
you).

## Patterns across the list

- **Count passes, count down:** Cat's pass count, Loadrite's target
  counting down and the crane's moves still to do. The big number is
  what's left, in loads.
- **From → to:** forklift terminals, the loadout's chute and car, the
  bucket and the truck. Two containers and the move between them.
- **The last load is special:** tip-off. Room that is smaller than one
  bucket deserves its own look.
- **The session is a log:** load tickets, per-car manifests, crane
  statistics. Finished targets become rows; the pace is a rate.
- **One fact per area at arm's length:** scale displays and haul-road
  signs.
