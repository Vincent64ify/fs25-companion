// @ts-check
// The experimental theme's Harvester page (specs/0023): what happens next,
// read from the grain tank, its rate (data/rates.js), the course
// (steering_course) and the trailers in reach (vehicles' harvest). Pure:
// nothing here reads the store.
// - Time to full and its band: the tank's stop (its capacity, or the
//   Trailer Fill Limit) over the last minute's rate; the band from the
//   shortest to the longest time of the rates through the last minute.
// - The minute ticks: the levels the tank will be at 1, 2, 3… minutes
//   before it's full (filling), or 1, 2, 3… minutes from now (emptying).
// - The call level: spec 0001's Call a trailer, 80 % of the stop.
// - The path ahead: along the lane you're on to its end, a half-circle
//   turn, then the next lane in the course's order; it stops at a round
//   (spec 0021: the course's order isn't how the game drives a round). On
//   a round, once round it the way you drive. Only cutting fills the tank,
//   so the turn is a gap the "full" point passes over.
// - Room: a trailer's free litres over the tank's capacity, in tanks, and
//   over the fill rate, in minutes.

import { fillStop } from "./selectors.js";
import { lengthOf, progressAlong, roundLoopsOf, widthOf } from "./gps.js";

/** @typedef {import("../types.js").SteeringCourse} SteeringCourse */
/** @typedef {import("../types.js").FillLevel} FillLevel */
/** @typedef {{x: number, z: number, heading?: number}} Rig */

// spec 0001's Call a trailer: this much of where the tank stops
export const CALL_PCT = 80;
// the timeline's reach and the times its scale names (√time)
export const TIMELINE_S = 720;
export const TIMELINE_TICKS = [0, 60, 120, 180, 300, 480, 720];
// the turn at a lane's end: a half circle, in this many pieces
const TURN_STEPS = 10;

/** "3:10", "12:05" (minutes:seconds). @param {number} seconds */
export function clockText(seconds) {
  const s = Math.max(0, Math.round(seconds));
  return `${Math.floor(s / 60)}:${String(s % 60).padStart(2, "0")}`;
}

/**
 * Seconds until the tank is full at `perMin` litres a minute (full at its
 * stop: the Trailer Fill Limit, else its capacity); undefined while it
 * doesn't fill.
 * @param {FillLevel} fill @param {number|undefined} perMin
 */
export function timeToFull(fill, perMin) {
  if (typeof perMin !== "number" || !(perMin > 0)) return undefined;
  const left = fillStop(fill) - fill.level;
  return left > 0 ? (60 * left) / perMin : 0;
}

/**
 * Seconds until the tank is empty at `perMin` (negative while it empties).
 * @param {FillLevel} fill @param {number|undefined} perMin
 */
export function timeToEmpty(fill, perMin) {
  if (typeof perMin !== "number" || !(perMin < 0)) return undefined;
  return (60 * Math.max(0, fill.level)) / -perMin;
}

/**
 * The band on Full: [shortest, longest] seconds to full over the last
 * minute's rates [lowest, highest]; undefined without a range that fills.
 * @param {FillLevel} fill @param {[number, number]|undefined} range litres a minute
 * @returns {[number, number]|undefined}
 */
export function fullBand(fill, range) {
  if (!range) return undefined;
  const fast = timeToFull(fill, Math.max(range[0], range[1]));
  const slow = timeToFull(fill, Math.min(range[0], range[1]));
  if (fast === undefined) return undefined;
  return [fast, slow ?? fast];
}

/**
 * The minute ticks on the tank: filling, the levels (% of its capacity) it
 * will be at 1, 2, 3… minutes before it's full, those above where it is now;
 * emptying, the levels 1, 2, 3… minutes from now, those above empty.
 * @param {FillLevel} fill @param {number|undefined} perMin
 * @returns {{min: number, pct: number}[]}
 */
export function minuteTicks(fill, perMin) {
  if (typeof perMin !== "number" || perMin === 0 || !(fill.capacity > 0)) return [];
  /** @type {{min: number, pct: number}[]} */
  const out = [];
  const pct = (/** @type {number} */ litres) => (100 * litres) / fill.capacity;
  for (let min = 1; min <= 60; min++) {
    const litres = perMin > 0 ? fillStop(fill) - min * perMin : fill.level + min * perMin;
    if (perMin > 0 ? litres <= fill.level : litres <= 0) break;
    out.push({ min, pct: pct(litres) });
  }
  return out;
}

// the minute ticks' steps, and how far apart their labels must stay, px
const TICK_STEPS = [1, 2, 3, 5, 10, 15, 20, 30];
export const TICK_GAP_PX = 18;

/**
 * Every how many minutes a tick is labelled so the labels stay apart: the
 * smallest step whose ticks are TICK_GAP_PX or more apart at `pxPerMin`
 * (how far the surface moves in a minute); undefined while it doesn't move.
 * @param {number} pxPerMin
 */
export function tickStep(pxPerMin) {
  if (!(pxPerMin > 0)) return undefined;
  return TICK_STEPS.find((s) => s * pxPerMin >= TICK_GAP_PX) ?? TICK_STEPS[TICK_STEPS.length - 1];
}

/**
 * The call level, % of the tank's capacity, and the seconds until the tank
 * gets there: 0 once it's past, undefined while it doesn't fill.
 * @param {FillLevel} fill @param {number|undefined} perMin
 */
export function callPoint(fill, perMin) {
  const litres = (CALL_PCT / 100) * fillStop(fill);
  const pct = (100 * litres) / fill.capacity;
  if (fill.level >= litres) return { pct, seconds: 0 };
  if (typeof perMin !== "number" || !(perMin > 0)) return { pct, seconds: undefined };
  return { pct, seconds: (60 * (litres - fill.level)) / perMin };
}

/** The segment you're on. @param {SteeringCourse} c */
const currentOf = (c) => (c.current ? c.segments.find((s) => s.i === c.current?.i) : undefined);

/**
 * The lane you're on from the rig to its end ahead: the polyline from the
 * rig's place on it, its length, and the end. Undefined off a lane (a round,
 * the turn, no course).
 * @param {SteeringCourse|undefined} c @param {Rig|undefined} rig
 * @returns {{pts: number[], metres: number, end: [number, number]}|undefined}
 */
export function laneAhead(c, rig) {
  const cur = c && currentOf(c);
  if (!c || !cur || typeof cur.lane !== "number" || cur.pts.length < 4 || !rig) return undefined;
  const p = progressAlong(cur.pts, rig, widthOf(c));
  if (!p.at) return undefined;
  // the polyline in driving order
  const pts = p.fromStart ? cur.pts : reversed(cur.pts);
  const total = lengthOf(pts);
  const from = p.t * total;
  const out = [p.at[0], p.at[1]];
  let walked = 0;
  for (let i = 2; i + 1 < pts.length; i += 2) {
    walked += Math.hypot(pts[i] - pts[i - 2], pts[i + 1] - pts[i - 1]);
    if (walked > from) out.push(pts[i], pts[i + 1]);
  }
  const n = pts.length;
  return { pts: out, metres: Math.max(0, total - from), end: [pts[n - 2], pts[n - 1]] };
}

/** A flat polyline the other way round. @param {number[]} pts */
function reversed(pts) {
  const out = [];
  for (let i = pts.length - 2; i >= 0; i -= 2) out.push(pts[i], pts[i + 1]);
  return out;
}

/**
 * On a headland round: once round its loop from the rig's place on it, the
 * way the rig drives, back to where it is. Undefined off a round.
 * @param {SteeringCourse} c @param {Rig} rig
 * @returns {number[]|undefined}
 */
function lapAhead(c, rig) {
  const cur = currentOf(c);
  if (!cur || typeof cur.round !== "number") return undefined;
  const loop = roundLoopsOf(c).find((l) => l.round === cur.round);
  if (!loop || loop.pts.length < 6) return undefined;
  // the loop closed on its first point
  const closed = loop.pts.concat(loop.pts[0], loop.pts[1]);
  const p = progressAlong(closed, rig, widthOf(c));
  if (!p.at) return undefined;
  const pts = p.fromStart ? closed : reversed(closed);
  const total = lengthOf(pts);
  const from = p.t * total;
  /** @type {number[]} */
  const ahead = [p.at[0], p.at[1]];
  /** @type {number[]} */
  const behind = [];
  let walked = 0;
  for (let i = 2; i + 1 < pts.length; i += 2) {
    walked += Math.hypot(pts[i] - pts[i - 2], pts[i + 1] - pts[i - 1]);
    // the closing point is the first again: walk on from the start
    (walked > from ? ahead : behind).push(pts[i], pts[i + 1]);
  }
  return ahead.concat(behind, p.at[0], p.at[1]);
}

/**
 * The path ahead. On a lane: this lane to its end, the turn, then the next
 * lane in the course's order from its nearer end. On a headland round: once
 * round it ("lap"). `stop` says why it ends: "round" (the next segment is a
 * headland round), "end" (no segment after this one), "lane" (the next
 * lane's far end) or "lap". `laneEnd`: metres to this lane's end (none on a
 * round). `gaps`: the stretches, metres along `pts`, that cut no crop (the
 * turn), in order.
 * @param {SteeringCourse|undefined} c @param {Rig|undefined} rig
 * @returns {{pts: number[], laneEnd: number|undefined, stop: "round"|"end"|"lane"|"lap", gaps: [number, number][]}|undefined}
 */
export function pathAhead(c, rig) {
  if (!c || !rig) return undefined;
  const lap = lapAhead(c, rig);
  if (lap) return { pts: lap, laneEnd: undefined, stop: "lap", gaps: [] };
  const here = laneAhead(c, rig);
  if (!here) return undefined;
  const cur = currentOf(c);
  const at = c.segments.findIndex((s) => s === cur);
  const next = c.segments[at + 1];
  const pts = here.pts.slice();
  if (!next) return { pts, laneEnd: here.metres, stop: "end", gaps: [] };
  if (typeof next.lane !== "number" || next.pts.length < 4) return { pts, laneEnd: here.metres, stop: "round", gaps: [] };
  const [ex, ez] = here.end;
  const n = next.pts.length;
  const nearFirst = Math.hypot(next.pts[0] - ex, next.pts[1] - ez) <= Math.hypot(next.pts[n - 2] - ex, next.pts[n - 1] - ez);
  const lane = nearFirst ? next.pts : reversed(next.pts);
  // the half circle from this lane's end to the next one's start, out ahead
  const m = here.pts.length;
  let dx = here.pts[m - 2] - here.pts[m - 4], dz = here.pts[m - 1] - here.pts[m - 3];
  const dl = Math.hypot(dx, dz) || 1;
  dx /= dl;
  dz /= dl;
  const cx = (ex + lane[0]) / 2, cz = (ez + lane[1]) / 2;
  const r = Math.hypot(ex - cx, ez - cz);
  if (r > 0) {
    const ux = (ex - cx) / r, uz = (ez - cz) / r;
    for (let k = 1; k < TURN_STEPS; k++) {
      const a = (Math.PI * k) / TURN_STEPS;
      pts.push(cx + r * (ux * Math.cos(a) + dx * Math.sin(a)), cz + r * (uz * Math.cos(a) + dz * Math.sin(a)));
    }
  }
  // the turn, from this lane's end to the next one's start, cuts nothing
  const turnFrom = lengthOf(here.pts);
  pts.push(lane[0], lane[1]);
  const turnTo = lengthOf(pts);
  pts.push(...lane.slice(2));
  return { pts, laneEnd: here.metres, stop: "lane", gaps: [[turnFrom, turnTo]] };
}

/**
 * Metres along the path to where `cutting` metres of crop have been cut:
 * the gaps (the turn) are passed over.
 * @param {{gaps: [number, number][]}|undefined} path @param {number} cutting
 */
export function cutAlong(path, cutting) {
  let m = cutting;
  for (const [a, b] of path?.gaps || []) if (m >= a) m += b - a;
  return m;
}

/**
 * The point `metres` along a polyline, undefined past its end.
 * @param {number[]} pts @param {number} metres
 * @returns {[number, number]|undefined}
 */
export function pointAlong(pts, metres) {
  if (pts.length < 2 || !(metres >= 0)) return undefined;
  let walked = 0;
  for (let i = 2; i + 1 < pts.length; i += 2) {
    const len = Math.hypot(pts[i] - pts[i - 2], pts[i + 1] - pts[i - 1]);
    if (walked + len >= metres) {
      const k = len > 0 ? (metres - walked) / len : 0;
      return [pts[i - 2] + (pts[i] - pts[i - 2]) * k, pts[i - 1] + (pts[i + 1] - pts[i - 1]) * k];
    }
    walked += len;
  }
  return metres === 0 ? [pts[0], pts[1]] : undefined;
}

/**
 * Metres to the field's edge straight ahead along the heading (no course),
 * undefined when the line ahead doesn't meet it.
 * @param {number[]} boundary [x1, z1, ...] @param {Rig} rig heading 0 north (−z), clockwise
 */
export function edgeAhead(boundary, rig) {
  const h = ((rig.heading ?? 0) * Math.PI) / 180;
  const hx = Math.sin(h), hz = -Math.cos(h);
  let best = Infinity;
  const n = boundary.length / 2;
  for (let i = 0; i < n; i++) {
    const ax = boundary[2 * i], az = boundary[2 * i + 1];
    const bx = boundary[(2 * i + 2) % (2 * n)], bz = boundary[(2 * i + 3) % (2 * n)];
    const ex = bx - ax, ez = bz - az;
    const den = hx * ez - hz * ex;
    if (Math.abs(den) < 1e-12) continue;
    // rig + t·h = a + s·e
    const t = ((ax - rig.x) * ez - (az - rig.z) * ex) / den;
    const s = ((ax - rig.x) * hz - (az - rig.z) * hx) / den;
    if (t > 0 && s >= 0 && s <= 1) best = Math.min(best, t);
  }
  return Number.isFinite(best) ? best : undefined;
}

/**
 * A trailer's room for the crop: its free litres (to where it stops),
 * those in tanks of the combine's capacity, and in minutes at the fill rate
 * (undefined while the tank doesn't fill).
 * @param {FillLevel} trailer @param {FillLevel} tank @param {number|undefined} perMin
 */
export function roomOf(trailer, tank, perMin) {
  const free = Math.max(0, fillStop(trailer) - trailer.level);
  return {
    free,
    tanks: tank.capacity > 0 ? free / tank.capacity : 0,
    minutes: typeof perMin === "number" && perMin > 0 ? free / perMin : undefined,
  };
}

/**
 * While unloading: whether the trailer takes what's in the tank, and the
 * tanks of room left after it (negative: the trailer is full first).
 * @param {FillLevel} trailer @param {FillLevel} tank
 */
export function fitsTank(trailer, tank) {
  const free = Math.max(0, fillStop(trailer) - trailer.level);
  return { fits: free >= tank.level, spare: tank.capacity > 0 ? (free - tank.level) / tank.capacity : 0 };
}

/** Where `seconds` sits on the timeline, 0..1 (√time, 12 minutes). @param {number} seconds */
export const timelineAt = (seconds) => Math.sqrt(Math.max(0, Math.min(seconds, TIMELINE_S)) / TIMELINE_S);

/**
 * Which side of its mark each label goes: right, unless it would reach the
 * next mark (or the axis's end), then left. Neither may start before the
 * axis (Now) or over the label before. A label that fits neither side is
 * "joined": its words follow the label before, after " · " (the first one
 * goes right whatever). Marks in order along the axis.
 * @param {{x: number, w: number}[]} marks x of the mark, w the label's width, px
 * @param {number} end the axis's end, px
 * @param {number} [gap] between a mark and its label, px
 * @param {number} [joint] the width of " · ", px
 * @returns {("right"|"left"|"joined")[]}
 */
export function labelSides(marks, end, gap = 10, joint = 26) {
  // where the labels so far end
  let taken = 0;
  return marks.map((m, i) => {
    const limit = i + 1 < marks.length ? marks[i + 1].x - gap : end;
    if (m.x + gap >= taken && m.x + gap + m.w <= limit) { taken = m.x + gap + m.w; return "right"; }
    if (m.x - gap - m.w >= taken) { taken = m.x; return "left"; }
    if (i === 0) { taken = m.x + gap + m.w; return "right"; }
    taken += joint + m.w;
    return "joined";
  });
}
