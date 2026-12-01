// @ts-check
// Estimates from the dashboard alone (docs/THEMES.md, Tool cards):
// how fast each tank fills or empties, from its level over the last 60 s,
// and the area each tool has worked since it was attached (or the page
// opened). Nothing here comes from the game but the levels, the speed and
// the working width.
//
// A rate is the slope of a straight line through the last minute's levels
// (least squares). It's hidden (undefined) while there's under 20 s of
// samples, when the line fits badly (unsteady: a refill, stop and go) or
// when the level barely moves.

import { bandsOf, cabOf, controlledVehicle, implementsOf, isWorking, rigEntry, workToolsOf } from "./selectors.js";

export const RATE_WINDOW_MS = 60000;
export const RATE_MIN_SPAN_MS = 20000;
const MIN_SAMPLES = 8;
// a level higher than this long ago is rising (rates.rising)
const RISE_MS = 5000;
// how well the line must fit (R²)
const MIN_FIT = 0.8;
// gaps longer than this don't count as working time for the area
const MAX_STEP_MS = 2000;
// the recent rate (unloading): the last 4 s, 4 samples over 1.5 s at least
// (the vehicles topic comes twice a second)
const RECENT_MS = 4000;
const RECENT_MIN = 4;
const RECENT_SPAN_MS = 1500;

/** @typedef {{t: number, level: number}} Sample */

/**
 * Litres per minute through the samples (negative: emptying), or undefined
 * when there's too little, it's unsteady or it doesn't move.
 * @param {Sample[]} samples oldest first, t in ms
 * @param {number} capacity
 * @returns {number|undefined}
 */
export function fitRate(samples, capacity) {
  const n = samples.length;
  if (n < MIN_SAMPLES || samples[n - 1].t - samples[0].t < RATE_MIN_SPAN_MS) return undefined;
  let mt = 0;
  let ml = 0;
  for (const s of samples) { mt += s.t; ml += s.level; }
  mt /= n;
  ml /= n;
  let stt = 0;
  let stl = 0;
  let sll = 0;
  for (const s of samples) {
    stt += (s.t - mt) ** 2;
    stl += (s.t - mt) * (s.level - ml);
    sll += (s.level - ml) ** 2;
  }
  if (stt === 0 || sll === 0) return undefined;
  const fit = (stl * stl) / (stt * sll);
  const perMin = (stl / stt) * 60000;
  // under 0.1 % of the tank a minute: as good as standing still
  if (fit < MIN_FIT || Math.abs(perMin) < capacity * 0.001) return undefined;
  return perMin;
}

/**
 * Litres per minute over the last few seconds alone (specs/0023: a pipe
 * empties a tank in well under the minute's line): the straight line
 * through the samples of the last RECENT_MS, at least RECENT_MIN of them
 * over RECENT_SPAN_MS; undefined with fewer or when it barely moves.
 * @param {Sample[]} samples oldest first, t in ms
 * @param {number} capacity
 * @returns {number|undefined}
 */
export function recentRate(samples, capacity) {
  const n = samples.length;
  if (!n) return undefined;
  const last = samples[n - 1].t;
  const list = samples.filter((s) => s.t >= last - RECENT_MS);
  if (list.length < RECENT_MIN || last - list[0].t < RECENT_SPAN_MS) return undefined;
  let mt = 0, ml = 0;
  for (const s of list) { mt += s.t; ml += s.level; }
  mt /= list.length;
  ml /= list.length;
  let stt = 0, stl = 0;
  for (const s of list) { stt += (s.t - mt) ** 2; stl += (s.t - mt) * (s.level - ml); }
  if (stt === 0) return undefined;
  const perMin = (stl / stt) * 60000;
  return Math.abs(perMin) < capacity * 0.001 ? undefined : perMin;
}

/**
 * The lowest and highest rate through the last minute (specs/0023, the
 * band on Full): the rate of every stretch of RATE_MIN_SPAN_MS in the
 * samples, those that fit; undefined without one.
 * @param {Sample[]} samples oldest first, t in ms
 * @param {number} capacity
 * @returns {[number, number]|undefined}
 */
export function rateRange(samples, capacity) {
  let lo = Infinity, hi = -Infinity;
  let end = 0;
  for (let start = 0; start < samples.length; start++) {
    while (end < samples.length && samples[end].t - samples[start].t < RATE_MIN_SPAN_MS) end++;
    if (end >= samples.length) break;
    const r = fitRate(samples.slice(start, end + 1), capacity);
    if (r === undefined) continue;
    lo = Math.min(lo, r);
    hi = Math.max(hi, r);
  }
  return lo <= hi ? [lo, hi] : undefined;
}

/**
 * Minutes until the tank is empty (rate < 0) or full (rate > 0): full at
 * its weight limit (the Trailer Fill Limit), else at its capacity.
 * @param {{level: number, capacity: number, limit?: number}} fill
 * @param {number|undefined} rate litres per minute
 * @returns {{minutes: number, full: boolean}|undefined}
 */
export function timeLeft(fill, rate) {
  if (rate === undefined || rate === 0) return undefined;
  const full = rate > 0;
  const top = typeof fill.limit === "number" && fill.limit < fill.capacity ? fill.limit : fill.capacity;
  const litres = full ? top - fill.level : fill.level;
  if (litres <= 0) return undefined;
  return { minutes: litres / Math.abs(rate), full };
}

/** "≈ 12 min", "≈ 1 h 05 min", "< 1 min". @param {number} minutes */
export function minutesText(minutes) {
  if (minutes < 1) return "< 1 min";
  const m = Math.round(minutes);
  if (m < 60) return `≈ ${m} min`;
  return `≈ ${Math.floor(m / 60)} h ${String(m % 60).padStart(2, "0")} min`;
}

/** the key of one fill unit: its owner's id (the vehicle or a tool) and unit */
export const fillKey = (/** @type {number|string|undefined} */ owner, /** @type {any} */ fill, /** @type {number} */ i) =>
  `${owner}:${fill.unit ?? i}`;

/**
 * The estimates for one store, kept as the vehicles topic comes in.
 * @param {{get: (key: string) => any, subscribe: (key: string, fn: () => void) => any}} store
 * @param {() => number} [now] ms
 */
export function createRates(store, now = () => performance.now()) {
  /** @type {Map<string, Sample[]>} */
  const levels = new Map();
  /** @type {Map<number, number>} tool id -> hectares */
  const areas = new Map();
  /** @type {unknown} */
  let vehicleId;
  let lastAt = 0;

  store.subscribe("vehicles", () => {
    const v = controlledVehicle(store);
    const t = now();
    if (v?.id !== vehicleId) {
      vehicleId = v?.id;
      levels.clear();
      areas.clear();
      lastAt = t;
      if (!v) return;
    }
    if (!v) return;
    const seen = new Set();
    /** @param {number|string|undefined} owner @param {any} fills */
    const sample = (owner, fills) => {
      (Array.isArray(fills) ? fills : []).forEach((f, i) => {
        if (!f || !(f.capacity > 0)) return;
        const key = fillKey(owner, f, i);
        seen.add(key);
        const list = levels.get(key) || [];
        list.push({ t, level: f.level || 0 });
        while (list.length && list[0].t < t - RATE_WINDOW_MS) list.shift();
        levels.set(key, list);
      });
    };
    sample(v.id, v.fills);
    const cab = cabOf(store);
    const dt = Math.min(t - lastAt, MAX_STEP_MS);
    const ids = new Set();
    for (const impl of implementsOf(v)) sample(impl.id, impl.fills);
    // the tools that work, a self-propelled sprayer's own boom too (workToolsOf)
    for (const impl of workToolsOf(v)) {
      if (typeof impl.id !== "number") continue;
      ids.add(impl.id);
      // working as the cab has it now (selectors' isWorking), over its
      // bands' width: a butterfly mower's wings both count (specs/0013)
      const entry = rigEntry(cab, impl.id);
      const width = bandsOf(impl, entry).reduce((sum, b) => sum + b.w, 0);
      if (isWorking(entry, impl) && width > 0 && (v.speed ?? 0) > 0.5 && dt > 0) {
        const ha = ((v.speed ?? 0) / 3.6) * (dt / 1000) * width / 10000;
        areas.set(impl.id, (areas.get(impl.id) || 0) + ha);
      }
    }
    lastAt = t;
    for (const key of levels.keys()) if (!seen.has(key)) levels.delete(key);
    // detached: its run is over
    for (const id of areas.keys()) if (!ids.has(id)) areas.delete(id);
  });

  return {
    /**
     * Litres per minute for one fill unit, undefined when there's no steady rate.
     * @param {number|string|undefined} owner @param {any} fill @param {number} i its index
     */
    rate(owner, fill, i) {
      const list = levels.get(fillKey(owner, fill, i));
      return list ? fitRate(list, fill.capacity) : undefined;
    },
    /**
     * Litres per minute over the last few seconds (recentRate): unloading.
     * @param {number|string|undefined} owner @param {any} fill @param {number} i its index
     */
    recent(owner, fill, i) {
      const list = levels.get(fillKey(owner, fill, i));
      return list ? recentRate(list, fill.capacity) : undefined;
    },
    /**
     * The lowest and highest rate through the last minute (rateRange).
     * @param {number|string|undefined} owner @param {any} fill @param {number} i its index
     */
    range(owner, fill, i) {
      const list = levels.get(fillKey(owner, fill, i));
      return list ? rateRange(list, fill.capacity) : undefined;
    },
    /**
     * Whether the level went up over the last few seconds: filling, even
     * before there's enough history for a rate.
     * @param {number|string|undefined} owner @param {any} fill @param {number} i its index
     */
    rising(owner, fill, i) {
      const list = levels.get(fillKey(owner, fill, i));
      if (!list || list.length < 2) return false;
      const last = list[list.length - 1];
      const ref = list.find((s) => s.t >= last.t - RISE_MS) || list[0];
      return ref !== last && last.level > ref.level;
    },
    /** Hectares the tool has worked this run, undefined before any. @param {number|undefined} id */
    area: (id) => (id === undefined ? undefined : areas.get(id)),
  };
}

/** @type {WeakMap<object, ReturnType<typeof createRates>>} */
const shared = new WeakMap();

/**
 * The store's estimates, made on first use.
 * @param {Parameters<typeof createRates>[0]} store
 */
export function ratesOf(store) {
  let rates = shared.get(store);
  if (!rates) {
    rates = createRates(store);
    shared.set(store, rates);
  }
  return rates;
}
