// @ts-check
// The one description of every topic's fields (specs/0007): the companion
// checks only the envelope (companion/protocol.py) and passes data on as
// the mod wrote it. Topics may gain fields at any time: code must ignore
// what it doesn't know. Units are world meters, km/h, litres and degrees
// unless a field says otherwise; a field the mod can't read is left out.

/**
 * @typedef {Object} Envelope
 * @property {number} v
 * @property {number} seq
 * @property {number} t
 * @property {string} topic
 * @property {any} data
 */

/**
 * @typedef {Object} IngameMap
 * @property {number} [worldSizeX]
 * @property {number} [worldSizeZ]
 * @property {number} [worldCenterOffsetX]
 * @property {number} [worldCenterOffsetZ]
 * @property {number} [mapExtensionScaleFactor]
 * @property {number} [mapExtensionOffsetX]
 * @property {number} [mapExtensionOffsetZ]
 */

/**
 * The hello topic: first in every stream file. A new sessionId means a new
 * game session (the companion drops the old state).
 * @typedef {Object} Hello
 * @property {number} protocolVersion
 * @property {string} sessionId
 * @property {string} [modVersion]
 * @property {string} [platform] "windows" or "macos"
 * @property {string} [mapId]
 * @property {string} [mapTitle]
 * @property {string} [mapDir] the map's folder, as the game reports it
 * @property {string} [mapXmlFilename]
 * @property {boolean} [isModMap]
 * @property {boolean} [isMultiplayer]
 * @property {number} [terrainSize]
 * @property {IngameMap} [ingameMap]
 * @property {number} [farmId]
 * @property {string} [playerName]
 * @property {string} [profileDir]
 * @property {string} [gameDir]
 * @property {{dir?: string, next: number, actions?: number}} [commands] where
 *   the companion writes commands and the number the mod reads next;
 *   actions 6: and the Steering Assist settings, with their settings
 *   attribute (mod 0.23.0, specs/0022); 5: and steering.set (mod 0.21.0,
 *   specs/0020); 4: and
 *   contract commands (mod 0.20.0, specs/0019); 3: the
 *   files name the dashboard's set actions (mod 0.10.0, specs/0008); 2: its
 *   toggles (mod 0.9.x, specs/0007); absent before
 */

/**
 * The env topic.
 * @typedef {Object} Env
 * @property {number} [day]
 * @property {number} [dayTimeMinutes] minutes since midnight
 * @property {number} [season]
 * @property {number} [month] 1 = January (the game's period 1 is March)
 * @property {{tempMin?: number, tempMax?: number, tempTrend?: number, current?: number|string,
 *   next?: number|string}} [weather] degrees C
 * @property {Record<string, number>} [money] farmId (as a string) -> money
 * @property {{miles?: boolean, fahrenheit?: boolean, acres?: boolean, currency?: string}} [units]
 *   the player's unit settings; missing ones mean metric
 * @property {number} [timeScale] the game speed the player set, × (specs/0017)
 * @property {number[]} [timeScaleSteps] every step the game's 7 and 8 go
 *   through, slowest first; absent: the speed shows, no panel
 */

/**
 * Heading in degrees, 0 = north (-Z), clockwise, 0 <= heading < 360.
 * @typedef {Object} Pose
 * @property {number} x
 * @property {number} z
 * @property {number} [y]
 * @property {number} [heading]
 */

/**
 * @typedef {Pose & {inVehicle?: boolean, vehicleId?: number|string, farmId?: number}} Player
 */

/**
 * One entry of the vehicles topic ({vehicles: Vehicle[], controlledId?}).
 * Only the controlled vehicle carries the dashboard detail (see
 * data/selectors.js):
 *   rpm, rpmMin, rpmMax, gear (number or name), fuel, fuelCapacity,
 *   fuelType, fuelUsage (litres, kWh for electric, per hour), def and
 *   defCapacity (DEF, litres), cruise {state: "off"|"on"|"full", speed?,
 *   maxSpeed?}, pto (a PTO turns; absent: none has one), fills
 *   (FillLevel[], without the fuel), motorTemp (degrees C), engineOn, wear
 *   (0..1), operatingHours, mass, lights (as the cab's), implements
 *   ({name?, depth, lowered, turnedOn, wear?, pto?, hitch? (0 raised .. 1
 *   lowered; absent: a fixed joint), fills}[]; Lua writes an empty one as
 *   []); workWidth, workSpans and spraySpans as a tool's, when the
 *   vehicle works the ground itself (a self-propelled sprayer, mod 0.20.2);
 *   harvest (VehicleHarvest) on a combine (mod 0.24.0, specs/0023).
 *   With a loader (specs/0002, mod 0.8.5): carried (the pallets and bags on
 *   it) and target {id, name, category, distance, fillType, fills (its unit
 *   that takes the load, with free), massLimit?, stale?}; since mod 0.25.0
 *   (revision 3) target.tanks (every unit the HUD shows, accepts on the one
 *   that takes the load; absent with one) and target.surface {heights
 *   (16, m above its floor, front to back), length} (absent without a fill
 *   volume).
 * An AI worker's vehicle carries ai {job?, description?, helper?}.
 * @typedef {Pose & {
 *   id: number|string, name?: string, typeName?: string, farmId?: number,
 *   isAI?: boolean, motorized?: boolean, attached?: boolean, speed?: number,
 *   propertyState?: number, [detail: string]: any
 * }} Vehicle
 */

/**
 * One fill unit: a trailer's load, a sprayer's tank. An empty unit has no
 * fill type. maxReached and limit: the game's Trailer Fill Limit (the
 * vehicle is at its maximum mass, the HUD's MAX; the litres this unit
 * stops at, below its capacity).
 * @typedef {Object} FillLevel
 * @property {number} [unit]
 * @property {number} level
 * @property {number} capacity
 * @property {string} [fillType] the game's name, lower case ("wheat")
 * @property {string} [fillTitle]
 * @property {boolean} [maxReached]
 * @property {number} [limit]
 */

/**
 * The controlled vehicle's `harvest` while it is a combine (specs/0023,
 * mod 0.24.0; absent on any other vehicle): up to three of the farm's
 * vehicles within 300 m whose fill units take the tank's crop, nearest
 * first (their pose and name are the vehicles topic's, by id), and the
 * pipe: over a vehicle that takes the crop now, discharging while crop
 * flows.
 * @typedef {Object} VehicleHarvest
 * @property {HarvestTrailer[]} trailers
 * @property {{over: boolean, discharging: boolean}} pipe
 */

/**
 * @typedef {Object} HarvestTrailer
 * @property {number|string} id the vehicles topic's
 * @property {number} distance metres from the combine
 * @property {FillLevel[]} fills its units that take the crop, as a vehicle's own
 * @property {boolean} underPipe the pipe pours into it (the pipe out)
 */

/**
 * Steering Assist (specs/0020): the vehicle's AI mode; no course, a course,
 * steering; and whether the game would take its steering key now (a course
 * and a lane under you).
 * @typedef {Object} CabSteering
 * @property {"worker"|"steeringAssist"} mode
 * @property {"off"|"ready"|"steering"} state
 * @property {boolean} canSteer
 * @property {boolean} [onField] the game's own "on a field the farm may
 *   work" (specs/0021, mod 0.22.0)
 * @property {number} [courseKey] the steering_course topic's key while the
 *   game has a course for this vehicle (specs/0021)
 * @property {SteeringSettings} [settings] the game's AI Settings dialog's
 *   Steering Assist rows (specs/0022, mod 0.23.0), as the lanes are built
 *   (revision 2, mod 0.23.1); absent while the game has none for this
 *   vehicle
 * @property {boolean} [canAssist] whether a tool here allows Steering
 *   Assist (the game's own guard; specs/0022)
 * @property {Partial<SteeringSettings>} [dialog] the rows the game's dialog
 *   holds without OK (changed there, left with Back), only those that
 *   differ from `settings`, the lanes' (specs/0022 revision 2, mod 0.23.1)
 * @property {boolean} [showLines] the game's Show lines, every vehicle's,
 *   sent also without settings (revision 2)
 * @property {boolean} [cruiseOff] the game's Cruise Control Deactivation,
 *   likewise
 */

/**
 * Steering Assist's settings (specs/0022), as the game's dialog shows them:
 * Auto is the tool's own value for width, headlands and offset, and the
 * game's own angle for the field for the direction. min and max are the
 * dialog's range. Show lines and Cruise are game settings, the same for
 * every vehicle. made false: after a hitch, before the mod made the
 * dialog's settings (the course's own, all Auto).
 * @typedef {Object} SteeringSettings
 * @property {{m: number, auto: boolean, min?: number, max?: number}} width metres
 * @property {{count: number, auto: boolean, min?: number, max?: number}} headlands rounds before the lanes
 * @property {{deg?: number, auto: boolean}} direction degrees, 0 to 175
 * @property {{m: number, auto: boolean, min?: number, max?: number}} offset metres, − left, + right
 * @property {boolean} [showLines]
 * @property {boolean} [cruiseOff] Cruise Control Deactivation: true Automatic (off at the lane end)
 * @property {boolean} [made]
 */

/**
 * The steering_preview topic (specs/0022, mod 0.23.0): the course the
 * game's builder made for the panel's settings before Apply, never given
 * to the vehicle; the course in steering_course's shape when ready.
 * @typedef {Object} SteeringPreview
 * @property {number} key one per preview
 * @property {string} for the settings attribute it was built with, as sent
 * @property {"building"|"ready"|"none"|"failed"} state
 * @property {number} [width]
 * @property {number[]} [boundary]
 * @property {CourseSegment[]} [segments]
 */

/**
 * One segment of a Steering Assist course: a straight lane (its number) or
 * a headland round's piece (its round), its polyline in world metres.
 * @typedef {Object} CourseSegment
 * @property {number} i the game's index, the one `done` and `current` name
 * @property {number} [lane]
 * @property {number} [round]
 * @property {number[]} pts [x1, z1, x2, z2, ...]
 */

/**
 * The steering_course topic (specs/0021, mod 0.22.0): the course the game's
 * Steering Assist built for the controlled vehicle's field. Sent once per
 * course and when `done` or `current` change; drawn only while `key` is
 * the cab's steering.courseKey.
 * @typedef {Object} SteeringCourse
 * @property {number} key
 * @property {number} [width] the working width, the lanes' spacing (m)
 * @property {number[]} boundary the field's outline, [x1, z1, ...]
 * @property {CourseSegment[]} segments in the game's order
 * @property {number[]} done the indices the game marks done
 * @property {{i: number, left: boolean}} [current] the segment under you
 */

/**
 * The cab topic: what the controls show, for the controlled vehicle, sent
 * the frame it changes. On foot: {inVehicle: false}.
 * @typedef {Object} Cab
 * @property {boolean} inVehicle
 * @property {number|string} [vehicleId]
 * @property {boolean} [engineOn]
 * @property {"off"|"starting"|"on"} [engineState] starting takes a few seconds
 * @property {{on?: boolean, high?: boolean, left?: boolean, right?: boolean, hazard?: boolean, beacon?: boolean, stage?: number, stages?: number}} [lights]
 *   stage: the light key's step, 0 = off, of stages (mod 0.5.1)
 * @property {{state: string, speed?: number}} [cruise]
 * @property {boolean} [aiActive]
 * @property {boolean} [hitched] something is attached
 * @property {boolean} [attachable] something is in reach to attach: the
 *   game's Attach prompt is up (mod 0.8.7)
 * @property {CabSteering} [steering] Steering Assist, on a vehicle with its
 *   two parts (mod 0.21.0, specs/0020); a truck may carry them too
 * @property {SelectedImplement} [implement] the one the implement keys act on
 * @property {{lowered: boolean, turnedOn: boolean}[]} [implements]
 * @property {RigEntry[]} [rig] the vehicle, then everything attached, depth
 *   first (mod 0.7.0, Controls C3)
 * @property {{lower?: number, fold?: number, turnOn?: number, pipe?: number, unload?: number, cover?: number,
 *   lowerAll?: number}} [keys] the rig id of the tool each implement key
 *   acts on now; not always the selected one (the game keeps an action
 *   only one tool has live). pipe, unload, cover and lowerAll since mod 0.8.0
 */

/**
 * One object in the cab's rig: the controlled vehicle (depth 0) or a tool
 * hanging on it. Tools also carry the SelectedImplement fields.
 * The Implement screen's (mod 0.8.0), on the vehicle too: pipe (out, and
 * moving), discharging (tipping or unloading), trailer, cover (open).
 * The Vehicle page's cards (mod 0.8.7, specs/0003; mod 0.13.0, specs/0012):
 * can, the tool's buttons, read from what it is (its parts and the
 * settings they were loaded with), the same whatever the game does now:
 * lower, fold, turnOn, unload, tip, tipSide, cover, pipe, rotate,
 * createFields, autoDrop, bales (Reset bale count), doubledRate,
 * sprayRate (Precision Farming's rate: Rate −, Auto, Rate +), width,
 * detach. canNow[cap] false (whyNot[cap], the game's words) while the game
 * refuses it now: it fades the button, never takes it away. The state each
 * label reads: a trailer's tipSide, a plow's rotation (plow) and whether
 * it makes fields (createFields), a baler's autoDrop, the bale counter, a
 * slurry tanker's doubledRate, Precision Farming's sprayRate {auto, step,
 * min, max}. An older mod's extraKeys are ignored.
 * A sprayer's working width (mod 0.12.0, specs/0011): how many sections
 * are on each side, from 0 to its max, whether there's a middle one
 * (always on), and each section's width in metres left to right when the
 * game gives them. The `width` capability (its four buttons) on a sprayer
 * with sections and no Precision Farming sprayer part; with one, the width
 * is read-only (specs/0012).
 * @typedef {SelectedImplement & {id?: number, parent?: number, depth: number, side?: "front"|"rear",
 *   selectable?: boolean, selected?: boolean, pipe?: {out: boolean, moving: boolean}, discharging?: boolean,
 *   trailer?: boolean, cover?: {open: boolean}, can?: string[], canNow?: Record<string, boolean>,
 *   whyNot?: Record<string, string>, tipSide?: {index: number, count: number, name?: string}, tipTo?: "object"|"ground",
 *   plow?: {rotated: boolean}, createFields?: boolean, autoDrop?: boolean, bales?: {count?: number, total?: number},
 *   doubledRate?: boolean, sprayRate?: {auto: boolean, step?: number, min?: number, max?: number},
 *   width?: RigWidth}} RigEntry
 */

/**
 * @typedef {{left: number, leftMax: number, right: number, rightMax: number, center: boolean, sections?: number[]}} RigWidth
 */

/**
 * The selected implement (cab.implement). unfolded is undefined when the
 * game doesn't say; foldMoving while a fold animation runs, and
 * foldDirection which way (mod 0.12.2, specs/0011; getIsUnfolded turns
 * false as soon as a fold starts).
 * @typedef {Object} SelectedImplement
 * @property {string} [name]
 * @property {boolean} [lowered]
 * @property {boolean} [canLower]
 * @property {boolean} [turnedOn]
 * @property {boolean} [canTurnOn]
 * @property {boolean} [foldable]
 * @property {boolean|null} [unfolded]
 * @property {boolean} [foldMoving]
 * @property {"folding"|"unfolding"} [foldDirection]
 */

/**
 * The command_ack topic: the mod's answer to one command, an event (the
 * companion relays it to the viewer that asked and never keeps it).
 * @typedef {Object} CommandAck
 * @property {number} [id] the command file's number
 * @property {string} [ref] the companion's reference for it
 * @property {string} [action] the dashboard's action name (mod 0.9.0)
 * @property {boolean} ok
 * @property {string} [reason]
 * @property {string} [via] what ran: the input action's name, or "setter"
 * @property {boolean} [already] the game was in the asked state already:
 *   nothing ran (mod 0.10.0, specs/0008)
 * @property {boolean} [checked] the mod waited for the tools to move
 *   (specs/0003 revision 2)
 * @property {{id: number, name?: string, why?: string}[]} [unmoved] those that didn't
 */

/**
 * A PDA hotspot (hotspots topic: {hotspots: Hotspot[]}). category is
 * MapHotspot.CATEGORY_*: ANIMAL 2, MISSION 3, TOUR 4, UNLOADING 9 (sell
 * points), LOADING 10, PRODUCTION 11, SHOP 12, OTHER 13 (see map/icons.js).
 * @typedef {Object} Hotspot
 * @property {number} category
 * @property {number} x
 * @property {number} z
 * @property {string} [name]
 * @property {number} [farmId]
 * @property {boolean} [visible]
 */

/**
 * A farmland (farmlands topic: {farmlands: Farmland[]}).
 * @typedef {Object} Farmland
 * @property {number} id
 * @property {number} farmId 0 = nobody owns it
 * @property {number} [price]
 * @property {number} [areaHa]
 * @property {number} [x]
 * @property {number} [z]
 * @property {string} [name]
 * @property {boolean} [listed] false: the farmlands screen doesn't offer it
 */

/**
 * The farmland_grid topic. Farmland id per cell, row by row (x first) from
 * (originX, originZ), run-length encoded: [id, count, id, count, ...]; id
 * 0 = none. The counts add up to cols * rows.
 * @typedef {Object} FarmlandGrid
 * @property {number} cell cell size in meters
 * @property {number} cols
 * @property {number} rows
 * @property {number} originX
 * @property {number} originZ
 * @property {number[]} runs
 */

/**
 * A field's outline (field_outlines topic, {fields: FieldOutline[]}, once
 * per map): flattened [x1, z1, x2, z2, ...] in world meters, at least three
 * points.
 * @typedef {Object} FieldOutline
 * @property {number} id
 * @property {number[]} points
 */

/**
 * A field's crop and soil state (fields topic: {fields: FieldState[]}):
 * the game's fieldState. fruitTypeIndex 0 = no crop, else an index into
 * crop_types.fruits.
 * @typedef {Object} FieldState
 * @property {number} id
 * @property {number} [farmlandId]
 * @property {number} [x] field number position
 * @property {number} [z]
 * @property {number} [areaHa]
 * @property {number} [fruitTypeIndex]
 * @property {number} [growthState]
 * @property {number} [groundType]
 * @property {number} [sprayLevel]
 * @property {number} [sprayType]
 * @property {number} [limeLevel]
 * @property {number} [plowLevel]
 * @property {number} [rollerLevel]
 * @property {number} [stubbleShredLevel]
 * @property {number} [weedState]
 * @property {number} [stoneLevel]
 */

/**
 * A crop (crop_types topic). Colours are linear RGB, 0..1.
 * @typedef {Object} Fruit
 * @property {number} index
 * @property {string} [name]
 * @property {string} [title]
 * @property {number[]} [color]
 * @property {number[]} [colorBlindColor]
 * @property {number} [numGrowthStates]
 * @property {number} [minHarvest]
 * @property {number} [maxHarvest]
 * @property {number} [withered]
 * @property {number} [cut]
 * @property {number} [minPrepare]
 * @property {number} [maxPrepare]
 * @property {boolean} [regrows]
 * @property {boolean} [shownOnMap]
 * @property {Record<string, string>} [stateNames] growth state -> game name
 */

/**
 * @typedef {Object} CropTypes
 * @property {Fruit[]} fruits
 * @property {Record<string, number>} [groundTypes] FieldGroundType name -> value
 * @property {{lime?: number, plow?: number, spray?: number}} [levels] maximum values
 */

/**
 * A vehicle a contract's lease brings (contracts topic), from the shop's
 * data: the working width in metres and the working speed limit in km/h
 * when the item has them.
 * @typedef {{name?: string, brand?: string, category?: string, categoryTitle?: string,
 *   workingWidth?: number, speedLimit?: number}} ContractVehicle
 */

/**
 * One of your farm's own tools with a working width (contracts topic): id
 * is the vehicles topic's.
 * @typedef {ContractVehicle & {id: number|string}} ContractTool
 */

/**
 * One contract (contracts topic, specs/0018): on offer, or your farm's
 * (other farms' and dismissed ones aren't sent). Every field but id and
 * status may be missing: what the game doesn't give is left out, never 0.
 * @typedef {Object} Contract
 * @property {string} id the mission's unique id
 * @property {"offer"|"preparing"|"running"|"finished"} status
 * @property {string} [type] the game's type name ("harvestMission")
 * @property {string} [title] the game's title, in the game's language
 * @property {string} [npc] who it's for
 * @property {string} [location] the game's location text
 * @property {boolean} [mine] your farm's (absent on offers)
 * @property {boolean} [leased] you took the lease vehicles (yours only)
 * @property {"success"|"failed"|"timedOut"|"canceled"} [finishState] when finished
 * @property {number} [x] where the game puts its marker, world metres
 * @property {number} [z]
 * @property {number} [fieldId] the fields topic's id
 * @property {number} [areaHa]
 * @property {number} [fruitTypeIndex] the field's crop
 * @property {string} [fillType] what is delivered, the game's name ("WHEAT")
 * @property {string} [fillTitle] and its title ("Wheat")
 * @property {number} [reward] the game's reward with its difficulty
 * @property {number} [vehicleCosts] the lease (absent: no lease vehicles)
 * @property {number} [reimbursement] finished
 * @property {number} [stealingCost] finished: the penalty
 * @property {number} [total] finished: the game's getTotalReward(), what Hand
 *   in books (mod 0.20.0, specs/0019; a success's reimbursement comes on top)
 * @property {number} [minutesLeft] game minutes to the deadline
 * @property {number} [completion] the game's own 0..1 (running, finished)
 * @property {number} [expectedLiters] a harvest's: the game's once it runs; an
 *   offer's from getMaxCutLiters() (the game says 0 until it starts, mod 0.20.4)
 * @property {number} [depositedLiters] yours
 * @property {{name?: string, x?: number, z?: number, price?: number}} [sellPoint] price per litre, effective
 * @property {ContractVehicle[]} [vehicles] the lease's
 */

/**
 * The contracts topic, every 2 s and the frame a contract is new or gone or
 * its status or farm moves (mod 0.19.0 and 0.20.1, specs/0018). shop: where
 * leased machines appear (mod 0.19.1); limit: how many contracts one farm
 * may hold; factors: the share that counts as done, read from the game (of
 * the field worked, of a harvest's expected litres delivered).
 * @typedef {Object} Contracts
 * @property {{x: number, z: number}} [shop]
 * @property {number} [limit]
 * @property {{field?: number, harvest?: number}} [factors]
 * @property {Contract[]} items
 * @property {ContractTool[]} [tools]
 */

/**
 * World rectangle in meters: [minX, minZ, maxX, maxZ].
 * @typedef {[number, number, number, number]} WorldBounds
 */

/**
 * meta.json written by companion/map_assets.py.
 * @typedef {Object} MapMeta
 * @property {string} mapId
 * @property {string} [title]
 * @property {number} terrainSize
 * @property {WorldBounds} imageBounds     what the whole image covers
 * @property {WorldBounds} playableBounds  the terrain
 * @property {number} imageWidth
 * @property {number} imageHeight
 */

/**
 * @typedef {Object} MapAssets
 * @property {string} mapId
 * @property {string} hash
 */

/**
 * One checkbox in the legend (map/legend.js).
 * @typedef {Object} LegendItem
 * @property {string} id unique within its layer
 * @property {string} label
 * @property {string} [swatch] trusted HTML (map/icons.js)
 * @property {boolean} [defaultOn] default true
 * @property {(on: boolean) => void} setVisible
 */

/**
 * A drop-down in the legend (map/legend.js), remembered like the checkboxes.
 * @typedef {Object} LegendChoice
 * @property {string} id unique within its layer
 * @property {string} label
 * @property {{id: string, label: string}[]} options
 * @property {string} defaultValue
 * @property {(value: string) => void} set
 */

/**
 * A map layer: one file under map/layers/, registered in main.js. Without
 * legendItems the legend shows one checkbox for the whole layer. A layer
 * may add a drop-down (legendChoice) and an element of its own below its
 * items (legendExtra, a colour key for example).
 * @typedef {Object} MapLayer
 * @property {string} id
 * @property {string} title
 * @property {any} leafletLayer
 * @property {LegendItem[]} [legendItems]
 * @property {LegendChoice} [legendChoice]
 * @property {HTMLElement} [legendExtra]
 */

export {};
