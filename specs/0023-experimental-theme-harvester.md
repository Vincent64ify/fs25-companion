# 0023: Experimental theme: its chrome and the Harvester page

Status: live-checked
Mod: 0.24.1 · Started: 2026-11-29 · Design: the canvas
[Harvester: experimental](https://claude.ai/artifact/P5R8fKd2piTmGiMZ5mf3qG)
(private, on claude.ai; version 5, at 1158 × 676 and 1180 × 820, day and
night; rounds 2 and 3 approved by Vincent on 2026-11-29). Round 1, five
blank-slate directions:
[Harvester: five directions](https://claude.ai/artifact/Av8C4CrSTSKWd4pQxUZemq).
Research: [docs/research/harvester-inspiration.md](../docs/research/harvester-inspiration.md).
It replaces spec 0001's revision 4 draft, dropped the same day.

## Goal

A second theme, **Experimental**, for screens designed from a blank slate
rather than from a real terminal. It looks like a raw cockpit instrument:
B612 type, plain rules, boxed readouts and keys that say what they do in
words. Its first screen is the Harvester page. It answers what a driver
needs while harvesting, in this order: when am I full, is a trailer there
and does it have room, is the pipe over it, how much of the field and the
contract is left, and is my speed right for the header. Each answer is a
shape you read at arm's length in under a second. New Holland style, its
specs and docs/THEMES.md don't change. Experimental is picked in Settings
like any theme.

## Behaviour

### The theme

- **Picking it:** Settings' theme list gains "Experimental", with the note
  "Raw cockpit look, designed from a blank slate". Internal id
  `experimental`; the URL override `?theme=experimental`. As for every
  theme, the choice is saved per device and switching reloads the page
  (THEMES.md, How a theme is built).
- **Screens:** it has the same tabs as New Holland style (Map, Vehicle,
  GPS, Contracts), and only the Harvester page is designed. Every other
  screen (the Map, the Vehicle tab's Tractor and Loader pages, GPS,
  Contracts) shows one boxed note in the page area: the screen's name,
  "NOT DESIGNED YET IN THIS THEME", and under it "Settings › Theme
  switches back to New Holland style". The chrome stays around it, so the
  tabs, the column and the readout work as usual. The note has no key of
  its own, because SETTINGS is already in the status strip (one control
  per action).
- **New Holland style** keeps its look. Its Settings list gains the
  Experimental card, with a small drawing of this theme as its thumbnail
  (the only lines added to its stylesheet).
- **Sizes:** the iPad mini in landscape (1158 × 676) is the smallest
  screen designed for. Bigger screens (1180 × 820 and up) give the page
  more room, and nothing moves. Smaller screens and portrait aren't
  designed for, and there's no stacked layout.
- **Colour has a job:**
  - **Ink:** what's true now (levels, the combine, outlines).
  - **Cyan:** a target or a limit someone set (the call level, the
    header's limit, the contract), and the selected tab or view.
  - **Magenta:** a prediction (the path, "full", the minute ticks).
  - **Green:** on, room, flowing.
  - **Amber:** needs a hand. While things are as they should be, the
    screen shows no amber.
- **Palettes:**

  | Role | Day | Night |
  |---|---|---|
  | Ground | `#dde3e7` | `#020407` |
  | Chrome bar | `#cfd6db` | `#070c11` |
  | Tape (readouts, the column's empty part) | `#f8fafb` | `#0c1218` |
  | Rule | `#29323a` | `#a9b6c2` |
  | Ink | `#0b1014` | `#f1f5f8` |
  | Muted | `#56626c` | `#7f8e9b` |
  | Green | `#0d8338` | `#36dc75` |
  | Cyan | `#08719c` | `#3ad0ff` |
  | Magenta | `#ad128b` | `#ff57d9` |
  | Amber | `#a86300` | `#ffb21f` |
  | Tank fill | `#b8c7d3` | `#24384a` |
  | Trailer fill | `#b2d3bb` | `#1f3f2d` |
  | Key | `#c9d1d7` | `#0c1218` |
  | Crop to do | `#eef0e4` | `#111d16` |
  | Stubble (worked) | `#b6c1c9` | `#1b2731` |

- **Type:** B612 for labels and readouts and B612 Mono for scales and
  secondary values, self-hosted in `web/vendor/fonts/` (SIL Open Font
  License) like Archivo. Labels are in capitals, never under 13 px. Body
  values are 14–22 px. Each screen has one boxed readout as its big
  number.
- **Shapes:** 1.5–2 px rules and boxes. No rounded corners, shadows or
  gradients.
- **Keys:**
  - **Look:** a plain box with two lines: what it does (capitals, bold),
    and its state under it.
  - **On and off:** on is bold and green ("ON", "LOWERED"). Off is grey
    ("OFF", "IN"). A momentary key (Cruise −, Cruise +, Attach) shows its
    name only. Lights add their stage ("ON 1/3"), Cruise its set speed
    ("ON 8"). Fold and Straw say which, not on or off, so both their
    words are grey, as their tiles in spec 0001.
  - **Wrong state:** a key in the wrong state for the moment has amber
    words and a thick amber frame. Examples: the pipe out while
    harvesting with no trailer under it, the header raised while the
    thresher is on and the combine moves.
  - **No lamps or icons.** A key that can't act now reads "–" and dims,
    as in New Holland style. One exception: FOLD's switch between the
    combine and its header shows their two icons, as model names don't
    fit (spec 0001 revision 5, 2026-12-08).
  - **Size:** at least 44 px.

### The chrome

Measured at 1158 × 676. On 1180 × 820 the page gets the extra room.

- **Status strip** (top, 44 tall and its 2 px rule, edge to edge): the
  same information as New Holland style's status bar:
  - on the left, a SETTINGS key, the map's name and the alerts ("NO
    ALERTS" when none);
  - in the centre, a boxed pill with season · day · time and the game
    speed in cyan ("×5"), which opens the game speed panel (spec 0017);
    the box is drawn 34 tall, its key 44;
  - on the right, weather and temperature, money, the connection as a
    square lamp with LIVE, WAITING or OFFLINE, and a FULL SCREEN key. In
    the Home Screen app, which has no FULL SCREEN key, the connection
    ends the strip 14 px in from its edge (a key's padding).
- **Control column** (right, 156 wide): two labelled groups (cyan
  capitals), LIGHTS (Lights, Hi beam, Beacon, Hazard, Turn L, Turn R) and
  DRIVE (Cruise−, Cruise+, Cruise, Engine, Steer in Steering Assist mode or
  AI worker otherwise, Attach). Each is two columns of keys about 75 × 80.
  Labels are shortened to fit. The actions and their states are New
  Holland style's (specs 0012, 0016, 0020).
- **Tab bar** (bottom, 56 tall and its 2 px rule):
  - **Tabs:** MAP, VEHICLE ▾ with its page's name (HARVESTER), GPS, and
    CONTRACTS with its count. The selected tab has a 5 px cyan underline.
    Tabs are keys 44 tall.
  - **Readout:** one boxed row on the right with KM/H, FUEL, DEF, WEAR and
    TEMP (each a small label over its value), on every screen; on foot,
    with nothing to read, no box. On the Harvester page the speed carries
    the header's limit in cyan ("7.2 ≤ 10") and turns amber over it.
- **Page area:** 8 px gaps, 978 × 556 at 1158 × 676 (1000 × 700 at
  1180 × 820).

### The Harvester page

The Vehicle tab picks it as today (spec 0001: Screen for what I drive, a
combine). Combines only in this spec.

**Layout,** top to bottom:

1. The top row (44 tall).
2. The body: the tank column (left, 18 % of the page), the map (centre)
   and the trailer panel (right, 24 %), with 10 px between them.
3. The timeline (12 % of the page's height).
4. The machine's keys (11.5 %).

Nothing scrolls at 1158 × 676 or 1180 × 820.

- **Top row:** boxes with a bold label and a value:
  - the job and the crop ("HARV WHEAT", "UNLOAD", "READY", "STANDING",
    spec 0001's job rule, with Unloading while the pipe discharges);
  - how it steers ("SA LANE 13/28", "SA ROUND 1/2", green while it
    steers; "NO COURSE"; "AI WORKER" in AI worker mode);
  - the field ("FLD 23 46 % · 22 MIN": the course's length done, the
    lane you're on up to you, and spec 0021's time left; without a course
    the trail's share, "FLD 7 ≈ 31 %");
  - the contract in cyan ("CTR 18.4/66 KL · 3H10"), or without a
    contract the yield ("YIELD 8.4 T/HA · 21 T/H").

  On the right, the map's view switch: FIELD, AUTO, CLOSE (keys 64 × 44,
  the chosen one with a cyan underline).
- **Tank column:** a tall box that fills from the bottom with the tank's
  level, its surface a 3.5 px line (amber from Call a trailer on).
  - **Scale and call level:** a scale every 10 % on the left edge, and a
    cyan bug at the call level (spec 0001's Call a trailer: 80 % of the
    stop) with "CALL".
  - **Minute ticks:** on the right edge, magenta ticks at the levels the
    tank will reach 1, 2, 3… minutes before it's full, with FULL at the
    top. While unloading, they count down to EMPTY at the bottom. At a low
    rate they go every 2, 3, 5, 10… minutes so their labels stay 18 px
    apart, and none sits against FULL or EMPTY.
  - **The readout:** rides just under the surface (above it while
    unloading). It reads "TIME TO FULL" (cyan), the time boxed and large
    (about 60 px, a size smaller from 10:00 so it fits; amber from Call a
    trailer on, green "TIME TO EMPTY" while unloading), then "78 % · 7.3 KL" and the rate ("+650 L/MIN").
    The time and rate follow spec 0001's rules: m:ss, "–" while measuring
    ("MEASURING…" in place of the rate) or not filling. Filling is read
    from the last minute, and only while harvesting. Unloading is read
    from the last 4 s, because the pipe empties a tank in well under a
    minute. Unloading lasts while crop leaves a tank that still has some,
    so it ends when the tank is empty.
- **Map:** the field and the course, with the combine and the trailer.
  - **Frame strip** (24 tall, on top of the map):
    - on the left, the view in cyan ("FIELD", "CLOSE", "AUTO · FIELD",
      "AUTO · CLOSE");
    - on the right, a scale bar with its metres and "LANES ACROSS" (or
      "NORTH UP" without a course).
  - **No words on the map itself.** Everything that has words lives in
    the column, the panel, the top row or the timeline.
  - **Orientation:** with a Steering Assist course, the field is turned so
    its lanes run along the box's long side ("lanes across"), fixed per
    field. Nothing turns as you steer, and the three views line up.
    Without a course, it's north-up, as on the GPS screen.
  - **Field view:** the whole field, fitted with a 14 px margin.
  - **Close view:** about 13 lanes across the box's short side, never
    under 45 m. The combine sits a third of the way in from where it came.
    A lane ruler runs on the frame's ahead side (34 px), with each lane in
    view numbered and yours boxed in cyan. Lanes on one row share a label
    ("1/2/7": field 124 numbers the short lanes by its notch 1 and 2, on
    lane 7's row), a size smaller when it's long.
  - **Auto:** follows spec 0021's rules: Field while you work a lane;
    Close from a lane's last 40 m, through the turn, and back once you're
    settled for 3 s. Zoom only when lanes are under 16 px in Field.
    On a headland round its corners count as a lane's end, as on the GPS
    screen (spec 0021's Log, 2026-11-26): Close within 40 m of a corner,
    back once settled 3 s on the next side. Auto here also goes Close while a trailer
    is under the pipe (on a round too, whatever the lanes' width). Without
    a course Auto stays on Field.
  - **Keeping the choice:** it's kept in the browser (`.harvestView`),
    Auto at first. Changes glide over 0.4 s, as on the GPS screen.
  - **What's drawn:**
    - the field's outline (ink, 2 px);
    - the crop still to do, with hairlines between lanes;
    - the headland rounds as on the GPS screen: each round's two edges as
      hairlines, and the lanes' hairlines and stubble cut flush where the
      rounds begin;
    - stubble where it's worked (the course's done lanes, its rounds' done
      pieces, and this lane behind you; without a course, the trail);
    - the combine as a symbol heading where it drives (header bar and
      body; the pipe folded along it while in);
    - the trailer's home spot, a dashed box beside the combine on the
      pipe's side. It's filled by the trailer (its fill level in green)
      when one is within 15 m, and amber and empty when none is in reach;
    - while unloading, the pipe out over the trailer with three green dots
      of crop.

    Symbols are drawn bigger than life, but lanes are to scale.
  - **Predictions** (magenta):
    - the path ahead, dashed: along this lane, the turn, then the next
      lane in the course's order; on a headland round, once round it the
      way you drive;
    - "full" as a diamond on the path where the tank will be full: speed
      × time to full in metres of cutting, so the turn between two lanes,
      which cuts no crop, is passed over;
    - the call level as a cyan bar across the lane, where it will be
      reached, the same way.

    A mark that falls outside the map is pinned to its edge with an arrow
    pointing to where it is. No path while the combine stands (under
    0.5 km/h) or isn't filling.
  - **Without a course:** the line ahead is straight along the heading,
    and stops at the headland with an ink bar ("EDGE" on the timeline).
    "Full" stays on the timeline only.
- **Trailer panel** (one box, the panel's full height):
  - **Head:** "TRLR" in cyan, then where it is in mono ("UNDER PIPE · 4 M";
    "ALONGSIDE · 9 M" within 15 m; farther, "AT THE EDGE · 180 M" outside
    the field's outline, else "120 M AWAY"), then its name. The panel
    shows the trailer under the pipe, else the nearest.
  - **Tape:** a vertical tape like the tank's, filled to the trailer's %.
    A green bracket beside it spans one tankful on the trailer's own scale
    ("1 TANK"; "THIS TANK" while unloading), and a dashed bracket shows
    what's left after it. A short bracket has its label under it; a full
    trailer has none.
  - **Room:** beside the tape, big and green, "1.7" with "TANKS OF ROOM"
    and "≈ 24 min of crop" under it. Room is the trailer's free litres
    ÷ the tank's capacity; the minutes are its free litres ÷ the fill
    rate. While unloading it says "Fits / the whole tank / 0.5 tank spare
    after", or amber "Full / Trailer full first / 0.2 tank stays in the
    combine" when it isn't. A trailer at its stop (its capacity, or the
    Trailer Fill Limit: the game's MAX) reads amber "Full / trailer full /
    no room for the crop".
  - **Pipe line:** "PIPE IN · NOT OVER IT" in grey, "PIPE OVER IT ·
    FLOWING" in green, or amber "PIPE OUT · NO TRAILER UNDER IT" (and
    "PIPE OVER IT · NOT FLOWING" in ink, out over one with no crop
    flowing).
  - **Also in reach:** the other trailers within 300 m that take the crop,
    nearest first (up to two more): the name, then the distance and fill.
  - **None in reach:** the box turns amber, with "NONE ≤ 300 M", "CALL ONE
    NOW", a hatched empty tape and "0 trailers in reach".
- **Timeline** (one boxed strip): the next 12 minutes on a compressed
  scale (√time: now, 1, 2, 3, 5, 8, 12 MIN).
  - **Marks:**
    - CALL, a cyan bar (amber "CALL NOW" once it's passed with no
      trailer);
    - LANE END, an ink bar (EDGE without a course);
    - FULL, a magenta diamond, in a shaded band from the shortest to the
      longest time to full of the last minute's rates;
    - EMPTY, a green diamond, while unloading.

    Each mark has its label in bold mono beside it. A label that would
    overlap the next mark sits on its left, but never left of NOW or over
    the label before. A label that fits neither side follows the one
    before, after " · ", in its own colour ("CALL NOW · LANE END 0:02").
  - **Trailer's room:** under the line, a green bar from now to when the
    room runs out ("TRLR ROOM · 24 MIN OF CROP", an arrow past 12 min;
    while unloading, to EMPTY: "AFTER THIS TANK · ROOM FOR 0.5 MORE").
    With none in reach, a dashed amber outline to FULL and "NO TRAILER
    ≤ 300 M" ("TRAILER FULL" when the one in reach is full, which counts
    as none: CALL NOW too). After FULL with no trailer, amber hatching and
    "TANK FULL · HARVEST STOPS".
- **Machine keys** (5 across): THRESHER, HEADER, PIPE, FOLD, STRAW, as
  spec 0001's tiles (only what the combine has). A key in the wrong state
  for the moment shows it, as under Keys. Pipe's normal state is in while
  harvesting and out while a trailer is under it.
- **Standing or Ready:** the column shows the level with "–" for the
  time and no rate, the map shows no path, the timeline holds only LANE
  END if the course has one (while moving), and the keys stay. Unloading
  still shows its time to empty.
- **Units:** as spec 0001 (km/h or mph, ha or ac). Litres and tonnes as
  the game shows them.
- **Not on this page** (New Holland style's page keeps them): wear (the
  readout has it), Total and This run hectares, the header's width and
  lift bar.

## Data contract

Protocol v1; the vehicles topic gains fields, no new topic. Mod 0.24.0.

- **Mod → companion:** the controlled vehicle's entry gains `harvest` while
  it is a combine:
  - `harvest.trailers`: up to three vehicles within 300 m whose fill
    units take the tank's crop, nearest first: `{id, distance (m), fills
    (FillLevel[], as a vehicle's own), underPipe (bool)}`. Each one's
    position, heading and name come from the vehicles topic by `id` (every
    vehicle there has its pose and name).
  - `harvest.pipe`: `{over (bool), discharging (bool)}`: over a vehicle
    that takes the crop now; discharging while crop flows.
  - Absent on any other vehicle.
  - Mod 0.24.1: the log names which of `Api.pipeTarget`'s names found the
    target, once each a session ("[FS25_Companion] pipe target via
    nearestObjectInTriggers"), for GAME-API.md.
- **Web** (`web/src/types.js`): `VehicleHarvest` with the fields above.
- **Web, new:**
  - `web/src/themes/experimental/theme.js` and `theme.css`, added to
    `THEMES` in `registry.js`; B612 and B612 Mono in `web/vendor/fonts/`
    (`b612.css`, `OFL-B612.txt`, from @fontsource 5.3.0, Latin);
  - `web/src/widgets/harvestDeck.js`: the page's tank column, map, trailer
    panel, timeline and keys row, in the experimental markup, and
    `harvestSpeed` (the readout's speed with the header's limit); the view
    kept as `fs25companion.harvestView`;
  - `web/src/data/harvestForecast.js`: pure reads for time to full and its
    band, minute-tick levels, the call point, lane end, the path and the
    "full" point along the course (`cutAlong`: the turn as a gap; the lap
    on a round), the edge ahead, room in tanks and minutes, the ticks'
    step, the timeline's scale and label sides; `rates.js` gains
    `rateRange` (the band: every 20 s stretch through the last minute)
    and `recentRate` (unloading: the last 4 s);
  - `web/src/widgets/notDesigned.js`: the note, named after its screen
    (the renderer gives each widget its screen's name);
  - the chrome as variants of today's widgets: the theme's `chrome.keys:
    "words"` gives the column keys with words only (`short` labels,
    `momentary` keys, the state word) and the Vehicle tab its page's name
    after ▾; `box` readouts, `alerts`, `weatherNow` and `fullscreen` in
    words, `connection` as a lamp. New Holland style's markup is as
    before.
- **Web, reused:** spec 0001's rules (`harvestJob`, `grainTankState`,
  `rates.js`, `combineStats`); spec 0021's course and view logic (the
  close-up's Auto, the painting by transform); the steering_course topic
  (`boundary`, `segments` in order, `done`, `current`); the contracts
  topic (`fieldId`, `depositedLiters`, `expectedLiters`, `minutesLeft`).

| Name | Where from | State |
|---|---|---|
| a vehicle's fill units, `getFillUnitAllowsFillType`, `getFillUnitFreeCapacity` | FillUnit | verified (GAME-API.md, Vehicle screen) |
| `spec_pipe.targetState` | Pipe.lua | verified (GAME-API.md, Verified since Phase 0) |
| `getDischargeState()` | Dischargeable | verified, on trailers and on a combine's pipe (GAME-API.md, A combine's trailers and pipe) |
| the pipe's target: `spec_pipe.nearestObjectInTriggers`, else Dischargeable's `getDischargeTargetObject(currentDischargeNode)` | Pipe.lua, Dischargeable.lua | verified: `nearestObjectInTriggers` answers (mod 0.24.1's log, 2026-12-01); `getDischargeTargetObject` not seen answering |
| the crop with the tank empty: `getFillTypeByFruitTypeIndex(lastValidInputFruitType).index` | FruitTypeManager, Combine.lua | verified (GAME-API.md, A combine's trailers and pipe) |
| every vehicle's pose and name | vehicles topic | verified (Phase 0) |
| the steering course, the trail, contracts | specs 0013, 0018, 0021 | verified |

## Commands

None new. The keys send what today's buttons and tiles send (spec 0001:
Thresher, Pipe, Straw, Header, Fold; the column as New Holland style's).
The view switch is the web's own.

## Plan

1. **Mod:** `harvest.trailers` and `harvest.pipe` in
   `mod/src/collectors/Vehicles.lua` (the loader's `acceptingUnit`,
   `distanceBetween` and pallet check shared through its parts), the
   pipe's target through `Api.pipeTarget`; `modDesc.xml` and
   `Companion.VERSION` to 0.24.0; tests in `mod/tests/run.lua`.
2. **Web data:** `types.js` (`VehicleHarvest`, `HarvestTrailer`),
   `harvestForecast.js`, `rates.js`'s `rateRange`, with their tests.
3. **Theme:** the experimental folder (palettes, type, chrome, grid),
   B612 vendored, registry entry (Settings lists it by itself); the
   chrome's word keys and widget variants; the note widget.
4. **Page:** `harvestDeck.js`: spec 0021's course reads (`courseOf`,
   `countsOf`, `fillOf`, `progressAlong`, `roundLoopsOf`, `runOut`,
   `offsetLine`, `createGpsTimes`) drawn in one SVG whose world group is
   placed by a CSS transform (the view), the field turned "lanes across";
   spec 0001's rules (`harvestJob`, `grainTankState`, `combineStats`,
   `controlTiles` in words).
5. **Golden:** run once; it passes unchanged (the Solek replay has no
   combine, so no viewer message gains a field).

Risks:
- The pipe's target names are unverified. Without them, `underPipe` falls
  back to "within 4 m and the pipe out".
- The path along the course needs the segments' order to match how the
  game drives them. Spec 0021 found it does for lanes, but not across
  headland rounds, so the path stops at a round.
- Turning the field per course must keep spec 0021's painting fast on
  the iPad.

## Acceptance

Automated (each a test before the work is called built):
- [x] `mod/tests/run.lua`: `harvest.trailers` (the three nearest within
  300 m that take the crop, not one that doesn't, `underPipe`),
  `harvest.pipe.over` and `.discharging`; no `harvest` on a tractor; the
  pipe target's name logged once each.
- [x] `web/test.html` "experimental: theme": the registry lists it,
  `checkTheme()` passes, the URL override loads it, both palettes set
  every token, and every screen but the Harvester page shows the "not
  designed yet" note with the chrome around it.
- [x] `web/test.html` "harvest forecast": time to full and its band,
  minute-tick levels (filling and emptying), the call point, lane end
  from the course, the "full" point after a turn into the next lane,
  room in tanks and minutes, none in reach; the turn as a gap, the lap
  on a headland round, the ticks' step, the unloading rate from the last
  few seconds.
- [x] `web/test.html` "harvest deck: map": lanes-across rotation for a
  course at 37°, Field fit, Close at 13 lanes and 45 m, Auto (mid-lane
  Field, last 40 m Close, unloading Close), a mark pinned at the edge,
  the ruler's lane numbers (lanes on one row joined, by height),
  north-up without a course; the headland rounds' edges and done pieces,
  the lanes cut by the rounds.
- [x] `web/test.html` "harvest deck: panels": the trailer panel's four
  cases (alongside, at the edge, unloading, none), the pipe line's three
  texts, the timeline's marks and label sides (joined when neither side
  fits), a key's wrong state (pipe out with no trailer; out while
  unloading is normal); standing, unloading, once empty, the ticks
  thinned in a 300 px tank; a trailer at its limit (panel and timeline).
- [x] `tests/test_golden.py`: passes unchanged, so no `GOLDEN_UPDATE`:
  the Solek replay has no combine, and no viewer message gains a field.
- [x] Replay in the browser pane (`replay-solek`, `?theme=experimental`)
  at 1158 × 676 and 1180 × 820, day and night: nothing overflows or
  scrolls, every key 44 px or more, no text on the map, and New Holland
  style unchanged. The replay has no combine: the Harvester page was
  checked with a harvesting scene fed into the page (field 23's course at
  20°, lane 13; Field, Auto at the lane's end, unloading, none in reach,
  no course).

Live check (mod 0.24.0; restart the game and the companion; Solek, a
combine on a contract field with Steering Assist, and a tractor with a
grain trailer):
- [x] Settings › theme › Experimental: the chrome shows the same things as
  New Holland style's, every column key does what it does there, and the
  Map, Tractor page, GPS and Contracts show the note.
- [x] Harvesting: the time to full matches the game's fill within a few
  seconds, the call bug and the minute ticks move as the tank fills, and
  "full" on the map lands where the tank fills.
- [x] The trailer alongside: the home spot fills, the % and room match
  the game. Pipe out over it: "PIPE OVER IT · FLOWING", Auto goes Close,
  time to empty. Drive away: amber "NO TRAILER UNDER IT" on the pipe
  line and the Pipe key.
- [x] A trailer at the field's edge: its distance in the panel; none in
  300 m: the amber panel, CALL NOW, HARVEST STOPS.
- [x] Auto at a lane's end: Close by itself, the ruler numbers the lanes,
  back to Field on the next lane.
- [x] Your own field without a course: north-up, the trail, EDGE.
- [x] Both tablets, day and night: everything shows, nothing scrolls.
- [x] Mod 0.24.1 (restart the game): with the pipe out over a trailer, the
  log names the pipe target's name once; a trailer at its Trailer Fill
  Limit reads amber "Full / trailer full" with "TRAILER FULL" on the
  timeline; the headland rounds show on the map as on the GPS screen.

## Decisions

- Experimental is a whole theme, not a variant of New Holland style
  (Vincent, 2026-11-29).
- The chrome carries New Holland style's information; only its look and
  proportions change (Vincent, 2026-11-29).
- Field, Auto and Close as on the GPS screen, with a more generous Close
  (Vincent, 2026-11-29).
- Lanes across with a course, north-up without one (Vincent, 2026-11-29).
- The message box went; its room is the trailer's (Vincent, 2026-11-29).
- Keys: words only, no icons, no lamps (Vincent, 2026-11-29).
- The other screens show a "not designed yet" note, not restyled widgets
  (Vincent, 2026-11-29).
- Combines only (Vincent, 2026-11-29).
- The iPad mini in landscape is the smallest screen; no compact layout
  (Vincent, 2026-11-29).
- 300 m for "in reach" and 15 m for "alongside" (Vincent, 2026-11-29).

## Out of scope / open questions

- **Designs for the other screens** in this theme: each comes with its
  own spec.
- **Forage, root crop and towed harvesters:** their own specs, once their
  keys are seen in game.
- **Following a harvester from the tractor beside it** (an AI worker's
  combine): it needs another vehicle's `harvest` and keys, so it gets its
  own spec.
- **Screens smaller than the iPad mini, and portrait.**

## Log

- 2026-11-29: drafted from the canvas (version 5) after three rounds with
  Vincent; it replaces spec 0001's revision 4 draft. The open questions
  were answered the same day: a "not designed yet" note on the other
  screens, combines only, the iPad mini as the smallest screen, 300 m and
  15 m kept, and following a harvester gets its own spec. Approved by
  Vincent the same day.
- 2026-11-29: built, mod 0.24.0. The tests first (`run.lua`, four
  `test.html` sections), then the mod, the forecast, the theme and the
  page; pytest and `web/test.html` all green; the browser pane at both
  sizes, day and night. Where the code says more than the drawing: the
  pipe line's fourth text, where a trailer farther than 15 m is, the
  unloading panel when the trailer fills first, Auto while unloading and
  without a course, the lights' stage and the cruise speed on their keys,
  the clock pill's 44 px key. The live check is open.
- 2026-11-30: live check, part 1 (Solek, contract field 131 in
  sunflowers, MF Beta 7360 AL4, JCB Fastrac with a Bunning Series 200;
  the tank was topped up with the development controls, as the field ran
  short). Passed: the chrome, every column key, the notes (1); a trailer
  at the edge and none in 300 m (4); Auto at a lane's end (5). Open:
  (2) time to full matched the game within 2 s while filling steadily,
  and the call bug and ticks moved, but the "full" diamond landed one
  headland turn early (the turn cuts no crop); Vincent to decide. (3) the
  home spot, %, room (3.1 tanks, then 32 % with 2.1 spare), FLOWING and
  the amber pipe line and key all matched, but no time to empty showed
  during a 37 s unload, and Auto going Close for the unload wasn't seen
  (the map was Close already). Findings in docs/NEXT.md. The pipe's
  target, `getDischargeState()` on a combine and the empty tank's crop
  moved to GAME-API.md. Still to do: 2 and 3 again, 6 and 7.
- 2026-12-01: live check, part 2 (Solek, own field 124 in triticale, New
  Holland CR11 with an FD250 FlexDraper). Passed: (6) without a course,
  the map north-up, FLD ≈ %, the trail matched the cut, and the line ahead
  stopped at the field's edge (the heading angled towards the long side)
  with EDGE on the timeline. (7) both tablets, day and night: everything
  shows, nothing scrolls. Vincent: "full" must also land right on
  headland rounds (they cut crop, the turns don't), so (2) waits for that
  fix with the unload ones. Findings in docs/NEXT.md. Still to do: 2 and
  3 again, after those fixes.
- 2026-12-01: the live check's findings fixed (web only, mod unchanged).
  The tests came first in `test.html`. The fixes: the unloading rate from
  the last 4 s (`recentRate`); unloading ends once the tank is empty;
  standing or ready shows "–", with no rate and no marks; "full" and the
  call bar count only cutting (the turn is a gap), and on a headland
  round the path goes once round it; the minute ticks are thinned; a
  timeline label that fits neither side joins the one before; the
  readout keeps clear of EMPTY; the status strip sits 10 px in from the
  sides; and the top row has room for "HARV SUNFLOWERS". pytest and
  `test.html` all green, and the live page checked at 1158 × 676 and
  1180 × 820. Still to do: 2 and 3 again.
- 2026-12-01: live check, part 3 (same rig, field 124 with a Steering
  Assist course, a Brantner TR 34090/2 behind a tractor; tank topped up
  with the development controls). Passed: (3) alongside, the % and room
  matched; an unload of 20 kL took about 35 s at about 35 kL/min, with
  TIME TO EMPTY counting down to the second, "Fits / 0.5 tank spare
  after" true (the trailer at 66 %); once empty, back to "–", and Fits
  and the room bar gone; pulling away gave the amber pipe line and Pipe
  key; a second unload with the Trailer Fill Limit on gave amber "Trailer
  full first / 0.5 tank stays", and the trailer stopped at 29,233 of
  30,000 L with 10.8 kL (0.54 tank) left in the combine, as forecast; Auto
  went Close for the unload by itself and back to Field after. (2) "full"
  landed where the tank filled on a lane, on the next lane after a turn,
  and on a headland round, with the path going round it. Fixed during the
  check: a time of 10:00 or more overflowed its box at 1158 wide. Small
  findings in docs/NEXT.md.
- 2026-12-01: the small findings fixed, mod 0.24.1. Tests came first in
  `run.lua` and `test.html`. The fixes:
  - the map draws the headland rounds as the GPS screen does (their
    edges, their done pieces, and the lanes cut flush by them);
  - a trailer at its limit reads amber "Full / trailer full", with no
    bracket and "TRAILER FULL" on the timeline;
  - a short bracket has its label under it;
  - lanes on one row share a ruler label (field 124's "1/2/7");
  - the mod logs which name found the pipe's target.

  pytest and `test.html` are all green, and the map was checked on the
  live field 124. Status back to built until the new live check (mod
  0.24.1) is run.
- 2026-12-01: live check of mod 0.24.1 (same rig, field 124).
  - The headland round on the map matched the GPS screen, including the
    notch; the ruler read "1/2/7".
  - With the pipe over the Brantner, the log named
    `nearestObjectInTriggers` (moved to GAME-API.md).
  - An unload of 13.0 kL into a trailer with 9.2 kL of room stopped at
    its MAX (97 %) with 3.8 kL left in the combine. The panel then read
    amber "Full / trailer full / no room for the crop" with no bracket.
  - Harvesting on with that trailer in reach, the timeline showed CALL
    5:51, FULL 8:04, the dashed amber "TRAILER FULL" and "TANK FULL ·
    HARVEST STOPS".

  Every live check passed.
- 2026-12-01: the status strip's 10 px side padding is undone (Vincent:
  no part of the dashboard sits in the iPad mini's round corners). What
  looked wrong was only LIVE. The Home Screen app hides the FULL SCREEN
  key, so the connection ended the strip flush against the screen's
  edge. It now sits 14 px in, only then. Checked in the browser pane at
  1158 × 676, with the key shown and hidden.
- 2026-12-06: Auto on a headland round (Vincent: the Harvester map
  didn't zoom on headlands, while the GPS screen does since 2026-11-26):
  a round's corners count as a lane's end, 40 m either side, then the
  3 s settle. Both themes' Harvester maps. Not checked in game.
