// @ts-check
// Pure reads of the store's topics, shared by every theme's widgets. They
// return raw values (numbers, names) or undefined when the data is
// missing; widgets do the formatting.

import { myFarmId } from "../store.js";
import { METRIC, tempUnit, tempValue } from "./units.js";

/** @typedef {import("../types.js").Vehicle} Vehicle */
/** @typedef {import("../types.js").RigEntry} RigEntry */
/** @typedef {{get: (key: string) => any}} StoreLike */

export const WEATHER_NAMES = ["Sunny", "Light clouds", "Cloudy", "Fog", "Rain", "Storm"];

/**
 * The vehicle the player drives, if any.
 * @param {StoreLike} store
 * @returns {Vehicle|undefined}
 */
export function controlledVehicle(store) {
  const topic = store.get("vehicles") || {};
  return (topic.vehicles || []).find((/** @type {Vehicle} */ v) => v.id === topic.controlledId);
}

/**
 * The cab topic: the controlled vehicle's switches, sent the frame they
 * change (mod 0.5.0 and later; undefined before).
 * @param {StoreLike} store
 * @returns {import("../types.js").Cab|undefined}
 */
export function cabOf(store) {
  const cab = store.get("cab");
  return cab && typeof cab === "object" ? cab : undefined;
}

/** @param {Vehicle|undefined} v */
export const vehicleName = (v) => (v ? v.name || v.typeName || "Vehicle" : "On foot");

// a vehicle's kind, for its icon: the shop category the mod sends, else the
// type name (older mods, the replay). First match wins: tools and wagons
// before loaders, headers before harvesters.
const KINDS = /** @type {[RegExp, string][]} */ ([
  [/TOOL|CUTTER|HEADER/, "implement"],
  [/WEIGHT/, "weight"],
  [/TRAILER|WAGON|TANK|TRANSPORT|AUGER/, "trailer"],
  [/HARVESTER|COMBINE/, "harvester"],
  [/LOADER|TELEHANDLER|SKIDSTEER|FORKLIFT/, "loader"],
  [/TRUCK|^CARS?$/, "truck"],
  [/TRACTOR/, "tractor"],
]);

export const KIND_LABELS = /** @type {Record<string, string>} */ ({
  tractor: "Tractor", harvester: "Harvester", loader: "Loader", trailer: "Trailer", truck: "Truck",
  implement: "Implement", weight: "Weight",
});

/**
 * tractor, harvester, loader, trailer, truck, implement or weight: an
 * icon name in ui/icons.js.
 * @param {{category?: string, typeName?: string, motorized?: boolean}|undefined} v
 */
export function vehicleKind(v) {
  return namedKind(v) ?? (v?.motorized === false ? "implement" : "tractor");
}

/** The kind its category or type names, else undefined (no guess). */
function namedKind(/** @type {{category?: string, typeName?: string}|undefined} */ v) {
  for (const name of [v?.category, v?.typeName]) {
    if (typeof name !== "string") continue;
    const found = KINDS.find(([re]) => re.test(name.toUpperCase()));
    if (found) return found[1];
  }
  return undefined;
}

/** The shop's category name ("Tractors M"), else the kind's ("Tractor"). */
export const kindLabel = (/** @type {{categoryTitle?: string, category?: string, typeName?: string}|undefined} */ v) =>
  (typeof v?.categoryTitle === "string" && v.categoryTitle) || KIND_LABELS[vehicleKind(v)];

/** @param {Vehicle|undefined} v @returns {string|undefined} "New Holland" */
export const vehicleBrand = (v) => (typeof v?.brand === "string" && v.brand ? v.brand : undefined);

/** The name without its brand in front ("T7.315 HD"), as the card shows it under the brand. */
export function modelName(/** @type {Vehicle|undefined} */ v) {
  const name = vehicleName(v);
  const brand = vehicleBrand(v);
  return brand && name.startsWith(brand + " ") ? name.slice(brand.length + 1) : name;
}

/**
 * What the vehicle is doing, for the readout card's header.
 * @param {Vehicle|undefined} v
 * @returns {{text: string, icon: string, detail?: string}}
 */
export function activity(v) {
  if (!v) return { text: "On foot", icon: "position" };
  const impls = implementsOf(v);
  const working = impls.find((i) => i.turnedOn);
  const detail = (working || impls[0])?.name;
  if (v.isAI) return { text: "AI worker", icon: "aiWorker", detail: aiJobText(v) || detail };
  if (working) return { text: "Working", icon: "implementOn", detail };
  if ((v.speed ?? 0) >= 0.5) return { text: "Driving", icon: "speed", detail };
  return { text: v.engineOn ? "Standing" : "Parked", icon: vehicleKind(v), detail };
}

// the speed arc's full scale: the first that holds the speed
export const SPEED_SCALES = [50, 80, 120];

/** @param {number} kmh @param {number} [atLeast] keeps a scale once reached @returns {number} */
export function speedScale(kmh, atLeast = 0) {
  const fit = SPEED_SCALES.find((s) => s >= kmh) ?? SPEED_SCALES[SPEED_SCALES.length - 1];
  return Math.max(fit, atLeast);
}

/**
 * The gear as the cab shows it: the game's name ("2", "3H" with its range,
 * "D" and "N" on a CVT), reverse as "R1" or "R3H" where the game says "-1"
 * or "-3H".
 * @param {Vehicle|undefined} v
 * @returns {string|undefined}
 */
export function gearName(v) {
  const g = v?.gear;
  if (g == null || g === "") return undefined;
  const text = String(g);
  return /^-./.test(text) ? "R" + text.slice(1) : text;
}

/** @param {Vehicle|undefined} v @returns {number|undefined} 0..100 of the engine's top rpm */
export function rpmPct(v) {
  if (!v || typeof v.rpm !== "number") return undefined;
  const max = typeof v.rpmMax === "number" && v.rpmMax > 0 ? v.rpmMax : 2400;
  return Math.max(0, Math.min(100, (100 * v.rpm) / max));
}

/** @param {Vehicle|undefined} v @returns {number|undefined} 0..100 */
export function fuelPct(v) {
  return v && v.fuelCapacity > 0 ? 100 * (v.fuel / v.fuelCapacity) : undefined;
}

/** @param {Vehicle|undefined} v @returns {number|undefined} 0..100 */
export function wearPct(v) {
  return v && typeof v.wear === "number" ? 100 * v.wear : undefined;
}

/** @param {Vehicle|undefined} v @returns {number|undefined} °C */
export function engineTemp(v) {
  return v && typeof v.motorTemp === "number" ? v.motorTemp : undefined;
}

/** @param {Vehicle|undefined} v @returns {number|undefined} */
export function operatingHours(v) {
  return v && typeof v.operatingHours === "number" ? v.operatingHours : undefined;
}

/** @param {Vehicle|undefined} v @returns {number|undefined} litres (kWh) per hour */
export function fuelUsage(v) {
  return v && typeof v.fuelUsage === "number" ? v.fuelUsage : undefined;
}

/** @param {Vehicle|undefined} v @returns {number|undefined} 0..100 of the DEF tank */
export function defPct(v) {
  return v && v.defCapacity > 0 && typeof v.def === "number" ? 100 * (v.def / v.defCapacity) : undefined;
}

/**
 * Cruise control: off, on (holding speed, km/h) or full (full throttle).
 * @param {Vehicle|undefined} v
 * @returns {{state: "off"|"on"|"full", speed?: number, maxSpeed?: number}|undefined}
 */
export function cruiseOf(v) {
  const c = v?.cruise;
  return c && typeof c === "object" && ["off", "on", "full"].includes(c.state) ? c : undefined;
}

/** @param {Vehicle|undefined} v @returns {boolean|undefined} undefined: no PTO attached */
export function ptoOf(v) {
  return typeof v?.pto === "boolean" ? v.pto : undefined;
}

/**
 * The AI worker's job, as one line: "Field work · Field 1".
 * @param {Vehicle|undefined} v
 * @returns {string|undefined}
 */
export function aiJobText(v) {
  const ai = v?.isAI ? v.ai : undefined;
  if (!ai || typeof ai !== "object") return undefined;
  const parts = [ai.job, ai.description].filter((p) => typeof p === "string" && p);
  // a description often repeats the title ("Field work: field 1")
  if (parts.length === 2 && parts[1].toLowerCase().includes(parts[0].toLowerCase())) parts.shift();
  return parts.join(" · ") || undefined;
}

/**
 * One fill unit, as the mod sends it: an empty unit has no fill type. Under
 * the game's Trailer Fill Limit, maxReached is the HUD's MAX (the vehicle is
 * at its maximum mass) and limit the litres the unit stops at, when below
 * its capacity.
 * @typedef {{unit?: number, level: number, capacity: number, fillType?: string, fillTitle?: string,
 *   maxReached?: boolean, limit?: number}} Fill
 */

/** @param {any} list @returns {Fill[]} */
const fillList = (list) => (Array.isArray(list) ? list.filter((f) => f && f.capacity > 0) : []);

/** The vehicle's own fill units (a grain tank, a truck's load), without its fuel. @param {Vehicle|undefined} v */
export const fillsOf = (v) => fillList(v?.fills);

/** @param {Fill} f @returns {number} 0..100 */
export const fillPct = (f) => Math.max(0, Math.min(100, (100 * (f.level || 0)) / f.capacity));

/** The litres the unit stops at: its weight limit, else its capacity. @param {Fill} f */
export const fillStop = (f) => (typeof f.limit === "number" && f.limit < f.capacity ? Math.max(0, f.limit) : f.capacity);

/** Where the weight limit falls on the bar, 0..100; undefined without one. @param {Fill} f */
export const fillLimitPct = (f) => (fillStop(f) < f.capacity ? (100 * fillStop(f)) / f.capacity : undefined);

/** The game's MAX: the unit takes no more, at any level. @param {Fill} f */
export const fillMax = (f) => f.maxReached === true;

/** "Wheat", "Empty" for an empty unit. @param {Fill} f */
export function fillName(f) {
  if (!f.fillType || !(f.level > 0)) return "Empty";
  return f.fillTitle || f.fillType.charAt(0).toUpperCase() + f.fillType.slice(1).toLowerCase();
}

/**
 * The first loaded unit, else the first: what a "Load" tile shows.
 * @param {Fill[]} fills
 * @returns {Fill|undefined}
 */
export const mainFill = (fills) => fills.find((f) => f.level > 0) || fills[0];

/**
 * An attached implement, as the mod sends it. hitch: 0 raised .. 1 lowered;
 * pto missing for an implement without one.
 * speedLimit (km/h), workWidth (m) and crop since the Implement screen;
 * workSpans since mod 0.14.0: each work area's [from, to], metres right of
 * the rig's centre line (specs/0013 revision 3); spraySpans since 0.15.0:
 * the stretches Precision Farming's nozzles spray, the same way ([] when
 * none; absent without its nozzles: revision 4).
 * @typedef {{id?: number, name?: string, brand?: string, typeName?: string, category?: string, categoryTitle?: string,
 *   depth?: number, lowered?: boolean, turnedOn?: boolean, wear?: number, pto?: boolean,
 *   hitch?: number, fills?: Fill[], speedLimit?: number, workWidth?: number, workSpans?: number[][], spraySpans?: number[][],
 *   crop?: {name?: string, title?: string}}} Implement
 */

/**
 * Attached implements, in attach order; depth 1 hangs on the vehicle.
 * @param {Vehicle|undefined} v
 * @returns {Implement[]}
 */
export function implementsOf(v) {
  return (v && v.implements) || [];
}

/**
 * What works the ground, for the trail and Area (specs/0013): the vehicle
 * itself first when it has a width of its own (a self-propelled sprayer's
 * boom, mod 0.20.2: workWidth, workSpans or spraySpans), then the
 * attached tools. A tractor has none of the three.
 * @param {Vehicle|undefined} v
 * @returns {Implement[]}
 */
export function workToolsOf(v) {
  const own = /** @type {any} */ (v);
  const hasOwn = own && ((typeof own.workWidth === "number" && own.workWidth > 0)
    || (Array.isArray(own.workSpans) && own.workSpans.length > 0) || Array.isArray(own.spraySpans));
  return hasOwn ? [/** @type {Implement} */ (own), ...implementsOf(v)] : implementsOf(v);
}

/**
 * The cab's rig (Controls C3): the vehicle, then what's attached; empty on
 * foot or from a mod before 0.7.0.
 * @param {import("../types.js").Cab|undefined} cab
 * @returns {import("../types.js").RigEntry[]}
 */
export function rigOf(cab) {
  return cab && cab.inVehicle && Array.isArray(cab.rig) ? cab.rig : [];
}

/**
 * The rig entry the game has selected (what G moved to), if any.
 * @param {import("../types.js").Cab|undefined} cab
 */
export const selectedInRig = (cab) => rigOf(cab).find((e) => e.selected === true);

/**
 * A tool's name without its brand in front ("TERRIA 6040"), the brand from
 * the vehicles topic's implement with the same id (any case: the game
 * writes some brands in capitals in the name).
 * @param {{id?: number, name?: string}} tool
 * @param {Vehicle|undefined} v the vehicle it hangs on
 */
export function toolModel(tool, v) {
  const name = tool.name || "";
  const brand = implementsOf(v).find((i) => i.id === tool.id)?.brand;
  if (typeof brand === "string" && brand && name.toLowerCase().startsWith(brand.toLowerCase() + " ")) {
    return name.slice(brand.length + 1);
  }
  return name;
}

/**
 * The tool an implement key acts on right now (cab.keys): null when the
 * mod says no tool's key is live, undefined when it doesn't say (a mod
 * before 0.7.0).
 * @param {import("../types.js").Cab|undefined} cab
 * @param {"lower"|"fold"|"turnOn"} key
 * @returns {import("../types.js").RigEntry|null|undefined}
 */
export function keyTool(cab, key) {
  if (!cab || !cab.inVehicle || !cab.keys || !Array.isArray(cab.rig)) return undefined;
  const id = cab.keys[key];
  // the vehicle itself only for its own fold (a combine unfolds itself)
  return cab.rig.find((e) => e.id === id && (e.depth > 0 || (key === "fold" && e.foldable === true))) ?? null;
}

/**
 * A combine and its header, wherever the header is (spec 0001 revision 4),
 * the first that matches:
 * - "front": the first tool at depth 1 not on the rear that lowers (the
 *   cutter on the feeder house);
 * - "trailer": towed on its trailer: a tool at depth 1 behind whose joint
 *   is the game's `cutterTrailer` (or whose category says header trailer)
 *   with something on its dynamic mount (the controlled vehicle's
 *   `carried`); an empty header trailer is no header;
 * - "transport": towed on its own wheels: a header (its category's kind)
 *   at depth 1 behind.
 * `towed` is what Detach unhooks then; `headerName` names the header.
 * Whether a header trailer couples by `cutterTrailer` and how a header on
 * its wheels couples are unverified (the spec's Data contract).
 * @param {import("../types.js").Cab|undefined} cab
 * @param {Vehicle|undefined} [v] the combine (the vehicles topic): its implements and carried
 * @returns {{head: RigEntry|undefined, header: RigEntry|undefined, towed: RigEntry|undefined,
 *   where: "front"|"trailer"|"transport"|undefined, headerName: string|undefined}}
 */
export function harvestRig(cab, v) {
  const rig = rigOf(cab);
  const head = rig.find((e) => e.depth === 0);
  const header = rig.find((e) => e.depth === 1 && e.side !== "rear" && e.canLower !== false && typeof e.lowered === "boolean");
  if (header) return { head, header, towed: undefined, where: "front", headerName: entryModel(header, v) };
  const behind = rig.filter((e) => e.depth === 1 && e.side !== "front");
  const category = (/** @type {RigEntry} */ e) => String(/** @type {any} */ (implementById(v, e.id))?.category ?? "").toUpperCase();
  const carried = Array.isArray(/** @type {any} */ (v)?.carried) ? /** @type {any[]} */ (/** @type {any} */ (v).carried) : [];
  const trailer = carried.length
    ? behind.find((e) => /** @type {any} */ (e).joint === "cutterTrailer" || /CUTTERTRAILER|HEADERTRAILER/.test(category(e)))
    : undefined;
  if (trailer) return { head, header: undefined, towed: trailer, where: "trailer", headerName: carried[0]?.name || undefined };
  const wheels = behind.find((e) => /CUTTER|HEADER/.test(category(e)) && !/TRAILER/.test(category(e)));
  if (wheels) return { head, header: undefined, towed: wheels, where: "transport", headerName: entryModel(wheels, v) };
  return { head, header: undefined, towed: undefined, where: undefined, headerName: undefined };
}

/**
 * A moving fold's label: which way it goes by the mod's direction (specs/0011:
 * getIsUnfolded turns false as soon as the fold starts), else a guess from
 * where it was.
 * @param {{unfolded?: boolean|null, foldDirection?: "folding"|"unfolding"}} i
 */
export const foldingText = (i) =>
  (i.foldDirection ? i.foldDirection === "folding" : i.unfolded === true) ? "Folding…" : "Unfolding…";

/** The rig entry with this id. @param {import("../types.js").Cab|undefined} cab @param {number|undefined} id */
export const rigEntry = (cab, id) => (id === undefined ? undefined : rigOf(cab).find((e) => e.id === id));

/** The vehicles topic's implement with this id. @param {Vehicle|undefined} v @param {number|undefined} id */
export const implementById = (v, id) => (id === undefined ? undefined : implementsOf(v).find((i) => i.id === id));

/**
 * The rig left to right, as you'd see it driving to the right (the
 * Implement screen's rig band): rear tools, the farthest first, the
 * vehicle, then front tools; a tool on a tool sits next to its parent,
 * farther out. A tool without a side counts as rear (a trailer).
 * @param {import("../types.js").RigEntry[]} rig
 * @returns {import("../types.js").RigEntry[]}
 */
export function drivingOrder(rig) {
  const tools = rig.filter((e) => e.depth > 0);
  return [...tools.filter((e) => e.side !== "front").reverse(), ...rig.filter((e) => e.depth === 0),
    ...tools.filter((e) => e.side === "front")];
}

/**
 * A rig entry's name without its brand: the vehicle's as its card shows it,
 * a tool's by toolModel.
 * @param {import("../types.js").RigEntry} entry
 * @param {Vehicle|undefined} v the controlled vehicle
 */
export const entryModel = (entry, v) => (entry.depth === 0 ? modelName(v) : toolModel(entry, v));

/**
 * The tool an Implement screen key acts on (cab.keys: the pipe, unloading,
 * the cover), at any depth (a combine's own pipe), among the entries `has`
 * accepts; else the first such entry, with live false (the key isn't live
 * now, or the mod doesn't say).
 * @param {import("../types.js").Cab|undefined} cab
 * @param {string} key
 * @param {(e: import("../types.js").RigEntry) => boolean} has
 * @returns {{tool: import("../types.js").RigEntry|undefined, live: boolean}}
 */
export function liveTool(cab, key, has) {
  const rig = rigOf(cab);
  const id = /** @type {any} */ (cab?.keys)?.[key];
  const keyed = id === undefined ? undefined : rig.find((e) => e.id === id && has(e));
  return { tool: keyed || rig.find(has), live: keyed !== undefined };
}

// a front loader and its tools by joint type name (mod 0.8.5), shop
// category or type name; a loader wagon is a trailer
const LOADER_JOINT = /frontloader|wheelloader|telehandler|teleloader|skidsteer|loaderfork|bigbag/i;
const LOADER_CATEGORY = /LOADER|SKIDSTEER|TELEHANDLER|FORKLIFT/;
const LOADER_TYPE = /frontloader|shovel|dynamicmount|fork|bigbag|balegrab/i;

/**
 * A front loader or one of its tools (bucket, forks, hook): the game has
 * no lowered or raised for them, so the dashboard never shows one
 * (Vincent, 2026-10-26, specs/0002).
 * @param {{joint?: string, category?: string, typeName?: string}|undefined} entry the cab's rig entry
 * @param {{category?: string, typeName?: string}|undefined} [impl] the vehicles topic's implement
 */
export function isLoaderGear(entry, impl) {
  const joint = /** @type {any} */ (entry)?.joint;
  if (typeof joint === "string" && LOADER_JOINT.test(joint)) return true;
  return [impl, entry].some((x) => {
    const cat = typeof x?.category === "string" ? x.category.toUpperCase() : "";
    return (LOADER_CATEGORY.test(cat) && !/LOADERWAGON/.test(cat)) || LOADER_TYPE.test(x?.typeName || "");
  });
}

/**
 * Whether a tool works now (specs/0013 revision 3), for the trail and
 * Area: everything it has says so. On if it turns on, lowered if it lowers
 * (the game reads a tool on a joint that doesn't lower as lowered, so
 * lowered means nothing without Lower); one with neither, by its turnedOn.
 * Loader gear never. Without the cab's entry, lowered or on, as before.
 * @param {import("../types.js").RigEntry|undefined} entry the cab's rig entry
 * @param {Implement|undefined} impl the vehicles topic's implement
 */
export function isWorking(entry, impl) {
  if (isLoaderGear(entry, impl)) return false;
  if (!entry || !Array.isArray(entry.can)) return !!(impl?.lowered || impl?.turnedOn);
  const lowers = entry.can.includes("lower"), turns = entry.can.includes("turnOn");
  if (!lowers && !turns) return entry.turnedOn === true;
  return (!lowers || entry.lowered === true) && (!turns || entry.turnedOn === true);
}

/**
 * The bands a working tool covers across the rig (specs/0013 revision 3),
 * each {w: metres wide, o: its middle, metres right of the track}:
 * - what Precision Farming's nozzles spray (spraySpans, revision 4), none
 *   when none sprays;
 * - with sections (a sprayer's width), the sections that are on, across
 *   its working width (specs/0011);
 * - else its work areas (workSpans), those that touch or overlap as one: a
 *   butterfly mower's two wings;
 * - else its working width on the track (a mod before 0.14.0);
 * - none without a width.
 * @param {Implement|undefined} impl
 * @param {import("../types.js").RigEntry|undefined} entry
 * @returns {{w: number, o: number}[]}
 */
export function bandsOf(impl, entry) {
  const width = typeof impl?.workWidth === "number" && impl.workWidth > 0 ? impl.workWidth : undefined;
  if (Array.isArray(impl?.spraySpans)) return spanBands(impl.spraySpans);
  const w = /** @type {any} */ (entry)?.width;
  if (w && width && widthSegments(w).length) return [sectionBand(w, width)];
  const bands = spanBands(impl?.workSpans);
  if (bands.length) return bands;
  return width ? [{ w: width, o: 0 }] : [];
}

/**
 * Spans across the rig ([from, to] metres right of its centre line) as
 * bands, those that touch or overlap as one.
 * @param {unknown} list
 * @returns {{w: number, o: number}[]}
 */
function spanBands(list) {
  const spans = (Array.isArray(list) ? list : [])
    .filter((p) => Array.isArray(p) && typeof p[0] === "number" && typeof p[1] === "number" && p[1] > p[0])
    .map((p) => [p[0], p[1]])
    .sort((a, b) => a[0] - b[0]);
  /** @type {number[][]} */
  const merged = [];
  for (const p of spans) {
    const last = merged[merged.length - 1];
    if (last && p[0] <= last[1] + 1e-6) last[1] = Math.max(last[1], p[1]);
    else merged.push(p);
  }
  return merged.map(([from, to]) => ({ w: to - from, o: (from + to) / 2 }));
}

/**
 * The boom's sections, left to right as widthSegments: while the tool is
 * on and Precision Farming says what its nozzles spray (spraySpans), a
 * section is lit when they cover a quarter of it (its metres from the
 * game's section widths, else the working width split evenly, the boom
 * centred on the rig); otherwise the sections set by hand (specs/0013
 * revision 4).
 * @param {import("../types.js").RigEntry|undefined} entry with its width
 * @param {Implement|undefined} impl
 * @returns {boolean[]}
 */
export function sectionsSpraying(entry, impl) {
  const w = /** @type {any} */ (entry)?.width;
  if (!w) return [];
  const manual = widthSegments(w);
  const spans = impl?.spraySpans;
  if (/** @type {any} */ (entry).turnedOn !== true || !Array.isArray(spans)) return manual;
  const all = typeof impl?.workWidth === "number" && impl.workWidth > 0 ? impl.workWidth : undefined;
  const metres = widthMetres(w) ? /** @type {number[]} */ (w.sections) : all ? manual.map(() => all / manual.length) : undefined;
  if (!metres) return manual;
  let from = -metres.reduce((a, b) => a + b, 0) / 2;
  return metres.map((m) => {
    const a = from, b = from + m;
    from = b;
    const cover = spans.reduce((sum, p) => (Array.isArray(p) && typeof p[0] === "number" && typeof p[1] === "number"
      ? sum + Math.max(0, Math.min(b, p[1]) - Math.max(a, p[0])) : sum), 0);
    return m > 0 && cover >= m / 4;
  });
}

/**
 * A sprayer's band: the sections that are on, how wide and how far its
 * middle sits right of the track; the whole working width when none says.
 * @param {import("../types.js").RigWidth} w
 * @param {number} workWidth metres
 * @returns {{w: number, o: number}}
 */
export function sectionBand(w, workWidth) {
  const on = widthSegments(w);
  if (!on.length) return { w: workWidth, o: 0 };
  const metres = widthMetres(w) ? /** @type {number[]} */ (w.sections) : on.map(() => workWidth / on.length);
  const all = metres.reduce((a, b) => a + b, 0);
  const first = on.indexOf(true);
  const last = on.lastIndexOf(true);
  if (first < 0) return { w: 0, o: 0 };
  const from = metres.slice(0, first).reduce((a, b) => a + b, 0);
  const to = metres.slice(0, last + 1).reduce((a, b) => a + b, 0);
  return { w: to - from, o: (from + to) / 2 - all / 2 };
}

/**
 * Whether your farm owns the field's farmland (fields' farmlandId, the
 * farmlands topic's farmId), or it carries one of your running contracts
 * (specs/0018): the field panel and the trail only take those (specs/0013
 * revision 3).
 * @param {StoreLike} store
 * @param {number|undefined} fieldId
 */
export function isOwnField(store, fieldId) {
  if (fieldId === undefined) return false;
  // a contract's field is never yours (the game offers none on owned land),
  // but it's yours to work while you hold the contract (specs/0018)
  const contracts = store.get("contracts")?.items;
  if (Array.isArray(contracts) && contracts.some((/** @type {any} */ c) => c?.mine === true && c.fieldId === fieldId
    && (c.status === "running" || c.status === "preparing"))) return true;
  const field = (store.get("fields")?.fields || []).find((/** @type {any} */ f) => f?.id === fieldId);
  if (typeof field?.farmlandId !== "number") return false;
  const land = (store.get("farmlands")?.farmlands || []).find((/** @type {any} */ l) => l?.id === field.farmlandId);
  return typeof land?.farmId === "number" && land.farmId !== 0 && land.farmId === myFarmId(store);
}

/**
 * The field of yours whose outline holds the point, or undefined.
 * @param {StoreLike} store
 * @param {number} x @param {number} z world metres
 */
export function ownFieldAt(store, x, z) {
  const outline = fieldAt(store, x, z);
  return outline && isOwnField(store, outline.id) ? outline : undefined;
}

/**
 * Whether a rig entry lowers and raises: a tool the game lets lower, not
 * loader gear.
 * @param {import("../types.js").RigEntry} e
 * @param {Vehicle|undefined} v
 */
export const lowersInRig = (e, v) => e.depth > 0 && e.canLower !== false && typeof e.lowered === "boolean" &&
  !isLoaderGear(e, implementById(v, e.id));

// --- the Vehicle page's cards (specs/0003) ---------------------------------

/**
 * The rig the Vehicle page shows: the cab's, or (a mod before 0.7.0) the
 * vehicle and its implements, none of them selectable.
 * @param {Vehicle|undefined} v
 * @param {import("../types.js").Cab|undefined} cab
 * @returns {import("../types.js").RigEntry[]}
 */
export function screenRig(v, cab) {
  const rig = rigOf(cab);
  if (rig.length || !v) return rig;
  return [{ id: /** @type {any} */ (v.id), name: v.name, depth: 0 },
    ...implementsOf(v).map((i) => ({ ...i, depth: i.depth || 1 }))];
}

/**
 * A card's buttons come from these, in this order (mod 0.13.0's `can`,
 * specs/0012): each in its row's order whatever the tool.
 */
export const CAPABILITIES = ["lower", "fold", "turnOn", "unload", "tip", "tipSide", "cover", "pipe", "rotate",
  "createFields", "autoDrop", "bales", "doubledRate", "sprayRate", "width", "detach"];

/**
 * The capabilities with a button: our fixed list, one per action (specs/0012,
 * rule 4). One a newer mod sends that isn't here has none. The width's
 * four buttons have their own row (specs/0011).
 */
export const BUTTON_CAPABILITIES = CAPABILITIES;

/**
 * Under a card's More, collapsed (specs/0012): the plow's Rotate and Create
 * fields, the baler's Automatic drop and Reset bale count, Doubled rate,
 * and Precision Farming's Application rate (one row: Rate −, Auto, Rate +).
 */
export const MORE_CAPABILITIES = ["rotate", "createFields", "autoDrop", "bales", "doubledRate", "sprayRate"];

/** What a rig member's card has buttons for. @param {import("../types.js").RigEntry} e */
export const buttonCapsOf = (e) => canOf(e).filter((c) => BUTTON_CAPABILITIES.includes(c));

/** How many things are under a card's More ("More · 2"). @param {import("../types.js").RigEntry} e */
export const moreCount = (e) => buttonCapsOf(e).filter((c) => MORE_CAPABILITIES.includes(c)).length;

/**
 * What a rig member can do: the mod's `can`, read from the game's parts
 * (mod 0.8.7); from an older mod, what its fields show.
 * @param {import("../types.js").RigEntry} e
 * @returns {string[]}
 */
export function canOf(e) {
  if (Array.isArray(e.can)) return e.can.filter((c) => typeof c === "string");
  const out = [];
  if (e.depth > 0 && e.canLower !== false && typeof e.lowered === "boolean") out.push("lower");
  if (e.foldable) out.push("fold");
  if (e.canTurnOn) out.push("turnOn");
  if (e.trailer && typeof e.discharging === "boolean") out.push("tip");
  if (e.cover) out.push("cover");
  if (e.pipe) out.push("pipe");
  if (e.depth > 0) out.push("detach");
  return out;
}

/**
 * A sprayer's sections, left to right as seen from the cab (specs/0011):
 * each true while on. A side's outer sections go off first; the middle one
 * is always on.
 * @param {import("../types.js").RigWidth} w
 * @returns {boolean[]}
 */
export function widthSegments(w) {
  const left = Array.from({ length: w.leftMax }, (_, i) => i >= w.leftMax - w.left);
  const right = Array.from({ length: w.rightMax }, (_, i) => i < w.right);
  return [...left, ...(w.center ? [true] : []), ...right];
}

/**
 * The metres in use and in all, from the game's section widths (one for
 * each, left to right); undefined without them: never an estimate.
 * @param {import("../types.js").RigWidth} w
 * @returns {{used: number, all: number}|undefined}
 */
export function widthMetres(w) {
  const on = widthSegments(w);
  if (!Array.isArray(w.sections) || w.sections.length !== on.length) return undefined;
  if (!w.sections.every((m) => typeof m === "number" && m >= 0)) return undefined;
  return { used: w.sections.reduce((sum, m, i) => sum + (on[i] ? m : 0), 0), all: w.sections.reduce((a, b) => a + b, 0) };
}

/** The ids of what's mounted on the loader's forks or hook (mod 0.8.5). @param {Vehicle|undefined} v */
const carriedIds = (v) => new Set((Array.isArray(/** @type {any} */ (v)?.carried) ? /** @type {any} */ (v).carried : [])
  .map((/** @type {any} */ c) => c?.id));

/**
 * A working thing gets a card: a rig member, the vehicle too, that can do
 * more than lower and detach, or has tanks on the HUD. Loader gear and a
 * carried bag or pallet never do: they're the Loader page's.
 * @param {import("../types.js").RigEntry} e
 * @param {Vehicle|undefined} v
 */
export function isWorkingThing(e, v) {
  // a tractor is never one of the cards, whatever its parts say (live,
  // 0.12.2: the ARION 410 had a card for a faded Turn on); a self-propelled
  // sprayer ("sprayers") or the truck are
  if (e.depth === 0 && namedKind(v) === "tractor") return false;
  const impl = e.depth === 0 ? undefined : implementById(v, e.id);
  if (e.depth > 0 && (isLoaderGear(e, impl) || carriedIds(v).has(e.id))) return false;
  if (canOf(e).some((c) => c !== "lower" && c !== "detach")) return true;
  return fillsOf(/** @type {any} */ (e.depth === 0 ? v : impl)).length > 0;
}

/**
 * The cards, from the front of the rig to the back: the strip's driving
 * order read from its right, so the trailer on the tractor sits above the
 * one behind it, a front mower above the rear one (spec 0013 revision 5).
 * @param {Vehicle|undefined} v
 * @param {import("../types.js").Cab|undefined} cab
 */
export const cardsOf = (v, cab) => drivingOrder(screenRig(v, cab)).filter((e) => isWorkingThing(e, v)).reverse();

/**
 * Also attached: each tool with no card, in driving order; a carried bag
 * or pallet is a load, never a tool.
 * @param {Vehicle|undefined} v
 * @param {import("../types.js").Cab|undefined} cab
 */
export const alsoAttached = (v, cab) => drivingOrder(screenRig(v, cab))
  .filter((e) => e.depth > 0 && !isWorkingThing(e, v) && !carriedIds(v).has(e.id));

/**
 * One button of the All row: its command, lit while every one of them is
 * on, labelled with what a tap does.
 * @typedef {{cap: string, action: string, value?: number, label: string, on: boolean, unavailable?: boolean,
 *   note?: string, moving?: boolean}} AllAction
 */

/**
 * The All row: a button for each capability two or more cards share, each
 * asking for the state its label names (value 1: folded, lowered, on,
 * tipping, open; specs/0008). Fold, lower and turn on all are the game's
 * own keys where they give that state; tip and cover all act on each in
 * turn. Turn on all waits while one of them is folded. The rig's tools'
 * buttons decide them, so they don't come and go while the rig is the same
 * (specs/0012).
 * @param {import("../types.js").RigEntry[]} cards
 * @returns {AllAction[]}
 */
export function allActions(cards) {
  /** @type {AllAction[]} */
  const out = [];
  /** @param {string} cap @param {(list: import("../types.js").RigEntry[]) => Omit<AllAction, "cap">} make */
  const add = (cap, make) => {
    const list = cards.filter((e) => buttonCapsOf(e).includes(cap));
    if (list.length >= 2) out.push({ cap, ...make(list) });
  };
  add("fold", (list) => {
    const on = list.every((e) => e.unfolded === true);
    // none the game lets fold (the engine off: live 0.8.8), with its words;
    // a lowered one doesn't count: Fold all raises it first
    const blocked = list.every((e) => e.canNow?.fold === false && e.lowered !== true);
    // the game's key folds while one is unfolded (spike 0.0.5, revision 2)
    const folds = list.some((e) => e.unfolded === true);
    return { action: "implement.foldAll", value: folds ? 1 : 0, on, label: folds ? "Fold all" : "Unfold all",
      moving: list.some((e) => e.foldMoving),
      unavailable: blocked || undefined, note: blocked ? list[0].whyNot?.fold || "Not now" : undefined };
  });
  add("lower", (list) => {
    const on = list.every((e) => e.lowered === true);
    // none the game lets lower or raise (the engine off: live 0.8.9)
    const blocked = list.every((e) => e.canNow?.lower === false);
    return { action: "implement.lowerAll", value: on ? 0 : 1, on, label: on ? "Raise all" : "Lower all",
      unavailable: blocked || undefined, note: blocked ? list[0].whyNot?.lower || "Not now" : undefined };
  });
  add("turnOn", (list) => {
    const on = list.every((e) => e.turnedOn === true);
    const folded = !on && list.some((e) => canOf(e).includes("fold") && e.unfolded === false);
    return { action: "implement.turnOnAll", value: on ? 0 : 1, on, label: on ? "Turn off all" : "Turn on all",
      unavailable: folded,
      note: folded ? "Unfold first" : undefined };
  });
  add("tip", (list) => {
    const on = list.every((e) => e.discharging === true);
    // none the game lets tip (the engine off: specs/0015)
    const blocked = !on && list.every((e) => e.canNow?.tip === false);
    return { action: "implement.tipAll", value: on ? 0 : 1, on, label: on ? "Stop all" : "Tip all",
      unavailable: blocked || undefined, note: blocked ? list[0].whyNot?.tip || "Not now" : undefined };
  });
  // value 1: open; lit while all are open, as each card's Cover
  add("cover", (list) => {
    const on = list.every((e) => e.cover?.open === true);
    return { action: "implement.coverAll", value: on ? 0 : 1, on, label: on ? "Cover all" : "Uncover all" };
  });
  return out;
}

// what a working tool does, by its shop category; first match wins
const JOBS = /** @type {[RegExp, string][]} */ ([
  [/FORAGEHARVESTER/, "Chopping"], [/PLOW/, "Ploughing"], [/CULTIVATOR/, "Cultivating"],
  [/DISCHARROW|POWERHARROW/, "Harrowing"], [/SUBSOILER/, "Subsoiling"], [/MULCHER/, "Mulching"],
  [/SPADER/, "Digging"], [/STONEPICKER/, "Picking stones"], [/PLANT/, "Planting"], [/SEEDER|SOWING/, "Seeding"],
  [/SPRAYER/, "Spraying"], [/SPREADER|SLURRY/, "Spreading"], [/WEEDER/, "Weeding"], [/ROLLER/, "Rolling"],
  [/HARVESTER|CUTTER|HEADER|COMBINE/, "Harvesting"], [/MOWER/, "Mowing"], [/TEDDER/, "Tedding"],
  [/WINDROWER/, "Raking"], [/LOADERWAGON/, "Loading"], [/BALEWRAPPER/, "Wrapping"], [/BALER/, "Baling"],
]);

/** "Seeding" for a seeder, from its shop category. @param {{category?: string}|undefined} tool */
export function jobVerb(tool) {
  const name = typeof tool?.category === "string" ? tool.category.toUpperCase() : "";
  return name ? JOBS.find(([re]) => re.test(name))?.[1] : undefined;
}

/**
 * The job in words, for the Implement screen's rig band: an AI worker's
 * job, "Tipping" or "Unloading" while something discharges, the working
 * tool's job ("Seeding", "Harvesting · Wheat"), else what the vehicle does
 * (activity: Driving, Standing, Parked).
 * @param {Vehicle|undefined} v
 * @param {import("../types.js").Cab|undefined} cab
 * @returns {{text: string, icon: string}}
 */
export function rigJob(v, cab) {
  if (!v) return { text: "On foot", icon: "position" };
  if (v.isAI) return { text: aiJobText(v) || "AI worker", icon: "aiWorker" };
  const rig = rigOf(cab);
  const out = rig.find((e) => e.discharging === true);
  if (out) return { text: out.trailer ? "Tipping" : "Unloading", icon: "unload" };
  const impls = implementsOf(v);
  // turned on first (a seeder sowing), then lowered (a cultivator at work)
  const state = (/** @type {Implement} */ i) => rigEntry(cab, i.id) || i;
  const working = impls.find((i) => state(i).turnedOn) ||
    impls.find((i) => state(i).lowered && /** @type {any} */ (state(i)).canLower !== false &&
      !isLoaderGear(rigEntry(cab, i.id), i));
  const head = rig.find((e) => e.depth === 0);
  const tool = working || (head?.turnedOn ? v : undefined);
  if (tool) {
    const verb = jobVerb(tool) || (tool === v ? "Harvesting" : undefined) || "Working";
    const crop = verb === "Harvesting" ? cropTitle(v, /** @type {Implement} */ (tool)) : undefined;
    return { text: crop ? `${verb} · ${crop}` : verb, icon: "implementOn" };
  }
  const what = activity(v);
  return { text: what.text, icon: what.icon };
}

/**
 * What a combine harvests: the crop the mod names, else the grain tank's fill.
 * @param {Vehicle|undefined} v
 * @param {Implement} [tool]
 */
export function cropTitle(v, tool) {
  for (const src of [tool, v]) {
    const crop = /** @type {any} */ (src)?.crop;
    if (crop && (crop.title || crop.name)) return crop.title || fillName({ level: 1, capacity: 1, fillType: crop.name });
  }
  const fill = fillsOf(v).find((f) => f.level > 0);
  return fill ? fillName(fill) : undefined;
}

/**
 * The vehicle's light switches, undefined for a vehicle without lights.
 * @param {Vehicle|undefined} v
 * @returns {{on?: boolean, high?: boolean, left?: boolean, right?: boolean, hazard?: boolean, beacon?: boolean}|undefined}
 */
export function lightsOf(v) {
  return v && v.lights && typeof v.lights === "object" ? v.lights : undefined;
}

// when a value turns into an alert; fuel's warn level also colours its meter
export const LIMITS = { fuelWarn: 15, fuelAlarm: 5, tempWarn: 100, tempAlarm: 110, wearWarn: 80, defWarn: 10, defAlarm: 3 };

/** @param {number|undefined} pct @returns {"warn"|"alarm"|undefined} */
export function fuelLevel(pct) {
  if (pct === undefined) return undefined;
  return pct < LIMITS.fuelAlarm ? "alarm" : pct < LIMITS.fuelWarn ? "warn" : undefined;
}

/** @param {number|undefined} pct @returns {"warn"|"alarm"|undefined} */
export function defLevel(pct) {
  if (pct === undefined) return undefined;
  return pct < LIMITS.defAlarm ? "alarm" : pct < LIMITS.defWarn ? "warn" : undefined;
}

/**
 * What needs the driver's attention, worst first.
 * @param {Vehicle|undefined} v
 * @param {import("./units.js").Units} [units] for the engine's temperature
 * @returns {{id: string, level: "warn"|"alarm", text: string, icon: string}[]}
 */
export function alerts(v, units = METRIC) {
  /** @type {{id: string, level: "warn"|"alarm", text: string, icon: string}[]} */
  const out = [];
  const fuel = fuelPct(v);
  const fuelAt = fuelLevel(fuel);
  if (fuelAt) out.push({ id: "fuel", level: fuelAt, text: `Fuel ${Math.round(/** @type {number} */ (fuel))}%`, icon: "diesel" });
  const def = defPct(v);
  const defAt = defLevel(def);
  if (defAt) out.push({ id: "def", level: defAt, text: `DEF ${Math.round(/** @type {number} */ (def))}%`, icon: "def" });
  const temp = engineTemp(v);
  if (temp !== undefined && temp >= LIMITS.tempWarn) {
    const shown = Math.round(tempValue(temp, units));
    out.push({ id: "temp", level: temp >= LIMITS.tempAlarm ? "alarm" : "warn", text: `Engine ${shown}${tempUnit(units)}`, icon: "engineTemp" });
  }
  const wear = wearPct(v);
  if (wear !== undefined && wear >= LIMITS.wearWarn) {
    out.push({ id: "wear", level: "warn", text: `Wear ${Math.round(wear)}%`, icon: "wear" });
  }
  return out.sort((a, b) => (a.level === b.level ? 0 : a.level === "alarm" ? -1 : 1));
}

// --- the field under the rig (specs/0013) -----------------------------------

/**
 * Whether a field's outline holds the point (even-odd rule).
 * @param {number[]} points [x1, z1, x2, z2, ...] in world metres
 * @param {number} x @param {number} z
 */
export function insideOutline(points, x, z) {
  let inside = false;
  const n = points.length - (points.length % 2);
  for (let i = 0, j = n - 2; i < n; j = i, i += 2) {
    const xi = points[i], zi = points[i + 1], xj = points[j], zj = points[j + 1];
    if ((zi > z) !== (zj > z) && x < ((xj - xi) * (z - zi)) / (zj - zi) + xi) inside = !inside;
  }
  return inside;
}

/** @type {WeakMap<object, {outline: import("../types.js").FieldOutline, box: number[]}[]>} each topic's outlines with their bounds */
const outlineBoxes = new WeakMap();

/**
 * An outline's bounds, [minX, minZ, maxX, maxZ].
 * @param {number[]} points
 */
export function outlineBounds(points) {
  const box = [Infinity, Infinity, -Infinity, -Infinity];
  for (let i = 0; i + 1 < points.length; i += 2) {
    box[0] = Math.min(box[0], points[i]);
    box[1] = Math.min(box[1], points[i + 1]);
    box[2] = Math.max(box[2], points[i]);
    box[3] = Math.max(box[3], points[i + 1]);
  }
  return box;
}

/**
 * The field whose outline (field_outlines) holds the point, or undefined.
 * @param {StoreLike} store
 * @param {number} x @param {number} z world metres
 * @returns {import("../types.js").FieldOutline|undefined}
 */
export function fieldAt(store, x, z) {
  const topic = store.get("field_outlines");
  if (!topic || !Array.isArray(topic.fields) || typeof x !== "number" || typeof z !== "number") return undefined;
  let boxes = outlineBoxes.get(topic);
  if (!boxes) {
    boxes = topic.fields.filter((/** @type {any} */ f) => f && Array.isArray(f.points) && f.points.length >= 6)
      .map((/** @type {import("../types.js").FieldOutline} */ outline) => ({ outline, box: outlineBounds(outline.points) }));
    outlineBoxes.set(topic, boxes);
  }
  return boxes.find(({ outline, box }) => x >= box[0] && x <= box[2] && z >= box[1] && z <= box[3]
    && insideOutline(outline.points, x, z))?.outline;
}

/**
 * In-game time of day, "HH:MM".
 * @param {any} env
 * @returns {string|undefined}
 */
export function clock(env) {
  const mins = env?.dayTimeMinutes;
  if (typeof mins !== "number") return undefined;
  return `${String(Math.floor(mins / 60) % 24).padStart(2, "0")}:${String(mins % 60).padStart(2, "0")}`;
}

/** @param {any} env @returns {string|undefined} */
export function weatherName(env) {
  const current = env?.weather?.current;
  if (typeof current === "number") return WEATHER_NAMES[current];
  return current || undefined;
}

export const SEASON_NAMES = ["Spring", "Summer", "Autumn", "Winter"];

/**
 * The season as the game's calendar shows it: from the month (1 = January),
 * March to May spring, June to August summer, September to November autumn,
 * December to February winter. Without a month, environment.currentSeason,
 * which reads one season ahead as 0-based (August showed "Autumn" live), so
 * it's taken as 1-based.
 * @param {any} env @returns {string|undefined}
 */
export function seasonName(env) {
  if (typeof env?.month === "number" && env.month >= 1 && env.month <= 12) {
    return SEASON_NAMES[Math.floor((env.month + 9) % 12 / 3)];
  }
  return typeof env?.season === "number" ? SEASON_NAMES[env.season - 1] : undefined;
}

/** @param {any} env @returns {[number, number]|undefined} today's min and max, °C */
export function temperatureRange(env) {
  const w = env?.weather || {};
  return typeof w.tempMin === "number" ? [w.tempMin, w.tempMax] : undefined;
}

/**
 * The farm's balance.
 * @param {any} env
 * @param {number} farmId the viewer's farm (myFarmId)
 * @returns {number|undefined}
 */
export function money(env, farmId) {
  const value = env?.money && env.money[String(farmId)];
  return typeof value === "number" ? value : undefined;
}

/** @param {StoreLike} store */
export const farmMoney = (store) => money(store.get("env"), myFarmId(store));

/**
 * The connection pill: text and kind (the CSS class).
 * @param {{backend?: boolean}|undefined} conn
 * @param {number} sinceLastTopic ms since the last topic data
 * @param {number} staleMs
 * @returns {{text: string, kind: "connected"|"waiting"|"disconnected"}}
 */
export function connectionStatus(conn, sinceLastTopic, staleMs) {
  const c = conn || {};
  if (!c.backend) return { text: "backend offline", kind: "disconnected" };
  if (sinceLastTopic > staleMs) return { text: "waiting for game", kind: "waiting" };
  return { text: "live", kind: "connected" };
}
