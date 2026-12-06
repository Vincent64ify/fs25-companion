// @ts-check
// New Holland style's Harvester page (spec 0001 revision 4, "A · Three
// cards"; look in docs/THEMES.md, Harvester page): the Experimental page's
// information (spec 0023) in the Loader page's finish. Top to bottom:
// - the band: the job and the rig line (where the header is), then
//   Steering, the field and the contract (or the yield);
// - three cards side by side: the grain tank (a standing meter with the
//   call level), the map (spec 0023's, its Field / Auto / Close switch in
//   its head, the view and the scale in its foot) and the trailer (who and
//   where, its fill line counted in tankfuls, the room, the pipe);
// - the timeline (the next 12 minutes), the trailer's room a green stretch
//   of its axis ending in "Trailer full";
// - one row of tiles: Thresher, Header, Pipe, Fold, Straw, Detach.
// The numbers, the map and the timeline's marks are the Experimental
// page's (widgets/harvestDeck.js): one place for the predictions.

import { fillStop } from "../data/selectors.js";
import { clockText } from "../data/harvestForecast.js";
import { fmt, h } from "../ui/dom.js";
import { icon } from "../ui/icons.js";
import { controlTiles } from "./controls.js";
import { drawTimelineMarks, harvestNow, keyWrong, pageParts, timelineAxis, timelineOf, trailerLine } from "./harvestDeck.js";
import { rigLine } from "./harvesterScreen.js";

// a timeline label's character, px (13 px bold)
const LABEL_CHAR_PX = 7.6;
// the fill line's mass shows its % from this tall
const MASS_LABEL_PCT = 14;

/** "6,960 L" @param {number} litres */
const litres = (litres) => `${Math.round(litres).toLocaleString()} L`;

/** A readout of the band: its label over its value. @param {string} id */
function readout(id) {
  const label = h("span");
  const value = h("b");
  const el = h("div", { className: "harv-ro" }, label, value);
  el.dataset.ro = id;
  return {
    el,
    /** @param {string} l @param {string} v */
    set(l, v) {
      if (label.textContent !== l) label.textContent = l;
      if (value.textContent !== v) value.textContent = v;
    },
  };
}

/**
 * The page. Besides the widget options it takes harvestDeck's PageOptions,
 * for the tests.
 * @type {import("./widget.js").CreateWidget}
 */
export function harvestCards(store, opts = {}) {
  const { deps, mapPart, watchSize, send } = pageParts(store, /** @type {any} */ (opts), () => render());

  // the band
  const job = h("h1", { className: "harv-job" });
  const rig = h("p", { className: "harv-rig" });
  const steer = readout("steer"), field = readout("field"), deal = readout("deal");
  const band = h("section", { className: "harv-band" }, h("div", { className: "harv-band-text" }, job, rig),
    h("div", { className: "harv-ros" }, steer.el, field.el, deal.el));
  band.setAttribute("aria-label", "Harvest");

  // the grain tank
  const tankPct = h("b", { className: "harv-tank-pct" });
  const vgFill = h("i");
  const vgCall = h("div", { className: "harv-vg-call" }, h("span", { text: "Call" }));
  const vg = h("div", { className: "harv-vg" }, vgFill, vgCall);
  const tankTime = h("div", { className: "harv-tank-time" });
  const tankLitres = h("span", { className: "harv-tank-litres" });
  const tankRate = h("span", { className: "harv-tank-rate" });
  const pill = h("span", { className: "harv-pill", text: "Call a trailer" });
  const tankCard = h("section", { className: "harv-card harv-tank-card" }, h("span", { className: "harv-cap", text: "Grain tank" }),
    h("div", { className: "harv-tv" }, tankPct, h("span", { text: "%" })), vg, tankTime,
    h("div", { className: "harv-tank-lines" }, tankLitres, tankRate), pill);
  tankCard.setAttribute("aria-label", "Grain tank");

  // the map: the field and the switch in its head, the view and the scale in its foot
  const mapField = h("span", { className: "harv-cap harv-map-field" });
  mapPart.view.classList.add("harv-switch");
  const mapCard = h("section", { className: "harv-card harv-map-card" },
    h("div", { className: "harv-map-head" }, mapField, mapPart.view), mapPart.body,
    h("div", { className: "harv-map-foot" }, mapPart.tag, mapPart.orient, mapPart.scale));
  mapCard.setAttribute("aria-label", "Map");

  // the trailer
  const trlName = h("div", { className: "harv-trl-name" });
  const trlWhere = h("div", { className: "harv-trl-where" });
  const who = h("div", { className: "harv-who" }, h("span", { className: "readout-badge" }, icon("trailer")),
    h("span", { className: "harv-who-text" }, trlName, trlWhere));
  const fl = h("div", { className: "harv-fl" });
  const countBig = h("span", { className: "harv-count-big" });
  const countUnit = h("span", { className: "harv-count-unit" });
  const countSub = h("span", { className: "harv-count-sub" });
  const rows = h("div", { className: "harv-trl-rows" });
  const count = h("div", { className: "harv-tm" }, countBig, h("div", { className: "harv-count-words" }, countUnit, countSub), rows);
  const tb = h("div", { className: "harv-tb" }, fl, count);
  const empty = h("div", { className: "harv-empty" }, h("b", { text: "No trailer needed" }),
    h("span", { text: "The nearest one shows again once you harvest" }));
  const pipeText = h("span", { className: "harv-pipe-text" });
  const pipe = h("div", { className: "harv-pipe" }, icon("pipe"), pipeText);
  const also = h("div", { className: "harv-also-list" });
  const trailerCard = h("section", { className: "harv-card harv-trailer-card" }, who, tb, empty, pipe, also);
  trailerCard.setAttribute("aria-label", "Trailer");

  // the timeline
  const { axis, lineMarks } = timelineAxis();
  const tlEmpty = h("div", { className: "harv-timeline-empty", text: "Nothing due while you aren't harvesting" });
  const timeline = h("section", { className: "harv-card harv-timeline" }, axis, tlEmpty);
  timeline.setAttribute("aria-label", "The next 12 minutes");

  // the tiles, one short row; orange when wrong for the moment
  const tiles = controlTiles(["thresher", "header", "pipe", "fold", "straw", "detach"], store, send, { wrong: keyWrong });
  tiles.classList.add("harv-tiles");
  tiles.dataset.short = "true";

  const root = h("section", { className: "harv-page" }, band,
    h("div", { className: "harv-body" }, tankCard, mapCard, trailerCard), timeline, tiles);
  root.setAttribute("aria-label", "Harvester");
  if (opts.id) root.id = opts.id;

  let axisW = 0;
  watchSize(axis, (w) => { axisW = w; render(); });

  function render() {
    const m = harvestNow(store, deps);
    root.dataset.empty = String(!m);
    if (!m) {
      job.textContent = "Get in a combine to see it here";
      rig.textContent = "";
      return;
    }
    const { fill, pct, unloading, perMin, panel } = m;

    // the band
    job.textContent = m.discharging ? (m.crop ? `Unloading · ${m.crop}` : "Unloading") : m.job.text;
    rig.textContent = rigLine(m.v, m.cab);
    steer.set("Steering", m.steer.where);
    steer.el.dataset.on = String(m.steer.on);
    if (m.field && m.course) {
      field.set(`${m.field.id !== undefined ? `Field ${m.field.id}` : "Field"}${m.field.minutes !== undefined ? ` · ${Math.round(m.field.minutes)} min` : ""}`,
        m.field.pct !== undefined ? `${m.field.pct} %` : "–");
    } else if (m.field) {
      field.set(`Field ${m.field.id}`, m.field.share !== undefined ? `≈ ${Math.round(m.field.share)} %` : "–");
    } else field.set("No field", "–");
    deal.el.dataset.lim = String(!!m.contract);
    if (m.contract) {
      const { dep, exp, minutes } = m.contract;
      deal.set(`Contract${minutes !== undefined ? ` · ${Math.floor(minutes / 60)} h ${String(minutes % 60).padStart(2, "0")}` : ""}`,
        `${fmt(dep, 1)} / ${fmt(exp, exp < 10 ? 1 : 0)} kL`);
    } else deal.set(`Yield · ${m.tph.value} t/h`, `${m.yieldNow.value} ${m.yieldNow.unit}`);

    // the tank
    tankPct.textContent = fill ? String(Math.round(pct)) : "–";
    vgFill.style.height = `${pct}%`;
    vg.dataset.warn = String(m.warn);
    vgCall.hidden = unloading || !m.call;
    if (m.call) vgCall.style.bottom = `${m.call.pct}%`;
    tankTime.textContent = m.toFull !== undefined ? `Full ≈ ${clockText(m.toFull)}`
      : m.toEmpty !== undefined ? `Empty in ${clockText(m.toEmpty)}` : "–";
    tankTime.dataset.warn = String(m.warn);
    tankLitres.textContent = fill ? `${Math.round(fill.level).toLocaleString()} / ${litres(fill.capacity)}` : "";
    tankRate.textContent = typeof perMin === "number"
      ? (perMin > 0 ? `${Math.round(perMin).toLocaleString()} L/min` : `≈ ${fmt(-perMin / 1000, 0)} kL/min out`)
      : (m.harvesting && m.rising) || (unloading && m.discharging) ? "measuring…" : "";
    pill.hidden = !m.warn;

    // the trailer: none in reach while standing needs none
    const standing = panel.state === "none" && m.job.state === "standing";
    const none = panel.state === "none" && !standing;
    trailerCard.dataset.state = standing ? "standing" : panel.state;
    trlName.textContent = standing ? "Trailer" : none ? "No trailer" : panel.name;
    trlWhere.textContent = standing ? "Not harvesting" : none ? "None within 300 m" : panel.where;
    empty.hidden = !standing;
    tb.hidden = standing;
    pipe.hidden = standing;
    fl.dataset.none = String(none);
    /** @type {HTMLElement[]} */
    const parts = [];
    if (panel.fill) {
      const flTall = fl.clientHeight;
      const line = trailerLine({ fill: panel.fill, tank: fill || { level: 0, capacity: 0 }, flowing: unloading && panel.state === "under" });
      const mass = h("div", { className: "harv-fl-mass" }, ...(line.mass >= MASS_LABEL_PCT
        ? [h("b", { text: String(Math.round(line.mass)) }), h("small", { text: "%" })] : []));
      mass.style.height = `${line.mass}%`;
      parts.push(mass);
      for (const t of line.ticks) {
        const tick = h("i", { className: "harv-fl-tick" });
        tick.style.bottom = `${t}%`;
        parts.push(tick);
      }
      if (fill && line.now) {
        const now = h("div", { className: "harv-fl-now", text: line.now.label });
        now.style.bottom = `${line.now.from}%`;
        now.style.height = `${line.now.to - line.now.from}%`;
        now.dataset.over = String(line.now.over);
        // its words only where they fit (two short lines)
        now.dataset.quiet = String(flTall * (line.now.to - line.now.from) / 100 < 36);
        parts.push(now);
      }
      if (fill && line.rest) {
        const rest = h("div", { className: "harv-fl-rest", text: line.rest.label });
        rest.style.bottom = `${line.rest.from}%`;
        rest.style.height = `${line.rest.to - line.rest.from}%`;
        rest.dataset.quiet = String(flTall * (line.rest.to - line.rest.from) / 100 < 18);
        parts.push(rest);
      }
      if (line.stop < 100) {
        const stop = h("div", { className: "harv-fl-stop" });
        stop.style.height = `${100 - line.stop}%`;
        parts.push(stop);
      }
    }
    fl.replaceChildren(...parts);
    // the count: the room in tanks; Fits / Full while unloading; 0 in reach
    const room = panel.room;
    const pillWord = room.big === "Fits" || room.big === "Full";
    countBig.dataset.pill = String(pillWord);
    countBig.dataset.tone = none ? "amber" : room.tone;
    if (none) {
      countBig.textContent = "0";
      countUnit.textContent = "in reach";
      countSub.textContent = m.toFull !== undefined ? `Full in ${clockText(m.toFull)}, then the harvest stops` : "Call one now";
    } else {
      countBig.textContent = room.big;
      countUnit.textContent = room.big === "Fits" ? "this tank" : pillWord ? room.unit.toLowerCase() : room.unit;
      countSub.textContent = room.sub;
    }
    rows.replaceChildren(...(panel.fill ? [["In it", litres(panel.fill.level)], ["Stops at", litres(fillStop(panel.fill))]] : [])
      .map(([k, v]) => h("div", { className: "harv-trl-row" }, h("span", { text: k }), h("b", { text: v }))));
    pipeText.textContent = panel.pipe.text;
    pipe.dataset.tone = panel.pipe.tone;
    also.replaceChildren(...(standing ? [] : panel.also).map((a) => h("div", { className: "harv-also" },
      h("span", { text: "Also" }), h("b", { text: a.name }), h("span", { className: "harv-also-line", text: a.line }))));

    // the timeline: nothing due while not harvesting
    const idle = !m.harvesting && !unloading;
    axis.hidden = idle;
    tlEmpty.hidden = !idle;
    const r = m.room;
    const roomBar = !r ? undefined : r.unloading
      ? { seconds: r.seconds, label: r.fits ? `After this tank · room for ${fmt(r.spare, 1)} more` : "Trailer full first" }
      : { seconds: r.seconds, label: `Trailer full ${clockText(r.seconds)}` };
    drawTimelineMarks(lineMarks, timelineOf({ ...m.marks, room: roomBar }), axisW, LABEL_CHAR_PX);
    // the room's label: over the axis at its end like a mark (turned back
    // when it doesn't fit after it), or under the ticks while unloading
    const bar = /** @type {HTMLElement|null} */ (lineMarks.querySelector(".hd-room-bar"));
    if (bar && roomBar && bar.dataset.dashed !== "true") {
      bar.dataset.end = r?.unloading ? "under" : "mark";
      const after = axisW * (1 - parseFloat(bar.style.width) / 100);
      bar.dataset.flip = String(after < roomBar.label.length * LABEL_CHAR_PX + 12);
    }

    // the map
    mapField.textContent = m.fieldId !== undefined ? `Field ${m.fieldId}` : "No field";
    mapPart.draw(m);
  }

  for (const topic of ["vehicles", "cab", "steering_course", "contracts", "env", "field_outlines"]) store.subscribe(topic, render);
  return root;
}
