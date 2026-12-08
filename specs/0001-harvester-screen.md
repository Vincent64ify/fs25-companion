# 0001: Harvester screen

Status: live-checked (revision 5, Fold with a switch inside, 2026-12-08; revision 4, the page redrawn: A · Three cards, mod 0.25.1, 2026-12-08; revision 2, mod 0.8.4, 2026-10-25; revision 3, the field panel, 2026-11-08)
Mod: 0.8.4 (revision 4: 0.25.1, the fold's direction) · Started: 2026-10-25 · Design: [THEMES.md, Harvester screen](../docs/THEMES.md#harvester-page),
canvas [FS25 Companion: Harvester screen](https://claude.ai/artifact/7arT5R4WwC9qJTTi3i99aL);
revision 5: board [Harvester: combine fold and header fold, three ways](https://claude.ai/artifact/CGLi15pAmTkhVT92bU7aTm), B;
revision 4: board [Harvester (New Holland style): five directions](https://claude.ai/artifact/7rbtzcL8mQcSA9mzxRrRCm), direction A

## Goal

In a combine, the dashboard answers what a driver needs at a glance during
a harvest: how full the grain tank is, when it will be full, how good the
crop is (yield) and how fast it comes in, and whether the speed suits the
header. The combine's and the header's states are also their buttons, so
one tap on what you read changes it. It's the Vehicle tab's other page, not
a fourth tab. Combines first; forage, beet, potato and cotton harvesters
come later, once their keys are seen in game.

## Revision 5: Fold with a switch inside

Approved by Vincent on 2026-12-08, with icons in the switch; both open
questions answered the same day. Picked by Vincent from the board
[Harvester: combine fold and header fold, three ways](https://claude.ai/artifact/CGLi15pAmTkhVT92bU7aTm)
(private, on claude.ai): **B · One Fold, a switch inside**. When built,
this section is the Fold tile; revision 4 stays the rest of the page.

**Why.** Fold follows the game's fold key (revision 4). With a header that
folds on the front, the game gives that key to the header (`keys.fold`
the FD250's id, live 2026-12-08), so the page could fold the header but
never the combine itself: its ladder and tank extensions, which it must
unfold to thresh (Vincent, 2026-12-08). The CR11 is in the rig, foldable
and selectable all the while.

### The Fold tile

- **With two folds** (the combine folds itself and its header folds, on
  the front or towed on its own wheels): the Fold tile takes two tracks
  of the row (the others share the rest: about 118 px each and Fold 246
  at 1158 × 676). On its left, a two-way switch in a `line` well: two
  icons, not names (models run long: "FD250 FlexDraper® Gold Edition";
  Vincent, 2026-12-08): the combine's kind icon (`harvester`, as on the
  rig strip) and the Header tile's (`hitchDown`), each segment 52 × 52
  (at least 44 either way), the model's full name its `aria-label`, the
  picked one ringed like "where you are" (`sel-tint`, 2 px `select` ring,
  `sel-ink`). On its right, the caption FOLD and the picked one's state
  (Unfolded / Folded / Folding…, 18 px).
- **The switch** mirrors the game's selection (Vincent, 2026-12-08): it
  is on the combine or the header, whichever the game has selected, and
  moves when G selects the other. A tap on a side selects that tool in
  game (`implement.select`, verified: spec 0010); the side shows pressed
  at once, then as the game has it (back if the game refuses, or after
  1.5 s without it). A tap on the selected side sends nothing. With
  neither selected (the header's trailer, say), it's on the fold key's
  tool. The tile shows and acts on the switch's tool.
- **A tap on the tile** (outside the switch) folds or unfolds the picked
  one: `tool.fold` with its id, as today. Pending, Failed and the game's
  reason as today.
- **With one fold** (a header that doesn't fold, like the SuperFlex, or
  none): today's single Fold tile, unchanged, with no switch. Without
  any fold, no Fold tile.
- The words stay the game's: a header's working position is Unfolded,
  its transport position Folded (Vincent, 2026-12-08).

### Data contract

Nothing new from the mod or the companion: `cab.rig[]` already sends each
entry's `foldable`, `unfolded`, `foldMoving` and `foldDirection`, and
`cab.keys.fold`. Protocol v1 unchanged.

| Name | Where from | State |
|---|---|---|
| a combine's own fold with a folding header on the front (`IMPLEMENT_EXTRA2` once the combine is selected) | Foldable.lua, the selection | verified (GAME-API.md, A combine's header: two folds) |
| `tool.fold` with a tool's id: select it, press, put the selection back | spec 0003 revision 2 | verified, for the combine itself too (GAME-API.md) |
| `implement.select` for the combine or its header | spec 0010 | verified (GAME-API.md, C3; two folds) |

### Commands

None new. The switch's tap is `implement.select` with the tool's id.
The combine's fold is `tool.fold` with the combine's id: the
mod selects it, waits for its fold key, presses it and selects the tool
that was selected before. With the combine selected the game's
X folds it (open question 2); if the key never came, the mod would answer
"not available now" and the tile say Failed.

### Plan

1. `controls.js` (as built): `harvestFolds` (both folds, or none),
   `harvestFoldTool` (the game's selection, the side just tapped while
   the game selects it, else the fold key's tool) and `pickHarvestFold`
   (sends `implement.select`); a
   `harvestFold` control for the pages' Fold; `TILES.fold` with `pick`,
   no note with two folds. `controlTiles` puts the switch beside the
   tile's button in a `.control-pick` box (a button can't hold buttons),
   drawn over its left part; the box spans two tracks with
   `data-wide="true"`.
2. `themes/newholland/theme.css`: the switch, the wide tile, Day and
   Night.
3. Experimental: its FOLD key the same, two wide, the switch drawn in
   its machine-key look (`themes/experimental/theme.css`). Its two icons
   are the one exception to the theme's words only: model names don't
   fit in the switch.

### Acceptance, revision 5

Automated (`web/test.html`):
- [x] A CR11 with a folding FD250 on the front: the Fold tile is wide,
  with the switch (the harvester and header icons, the models as their
  labels); on the game's selection;
  its state that one's.
- [x] A tap on CR11 sends `implement.select` with its id, pressed at
  once; once the game has the combine selected the state is its own and
  Fold sends `tool.fold` with the combine's id. The same for FD250. A tap
  on the selected side sends nothing; a select the game refuses puts the
  switch back.
- [x] G in game moves the switch; with neither selected, the fold key's
  tool.
- [x] A SuperFlex (doesn't fold) on the front: today's Fold tile, no
  switch; no Fold tile without a fold.
- [x] In the browser pane: 1158 × 676 and 1180 × 820, Day and Night,
  nothing overflows, the segments 52 tall. Seen on the live game (the
  CR11 with the FD250 on, New Holland style); Experimental's key only in
  `web/test.html`, not looked at in the pane.

Live check (Solek, the CR11 with the FD250 on the front):
- [x] Switch on CR11: the game selects the CR11; Fold folds and unfolds
  the combine, the FD250 staying as it was, the CR11 still selected.
  G in game to the FD250: the switch follows.
- [x] Switch on FD250: Fold takes the header to transport and back.
- [x] Experimental: the same with its FOLD key's switch.
- [x] Unhook the FD250: the switch goes, Fold is the combine's alone.

### Open questions

1. ~~**Experimental's FOLD key:** the same switch in its key (the key two
   wide, its machine-key look), or its FOLD stays the fold key's tool?~~
   The same switch (Vincent, 2026-12-08): its FOLD key two wide, the two
   icons in its machine-key look.
2. ~~**If the game keeps the fold key on the header** even with the
   combine selected: the combine's side of the switch fades, or a mod
   change?~~ It doesn't: with the FD250 on the front, the CR11 selected
   with G, X folds the combine (Vincent, 2026-12-08). `tool.fold` with the
   combine's id does the same, by keys; the live check confirms it.

## Revision 4: the page redrawn, A · Three cards

Approved by Vincent on 2026-12-06. Picked from the board
[Harvester (New Holland style): five directions](https://claude.ai/artifact/7rbtzcL8mQcSA9mzxRrRCm)
(private, on claude.ai): direction A, polished to the Loader page's
finish (spec 0002 revision 3). Research:
[harvester-inspiration.md](../docs/research/harvester-inspiration.md),
"Round 2: New Holland style". When built, this section is the page; the
Behaviour below keeps the rules that stay (the job, Call a trailer, yield,
units, picking the page); where it disagrees, this section is the page.

**Why.** The Experimental theme's page (spec 0023) answers what a driver
asks while harvesting: when am I full, is a trailer there with room, is
the pipe over it, how much of the field and the contract is left. New
Holland style's page answers only the first. And with the header towed
behind the combine, on its trailer or on its own wheels, the page said
"No header": nothing on it unfolded the combine or unhooked what it tows
(Vincent, 2026-12-06). The look stays New Holland's (cards, tiles,
gradients, Day and Night, the 232 column); only the layout is new.

### Layout

The iPad mini first (1158 × 676): the page area is 890 × 532 beside the
column. Top to bottom, 10 px between parts, nothing scrolls:

1. **Band**, 60 tall.
2. **Body**, the rest: the tank card (150 wide), the map card (the rest of
   the width) and the trailer card (250 wide), side by side.
3. **Timeline card**, 80 tall.
4. **Tiles**, one row, 80 tall.

At 1180 × 820 the body takes the extra height. Narrow screens (the
existing one-column layout): band, tank and trailer side by side, map,
timeline, tiles; the page scrolls there.

The finish is the Loader page's, as built (`theme.css`): cards at radius
20 with a 1 px border and the card gradient, no lift; uppercase 12 px
captions; the gradients stay (cards, buttons, the readout, the green
mass). Night has no yellow (spec 0013): lit tiles use the night's `--on`.

### What each part shows

- **Band** (the readout card's blue, as `.harv-band`): on the left the
  job at 22 px ("Harvesting · Wheat", the job rule below, with
  "Unloading · Wheat" while the pipe discharges) over the rig line in pale
  blue ("CR11 with FD250 FlexDraper"; "CR11 · FD250 on its trailer";
  "CR11 · FD250 behind, transport"; the model alone with no header). On
  the right, three readouts at 28 px, each with its label above:
  - **Steering:** "Lane 13/28", "Round 1/2", "No course", or "AI worker"
    (spec 0023's top row);
  - **Field:** label "Field 131 · 22 min", value "46 %" (spec 0021's
    progress and time left); without a course "≈ 31 %" (the trail's
    share); off any field "No field" and "–";
  - **Contract**, its value in pale blue (a target): label
    "Contract · 3 h 10", value "18.4 / 66 kL"; without a contract on this
    field, the **yield** ("8.4 t/ha", label "Yield · 21 t/h").

  The speed and its limit move to the tab bar's readout ("7.2 ≤ 10",
  orange over the limit), as on Experimental (`harvestSpeed`).
- **Tank card:** "Grain tank", the % at 30 px, then the tank as a standing
  meter (radius 14) filling from the bottom in the green mass, orange from
  Call a trailer on, with the call level as a 3 px blue line labelled
  "Call". Under it, at 15 px: "Full ≈ 4:00" (spec 0023's time to full,
  m:ss; orange from Call a trailer), "Empty in 0:25" while unloading,
  "–" while measuring or not filling. Then "6,960 / 14,500 L" and the rate
  ("1,900 L/min"; "≈ 25 kL/min out" while unloading). From Call a trailer
  on, a "Call a trailer" pill.
- **Map card:** spec 0023's map (the field turned lanes across, the crop,
  stubble, rounds, the combine, the trailer's home spot, the path ahead,
  Full and the call level, pins at the edge), in the GPS screen's colours
  (`--gps-*`): limits in the theme's blue (the call bar), predictions in
  ink (the dashed path, the Full diamond), room in green, a hand needed in
  orange. Its head: "Field 131" and the Field / Auto / Close switch (the
  theme's segmented control, the choice ringed); its foot: the view
  ("Auto · Field"), "Lanes across" (or "North up") and the scale bar. The
  choice is shared with Experimental (`fs25companion.harvestView`). The
  close view's lane ruler as spec 0023's, in the theme's type.
- **Trailer card** (the Loader page's Target card, standing up):
  - **Head:** a 40 px badge with the trailer icon, the name at 17 px
    (cut with "…"), where it is under it ("Alongside · 9 m"; "Under
    pipe · 4 m" in green; "At the edge · 180 m"; "120 m away", spec
    0023's rules). The trailer under the pipe, else the nearest.
  - **The fill line** (72 wide, the card's height, radius 14, no borders,
    every part full width), bottom to top:
    - what's in it, one green mass with its % inside, and a 22 px foot
      tick at each tankful;
    - the next tank, tinted green, "1 tank" ("This tank" while
      unloading; orange when it won't all fit under the stop); its words
      only when the cell is 36 px or taller;
    - what's left after it, a cell with its size in tanks ("0.2") and a
      22 px foot tick, when it's more than 1.5 % of the trailer (its
      words from 18 px);
    - the stop, hatched above a 3 px line, at the Trailer Fill Limit
      (spec 0023's stop); without one, the cells run to the top.
  - **The count** beside the line: the room at 64 px in green ("1.2"),
    "tanks of room" at 20 px, "≈ 9 min of crop" (spec 0023's room). While
    unloading a "Fits" pill (as the Loader's Full) with "this tank" and
    "0.2 tank spare after"; when it won't fit, an orange "Full" pill with
    "trailer full first" and "0.2 tank stays in the combine". A trailer at
    its stop: orange "Full", "no room for the crop". Under the count: "In
    it 11,400 L" and "Stops at 29,233 L".
  - **Pipe line:** spec 0023's ("Pipe in · not over it" grey, "Pipe over
    it · flowing" green, "Pipe out · no trailer under it" orange), with the
    pipe icon.
  - **Also:** the other trailers in reach, up to two, one row each (name,
    distance and fill), as the card's height allows.
  - **None in reach** while harvesting: the card's border orange, "No
    trailer" (orange) / "None within 300 m", a hatched empty line, "0" in
    orange, "in reach", "Full in 1:13, then the harvest stops".
  - **Standing** (thresher off) with none in reach: "Trailer / Not
    harvesting", and "No trailer needed · The nearest one shows again once
    you harvest". A trailer in reach shows as usual.
- **Timeline card:** spec 0023's 12 minutes on the √ scale (Now, 1, 2, 3,
  5, 8, 12 min), its labels centred on the card:
  - Call, a blue bar ("Call 1:00"); orange "Call now" once passed with no
    trailer;
  - Lane end (Edge without a course), an ink bar;
  - Full, an ink diamond in a shaded band (the last minute's rates);
  - Empty, a green diamond, while unloading;
  - the trailer's room as a green stretch of the axis from Now, ending in
    a green bar with "Trailer full 9:24" over the axis, its words taking
    their turn with the marks' (after it, turned back before it, else
    joined after the label before: "Full 5:32 · Trailer full 9:10"; past
    12 min, an arrow at the end); while unloading, to Empty, with "After this tank · room for
    0.2 more" under the ticks ("Trailer full first" when it won't fit);
  - none in reach: a dashed orange box from Now to Full, "No trailer ≤
    300 m", then orange hatching "Tank full · harvest stops";
  - Standing: "Nothing due while you aren't harvesting".

  Labels that would overlap follow spec 0023's rule (left side, then
  joined after " · " in their own colour).
- **Tiles** (the Loader's state tiles, short: 80 tall, `.control-tile`):
  caption and icon on top, the state at 20 px at the foot, a 12 px note
  between them when the tile acts on something it names. Only what the
  rig has, in this order:
  - **Thresher**, **Pipe**, **Straw**: as today.
  - **Header:** Down / Up for a header on the front, as today. Towed, it
    reads "On trailer" or "Transport" with a dashed border, not lit and
    not a button.
  - **Fold:** follows the fold key, as the column's Fold: the combine's
    own fold (ladder, tank extensions) or the header's, with "on CR11"
    (what it acts on) as its note. It shows whenever the fold key has a
    tool that folds, with or without a header on the front. This is what
    unfolds the combine with its header on the trailer.
  - **Detach** (new): unhooks the header on the front, or what's towed
    (the header trailer with the header on it, or the header on its own
    wheels). Its note "Unhook from CR11", its value what goes ("FD250",
    "Trailer"). Faded with the game's reason while it refuses
    (`canNow.detach`, spec 0012); pending until the rig changes, as the
    cards' Detach.
  - A tile in the wrong state for the moment gets an orange frame (spec
    0023's rule, `keyWrong`: the pipe out with no trailer under it while
    harvesting, the header up while threshing on the move).

**Gone from the page** (open question 1): the Combine card (its stats
This run, Total, Throughput, and the combine's wear: the readout has
Wear), the Header card (width, lift bar, limit, wear) and the field panel
(the map card replaces it). Yield stays in the band without a contract.

### The header, wherever it is

The rig's header is the first that matches:

- **On the front:** as today, the first tool at depth 1 not on the rear
  that lowers.
- **Towed on its trailer:** a tool at depth 1 not on the front whose
  joint is `cutterTrailer` or whose category says header trailer
  (`CUTTERTRAILER`, `HEADERTRAILER`), while the controlled vehicle's
  `carried` has something: the header trailer, named after what it
  carries ("CR11 · FD250 on its trailer"). Empty, it's a towed tool like
  any other (Detach still unhooks it).
- **Towed on its own wheels:** a header at depth 1 behind (its category
  says Cutters / Headers, not a trailer): "CR11 · FD250 behind,
  transport".

A combine is never the Loader page, whatever it tows or carries (built
2026-12-06, spec 0002's Log). The band's rig line says where the header
is. The speed limit is the header's only while it's on the front ("no
limit" otherwise); the map's working width is the front header's.

### Experimental (spec 0023's page)

The same header rules on its machine keys: HEADER reads "ON TRLR" or
"TRANSPORT" when towed, FOLD shows whenever the fold key has a tool that
folds, and a sixth key, DETACH, does what the Detach tile does (open
question 3); the six keys share the row, about 115 wide each at
1158 × 676. Its layout doesn't change otherwise.

### Data contract

Nothing new from the mod or the companion: everything is in the stream
today. Protocol v1 unchanged, no mod change planned.

- **Mod → companion,** read as sent now: `cab.rig[]` (depth, side,
  `joint`, `can` with `detach` and `fold`, `canNow`, `whyNot`; the
  vehicle's own `foldable`, `unfolded`, `foldMoving`), `cab.keys.fold`,
  the controlled vehicle's `carried` and `harvest` (spec 0023).
- **Web** (as built):
  - `data/selectors.js`: `harvestRig(cab, v)` → `head`, `header`,
    `towed`, `where` ("front" | "trailer" | "transport") and
    `headerName`; `harvesterScreen.js` re-exports it and adds `rigLine`.
    The old band, Combine and Header cards are gone from it.
  - `controls.js`: `CONTROLS.harvestDetach` (`implement.detach` with the
    header's or the towed tool's id, settling on the rig, 1.5 s); a tile
    can be inert (`inert`: a value, not a button), carry a `note` and a
    `title` (the game's reason); `TILES.fold` notes what it acts on,
    `TILES.header` reads the towed states inert, `TILES.detach` is new.
  - `harvestDeck.js`: one per-frame model both themes draw from
    (`harvestNow`), the map (`deckMap`), the timeline (`timelineAxis`,
    `drawTimelineMarks`), the trailer's line (`trailerLine`) and the
    shared parts (`pageParts`); Experimental's keys gain the towed header
    and DETACH.
  - `harvestCards.js` (new): New Holland style's page; `harvestSpeed`
    (the readout's speed with the front header's limit).
  - `themes/newholland/theme.js` and `theme.css`: the page's grid, the
    band, the three cards, the timeline card and the short tiles (`--lim`,
    `--ok-solid`, `--warn-solid` added, day and night). The old Combine
    and Header cards' styles went, and the field panel's `compact`
    variant (nothing else used it).

| Name | Where from | State |
|---|---|---|
| attacher joint type name `cutterTrailer` | AttacherJoints.jointTypeNameToInt | verified as a name (GAME-API.md, Vehicle screen); the Nardi N40BX header trailer does **not** couple by it (joint `trailer`): found by its category `CUTTERTRAILERS` (GAME-API.md, A combine's header, 2026-12-08) |
| `spec_dynamicMountAttacher.dynamicMountedObjects` holds the header on its trailer | DynamicMountAttacher.lua | verified (GAME-API.md, A combine's header) |
| how a header on its own wheels couples behind (joint, category) | AttacherJoints, the header's XML | verified: joint `trailer`, side rear, category `CUTTERS` (GAME-API.md, A combine's header) |
| which way a fold runs to unfolded, `spec_foldable.turnOnFoldDirection` (mod 0.25.1) | Foldable.lua (FS22) | verified on the FD250 (GAME-API.md, A combine's header) |
| the combine's own fold (`spec_foldable`, `IMPLEMENT_EXTRA2`) | Foldable.lua | verified (GAME-API.md, A combine folds itself) |
| `isDetachAllowed` on the towed tool | Attachable.lua | verified for tools (GAME-API.md, spec 0012) and for a header trailer and a header on its wheels (A combine's header) |
| the harvest topic, pipe target, trailers in reach | spec 0023 | verified (GAME-API.md) |

### Commands

None new. Fold → `tool.fold` with the fold key's tool (the combine's id
for its own fold), as the column's Fold. Detach → `implement.detach`
with the header's or the towed tool's id, as the Vehicle page's cards
(settles when the rig changes, 1.5 s). The other tiles as below.

### Plan

1. `web/test.html` first (the boxes below).
2. `harvesterScreen.js`: `harvestRig`'s towed header; the band; the tank
   card. `controls.js`: the tiles.
3. Split `harvestDeck.js`'s map, trailer card reads and timeline into
   pieces each theme draws. Risk: the deck is one widget today; the
   golden replay must not move.
4. New Holland's page: `theme.js` slots, `theme.css` (the board's A as
   the reference, its classes renamed to the theme's `harv-` ones).
5. Experimental's HEADER, FOLD and DETACH keys.
6. THEMES.md's Harvester page section rewritten.

### Acceptance, revision 4

Automated (written before the code):
- [x] `web/test.html`: `harvestRig` finds the header on the front, on its
  trailer (rear, `cutterTrailer`, carried), on its own wheels (rear,
  header kind), and none.
- [x] `web/test.html`: with the header on its trailer, the Fold tile shows
  and sends the combine's id; Header reads "On trailer", not a button;
  Detach sends the trailer's id and says "Trailer"; with the header on
  the front, Detach sends the header's id.
- [x] `web/test.html`: the band's steering, field (with course, trail
  share, no field) and contract or yield; the readout's limit only with
  a front header.
- [x] `web/test.html`: the trailer card's line: the mass, a tick per
  tankful, the next tank (over → orange), the rest in tanks, the stop;
  Fits / Full while unloading; none in reach; standing.
- [x] `web/test.html`: Experimental's HEADER, FOLD, DETACH keys with a
  towed header.
- [x] `tests/test_golden.py` unchanged (no viewer message changes).
- [x] Replay in the browser pane (`replay-solek`, a combine faked as for
  revision 3): at 1158 × 676 and 1180 × 820, Day and Night, harvesting,
  unloading, no trailer, header on its trailer: nothing scrolls, nothing
  overflows, against the board's A. The replay has no combine: the
  scenes were fed into the page from a temporary file, removed after.

Live check (Solek; a combine with a header, a header trailer and a
header with its own transport wheels, bought for the check, and a trailer
to unload into):
- [x] Harvesting, then unloading into a trailer: a quick look that the
  page reads as Experimental does with the same data (its parts were
  live-checked with spec 0023). Unloaded standing beside the trailer.
- [x] The header on its trailer: the Harvester page, "on its trailer" in
  the rig line, Header "On trailer".
- [x] Fold unfolds and folds the combine with the header on its trailer,
  on both themes (Experimental's FOLD key). On 0.25.0 both moved it both
  ways, but each unfold answered Failed ("Nothing moved"); on 0.25.1
  checked with the FD250 on the CR11's front, a fold seen running the
  same other way: every press ok.
- [x] Detach unhooks the header trailer, on both themes (Experimental's
  DETACH key); Attach hooks it again.
- [x] A header on its own wheels: "transport", Detach unhooks it.

### Decisions

- From the board, not the data: sit 4 there showed "To field 131 ·
  1.2 km". No distance to a field is sent; off a field the band says
  "No field", as Experimental.
- Predictions in ink, not orange or magenta: orange is New Holland's
  "a hand needed" (board, Vincent's pick).
- The trailer's room is a stretch of the timeline's axis with a mark, not
  a bar of its own (Vincent's comment on the board).
- The trailer card's line counts tankfuls as the Loader's counts loads
  (Vincent's comment on the board).

### Open questions

1. ~~**What the page drops:** This run, Total, Throughput, the header's
   width, lift and wear, the combine's wear. Keep any?~~ None: they go
   (Vincent, 2026-12-06).
2. ~~**The band without a contract:** yield and throughput, or the tank's
   %?~~ Yield and throughput, as drafted (Vincent, 2026-12-06).
3. ~~**Detach on Experimental:** a sixth key on its Harvester page, or
   none there?~~ A sixth key, DETACH: its Vehicle page is still a "not
   designed" note, so without it that theme couldn't unhook a towed
   header (Vincent, 2026-12-06). The six keys share the row.
4. ~~**Header trailers at Solek:** which ones for the live check?~~ Bought
   for the check as needed: a header trailer and a header with its own
   transport wheels (Vincent, 2026-12-06).

## Revision 3: the field panel

Approved by Vincent and built on 2026-11-08 (no mod change). Design: the
canvas [FS25 Companion: Harvester with field panel](https://claude.ai/artifact/AK7xCVArrBaBXyhMWf2gT9)
(private, on claude.ai), columns as today (1.62fr | 1fr). As built at
1180×820: the Header card 254 px, the field panel 310, its map 190. This
section is the revision whole; Behaviour, Data contract and Acceptance
below say the same.

**Why.** Since spec 0013 the Vehicle page shows the field you're working
and how much of it this run has done. The Harvester page doesn't, though
a harvest is where "how much is left" matters most (Vincent, 2026-11-08).

**What the player sees.**
- **Layout (1180×820):** the band across the top, as now. Under it the
  Combine card on the left (1.62fr), as now, the full height. The right
  column (1fr) is split: the Header card on top, at the height of its
  content (about half), and the field panel under it, taking the rest.
  The control column is unchanged.
- **The field panel** is spec 0013's, the same widget with the same rules
  (`fieldPanel`, revisions 2 and 3): only fields your farm owns; the
  field's outline, view fixed to the field; the combine's dot and heading
  arrow; the trail and "This run ≈ 54 % of the field"; the field's number
  and area, its crop and stage ("Ready to harvest") over the stages bar.
  No Needs row here: the field you harvest needs harvesting, and the row
  costs the map about 35 px (the widget's `compact` variant; the Vehicle
  page keeps the row). Off the field it keeps the last field while the
  combine is in the panel's view; past that "Not on your field".
- **The trail** is the header's: it records while the header is working
  (`isWorking`: lowered, and turned on if it turns on) and the combine
  moves faster than 0.5 km/h on a field of yours, as wide as the header's
  working width (the Working width the card shows). Raised at the
  headland: no trail. Same colour as other work (the "work" green): no
  new colour.
- **No header attached:** the card is the compact "No header" card; the
  panel still shows the field and the dot, with no trail.
- **A compact Header card**, so it fits half the column without
  scrolling:
  - Head: the header's model and "Header", as now.
  - Lift: one line, "Lift" and Raised / Lowered (a % between) on the left,
    its bar beside it, no Raised / Lowered labels under the bar.
  - Tiles: Header and Fold, the same state tiles, 80 tall instead of
    104 (the Combine card's stay 104).
  - Stats: the three rows become three small stat tiles in one line, as
    the Vehicle page's tool cards have them (spec 0013): Width
    ("7.6 m"), Limit ("10 km/h", "none"), Wear ("12 %").
- **Narrow screens** (the existing one-column layout): band, Combine,
  Header, field panel, in that order.

**What doesn't change:** the band, the Combine card, the tiles' actions,
Call a trailer, the column, the screen picking, units, day and night.

**Data contract.** Nothing new from the mod or the backend; no mod
version bump. Web only:
- `web/src/themes/newholland/theme.js`: `{ widget: "fieldPanel",
  variant: "compact" }` as a fourth slot in the `harvester` group.
- `web/src/themes/newholland/theme.css`: the group's rows
  `88px auto minmax(0, 1fr)`, the Combine card across rows 2 and 3; the
  compact Header card (`.harv-lift` on one line,
  `.control-tiles[data-short]` 80 tall, `.harv-small-stat`); narrow
  screens: one column, the panel 240 tall.
- `web/src/widgets/harvesterScreen.js`: `headerCard`'s lift line, short
  tiles and stat tiles.
- `web/src/widgets/fieldPanel.js`: the `compact` variant leaves the Needs
  row out (`data-variant="compact"` on the panel).
- Nothing in `coverage.js`: a lowered header with a working width already
  records, as any tool does. The header can't turn on (live check), so
  `isWorking` reads its `lowered` alone: driving with the header down and
  the thresher off also leaves a trail.

| Name | Where from | State |
|---|---|---|
| a header's `workWidth` (the cutter's work areas) | `mod/src/collectors/vehicles/Tools.lua` | verified (GAME-API.md, spec 0001 revision 3) |
| a header's rig entry: `can` is `[lower, detach]`, so `isWorking` reads `lowered` | `cab.rig` | verified (GAME-API.md, spec 0001 revision 3) |
| the combine's `x`, `z`, `heading` | vehicles topic | verified (spec 0013) |

**Acceptance (automated, written before the code):**
- [x] `web/test.html` "harvester screen: field panel: under the Header
  card, without the Needs row" (the theme's slots and the compact
  variant; the Vehicle page keeps Needs) and "harvester screen: field
  panel: the header's trail at its working width while lowered; raised or
  no header, none" (a 7.6 m band, about 6 % of a 100 m field in one pass).
- [x] `web/test.html` "harvester screen: tiles" and "the band, the Combine
  card and the Header card" pass with the compact card: Width, Limit and
  Wear as stat tiles, no rows or bar labels, the tiles short.
- [x] Replay in the browser pane at 1180×820, day and night, against the
  canvas (a combine faked over field 63, the farm's own in the Solek
  replay): Header card 254 px and fits, the panel 310, its map 190, tiles
  143 × 80, nothing overflows; the trail and "≈ %" grow while lowered and
  stop when raised (the job then reads Ready).

**Live check** (no mod change; restart the client; a combine with a
header, on a field of yours):
- [x] Harvest a pass: the trail follows the header, about its width, and
  "This run ≈ %" rises.
- [x] Raise the header at the headland: no trail while raised; it goes on
  when lowered again.
- [x] The panel's crop and stage match the field ("Ready to harvest"
  before, the stubble's state after, as the Map's field panel shows it).
- [x] On the iPad, the Harvester page still shows at once (opening it,
  getting in the combine).

**Open questions.**
- ~~Is half the column enough for the map, or columns 1.4fr | 1fr?~~
  Half the column, as on the approved canvas (2026-11-08).
- ~~If the header's entry doesn't say turned on while harvesting?~~ It
  can't turn on at all (`[lower, detach]`); the trail follows the header
  lowered, and that was right in game (2026-11-08). With the thresher off
  and the header down it would draw too: not changed unless it bothers.

## Behaviour

- **Picking the screen:** with the setting Screen for what I drive (Settings
  › Screen, on by default), the Vehicle tab shows Harvester when you drive a
  combine (`vehicleKind` "harvester", the shop's Harvesters category) and
  Tractor otherwise. A tap on the Vehicle tab while it's shown opens a menu,
  Tractor / Harvester. A pick by hand stays until what you drive changes.
  With the setting off, the tab stays on Tractor unless you pick.
- **Layout (1180×820):** the content area holds the band and, under it,
  the Combine card (wider) and, beside it, the Header card over the field
  panel (revision 3). The control column on the right starts at the top,
  as on every screen. No rig band, no Details
  column, no Show on map (the bottom nav opens the Map), no PTO chip.
- **Band:** the job and "CH7.70 with SuperFlex 25FT" on the left (the model
  alone without a header); four numbers on the right, always shown:
  - grain tank, %;
  - until full, "≈ 4 min"; "–, measuring…" while the level rises but
    there isn't 20 s of it yet for a rate; "–, not filling" when the level
    isn't rising (no rise over the last 5 s);
  - yield (see Yield);
  - speed, with "limit 10 km/h" from the header's working speed limit
    ("no limit" without one).
- **The job:** "Harvesting · Wheat" only while the thresher is on, the
  header is lowered and the combine moves (over 0.5 km/h). "Ready" with the
  thresher on otherwise, "Standing" with it off.
- **Combine card:**
  - Head: the model ("CH7.70"), "Combine", and a chip with the job
    (Harvesting lit, Ready, Standing).
  - Grain tank: crop, %, the meter, "6,700 / 9,300 L · 5.2 t", and
    "Filling at about 650 L/min" from the last minute while it rises.
  - Tiles, each the state and its button (one tap toggles): Thresher
    (On / Off, lit when on), Pipe (In / Out, lit when out, Moving while it
    moves; only with a pipe), Straw (Swath / Chop, the current one; only
    when the combine has both). A tile the game can't act on now reads
    "–", dimmed, as the column's buttons do.
  - Stats: Yield (with "92% of potential" under it with Precision Farming,
    "estimate, no Precision Farming" without), Throughput (t/h, last
    minute), This run (since you got in), Total (this combine), in ha or ac.
  - Combine wear, with its bar.
- **Header card:**
  - Head: the header's model and "Header".
  - Lift: one line, "Lift", Raised / Lowered (a % while it's between) and
    its bar (revision 3).
  - Tiles, 80 tall (revision 3): Header (Down / Up, lit while lowered; one
    tap lowers or raises) and Fold (Folded / Unfolded, Folding… while it
    moves). Fold only when the header folds.
  - Small stat tiles (revision 3): Width, Limit ("none" without one),
    Wear.
  - Without a header attached, the card says "No header" and the band's
    limit reads "no limit".
- **Field panel** (revision 3): spec 0013's, compact (no Needs row), under
  the Header card; the trail is the header's.
- **Call a trailer:** at 80% of where the tank stops (its capacity, or the
  weight limit when that comes first) or 3 minutes before full, the meter
  turns orange, a "Call a trailer" chip shows under it, and the band's
  "until full" turns orange and pulses gently until the level drops. The
  game's own beacon behaviour is left alone.
- **No Unload:** with the pipe out over a trailer the combine unloads by
  itself, so the screen has no Unload button.
- **Yield:** with Precision Farming, its value (t/ha) and % of potential.
  Without it, our own estimate, marked "≈": the grain that went into the
  tank this run (litres × the crop's mass per litre) divided by the area
  done this run, counted only while the tank rises and the pipe is in (so
  unloading on the move doesn't pull it down). "–" until 0.05 ha is done.
  It starts again in another vehicle, or when the game's run (`hectares.run`)
  goes back down.
- **Throughput:** the tank's rate over the last minute × mass per litre, in
  t/h. "0" while not filling, "–" with "measuring…" while the level rises
  without a rate yet, "–" without the mass (a mod before 0.8.4).
- **Units:** follow the game's settings, as the rest of the app (`env.units`):
  miles → mph; acres → ac, and yield per acre (t/ac). Litres and tonnes
  stay as the game shows them.
- **Column:** Lights (Lights, High beam, Beacon, Hazard, Turn L, Turn R) and
  Drive (Cruise −, Cruise with its set speed, Cruise +; then Engine and AI
  worker). Cruise is never shown without − and +. No Harvester group: its
  actions are the cards' tiles. Lower all and Hitch stay on the Implement
  tab.
- **Day and Night:** both palettes, as the built screens. Night lights the
  tiles in yellow, as elsewhere.
- **Implement tab:** with the header selected, the combine's own keys
  (Pipe, Straw swath) still act on the combine. A button that acts on
  another vehicle than the selected tool names it by the model alone
  ("CH7.70"), the same for every button.

## Data contract

All additions; Protocol v1 is unchanged.

- **Mod → backend:**
  - New in 0.8.4: each `fills[]` entry gains `massPerLiter` (t per litre,
    as the game has it), absent when the fill type has none. Already read
    for the weight limit (`fillTypeInfo` in `mod/src/collectors/Vehicles.lua`),
    now sent.
  - As in 0.8.3: `cab.rig[]` entry `straw: {swath: bool}` only when the
    combine can both swath and chop; `cab.keys.straw` (TOGGLE_CHOPPER);
    the controlled vehicle's `hectares: {run, total}` (ha, 2 decimals,
    `run` never below 0) and, with Precision Farming, `yield: {tPerHa,
    pct, potential}`.
- **Backend:** nothing new (`implement.straw` is allowed since 0.8.3; topic
  models take extras).
- **Web:**
  - `web/src/widgets/harvesterScreen.js`: `harvestBand`, `combineCard`,
    `headerCard`; the job rule (`harvestJob`), the tank and Call a trailer
    (`grainTankState`), the yield estimate (`createYieldEstimate`) and
    throughput (`combineStats`).
  - `web/src/data/rates.js`: the last minute's rate, as now.
  - `web/src/themes/newholland/theme.js`: the Harvester screen without the
    rig band, Details and the Harvester group; Drive as the Tractor
    screen's.
  - `web/src/widgets/controls.js`: `TILES` and `controlTiles`, the tile
    variants of thresher, pipe, straw, lower (Header) and fold, reading the
    same state as today's buttons.
  - `web/src/data/units.js`: `areaUnit`, `areaValue`, `perAreaValue` (t/ac).

| Name | Where from | State |
|---|---|---|
| `fillType.massPerLiter` | FillTypeManager | verified (GAME-API.md, Harvester screen) |
| `spec_combine.swath.isAvailable`, `.chopper.isAvailable`, `isSwathActive` | Combine.lua | verified (GAME-API.md, Harvester screen) |
| `spec_combine.workedHectars`, `workedHectarsInitial` | Combine.lua | verified (GAME-API.md, Harvester screen) |
| `spec_<mod>.extendedCombine` `lastYieldWeight`, `lastYieldPercentage`, `lastYieldPotential` | Precision Farming, ExtendedCombine | verified (GAME-API.md, Harvester screen) |
| `TOGGLE_CHOPPER` input | Combine.lua | verified (GAME-API.md, Harvester screen) |
| `setIsSwathActive` (fallback) | Combine.lua | unverified (not needed: the key was live) |

## Commands

No new ones. The tiles send the actions today's buttons send:

- Thresher → the Implement screen's work toggle, on the combine.
- Pipe → the pipe toggle, on the combine.
- Straw → `implement.straw` → client `TOGGLE_STRAW` → mod presses
  `TOGGLE_CHOPPER`, else `setIsSwathActive` ("no straw choice" when the
  combine has none).
- Header → lower / raise, on the header.
- Fold → fold, on the header.
- Cruise −, Cruise, Cruise +, Engine, AI worker → as on the Tractor screen.

Each tile follows the game the same frame its state changes.

## Plan

- **Mod (0.8.4):** `mod/src/collectors/Vehicles.lua` sends `massPerLiter`
  on fills; the version in `mod/modDesc.xml` and `Companion.VERSION`.
- **Web:** `harvesterScreen.js` rebuilt around the band and two cards;
  `controls.js` tile variant; `theme.js` screen definition; `style.css` for
  the band, cards and tiles (reusing the Implement card's classes where
  they fit).
- **Removed:** the Harvester screen's rig band, work card, Details column,
  Harvester control group and Show on map.

Risks:
- The estimate needs `hectares.run` to move; at 2 decimals it moves every
  ~100 m² so a minute's window is fine, but the first seconds of a run read
  "–".
- Precision Farming's spec key is found by its suffix (`extendedcombine`);
  a different mod name gives the estimate instead, not an error.
- Throughput and until full lean on the last minute: after a stop they read
  low for up to a minute.

## Acceptance

Automated (written before the code):
- [x] `mod/tests/run.lua`: fills carry `massPerLiter` when the fill type
  has one, and not otherwise.
- [x] `mod/tests/run.lua` "harvester screen: straw, its key, worked area
  and Precision Farming's yield" (0.8.3, unchanged).
- [x] `client/tests/test_commands.py`: `implement.straw` maps to
  `TOGGLE_STRAW` (0.8.3, unchanged).
- [x] `web/test.html` "harvester screen: band": tank %, until full, "not
  filling", yield, speed against the limit; "no limit" without a header.
- [x] `web/test.html` "harvester screen: the job": Harvesting · crop only
  with thresher on, header lowered and moving; Ready; Standing.
- [x] `web/test.html` "harvester screen: tiles": Thresher, Pipe, Straw,
  Header and Fold show the state, light as specified and send their action;
  no Straw tile without both choices; no Fold tile on a header that doesn't
  fold; no Unload anywhere.
- [x] `web/test.html` "harvester screen: yield estimate": litres × mass ÷
  area while rising with the pipe in; skips unloading; "–" under 0.05 ha;
  Precision Farming's value wins when present.
- [x] `web/test.html` "harvester screen: throughput and units": t/h from
  the last minute; acres → ac and t/ac; miles → mph.
- [x] `web/test.html` "harvester screen: Call a trailer": at 80% of the stop
  or 3 min left, the orange meter, the chip and the band's pulse.
- [x] `web/test.html`: the column has no Harvester group, Drive shows
  Cruise − / Cruise / Cruise +, no Show on map.
- [x] `web/test.html`: the combine's keys on the implement card with the
  header selected (0.8.3, unchanged).
- [x] Replay in the browser pane at 1180×820, day and night, against the
  canvas: harvesting, nearly full, standing without Precision Farming;
  nothing overflows, touch targets 48 px or more.

Live check (mod 0.8.4; restart the game and the client; a combine with a
header and a trailer, with and without Precision Farming):
- [x] Get in the combine: the Vehicle tab opens Harvester by itself.
- [x] A second tap on the tab offers Tractor / Harvester, and both switch
  every time.
- [x] A pick by hand stays until you get in another vehicle.
- [x] Settings › Screen for what I drive off: the tab stays on Tractor.
- [x] The band reads Harvesting · crop only while really harvesting; Ready
  and Standing otherwise.
- [x] Thresher, Pipe, Straw, Header and Fold tiles match the game and each
  tap does what the game's key does.
- [x] Until full and throughput are close to the level's change over a
  minute; Call a trailer and the pulse appear as it nears full.
- [x] Without Precision Farming: the ≈ yield is in the range the crop
  should give on that field. With it: Yield and % of potential match its
  HUD.
- [x] This run and Total match the game's HUD; This run starts at 0 after
  getting in or loading.
- [x] With acres in the game's settings: ac and t/ac; with miles: mph.

## Decisions

- One page on the Vehicle tab, picked by what you drive, rather than a
  fourth tab (2026-10-25).
- States are their buttons; no separate Harvester group (2026-10-25,
  revision 2, "one control per action").
- Header raise and lower are one toggle tile (2026-10-25).
- No Unload button: the pipe over a trailer unloads by itself (2026-10-25).
- Cruise always comes with Cruise − and + (2026-10-25).
- Yield without Precision Farming is our own estimate, marked ≈
  (2026-10-25).
- Units follow the game's settings; there's no bushel setting in the game,
  so yield is t/ha or t/ac.
- Lower all and Hitch stay on the Implement tab only.

## Out of scope / open questions

- Forage, beet, potato and cotton harvesters: later, once their keys are
  seen in game.
- ~~Does `workedHectarsInitial` reset when you get in, or only on load?~~
  Both: This run starts at 0 after getting in and after loading (live
  check, 2026-10-25).
- Bushels: only if the game gets a setting for it, or we add our own.

## Log

- 2026-10-25: built (mod 0.8.3); replay checks and all suites pass.
- 2026-10-25: first look: Fold named the full vehicle name, now the model
  only; the Vehicle tab's menu worked once only (a leftover "tap elsewhere
  closes" listener), fixed.
- 2026-10-25: moved to this spec from PLAN.md's Open checks.
- 2026-10-25: review with Vincent: the rig band and work card said the
  same things twice, the Harvester buttons repeated the status tiles, and
  the tank and yield weren't up front. Redesigned on the canvas (band, Combine
  and Header cards, tiles as buttons); this revision 2 replaces revision 1's
  Behaviour, waiting for approval.
- 2026-10-25: revision 2 approved by Vincent; build not started.
- 2026-10-25: revision 2 built (mod 0.8.4): pytest and `web/test.html` pass;
  replay checked at 1180×820 (harvesting by day, nearly full at night,
  standing without Precision Farming): nothing overflows, every target
  48 px or more. Found there: the yield's "estimate, no Precision
  Farming" didn't fit one line, now two. Filled in where the spec was
  silent (Behaviour): the band's rig line without a header, Pipe Moving,
  Fold Folding…, a lift %, "none" for no limit, "–" throughput without
  the mass, and when the estimate starts again.
- 2026-10-25: live check (mod 0.8.4) with Vincent: 9 of 10 confirmed (the tab,
  the pick, the setting, the job line, the tiles, yield with and without
  Precision Farming, This run and Total, units). Open: until full,
  throughput and Call a trailer.
- 2026-10-25: from the live check: for the first ~20 s of filling the band
  said "not filling" and Throughput "0" although the tank was filling
  (the rate needs 20 s of levels). Now "measuring…" while the level rises
  without a rate yet (`rates.rising`, the last 5 s); Behaviour updated.
  Until full, throughput and Call a trailer still to check in game.
- 2026-10-25: live check done: until full, throughput (after "measuring…"),
  Call a trailer and the pulse confirmed. All ten boxes ticked; the API
  names are in GAME-API.md (`setIsSwathActive` stays unverified: the key was
  live, so the fallback never ran). Status live-checked.
- 2026-11-08: revision 3 drafted (the field panel under a compact Header
  card), with a canvas; waiting for approval.
- 2026-11-08: revision 3 approved by Vincent and built (web only, no mod
  change): pytest (120) and `web/test.html` (312) pass; replay checked at
  1180×820 by day and night with a faked combine on field 63. Changed from
  the draft: the Needs row goes through the widget's `compact` variant
  rather than a `needs` option. Live check open.
- 2026-11-08: revision 3 live check (Solek, field 147, Wheat, the CH7.70
  with a SuperFlex 25FT, mod 0.15.0) with Vincent: all four boxes
  confirmed (the trail at the header's width and the % rising, none while
  raised, crop and stage, the iPad showing it at once). The stream showed
  the header's `can` as `[lower, detach]`: the trail follows it lowered.
  No errors in the log; every press acknowledged. Status live-checked;
  the API facts are in GAME-API.md.
- 2026-12-06: revision 4 drafted. Vincent found a combine towing its
  header on a trailer got the Loader page (fixed the same day, spec
  0002's Log), couldn't unhook it and couldn't unfold. A redesign to
  Experimental's information went through research and a board of five
  directions; Vincent picked A · Three cards, polished to the Loader
  page's finish. Waiting for approval and the open questions.
- 2026-12-06: Vincent answered open questions 1, 2 and 4 (drop the
  stats, yield and throughput without a contract, header trailers bought
  for the check), then 3: a sixth DETACH key on Experimental. No open
  questions left.
- 2026-12-06: revision 4 approved by Vincent ("Approve, commit and push,
  then build").
- 2026-12-06: revision 4 built. New Holland style's Harvester page is
  `harvestCards.js` (the band, tank, map and trailer cards, the timeline,
  one row of tiles), drawn from the same per-frame model as
  Experimental's (`harvestNow` in `harvestDeck.js`); the header is found
  on its trailer and on its own wheels (`harvestRig`); Fold notes what it
  acts on, Detach is new on both themes (Experimental's sixth key). The
  readout's speed carries the front header's limit (`harvestSpeed`).
  Changed from the draft: the room's label sits over the axis after the
  bar's end (turned back when it doesn't fit), under the ticks while
  unloading; the fill line's words only where they fit; a header trailer
  is found by its joint or its category, and only while it carries
  something; "Under pipe · 4 m". The field panel's `compact` variant
  went (unused). pytest (227, golden unchanged) and `web/test.html` (579)
  pass; the page checked at 1158 × 676 and 1180 × 820, Day and Night,
  with a combine fed into it. No mod change. Live check open.
- 2026-12-08: live check trimmed from seven boxes to five (Vincent). The
  band, tank, map, trailer card and timeline are Experimental's shared
  parts, live-checked with spec 0023, so harvesting and unloading are one
  quick look; Experimental's keys fold into the Fold and Detach boxes.
  What stays is the towed header, whose game names are unverified.
- 2026-12-08: live check by Vincent on mod 0.25.0 (Solek, field 124: a
  CH7.70 with a SuperFlex 25FT on a Nardi N40BX, then a CR11 with an
  FD250 on its own wheels; a Krampe HALFPIPE to unload into). Four boxes
  ticked; the unload was done standing (the trailer alongside needs a
  second driver; the page reads the same either way). Two findings,
  fixed:
  - **Fold's unfold said Failed** though the combine unfolded: the
    CH7.70's and the FD250's folds run the other way (foldMoveDirection 1
    unfolding), and getIsUnfolded only turns true at the end, past the
    check's 1 s. Mod 0.25.1 reads which way a fold runs to unfolded
    (`Api.unfoldDirection`, Foldable's `turnOnFoldDirection`, unverified)
    for the check, the cab's "folding"/"unfolding" and "already there"
    (spec 0003's checked answers, spec 0008's states). 2 new Lua checks.
  - **"Full 5:32" and "Trailer full 9:10" overlapped** on New Holland's
    timeline (tablet and pane): the room's words now take their turn with
    the marks' in `drawTimelineMarks` (`barMark`), joined after Full when
    neither side has room. Experimental unchanged. 3 new checks in
    `web/test.html` (583, all green); seen at 1158 × 676 with the field
    124 scene drawn into the page.
  The header trailer couples by joint `trailer`, not `cutterTrailer`: its
  category found it (the build's fallback). Live check open: Fold on
  0.25.1.
- 2026-12-08: Fold checked again by Vincent on mod 0.25.1, with the
  CR11 and the FD250 on its front (the CH7.70's rig was put away; the
  FD250's fold runs the same other way): two presses on each theme, to
  working and back to transport, every one ok, the cab's "unfolding" and
  "folding" the game's way. The game calls a header's working position
  unfolded (wheels tucked away) and its transport position folded;
  Vincent keeps the tile's Unfolded / Folded. Live check closed.
- 2026-12-08: revision 5 drafted, approved (B from the board; icons in
  the switch, not models: Vincent, as names run long) and built. With two
  folds the Fold tile is two wide with the combine's icon and the
  header's; the pick starts on the fold key's tool and holds while the
  rig stays. Experimental's FOLD key the same. A header on its own wheels
  behind a combine that folds is two folds too: Fold there now has the
  switch and no note. 4 new checks in `web/test.html` (587, all green;
  the keys' "no icons" check counts the keys' own); pytest 227. Seen on
  the live game at 1158 × 676 and 1180 × 820, Day and Night: with seven
  tracks Thresher's caption shortens to "THRES…". Live check open.
  Vincent saw Experimental's switch as two empty squares: the theme's
  `#app .icon { display: none }` hid its icons. Shown there now, the
  theme's one exception, with a check that they show (588, all
  green); seen on the live game, Day and Night.
- 2026-12-08: the switch now mirrors the game's selection: Vincent found
  a pick didn't select the tool in game. A tap sends `implement.select`;
  G in game moves the switch; no pick kept on the page. 589 checks, all
  green.
- 2026-12-08: revision 5 live-checked on Solek (the CR11 with the FD250
  on the front), both themes: a side's tap selects it in game, G moves
  the switch; Fold folds and unfolds the CR11 (about 8 s) with the FD250
  unmoved and the CR11 still selected, and the FD250 to transport and
  back; unhooked, the switch went. With the engine off a fold is refused
  ("Please start the engine first!"), as the game's key. Live check
  closed.
