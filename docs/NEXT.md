# Next

Things to do next, in no particular order: small fixes, which need no
spec, and features waiting for one. Longer-term ideas are in
[PLAN.md](PLAN.md).

- **Harvester page: findings from the live check, 2026-11-30**
  ([spec 0023](../specs/0023-experimental-theme-harvester.md)):
  - **No time to empty while unloading.** A whole unload took 37 s
    (about 15 kl/min). The box showed "–" throughout, with no EMPTY mark
    or countdown ticks. The rate came only once the tank was empty
    (−10.8 kl/min, too low). Unloading needs a rate from the last few
    samples, not the 20 s stretches.
  - **Standing or ready still shows a time.** At 0 km/h the box kept
    0:05 to 7:18 and "+688 L/MIN", and the timeline kept CALL and FULL,
    from the last minute's rate. The spec says "–" and no marks. With
    the tank full it showed 0:00 once and "–" once.
  - **Minute-tick labels pile up** at low rates (about 340 l/min, 4 % a
    minute): "1 MIN" hides under FULL, and 2 to 6 MIN stack together.
    Thin them out when they're closer than a label's height.
  - **Timeline labels near NOW run into the strip's title:** "CALL NOW"
    and "LANE END 0:02" flipped to the left sit over "NEXT / 12 MIN".
  - **Once empty,** the readout's rate overlaps the magenta EMPTY label,
    and the panel and timeline keep "Fits… / AFTER THIS TANK" after the
    flow stops.
  - **The "full" diamond lands a turn early:** the forecast counts the
    headland turn, which cuts no crop, as filling. Counting only time on
    lanes would fix it (Vincent to decide whether check 2 passes as is).
  - **Which name finds the pipe's target:** log the one `Api.pipeTarget`
    used, once, so GAME-API.md can name it.
- **The stream rotates every ~43 s** (2 MB) with a combine on a contract
  field: vehicles messages are about 13 kB each and contracts about 22 kB.
  Seen on 2026-11-30; worth a look at what fills them.
- **Contracts: what a baling contract counts** ([spec 0018](../specs/0018-contracts.md)).
  Its progress shows (the game's completion), and it has no litres to
  deliver (spike, 2026-11-17). Not known: whether completion is the share
  of the windrow's straw picked up (`spawnedLiters` 24,324 l laid,
  `THRESHOLD_LITERS` 1500) or of the area, and whether any straw or bales
  are yours to keep (an Extra). Check: at a noted %, the litres in the
  bales made against `spawnedLiters` × completion; then see what's left
  after it finishes. (Mod 0.20.5 no longer reads BetterContracts'
  `BaleMission.FILL_SUCCESS_FACTOR`; the web gives baling no factor.)
