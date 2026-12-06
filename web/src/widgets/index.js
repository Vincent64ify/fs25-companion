// @ts-check
// Every widget by id: the names themes use in their layouts.

import * as vehicle from "./vehicle.js";
import * as farm from "./farm.js";
import { implementsWidget } from "./implements.js";
import { alerts, connection, protocolError } from "./status.js";
import { loadCard, rigStrip, sessionLog, sessionStrip, targetCard } from "./vehicleScreen.js";
import { toolCards, toolsAll, toolsAlso } from "./vehicleTools.js";
import { fieldPanel } from "./fieldPanel.js";
import { harvestCards } from "./harvestCards.js";
import { fullscreen } from "./screen.js";
import { contractsScreen } from "./contractsScreen.js";
import { gpsScreen } from "./gpsScreen.js";
import { steeringSettings } from "./steeringSettings.js";
import { harvestDeck, harvestSpeed } from "./harvestDeck.js";
import { notDesigned } from "./notDesigned.js";

/** @type {Record<string, import("./widget.js").CreateWidget>} */
export const WIDGETS = {
  ...vehicle,
  ...farm,
  implements: implementsWidget,
  connection,
  protocolError,
  alerts,
  rigStrip,
  loadCard,
  targetCard,
  sessionStrip,
  sessionLog,
  toolsAll,
  toolCards,
  toolsAlso,
  fieldPanel,
  // the Harvester page (spec 0001 revision 4)
  harvestCards,
  fullscreen,
  contractsScreen,
  gpsScreen,
  steeringSettings,
  // the experimental theme (specs/0023); harvestSpeed is both themes' readout
  harvestDeck,
  harvestSpeed,
  notDesigned,
};

/**
 * @param {string} id
 * @param {import("../store.js").Store} store
 * @param {import("./widget.js").WidgetOptions} [opts]
 */
export function createWidget(id, store, opts) {
  const create = WIDGETS[id];
  if (!create) throw new Error(`no widget "${id}"`);
  return create(store, opts);
}
