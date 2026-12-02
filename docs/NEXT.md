# Next

Things to do next, in no particular order: small fixes, which need no
spec, and features waiting for one. Longer-term ideas are in
[PLAN.md](PLAN.md).

- **The stream still rotates fast, from `vehicles`** (2 MB; every ~43 s
  with a combine on a contract field, seen 2026-11-30). Mod 0.24.2 sends
  contracts, fields, farmlands and hotspots only when they change (41%
  less on a 75 s stream of 2026-12-01), so what's left is `vehicles`:
  every vehicle on the map, twice a second, 13 kB with a contract's
  lease machines. Next: measure a big save's message, then send a
  vehicle that hasn't moved or changed less often (a Protocol change, so
  a spec).
- **Contracts: what a baling contract counts** ([spec 0018](../specs/0018-contracts.md)).
  Its progress shows (the game's completion), and it has no litres to
  deliver (spike, 2026-11-17). Not known: whether completion is the share
  of the windrow's straw picked up (`spawnedLiters` 24,324 l laid,
  `THRESHOLD_LITERS` 1500) or of the area, and whether any straw or bales
  are yours to keep (an Extra). Check: at a noted %, the litres in the
  bales made against `spawnedLiters` × completion; then see what's left
  after it finishes. (Mod 0.20.5 no longer reads BetterContracts'
  `BaleMission.FILL_SUCCESS_FACTOR`; the web gives baling no factor.)
