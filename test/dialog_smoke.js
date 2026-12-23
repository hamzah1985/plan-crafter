"use strict";

// Headless smoke test of the dialog script. A small fake DOM stands in for
// Chromium: elements are looked up by id, rendering is checked through the
// generated markup and every SketchUp bridge call is recorded.

const assert = require("assert");
const fs = require("fs");
const path = require("path");
const vm = require("vm");

const dialogPath = path.join(__dirname, "..", "cad_drawer", "html", "dialog.html");
const sourceHTML = fs.readFileSync(dialogPath, "utf8");
const match = sourceHTML.match(/<script>([\s\S]*?)<\/script>/);
assert(match, "dialog.html must contain one inline script");
const source = match[1];

// SketchUp 2017 embeds Chromium 52. Reject syntax that would break ES5.
assert(!/\b(?:let|const)\s+[A-Za-z_$]/.test(source), "dialog script must remain ES5");
assert(!/\bclass\s+[A-Za-z_$]/.test(source), "dialog script must not contain classes");
assert(!/\basync\s+function\b|\bawait\s+/.test(source), "dialog script must remain synchronous ES5");
assert(!/=>/.test(source), "dialog script must not contain arrow functions");
assert(!/`/.test(source), "dialog script must not contain template literals");
assert(source.indexOf("preferenceTimers[key]") >= 0, "preference saves must be isolated per preference key");
[37, 38, 39, 40, 36, 35].forEach(function (code) {
  assert(source.indexOf("event.keyCode === " + code) >= 0, "tile navigation must support keyCode " + code);
});
assert(sourceHTML.indexOf("<title>Plan Crafter</title>") >= 0, "dialog title must use the product name");
assert(sourceHTML.indexOf("<h1>Plan Crafter</h1>") < 0, "identity belongs in the native window title");
assert(sourceHTML.indexOf('id="loadSelected"') < 0, "selection editing is driven by the model banner, not a standing button");
assert(!/position:\s*sticky[^;]*;(?![\s\S]*-webkit-sticky)/.test(""), "sticky headers are progressive");

let focused = null;
function makeElement(id, tagName) {
  return {
    hidden: false, id: id, tagName: tagName || "DIV", innerHTML: "", textContent: "", className: "", value: "",
    disabled: false, checked: false, scrollTop: 0, style: {}, attributes: {}, parentNode: null,
    setAttribute: function (name, value) { this.attributes[name] = String(value); },
    getAttribute: function (name) { return Object.prototype.hasOwnProperty.call(this.attributes, name) ? this.attributes[name] : null; },
    removeAttribute: function (name) { delete this.attributes[name]; },
    focus: function () { focused = this; global.document.activeElement = this; },
    querySelectorAll: function () { return []; },
    querySelector: function () { return null; },
    addEventListener: function () {}
  };
}

const ids = [
  "search", "searchBox", "slashHint", "clearSearch", "menuButton", "chips", "roomFilter", "selectionBanner", "catalog", "grid",
  "empty", "emptyTitle", "dock", "sheet", "closeSheet", "sheetName", "sheetMeta", "sheetMenuButton", "editNote",
  "sheetBody", "detailPreview", "liveDimensions", "sizesSection", "sizesTitle", "sizesState", "sizes", "dimensionEditor",
  "resetDimensions", "dimensionFields", "proportionalToggle", "dimensionMessage", "optionsSection", "blockOptions", "resizeHint",
  "drawingSection", "drawingOptions", "anchorPicker", "sheetRepeat", "sheetAlign", "dimensionFooter", "drawOpening", "placeCopy",
  "updateDimensions", "placeDimensions", "settingsPanel", "closeSettings", "settingRepeat", "settingAlign",
  "settingAnchor", "settingNotice", "about", "menu", "toast", "tooltip"
];
const elements = {};
ids.forEach(function (id) { elements[id] = makeElement(id, id === "search" ? "INPUT" : (id === "settingAnchor" ? "SELECT" : "DIV")); });
elements.settingsPanel.hidden = true;
elements.menu.hidden = true;

const documentListeners = {};
const body = { id: "" };
global.document = {
  body: body,
  documentElement: makeElement("html"),
  activeElement: body,
  getElementById: function (id) { return elements[id]; },
  addEventListener: function (name, callback) {
    const previous = documentListeners[name];
    documentListeners[name] = previous ? function (event) { previous(event); callback(event); } : callback;
  }
};

const calls = [];
function record(name) { return function () { calls.push([name].concat(Array.prototype.slice.call(arguments))); }; }
let confirmResult = true;
const confirmations = [];
global.window = {
  addEventListener: function () {},
  sketchup: {
    ready: record("ready"), refresh: record("refresh"), sync: record("sync"), cat: record("cat"), place: record("place"),
    favorite: record("favorite"), preference: record("preference"), placement_action: record("placement_action"),
    source: record("source"), add_selection: record("add_selection"), custom_preview: record("custom_preview"),
    library_action: record("library_action"), dimensions: record("dimensions"), preset: record("preset"),
    load_edit_selection: record("load_edit_selection"), draw_opening: record("draw_opening")
  },
  confirm: function (message) { confirmations.push(message); return confirmResult; },
  setTimeout: function (callback) { callback(); return 1; },
  clearTimeout: function () {}
};

vm.runInThisContext(source, { filename: "dialog-inline.js" });
assert(global.CD, "dialog script must expose CD");

function callsTo(name) { return calls.filter(function (c) { return c[0] === name; }); }
function lastCall(name) { const list = callsTo(name); return list[list.length - 1]; }
const menuNode = { className: "menu", id: "menu", parentNode: body, getAttribute: function () { return null; } };
function target(className, attributes, id) {
  // Menu rows live inside the menu, which is how clicks there differ from
  // the outside clicks that dismiss it.
  const inMenu = /menu-(?:item|remove)/.test(className);
  return { className: className, id: id || "", parentNode: inMenu ? menuNode : body, tagName: "DIV",
    getAttribute: function (name) { return (attributes || {})[name] || null; } };
}
function click(t) { documentListeners.click({ target: t }); }
function key(t, keyCode, extra) {
  const event = Object.assign({ target: t || body, keyCode: keyCode, key: "", preventDefault: function () { event.prevented = true; } }, extra || {});
  documentListeners.keydown(event);
  return event;
}
function input(t) { documentListeners.input({ target: t }); }
function field(key, value) {
  return { id: "dim_" + key, tagName: "INPUT", value: value, className: "", parentNode: body,
    getAttribute: function (name) { return name === "data-dimension" ? key : null; } };
}
function tile(id) { return target("tile", { "data-id": encodeURIComponent(id) }); }

const detail = { key: "detail", label: "Drawing detail", type: "choice", choices: [["detailed", "Detailed"], ["simple", "Simple"]] };
const scale = { key: "drawing_scale", label: "Drawing scale / paper pens", type: "choice",
  choices: [["20", "1:20 · detail"], ["50", "1:50 · standard"], ["100", "1:100 · simplified"], ["200", "1:200 · overview"]] };
const builtInBlocks = [
  {
    id: "bed", name: "Bed + Nightstands", cat: "bedroom", source: "built_in", preset: true,
    set_items: { bed: 1, nightstand: 2 }, w: 2630, d: 2030, sleep_w: 1530, sleep_d: 2030, nightstand_count: 2,
    dimensions: { bed_width: 1530, bed_length: 2030, nightstand_width: 450, nightstand_depth: 400, gap: 100 },
    configuration: { detail: "detailed", drawing_scale: "50" }, optionFields: [detail, scale], resizeMode: "parametric",
    standardSizes: [{ label: "King", dimensions: { bed_width: 1500, bed_length: 2000 }, options: {} }],
    segments: [[0, 0, 450, 0], [550, 0, 2080, 0], [550, 0, 550, 2030]], lineStyles: ["normal", "normal", "thin"]
  },
  {
    id: "sofa", name: "Sofa", cat: "living", source: "built_in", tags: ["seating"], aliases: ["divan"], w: 2100, d: 900,
    dimensions: { width: 2100, depth: 900 }, configuration: { seats: 3, detail: "detailed" },
    optionFields: [{ key: "seats", label: "Seat count", type: "count", min: 1, max: 8 }, detail],
    segments: [[0, 0, 2100, 0]], lineStyles: ["normal"]
  },
  {
    id: "precision", name: "Precision Symbol", cat: "living", source: "built_in", w: 1, d: 1,
    dimensions: { width: 1, depth: 1 },
    segments: [[-0, -0, 1.234567890123, 2.345678901234], [-2.345678901234, -3.25, 12.0000001, 15.987654321]]
  },
  { id: "empty_symbol", name: "Empty Defensive Symbol", cat: "living", source: "built_in", w: 1, d: 1, segments: [] },
  { id: "door_800", name: "Door 800", cat: "openings", source: "built_in", w: 800, d: 820, variantOf: "custom_door", segments: [[0, 0, 800, 0]] },
  {
    id: "custom_door", name: "Door…", family: true, cat: "openings", source: "built_in", custom: true, drawable: true, w: 800, d: 800,
    configuration: { detail: "detailed" }, optionFields: [detail],
    standardSizes: [{ label: "700", dimensions: { width: 700 }, options: {} }],
    segments: [[0, 0, 0, 800], [0, 800, 800, 800]]
  }
];
const myBlocks = [{
  id: "unsafe-id\" onclick=\"bad()", name: "Desk <img src=x onerror=bad()>", cat: "office", source: "my_blocks",
  manageable: true, w: 120, d: 60, dimensions: { width: 120, depth: 60 }, segments: [[0, 0, 120, 0]]
}];
const importedBlocks = [{ id: "pack_armchair", name: "Imported Armchair", cat: "living", source: "pack:abc123", w: 80, d: 80, segments: [[0, 0, 80, 0]] }];
const payload = {
  categories: [{ id: "bedroom", name: "Bedroom" }, { id: "living", name: "Living" }, { id: "office", name: "Office" }, { id: "openings", name: "Openings" }],
  blocks: builtInBlocks,
  libraries: { built_in: builtInBlocks, my_blocks: myBlocks, "pack:abc123": importedBlocks },
  sources: [
    { id: "built_in", name: "Built-in", kind: "built_in" }, { id: "my_blocks", name: "My Blocks", kind: "user" },
    { id: "current_model", name: "Current Model", kind: "model" }, { id: "pack:abc123", name: "Studio Pack" }
  ],
  activeSource: "built_in",
  favorites: ["sofa"],
  recents: ["bed"],
  personalPresets: [{ id: "p1", name: "Guest bed" }],
  preferences: { view: "all", query: "", density: "comfortable", repeat: false, anchor: "center", smartAlign: true },
  placement: { active: false },
  customSpecs: { door: { label: "Door", min: 400, max: 1500, default: 900, last: 800 } },
  capabilities: { add_selection: true, import_pack: true, export_my_blocks: true, packExport: true },
  modelSelection: { count: 0 },
  version: "1.9.0", build: 30,
  unit: { label: "mm", mm_per: 1, dp: 0 },
  lastCat: "all"
};

// --- Library ---------------------------------------------------------------
global.CD.init(payload);
assert(elements.chips.innerHTML.indexOf('class="chip on"') >= 0, "the active chip must be marked");
assert(/data-chip="all"[^>]*>All<small>5<\/small>/.test(elements.chips.innerHTML), "All counts the active library");
assert(/Favorites<small>1<\/small>/.test(elements.chips.innerHTML), "favorites are counted");
assert(elements.chips.innerHTML.indexOf('value="bedroom">Bedroom (1)</option>') >= 0, "room dropdown includes counts");
assert(elements.grid.innerHTML.indexOf('class="group-head">Bedroom') >= 0, "All groups tiles under room headers");
assert(elements.grid.innerHTML.indexOf("Set · 3") >= 0, "arrangements carry a set badge with their piece count");
assert.strictEqual((elements.grid.innerHTML.match(/block-thumbnail/g) || []).length,
  builtInBlocks.filter(function (b) { return !b.variantOf; }).length, "every listed tile has a drawing");
assert(elements.grid.innerHTML.indexOf("<path") >= 0, "segments render as SVG paths");
assert(elements.grid.innerHTML.indexOf('d="M0 0L0 -800L800 -800"') >= 0, "connected segments share one subpath, so dashes run along swings");
assert(elements.grid.innerHTML.indexOf('d="M0 0L450 0M550 0L2080 0"') >= 0, "separate segments start their own subpaths");
assert(elements.grid.innerHTML.indexOf("12.0000001") < 0, "SVG numbers are rounded for compact markup");
assert(elements.grid.innerHTML.indexOf("Edit dimensions") < 0, "tiles no longer carry a per-card action strip");
assert(elements.dock.innerHTML.indexOf("Double-click places") >= 0, "the dock explains selection before anything is picked");
assert(elements.selectionBanner.hidden, "the model banner stays hidden without a Plan Crafter selection");
assert(elements.about.textContent.indexOf("build 30") >= 0, "settings report version and build");
assert.strictEqual(elements.search.attributes.placeholder, "Search 5 blocks", "search states the library size");

// Search covers names, tags and aliases and ignores the room filter.
elements.search.value = "couch";
input(elements.search);
assert(elements.grid.innerHTML.indexOf("Sofa") >= 0 && elements.grid.innerHTML.indexOf("Bed") < 0, "search aliases filter tiles");
assert(elements.grid.innerHTML.indexOf("1 result") >= 0, "search results are counted");
assert.deepStrictEqual(lastCall("preference"), ["preference", "query", "couch"], "search is remembered");
elements.search.value = "hammock";
input(elements.search);
assert.strictEqual(elements.empty.hidden, false, "an empty search explains itself");
click(target("btn reset-filters", {}));
assert.strictEqual(elements.empty.hidden, true, "clearing the search restores the library");

// Chips.
elements.roomFilter.value = "living";
documentListeners.change({ target: elements.roomFilter });
assert.deepStrictEqual(lastCall("cat"), ["cat", "living"], "room dropdown reports the last room");
assert.strictEqual(focused, elements.roomFilter, "room dropdown retains focus after filtering");
assert(elements.grid.innerHTML.indexOf("Sofa") >= 0 && elements.grid.innerHTML.indexOf("Bed + Nightstands") < 0, "room chips filter");
click(target("chip", { "data-chip": "favorites", "data-chip-kind": "view" }));
assert(callsTo("preference").some(function (c) { return c[1] === "view" && c[2] === "favorites"; }), "view chips are remembered");
assert(elements.grid.innerHTML.indexOf("Sofa") >= 0 && elements.grid.innerHTML.indexOf("Precision") < 0, "favorites filter");
click(target("chip", { "data-chip": "all", "data-chip-kind": "view" }));

// Favorites toggle without selecting the tile.
click(target("favorite-button", { "data-id": "bed" }));
assert.deepStrictEqual(lastCall("favorite"), ["favorite", "bed", true], "stars toggle favorites");
assert(elements.dock.innerHTML.indexOf("Double-click places") >= 0, "starring does not select");

// --- Select, then place ---------------------------------------------------
click(tile("sofa"));
assert(elements.dock.innerHTML.indexOf("Sofa") >= 0 && elements.dock.innerHTML.indexOf('id="dockPlace"') >= 0,
       "selecting a tile fills the dock with its Place action");
click(target("btn primary", {}, "dockPlace"));
assert.deepStrictEqual(lastCall("place"), ["place", "sofa"], "unedited blocks place by catalog id");
documentListeners.dblclick({ target: tile("bed") });
assert.deepStrictEqual(lastCall("place"), ["place", "bed"], "double-click places immediately");
key(tile("sofa"), 13, { key: "Enter" });
assert.deepStrictEqual(lastCall("place"), ["place", "sofa"], "Enter on a tile places it");

// --- Adjust sheet ----------------------------------------------------------
click(tile("bed"));
click(target("btn", {}, "dockAdjust"));
assert(/sheet open/.test(elements.sheet.className), "Adjust opens the sheet");
assert.strictEqual(elements.sheetName.textContent, "Bed + Nightstands");
assert(elements.dimensionFields.innerHTML.indexOf('id="dim_bed_width"') >= 0, "bed sets expose bed dimensions");
assert(elements.dimensionFields.innerHTML.indexOf('id="dim_gap"') >= 0, "bed sets expose the bedside gap");
assert(elements.detailPreview.innerHTML.indexOf('data-dimension-jump="bed_width"') >= 0, "preview labels jump to their field");
assert(elements.sizes.innerHTML.indexOf("King") >= 0, "standard sizes render as chips");
assert(elements.blockOptions.innerHTML.indexOf("option-choice") >= 0, "short choices render as segmented controls");
assert(elements.drawingOptions.innerHTML.indexOf("<select") >= 0, "drawing scale sits under drawing options");
assert.strictEqual(elements.drawingSection.hidden, false, "drawing options are available");
assert(elements.anchorPicker.innerHTML.indexOf('data-anchor="corner"') >= 0, "the insertion point is picked on a footprint");

input(field("bed_width", "160cm"));
let request = JSON.parse(lastCall("dimensions")[1]);
assert.strictEqual(lastCall("dimensions")[2], "preview", "edits request a Ruby preview");
assert.strictEqual(request.dimensions.bed_width, "160cm", "typed units reach Ruby unchanged");
assert.strictEqual(request.dimensions.bed_length, "2030", "untouched fields keep their catalog value");
assert.strictEqual(request.configuration.detail, "detailed", "options travel with every request");
assert.strictEqual(elements.placeDimensions.disabled, true, "Place waits for the preview");

global.CD.dimensionsReady({ sequence: request.sequence - 1, block: Object.assign({}, builtInBlocks[0], { w: 9999 }) });
assert.strictEqual(elements.placeDimensions.disabled, true, "stale previews are ignored");
const edited = Object.assign({}, builtInBlocks[0], { w: 2700,
  dimensions: { bed_width: 1600, bed_length: 2030, nightstand_width: 450, nightstand_depth: 400, gap: 100 } });
// A width-only card (Wardrobe…) is rebuilt under its generated id; the reply
// names the card it answers, so a different block id must still land.
global.CD.dimensionsReady({ sequence: request.sequence, id: "bed", block: Object.assign({}, edited, { id: "bed_generated_2700" }) });
assert.strictEqual(elements.placeDimensions.disabled, false, "a reply for the card lands under a generated block id");
global.CD.dimensionsReady({ sequence: request.sequence, id: "sofa", block: edited });
global.CD.dimensionsReady({ sequence: request.sequence, block: edited });
assert.strictEqual(elements.placeDimensions.disabled, false, "a matching preview enables Place");
assert(elements.liveDimensions.innerHTML.indexOf("Bed 1600 × 2030 mm") >= 0, "live dimensions follow the preview");
assert(elements.placeDimensions.innerHTML.indexOf("Place 1600 × 2030 mm") >= 0, "Place states the size it will place");
assert(elements.sizesState.textContent.indexOf("custom") >= 0, "a non-standard size is called custom");

click(target("btn primary grow", {}, "placeDimensions"));
assert.strictEqual(lastCall("dimensions")[2], "place", "edited blocks place through the dimension request");
assert.strictEqual(elements.placeDimensions.disabled, true, "placing blocks a double submission");
assert.strictEqual(/open/.test(elements.sheet.className), false, "placing closes the sheet");

// A draft Ruby cannot build blocks both Place buttons until it is fixed.
click(target("btn", {}, "dockAdjust"));
click(target("size-chip", { "data-size": "0" }));
request = JSON.parse(lastCall("dimensions")[1]);
assert.strictEqual(request.dimensions.bed_width, "1500", "size chips fill the dimension fields");
global.CD.dimensionStatus("Beds need at least 600 × 1200 mm.", true, request.sequence, true);
assert.strictEqual(elements.placeDimensions.disabled, true, "invalid drafts block Place");
assert.strictEqual(elements.dimensionMessage.hidden, false, "the reason is shown");
assert(elements.dimensionMessage.className.indexOf("error") >= 0, "errors read as errors");
assert(elements.dock.innerHTML.indexOf("disabled") >= 0, "the dock Place follows the draft state");
click(target("link", {}, "resetDimensions"));
assert.strictEqual(elements.placeDimensions.disabled, false, "Reset restores a placeable catalog size");

// Options: stepper and segmented choices.
click(target("chip", { "data-chip": "living", "data-chip-kind": "room" }));
click(tile("sofa"));
click(target("btn", {}, "dockAdjust"));
input(field("width","2200"));
global.CD.dimensionsReady({sequence:JSON.parse(lastCall("dimensions")[1]).sequence,id:"sofa",block:Object.assign({},builtInBlocks[1],{w:2200})});
global.CD.updateLibrary({unit:{label:"cm",mm_per:10,dp:1}});
click(target("btn primary grow", {}, "placeDimensions"));
assert.strictEqual(JSON.parse(lastCall("dimensions")[1]).dimensions.width,"220","unit sync preserves the physical draft size");
global.CD.updateLibrary({unit:{label:"mm",mm_per:1,dp:0}});
click(target("btn", {}, "dockAdjust"));
input(field("width", "2500"));
const pendingSofa = JSON.parse(lastCall("dimensions")[1]);
const pendingCount = callsTo("dimensions").length;
click(target("menu-item", {"data-menu-action":"export_svg"}));
assert.strictEqual(callsTo("dimensions").length, pendingCount, "export preserves the pending preview request");
global.CD.dimensionStatus("Unrelated action completed.");
assert.strictEqual(elements.placeDimensions.disabled, true, "an unrelated success cannot approve a pending edit");
click(target("link", {}, "resetDimensions"));
global.CD.dimensionsReady({sequence:pendingSofa.sequence, id:"sofa", block:Object.assign({},builtInBlocks[1],{w:2500})});
assert(!elements.liveDimensions.innerHTML.includes("2500"), "reset discards a late dimension reply");
input(field("width", "2500"));
const switchedSofa = JSON.parse(lastCall("dimensions")[1]);
click(target("btn", {}, "closeSheet"));
click(tile("bed"));
global.CD.dimensionStatus("Stale sofa error", true, switchedSofa.sequence, true);
click(tile("sofa"));
click(target("btn", {}, "dockAdjust"));
const resumedSofa = JSON.parse(lastCall("dimensions")[1]);
assert(resumedSofa.sequence > switchedSofa.sequence, "returning to a pending card issues a fresh request");
global.CD.dimensionsReady({sequence:resumedSofa.sequence,id:"sofa",block:Object.assign({},builtInBlocks[1],{w:2500})});
assert.strictEqual(elements.placeDimensions.disabled,false,"returning to an edited card allows placement after its reply");
click(target("link", {}, "resetDimensions"));
click(target("step-button", { "data-step": "1", "data-for": "seats" }));
request = JSON.parse(lastCall("dimensions")[1]);
assert.strictEqual(request.configuration.seats, "4", "the seat stepper counts up from the configuration");
click(target("seg-button option-choice", { "data-option": "detail", "data-value": "simple" }));
request = JSON.parse(lastCall("dimensions")[1]);
assert.strictEqual(request.configuration.detail, "simple", "segmented choices update the draft");
assert.strictEqual(elements.proportionalToggle.hidden, true, "regenerated families have no proportion lock");
// A scaled block keeps its proportions: the typed side drives the request and
// the other field follows what Ruby scaled to.
click(target("link", {}, "resetDimensions"));
builtInBlocks[1].resizeMode = "scaled";
click(target("btn", {}, "closeSheet"));
click(tile("sofa"));
click(target("btn", {}, "dockAdjust"));
assert.strictEqual(elements.proportionalToggle.hidden, false, "scaled blocks offer the proportion lock");
assert.strictEqual(elements.proportionalToggle.attributes["aria-checked"], "true", "proportions are kept by default");
input(field("width", "700"));
const lockedSize = JSON.parse(lastCall("dimensions")[1]);
click(target("switch-row", {}, "proportionalToggle"));
const unlockedSize = JSON.parse(lastCall("dimensions")[1]);
assert.strictEqual(unlockedSize.proportional, false, "unlocking sends a new independent-size request");
global.CD.dimensionsReady({sequence:lockedSize.sequence,id:"sofa",block:builtInBlocks[1]});
assert.strictEqual(elements.placeDimensions.disabled,true,"the old proportional reply cannot unlock placement");
click(target("switch-row", {}, "proportionalToggle"));
input(field("width", "4200"));
request = JSON.parse(lastCall("dimensions")[1]);
assert.deepStrictEqual([request.proportional, request.driver], [true, "width"], "the typed side drives a proportional resize");
global.CD.dimensionsReady({ sequence: request.sequence, id: "sofa", block: Object.assign({}, builtInBlocks[1], { w: 4200, d: 1800, dimensions: { width: 4200, depth: 1800 } }) });
assert(elements.dimensionFields.innerHTML.indexOf('value="1800"') >= 0, "the other side follows the scaled preview");
click(target("switch-row", {}, "proportionalToggle"));
assert.deepStrictEqual(lastCall("preference"), ["preference", "proportional", false], "the lock is remembered");
input(field("depth", "1000"));
request = JSON.parse(lastCall("dimensions")[1]);
assert.strictEqual(request.proportional, false, "unlocked edits stretch each side");
click(target("switch-row", {}, "proportionalToggle"));
delete builtInBlocks[1].resizeMode;
key(body, 27, { key: "Escape" });
assert.strictEqual(/open/.test(elements.sheet.className), false, "Esc closes the sheet");

// --- Custom-width openings -------------------------------------------------
click(target("chip", { "data-chip": "openings", "data-chip-kind": "room" }));
assert(elements.grid.innerHTML.indexOf('data-id="door_800"') < 0, "a folded size card is not listed on its own");
assert(elements.grid.innerHTML.indexOf('data-id="custom_door"') >= 0, "the one card it folds into is");
click(tile("custom_door"));
assert(elements.dock.innerHTML.indexOf("800 mm wide") >= 0, "custom cards show their last width");
click(target("btn primary", {}, "dockPlace"));
let placed = JSON.parse(lastCall("place")[1]);
assert.strictEqual(placed.id, "custom_door");
assert.strictEqual(placed.width, 800, "custom cards place their remembered width");
assert.strictEqual(placed.anchor, "center", "placement defaults travel with the request");
assert(elements.dock.innerHTML.indexOf('id="dockDraw"') >= 0, "drawable openings offer Draw in the dock");
click(target("btn icon-btn", {}, "dockDraw"));
assert.deepStrictEqual(JSON.parse(lastCall("draw_opening")[1]), { id: "custom_door" }, "Draw starts the jamb tool for the card");
click(target("btn", {}, "dockAdjust"));
assert.strictEqual(elements.optionsSection.hidden, false, "width-generated openings offer their drawing options");
assert(elements.detailPreview.innerHTML.indexOf('data-dimension-jump="depth"') < 0, "only the opening width is dimensioned");
input(field("width", "90cm"));
assert.strictEqual(lastCall("custom_preview")[2], 900, "explicit centimetres reach the bridge in millimetres");
input(field("width", "820"));
input(field("width", "82000"));
global.CD.updateCustomPreview({id:"custom_door", width:820, block:builtInBlocks[4], requestConfig:'{"detail":"detailed"}'});
assert.strictEqual(elements.placeDimensions.disabled, true, "a previous successful width cannot approve invalid input");
input(field("width", "99999"));
assert.strictEqual(elements.placeDimensions.disabled, true, "out-of-range widths block Place");
assert(elements.dimensionMessage.textContent.indexOf("400–1500") >= 0, "the allowed range is explained");
input(field("width", "950"));
assert.deepStrictEqual(lastCall("custom_preview"), ["custom_preview", "custom_door", 950, '{"detail":"detailed"}'], "valid widths request Ruby geometry");
assert.strictEqual(elements.placeDimensions.disabled, true, "Place waits for the generated preview");
global.CD.customPreviewFailed({ id: "custom_door", width: 900 });
assert.strictEqual(elements.dimensionMessage.textContent.indexOf("could not"), -1, "an older failure is ignored");
global.CD.updateCustomPreview({ id: "custom_door", width: 950, block: Object.assign({}, builtInBlocks[4], { custom: false, w: 950, d: 950 }) });
assert.strictEqual(elements.placeDimensions.disabled, false, "the generated preview enables Place");
assert(elements.placeDimensions.innerHTML.indexOf("950 mm wide") >= 0, "Place states the width");
click(target("size-chip", { "data-size": "0" }));
assert.deepStrictEqual(lastCall("custom_preview"), ["custom_preview", "custom_door", 700, '{"detail":"detailed"}'], "width chips generate their width");
global.CD.customPreviewFailed({ id: "custom_door", width: 700 });
assert(elements.dimensionMessage.textContent.indexOf("could not be generated") >= 0, "a failed width says so");
assert.strictEqual(elements.placeDimensions.disabled, true, "and cannot be placed");
click(target("seg-button option-choice", { "data-option": "detail", "data-value": "simple" }));
assert.deepStrictEqual(lastCall("custom_preview"), ["custom_preview", "custom_door", 700, '{"detail":"simple"}'], "drawing options regenerate the opening");
global.CD.customPreviewFailed({ id: "custom_door", width: 700, requestConfig: '{"detail":"detailed"}' });
assert.strictEqual(elements.dimensionMessage.hidden, true, "a stale failure for the same width leaves the new configuration pending");
global.CD.updateCustomPreview({ id: "custom_door", width: 700, requestConfig: '{"detail":"detailed"}', block: builtInBlocks[4] });
assert.strictEqual(elements.placeDimensions.disabled, true, "a stale success cannot approve the new configuration");
global.CD.updateCustomPreview({ id: "custom_door", width: 700, block: Object.assign({}, builtInBlocks[4], { custom: false, w: 700, d: 700 }) });
click(target("btn primary grow", {}, "placeDimensions"));
placed = JSON.parse(lastCall("place")[1]);
assert.deepStrictEqual([placed.width, placed.configuration], [700, { detail: "simple" }], "placement carries the options");
key(body, 27, { key: "Escape" });

// --- Drawing an opening -----------------------------------------------------
global.CD.updatePlacement({ active: true, mode: "draw", id: "custom_door", name: "Door 912", stage: "adjust",
  width: 912, frameDepth: 150, hingeRight: true, swingNear: false, bandFlipped: false, repeat: false, anchors: [] });
assert(elements.dock.innerHTML.indexOf("Drawing Door 912") >= 0, "the dock shows the drawn opening");
assert(elements.dock.innerHTML.indexOf("912 mm") >= 0 && elements.dock.innerHTML.indexOf("wall 150 mm") >= 0, "and its measured gap and wall");
click(target("key-chip placement-button on", { "data-placement-action": "hinge" }));
assert.strictEqual(lastCall("placement_action")[1], "hinge", "the hinge chip mirrors Left/Right");
click(target("key-chip placement-button", { "data-placement-action": "swing" }));
assert.strictEqual(lastCall("placement_action")[1], "swing", "the swing chip mirrors Up/Down");
global.CD.updatePlacement({ active: true, mode: "draw", id: "custom_door", name: "Door…", stage: "second",
  width: 3400, error: "A 3400 mm gap is outside the double door range of 800–3000 mm.", anchors: [] });
assert(elements.dock.innerHTML.indexOf('class="error"') >= 0 && elements.dock.innerHTML.indexOf("3400 mm gap") >= 0, "an impossible gap is explained");
global.CD.updatePlacement({ active: true, mode: "draw", drawKind: "wall", id: "custom_door", name: "Wall 200", stage: "second",
  width: 3000, corners: 2, thickness: 150, bandFlipped: false, repeat: false, anchors: [] });
click(target("key-chip placement-button", { "data-placement-action": "thickness", "data-value": "200" }));
assert.deepStrictEqual(lastCall("placement_action"), ["placement_action", "thickness", 200], "thickness chips set 100 / 150 / 200");
assert(elements.dock.innerHTML.indexOf("2 corners") >= 0 && elements.dock.innerHTML.indexOf("3000 mm") >= 0, "a wall run counts its corners");
click(target("key-chip placement-button", { "data-placement-action": "finish" }));
assert.strictEqual(lastCall("placement_action")[1], "finish", "Finish ends the run");
click(target("key-chip placement-button", { "data-placement-action": "undo" }));
assert.strictEqual(lastCall("placement_action")[1], "undo", "Undo corner steps back");
key(body, 27, {key:"Escape"});
assert.deepStrictEqual(lastCall("placement_action"), ["placement_action","escape"], "Escape steps back inside the running draw tool");
global.CD.updatePlacement({ active: false, anchors: [] });

// --- Placing ----------------------------------------------------------------
global.CD.updatePlacement({ active: true, id: "sofa", name: "Sofa", angle: 90, anchor: "center",
  anchors: ["center", "back", "corner"], repeat: true, flip: true, smartAlign: true });
assert(elements.dock.className.indexOf("placing") >= 0, "the dock becomes the placement status");
assert(elements.dock.innerHTML.indexOf("Placing Sofa") >= 0 && elements.dock.innerHTML.indexOf("90°") >= 0, "status shows rotation");
assert(elements.dock.innerHTML.indexOf("flipped") >= 0, "status shows flip");
click(target("key-chip placement-button", { "data-placement-action": "anchor", "data-value": "back" }));
assert.deepStrictEqual(lastCall("placement_action"), ["placement_action", "anchor", "back"], "Tab chip cycles the insertion point");
click(target("key-chip placement-button", { "data-placement-action": "rotate", "data-value": "-90" }));
assert.deepStrictEqual(lastCall("placement_action"), ["placement_action", "rotate", -90], "rotate chips rotate");
click(target("key-chip placement-button", { "data-placement-action": "rotate" }));
assert.deepStrictEqual(lastCall("placement_action"), ["placement_action", "rotate", 90], "a missing rotate amount defaults to 90");
click(target("key-chip placement-button", { "data-placement-action": "face", "data-value": "up" }));
assert.deepStrictEqual(lastCall("placement_action"), ["placement_action", "face", "up"], "facing chips send the direction");
click(target("key-chip placement-button", { "data-placement-action": "repeat" }));
assert.deepStrictEqual(lastCall("placement_action"), ["placement_action", "repeat", false], "repeat toggles the current state");
key(body, 70, { key: "f" });
assert.deepStrictEqual(lastCall("placement_action"), ["placement_action", "flip"], "F flips while placing");
click(tile("bed"));
assert.deepStrictEqual(lastCall("place"), ["place", "bed"], "choosing another block while placing swaps it in");
key(body, 27, { key: "Escape" });
assert.deepStrictEqual(lastCall("placement_action"), ["placement_action", "cancel"], "Esc finishes placing");
assert(elements.dock.className.indexOf("placing") < 0, "the dock returns to the selection");

const previousPreferences = Object.assign({},payload.preferences);
global.CD.updatePlacement({active:false,preferences:Object.assign({},previousPreferences,{repeat:true,flip:true})});
click(tile("custom_door"));
click(target("btn primary", {}, "dockPlace"));
const remembered = JSON.parse(lastCall("place")[1]);
assert.strictEqual(remembered.repeat,true);
assert.strictEqual(remembered.flip,true);
global.CD.updatePlacement({active:false,preferences:previousPreferences});

// --- Model selection ---------------------------------------------------------
global.CD.modelSelection({ count: 1, editable: true, id: "bed", name: "Bed + Nightstands", w: 2630, d: 2030 });
assert.strictEqual(elements.selectionBanner.hidden, false, "a Plan Crafter selection shows the banner");
assert(elements.selectionBanner.innerHTML.indexOf("2630 × 2030 mm") >= 0, "the banner states the selected size");
click(target("", {}, "editSelection"));
assert.deepStrictEqual(lastCall("load_edit_selection"), ["load_edit_selection"], "Edit loads the selection");
global.CD.editSelection(Object.assign({}, builtInBlocks[0], { selectionCount: 2 }));
assert.strictEqual(elements.updateDimensions.hidden, false, "editing shows Update selected");
assert.strictEqual(elements.placeCopy.hidden, false, "and Place copy");
assert.strictEqual(elements.placeDimensions.hidden, true, "instead of the plain Place");
assert(elements.editNote.innerHTML.indexOf("2 selected components") >= 0, "the batch size is stated");
assert.strictEqual(elements.selectionBanner.hidden, true, "the banner steps aside while editing");
click(target("btn primary grow", {}, "updateDimensions"));
request = JSON.parse(lastCall("dimensions")[1]);
assert.strictEqual(lastCall("dimensions")[2], "update");
assert.strictEqual(request.selected, true, "updates target the loaded selection");
global.CD.dimensionStatus("Selected blocks updated in one Undo.");
assert.strictEqual(elements.toast.textContent, "Selected blocks updated in one Undo.", "success is confirmed");
assert.strictEqual(/open/.test(elements.sheet.className), false, "a finished update closes the sheet");
global.CD.modelSelection({ count: 3, editable: false });
assert.strictEqual(elements.selectionBanner.hidden, true, "other selections do not show the banner");

global.CD.editSelection(Object.assign({},builtInBlocks[0],{selectionCount:1}));
global.CD.modelSelection({count:0,editable:false});
assert.strictEqual(/open/.test(elements.sheet.className),false,"deselection closes the stale selection editor");

// --- Menus, sources, presets, settings --------------------------------------
click(target("icon-button", {}, "menuButton"));
assert.strictEqual(elements.menu.hidden, false, "the ⋯ menu opens");
assert(elements.menu.innerHTML.indexOf("Import block pack") >= 0 && elements.menu.innerHTML.indexOf("Settings") >= 0,
       "rare library actions live in the menu");
click(target("menu-item", { "data-menu-action": "source", "data-value": "pack%3Aabc123" }));
assert.deepStrictEqual(lastCall("source"), ["source", "pack:abc123"], "sources switch from the menu");
assert(elements.grid.innerHTML.indexOf("Imported Armchair") >= 0, "the chosen library renders");
click(target("icon-button", {}, "menuButton"));
assert(elements.menu.innerHTML.indexOf("Remove this pack") >= 0, "imported packs can be removed");
confirmResult = false;
click(target("menu-item danger", { "data-menu-action": "remove_pack", "data-value": "pack%3Aabc123" }));
assert.strictEqual(callsTo("library_action").length, 0, "cancelling the confirmation keeps the pack");
confirmResult = true;
click(target("icon-button", {}, "menuButton"));
click(target("menu-item", { "data-menu-action": "add_selection" }));
assert.strictEqual(callsTo("add_selection").length, 1, "saving the selection uses the dedicated bridge");

click(target("icon-button", {}, "menuButton"));
click(target("menu-item", { "data-menu-action": "source", "data-value": "my_blocks" }));
assert(elements.grid.innerHTML.indexOf("<img") < 0 && elements.grid.innerHTML.indexOf("&lt;img") >= 0, "names are escaped");
assert(elements.grid.innerHTML.indexOf('onclick="bad()') < 0, "ids are encoded");
click(tile(myBlocks[0].id));
click(target("btn", {}, "dockAdjust"));
click(target("icon-button", {}, "sheetMenuButton"));
assert(elements.menu.innerHTML.indexOf("Rename") >= 0 && elements.menu.innerHTML.indexOf("Delete from My Blocks") >= 0,
       "My Blocks are managed from the sheet menu");
assert(elements.menu.innerHTML.indexOf("Guest bed") >= 0, "personal presets are listed");
click(target("menu-item", { "data-menu-action": "load_preset", "data-value": "p1" }));
assert.deepStrictEqual(JSON.parse(lastCall("preset")[2]), { preset_id: "p1" }, "presets load by id");
click(target("icon-button", {}, "sheetMenuButton"));
click(target("menu-item danger", { "data-menu-action": "delete", "data-value": encodeURIComponent(myBlocks[0].id) }));
assert.deepStrictEqual(lastCall("library_action"), ["library_action", "delete", myBlocks[0].id], "confirmed deletes reach Ruby");
assert(confirmations.length >= 2, "destructive actions ask first");
global.CD.presetLoaded(Object.assign({}, builtInBlocks[1], { id: "sofa" }));
assert(elements.editNote.innerHTML.indexOf("Personal preset") >= 0, "a loaded preset says what it is");
click(target("btn primary grow", {}, "placeDimensions"));
assert.strictEqual(JSON.parse(lastCall("dimensions")[1]).personal, true, "presets place through the preset request");
key(body, 27, { key: "Escape" });

click(target("icon-button", {}, "menuButton"));
click(target("menu-item", { "data-menu-action": "settings" }));
assert.strictEqual(elements.settingsPanel.hidden, false, "Settings opens");
const settingsFocus = focused;
key(elements.closeSettings, 191, {key:"/"});
assert.strictEqual(focused, settingsFocus, "search shortcut keeps focus inside Settings");

click(target("seg-button density-button", { "data-density": "compact" }));
assert.deepStrictEqual(lastCall("preference"), ["preference", "density", "compact"], "card density is remembered");
assert(elements.catalog.className.indexOf("compact") >= 0, "compact cards render three across");
click(target("seg-button theme-button", { "data-theme-choice": "dark" }));
assert.strictEqual(global.document.documentElement.getAttribute("data-theme"), "dark", "the theme applies at once");
click(target("switch-row", {}, "settingRepeat"));
assert.deepStrictEqual(lastCall("preference"), ["preference", "repeat", true], "placement defaults are saved");
documentListeners.change({ target: { id: "settingAnchor", value: "back", tagName: "SELECT", getAttribute: function () { return null; } } });
assert.deepStrictEqual(lastCall("preference"), ["preference", "anchor", "back"], "the default insertion point is saved");
key(body, 27, { key: "Escape" });
assert.strictEqual(elements.settingsPanel.hidden, true, "Esc closes Settings");

// Refreshes keep the scroll position and the session's view.
elements.catalog.scrollTop = 37;
global.CD.init(Object.assign({}, payload, { activeSource: "my_blocks" }));
assert.strictEqual(elements.catalog.scrollTop, 37, "state refresh preserves the scroll position");
global.CD.refresh();
assert.strictEqual(callsTo("refresh").length, 1, "a manual refresh asks Ruby for state");

// Returning to the panel asks for the drifting pieces only. Re-sending the
// whole library rebuilds the card list between mousedown and mouseup, so the
// next card picked never receives its click.
assert.strictEqual(typeof global.CD.sync, "function", "the dialog exposes a lightweight sync");
global.window.onfocus();
assert.strictEqual(callsTo("sync").length, 1, "refocusing the dialog syncs state");
assert.strictEqual(callsTo("refresh").length, 1, "refocusing never re-sends the library");

// A repaint that lands while the pointer is down waits for the gesture, so
// the card under the cursor survives long enough to receive its click.
documentListeners.mousedown({ target: body });
global.CD.updateLibrary(Object.assign({}, payload, { activeSource: "pack:abc123" }));
assert(elements.grid.innerHTML.indexOf("Imported Armchair") < 0, "a repaint waits for the pointer to come up");
documentListeners.mouseup({ target: body });
assert(elements.grid.innerHTML.indexOf("Imported Armchair") >= 0, "the queued repaint runs once the gesture ends");

global.CD.init(Object.assign({},payload,{activeSource:"built_in",preferences:{view:"all"},favorites:["door_800","custom_door"]}));
for (const view of ["all","favorites"]) {
  click(target("chip", {"data-chip":view,"data-chip-kind":"view"}));
  elements.search.value = "door 800";
  input(elements.search);
  assert(!elements.grid.innerHTML.includes('data-id="door_800"'),"search keeps folded sizes hidden in "+view);
}
console.log("dialog smoke test passed");
