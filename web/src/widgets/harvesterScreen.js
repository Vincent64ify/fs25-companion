// @ts-check
// The Harvester page's rules (specs/0001-harvester-screen.md), shared by both
// themes' pages: New Holland style's (widgets/harvestCards.js, revision 4)
// and Experimental's (widgets/harvestDeck.js, spec 0023).
// - harvestRig: the combine and its header, on the front or towed behind
//   (on its trailer, on its own wheels); rigLine says where.
// - harvestJob: Harvesting · crop, Ready or Standing.
// - grainTankState: the tank's litres, rate, time left and Call a trailer.
// - yieldShown, combineStats: the yield (Precision Farming's, else our own
//   estimate, createYieldEstimate) and the throughput.
// Data: the vehicles topic's combine (fills with massPerLiter, crop,
// hectares, Precision Farming's yield, carried) and its implements
// (category, speedLimit, workWidth), and the cab's rig (pipe, straw,
// turnedOn, lowered, fold, joint).

import { cabOf, controlledVehicle, cropTitle, entryModel, fillMax, fillPct, fillStop, fillsOf, harvestRig, vehicleKind,
} from "../data/selectors.js";
import { areaUnit, areaValue, perAreaValue } from "../data/units.js";
import { timeLeft } from "../data/rates.js";
import { fmt } from "../ui/dom.js";

export { harvestRig };

/** @typedef {import("../types.js").Vehicle} Vehicle */
/** @typedef {import("../data/selectors.js").Fill} Fill */
/** @typedef {import("../data/units.js").Units} Units */
/** @typedef {{tPerHa: number, ha: number}} YieldEstimate */

// the tank this full (of where it stops), or full this soon, calls a trailer
const CALL_TRAILER_PCT = 80;
const CALL_TRAILER_MIN = 3;
// the yield estimate shows from this much area counted
export const YIELD_MIN_HA = 0.05;
// moving: harvesting, not standing with the thresher on
const MOVING_KMH = 0.5;

/** A combine: what the Vehicle tab shows the Harvester screen for. @param {Vehicle|undefined} v */
export const isHarvester = (v) => !!v && vehicleKind(v) === "harvester";

/**
 * The band's rig line: the combine's model and where its header is ("CR11
 * with FD250"; "CR11 · FD250 on its trailer"; "CR11 · FD250 behind,
 * transport"); the model alone without a header.
 * @param {Vehicle|undefined} v @param {any} cab
 */
export function rigLine(v, cab) {
  if (!isHarvester(v)) return "";
  const r = harvestRig(cab, v);
  const model = entryModel(/** @type {any} */ (r.head || { depth: 0 }), v);
  if (r.where === "front") return `${model} with ${r.headerName}`;
  if (r.where === "trailer") return `${model} · ${r.headerName || "the header"} on its trailer`;
  if (r.where === "transport") return `${model} · ${r.headerName} behind, transport`;
  return model;
}

/** The combine's grain tank: its first fill unit. @param {Vehicle|undefined} v */
const grainFill = (v) => fillsOf(/** @type {any} */ (v))[0];

/**
 * The job: Harvesting · crop only with the thresher on, the header lowered
 * and the combine moving; Ready with the thresher on otherwise; Standing.
 * @param {Vehicle|undefined} v
 * @param {any} cab
 * @returns {{text: string, state: "harvesting"|"ready"|"standing"|"none"}}
 */
export function harvestJob(v, cab) {
  if (!isHarvester(v)) return { text: "Get in a combine to see it here", state: "none" };
  const { head, header } = harvestRig(cab, v);
  if (!head?.turnedOn) return { text: "Standing", state: "standing" };
  if (header?.lowered && (v?.speed ?? 0) > MOVING_KMH) {
    const crop = cropTitle(v);
    return { text: crop ? `Harvesting · ${crop}` : "Harvesting", state: "harvesting" };
  }
  return { text: "Ready", state: "ready" };
}

/**
 * The grain tank: its litres (and tonnes), how fast it fills, when it's
 * full, and whether to call a trailer: at 80% of where it stops (its
 * capacity, or its weight limit), 3 minutes before full, or at MAX.
 * @param {Fill} fill
 * @param {number|undefined} perMin litres a minute over the last minute
 */
export function grainTankState(fill, perMin) {
  const filling = typeof perMin === "number" && perMin > 0;
  const left = filling ? timeLeft(fill, perMin) : undefined;
  const ofStop = (100 * fill.level) / fillStop(fill);
  const mass = /** @type {any} */ (fill).massPerLiter;
  const tonnes = typeof mass === "number" && fill.level > 0 ? ` · ${fmt(fill.level * mass, 1)} t` : "";
  return {
    pct: fillPct(fill),
    litres: `${Math.round(fill.level).toLocaleString()} / ${Math.round(fill.capacity).toLocaleString()} L${tonnes}`,
    rate: filling ? `Filling at about ${Math.round(/** @type {number} */ (perMin)).toLocaleString()} L/min` : undefined,
    left,
    call: fillMax(fill) || ofStop >= CALL_TRAILER_PCT || (!!left && left.minutes <= CALL_TRAILER_MIN),
  };
}

/**
 * The yield: Precision Farming's when it's there, else our estimate (≈),
 * "–" before there's enough of it. t/ha, or t/ac with acres.
 * @param {Vehicle|undefined} v
 * @param {YieldEstimate|undefined} est
 * @param {Units} units
 */
export function yieldShown(v, est, units) {
  const y = /** @type {any} */ (v)?.yield;
  const unit = `t/${areaUnit(units)}`;
  if (y && typeof y.tPerHa === "number") {
    return { value: fmt(perAreaValue(y.tPerHa, units), 1), unit,
      sub: typeof y.pct === "number" ? `${Math.round(y.pct)}% of potential` : "Precision Farming" };
  }
  return { value: est ? `≈ ${fmt(perAreaValue(est.tPerHa, units), 1)}` : "–", unit, sub: "estimate, no Precision Farming" };
}

/**
 * The Combine card's stats: Yield, Throughput (t/h from the last minute's
 * rate, "0" while not filling, "–" and "measuring…" while it rises without
 * a rate yet, "–" without the crop's mass), This run and Total.
 * @param {Vehicle|undefined} v
 * @param {number|undefined} perMin
 * @param {YieldEstimate|undefined} est
 * @param {Units} units
 * @param {boolean} [rising] the level went up over the last seconds
 * @returns {{id: string, label: string, value: string, unit: string, sub: string}[]}
 */
export function combineStats(v, perMin, est, units, rising = false) {
  const y = yieldShown(v, est, units);
  const mass = /** @type {any} */ (grainFill(v))?.massPerLiter;
  const measuring = rising && !(typeof perMin === "number" && perMin > 0);
  const tph = typeof mass !== "number" || measuring ? undefined
    : typeof perMin === "number" && perMin > 0 ? (perMin * 60 * mass) : 0;
  const ha = /** @type {any} */ (v)?.hectares;
  const area = (/** @type {unknown} */ x) => (typeof x === "number" ? areaValue(x, units).toFixed(2) : "–");
  return [
    { id: "yield", label: "Yield", value: y.value, unit: y.unit, sub: y.sub },
    { id: "throughput", label: "Throughput", value: tph === undefined ? "–" : tph === 0 ? "0" : fmt(tph, 1), unit: "t/h",
      sub: measuring ? "measuring…" : "last minute" },
    { id: "run", label: "This run", value: area(ha?.run), unit: areaUnit(units), sub: "since you got in" },
    { id: "total", label: "Total", value: area(ha?.total), unit: areaUnit(units), sub: "this combine" },
  ];
}

/**
 * Our yield estimate without Precision Farming: the grain that went into
 * the tank this run (litres × the crop's mass per litre) over the area done
 * meanwhile, both counted only while the tank rises with the pipe in, so
 * unloading on the move doesn't pull it down. Starts again in another
 * vehicle or when the game's run starts again.
 * @param {{get: (key: string) => any, subscribe: (key: string, fn: () => void) => any}} store
 */
export function createYieldEstimate(store) {
  /** @type {unknown} */
  let vehicleId;
  /** @type {{level: number, run: number}|undefined} */
  let last;
  let tonnes = 0;
  let ha = 0;
  store.subscribe("vehicles", () => {
    const v = controlledVehicle(store);
    if (v?.id !== vehicleId) {
      vehicleId = v?.id;
      last = undefined;
      tonnes = 0;
      ha = 0;
    }
    const fill = grainFill(v);
    const run = /** @type {any} */ (v)?.hectares?.run;
    if (!fill || typeof run !== "number") { last = undefined; return; }
    const mass = /** @type {any} */ (fill).massPerLiter;
    const pipeOut = harvestRig(cabOf(store)).head?.pipe?.out === true;
    if (last) {
      const dl = fill.level - last.level;
      const dha = run - last.run;
      if (dha < 0) {
        tonnes = 0;
        ha = 0;
      } else if (dl > 0 && !pipeOut && typeof mass === "number") {
        tonnes += dl * mass;
        ha += dha;
      }
    }
    last = { level: fill.level, run };
  });
  return {
    /** @returns {YieldEstimate|undefined} */
    get: () => (ha >= YIELD_MIN_HA - 1e-9 ? { tPerHa: tonnes / ha, ha } : undefined),
  };
}

/** @type {WeakMap<object, ReturnType<typeof createYieldEstimate>>} */
const estimates = new WeakMap();

/** The store's yield estimate, made on first use. @param {Parameters<typeof createYieldEstimate>[0]} store */
export function yieldOf(store) {
  let est = estimates.get(store);
  if (!est) {
    est = createYieldEstimate(store);
    estimates.set(store, est);
  }
  return est;
}
