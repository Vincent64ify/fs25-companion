// @ts-check
// The experimental theme's Harvester page (specs/0023), and what New Holland
// style's page (widgets/harvestCards.js, spec 0001 revision 4) shares with
// it: the frame's numbers (harvestNow), the map (deckMap), the trailer's
// reads (trailerPanel, trailerLine), the timeline (timelineOf,
// drawTimelineMarks) and the readout's speed (harvestSpeed).
// What a driver needs while harvesting, each a shape read at arm's length.
// Top to bottom:
// - the top row: the job, how it steers, the field, the contract (or the
//   yield), and the map's view switch (Field, Auto, Close);
// - the tank column (time to full, the call bug, the minute ticks), the
//   map (the field turned "lanes across" with a course, north-up without;
//   the combine, the trailer's home spot, the path ahead and where the tank
//   is full) and the trailer panel (where it is, its tape, its room, the
//   pipe, the others in reach);
// - the timeline (the next 12 minutes on a √time scale);
// - the machine's keys, with words only (widgets/controls.js controlTiles).
// No words on the map itself: its view and scale are on its frame strip,
// the lanes' numbers on the ruler beside it (Close).
// The map is one SVG: the field, the stubble, the lanes' lines and the
// path in world metres in one group placed by a CSS transform (the view),
// so a new view is one transform, gliding 0.4 s; the combine, the marks
// and the pinned "full" in screen pixels. The world group is drawn again
// only when the course's done lanes (or the trail) change.
// Reads: the vehicles topic's combine and its `harvest` (mod 0.24.0), the
// cab's rig, steering_course (specs/0021), contracts (specs/0018), the
// field outlines and the trail (data/coverage.js) without a course.

import {
  cabOf, controlledVehicle, fieldAt, fillsOf, fillStop, implementById, insideOutline,
} from "../data/selectors.js";
import { countsOf, courseOf, createGpsTimes, fillOf, lengthOf, offsetLine, progressAlong, roundLoopsOf, roundRuns, runOut,
  stateOf, widthOf } from "../data/gps.js";
import { callPoint, clockText, cutAlong, edgeAhead, fitsTank, fullBand, labelSides, minuteTicks, pathAhead, pointAlong, roomOf,
  tickStep, TICK_GAP_PX, timelineAt, timeToEmpty, timeToFull, TIMELINE_S, TIMELINE_TICKS } from "../data/harvestForecast.js";
import { minutesText, ratesOf } from "../data/rates.js";
import { coverageOf } from "../data/coverage.js";
import { contractsOf, onField } from "../data/contracts.js";
import { speedUnit, speedValue, unitsOf } from "../data/units.js";
import { combineStats, grainTankState, harvestJob, harvestRig, isHarvester, yieldOf } from "./harvesterScreen.js";
import { controlTiles } from "./controls.js";
import { sendCommand } from "../connection.js";
import { fmt, h } from "../ui/dom.js";

/** @typedef {import("../types.js").SteeringCourse} SteeringCourse */
/** @typedef {import("../types.js").FillLevel} FillLevel */
/** @typedef {import("../types.js").VehicleHarvest} VehicleHarvest */
/** @typedef {import("../types.js").HarvestTrailer} HarvestTrailer */
/** @typedef {{x: number, z: number, heading?: number}} Rig */
/**
 * A view of the map: world (x, z) to the box's pixels, turned by `a`
 * (radians: the lanes' direction runs along the box's x), `k` px a metre.
 * @typedef {{a: number, k: number, tx: number, ty: number}} DeckView
 */

const SVG = "http://www.w3.org/2000/svg";
// in reach, alongside (the home spot filled); the combine moves
export const REACH_M = 300;
export const ALONGSIDE_M = 15;
const MOVING_KMH = 0.5;
// the views (spec 0021's, with a wider Close): kept in the browser
const VIEW_KEY = "fs25companion.harvestView";
const VIEWS = /** @type {const} */ (["field", "auto", "close"]);
/** @typedef {"field"|"auto"|"close"} ViewMode */
export const FIELD_MARGIN_PX = 14;
export const CLOSE_LANES = 13;
export const CLOSE_MIN_M = 45;
// Auto: Close from a lane's last 40 m, back once settled for 3 s, only while
// lanes are under 16 px in Field; lanes this far off the heading are the turn
export const DECK_AUTO = { endM: 40, settleMs: 3000, helpsPx: 16, headingDeg: 15 };
// the ruler on the ahead side in Close, px; a pinned mark this far in from the edge
export const RULER_PX = 34;
const PIN_INSET = 18;
const GLIDE_MS = 400;
// a timeline label's character, px (B612 Mono 14 px bold), and the axis's ends
const LABEL_CHAR_PX = 8.6;
// a minute tick this far (px) from the tank's FULL or EMPTY word at least:
// the word's 8 px inset and 13 px, and half a label
const TICK_END_PX = 21 + TICK_GAP_PX / 2 - 2;
// the scale bar's lengths, metres
const SCALES = [5, 10, 20, 50, 100, 200, 500, 1000];

/** @typedef {{getItem: (k: string) => string|null, setItem: (k: string, v: string) => void}} KeptChoices */
/** @type {KeptChoices} */
const BROWSER = {
  getItem: (k) => { try { return localStorage.getItem(k); } catch { return null; } },
  setItem: (k, v) => { try { localStorage.setItem(k, v); } catch { /* private mode */ } },
};

/** A number for an attribute: a tenth is plenty. */
const n1 = (/** @type {number} */ x) => String(Math.round(x * 10) / 10);
/** "x1,z1 x2,z2 ..." from a flat array. @param {number[]} pts */
const pointsAttr = (pts) => {
  const out = [];
  for (let i = 0; i + 1 < pts.length; i += 2) out.push(`${n1(pts[i])},${n1(pts[i + 1])}`);
  return out.join(" ");
};
/**
 * A closed loop moved `d` metres to its left (− to its right), mitred at
 * every corner, the first one too: a headland round's edge.
 * @param {number[]} pts the loop, not closed on its first point @param {number} d
 */
export function loopEdge(pts, d) {
  const n = pts.length;
  const wrapped = [pts[n - 2], pts[n - 1], ...pts, pts[0], pts[1]];
  return offsetLine(wrapped, d).slice(2, -2);
}

/** "7.3 kL", "650 L" (litres as the game shows them). @param {number} litres */
export const litresText = (litres) => (Math.abs(litres) >= 1000 ? `${(litres / 1000).toFixed(1)} kL` : `${Math.round(litres)} L`);

// --- the map's views ------------------------------------------------------------

/**
 * The lanes' direction, radians in (−π/2, π/2]: the longest lane's, from
 * its first point to its last; 0 (north up) without lanes.
 * @param {SteeringCourse|undefined} c
 */
export function lanesAngle(c) {
  let best = 0, a = 0;
  for (const s of c?.segments || []) {
    if (typeof s.lane !== "number" || s.pts.length < 4) continue;
    const n = s.pts.length;
    const dx = s.pts[n - 2] - s.pts[0], dz = s.pts[n - 1] - s.pts[1];
    const len = Math.hypot(dx, dz);
    if (len > best) { best = len; a = Math.atan2(dz, dx); }
  }
  if (a > Math.PI / 2) a -= Math.PI;
  if (a <= -Math.PI / 2) a += Math.PI;
  return a;
}

/** World to the box's pixels. @param {DeckView} view @param {number} x @param {number} z @returns {[number, number]} */
export function toScreen(view, x, z) {
  const c = Math.cos(view.a), s = Math.sin(view.a);
  return [view.tx + view.k * (c * x + s * z), view.ty + view.k * (-s * x + c * z)];
}

/** The CSS transform that draws world metres in a view. @param {DeckView} view */
export function viewMatrix(view) {
  const c = view.k * Math.cos(view.a), s = view.k * Math.sin(view.a);
  return `matrix(${c}, ${-s}, ${s}, ${c}, ${view.tx}, ${view.ty})`;
}

/**
 * The whole field, turned by `a`, fitted in the box with a margin.
 * @param {number[]} points the field's outline [x1, z1, ...]
 * @param {number} a @param {number} w @param {number} hgt the box, px
 * @returns {DeckView}
 */
export function fieldView(points, a, w, hgt, margin = FIELD_MARGIN_PX) {
  let u0 = Infinity, u1 = -Infinity, v0 = Infinity, v1 = -Infinity;
  const c = Math.cos(a), s = Math.sin(a);
  for (let i = 0; i + 1 < points.length; i += 2) {
    const u = c * points[i] + s * points[i + 1], v = -s * points[i] + c * points[i + 1];
    u0 = Math.min(u0, u); u1 = Math.max(u1, u); v0 = Math.min(v0, v); v1 = Math.max(v1, v);
  }
  const k = Math.min((w - 2 * margin) / Math.max(u1 - u0, 1), (hgt - 2 * margin) / Math.max(v1 - v0, 1));
  return { a, k, tx: w / 2 - (k * (u0 + u1)) / 2, ty: hgt / 2 - (k * (v0 + v1)) / 2 };
}

/**
 * The close-up: about 13 lanes across the box's short side, never under
 * 45 m; the rig a third in from where it came (`side` +1: it drives
 * towards the box's right).
 * @param {Rig} rig @param {number} a @param {number} laneW metres @param {number} w @param {number} hgt px
 * @param {1|-1} side
 * @returns {DeckView}
 */
export function closeView(rig, a, laneW, w, hgt, side) {
  const span = Math.max(CLOSE_LANES * laneW, CLOSE_MIN_M);
  const k = Math.min(w, hgt) / span;
  const c = Math.cos(a), s = Math.sin(a);
  const u = c * rig.x + s * rig.z, v = -s * rig.x + c * rig.z;
  const rx = side > 0 ? w / 3 : (2 * w) / 3;
  return { a, k, tx: rx - k * u, ty: hgt / 2 - k * v };
}

/**
 * Which way the rig drives across the box (+1 right, −1 left), undefined
 * while it heads across the lanes (the turn).
 * @param {Rig} rig @param {number} a
 * @returns {1|-1|undefined}
 */
export function sideOf(rig, a) {
  const h = ((rig.heading ?? 0) * Math.PI) / 180;
  const along = Math.cos(a) * Math.sin(h) - Math.sin(a) * Math.cos(h);
  return along > 0.5 ? 1 : along < -0.5 ? -1 : undefined;
}

/**
 * A mark at (x, y) in a box `w` × `h`: where it shows, pinned `inset` in
 * from the edge it left with the way to it (dx, dy: −1, 0 or 1).
 * @param {number} x @param {number} y @param {number} w @param {number} hgt
 */
export function pinToEdge(x, y, w, hgt, inset = PIN_INSET) {
  const px = Math.min(w - inset, Math.max(inset, x)), py = Math.min(hgt - inset, Math.max(inset, y));
  const dx = x < inset ? -1 : x > w - inset ? 1 : 0, dy = y < inset ? -1 : y > hgt - inset ? 1 : 0;
  return { x: px, y: py, pinned: dx !== 0 || dy !== 0, dx, dy };
}

/**
 * The lanes' numbers on the ruler: each lane (by its first piece) whose
 * middle is in the box's height, where it is, and the one you're on. Lanes
 * on one row (the game numbers a row cut by a notch twice) share a label,
 * "6/7".
 * @param {SteeringCourse} c @param {DeckView} view @param {number} hgt
 * @returns {{n: string, y: number, current: boolean}[]}
 */
export function rulerLanes(c, view, hgt) {
  const on = countsOf(c).on;
  const seen = new Set();
  /** @type {{lane: number, y: number, current: boolean}[]} */
  const lanes = [];
  for (const s of c.segments) {
    if (typeof s.lane !== "number" || seen.has(s.lane) || s.pts.length < 4) continue;
    seen.add(s.lane);
    const m = Math.floor(s.pts.length / 4) * 2;
    const mid = s.pts.length >= 6 ? [s.pts[m], s.pts[m + 1]] : [(s.pts[0] + s.pts[2]) / 2, (s.pts[1] + s.pts[3]) / 2];
    const y = toScreen(view, mid[0], mid[1])[1];
    if (y < 8 || y > hgt - 8) continue;
    lanes.push({ lane: s.lane, y, current: on?.kind === "lane" && on.n === s.lane });
  }
  // down the box; a lane less than half a lane's height from the one above
  // is on its row (field 124 numbers the short lanes by its notch 1 and 2, on lane 7's row)
  lanes.sort((p, q) => p.y - q.y);
  const row = Math.max(4, (widthOf(c) * view.k) / 2);
  /** @type {{lanes: number[], y: number, current: boolean}[]} */
  const rows = [];
  for (const l of lanes) {
    const last = rows[rows.length - 1];
    if (last && l.y - last.y < row) {
      last.lanes.push(l.lane);
      last.current ||= l.current;
    } else rows.push({ lanes: [l.lane], y: l.y, current: l.current });
  }
  return rows.map((r) => ({ n: r.lanes.sort((a, b) => a - b).join("/"), y: r.y, current: r.current }));
}

/**
 * Auto (specs/0023, after spec 0021): Field while you work a lane; Close
 * from a lane's last 40 m, through the turn, and back once you're settled
 * on a lane for 3 s; only while lanes are under 16 px in Field. On a
 * headland round its corners count as a lane's end (40 m either side), as
 * on the GPS screen (spec 0021, 2026-11-26). Close too while a trailer is
 * under the pipe. Without a course, Field.
 */
export function createDeckAuto() {
  let zoomed = false;
  /** @type {number|undefined} */
  let settledSince;
  return {
    /**
     * @param {{course: SteeringCourse|undefined, rig: Rig|undefined, lanePx: number, unloading: boolean, now: number}} s
     * @returns {boolean} Close
     */
    feed({ course, rig, lanePx, unloading, now }) {
      if (!course || !rig) { zoomed = false; settledSince = undefined; return false; }
      if (unloading) { zoomed = true; settledSince = undefined; return true; }
      if (!(lanePx < DECK_AUTO.helpsPx)) { zoomed = false; settledSince = undefined; return false; }
      const cur = course.current ? course.segments.find((s) => s.i === course.current?.i) : undefined;
      if (!cur || cur.pts.length < 4 || !progressAlong(cur.pts, rig, widthOf(course) / 2).at || !headsAlong(cur.pts, rig)) {
        // the turn, or the game's piece flickering to a neighbour: as it was
        settledSince = undefined;
        return zoomed;
      }
      // a lane: what's left of it; a round's piece: its corners, ends included
      const p = cur.pts;
      const nearEnd = typeof cur.lane === "number"
        ? (pathAhead(course, rig)?.laneEnd ?? Infinity) <= DECK_AUTO.endM
        : Array.from({ length: p.length / 2 }, (_, k) => Math.hypot(p[2 * k] - rig.x, p[2 * k + 1] - rig.z))
          .some((d) => d <= DECK_AUTO.endM);
      if (nearEnd) { zoomed = true; settledSince = undefined; return true; }
      if (zoomed) {
        settledSince ??= now;
        if (now - settledSince >= DECK_AUTO.settleMs) { zoomed = false; settledSince = undefined; }
      }
      return zoomed;
    },
  };
}

/** Whether the rig heads along the piece of a polyline under it. @param {number[]} p @param {Rig} rig */
function headsAlong(p, rig) {
  let best = Infinity, dx = 0, dz = 0;
  for (let i = 2; i + 1 < p.length; i += 2) {
    const ax = p[i - 2], az = p[i - 1], ex = p[i] - ax, ez = p[i + 1] - az, l2 = ex * ex + ez * ez;
    if (!(l2 > 0)) continue;
    const u = Math.max(0, Math.min(1, ((rig.x - ax) * ex + (rig.z - az) * ez) / l2));
    const d = Math.hypot(rig.x - ax - ex * u, rig.z - az - ez * u);
    if (d < best) { best = d; dx = ex; dz = ez; }
  }
  const len = Math.hypot(dx, dz) || 1;
  const h = ((rig.heading ?? 0) * Math.PI) / 180;
  return Math.abs((Math.sin(h) * dx - Math.cos(h) * dz) / len) >= Math.cos((DECK_AUTO.headingDeg * Math.PI) / 180);
}

// --- the panels' words -------------------------------------------------------------

/** The pipe out (the combine's, from the cab's rig). @param {any} cab */
const pipeOutOf = (cab) => harvestRig(cab).head?.pipe?.out === true;

/**
 * The pipe line in the trailer panel: grey while in, green while over a
 * trailer and crop flows, amber out with no trailer under it.
 * @param {boolean} out @param {boolean} over @param {boolean} discharging
 * @returns {{text: string, tone: ""|"green"|"amber"}}
 */
export function pipeLine(out, over, discharging) {
  if (!out) return { text: "Pipe in · not over it", tone: "" };
  if (over) return discharging ? { text: "Pipe over it · flowing", tone: "green" } : { text: "Pipe over it · not flowing", tone: "" };
  return { text: "Pipe out · no trailer under it", tone: "amber" };
}

/**
 * A key in the wrong state for the moment: the pipe out while harvesting
 * with no trailer under it (out while one is, is its normal state); the
 * header raised while the thresher is on and the combine moves.
 * @param {string} id the tile's @param {any} v @param {any} cab
 */
export function keyWrong(id, v, cab) {
  const { head, header } = harvestRig(cab, v);
  if (id === "pipe") {
    const over = /** @type {VehicleHarvest|undefined} */ (v?.harvest)?.pipe?.over === true;
    return pipeOutOf(cab) && !over && harvestJob(v, cab).state === "harvesting";
  }
  if (id === "header") return !!header && header.lowered === false && head?.turnedOn === true && (v?.speed ?? 0) > MOVING_KMH;
  return false;
}

/** The trailer's fill unit for the crop: its first. @param {HarvestTrailer} t */
const trailerFill = (t) => /** @type {FillLevel|undefined} */ ((t.fills || []).find((f) => f && f.capacity > 0));

/**
 * A trailer with no room for the crop: the game's MAX (the Trailer Fill
 * Limit reached), or under 0.5 % of it free to where it stops.
 * @param {FillLevel} fill
 */
export const trailerIsFull = (fill) =>
  /** @type {any} */ (fill).maxReached === true || fillStop(fill) - fill.level < fill.capacity * 0.005;

/**
 * New Holland style's trailer card's fill line (spec 0001 revision 4, the
 * Loader page's fill line standing up), in % of the trailer, bottom to
 * top: what's in it (`mass`, a foot tick at each tankful), the next tank
 * (`now`: a tankful, or what's in the tank while it empties into this
 * trailer; `over` when it won't all fit under the stop), what's left after
 * it in tanks (`rest`, when taller than 1.5 %) and the stop (the Trailer
 * Fill Limit, else the top). A trailer at its stop has no next tank.
 * @param {{fill: FillLevel, tank: {level: number, capacity: number}, flowing: boolean}} s
 */
export function trailerLine({ fill, tank, flowing }) {
  const pc = (/** @type {number} */ litres) => (100 * litres) / fill.capacity;
  const stopL = fillStop(fill);
  const stop = Math.min(100, pc(stopL));
  const mass = Math.max(0, Math.min(100, pc(fill.level)));
  const share = pc(tank.capacity);
  /** @type {number[]} */
  const ticks = [];
  if (share > 0) for (let k = share; k < mass - 2; k += share) ticks.push(k);
  if (trailerIsFull(fill)) return { mass, ticks, stop, now: undefined, rest: undefined };
  const nowL = flowing ? tank.level : tank.capacity;
  const to = Math.min(stop, mass + pc(nowL));
  const now = { from: mass, to, label: flowing ? "This tank" : "1 tank", over: fill.level + nowL > stopL + 1e-6 };
  const restL = Math.max(0, stopL - fill.level - nowL);
  const rest = stop - to > 1.5 && tank.capacity > 0 ? { from: to, to: stop, label: fmt(restL / tank.capacity, 1) } : undefined;
  return { mass, ticks, stop, now, rest };
}

/**
 * The trailer panel: the trailer under the pipe, else the nearest; where it
 * is, its fill, one tankful on its scale, its room; the pipe; the others.
 * @param {{harvest: VehicleHarvest|undefined, names: (id: number|string) => {name?: string, x?: number, z?: number}|undefined,
 *   tank: FillLevel|undefined, perMin: number|undefined, unloading: boolean, pipeOut: boolean, crop: string|undefined,
 *   boundary: number[]|undefined}} s
 */
export function trailerPanel({ harvest, names, tank, perMin, unloading, pipeOut, crop, boundary }) {
  const all = (harvest?.trailers || []).filter((t) => trailerFill(t));
  const line = pipeLine(pipeOut, harvest?.pipe?.over === true, harvest?.pipe?.discharging === true);
  if (!all.length) {
    return { state: /** @type {const} */ ("none"), where: "None ≤ 300 m", name: "Call one now", pct: 0, bracket: undefined,
      room: { big: "0", unit: "trailers in reach", sub: `nothing that takes ${crop || "the crop"} within 300 m`, tone: "amber" },
      pipe: line, also: [], fill: undefined };
  }
  const t = all.find((x) => x.underPipe) || all[0];
  const fill = /** @type {FillLevel} */ (trailerFill(t));
  const d = Math.round(t.distance);
  const at = names(t.id);
  const outside = boundary && typeof at?.x === "number" && typeof at?.z === "number" && !insideOutline(boundary, at.x, at.z);
  const state = t.underPipe ? "under" : t.distance <= ALONGSIDE_M ? "alongside" : "away";
  const where = state === "under" ? `Under pipe · ${d} m` : state === "alongside" ? `Alongside · ${d} m`
    : outside ? `At the edge · ${d} m` : `${d} m away`;
  const pct = (100 * fill.level) / fill.capacity;
  const flowing = unloading && t.underPipe;
  // at its stop (the capacity, or the Trailer Fill Limit): no room for any crop
  const full = trailerIsFull(fill);
  /** one tankful (or, unloading, what's in the tank) on the trailer's scale */
  const bracket = tank && !full ? { from: pct, to: Math.min(100, pct + (100 * (flowing ? tank.level : tank.capacity)) / fill.capacity),
    label: flowing ? "This tank" : "1 tank" } : undefined;
  let room;
  if (full && !flowing) {
    room = { big: "Full", unit: "trailer full", sub: "no room for the crop", tone: "amber" };
  } else if (tank && flowing) {
    const f = fitsTank(fill, tank);
    room = f.fits
      ? { big: "Fits", unit: "the whole tank", sub: `${fmt(f.spare, 1)} tank spare after`, tone: "green" }
      : { big: "Full", unit: "Trailer full first", sub: `${fmt(-f.spare, 1)} tank stays in the combine`, tone: "amber" };
  } else if (tank) {
    const r = roomOf(fill, tank, perMin);
    room = { big: fmt(r.tanks, 1), unit: r.tanks >= 0.95 && r.tanks < 1.05 ? "tank of room" : "tanks of room",
      sub: r.minutes !== undefined ? `${minutesText(r.minutes)} of crop` : "", tone: r.tanks > 0 ? "green" : "amber" };
  } else {
    room = { big: "–", unit: "tanks of room", sub: "", tone: "" };
  }
  const also = all.filter((x) => x !== t).slice(0, 2).map((x) => {
    const f = /** @type {FillLevel} */ (trailerFill(x));
    return { name: names(x.id)?.name || "Trailer", line: `${Math.round(x.distance)} m · ${f.level > 0 ? `${Math.round((100 * f.level) / f.capacity)} %` : "empty"}` };
  });
  return { state, where, name: at?.name || "Trailer", pct, bracket, room, pipe: line, also, fill };
}

/**
 * The timeline's marks, in time order, and the trailer's room under it. A
 * trailer in reach that's full counts as none: call one, harvest stops.
 * @param {{call: number|undefined, callPassed: boolean, inReach: boolean, trailerFull?: boolean, laneEnd: number|undefined,
 *   edge: number|undefined, full: number|undefined, band: [number, number]|undefined, empty: number|undefined,
 *   room: {seconds: number, label: string}|undefined}} s seconds from now
 */
export function timelineOf({ call, callPassed, inReach, trailerFull = false, laneEnd, edge, full, band, empty, room }) {
  const none = !inReach || (trailerFull && !room);
  /** @type {{id: string, seconds: number, label: string, kind: "call"|"bar"|"diamond", tone: string, band?: [number, number]}[]} */
  const marks = [];
  if (callPassed && none) marks.push({ id: "call", seconds: 0, label: "Call now", kind: "call", tone: "amber" });
  else if (call !== undefined && call > 0) marks.push({ id: "call", seconds: call, label: `Call ${clockText(call)}`, kind: "call", tone: "cyan" });
  if (laneEnd !== undefined) marks.push({ id: "laneEnd", seconds: laneEnd, label: `Lane end ${clockText(laneEnd)}`, kind: "bar", tone: "ink" });
  else if (edge !== undefined) marks.push({ id: "edge", seconds: edge, label: `Edge ${clockText(edge)}`, kind: "bar", tone: "ink" });
  if (full !== undefined) marks.push({ id: "full", seconds: full, label: `Full ${clockText(full)}`, kind: "diamond", tone: "magenta", band });
  if (empty !== undefined) marks.push({ id: "empty", seconds: empty, label: `Empty ${clockText(empty)}`, kind: "diamond", tone: "green" });
  const shown = marks.filter((m) => m.seconds <= TIMELINE_S).sort((p, q) => p.seconds - q.seconds);
  /** @type {{to: number|undefined, label: string, tone: "green"|"amber", dashed: boolean, arrow: boolean}|undefined} */
  let bar;
  if (room) bar = { to: Math.min(room.seconds, TIMELINE_S), label: room.label, tone: "green", dashed: false, arrow: room.seconds > TIMELINE_S };
  else if (none && full !== undefined) {
    bar = { to: Math.min(full, TIMELINE_S), label: inReach ? "Trailer full" : "No trailer ≤ 300 m", tone: "amber", dashed: true, arrow: false };
  }
  const stops = none && full !== undefined && full < TIMELINE_S ? { from: full, label: "Tank full · harvest stops" } : undefined;
  return { marks: shown, bar, stops };
}

// --- the readout's speed -------------------------------------------------------------

/**
 * The tab bar's speed on the Harvester page: the speed with the header's
 * limit ("7.2 ≤ 10", amber over it), only while the header is on the
 * front. Variants: the box (Experimental's readout, the limit in cyan) and
 * `readout` (New Holland style's, spec 0001 revision 4).
 * @type {import("./widget.js").CreateWidget}
 */
export function harvestSpeed(store, opts = {}) {
  const unit = h("small");
  const value = h("b", { className: "widget-value" });
  const limit = h("small", { className: "harvest-limit" });
  const root = opts.variant === "readout"
    ? h("span", { className: "widget-readout harvest-speed" }, value, unit, limit)
    : h("span", { className: "widget-box harvest-speed" }, unit, h("span", {}, value, limit));
  root.title = "Speed";
  if (opts.id) root.id = opts.id;
  const render = () => {
    const v = controlledVehicle(store);
    const units = unitsOf(store);
    unit.textContent = speedUnit(units);
    value.textContent = typeof v?.speed === "number" ? fmt(speedValue(v.speed, units), 1) : "–";
    const { header } = harvestRig(cabOf(store), v);
    const max = header ? /** @type {any} */ (implementById(v, header.id))?.speedLimit : undefined;
    const has = typeof max === "number" && max > 0;
    limit.textContent = has ? `≤ ${Math.round(speedValue(max, units))}` : "";
    if (has && (v?.speed ?? 0) > max + 0.05) root.dataset.level = "warn";
    else delete root.dataset.level;
  };
  store.subscribe("vehicles", render);
  store.subscribe("cab", render);
  store.subscribe("env", render);
  return root;
}

// --- the page's numbers, for both themes -------------------------------------------------

/**
 * What the Harvester page shows this frame, worked out once for both
 * themes' pages (Experimental's deck, New Holland style's cards, spec 0001
 * revision 4): the job, how it steers, the field and the contract (or the
 * yield), the tank, the trailers, the timeline's marks and what the map
 * draws. Undefined without a combine.
 * @param {import("../store.js").Store} store
 * @param {{rates: any, times: ReturnType<typeof createGpsTimes>, coverage: ReturnType<typeof coverageOf>,
 *   est: ReturnType<typeof yieldOf>}} deps
 */
export function harvestNow(store, { rates, times, coverage, est }) {
  const v = controlledVehicle(store);
  const cab = cabOf(store);
  if (!isHarvester(v) || !v) return undefined;
  const units = unitsOf(store);
  const harvest = /** @type {VehicleHarvest|undefined} */ (/** @type {any} */ (v).harvest);
  const fill = /** @type {FillLevel|undefined} */ (fillsOf(/** @type {any} */ (v))[0]);
  const job = harvestJob(v, cab);
  const rigNow = harvestRig(cab, v);
  // the minute's line while filling; the last few seconds while the pipe
  // empties the tank (a whole tank in well under a minute)
  const minuteRate = fill ? rates.rate(v.id, fill, 0) : undefined;
  const recent = fill && rates.recent ? rates.recent(v.id, fill, 0) : undefined;
  const range = fill && rates.range ? rates.range(v.id, fill, 0) : undefined;
  const rising = !!fill && rates.rising?.(v.id, fill, 0) === true;
  const discharging = harvest?.pipe?.discharging === true || rigNow.head?.discharging === true;
  const emptying = typeof recent === "number" && recent < 0;
  // unloading while crop leaves a tank that still has some
  const unloading = !!fill && fill.level > 0 && (discharging || emptying);
  // standing or ready: no time, no rate (only harvesting fills)
  const harvesting = job.state === "harvesting";
  const perMin = unloading ? (emptying ? recent : undefined)
    : harvesting && typeof minuteRate === "number" && minuteRate > 0 ? minuteRate : undefined;
  const pipeOut = pipeOutOf(cab);
  const moving = (v.speed ?? 0) > MOVING_KMH;
  const mps = (v.speed ?? 0) / 3.6;
  const course = courseOf(store);
  const rig = typeof v.x === "number" && typeof v.z === "number" ? { x: v.x, z: v.z, heading: v.heading } : undefined;
  const outline = rig ? fieldAt(store, rig.x, rig.z) : undefined;
  const boundary = course?.boundary?.length ? course.boundary : outline?.points;
  const fieldId = outline?.id;
  times.feed(course, v.speed);
  const crop = typeof /** @type {any} */ (v).crop?.title === "string" ? /** @type {string} */ (/** @type {any} */ (v).crop.title) : fill?.fillTitle;

  // how it steers: the AI worker, the course and the lane or round, none
  const aiOn = cab?.aiActive === true || /** @type {any} */ (v).isAI === true;
  /** @type {{kind: "ai"|"course"|"none", where: string, on: boolean}} */
  let steer;
  if (aiOn && cab?.steering?.mode !== "steeringAssist") steer = { kind: "ai", where: "AI worker", on: true };
  else if (course) {
    const counts = countsOf(course);
    const on = counts.on;
    steer = { kind: "course", on: cab?.steering?.state === "steering",
      where: on?.kind === "round" ? `Round ${on.n}/${counts.rounds}` : on ? `Lane ${on.n}/${counts.lanes}` : `${counts.lanes} lanes` };
  } else steer = { kind: "none", where: "No course", on: false };

  // the field: with a course its progress and time left (spec 0021), else the trail's share
  /** @type {{id: number|undefined, pct?: number, minutes?: number, share?: number}|undefined} */
  let field;
  if (course) {
    const doneSet = new Set(course.done || []);
    let total = 0, worked = 0;
    const lane = fillOf(course, rig);
    for (const s of course.segments) {
      const len = lengthOf(s.pts);
      total += len;
      const st = stateOf(course, doneSet, s);
      if (st === "done") worked += len;
      else if (st === "current") worked += len * (lane?.t ?? 0);
    }
    field = { id: fieldId, pct: total > 0 ? Math.round((100 * worked) / total) : undefined, minutes: times.minutesLeft(course, lane?.t ?? 0) };
  } else if (fieldId !== undefined) field = { id: fieldId, share: coverage.percent(fieldId) };

  // the contract on this field (litres), else the yield and the throughput
  const deal = fieldId !== undefined ? onField(contractsOf(store), fieldId).find((c) => typeof c.expectedLiters === "number") : undefined;
  const contract = deal ? { dep: (deal.depositedLiters || 0) / 1000, exp: /** @type {number} */ (deal.expectedLiters) / 1000,
    minutes: typeof deal.minutesLeft === "number" ? Math.max(0, Math.round(deal.minutesLeft)) : undefined } : undefined;
  const [yieldNow, tph] = combineStats(v, minuteRate, est.get(), units, rising);

  // the tank
  const tankState = fill ? grainTankState(fill, perMin) : undefined;
  const call = fill ? callPoint(fill, perMin) : undefined;
  const toFull = fill && !unloading ? timeToFull(fill, perMin) : undefined;
  const toEmpty = fill && unloading ? timeToEmpty(fill, perMin) : undefined;
  const pct = fill ? Math.max(0, Math.min(100, (100 * fill.level) / fill.capacity)) : 0;
  const warn = !unloading && !!tankState?.call;

  // the trailers
  const vehicles = store.get("vehicles")?.vehicles || [];
  const names = (/** @type {number|string} */ id) => vehicles.find((/** @type {any} */ x) => x.id === id);
  const panel = trailerPanel({ harvest, names, tank: fill, perMin, unloading, pipeOut, crop: crop?.toLowerCase(), boundary });

  // the path ahead and the timeline's marks along it
  const filling = !unloading && typeof perMin === "number" && perMin > 0;
  const path = course && rig ? pathAhead(course, rig) : undefined;
  const edge = !course && rig && boundary ? edgeAhead(boundary, rig) : undefined;
  const inReach = !!harvest?.trailers?.length;
  const best = harvest?.trailers?.find((t) => t.underPipe) || harvest?.trailers?.[0];
  const bestFill = best ? trailerFill(best) : undefined;
  const r = bestFill && fill ? roomOf(bestFill, fill, perMin) : undefined;
  const trailerFull = !!bestFill && trailerIsFull(bestFill);
  // the trailer's room on the timeline: to Empty while unloading, else as long as the crop takes to fill it
  /** @type {{seconds: number, unloading: boolean, fits?: boolean, spare?: number, minutes?: number}|undefined} */
  let room;
  if (r && unloading && fill && bestFill) {
    const f = fitsTank(bestFill, fill);
    room = toEmpty !== undefined ? { seconds: toEmpty, unloading: true, fits: f.fits, spare: f.spare } : undefined;
  } else if (r?.minutes !== undefined && !trailerFull) {
    room = { seconds: r.minutes * 60, unloading: false, minutes: r.minutes };
  }
  const marks = {
    call: filling ? call?.seconds : undefined, callPassed: harvesting && !unloading && call?.seconds === 0, inReach, trailerFull,
    laneEnd: path?.laneEnd !== undefined && moving ? path.laneEnd / mps : undefined,
    edge: edge !== undefined && moving ? edge / mps : undefined,
    full: toFull, band: filling && fill ? fullBand(fill, range) : undefined, empty: toEmpty,
  };
  // the map's working width: the course's, else the header's on the front
  const laneW = course ? widthOf(course)
    : /** @type {any} */ (implementById(v, rigNow.header?.id))?.workWidth || 6;
  return { v, cab, units, harvest, fill, job, rigNow, perMin, rising, discharging, unloading, harvesting, pipeOut, moving, mps,
    course, rig, boundary, fieldId, crop, steer, field, contract, yieldNow, tph, tankState, call, toFull, toEmpty, pct, warn,
    panel, filling, path, edge, inReach, room, marks, laneW };
}
/** @typedef {NonNullable<ReturnType<typeof harvestNow>>} HarvestNow */

// --- the map, for both themes -----------------------------------------------------------

/** @param {string} tag @param {Record<string, string|number>} [attrs] */
function svg(tag, attrs = {}) {
  const el = document.createElementNS(SVG, tag);
  for (const [k, v] of Object.entries(attrs)) el.setAttribute(k, String(v));
  return el;
}

/** A diamond at (x, y), half-width r. */
const diamond = (/** @type {number} */ x, /** @type {number} */ y, /** @type {number} */ r, /** @type {string} */ cls) =>
  `<path class="${cls}" d="M${n1(x)} ${n1(y - r)}L${n1(x + r)} ${n1(y)}L${n1(x)} ${n1(y + r)}L${n1(x - r)} ${n1(y)}Z"/>`;

/**
 * The combine, drawn heading up at (0, 0) and bigger than life (gs px a
 * unit), with the trailer's home spot on the pipe's side (left).
 * @param {{gs: number, hw: number, tox: number, pipe: "in"|"out"|"over", home: "trailer"|"empty"|"none", pct: number}} s
 */
function rigMarkup({ gs, hw, tox, pipe, home, pct }) {
  let g = "";
  // the home spot: a dashed box beside the combine, the trailer in it when it's alongside
  const y = -2 * gs;
  g += `<rect class="hd-home${home === "none" ? " hd-amber" : ""}" x="${n1(-tox - 9 * gs)}" y="${n1(y - 3 * gs)}" width="${n1(18 * gs)}" height="${n1(44 * gs)}"/>`;
  if (home === "trailer") {
    const tw = 12 * gs, th = 26 * gs, ty = y + 12 * gs, p = Math.max(0, Math.min(1, pct / 100));
    g += `<rect class="hd-ink" x="${n1(-tox - 4 * gs)}" y="${n1(y)}" width="${n1(8 * gs)}" height="${n1(9 * gs)}"/>`
      + `<line class="hd-hitch" x1="${n1(-tox)}" y1="${n1(y + 9 * gs)}" x2="${n1(-tox)}" y2="${n1(ty)}" stroke-width="${n1(1.4 * gs)}"/>`
      + `<rect class="hd-trailer" x="${n1(-tox - tw / 2)}" y="${n1(ty)}" width="${n1(tw)}" height="${n1(th)}" stroke-width="${n1(1.4 * gs)}"/>`
      + `<rect class="hd-trailer-fill" x="${n1(-tox - tw / 2 + 1.6 * gs)}" y="${n1(ty + 1.6 * gs + (th - 3.2 * gs) * (1 - p))}" `
      + `width="${n1(tw - 3.2 * gs)}" height="${n1((th - 3.2 * gs) * p)}"/>`;
  }
  if (pipe !== "in") {
    g += `<line class="hd-pipe-out" x1="${n1(-4 * gs)}" y1="${n1(9 * gs)}" x2="${n1(-tox)}" y2="${n1(14 * gs)}" stroke-width="${n1(2.6 * gs)}"/>`;
    if (pipe === "over") {
      for (let i = 1; i <= 3; i++) g += `<circle class="hd-crop-dot" cx="${n1(-tox)}" cy="${n1(14 * gs + i * 4.5 * gs)}" r="${n1(1.4 * gs)}"/>`;
    }
  }
  // the header bar and the body; the pipe folded along it while in
  g += `<rect class="hd-ink" x="${n1(-hw / 2)}" y="${n1(-3 * gs)}" width="${n1(hw)}" height="${n1(5 * gs)}"/>`
    + `<rect class="hd-ink" x="${n1(-5 * gs)}" y="${n1(2 * gs)}" width="${n1(10 * gs)}" height="${n1(24 * gs)}"/>`;
  if (pipe === "in") g += `<line class="hd-pipe-in" x1="${n1(-7.5 * gs)}" y1="${n1(9 * gs)}" x2="${n1(-7.5 * gs)}" y2="${n1(25 * gs)}" stroke-width="${n1(2.2 * gs)}"/>`;
  return g;
}

/** The observed box size, 0 × 0 while the page is hidden. @param {Element} el @param {(w: number, h: number) => void} cb */
export const observeSize = (el, cb) => new ResizeObserver((entries) => {
  const box = entries[entries.length - 1].contentRect;
  cb(box.width, box.height);
}).observe(el);

/**
 * The page's map (spec 0023's), for both themes: the field turned lanes
 * across, the crop, the stubble, the rounds, the combine, the trailer's
 * home spot, the path ahead, Full and the call level, pins at the edge;
 * the ruler in Close. Its parts go where each theme puts them: `body` (the
 * map), `view` (the Field / Auto / Close switch), `tag` ("Auto · Field"),
 * `orient` ("Lanes across") and `scale` (the scale bar). The view choice is
 * kept in the browser, shared by both themes. It watches the body's size
 * before the page watches anything else (the tests count on the order).
 * @param {{watchSize: (el: Element, cb: (w: number, h: number) => void) => void, storage: KeptChoices, now: () => number,
 *   coverage: ReturnType<typeof coverageOf>, redraw: () => void}} o
 */
export function deckMap({ watchSize, storage, now, coverage, redraw }) {
  let viewMode = /** @type {ViewMode} */ (VIEWS.find((v) => v === storage.getItem(VIEW_KEY)) || "auto");
  /** @type {Record<string, HTMLButtonElement>} */
  const viewKeys = {};
  const viewEl = h("div", { className: "hd-view" });
  viewEl.setAttribute("role", "group");
  viewEl.setAttribute("aria-label", "Map view");
  const pressed = () => { for (const [id, b] of Object.entries(viewKeys)) b.setAttribute("aria-pressed", String(id === viewMode)); };
  for (const [v, label] of [["field", "Field"], ["auto", "Auto"], ["close", "Close"]]) {
    const b = /** @type {HTMLButtonElement} */ (h("button", { className: "hd-view-key", text: label }));
    b.type = "button";
    b.dataset.value = v;
    b.addEventListener("click", () => {
      if (viewMode === v) return;
      viewMode = /** @type {ViewMode} */ (v);
      storage.setItem(VIEW_KEY, v);
      pressed();
      redraw();
    });
    viewKeys[v] = b;
    viewEl.append(b);
  }
  pressed();

  const tag = h("b", { className: "hd-tag" });
  const scaleBar = h("i");
  const scaleText = h("span");
  const scale = h("span", { className: "hd-scale-bar" }, scaleText, scaleBar);
  const orient = h("span", { className: "hd-orient" });
  const map = svg("svg", { class: "hd-map", "aria-hidden": "true" });
  const clipId = `hd-field-${Math.random().toString(36).slice(2, 8)}`;
  const defs = svg("defs");
  const clip = svg("clipPath", { id: clipId, clipPathUnits: "userSpaceOnUse" });
  const clipPoly = svg("polygon");
  clip.append(clipPoly);
  // the lanes are cut flush by the headland rounds (as on the GPS screen): the field less the rounds' strips
  const maskId = `${clipId}-rounds`;
  const roundsMask = svg("mask", { id: maskId, maskUnits: "userSpaceOnUse", maskContentUnits: "userSpaceOnUse" });
  defs.append(clip, roundsMask);
  const world = svg("g", { class: "hd-world" });
  const cropEl = svg("polygon", { class: "hd-crop-area" });
  const stubble = svg("g", { class: "hd-stubble", "clip-path": `url(#${clipId})` });
  const behind = svg("polyline", { class: "hd-behind", "clip-path": `url(#${clipId})` });
  const lines = svg("g", { class: "hd-lines", "clip-path": `url(#${clipId})` });
  // the rounds: their worked part in stubble, each one's two edges
  const roundsEl = svg("g", { class: "hd-rounds", "clip-path": `url(#${clipId})` });
  const edgeEl = svg("polygon", { class: "hd-edge" });
  const pathEl = svg("polyline", { class: "hd-path" });
  world.append(cropEl, stubble, behind, lines, roundsEl, edgeEl, pathEl);
  const marksEl = svg("g", { class: "hd-marks" });
  const rigEl = svg("g", { class: "hd-rig" });
  map.append(defs, world, marksEl, rigEl);
  const ruler = h("div", { className: "hd-ruler", hidden: true });
  const body = h("div", { className: "hd-map-body" }, map, ruler);

  let mapW = 0, mapH = 0;
  watchSize(body, (w, hgt) => { mapW = w; mapH = hgt; redraw(); });
  const auto = createDeckAuto();
  /** what's on screen: the view's key, the world drawn, which way you drive */
  let shownKey = "";
  let worldKey = "";
  let side = /** @type {1|-1} */ (1);
  let angleKey = /** @type {unknown} */ (undefined);
  let angle = 0;
  let rigKey = "";
  /** @type {ReturnType<typeof setTimeout>|undefined} */
  let glideTimer;

  /** Draw the field, the stubble and the lanes' lines in world metres, when they change. */
  function drawWorld(/** @type {SteeringCourse|undefined} */ c, /** @type {number[]} */ boundary, /** @type {number|undefined} */ fieldId) {
    const done = new Set(c?.done || []);
    const key = c ? `c${c.key}:${[...done].join(",")}` : `f${fieldId}:${coverage.version(fieldId)}`;
    if (key === worldKey) return;
    worldKey = key;
    const pts = pointsAttr(boundary);
    clipPoly.setAttribute("points", pts);
    cropEl.setAttribute("points", pts);
    edgeEl.setAttribute("points", pts);
    let stub = "", hair = "", rounds = "", cuts = "";
    const loops = c ? roundLoopsOf(c).filter((l) => l.pts.length >= 6) : [];
    if (c) {
      const w = widthOf(c);
      for (const s of c.segments) {
        if (typeof s.lane !== "number" || s.pts.length < 4) continue;
        const run = runOut(s.pts, w);
        if (stateOf(c, done, s) === "done") stub += `<polyline points="${pointsAttr(run)}" stroke-width="${w}"/>`;
        hair += `<polyline points="${pointsAttr(offsetLine(run, w / 2))}"/><polyline points="${pointsAttr(offsetLine(run, -w / 2))}"/>`;
      }
      // each round as on the GPS screen (roundRuns): its worked runs in stubble, cut on the
      // bisectors at their joints; then its two edges, half a width either side
      let k = 0;
      for (const loop of loops) {
        const pts = pointsAttr(loop.pts);
        for (const run of roundRuns(loop, loop.pieces.map((i) => stateOf(c, done, /** @type {any} */ ({ i }))), w)) {
          if (run.state !== "done") continue;
          if (run.sector) {
            const id = `${clipId}-run-${k++}`;
            rounds += `<clipPath id="${id}" clipPathUnits="userSpaceOnUse"><polygon points="${pointsAttr(run.sector)}"/></clipPath>`
              + `<polygon class="hd-round-done" points="${pts}" stroke-width="${w}" clip-path="url(#${id})"/>`;
          } else rounds += `<polygon class="hd-round-done" points="${pts}" stroke-width="${w}"/>`;
        }
        rounds += `<polygon class="hd-round-edge" points="${pointsAttr(loopEdge(loop.pts, w / 2))}"/>`
          + `<polygon class="hd-round-edge" points="${pointsAttr(loopEdge(loop.pts, -w / 2))}"/>`;
        cuts += `<polygon points="${pts}" fill="none" stroke="#000" stroke-width="${w}" stroke-linejoin="miter" stroke-miterlimit="4"/>`;
      }
    } else {
      for (const t of coverage.trails(fieldId)) {
        for (const r of t.runs) if (r.pts.length >= 4) stub += `<polyline points="${pointsAttr(r.pts)}" stroke-width="${r.w}"/>`;
      }
    }
    stubble.innerHTML = stub;
    lines.innerHTML = hair;
    roundsEl.innerHTML = rounds;
    // the lanes' stubble and lines stop flush at the rounds
    if (loops.length) {
      let x0 = Infinity, x1 = -Infinity, z0 = Infinity, z1 = -Infinity;
      for (let i = 0; i + 1 < boundary.length; i += 2) {
        x0 = Math.min(x0, boundary[i]); x1 = Math.max(x1, boundary[i]); z0 = Math.min(z0, boundary[i + 1]); z1 = Math.max(z1, boundary[i + 1]);
      }
      const pad = 50;
      for (const [k, v] of Object.entries({ x: x0 - pad, y: z0 - pad, width: x1 - x0 + 2 * pad, height: z1 - z0 + 2 * pad })) {
        roundsMask.setAttribute(k, String(v));
      }
      roundsMask.innerHTML = `<polygon points="${pts}" fill="#fff"/>${cuts}`;
      for (const el of [stubble, lines]) el.setAttribute("mask", `url(#${maskId})`);
    } else {
      roundsMask.innerHTML = "";
      for (const el of [stubble, lines]) el.removeAttribute("mask");
    }
  }

  /** Put the world in a view, gliding when the view itself changed (not just the rig moving in it). */
  function placeView(/** @type {DeckView} */ view, /** @type {string} */ key) {
    if (shownKey && key !== shownKey) {
      map.classList.add("hd-glide");
      clearTimeout(glideTimer);
      glideTimer = setTimeout(() => map.classList.remove("hd-glide"), GLIDE_MS);
    }
    shownKey = key;
    world.style.transform = viewMatrix(view);
  }

  /** Draw this frame. @param {HarvestNow} m */
  function draw(m) {
    const { course, rig, boundary, fieldId, harvest, pipeOut, discharging, moving, mps, filling, path, edge, call, toFull, inReach, laneW } = m;
    if (!mapW || !mapH || !boundary || boundary.length < 6) return;
    const aKey = course ? `c${course.key}` : `f${fieldId}`;
    if (aKey !== angleKey) { angleKey = aKey; angle = course ? lanesAngle(course) : 0; }
    const whole = fieldView(boundary, angle, mapW, mapH);
    const lanePx = laneW * whole.k;
    const s = rig ? sideOf(rig, angle) : undefined;
    if (s) side = s;
    const autoClose = auto.feed({ course, rig, lanePx, unloading: harvest?.pipe?.over === true, now: now() });
    const close = !!rig && (viewMode === "close" || (viewMode === "auto" && autoClose));
    const view = close && rig ? closeView(rig, angle, laneW, mapW - RULER_PX, mapH, side) : whole;
    if (close && side < 0) view.tx += RULER_PX;
    placeView(view, close ? "close" : "field");
    drawWorld(course, boundary, fieldId);
    tag.textContent = viewMode === "auto" ? `Auto · ${close ? "Close" : "Field"}` : close ? "Close" : "Field";
    orient.textContent = course ? "Lanes across" : "North up";
    const metres = SCALES.find((x) => x * view.k >= 50) || SCALES[SCALES.length - 1];
    scaleBar.style.width = `${Math.round(metres * view.k)}px`;
    scaleText.textContent = `${metres} m`;
    // the lane you're on, worked behind you
    const lane = course && rig ? fillOf(course, rig) : undefined;
    behind.setAttribute("points", lane && lane.pts.length >= 4 ? pointsAttr(lane.pts) : "");
    behind.setAttribute("stroke-width", String(laneW));
    // on a lane it stops flush at the rounds too; on a round the mask would hide it all
    const onLane = countsOf(course || /** @type {any} */ ({ segments: [] })).on?.kind === "lane";
    if (onLane && roundsMask.firstChild) behind.setAttribute("mask", `url(#${maskId})`);
    else behind.removeAttribute("mask");
    // the ruler, Close only
    ruler.hidden = !close || !course;
    ruler.dataset.side = side > 0 ? "right" : "left";
    if (close && course) {
      ruler.replaceChildren(...rulerLanes(course, view, mapH).map((l) => {
        const n = h("span", { text: l.n });
        n.style.top = `${l.y}px`;
        // "1/2/7" in the 34 px ruler: a smaller size
        if (l.n.length > 3) n.dataset.long = "true";
        if (l.current) n.dataset.current = "true";
        return n;
      }));
    }
    // the predictions: no path while standing or not filling
    let marks = "";
    const showPath = moving && filling && !!rig;
    /** @type {number[]} */
    let line = [];
    if (showPath && path) line = path.pts;
    else if (showPath && rig && edge !== undefined) {
      const hd = ((rig.heading ?? 0) * Math.PI) / 180;
      line = [rig.x, rig.z, rig.x + Math.sin(hd) * edge, rig.z - Math.cos(hd) * edge];
    }
    pathEl.setAttribute("points", pointsAttr(line));
    /** a bar across the line at `at` metres along it */
    const barAt = (/** @type {number} */ at, /** @type {string} */ cls, /** @type {number} */ half) => {
      const p = pointAlong(line, at), q = pointAlong(line, at + 1) || pointAlong(line, Math.max(0, at - 1));
      if (!p || !q) return "";
      const [x, y] = toScreen(view, p[0], p[1]), [x2, y2] = toScreen(view, q[0], q[1]);
      const l = Math.hypot(x2 - x, y2 - y) || 1, nx = -(y2 - y) / l, ny = (x2 - x) / l;
      return `<line class="${cls}" x1="${n1(x - nx * half)}" y1="${n1(y - ny * half)}" x2="${n1(x + nx * half)}" y2="${n1(y + ny * half)}"/>`;
    };
    if (line.length >= 4) {
      // only cutting fills the tank: the turn is passed over (cutAlong)
      if (call?.seconds !== undefined && call.seconds > 0) marks += barAt(cutAlong(path, mps * call.seconds), "hd-mark-call", 15);
      if (!course && edge !== undefined) marks += barAt(edge - 0.01, "hd-mark-edge", 13);
      if (course && toFull !== undefined) {
        const p = pointAlong(line, cutAlong(path, mps * toFull));
        if (p) {
          const [x, y] = toScreen(view, p[0], p[1]);
          // the map's own part of the box: less the ruler in Close
          const left = close && side < 0 ? RULER_PX : 0, w = close ? mapW - RULER_PX : mapW;
          const pin = pinToEdge(x - left, y, w, mapH);
          pin.x += left;
          marks += diamond(pin.x, pin.y, pin.pinned ? 10 : 11, "hd-mark-full");
          if (pin.dx || pin.dy) {
            const ax = pin.dx, ay = pin.dy, b = pin.x, c = pin.y;
            marks += `<path class="hd-mark-full" d="M${n1(b + ax * 14 + ay * 6)} ${n1(c + ay * 14 + ax * 6)}L${n1(b + ax * 22)} ${n1(c + ay * 22)}`
              + `L${n1(b + ax * 14 - ay * 6)} ${n1(c + ay * 14 - ax * 6)}Z"/>`;
          }
          marksEl.dataset.full = pin.pinned ? "pinned" : "on";
        } else marksEl.dataset.full = "";
      } else marksEl.dataset.full = "";
    } else marksEl.dataset.full = "";
    marksEl.innerHTML = marks;
    // the combine, the home spot and the pipe
    if (rig) {
      const [x, y] = toScreen(view, rig.x, rig.z);
      const deg = (rig.heading ?? 0) - (angle * 180) / Math.PI;
      rigEl.style.transform = `translate(${n1(x)}px, ${n1(y)}px) rotate(${n1(deg)}deg)`;
      const gs = close ? Math.max(1.6, view.k / 1.6) : 1.15;
      const hw = Math.max(laneW * view.k * 1.15, 18);
      const tox = close ? Math.max(9.5 * view.k, (26 * gs) / 1.15) : Math.max(9 * view.k, 30);
      const near = harvest?.trailers?.find((t) => t.distance <= ALONGSIDE_M || t.underPipe);
      const nearFill = near ? trailerFill(near) : undefined;
      const spec = { gs, hw, tox, pipe: /** @type {"in"|"out"|"over"} */ (!pipeOut ? "in" : harvest?.pipe?.over && discharging ? "over" : "out"),
        home: /** @type {"trailer"|"empty"|"none"} */ (nearFill ? "trailer" : inReach ? "empty" : "none"),
        pct: nearFill ? (100 * nearFill.level) / nearFill.capacity : 0 };
      const key = JSON.stringify([n1(gs), n1(hw), n1(tox), spec.pipe, spec.home, Math.round(spec.pct)]);
      if (key !== rigKey) { rigKey = key; rigEl.innerHTML = rigMarkup(spec); }
      rigEl.dataset.home = spec.home;
      rigEl.dataset.pipe = spec.pipe;
    }
  }

  return { body, view: viewEl, tag, orient, scale, draw };
}

// --- the timeline, for both themes ----------------------------------------------------------

/**
 * The timeline's marks on its axis (`axisW` px): each mark with its label
 * (on its left when it would reach the next, else joined after the one
 * before in its own colour), the band around Full, the trailer's room bar
 * and "harvest stops".
 * @param {HTMLElement} lineMarks @param {ReturnType<typeof timelineOf>} tl @param {number} axisW
 * @param {number} [charPx] a label's character, px
 * @param {boolean} [barMark] the room bar's words sit over the axis at its end like a mark (New Holland's
 *   page, not unloading): they take their turn with the marks' (data-side; data-flip when before its end)
 */
export function drawTimelineMarks(lineMarks, tl, axisW, charPx = LABEL_CHAR_PX, barMark = false) {
  const barAt = barMark && tl.bar && !tl.bar.dashed ? timelineAt(tl.bar.to ?? 0) * axisW : undefined;
  // the marks and (barMark) the bar's end, left to right; a mark before the bar's end at the same place
  /** @type {{x: number, w: number, i: number}[]} i: the mark's index, -1 the bar */
  const items = tl.marks.map((m, i) => ({ x: timelineAt(m.seconds) * axisW, w: m.label.length * charPx, i }));
  if (barAt !== undefined && tl.bar) items.push({ x: barAt, w: tl.bar.label.length * charPx, i: -1 });
  items.sort((a, b) => a.x - b.x || (a.i < 0 ? 1 : b.i < 0 ? -1 : a.i - b.i));
  const sideList = labelSides(items, axisW, 10, 3 * charPx);
  /** @type {Map<number, string>} */
  const sideOf = new Map(items.map((it, k) => [it.i, sideList[k]]));
  /** @type {HTMLElement[]} */
  const els = [];
  /** @type {HTMLElement|undefined} the last label shown: a joined one's words follow it */
  let shown;
  /** @type {{side: string, joined: boolean}|undefined} the bar's words, as a mark */
  let barWords;
  for (const { i } of items) {
    if (i < 0) {
      const side = sideOf.get(-1) || "right";
      const joined = side === "joined" && !!shown;
      if (joined && shown && tl.bar) {
        const more = h("span", { text: ` · ${tl.bar.label}` });
        more.dataset.tone = tl.bar.tone;
        shown.append(more);
      }
      barWords = { side, joined };
      continue;
    }
    const m = tl.marks[i];
    if (m.band) {
      const band = h("i", { className: "hd-band" });
      band.style.left = `${100 * timelineAt(m.band[0])}%`;
      band.style.width = `${100 * (timelineAt(m.band[1]) - timelineAt(m.band[0]))}%`;
      els.push(band);
    }
    const joined = sideOf.get(i) === "joined" && !!shown;
    const words = h("b", { text: joined ? "" : m.label });
    if (joined && shown) {
      // in its own colour, after the label before
      const more = h("span", { text: ` · ${m.label}` });
      more.dataset.tone = m.tone;
      shown.append(more);
    } else shown = words;
    const el = h("span", { className: "hd-mark" }, h("i"), words);
    el.dataset.mark = m.id;
    el.dataset.kind = m.kind;
    el.dataset.tone = m.tone;
    el.dataset.side = sideOf.get(i) || "right";
    el.style.left = `${100 * timelineAt(m.seconds)}%`;
    els.push(el);
  }
  if (tl.bar) {
    const bar = h("span", { className: "hd-room-bar" }, h("i"), h("b", { text: barWords?.joined ? "" : tl.bar.label }));
    if (barWords) {
      bar.dataset.side = barWords.side;
      bar.dataset.flip = String(barWords.side === "left");
    }
    bar.dataset.tone = tl.bar.tone;
    bar.dataset.dashed = String(tl.bar.dashed);
    bar.dataset.arrow = String(tl.bar.arrow);
    bar.style.width = `${100 * timelineAt(tl.bar.to ?? 0)}%`;
    els.push(bar);
  }
  if (tl.stops) {
    const stop = h("span", { className: "hd-stops" }, h("i"), h("b", { text: tl.stops.label }));
    stop.style.left = `${100 * timelineAt(tl.stops.from)}%`;
    els.push(stop);
  }
  lineMarks.replaceChildren(...els);
}

/** The timeline's axis: its ticks (Now, 1, 2, 3, 5, 8, 12 min), the line and the marks' layer. */
export function timelineAxis() {
  const axis = h("div", { className: "hd-axis" });
  for (const t of TIMELINE_TICKS) {
    const tick = h("span", { className: "hd-axis-tick", text: t === 0 ? "Now" : t === TIMELINE_S ? "12 min" : String(t / 60) });
    tick.style.left = `${100 * timelineAt(t)}%`;
    axis.append(tick);
  }
  const lineMarks = h("div", { className: "hd-line-marks" });
  axis.append(h("div", { className: "hd-line" }), lineMarks);
  return { axis, lineMarks };
}

// --- Experimental's page ------------------------------------------------------------------

/** A box of the top row: a bold label and a value. @param {string} id */
function topBox(id) {
  const label = h("b");
  const value = h("span");
  const el = h("div", { className: "hd-top-box" }, label, value);
  el.dataset.box = id;
  return {
    el,
    /** @param {string} l @param {string} val @param {string} [tone] */
    set(l, val, tone = "") {
      if (label.textContent !== l) label.textContent = l;
      if (value.textContent !== val) value.textContent = val;
      el.dataset.tone = tone;
    },
  };
}

/**
 * The page's widget options, for the tests: `rates` (the tank's rate),
 * `send`, `storage` (the view choice), `watchSize` (the map's and the
 * timeline's boxes), `now` (ms), `coverage` (the trail) and `times` (the
 * field's time left).
 * @typedef {{rates?: any, send?: any, storage?: KeptChoices, watchSize?: (el: Element, cb: (w: number, h: number) => void) => void,
 *   now?: () => number, coverage?: ReturnType<typeof coverageOf>, times?: ReturnType<typeof createGpsTimes>}} PageOptions
 */

/**
 * What both pages need: the frame's numbers' inputs and the map.
 * @param {import("../store.js").Store} store @param {PageOptions} more @param {() => void} redraw
 */
export function pageParts(store, more, redraw) {
  const coverage = more.coverage || coverageOf(store);
  const watchSize = more.watchSize || observeSize;
  const deps = { rates: more.rates || ratesOf(store), times: more.times || createGpsTimes(), coverage, est: yieldOf(store) };
  const mapPart = deckMap({ watchSize, storage: more.storage || BROWSER, now: more.now || (() => performance.now()), coverage, redraw });
  return { deps, mapPart, watchSize, send: more.send || sendCommand };
}

/**
 * Experimental's Harvester page (spec 0023). Besides the widget options it
 * takes PageOptions, for the tests.
 * @type {import("./widget.js").CreateWidget}
 */
export function harvestDeck(store, opts = {}) {
  const { deps, mapPart, watchSize, send } = pageParts(store, /** @type {PageOptions} */ (/** @type {any} */ (opts)), () => render());

  // the top row
  const job = topBox("job"), steer = topBox("steer"), field = topBox("field"), deal = topBox("contract");
  const top = h("div", { className: "hd-top" }, job.el, steer.el, field.el, deal.el, mapPart.view);

  // the tank column: the tape, its scale, the call bug, the minute ticks, the readout
  const tankFill = h("div", { className: "hd-tank-fill" });
  const tankSurface = h("div", { className: "hd-tank-surface" });
  const tankScale = h("div", { className: "hd-scale" });
  for (let p = 10; p < 100; p += 10) {
    const tick = h("i", { className: p % 50 ? "" : "hd-scale-major" });
    tick.style.bottom = `${p}%`;
    tankScale.append(tick);
  }
  const callBug = h("div", { className: "hd-call" }, h("i"), h("span", { text: "Call" }));
  const ticksEl = h("div", { className: "hd-ticks" });
  const endWord = h("div", { className: "hd-tank-end" });
  const tankLabel = h("span", { className: "hd-tank-label" });
  const tankTime = h("span", { className: "hd-tank-time" });
  const tankDetail = h("span", { className: "hd-tank-detail" });
  const tankRate = h("span", { className: "hd-tank-rate" });
  const tankReadout = h("div", { className: "hd-tank-readout" }, tankLabel, tankTime,
    h("span", { className: "hd-tank-lines" }, tankDetail, tankRate));
  const tank = h("section", { className: "hd-tank" }, tankFill, tankScale, ticksEl, callBug, endWord, tankSurface, tankReadout);
  tank.setAttribute("aria-label", "Grain tank");

  // the map: its frame strip over it
  const frameStrip = h("div", { className: "hd-strip" }, mapPart.tag, mapPart.scale, mapPart.orient);
  const mapBox = h("section", { className: "hd-map-box" }, frameStrip, mapPart.body);
  mapBox.setAttribute("aria-label", "Map");

  // the trailer panel
  const trlWhere = h("span", { className: "hd-trl-where" });
  const trlName = h("div", { className: "hd-trl-name" });
  const trlFill = h("div", { className: "hd-tape-fill" });
  const trlLevel = h("div", { className: "hd-tape-level" });
  const trlBracket = h("div", { className: "hd-bracket" }, h("span"));
  const trlRest = h("div", { className: "hd-bracket-rest" });
  const trlScale = h("div", { className: "hd-scale" });
  for (let p = 10; p < 100; p += 10) {
    const tick = h("i", { className: p % 50 ? "" : "hd-scale-major" });
    tick.style.bottom = `${p}%`;
    trlScale.append(tick);
  }
  const tape = h("div", { className: "hd-tape" }, trlFill, trlScale, trlLevel);
  const roomBig = h("span", { className: "hd-room-big" });
  const roomUnit = h("span", { className: "hd-room-unit" });
  const roomSub = h("span", { className: "hd-room-sub" });
  const room = h("div", { className: "hd-room" }, roomBig, roomUnit, roomSub);
  const trlPipe = h("div", { className: "hd-trl-pipe" });
  const alsoList = h("div", { className: "hd-also-list" });
  const also = h("div", { className: "hd-also" }, h("div", { className: "hd-also-head", text: "Also in reach" }), alsoList);
  const trailer = h("section", { className: "hd-trailer" },
    h("div", { className: "hd-trl-head" }, h("b", { text: "Trlr" }), trlWhere), trlName,
    h("div", { className: "hd-trl-body" }, h("div", { className: "hd-tape-wrap" }, tape, trlBracket, trlRest), room),
    trlPipe, also);
  trailer.setAttribute("aria-label", "Trailer");

  // the timeline
  const { axis, lineMarks } = timelineAxis();
  const timeline = h("section", { className: "hd-timeline" },
    h("div", { className: "hd-timeline-head" }, h("b", { text: "Next" }), h("b", { text: "12 min" })), axis);
  timeline.setAttribute("aria-label", "The next 12 minutes");

  // the machine's keys; DETACH the sixth (spec 0001 revision 4)
  const keys = controlTiles(["thresher", "header", "pipe", "fold", "straw", "detach"], store, send, { words: true, wrong: keyWrong });
  keys.classList.add("hd-keys");

  const body = h("div", { className: "hd-body" }, tank, mapBox, trailer);
  const root = h("section", { className: "harvest-deck" }, top, body, timeline, keys);
  root.setAttribute("aria-label", "Harvester");
  if (opts.id) root.id = opts.id;

  let axisW = 0, tankH = 0;
  watchSize(axis, (w) => { axisW = w; render(); });
  watchSize(tank, (_w, hgt) => { tankH = hgt; render(); });

  function render() {
    const m = harvestNow(store, deps);
    root.dataset.empty = String(!m);
    if (!m) return;
    const { fill, perMin, unloading, harvesting, rising, discharging, pct, panel } = m;

    // the top row
    if (discharging) job.set("Unload", "", "green");
    else if (m.job.state === "harvesting") job.set("Harv", m.crop || "", "green");
    else job.set(m.job.state === "ready" ? "Ready" : "Standing", "");
    if (m.steer.kind === "ai") steer.set("AI worker", "", "green");
    else if (m.steer.kind === "course") steer.set("SA", m.steer.where, m.steer.on ? "green" : "");
    else steer.set("No course", "");
    if (m.course && m.field) {
      const p = m.field.pct !== undefined ? `${m.field.pct} %` : "";
      field.set(m.field.id !== undefined ? `Fld ${m.field.id}` : "Field", m.field.minutes !== undefined ? `${p} · ${Math.round(m.field.minutes)} min` : p);
    } else if (m.field) {
      field.set(`Fld ${m.field.id}`, m.field.share !== undefined ? `≈ ${Math.round(m.field.share)} %` : "");
    } else field.set("No field", "");
    if (m.contract) {
      const { dep, exp, minutes } = m.contract;
      deal.set("Ctr", `${fmt(dep, 1)}/${fmt(exp, exp < 10 ? 1 : 0)} kL${minutes !== undefined ? ` · ${Math.floor(minutes / 60)}h${String(minutes % 60).padStart(2, "0")}` : ""}`, "cyan");
    } else deal.set("Yield", `${m.yieldNow.value} ${m.yieldNow.unit} · ${m.tph.value} t/h`);

    // the tank column
    tank.dataset.mode = unloading ? "empty" : "full";
    tank.dataset.warn = String(m.warn);
    tankFill.style.height = `${pct}%`;
    tankSurface.style.bottom = `${pct}%`;
    tankReadout.style.setProperty("--level", `${pct}`);
    tankLabel.textContent = unloading ? "Time to empty" : "Time to full";
    tankTime.textContent = m.toFull !== undefined ? clockText(m.toFull) : m.toEmpty !== undefined ? clockText(m.toEmpty) : "–";
    // "12:05" is a character longer than "4:53": a size smaller to fit the column
    tankTime.dataset.long = String((tankTime.textContent || "").length > 4);
    tankDetail.textContent = fill ? `${Math.round(pct)} % · ${litresText(fill.level)}` : "–";
    tankRate.textContent = typeof perMin === "number" ? `${perMin > 0 ? "+" : "−"}${litresText(Math.abs(perMin))}/min`
      : (harvesting && rising) || (unloading && discharging) ? "measuring…" : "";
    callBug.hidden = unloading || !m.call;
    if (m.call) callBug.style.bottom = `${m.call.pct}%`;
    callBug.dataset.near = String(!!m.call && Math.abs(m.call.pct - pct) < 4);
    const ticks = fill && (m.toFull !== undefined || m.toEmpty !== undefined) ? minuteTicks(fill, perMin) : [];
    // labelled every `step` minutes so they stay apart, none against FULL or EMPTY
    const step = tankH && fill && perMin ? tickStep((Math.abs(perMin) / fill.capacity) * tankH) : 1;
    const clear = (/** @type {number} */ p) => (tankH ? (unloading ? p : 100 - p) * tankH / 100 >= TICK_END_PX : unloading ? p > 4 : p < 96);
    ticksEl.replaceChildren(...ticks.filter((t) => !!step && t.min % step === 0 && clear(t.pct) && (unloading || t.pct > pct + 3)).map((t) => {
      const el = h("span", { text: `${t.min} min` });
      el.style.bottom = `${t.pct}%`;
      return el;
    }));
    endWord.textContent = unloading ? "Empty" : "Full";

    // the trailers
    trailer.dataset.state = panel.state;
    trlWhere.textContent = panel.where;
    trlName.textContent = panel.name;
    trlFill.style.height = `${panel.pct}%`;
    trlLevel.style.top = `${100 - panel.pct}%`;
    trlLevel.dataset.low = String(panel.pct < 12);
    trlLevel.textContent = panel.state === "none" ? "" : String(Math.round(panel.pct));
    trlBracket.hidden = !panel.bracket;
    trlRest.hidden = !panel.bracket || panel.bracket.to >= 99;
    if (panel.bracket) {
      trlBracket.style.bottom = `${panel.bracket.from}%`;
      trlBracket.style.height = `${panel.bracket.to - panel.bracket.from}%`;
      // too short for its label beside it: the label goes under it
      trlBracket.dataset.short = String(panel.bracket.to - panel.bracket.from < 12);
      /** @type {HTMLElement} */ (trlBracket.firstElementChild).textContent = panel.bracket.label;
      trlRest.style.bottom = `${panel.bracket.to}%`;
      trlRest.style.height = `${100 - panel.bracket.to}%`;
    }
    roomBig.textContent = panel.room.big;
    roomUnit.textContent = panel.room.unit;
    roomSub.textContent = panel.room.sub;
    room.dataset.tone = panel.room.tone;
    trlPipe.textContent = panel.pipe.text;
    trlPipe.dataset.tone = panel.pipe.tone;
    also.hidden = !panel.also.length;
    alsoList.replaceChildren(...panel.also.map((a) => h("div", { className: "hd-also-row" }, h("b", { text: a.name }), h("span", { text: a.line }))));

    // the timeline
    const r = m.room;
    const roomBar = !r ? undefined : r.unloading
      ? { seconds: r.seconds, label: r.fits ? `After this tank · room for ${fmt(r.spare, 1)} more` : "Trailer full first" }
      : { seconds: r.seconds, label: `Trlr room · ${Math.round(/** @type {number} */ (r.minutes))} min of crop` };
    drawTimelineMarks(lineMarks, timelineOf({ ...m.marks, room: roomBar }), axisW);

    // the map
    mapPart.draw(m);
  }

  for (const topic of ["vehicles", "cab", "steering_course", "contracts", "env", "field_outlines"]) store.subscribe(topic, render);
  return root;
}
