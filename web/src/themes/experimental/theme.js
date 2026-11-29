// @ts-check
// Experimental (specs/0023): screens designed from a blank slate rather
// than from a real terminal, in a raw cockpit look: B612 type, plain rules,
// boxed readouts, keys that say what they do in words (no icons, no lamps).
// The chrome carries New Holland style's information; only the Harvester
// page is designed, every other screen shows a "not designed yet" note
// with the chrome around it. Data only: themes/render.js draws it,
// theme.css styles it per palette.

// the tab bar's readout on every screen: one boxed row
const READOUT = [
  { widget: "speed", variant: "box" },
  { widget: "fuel", variant: "box" },
  { widget: "def", variant: "box" },
  { widget: "wear", variant: "box" },
  { widget: "engineTemp", variant: "box" },
];

// a screen this theme hasn't designed yet: the note, the column beside it
const NOT_DESIGNED = [{ widget: "notDesigned" }, { controls: /** @type {const} */ (true) }];

/** @type {import("../render.js").Theme} */
export default {
  id: "experimental",
  label: "Experimental",
  note: "Raw cockpit look, designed from a blank slate",
  palettes: ["day", "night"],
  css: "src/themes/experimental/theme.css",
  chrome: {
    status: {
      start: [{ widget: "mapName", variant: "text" }, { widget: "alerts", variant: "words" }, "protocolError"],
      centre: ["dayClock"],
      end: [{ widget: "weatherNow", variant: "words" }, { widget: "money", variant: "text" },
        { widget: "connection", variant: "lamp" }, { widget: "fullscreen", variant: "words" }],
    },
    // New Holland style's actions and states (specs 0012, 0016, 0020), in two columns
    controls: [
      { label: "Lights", controls: ["lights", "highBeam", "beacon", "hazard", "turnLeft", "turnRight"] },
      { label: "Drive", controls: ["cruiseDown", "cruiseUp", "cruise", "engineOn", "aiWorker", "attach"] },
    ],
    keys: "words",
  },
  screens: [
    { id: "map", label: "Map", slots: NOT_DESIGNED, readout: READOUT },
    { id: "vehicle", label: "Vehicle", choice: "Tractor", slots: NOT_DESIGNED, readout: READOUT },
    { id: "loader", label: "Loader", tab: "vehicle", choice: "Loader", when: "loader", slots: NOT_DESIGNED, readout: READOUT },
    {
      // the Harvester page (specs/0023): the deck, then the column; the
      // readout's speed carries the header's limit
      id: "harvester", label: "Harvester", tab: "vehicle", choice: "Harvester", when: "harvester",
      slots: [{ widget: "harvestDeck" }, { controls: true }],
      readout: [{ widget: "harvestSpeed" }, ...READOUT.slice(1)],
    },
    { id: "gps", label: "GPS", slots: NOT_DESIGNED, readout: READOUT },
    { id: "contracts", label: "Contracts", count: "contracts", slots: NOT_DESIGNED, readout: READOUT },
  ],
};
