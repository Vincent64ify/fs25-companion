# Plan

Later ideas for FS25 Companion, with no history and no checks. Elsewhere:

- what's built, and where each feature stands: the table in
  [specs/README.md](../specs/README.md);
- how it works, and the ground rules: [ARCHITECTURE.md](ARCHITECTURE.md);
- small fixes, and what's waiting for a spec: [NEXT.md](NEXT.md);
- a feature's live check: its spec; game names nobody has confirmed:
  [GAME-API.md](GAME-API.md#not-verified-yet).

## Where it's going

(Vincent, 2026-12-02; the research behind it:
[reports/FS25 new save next feature.md](../reports/FS25%20new%20save%20next%20feature.md).)

**No game menu but the settings.** A player never opens a game menu
except the game's settings. Construction stays in the game too: buildings
are placed in the world. Each game menu becomes a dashboard page: first
what it shows, then what it does, in a second spec (as contracts went,
0018 then 0019). Pages still missing, roughly by what they're worth to a
new save:

- **Prices:** every sell point's price per fill type, the best one, and
  how far today's price is from the year's peak. A new save has no
  history, so the year's curve has to come from the game
  (`economyManager`'s historic price and seasonal factor, names only so
  far: a live key dump first).
- **Calendar**, folded into the field plan: what can be sown this month,
  and each field's steps in the order they're done (the field panel's
  Needs row grows into it).
- **Garage:** each vehicle's fuel, damage, upkeep; repair, sell.
- **Finances:** income and costs, the loan and its daily interest; take
  and repay.
- **Productions**, **Animals**, **Workers** (hire, stop, where they are)
  and **Statistics**.
- **Shop:** buy and lease machines. Images: base game ones from the game's
  install, a mod's from its zip in the mods folder; a DLC's are inside its
  encrypted `.pdlc`, so they need a fallback (brand and category, or
  GIANTS' website, if an item can be matched to its picture there).
  Images stay on the player's PC, never in the repo.

**The advisor.** With every page built, the dashboard says what to do
next, at all times, for the way this player plays:

- **One scale:** money per hour of the player's own time. Game speed and
  AI workers change how much work an hour of the player buys.
- **The player's style:** a short wizard when the companion sees a save
  for the first time, and again from Settings on an existing save. What
  they enjoy (contracts, crops, animals, productions, forestry), whether
  they hire workers, how much debt they'll take, the current goal ("save
  for a combine"). Kept per save in the companion, so every tablet shares
  it. What the player actually does may tune it later; the advisor always
  says why.
- **One tap from doing it:** each recommendation opens the page that does
  it ("Take contract 14" opens it with Accept ready).
- **The save's own settings:** stones, lime, weeds, seasonal growth and
  Precision Farming change what's worth doing, so one shared helper reads
  them for every page.
- **It grows with the pages:** a first advisor on contracts and the
  player's fields; each new page's spec adds its data to it.

## Later

- **The game's time scale** (Vincent, 2026-11-10): what runs on the game
  clock, such as production buildings, speeds up with it, so a screen
  for those would need `env.timeScale` (from
  [specs/0017](../specs/0017-game-speed.md)). Vehicles keep real-time
  rates, so the dashboard's estimates need nothing
  ([specs/0021](../specs/0021-gps-screen.md)).
- **GPS settings: as last time with this tool** (Vincent, 2026-11-26,
  from [specs/0022](../specs/0022-steering-assist-settings.md)'s
  revision 3; sketched on the GPS canvas's board "Glance day recall"):
  after a hitch the game puts the settings back to Auto. A button under
  the field's tag, "As last time with the LEMKEN Smaragd: 5.0 m · 2
  headlands · 0.3 m right", puts that tool's last width, headlands and
  offset in the draft. Not the direction: it's the field's. Kept in the
  browser, per tool.
- **GPS lanes on the Map** (Vincent, 2026-11-19, from
  [specs/0021](../specs/0021-gps-screen.md)'s questions): the lanes of
  the field you're on as a Map layer you can switch on and off, from the
  GPS screen's `steering_course` topic.
- **AI workers:** their routes on the map.
- **AI worker button opens the game's worker screen** (spec 0008's live
  check, 2026-10-31): `TOGGLE_AI` does nothing in a vehicle with no job
  set up, so the button can't hire. A tap should open the game's AI job
  screen (pick the job there), and stop a worker that runs. Opening that
  screen from the mod needs a game GUI call nobody has verified, so it
  gets its own spec (Vincent, 2026-11-10). Open for that spec (spec
  0020's review, 2026-11-18): the mod presses `TOGGLE_AI` down only, and
  per the game's source (unverified) its handler acts on a later call.
  Does a dashboard tap leave the H key's hold timer armed, so the next
  real H opens the AI Settings dialog? And was the missing job the real
  cause?
- **Refill from the dashboard** (Vincent, spec 0011's live check,
  2026-11-02): a button for the game's Refill when the game offers it.
  Complex, so it gets its own spec (Vincent, 2026-11-10): a tool fills
  from many sources (a sell point, your own silos and tanks, another
  vehicle or tool, pallets, big bags ...), each its own game activatable
  or fill trigger, names unverified.
- **Multiplayer compatible** (Vincent, 2026-11-26): the dashboard works
  in a multiplayer game, on the host and on a client. Nothing has been
  tried in multiplayer yet. Known now: a contract's actions and Steering
  Assist's settings work only where the game is the server. Not checked:
  what a client's mod can read and press, and that money, fields and
  contracts are the player's own farm's.
- **Parked vehicles only on change** (Vincent, 2026-12-02): `vehicles`
  sends every vehicle on the map twice a second, about 13 kB with a
  contract's lease machines, and most of it is the same each time. Send a
  vehicle that hasn't moved or changed less often, with the companion
  merging them. A Protocol change, so a spec; only if the stream's size
  ever matters (mod 0.24.2 sends the slow topics only on change, 0.24.3
  rotates at 8 MB).
- **Tray app:** the companion as a system-tray app, packaged with
  PyInstaller.
- **A hosted relay:** a separate service, plus a `--relay <url>` option on
  the companion that forwards the same viewer messages up and commands
  down. Pairing and tokens live only on the relay; nothing local depends
  on it. It needs an enrolment step and storage limits: the old relay let
  any visitor fill its disk with uploads (F3 of the code review of
  2026-10-30).
- More screens, layout editing and other brands are under Later in
  [THEMES.md](THEMES.md#later).

## Ruled out

Front loader and crane control from the dashboard (Vincent, 2026-10-24:
"not efficient"), and with them held controls (press and release).
