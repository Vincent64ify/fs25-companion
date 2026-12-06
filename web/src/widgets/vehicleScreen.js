// @ts-check
// The Vehicle and Loader screens (specs/0002-vehicle-screen.md; look in
// docs/THEMES.md, The Vehicle tab): the Vehicle tab's pages for yard work
// with a loader (Loader) and for everything else (Vehicle, its tools'
// cards in vehicleTools.js, specs/0003); hasLoader picks between them.
// - rigStrip: every vehicle in the rig as a tile in driving order (the
//   model alone), joined by links that name the coupling, on the ground
//   (specs/0013: the band's job and numbers went to the bottom bar). The
//   game's selected tool shows here only, where you are; a tap on a tile
//   selects that tool in game and the page stays.
// - loadCard: what's on the loader, its tool and Detach; without a loader,
//   every tank in the rig.
// - targetCard: the vehicle nearby that takes what you carry (the mod picks
//   it): its fill line, how many more loads it takes, and its tanks or the
//   load's distribution (revision 3, A · Passes).
// - sessionStrip and sessionLog: the session's tally (createTally) and its
//   log, a panel by target.
// Data: the vehicles topic's controlled vehicle (carried and target since
// mod 0.8.5; target.tanks and target.surface since mod 0.25.0), the cab's
// rig (joint, canNow) and the env topic's game time.

import {
  cabOf, controlledVehicle, drivingOrder, entryModel, fillMax, fillName, fillPct, fillStop, fillsOf, implementById,
  implementsOf, kindLabel, lowersInRig, screenRig, vehicleKind,
} from "../data/selectors.js";
import { unitsOf } from "../data/units.js";
import { sendCommand } from "../connection.js";
import { tileState } from "./vehicleTools.js";
import { fillMeter, maxBadge } from "./implements.js";
import { createControl } from "../ui/control.js";
import { fmt, h } from "../ui/dom.js";
import { icon } from "../ui/icons.js";

/** @typedef {import("../types.js").RigEntry} RigEntry */
/** @typedef {import("../types.js").Vehicle} Vehicle */
/** @typedef {import("../data/selectors.js").Fill} Fill */
/** @typedef {import("../data/selectors.js").Implement} Implement */
/** @typedef {import("../data/units.js").Units} Units */
/** @typedef {(action: string, value?: number) => Promise<import("../commands.js").CommandResult>} Send */
/**
 * A pallet or bigbag on the forks or a hook (mod 0.8.5).
 * @typedef {{id?: number, name?: string, pallet?: boolean, bigBag?: boolean, fills?: Fill[]}} Carried
 */
/** @typedef {"bucket"|"bag"|"pallet"} LoadKind */
/**
 * One thing on the loader: a bucket's load, a bag or a pallet.
 * @typedef {{name: string, fillType?: string, title: string, litres: number, tonnes?: number, capacity?: number,
 *   massPerLiter?: number, kind: LoadKind}} LoadLine
 */

// a bucket counts a load from over this full (%) to under the next
const LOAD_FULL_PCT = 50;
const LOAD_EMPTY_PCT = 5;
const FT_PER_M = 3.28084;

// a loader's tool by shop category ("frontLoaderTools")
const LOADER_RE = /LOADER|TELEHANDLER|SKIDSTEER|FORKLIFT/;
// a loader's tool by type name: a bucket (shovel), forks and hooks
// (dynamic mounts), a bigbag lifter, a bale grab
const TOOL_TYPE_RE = /shovel|dynamicmount|fork|bigbag|balegrab/i;

const cat = (/** @type {{category?: string}|undefined} */ x) => (typeof x?.category === "string" ? x.category.toUpperCase() : "");

/** A loader's tool: a bucket, forks, a hook. @param {Implement} i */
export const isLoaderTool = (i) => TOOL_TYPE_RE.test(i.typeName || "") || (LOADER_RE.test(cat(i)) && /TOOL/.test(cat(i)));

/** The pallets and bigbags on the loader. @param {Vehicle|undefined} v @returns {Carried[]} */
export function carriedOf(v) {
  const list = /** @type {any} */ (v)?.carried;
  return Array.isArray(list) ? list.filter((c) => c && typeof c === "object") : [];
}

/**
 * Whether it's the Loader page's (specs/0002 revision 2): the vehicle is a
 * loader machine (a wheel loader, telehandler, skid steer or forklift, by
 * its shop category, else its type name), or a loader's tool is in the rig
 * (a bucket, forks, a hook or bigbag lifter, a bale grab), or something
 * hangs on it. A front loader with no tool isn't: it stays on while you
 * pull a trailer. A combine never is: a header trailer holds its header
 * on a dynamic mount, as forks hold a pallet.
 * @param {Vehicle|undefined} v
 */
export function hasLoader(v) {
  if (!v || vehicleKind(v) === "harvester") return false;
  return vehicleKind(v) === "loader" || carriedOf(v).length > 0 || loaderTools(v).length > 0;
}

/** The loader's tool: the last one in the rig (a bucket on a loader). @param {Vehicle|undefined} v */
export const loaderTool = (v) => loaderTools(v).pop();

/**
 * The rig's loader tools; a carried bag or pallet hanging in the rig (on a
 * bigbag lifter) is the load, never a tool.
 * @param {Vehicle|undefined} v
 */
function loaderTools(v) {
  const carried = new Set(carriedOf(v).map((c) => c.id));
  return implementsOf(v).filter((i) => isLoaderTool(i) && !carried.has(i.id));
}

/** "Bucket", "Forks", else the shop's category. @param {Implement} tool */
export function toolKind(tool) {
  const type = tool.typeName || "";
  if (/shovel/i.test(type)) return "Bucket";
  if (/dynamicmount|fork/i.test(type)) return "Forks";
  return kindLabel(tool) || "Tool";
}

/** The first unit with something in it, else the first. @param {Fill[]} fills */
const loadedFill = (fills) => fills.find((f) => f.level > 0) || fills[0];

/**
 * What's on the loader, one line each: a pallet's or bigbag's content
 * ("Seeds pallet"), else what's in the bucket ("Potatoes"); none when empty.
 * @param {Vehicle|undefined} v
 * @returns {LoadLine[]}
 */
export function loadLines(v) {
  const carried = carriedOf(v);
  if (carried.length) {
    return carried.map((c) => {
      const fills = fillsOf(/** @type {any} */ (c));
      const fill = loadedFill(fills);
      const title = fill && fill.level > 0 ? fillName(fill) : c.name || "Load";
      const kind = c.bigBag ? "bigbag" : c.pallet ? "pallet" : "";
      const litres = fills.reduce((sum, f) => sum + (f.level || 0), 0);
      const masses = fills.filter((f) => f.level > 0).map((f) => /** @type {any} */ (f).massPerLiter);
      const tonnes = masses.length && masses.every((m) => typeof m === "number")
        ? fills.reduce((sum, f) => sum + (f.level > 0 ? f.level * /** @type {any} */ (f).massPerLiter : 0), 0) : undefined;
      const capacity = fills.reduce((sum, f) => sum + (f.capacity || 0), 0);
      return { name: kind ? `${title} ${kind}` : title, fillType: fill?.fillType, title, litres, tonnes,
        capacity: capacity > 0 ? capacity : undefined, massPerLiter: typeof masses[0] === "number" ? masses[0] : undefined,
        kind: /** @type {LoadKind} */ (c.bigBag ? "bag" : "pallet") };
    });
  }
  const tool = loaderTool(v);
  return fillsOf(/** @type {any} */ (tool)).filter((f) => f.level > 0).map((f) => {
    const mass = /** @type {any} */ (f).massPerLiter;
    return { name: fillName(f), fillType: f.fillType, title: fillName(f), litres: f.level,
      tonnes: typeof mass === "number" ? f.level * mass : undefined, capacity: f.capacity,
      massPerLiter: typeof mass === "number" ? mass : undefined, kind: /** @type {LoadKind} */ ("bucket") };
  });
}

/** "1,640" (litres). @param {number} l */
const litresText = (l) => Math.round(l).toLocaleString();

/** "1,640 L · 1.1 t"; a bag says what's left of it, "620 of 1,000 L · 0.3 t". @param {LoadLine} line */
const amountText = (line) => (line.kind === "bag" && line.capacity
  ? `${litresText(line.litres)} of ${litresText(line.capacity)} L` : `${litresText(line.litres)} L`) +
  (typeof line.tonnes === "number" ? ` · ${fmt(line.tonnes, 1)} t` : "");

// a coupling's name from its joint's type name (the game's 24, spec 0002);
// first match wins: a cutter trailer is towed, a bigbag hangs on a hook
const JOINTS = /** @type {[RegExp, string][]} */ ([
  [/attachablefrontloader/i, "Loader"], [/cuttertrailer/i, "Drawbar"], [/bigbag/i, "Hook"], [/cutter|header/i, "Header"],
  [/frontloader|wheelloader|telehandler|teleloader|skidsteer|fork/i, "Tool"],
  [/trailer|hooklift|drawbar/i, "Drawbar"], [/implement/i, "3-point"],
]);

/** The link's chip: the coupling, else "Front" or "Rear". @param {RigEntry} e */
export function jointLabel(e) {
  const joint = /** @type {any} */ (e).joint;
  const found = typeof joint === "string" ? JOINTS.find(([re]) => re.test(joint)) : undefined;
  return found ? found[1] : e.side === "front" ? "Front" : "Rear";
}

/**
 * Solid while the tool is lowered, dashed while it's raised; a tool that
 * doesn't lower (a trailer, a front loader and its tools), solid.
 * @param {RigEntry} e @param {Vehicle|undefined} v
 */
const linkSolid = (e, v) => !lowersInRig(e, v) || e.lowered === true;

/** The vehicles topic's side of an entry: its implement, or the vehicle. */
const detailOf = (/** @type {RigEntry} */ e, /** @type {Vehicle|undefined} */ v) =>
  /** @type {Implement|undefined} */ (e.depth === 0 ? v : implementById(v, e.id));

/**
 * A tile's state line. The vehicle: what it does ("PTO on", "Engine on"),
 * then its hours; a loader's tool with a load: the load ("Potatoes · 82%");
 * a tool: the Implement tab's line ("Working · Lowered"), else its kind.
 * @param {RigEntry} e
 * @param {Vehicle|undefined} v
 */
export function stripState(e, v) {
  if (e.depth === 0) {
    const base = tileState(e, v);
    const hours = typeof v?.operatingHours === "number" ? `${Math.round(v.operatingHours).toLocaleString()} h` : "";
    return [base === "Engine on" && v?.pto === true ? "PTO on" : base, hours].filter(Boolean).join(" · ");
  }
  const d = detailOf(e, v);
  const load = d && isLoaderTool(d) ? fillsOf(/** @type {any} */ (d)).find((f) => f.level > 0) : undefined;
  if (load) return `${fillName(load)} · ${Math.round(fillPct(load))}%`;
  if (d && isLoaderTool(d)) return tileState(e, v) || toolKind(d);
  return tileState(e, v) || (d ? kindLabel(d) : "") || "";
}

/** Working: turned on, or discharging (the badge's "on" look). */
const working = (/** @type {RigEntry} */ e) => e.turnedOn === true || e.discharging === true;

/** The kind's icon: tools never count as tractors. */
function entryKind(/** @type {RigEntry} */ e, /** @type {Vehicle|undefined} */ v) {
  const d = detailOf(e, v);
  return e.depth === 0 ? vehicleKind(v) : vehicleKind({ ...d, motorized: false });
}

/**
 * One tile: badge, model, state line, a bar per fill unit. A tap selects
 * it in game (implement.select, unless it is selected already); the page
 * stays (specs/0002 revision 2).
 * @param {RigEntry} e
 * @param {Vehicle|undefined} v
 * @param {Send} send
 */
function stripTile(e, v, send) {
  const name = entryModel(e, v) || "Tool";
  const badge = h("span", { className: "rig-badge" }, icon(entryKind(e, v)));
  badge.dataset.on = String(working(e));
  const tile = h("li", { className: "rig-tile" }, badge,
    h("div", { className: "rig-text" }, h("b", { text: name }), h("span", { text: stripState(e, v) })));
  const fills = fillsOf(/** @type {any} */ (detailOf(e, v)));
  if (fills.length) {
    tile.append(h("div", { className: "rig-bars" }, ...fills.map((f) => {
      const meter = fillMeter(f);
      meter.title = `${fillName(f)} ${Math.round(fillPct(f))}%${fillMax(f) ? " · MAX" : ""}`;
      return meter;
    })));
  }
  tile.dataset.depth = String(e.depth);
  tile.dataset.selected = String(e.selected === true);
  if (typeof e.id !== "number" || !(e.selectable || e.selected)) return tile;
  const id = e.id;
  tile.dataset.pick = "true";
  tile.tabIndex = 0;
  tile.setAttribute("role", "button");
  tile.setAttribute("aria-label", `${name}: select in game`);
  const pick = async () => {
    if (e.selected || tile.dataset.pending === "true") return;
    tile.dataset.pending = "true";
    const result = await send("implement.select", id);
    if (!result.ok) delete tile.dataset.pending;
    else setTimeout(() => { delete tile.dataset.pending; }, 1500);
  };
  tile.addEventListener("click", pick);
  tile.addEventListener("keydown", (ev) => {
    if (ev.key === "Enter" || ev.key === " ") { ev.preventDefault(); pick(); }
  });
  return tile;
}

/** A link between two tiles: a line and the coupling's chip. @param {RigEntry} e the outer one @param {Vehicle|undefined} v */
function stripLink(e, v) {
  const link = h("li", { className: "rig-link" }, h("span", { text: jointLabel(e) }));
  link.dataset.lowered = String(linkSolid(e, v));
  link.setAttribute("aria-label", lowersInRig(e, v)
    ? `${jointLabel(e)} coupling, ${e.lowered ? "lowered" : "raised"}` : `${jointLabel(e)} coupling`);
  return link;
}

/**
 * The strip's tiles and links in driving order: rear tools, the vehicle,
 * front tools. A link belongs to the tile farther from the vehicle.
 * @param {RigEntry[]} order
 * @param {Vehicle|undefined} v
 * @param {Send} send
 */
function stripItems(order, v, send) {
  const at = order.findIndex((e) => e.depth === 0);
  /** @type {HTMLElement[]} */
  const items = [];
  order.forEach((e, i) => {
    items.push(stripTile(e, v, send));
    if (i < order.length - 1) items.push(stripLink(i < at ? e : order[i + 1], v));
  });
  return items;
}

/**
 * Which edges of a strip have more past them: "start", "end", both or "".
 * @param {{scrollLeft: number, scrollWidth: number, clientWidth: number}} el
 */
export function stripMore(el) {
  const left = Math.abs(el.scrollLeft);
  const past = el.scrollWidth - el.clientWidth;
  return [left > 1 ? "start" : "", past - left > 1 ? "end" : ""].filter(Boolean).join(" ");
}

/**
 * The strip: the rig's tiles and links on the ground, a tile's surface
 * like a card's (it can be pressed). The vehicle alone says "Nothing
 * attached" (the Loader page; the Vehicle page's cards say it). A long rig
 * fits (specs/0013 revision 7): `data-tiles` lets the theme drop the links'
 * names when the tiles wouldn't fit at 150 px; past that it scrolls, and
 * `data-more` says which edge has more, for a fade there.
 * @type {import("./widget.js").CreateWidget}
 */
export function rigStrip(store, opts = {}) {
  /** @type {Send} */
  const send = /** @type {any} */ (opts).send || sendCommand;
  const strip = h("ol", { className: "veh-strip" });
  strip.setAttribute("aria-label", "Rig");
  const none = h("p", { className: "veh-strip-none", text: "Nothing attached" });
  const root = h("section", { className: "veh-rig" }, strip, none);
  root.setAttribute("aria-label", "Rig");
  if (opts.id) root.id = opts.id;

  const fade = () => {
    const more = stripMore(strip);
    if (strip.dataset.more !== more) strip.dataset.more = more;
  };
  strip.addEventListener("scroll", fade, { passive: true });
  // shown, resized: the page was hidden while the rig changed
  if (typeof ResizeObserver === "function") new ResizeObserver(fade).observe(strip);

  let lastStrip = "";
  const render = () => {
    const v = controlledVehicle(store);
    const cab = cabOf(store);
    const order = v ? drivingOrder(screenRig(v, cab)) : [];
    // the model's name comes from the vehicles topic, which can arrive after the cab
    const key = JSON.stringify(order.map((e) => [e, entryModel(e, v), stripState(e, v), entryKind(e, v),
      fillsOf(/** @type {any} */ (detailOf(e, v))).map((f) => [Math.round(fillPct(f)), fillMax(f)])]));
    if (key !== lastStrip) {
      lastStrip = key;
      strip.replaceChildren(...stripItems(order, v, send));
      strip.dataset.tiles = String(order.length);
      fade();
    }
    none.hidden = !(v && order.length <= 1);
  };
  store.subscribe("vehicles", render);
  store.subscribe("cab", render);
  return root;
}

// the session log (specs/0002 revision 3): a load goes to the target when
// the target's level rose by at least this share of it (Vincent, 2026-12-05)
const BOOK_SHARE = 0.5;
// ... within this long after the dump: the level arrives a message later, ms
const BOOK_WINDOW_MS = 2000;
// the log keeps the last loads; the totals stay exact
const LOG_MAX = 200;
// the pace: over the last game minutes, from this many loads
const PACE_WINDOW_MIN = 15;
const PACE_FROM = 3;
// the fill line's ticks: while the session's loads add up to the level, within this share
const TICK_MATCH = 0.05;
// a part of the fill line narrower than this (% of the bar) has no label
const CELL_LABEL_MIN = 2.4;
// the fill's % sits outside it when it's narrower than this (% of the bar)
const FILL_LABEL_MIN = 12;
// how long the log's Reset waits for its second tap, ms
const RESET_CONFIRM_MS = 4000;

/** "load", "bags": what you carry, counted. */
const UNIT = { bucket: ["load", "loads"], bag: ["bag", "bags"], pallet: ["pallet", "pallets"] };
const unitWord = (/** @type {LoadKind|undefined} */ kind, /** @type {number} */ n) =>
  (UNIT[kind || "bucket"] || UNIT.bucket)[n === 1 ? 0 : 1];

/**
 * One load in the session's log. Pending until its target's level rose by
 * it (booked) or 2 s passed (then no target: "Elsewhere"); full: the target
 * was seen full after it, which closes its group.
 * @typedef {{time?: number, targetId?: unknown, targetName?: string, fillType?: string, title: string, litres: number,
 *   tonnes: number, kind: LoadKind, pending?: boolean, full?: boolean}} LogEntry
 */

/**
 * The game's time in minutes, counted from its day 0 (the env topic's day
 * and minutes); undefined without the time.
 * @param {any} env
 */
export function gameMinutes(env) {
  const mins = env?.dayTimeMinutes;
  if (typeof mins !== "number") return undefined;
  return (typeof env.day === "number" ? env.day * 1440 : 0) + mins;
}

/** "09:40", from game minutes. @param {number} minutes */
function clockAt(minutes) {
  const m = Math.round(minutes);
  return `${String(Math.floor(m / 60) % 24).padStart(2, "0")}:${String(((m % 60) + 60) % 60).padStart(2, "0")}`;
}

/** The target the mod sends with the vehicle, if any. @param {Vehicle|undefined} v @returns {any} */
const targetOf = (v) => {
  const t = /** @type {any} */ (v)?.target;
  return t && typeof t === "object" ? t : undefined;
};

/** The target's unit that takes the load. @param {any} t @returns {Fill|undefined} */
const targetFill = (t) => (Array.isArray(t?.fills) ? t.fills.find((/** @type {any} */ f) => f && f.capacity > 0) : undefined);

/** The target's name. @param {any} t */
const targetName = (t) => (typeof t?.name === "string" && t.name ? t.name : "Vehicle");

/**
 * The room left in the target: the game's free capacity (else to where it
 * stops), less under the weight limit (Trailer Fill Limit), and whether the
 * weight sets it; full at capacity, at the game's MAX or with no room.
 * @param {any} t
 * @param {number} [loadMass] t per litre of the load, else of what's in the target
 */
function roomIn(t, loadMass) {
  const fill = targetFill(t);
  if (!fill) return undefined;
  const ml = t.massLimit && typeof t.massLimit.max === "number" && typeof t.massLimit.mass === "number" ? t.massLimit : undefined;
  const stop = fillStop(fill);
  const given = /** @type {any} */ (fill).free;
  const byVolume = Math.max(0, typeof given === "number" ? given : stop - fill.level);
  let free = byVolume;
  // what goes in weighs as the load does; else as what's in it
  const own = /** @type {any} */ (fill).massPerLiter;
  const mass = typeof loadMass === "number" && loadMass > 0 ? loadMass : typeof own === "number" && own > 0 ? own : undefined;
  if (ml && typeof mass === "number" && mass > 0) free = Math.min(free, Math.max(0, (ml.max - ml.mass) / mass));
  const full = fillMax(fill) || ml?.reached === true || fill.level >= stop - 0.5 || free <= 0;
  return { fill, ml, free, mass, weightFirst: !!ml && free < byVolume - 0.5, full };
}

/**
 * The session's tally of loads (since the page opened, across vehicles,
 * until reset): a bucket counts when it drops from over 50% to under 5% of
 * its capacity, with what it held at the top; a pallet or bigbag when it
 * leaves the forks or hook. Mass from litres × the fill type's mass per
 * litre. Getting out isn't setting down: tracking starts again.
 * Revision 3: each load also goes in a log with the game's time and the
 * target at that moment, booked to it only if the target's level rose by
 * at least half the load since its last one (within 2 s: the level comes a
 * message later), else to no target ("Elsewhere"). A booked load uses up
 * only its own litres of the rise, so two bags emptied together are both
 * booked. A bag that pours goes in the log once per target, with what it
 * poured while that target was the one; taking the tool off with its bags
 * or pallets on isn't a load, but what the bags poured before still is
 * (the live checks, 2026-12-05).
 * @param {{get: (key: string) => any, subscribe: (key: string, fn: () => void) => any}} store
 * @param {{now?: () => number}} [opts] the clock for the 2 s (tests)
 */
export function createTally(store, opts = {}) {
  const now = opts.now || (() => Date.now());
  /** @type {Map<string, {title: string, loads: number, tonnes: number}>} by fill type */
  const types = new Map();
  let loads = 0;
  let tonnes = 0;
  /** @type {Set<LoadKind>} */
  const kinds = new Set();
  /** @type {{fillType: string|undefined, litres: number}|undefined} */
  let last;
  /** @type {LoadKind|undefined} */
  let lastKind;
  /** @type {Map<string, {peak: number, fillType?: string, title: string, mass?: number}>} full buckets */
  let full = new Map();
  /**
   * What's on the forks or hook: the most it held, its litres now, and what
   * it poured, by the target it poured into.
   * @type {Map<unknown, {line: LoadLine|undefined, litres: number,
   *   poured: Map<unknown, {targetId: unknown, targetName?: string, litres: number, time?: number}>}>}
   */
  let held = new Map();
  /** @type {Set<unknown>} the loader tools in the rig at the last message */
  let toolIds = new Set();
  /** @type {unknown} */
  let vehicleId;
  /** @type {LogEntry[]} oldest first */
  let log = [];
  /** @type {{entry: LogEntry, at: number}[]} loads waiting for their target's level */
  let pending = [];
  /** @type {Map<unknown, number>} a target's level at its last booked load, or as first seen; lower when it empties */
  const baseline = new Map();
  /** @type {Map<unknown, number>} a target's level when it was last the target */
  const levels = new Map();
  /** @type {Set<() => void>} */
  const listeners = new Set();
  let changed = false;

  /**
   * @param {{fillType?: string, title: string, litres: number, tonnes: number, kind: LoadKind}} line
   * @param {Vehicle} v
   */
  const count = (line, v) => {
    total(line, line.tonnes);
    const t = targetOf(v);
    note(line, line.litres, line.tonnes, t?.id, t ? targetName(t) : undefined, gameMinutes(store.get("env")));
  };

  // the totals: one load of `mass` t
  const total = (/** @type {{fillType?: string, title: string, litres: number, kind: LoadKind}} */ line,
    /** @type {number} */ mass) => {
    loads++;
    tonnes += mass;
    kinds.add(line.kind);
    const key = line.fillType || line.title;
    const entry = types.get(key) || { title: line.title, loads: 0, tonnes: 0 };
    entry.loads++;
    entry.tonnes += mass;
    types.set(key, entry);
    last = { fillType: line.fillType, litres: line.litres };
    lastKind = line.kind;
    changed = true;
  };

  // a row in the log, waiting for its target's level
  const note = (/** @type {{fillType?: string, title: string, kind: LoadKind}} */ line, /** @type {number} */ litres,
    /** @type {number} */ mass, /** @type {unknown} */ targetId, /** @type {string|undefined} */ name,
    /** @type {number|undefined} */ time) => {
    /** @type {LogEntry} */
    const item = { time, fillType: line.fillType, title: line.title, litres, tonnes: mass, kind: line.kind, targetId,
      targetName: name, pending: true };
    log.push(item);
    if (log.length > LOG_MAX) log.shift();
    pending.push({ entry: item, at: now() });
    changed = true;
  };

  // a bag or pallet off the forks or hook: what it poured, by target; else
  // all it held, to the target there. Taken off with its tool (Detach),
  // only what it poured: the rest was never delivered
  const setDown = (/** @type {LoadLine} */ line, /** @type {Map<unknown, {targetId: unknown, targetName?: string,
    litres: number, time?: number}>} */ poured, /** @type {Vehicle} */ v, /** @type {boolean} */ withTool) => {
    const parts = [...poured.values()].filter((p) => p.litres >= 1);
    if (!parts.length) return withTool ? undefined : count({ ...line, tonnes: line.tonnes ?? 0 }, v);
    const per = typeof line.massPerLiter === "number" ? line.massPerLiter : 0;
    total(line, parts.reduce((sum, p) => sum + p.litres * per, 0));
    for (const p of parts) note(line, p.litres, p.litres * per, p.targetId, p.targetName, p.time);
  };

  // book the waiting loads by the target's level, then keep its baseline
  // and close its group once it's full
  const book = (/** @type {Vehicle|undefined} */ v) => {
    const t = targetOf(v);
    const level = targetFill(t)?.level;
    if (t && typeof level === "number") levels.set(t.id, level);
    for (const p of pending) {
      const e = p.entry;
      const at = levels.get(e.targetId);
      const base = baseline.get(e.targetId);
      if (e.targetId !== undefined && typeof at === "number" && typeof base === "number"
        && at - base >= e.litres * BOOK_SHARE) {
        e.pending = false;
        // it uses up its own litres of the rise: a second bag emptied with it still finds its share
        baseline.set(e.targetId, Math.min(at, base + e.litres));
      } else if (e.targetId === undefined || now() - p.at > BOOK_WINDOW_MS) {
        e.pending = false;
        e.targetId = undefined;
        e.targetName = undefined;
      }
      if (!e.pending) changed = true;
    }
    pending = pending.filter((p) => p.entry.pending);
    if (!t) return;
    if (typeof level === "number") {
      const base = baseline.get(t.id);
      if (base === undefined || level < base) baseline.set(t.id, level);
    }
    // Full closes its group once none of its loads still waits for the level
    if (roomIn(t)?.full && !pending.some((p) => p.entry.targetId === t.id)) {
      for (let i = log.length - 1; i >= 0; i--) {
        if (log[i].targetId !== t.id || log[i].pending) continue;
        if (!log[i].full) {
          log[i].full = true;
          changed = true;
        }
        break;
      }
    }
  };

  store.subscribe("vehicles", () => {
    const v = controlledVehicle(store);
    if (v?.id !== vehicleId) {
      vehicleId = v?.id;
      full = new Map();
      held = new Map();
      toolIds = new Set();
    }
    if (!v) return;
    const seen = new Set();
    const tools = loaderTools(v);
    // a tool gone from the rig took its bags or pallets with it (Detach)
    const nowIds = new Set(tools.map((t) => t.id));
    const toolLeft = [...toolIds].some((id) => !nowIds.has(id));
    toolIds = nowIds;
    for (const tool of tools) {
      fillsOf(/** @type {any} */ (tool)).forEach((f, i) => {
        const key = `${tool.id}:${f.unit ?? i}`;
        seen.add(key);
        const pct = fillPct(f);
        const was = full.get(key);
        if (pct > LOAD_FULL_PCT) {
          const mass = /** @type {any} */ (f).massPerLiter;
          full.set(key, { peak: Math.max(was?.peak ?? 0, f.level), fillType: f.fillType, title: fillName(f),
            mass: typeof mass === "number" ? mass : was?.mass });
        } else if (was && pct < LOAD_EMPTY_PCT) {
          full.delete(key);
          count({ fillType: was.fillType, title: was.title, litres: was.peak, tonnes: was.mass ? was.peak * was.mass : 0,
            kind: "bucket" }, v);
        }
      });
    }
    for (const key of [...full.keys()]) if (!seen.has(key)) full.delete(key);
    const kept = new Map();
    const carried = carriedOf(v);
    const lines = carried.length ? loadLines(v) : [];
    const t = targetOf(v);
    // what each held at the most (a bag emptied into a seeder, then set
    // down, counts what it brought), and what it poured into which target
    carried.forEach((c, i) => {
      const was = held.get(c.id ?? i);
      const litres = lines[i]?.litres ?? 0;
      const poured = was?.poured || new Map();
      if (was && litres < was.litres) {
        const into = poured.get(t?.id) || { targetId: t?.id, targetName: t ? targetName(t) : undefined, litres: 0,
          time: gameMinutes(store.get("env")) };
        into.litres += was.litres - litres;
        poured.set(t?.id, into);
      }
      kept.set(c.id ?? i, { line: was?.line && (!lines[i] || was.line.litres >= lines[i].litres) ? was.line : lines[i],
        litres, poured });
    });
    for (const [id, bag] of held) {
      if (!kept.has(id) && bag.line) setDown(bag.line, bag.poured, v, toolLeft);
    }
    held = kept;
    book(v);
    if (changed) {
      changed = false;
      for (const fn of listeners) fn();
    }
  });

  return {
    /** @returns {{loads: number, tonnes: number, kind: LoadKind, byType: {title: string, loads: number, tonnes: number}[]}} */
    get: () => ({ loads, tonnes, kind: kinds.size === 1 ? [...kinds][0] : /** @type {LoadKind} */ ("bucket"),
      byType: [...types.values()].map((t) => ({ ...t })) }),
    /** The last load counted: what "≈ n more loads" goes by while the loader is empty. */
    lastLoad: () => last,
    /** What the last load was: a bucket's, a bag, a pallet. */
    lastKind: () => lastKind,
    /** The log, oldest first (the last 200 loads). @returns {LogEntry[]} */
    log: () => log.map((e) => ({ ...e })),
    /** Called when a load is counted or booked, a group closes, or on reset. @param {() => void} fn */
    on(fn) {
      listeners.add(fn);
      return () => listeners.delete(fn);
    },
    reset() {
      loads = 0;
      tonnes = 0;
      types.clear();
      kinds.clear();
      last = undefined;
      lastKind = undefined;
      log = [];
      pending = [];
      for (const fn of listeners) fn();
    },
  };
}

/** @typedef {ReturnType<typeof createTally>} Tally */

/** @type {WeakMap<object, Tally>} */
const tallies = new WeakMap();

/** The store's tally, made on first use. @param {Parameters<typeof createTally>[0]} store */
export function tallyOf(store) {
  let tally = tallies.get(store);
  if (!tally) {
    tally = createTally(store);
    tallies.set(store, tally);
  }
  return tally;
}

const tallyFrom = (/** @type {any} */ opts, /** @type {any} */ store) => /** @type {Tally} */ (opts.tally || tallyOf(store));

/** @typedef {{open: boolean, set: (open: boolean) => void, on: (fn: () => void) => void}} LogSwitch */
/** @type {WeakMap<object, LogSwitch>} */
const logSwitches = new WeakMap();

/** Whether the session log is open: one switch per store, the strip's Log and the panel's ×. @param {object} store */
function logSwitchOf(store) {
  let sw = logSwitches.get(store);
  if (!sw) {
    /** @type {Set<() => void>} */
    const fns = new Set();
    /** @type {LogSwitch} */
    const made = {
      open: false,
      set(open) {
        if (made.open === open) return;
        made.open = open;
        for (const fn of fns) fn();
      },
      on(fn) { fns.add(fn); },
    };
    sw = made;
    logSwitches.set(store, sw);
  }
  return sw;
}

/** "14 loads", "1 load". @param {number} n */
const loadsText = (n) => `${n} ${n === 1 ? "load" : "loads"}`;

/** A card's head: its label and what's on its right. */
function cardHead(/** @type {string} */ cls) {
  const label = h("span", { className: "veh-card-label" });
  const el = h("div", { className: `veh-card-head ${cls}` }, label);
  return { el, label };
}

/**
 * The gauge over the load (revision 3): a bucket's level with its %; the
 * bags' level, all of them together, "2 bigbags · 66 % left"; a pallet's
 * badge, "1 pallet"; none for bare forks.
 * @param {Vehicle|undefined} v
 * @returns {{kind: "level"|"badge"|"none", pct: number, text: string}}
 */
function gaugeOf(v) {
  const lines = loadLines(v);
  const carried = carriedOf(v);
  if (carried.length) {
    const bags = lines.filter((l) => l.kind === "bag");
    if (lines[0]?.kind === "bag") {
      const capacity = bags.reduce((sum, l) => sum + (l.capacity || 0), 0);
      const pct = capacity ? Math.round((100 * bags.reduce((sum, l) => sum + l.litres, 0)) / capacity) : 0;
      return { kind: "level", pct, text: `${carried.length} ${carried.length === 1 ? "bigbag" : "bigbags"} · ${pct} % left` };
    }
    return { kind: "badge", pct: 0, text: `${carried.length} ${carried.length === 1 ? "pallet" : "pallets"}` };
  }
  const fill = loadedFill(fillsOf(/** @type {any} */ (loaderTool(v))));
  if (!fill) return { kind: "none", pct: 0, text: "" };
  const pct = Math.round(fillPct(fill));
  return { kind: "level", pct, text: fill.level > 0 ? `${pct} %` : "" };
}

/**
 * The Load card: on the loader (revision 3: the load column), a gauge, what's
 * on it (big), the tool's row with Detach; Loads, every tank in the rig and
 * the rig's weight, without a loader (or with `variant: "loads"`). Detach
 * acts on the loader's tool, never a carried bag or the arm: faded while the
 * game says no, "Failed" on the button when refused (specs/0012, 0016).
 * @type {import("./widget.js").CreateWidget}
 */
export function loadCard(store, opts = {}) {
  /** @type {Send} */
  const send = /** @type {any} */ (opts).send || sendCommand;
  const head = cardHead("veh-load-headrow");
  const mass = h("span", { className: "veh-rig-mass" });
  head.el.append(mass);
  const gaugeBar = h("i");
  const gaugeText = h("span", { className: "veh-gauge-text" });
  const gaugeBadge = h("span", { className: "readout-badge veh-gauge-badge" }, icon("fill"));
  const gauge = h("div", { className: "veh-gauge" }, gaugeBar, gaugeBadge, gaugeText);
  const lines = h("div", { className: "veh-load-lines" });
  const tool = h("span", { className: "veh-load-tool" });
  const kind = h("span", { className: "veh-load-kind" });
  /** @type {number|undefined} the tool Detach acts on */
  let toolId;
  const detach = createControl({ label: "Detach", icon: "hitch" },
    () => (toolId === undefined ? Promise.resolve({ ok: false, reason: "no tool" }) : send("implement.detach", toolId)));
  detach.el.dataset.control = "detach";
  const toolRow = h("div", { className: "veh-load-toolrow" }, h("div", { className: "veh-load-toolname" }, tool, kind), detach.el);
  const root = h("section", { className: "veh-card veh-load" }, head.el, gauge, lines, toolRow);
  root.setAttribute("aria-label", "Load");
  if (opts.id) root.id = opts.id;

  let lastKey = "";
  const render = () => {
    const v = controlledVehicle(store);
    const loader = opts.variant !== "loads" && hasLoader(v);
    head.label.textContent = loader ? "On the loader" : "Loads";
    root.dataset.mode = loader ? "loader" : "loads";
    const t = loaderTool(v);
    toolId = loader && typeof t?.id === "number" ? t.id : undefined;
    tool.textContent = loader && t ? entryModel(/** @type {any} */ ({ ...t, depth: t.depth || 1 }), v) : "";
    kind.textContent = loader && t ? `${toolKind(t)} · on the loader` : "";
    toolRow.hidden = !loader;
    detach.el.hidden = toolId === undefined;
    const entry = /** @type {any} */ (cabOf(store))?.rig?.find((/** @type {RigEntry} */ e) => e.id === toolId);
    detach.set(entry?.canNow?.detach === false ? "unavailable" : "off");
    detach.setOf(t && toolId !== undefined ? `the ${toolKind(t).toLowerCase()}` : "");
    const kg = /** @type {any} */ (v)?.mass;
    mass.textContent = !loader && typeof kg === "number" ? `Rig ${fmt(kg, 1)} t` : "";
    mass.hidden = !mass.textContent;
    const g = loader ? gaugeOf(v) : { kind: "none", pct: 0, text: "" };
    gauge.hidden = g.kind === "none";
    gauge.dataset.kind = g.kind;
    gaugeBar.style.height = `${g.pct}%`;
    gaugeBar.hidden = g.kind !== "level";
    gaugeBadge.hidden = g.kind !== "badge";
    gaugeText.textContent = g.text;
    // the text takes the fill's ink once the level reaches it; by 85 % before layout
    const tall = gauge.clientHeight;
    gauge.dataset.over = String(g.kind === "level" && (tall > 0
      ? tall * (1 - g.pct / 100) < gaugeText.offsetTop + gaugeText.offsetHeight
      : g.pct >= 85));

    const key = JSON.stringify([loader, t?.id, loader ? loadLines(v) : rigFills(v).map(({ fill }) => fill)]);
    if (key === lastKey) return;
    lastKey = key;
    if (loader) {
      const list = loadLines(v);
      // forks or a hook with nothing the game mounted: a bag hung on bare
      // tines by its straps isn't recorded anywhere (spec 0002's spike)
      const none = t && /dynamicmount|fork/i.test(t.typeName || "") ? "Nothing mounted" : "Empty";
      lines.replaceChildren(...(list.length ? list : [undefined]).map((line) =>
        h("div", { className: "veh-load-line" + (line ? "" : " veh-load-empty") },
          h("b", { text: line ? line.name : none }), h("span", { text: line ? amountText(line) : "" }))));
    } else {
      const tanks = rigFills(v);
      lines.replaceChildren(...(tanks.length ? tanks.map(({ fill }) => {
        const meter = fillMeter(fill);
        const line = h("div", { className: "veh-load-line veh-load-tank" },
          h("b", { text: `${fillName(fill)} · ${Math.round(fillPct(fill))}%` }),
          h("span", { text: `${litresText(fill.level)} / ${litresText(fill.capacity)} L` }),
          meter);
        if (fillMax(fill)) line.append(maxBadge());
        return line;
      }) : [h("p", { className: "veh-load-none", text: v ? "No tanks in the rig" : "Get in a vehicle to see it here" })]));
    }
  };
  store.subscribe("vehicles", render);
  store.subscribe("cab", render);
  return root;
}

/** Every fill unit in the rig, the vehicle's first. @param {Vehicle|undefined} v */
function rigFills(v) {
  /** @type {{owner: unknown, fill: Fill}[]} */
  const out = [];
  for (const owner of [v, ...implementsOf(v)]) {
    for (const fill of fillsOf(/** @type {any} */ (owner))) out.push({ owner, fill });
  }
  return out;
}

/** "6 m", "20 ft". @param {unknown} m @param {Units} units */
function distanceText(m, units) {
  if (typeof m !== "number") return "";
  return units.miles ? `${Math.round(m * FT_PER_M)} ft` : `${Math.round(m)} m`;
}

// the fill line's word for the target, "In this trailer", by its shop category or type
const TARGET_WORDS = /** @type {[RegExp, string][]} */ ([
  [/SEED|PLANT|SOWING/, "seeder"], [/SPREAD/, "spreader"], [/TRAILER|TIPPER/, "trailer"], [/TRUCK/, "truck"],
]);

/** "trailer", "seeder", "spreader", else "vehicle". @param {any} t */
function targetWord(t) {
  for (const name of [t?.category, t?.typeName]) {
    if (typeof name !== "string") continue;
    const found = TARGET_WORDS.find(([re]) => re.test(name.toUpperCase()));
    if (found) return found[1];
  }
  return "vehicle";
}

/**
 * What's on the loader as the count goes by it: `now`, the load in hand
 * (else the last load, `next`); `per`, a load after it (a part-empty bag:
 * full bags after it); its kind and mass per litre.
 * @typedef {{now?: number, per?: number, kind: LoadKind, mass?: number, next: boolean, partBag: boolean}} LoadPlan
 */

/**
 * @param {Vehicle|undefined} v
 * @param {Tally} tally
 * @returns {LoadPlan}
 */
function loadPlan(v, tally) {
  const lines = loadLines(v);
  const first = lines[0];
  const bucketEmpty = first?.kind === "bucket" && (() => {
    const f = loadedFill(fillsOf(/** @type {any} */ (loaderTool(v))));
    return !f || fillPct(f) < LOAD_EMPTY_PCT;
  })();
  if (first && !bucketEmpty) {
    const litres = lines.reduce((sum, l) => sum + l.litres, 0);
    const partBag = first.kind === "bag" && lines.length === 1 && typeof first.capacity === "number"
      && first.litres < first.capacity - 0.5;
    return { now: litres, per: partBag ? first.capacity : litres, kind: first.kind, mass: first.massPerLiter, next: false,
      partBag };
  }
  const last = tally.lastLoad();
  const forks = carriedOf(v).length > 0 || /dynamicmount|fork/i.test(loaderTool(v)?.typeName || "");
  const kind = tally.lastKind() || (forks ? "pallet" : "bucket");
  if (last && last.litres > 0) return { now: last.litres, per: last.litres, kind, next: true, partBag: false };
  return { kind, next: true, partBag: false };
}

/**
 * What the Target card shows: the vehicle nearby that takes the load (the
 * mod picks it), its unit's level and how many more loads it takes. Room:
 * the game's free space (else to where it stops), less under the weight
 * limit; Full at capacity or the weight limit. The count (revision 3): the
 * load in hand, then loads of `per` litres, the last one what's left.
 * @param {Vehicle|undefined} v
 * @param {number|LoadPlan|undefined} load litres a load (what you carry, else the last load), or the plan
 * @param {Units} units
 */
export function targetView(v, load, units) {
  const t = targetOf(v);
  if (!t) return { state: "none" };
  /** @type {LoadPlan} */
  const plan = typeof load === "object" ? load : { now: load, per: load, kind: "bucket", next: false, partBag: false };
  const category = (typeof t.categoryTitle === "string" && t.categoryTitle) || kindLabel(t);
  const dist = distanceText(t.distance, units);
  const surface = t.surface && Array.isArray(t.surface.heights) && t.surface.heights.length >= 2
    && t.surface.heights.every((/** @type {unknown} */ x) => typeof x === "number" && x >= 0)
    && t.surface.heights.some((/** @type {number} */ x) => x > 0) ? t.surface : undefined;
  const view = {
    state: t.stale ? "stale" : "live",
    name: targetName(t),
    sub: [category, t.stale ? `out of range · ${dist}` : dist].filter(Boolean).join(" · "),
    kind: vehicleKind({ ...t, motorized: false }),
    /** @type {unknown} */
    id: t.id,
    word: targetWord(t),
    /** @type {string|undefined} */ fill: undefined,
    /** @type {string|undefined} */ fillTitle: undefined,
    /** @type {number|undefined} */ pct: undefined,
    /** @type {string|undefined} */ litres: undefined,
    /** @type {string|undefined} */ more: undefined,
    full: false,
    /** @type {string|undefined} */ weight: undefined,
    /** @type {number|undefined} */ weightPct: undefined,
    /** @type {Fill|undefined} */ meter: undefined,
    level: 0,
    capacity: 0,
    /** where the load can go to, litres: the level and the room */
    end: 0,
    /** @type {number|undefined} the weight limit, t, while it stops the target before it's full */
    limitT: undefined,
    weightFirst: false,
    /** @type {number|undefined} loads to go, the one in hand first */
    count: undefined,
    /** @type {number|undefined} */ lastLitres: undefined,
    /** @type {number|undefined} */ lastTonnes: undefined,
    plan,
    /** @type {any[]|undefined} the target's tanks, with more than one */
    tanks: Array.isArray(t.tanks) && t.tanks.length > 1 ? t.tanks : undefined,
    /** @type {{heights: number[], length?: number}|undefined} */
    surface,
  };
  const room = roomIn(t, plan.mass);
  if (room?.ml) {
    view.weight = `${fmt(room.ml.mass, 1)} / ${fmt(room.ml.max, 1)} t`;
    view.weightPct = room.ml.max > 0 ? Math.min(100, (100 * room.ml.mass) / room.ml.max) : undefined;
  }
  if (!room) return view;
  const fill = room.fill;
  view.meter = fill;
  view.pct = fillPct(fill);
  view.fillTitle = fillName(fill);
  view.fill = `${fillName(fill)} · ${Math.round(fillPct(fill))}%`;
  view.litres = `${litresText(fill.level)} / ${litresText(fill.capacity)} L`;
  view.level = fill.level;
  view.capacity = fill.capacity;
  view.end = Math.min(fill.capacity, fill.level + room.free);
  view.weightFirst = room.weightFirst;
  if (room.ml && view.end < fill.capacity - 0.5) view.limitT = room.ml.max;
  view.full = room.full;
  if (view.full) {
    view.more = "Full";
    return view;
  }
  const { now, per } = plan;
  if (typeof now === "number" && now > 0 && typeof per === "number" && per > 0) {
    const n = now >= room.free ? 1 : 1 + Math.ceil((room.free - now) / per - 1e-9);
    view.count = n;
    view.more = `≈ ${n} more ${n === 1 ? "load" : "loads"}`;
    view.lastLitres = n === 1 ? Math.min(now, room.free) : room.free - now - (n - 2) * per;
    if (typeof room.mass === "number") view.lastTonnes = view.lastLitres * room.mass;
  }
  return view;
}

/** @param {string} tag @param {Record<string, string|number>} [attrs] @returns {SVGElement} */
function svgEl(tag, attrs = {}) {
  const el = document.createElementNS("http://www.w3.org/2000/svg", tag);
  for (const [k, val] of Object.entries(attrs)) el.setAttribute(k, String(val));
  return el;
}

/**
 * The load's spread along the target (part 3): 8 sections front to back,
 * each the mean height there; the front, middle and back thirds' shares of
 * the load (adding up to 100), and the lowest section.
 * @param {number[]} heights the fill surface's height at points front to back
 */
export function loadDistribution(heights) {
  const n = heights.length;
  const sections = Array.from({ length: 8 }, (_, k) => {
    const from = Math.round((k * n) / 8);
    const part = heights.slice(from, Math.max(from + 1, Math.round(((k + 1) * n) / 8)));
    return part.reduce((a, b) => a + b, 0) / part.length;
  });
  // each point stands for 1/n of the length; a third counts the part of each in it
  const share = (/** @type {number} */ from, /** @type {number} */ to) => heights.reduce((sum, x, i) =>
    sum + x * Math.max(0, Math.min(i + 1, to) - Math.max(i, from)), 0);
  const total = share(0, n) || 1;
  const front = Math.round((100 * share(0, n / 3)) / total);
  const middle = Math.round((100 * share(n / 3, (2 * n) / 3)) / total);
  let low = 0;
  sections.forEach((x, i) => { if (x < sections[low]) low = i; });
  return { sections, thirds: [front, middle, 100 - front - middle], low };
}

/** The distribution panel's picture, front (the hitch) on the left. @param {{heights: number[]}} surface */
function distributionSvg(surface) {
  const d = loadDistribution(surface.heights);
  const X0 = 20, X1 = 280, Y0 = 18, Y1 = 70;
  const cw = (X1 - X0) / 8;
  const top = Math.max(...d.sections) || 1;
  const svg = svgEl("svg", { viewBox: "0 0 300 100", class: "veh-dist", role: "img",
    "aria-label": "How the load is spread along it, front on the left" });
  svg.dataset.low = String(d.low);
  svg.append(svgEl("path", { d: `M${X0} ${Y0 - 8}V${Y1}H${X1}V${Y0 - 8}`, class: "veh-dist-box" }));
  d.sections.forEach((x, i) => {
    const hgt = ((Y1 - Y0) * x) / top;
    svg.append(svgEl("rect", { x: (X0 + i * cw + 2).toFixed(1), y: (Y1 - hgt).toFixed(1), width: (cw - 4).toFixed(1),
      height: hgt.toFixed(1), rx: 3, class: "veh-dist-col" }));
  });
  svg.append(svgEl("path", { d: `M${(X0 + (X1 - X0) / 3).toFixed(1)} ${Y1}v6M${(X0 + (2 * (X1 - X0)) / 3).toFixed(1)} ${Y1}v6`,
    class: "veh-dist-mark" }));
  const lx = X0 + d.low * cw + cw / 2;
  svg.append(svgEl("path", { d: `M${lx} ${Y0 - 14}v12M${lx - 5} ${Y0 - 7}l5 5 5-5`, class: "veh-dist-arrow" }));
  const low = svgEl("text", { x: lx > 150 ? lx - 10 : lx + 10, y: Y0 - 6, "text-anchor": lx > 150 ? "end" : "start",
    class: "veh-dist-low" });
  low.textContent = "Low here";
  svg.append(low);
  ["Front", "Middle", "Back"].forEach((word, k) => {
    const text = svgEl("text", { x: (X0 + ((X1 - X0) * (k + 0.5)) / 3).toFixed(1), y: 94, "text-anchor": "middle",
      class: "veh-dist-third" });
    const pct = svgEl("tspan", { class: "veh-dist-pct" });
    pct.textContent = `${d.thirds[k]} %`;
    const name = svgEl("tspan", { class: "veh-dist-name" });
    name.textContent = ` ${word}`;
    text.append(pct, name);
    svg.append(text);
  });
  return svg;
}

/** One part of the fill line, placed in % of the bar. */
function linePart(/** @type {string} */ kind, /** @type {number} */ left, /** @type {number|undefined} */ width,
  /** @type {string} */ text = "") {
  const el = h("div", { className: `veh-fl-${kind}` });
  el.style.left = `${left.toFixed(3)}%`;
  if (width !== undefined) el.style.width = `${width.toFixed(3)}%`;
  if (text) el.append(kind === "fill" ? h("b", { text }) : text);
  return el;
}

/**
 * The fill line's parts (revision 3): what's in it, one solid block with its
 * %; a tick at its foot between the loads already in it (`ticks`, litres);
 * Now (or Next), the load in hand; a cell per load to come, numbered, the
 * last one what's left; under the weight limit, the room past its stop
 * hatched.
 * @param {ReturnType<typeof targetView>} view
 * @param {number[]} ticks
 */
function fillLineParts(view, ticks) {
  const cap = view.capacity || 1;
  const pc = (/** @type {number} */ l) => (100 * l) / cap;
  const level = view.level ?? 0;
  // too narrow for its %, the fill goes unlabelled: the card shows it over the bar
  const fill = linePart("fill", 0, pc(level), pc(level) < FILL_LABEL_MIN ? "" : `${Math.round(view.pct ?? 0)} %`);
  const parts = [fill, ...ticks.map((l) => linePart("tick", pc(l), undefined))];
  const plan = view.plan;
  const end = view.end ?? cap;
  if (plan && !view.full && view.count && typeof plan.now === "number" && typeof plan.per === "number") {
    let x = level;
    for (let k = 1; k <= view.count; k++) {
      const w = Math.min(k === 1 ? plan.now : plan.per, end - x);
      if (w <= 0.5) break;
      const label = pc(w) < CELL_LABEL_MIN ? "" : k === 1 ? (plan.next ? "Next" : "Now") : String(k);
      parts.push(linePart(k === 1 ? "now" : "cell", pc(x), pc(w), label));
      x += w;
    }
  }
  if (view.limitT !== undefined) parts.push(linePart("stop", pc(end), 100 - pc(end)));
  return parts;
}

/**
 * The Target card, with a loader only (revision 3, A · Passes): the vehicle
 * nearby you're filling, its fill line, the count of loads to go and a side
 * panel (its tanks, or the load's distribution); dimmed out of range; "Come
 * near something to fill" before the first.
 * @type {import("./widget.js").CreateWidget}
 */
export function targetCard(store, opts = {}) {
  const tally = tallyFrom(opts, store);
  const badge = h("span", { className: "readout-badge veh-target-badge" });
  const name = h("b", { className: "veh-target-name" });
  const sub = h("span", { className: "veh-target-sub" });
  const first = h("span", { className: "veh-target-first" }, icon("weight"), "Weight limit first");
  const who = h("div", { className: "veh-target-who" }, badge, h("div", { className: "veh-target-text" }, name, sub), first);
  const word = h("span", { className: "veh-card-label veh-fl-word" });
  const amount = h("span", { className: "veh-fl-amount" });
  // the fill's % over the bar, when the fill is too narrow to hold it
  const linePct = h("b", { className: "veh-fl-pct" });
  const line = h("div", { className: "veh-fl" });
  line.setAttribute("role", "img");
  const limit = h("span", { className: "veh-fl-limit" });
  const scale = h("div", { className: "veh-fl-scale" }, h("span", { className: "veh-fl-end", text: "Empty" }), limit,
    h("span", { className: "veh-fl-end", text: "Full" }));
  const lineBlock = h("div", { className: "veh-fl-block" }, h("div", { className: "veh-fl-head" },
    h("span", { className: "veh-fl-title" }, word, linePct), amount), line, scale);
  const countN = h("b", { className: "veh-count-n" });
  const countWord = h("b", { className: "veh-count-word" });
  const countSub = h("span", { className: "veh-count-sub" });
  const count = h("div", { className: "veh-count" }, countN, h("div", { className: "veh-count-text" }, countWord, countSub));
  const fullChip = h("span", { className: "veh-target-full", text: "Full" });
  const weightText = h("span");
  const weightPct = h("b");
  const weightBar = h("span");
  const weight = h("div", { className: "veh-target-weight" },
    h("div", { className: "veh-target-row" }, weightPct, weightText),
    h("span", { className: "widget-meter" }, weightBar));
  const main = h("div", { className: "veh-target-main" }, count, fullChip, weight);
  const side = h("div", { className: "veh-side" });
  const lower = h("div", { className: "veh-target-lower" }, main, side);
  const body = h("div", { className: "veh-target-body" }, who, lineBlock, lower);
  const none = h("div", { className: "veh-target-empty" },
    h("p", { className: "veh-target-none", text: "Come near something to fill" }),
    h("span", { text: "Within 15 m, a vehicle that takes what's on the loader" }));
  const root = h("section", { className: "veh-card veh-target" }, body, none);
  root.setAttribute("aria-label", "Target");
  if (opts.id) root.id = opts.id;

  let lastKind = "";
  let lastLine = "";
  let lastSide = "";
  const render = () => {
    const v = controlledVehicle(store);
    root.hidden = !hasLoader(v);
    if (root.hidden) return;
    const view = targetView(v, loadPlan(v, tally), unitsOf(store));
    root.dataset.state = view.state;
    body.hidden = view.state === "none";
    none.hidden = view.state !== "none";
    if (view.state === "none") return;
    if (view.kind !== lastKind) badge.replaceChildren(icon((lastKind = view.kind || "trailer")));
    name.textContent = view.name || "";
    sub.textContent = view.sub || "";
    first.hidden = !view.weightFirst || !!view.full;
    lineBlock.hidden = !view.meter;
    word.textContent = `In this ${view.word}`;
    amount.textContent = view.meter ? `${view.fillTitle} · ${view.litres}` : "";
    linePct.hidden = !view.meter || (100 * (view.level ?? 0)) / (view.capacity || 1) >= FILL_LABEL_MIN;
    linePct.textContent = `${Math.round(view.pct ?? 0)} %`;

    // ticks: the loads booked to it, while they add up to its level; not
    // in a seeder, which sows its tank down
    const run = logGroups(tally.log()).runs.filter((r) => r.targetId === view.id).pop();
    /** @type {number[]} */
    const ticks = [];
    const level = view.level ?? 0;
    if (run && view.word !== "seeder") {
      const sum = run.entries.reduce((s, e) => s + e.litres, 0);
      if (Math.abs(sum - level) <= Math.max(TICK_MATCH * level, 1)) {
        let at = 0;
        for (const e of run.entries.slice(0, -1)) ticks.push((at += e.litres));
      }
    }
    const lineKey = JSON.stringify([level, view.capacity, view.end, view.count, view.plan, view.full, view.limitT, ticks]);
    if (view.meter && lineKey !== lastLine) {
      lastLine = lineKey;
      line.replaceChildren(...fillLineParts(view, ticks));
      line.setAttribute("aria-label", `${Math.round(view.pct ?? 0)} % full${view.count ? `, ${view.count} more to go` : ""}`);
    }
    limit.hidden = view.limitT === undefined;
    if (view.limitT !== undefined) {
      limit.textContent = `Weight limit · ${fmt(view.limitT, 1)} t ▲`;
      limit.style.right = `${(100 - (100 * (view.end ?? 0)) / (view.capacity || 1)).toFixed(3)}%`;
    }

    fullChip.hidden = !view.full;
    count.hidden = !!view.full || !view.count;
    if (view.count) {
      const n = view.count;
      countN.textContent = String(n);
      countWord.textContent = `more ${unitWord(view.plan?.kind, n)}`;
      const last = view.lastLitres ?? 0;
      // under 0.1 t reads "0.0 t": litres then
      const about = typeof view.lastTonnes === "number" && view.lastTonnes >= 0.05 ? `${fmt(view.lastTonnes, 1)} t`
        : `${litresText(last)} L`;
      countSub.textContent = view.state === "stale" ? "The last target, still live"
        : view.plan?.partBag ? `This bag, then full bags; the last takes about ${litresText(last)} L`
          : n === 1 ? `This one takes about ${about}` : `The last one takes about ${about}`;
    }
    weight.hidden = !view.weight;
    weightPct.textContent = `Weight · ${Math.round(view.weightPct ?? 0)} %`;
    weightText.textContent = view.weight || "";
    weightBar.style.width = `${view.weightPct ?? 0}%`;

    // the side panel: the target's tanks (more than one), else the load's
    // distribution; an empty tank that takes the load has no fill type
    // from the game, so it's named by what's on the loader
    const takes = loadLines(v).find((l) => l.fillType)?.title;
    const sideKey = JSON.stringify([view.tanks, view.surface, view.word, takes]);
    if (sideKey !== lastSide) {
      lastSide = sideKey;
      side.dataset.kind = view.tanks ? "tanks" : view.surface ? "distribution" : "none";
      side.hidden = side.dataset.kind === "none";
      lower.dataset.side = String(!side.hidden);
      if (view.tanks) {
        const sorted = [...view.tanks].filter((k) => k && k.capacity > 0)
          .sort((a, b) => Number(b.accepts === true) - Number(a.accepts === true));
        side.replaceChildren(h("span", { className: "veh-card-label veh-side-label", text: `The ${view.word}'s tanks` }),
          ...sorted.map((k) => {
            const what = k.accepts && takes && fillName(k) === "Empty" ? takes : fillName(k);
            const note = k.accepts ? "Filling now" : what === "Empty" ? "Takes another fill" : `Takes ${what.toLowerCase()}`;
            const row = h("div", { className: "veh-tank" },
              h("div", { className: "veh-target-row" }, h("b", { text: `${what} · ${Math.round(fillPct(k))} %` }),
                h("span", { className: "veh-tank-litres", text: `${litresText(k.level)} / ${litresText(k.capacity)} L` })),
              fillMeter(k), h("span", { className: "veh-tank-note", text: note }));
            row.dataset.now = String(k.accepts === true);
            return row;
          }));
      } else if (view.surface) {
        side.replaceChildren(h("span", { className: "veh-card-label veh-side-label", text: "Load distribution" }),
          distributionSvg(view.surface));
      } else side.replaceChildren();
    }
  };
  store.subscribe("vehicles", render);
  store.subscribe("cab", render);
  store.subscribe("env", render);
  tally.on(render);
  return root;
}

/**
 * The log by target (revision 3): runs of loads into one target, oldest
 * first; a run ends when another target gets a load, or after the load its
 * target was seen full by. Loads booked to no target are Elsewhere, apart.
 * @param {LogEntry[]} entries oldest first
 */
export function logGroups(entries) {
  /** @type {{targetId: unknown, name: string, entries: LogEntry[], full: boolean}[]} */
  const runs = [];
  /** @type {LogEntry[]} */
  const elsewhere = [];
  /** @type {typeof runs[number]|undefined} */
  let run;
  for (const e of entries) {
    if (e.targetId === undefined) {
      elsewhere.push(e);
      continue;
    }
    if (!run || run.targetId !== e.targetId || run.full) {
      run = { targetId: e.targetId, name: e.targetName || "Vehicle", entries: [], full: false };
      runs.push(run);
    }
    run.entries.push(e);
    if (e.full) run.full = true;
  }
  return { runs, elsewhere };
}

/**
 * The pace (revision 3): loads an hour in game time, over the last 15 game
 * minutes, from 3 loads; tonnes an hour from their mean. Undefined before.
 * @param {LogEntry[]} entries oldest first
 * @param {number|undefined} nowMin the game's minutes now
 */
export function paceOf(entries, nowMin) {
  if (typeof nowMin !== "number") return undefined;
  const recent = entries.filter((e) => typeof e.time === "number" && e.time >= nowMin - PACE_WINDOW_MIN && e.time <= nowMin);
  if (recent.length < PACE_FROM) return undefined;
  const span = /** @type {number} */ (recent[recent.length - 1].time) - /** @type {number} */ (recent[0].time);
  if (span <= 0) return undefined;
  const perHour = ((recent.length - 1) / span) * 60;
  const meanT = recent.reduce((s, e) => s + e.tonnes, 0) / recent.length;
  return { perHour, tonnesPerHour: perHour * meanT };
}

/** "13 loads · 22.5 t". @param {number} n @param {number} t @param {LoadKind|undefined} kind */
const sessionText = (n, t, kind) => `${n} ${unitWord(kind, n)} · ${fmt(t, 1)} t`;
/** "1.1 t"; under 0.1 t, which reads "0.0 t", the litres: "70 L". @param {number} t @param {number} litres */
const massOrLitres = (t, litres) => (t >= 0.05 ? `${fmt(t, 1)} t` : `${litresText(litres)} L`);

/**
 * The session strip (revision 3), under the cards with a loader: this
 * session's total, one entry per fill type, and Log, which opens the
 * session log. Reset is in the log, so you see what you clear.
 * @type {import("./widget.js").CreateWidget}
 */
export function sessionStrip(store, opts = {}) {
  const tally = tallyFrom(opts, store);
  const sw = logSwitchOf(store);
  const total = h("b", { className: "veh-session-total" });
  const types = h("ul", { className: "veh-session-types" });
  const logBtn = /** @type {HTMLButtonElement} */ (h("button", { className: "control veh-log-btn" }, icon("log"),
    h("span", { className: "control-label", text: "Log" })));
  logBtn.type = "button";
  logBtn.setAttribute("aria-label", "This session's log");
  logBtn.addEventListener("click", () => sw.set(!sw.open));
  const root = h("section", { className: "veh-session" }, h("span", { className: "veh-card-label", text: "This session" }),
    total, types, logBtn);
  root.setAttribute("aria-label", "This session");
  if (opts.id) root.id = opts.id;

  const render = () => {
    const v = controlledVehicle(store);
    root.hidden = !hasLoader(v);
    if (root.hidden && sw.open) sw.set(false);
    const tl = tally.get();
    total.textContent = tl.loads ? sessionText(tl.loads, tl.tonnes, tl.kind) : "No loads yet";
    types.replaceChildren(...tl.byType.map((x) =>
      h("li", { className: "veh-session-type", text: `${x.title} · ${loadsText(x.loads)} · ${fmt(x.tonnes, 1)} t` })));
    logBtn.setAttribute("aria-expanded", String(sw.open));
    logBtn.dataset.state = sw.open ? "on" : "off";
  };
  store.subscribe("vehicles", render);
  tally.on(render);
  sw.on(render);
  return root;
}

/**
 * The session log (revision 3), a panel over the Target card: the total and
 * Reset; Now, what's on the loader → the target; then each target, newest
 * first: the open one with a row per load, one that got Full or was left
 * for another closed to one line; Elsewhere, the loads no target's level
 * rose by. The pace and when the target is full at it at the foot. Times
 * are the game's clock. Reset asks once more ("Really reset?") before it
 * clears, as it sits by ×; the ask lapses after 4 s or when the log closes.
 * @type {import("./widget.js").CreateWidget}
 */
export function sessionLog(store, opts = {}) {
  const tally = tallyFrom(opts, store);
  const sw = logSwitchOf(store);
  const total = h("b", { className: "veh-log-total" });
  const reset = /** @type {HTMLButtonElement} */ (h("button", { className: "control veh-reset" }, icon("reset"),
    h("span", { className: "control-label", text: "Reset" })));
  reset.type = "button";
  const resetLabel = /** @type {HTMLElement} */ (reset.querySelector(".control-label"));
  const confirmMs = /** @type {{confirmMs?: number}} */ (opts).confirmMs ?? RESET_CONFIRM_MS;
  let asking = false;
  /** @type {ReturnType<typeof setTimeout>|undefined} */
  let askTimer;
  /** @param {boolean} on */
  const setAsking = (on) => {
    asking = on;
    clearTimeout(askTimer);
    if (on) askTimer = setTimeout(() => setAsking(false), confirmMs);
    resetLabel.textContent = on ? "Really reset?" : "Reset";
    if (on) reset.dataset.state = "asking";
    else delete reset.dataset.state;
    reset.setAttribute("aria-label", on ? "Really reset this session's loads? Tap again to clear them" : "Reset this session's loads");
  };
  setAsking(false);
  reset.addEventListener("click", () => {
    if (!asking) return setAsking(true);
    setAsking(false);
    tally.reset();
  });
  const close = /** @type {HTMLButtonElement} */ (h("button", { className: "control veh-log-close" }, icon("close")));
  close.type = "button";
  close.setAttribute("aria-label", "Close the log");
  close.addEventListener("click", () => sw.set(false));
  const types = h("p", { className: "veh-log-types" });
  const list = h("div", { className: "veh-log-list" });
  const pace = h("span", { className: "veh-log-pace" });
  const fullAt = h("span", { className: "veh-log-fullat" });
  const foot = h("div", { className: "veh-log-foot" }, pace, fullAt);
  const root = h("section", { className: "veh-log" },
    h("div", { className: "veh-log-top" }, h("span", { className: "veh-card-label", text: "This session" }), total, reset, close),
    types, list, foot);
  root.setAttribute("role", "dialog");
  root.setAttribute("aria-label", "Session log");
  if (opts.id) root.id = opts.id;

  /** @param {LogEntry} e @param {number} k */
  const row = (e, k) => h("div", { className: "veh-log-row" },
    h("span", { className: "veh-log-time", text: typeof e.time === "number" ? clockAt(e.time) : "" }),
    h("span", { text: e.title }), h("span", { className: "veh-log-n", text: `${unitWord(e.kind, 1)} ${k}` }),
    h("span", { className: "veh-log-num", text: `${litresText(e.litres)} L` }),
    h("span", { className: "veh-log-num", text: `${fmt(e.tonnes, 1)} t` }));
  /**
   * A target's group: its head, and with `rows` a row per load, newest first.
   * @param {string} name @param {string} state @param {LogEntry[]} entries @param {string} tail @param {boolean} [rows]
   */
  const group = (name, state, entries, tail, rows = false) => {
    const t = entries.reduce((s, e) => s + e.tonnes, 0);
    const stateEl = h("span", { className: "veh-log-state", text: state });
    stateEl.hidden = !state;
    stateEl.dataset.state = state.toLowerCase();
    const tailEl = h("span", { className: "veh-log-tail", text: tail });
    tailEl.hidden = !tail;
    const el = h("div", { className: "veh-log-group" }, h("div", { className: "veh-log-head" }, h("b", { text: name }), stateEl,
      h("span", { text: `${entries.length} ${unitWord(entries[0]?.kind, entries.length)} · ${massOrLitres(t,
        entries.reduce((s, e) => s + e.litres, 0))}` }), tailEl));
    if (rows) el.append(...entries.map((e, i) => row(e, i + 1)).reverse());
    return el;
  };

  const render = () => {
    const v = controlledVehicle(store);
    root.hidden = !sw.open || !hasLoader(v);
    const tl = tally.get();
    const entries = tally.log();
    total.textContent = tl.loads ? sessionText(tl.loads, tl.tonnes, tl.kind) : "";
    reset.hidden = !tl.loads;
    types.hidden = tl.byType.length < 2;
    types.textContent = tl.byType.map((x) => `${x.title} · ${x.loads} · ${fmt(x.tonnes, 1)} t`).join("  ·  ");
    const plan = loadPlan(v, tally);
    const view = targetView(v, plan, unitsOf(store));
    const nowMin = gameMinutes(store.get("env"));
    /** @type {HTMLElement[]} */
    const items = [];
    const lines = loadLines(v);
    if (!plan.next && lines.length && view.state !== "none") {
      const litres = lines.reduce((s, l) => s + l.litres, 0);
      const t = lines.reduce((s, l) => s + (l.tonnes ?? 0), 0);
      items.push(h("div", { className: "veh-log-row veh-log-now" }, h("span", { text: "Now" }),
        h("span", { text: `${lines.map((l) => l.name).join(", ")} → ${view.name}` }),
        h("span", { className: "veh-log-num", text: `${litresText(litres)} L` }),
        h("span", { className: "veh-log-num", text: `${fmt(t, 1)} t` })));
    }
    const { runs, elsewhere } = logGroups(entries);
    const newest = runs[runs.length - 1];
    const open = newest && !newest.full && view.state !== "none" && newest.targetId === view.id ? newest : undefined;
    for (const r of [...runs].reverse()) {
      if (r === open) {
        items.push(group(r.name, "open", r.entries, view.count && !view.full ? `≈ ${view.count} to go` : "", true));
        continue;
      }
      const times = /** @type {number[]} */ (r.entries.map((e) => e.time).filter((x) => typeof x === "number"));
      const from = times.length ? clockAt(times[0]) : "";
      const to = times.length ? clockAt(times[times.length - 1]) : "";
      items.push(group(r.name, r.full ? "Full" : "", r.entries, from === to ? from : `${from}–${to}`));
    }
    if (elsewhere.length) items.push(group("Elsewhere", "", elsewhere, "", true));
    if (!entries.length) {
      items.push(h("div", { className: "veh-log-empty" }, h("b", { className: "veh-log-none", text: "No loads yet" }),
        h("span", { text: "Each load you empty becomes a line here, under the vehicle it went into" })));
    }
    list.replaceChildren(...items);
    const p = paceOf(entries, nowMin);
    foot.hidden = !p;
    if (p) {
      pace.replaceChildren(h("span", { className: "veh-card-label", text: "Pace" }),
        ` ≈ ${Math.round(p.perHour)} ${unitWord(tl.kind, 2)} an hour${p.tonnesPerHour > 0 ? ` · ${Math.round(p.tonnesPerHour)} t/h` : ""}`);
      const at = open && view.count && typeof nowMin === "number" && p.perHour > 0
        ? clockAt(nowMin + (view.count / p.perHour) * 60) : "";
      fullAt.textContent = at ? `Full at ≈ ${at} at this pace` : "";
      fullAt.hidden = !at;
    }
  };
  store.subscribe("vehicles", render);
  store.subscribe("env", render);
  tally.on(render);
  sw.on(() => {
    if (!sw.open) setAsking(false);
    render();
  });
  return root;
}
