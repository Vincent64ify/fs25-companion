// @ts-check
// The experimental theme's note on a screen it hasn't designed yet
// (specs/0023): one box in the page area with the screen's name, "Not
// designed yet in this theme" and how to switch back. No key of its own:
// Settings is in the status strip.

import { h } from "../ui/dom.js";

/** @type {import("./widget.js").CreateWidget} */
export function notDesigned(_store, opts = {}) {
  const root = h("section", { className: "not-designed" },
    h("h2", { className: "not-designed-name", text: opts.screen || "This screen" }),
    h("p", { className: "not-designed-words", text: "Not designed yet in this theme" }),
    h("p", { className: "not-designed-back", text: "Settings › Theme switches back to New Holland style" }));
  root.setAttribute("aria-label", `${opts.screen || "This screen"}: not designed yet`);
  if (opts.id) root.id = opts.id;
  return root;
}
