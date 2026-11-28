# FS25 Companion

A live dashboard for Farming Simulator 25 on a tablet or second monitor.
The mod (`mod/`, Lua) writes an NDJSON file; the companion (`companion/`,
Python + FastAPI, `python -m companion`) tails it, keeps the state, writes
commands and serves the web dashboard (`web/`, vanilla ES modules +
Leaflet), which shows it and sends commands back.

## Before you code

- **Features are spec-driven.** Read the feature's spec in `specs/` first
  ([specs/README.md](specs/README.md) has the workflow). No spec yet → draft
  one from `specs/_template.md` (or `/spec new <name>`) and get it approved
  before writing code. Small fixes go in `docs/NEXT.md` and need no spec.
- **Ground rules** are in
  [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md#ground-rules), with how the
  parts work together: same on Windows and macOS, no build step, one piece
  per feature, world meters, never break the game (unverified game API
  names go through `mod/src/Api.lua`), Protocol v1 (topics gain fields
  freely).
- **Game API facts** that are confirmed live are in
  [docs/GAME-API.md](docs/GAME-API.md). Anything not there is unverified:
  say so in the spec's Data contract table.
- **Design** (look, layout, icons) is in [docs/THEMES.md](docs/THEMES.md).
- **One home per fact.** A feature's detail and its status live in its
  spec and the table in `specs/README.md`, nowhere else. `docs/PLAN.md` is
  only later ideas; it keeps no history and no checks.

## While you code

- Write the spec's automated acceptance tests first, then the code.
- Match the code around you: `// @ts-check` and JSDoc in `web/`, short
  comments that say where a game name comes from in `mod/`.
- When behaviour changes from the spec, update the spec in the same
  change: it must always say what the code does now.
- A mod change bumps the version in `mod/modDesc.xml`.

## Checking

```bash
uv run --python 3.13 --no-project --with-requirements requirements-dev.txt python -m pytest mod/tests companion/tests tests
```

- Python comes from uv only (no system Python). The launch configs run
  through `uv run` too.

- `tests/test_golden.py` pins every message a viewer gets from the Solek
  replay (`fixtures/golden_viewer.ndjson`); `GOLDEN_UPDATE=1` rewrites it,
  only when a change to what viewers get is on purpose.
- `web/test.html` (all green) through the `replay-solek` launch config
  (`.claude/launch.json`, port 8124): `http://localhost:8124/test.html`.
- The same replay is the browser-pane check for screens at 1180×820, day
  and night.
- Live checks need the game: list them in the spec's Live check section
  for Vincent to run; never tick them yourself.
- During a live check the game runs on this PC: run
  `uv run --python 3.13 --no-project --with-requirements requirements.txt python scripts/livewatch.py`
  in the background (the mod's log lines,
  acks and cab changes) and the `live` launch config (port 8125) to press
  the dashboard's buttons; Vincent sets up each rig and says what the game
  showed. Read the files, never guess.

## When it's done

- Tick the automated boxes, set the spec's Status to built, add a Log line.
- After a live check: tick the boxes Vincent confirmed, move verified API
  names into `docs/GAME-API.md` (and out of its "Not verified yet" list),
  set Status to live-checked, and update the table in `specs/README.md`.
