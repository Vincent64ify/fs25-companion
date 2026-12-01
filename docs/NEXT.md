# Next

Things to do next, in no particular order: small fixes, which need no
spec, and features waiting for one. Longer-term ideas are in
[PLAN.md](PLAN.md).

- **Harvester page** ([spec 0023](../specs/0023-experimental-theme-harvester.md)),
  small things from the live check on 2026-12-01:
  - **Which name finds the pipe's target:** log the one `Api.pipeTarget`
    used, once, so GAME-API.md can name it.
  - **A trailer at its limit:** the panel says "0.0 tanks of room · < 1
    min of crop" and the timeline's green bar "TRLR ROOM · 0 MIN OF
    CROP". "Trailer full" in amber would say it.
  - **The "1 tank" bracket** is squeezed into the tape's top at 97 %.
  - **The Close ruler's lane numbers overlap** where a lane is cut in two
    by a notch (lanes 6 and 7 on field 124).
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
