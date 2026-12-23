// Development-only, Ruby-backed browser checks of the parametric families in
// the adjust sheet. Run scripts/verify_ui.cjs first to refresh the payload.
//   node scripts/verify_parametric.cjs
const {chromium} = require('playwright'), fs = require('fs'), path = require('path'), assert = require('assert'), {execFileSync} = require('child_process');
(async () => {
  const browser = await chromium.launch({channel: 'chrome', headless: true});
  const page = await browser.newPage({viewport: {width: 380, height: 720}}), errors = [];
  page.on('pageerror', e => errors.push(e.message));
  await page.exposeFunction('rubyPlan', r => {
    r.selected = false; // Stateless browser harness; the native suite exercises selected updates.
    const output = execFileSync('ruby', ['scripts/preview_request.rb'], {input: JSON.stringify(r), encoding: 'utf8'});
    return JSON.parse(output.split('\n').find(x => x.startsWith('RESULT:')).slice(7));
  });
  await page.goto('file://' + path.resolve('cad_drawer/html/dialog.html'));
  const payload = JSON.parse(fs.readFileSync('design/plugin-preview-payload.json'));
  await page.evaluate(data => {
    window.lastPlan = null;
    window.sketchup = {
      dimensions: (raw, action) => { const r = JSON.parse(raw); if (action !== 'preview') { return; }
        window.rubyPlan(r).then(p => { window.lastPlan = p; if (p.error) { CD.dimensionStatus(p.error, true, p.sequence, true); } else { CD.dimensionsReady(p); } }); },
      preference: () => {}
    };
    CD.init(data);
  }, payload);
  const card = id => payload.libraries.built_in.find(b => b.id === id);
  async function load(id) { await page.evaluate(b => CD.editSelection(b), card(id)); await page.waitForTimeout(250); }
  async function wait(action) { await page.evaluate(() => window.lastPlan = null); await action(); await page.waitForFunction(() => window.lastPlan !== null, null, {timeout: 20000}); }
  const fill = (selector, value) => wait(() => page.locator(selector).fill(value));
  const choose = (key, value) => wait(() => page.locator('[data-option="' + key + '"][data-value="' + encodeURIComponent(value) + '"]').click());
  const select = (selector, value) => wait(() => page.locator(selector).selectOption(value));
  async function shot(name) {
    await page.waitForFunction(() => !document.getElementById('updateDimensions').disabled || document.querySelector('.message.error:not([hidden])'));
    await page.locator('#sheetBody').evaluate(e => e.scrollTop = 0);
    await page.screenshot({path: 'design/' + name + '.png'});
  }

  await load('sofa_3');
  await fill('[data-dimension="width"]', '3000'); await fill('[data-option="seats"]', '4');
  assert.equal(await page.evaluate(() => lastPlan.block.configuration.seats), 4);
  const detailed = await page.evaluate(() => lastPlan.block.segments.length);
  await choose('detail', 'simple');
  assert((await page.evaluate(() => lastPlan.block.segments.length)) < detailed, 'simple drops the thin pen');
  await choose('detail', 'detailed');
  assert.equal(await page.evaluate(() => lastPlan.block.segments.length), detailed, 'detail round-trips');
  await shot('smart-sofa-380');

  await load('dresser');
  await fill('[data-dimension="width"]', '2400'); await fill('[data-option="bays"]', '4'); await select('[data-option="layout"]', 'mixed');
  assert.equal(await page.evaluate(() => lastPlan.block.configuration.bays), 4);
  await page.locator('#blockOptions').scrollIntoViewIfNeeded(); await page.screenshot({path: 'design/smart-casework-controls-380.png'});

  await load('living_set_family');
  await fill('[data-option="spacing"]', '400');
  assert.equal(await page.evaluate(() => lastPlan.block.configuration.spacing), 400);
  assert((await page.locator('#liveDimensions').innerText()).includes('Sofa'));
  await shot('smart-arrangement-380');

  await load('bed_queen');
  await fill('[data-dimension="nightstand_width"]', '600');
  assert((await page.locator('#liveDimensions').innerText()).includes('600'));
  await fill('[data-dimension="bed_width"]', '10');
  assert(await page.locator('#updateDimensions').isDisabled(), 'an invalid bed blocks updating');
  assert((await page.locator('#dimensionMessage').innerText()).includes('600'));

  await load('bed_king');
  await choose('headboard', 'upholstered'); await choose('pillows', '3'); await choose('nightstands', 'none');
  assert.equal(await page.evaluate(() => lastPlan.block.bed_x), 0, 'without nightstands the bed starts at the origin');
  assert.equal(await page.locator('#detailPreview [data-dimension-jump="bed_width"]').textContent(), '1930', 'the bed stays dimensioned');
  assert((await page.locator('#sheetName').innerText()).indexOf('Nightstand') < 0, 'the name drops the nightstands');
  await shot('smart-bed-options-380');

  await load('dining_6');
  await fill('[data-dimension="width"]', '2400'); await fill('[data-option="seats"]', '8'); await fill('[data-option="spacing"]', '250');
  assert.equal(await page.evaluate(() => lastPlan.block.configuration.seats), 8);
  assert((await page.locator('#liveDimensions').innerText()).includes('Table'));
  await page.locator('#drawingSection summary').click();
  await select('[data-option="clearance"]', 'chair');
  assert.equal(await page.locator('#detailPreview .guide').count(), 1, 'one dashed guide path');
  assert.equal((await page.locator('#detailPreview .guide').getAttribute('d')).split('M').length - 1, 4, 'four guide segments');
  await page.locator('#detailPreview [data-dimension-jump="width"]').click();
  assert.equal(await page.evaluate(() => document.activeElement.id), 'dim_width', 'dimension labels focus their field');
  await shot('workflow-dining-380');
  await choose('shape', 'oval'); await choose('ends', 'on');
  assert.equal(await page.evaluate(() => lastPlan.block.configuration.shape), 'oval');
  await shot('workflow-dining-oval-380');
  await choose('shape', 'rectangle'); await choose('ends', 'off');
  await select('[data-option="drawing_scale"]', '100');
  assert.equal(await page.locator('[data-option="detail"].on').getAttribute('data-value'), 'simple', '1:100 simplifies the drawing');
  await choose('detail', 'detailed');
  assert.equal(await page.locator('[data-option="detail"].on').getAttribute('data-value'), 'detailed');

  await load('workstation_pair');
  await fill('[data-option="columns"]', '3'); await fill('[data-option="rows"]', '2');
  assert.equal(await page.evaluate(() => lastPlan.block.set_items.seats), 6);
  await shot('workflow-desks-380');

  await page.evaluate(() => { window.presetCalls = []; window.sketchup.preset = (action, raw) => presetCalls.push([action, JSON.parse(raw)]); CD.presetsReady([{id: 'test', name: 'Named configuration'}]); });
  await page.locator('#sheetMenuButton').click();
  await page.locator('.menu-item', {hasText: 'Named configuration'}).click();
  assert.equal(await page.evaluate(() => presetCalls[0][1].preset_id), 'test');
  await page.locator('#sheetMenuButton').click();
  await page.locator('.menu-item', {hasText: 'Save as personal preset'}).click();
  assert.equal(await page.evaluate(() => presetCalls[1][0]), 'save');
  await page.evaluate(b => CD.presetLoaded(b), card('bed_king'));
  assert((await page.locator('#sheetName').innerText()).includes('King'));
  await page.locator('#closeSheet').click();

  assert.deepEqual(errors, []);
  assert(await page.evaluate(() => document.documentElement.scrollWidth <= innerWidth));
  await browser.close();
  console.log('Ruby-backed browser checks passed: seats, bays, layouts, detail roundtrip, spacing, live labels, dimension clicks, clearance, scale, desk clusters, presets, invalid input.');
})().catch(e => { console.error(e); process.exit(1); });
