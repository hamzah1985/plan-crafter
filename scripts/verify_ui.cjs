// Development-only browser check of the 380 px dialog with the real catalog.
// Previews go through Ruby (scripts/preview_request.rb, preview_custom.rb);
// placement and SketchUp state are simulated. Writes design/ui-*.png.
//   node scripts/verify_ui.cjs
const {chromium} = require('playwright');
const fs = require('fs');
const path = require('path');
const assert = require('assert');
const {execFileSync} = require('child_process');

execFileSync('ruby', ['-Itest', '-e', 'require "./test/test_helper"; Sketchup.active_model=Sketchup::Test::Model.new; ' +
  'File.write("design/plugin-preview-payload.json", JSON.generate(Demchenko::CadDrawer.dialog_payload))']);
const payload = JSON.parse(fs.readFileSync('design/plugin-preview-payload.json', 'utf8'));

function ruby(script, request) {
  const output = execFileSync('ruby', [script], {input: JSON.stringify(request), encoding: 'utf8'});
  return JSON.parse(output.split('\n').find(line => line.startsWith('RESULT:')).slice(7));
}

(async () => {
  const browser = await chromium.launch({headless: true, channel: 'chrome'});
  const page = await browser.newPage({viewport: {width: 380, height: 680}, deviceScaleFactor: 1});
  const errors = [];
  page.on('pageerror', e => errors.push(e.message));
  page.on('dialog', d => d.accept());
  await page.exposeFunction('rubyPlan', r => { r.selected = false; return ruby('scripts/preview_request.rb', r); });
  await page.exposeFunction('rubyCustom', r => ruby('scripts/preview_custom.rb', r));
  await page.goto('file://' + path.resolve('cad_drawer/html/dialog.html'));
  await page.evaluate(data => {
    window.calls = [];
    window.sketchup = {
      dimensions: (raw, action) => { const r = JSON.parse(raw); window.calls.push(['dimensions', action, r]);
        if (action !== 'preview') { return; }
        window.rubyPlan(r).then(p => { if (p.error) { CD.dimensionStatus(p.error, true, p.sequence, true); } else { CD.dimensionsReady(p); } }); },
      custom_preview: (id, width) => { window.calls.push(['custom_preview', id, width]);
        window.rubyCustom({id, width}).then(p => { if (p.error) { CD.customPreviewFailed(p); } else { CD.updateCustomPreview(p); } }); },
      place: p => window.calls.push(['place', p]),
      preference: (k, v) => window.calls.push(['preference', k, v]),
      favorite: (id, on) => window.calls.push(['favorite', id, on]),
      cat: id => window.calls.push(['cat', id]),
      load_edit_selection: () => window.calls.push(['load_edit_selection']),
      placement_action: (a, v) => window.calls.push(['placement_action', a, v]),
      preset: (a, raw) => window.calls.push(['preset', a, raw]),
      refresh: () => {}
    };
    CD.init(data);
  }, payload);

  const last = async name => page.evaluate(n => window.calls.filter(c => c[0] === n).slice(-1)[0], name);
  async function shot(name) {
    assert.equal(await page.evaluate(() => document.documentElement.scrollWidth <= innerWidth), true, name + ' overflow');
    const small = await page.evaluate(() => Array.from(document.querySelectorAll('button,label,input,select,p,.name,.meta,.dock-size'))
      .filter(e => { const r = e.getBoundingClientRect(); return r.width && r.height && getComputedStyle(e).visibility !== 'hidden' &&
        parseFloat(getComputedStyle(e).fontSize) < 11; }).map(e => e.className + ':' + e.textContent.slice(0, 20)));
    assert.deepEqual(small, [], name + ' tiny type');
    await page.screenshot({path: 'design/ui-' + name + '.png'});
  }
  async function settle() { await page.waitForFunction(() => !document.getElementById('placeDimensions').disabled || document.querySelector('.message.error:not([hidden])'), null, {timeout: 20000}); }

  await shot('library');
  // Chrome above the first card and whole cards in view.
  const metrics = await page.evaluate(() => {
    const lib = document.getElementById('catalog').getBoundingClientRect();
    return {chrome: Math.round(lib.top), cards: Array.from(document.querySelectorAll('.tile')).filter(t => {
      const r = t.getBoundingClientRect(); return r.top >= lib.top - 1 && r.bottom <= lib.bottom + 1; }).length};
  });
  console.log('library chrome ' + metrics.chrome + ' px, whole cards ' + metrics.cards);

  // Select, then place without opening the sheet.
  await page.locator('#roomFilter').selectOption('bedroom');
  await page.locator('.tile').nth(3).click();
  await shot('selected');
  await page.locator('#dockPlace').click();
  assert.equal(typeof (await last('place'))[1], 'string', 'catalog place by id');

  // Adjust: standard size, typed unit, live preview.
  await page.locator('#dockAdjust').click();
  await page.waitForTimeout(300);
  await shot('sheet-bed');
  await page.locator('.size-chip').nth(2).click();
  await settle();
  await page.locator('#dim_bed_width').fill('160cm');
  await settle();
  assert.equal((await last('dimensions'))[2].dimensions.bed_width, '160cm');
  await shot('sheet-bed-edited');
  await page.locator('#placeDimensions').click();
  assert.equal((await last('dimensions'))[1], 'place');

  // Sofa with too many seats for its width.
  await page.evaluate(() => CD.updatePlacement({active: false}));
  await page.locator('#roomFilter').selectOption('living');
  await page.locator('.tile[data-id="sofa_3"]').click();
  await page.locator('#dockAdjust').click();
  await page.locator('#dim_width').fill('1500');
  await settle();
  await page.locator('[data-step="1"][data-for="seats"]').click();
  await page.locator('[data-step="1"][data-for="seats"]').click();
  await page.waitForSelector('.message.error:not([hidden])', {timeout: 20000});
  assert.equal(await page.locator('#placeDimensions').isDisabled(), true, 'invalid draft blocks placing');
  await shot('sheet-invalid');

  // Sofa styles: arms, seat cushions and back regenerate through Ruby.
  await page.locator('#dim_width').fill('2600');
  await settle();
  await page.locator('[data-option="arms"][data-value="rolled"]').click();
  await settle();
  await page.locator('[data-option="cushions"][data-value="bench"]').click();
  await settle();
  await page.locator('[data-option="back"][data-value="tight"]').click();
  await settle();
  const sofa = (await last('dimensions'))[2].configuration;
  assert.deepEqual([sofa.arms, sofa.cushions, sofa.back], ['rolled', 'bench', 'tight'], 'sofa styles reach Ruby');
  assert.equal(await page.locator('#placeDimensions').isDisabled(), false, 'a valid styled sofa can be placed');
  await page.locator('#optionsSection').scrollIntoViewIfNeeded();
  await shot('sheet-sofa-options');
  await page.locator('#sheetBody').evaluate(e => e.scrollTop = 0);
  await shot('sheet-sofa-styled');
  await page.locator('#closeSheet').click();
  await page.waitForTimeout(350);

  // Custom-width door: width chips drive Ruby-generated geometry.
  await page.locator('#roomFilter').selectOption('openings');
  await page.locator('.tile[data-id="custom_door"]').click();
  await page.locator('#dockAdjust').click();
  await page.locator('.size-chip').nth(0).click();
  await page.waitForFunction(() => !document.getElementById('placeDimensions').disabled, null, {timeout: 20000});
  await shot('sheet-door');
  await page.locator('#placeDimensions').click();
  assert.equal(JSON.parse((await last('place'))[1]).width, 700, 'custom width placed');

  // Placing mode in the dock.
  await page.evaluate(() => CD.updatePlacement({active: true, id: 'custom_door', name: 'Door 700', w: 700, d: 700,
    anchor: 'hinge', anchors: ['center', 'back', 'corner', 'front', 'left', 'right', 'hinge'], angle: 0, repeat: true, smartAlign: true}));
  await page.waitForTimeout(350);
  await shot('placing');
  await page.locator('.key-chip', {hasText: 'Flip'}).click();
  assert.equal((await last('placement_action'))[1], 'flip');
  await page.evaluate(() => CD.updatePlacement({active: false}));

  // Selection banner and edit.
  await page.evaluate(() => CD.modelSelection({count: 1, editable: true, id: 'bed_queen', name: 'Queen Bed + Nightstands', w: 2630, d: 2030}));
  await shot('banner');
  await page.locator('#editSelection').click();
  assert.deepEqual(await last('load_edit_selection'), ['load_edit_selection']);
  await page.evaluate(data => CD.editSelection(Object.assign({}, data.libraries.built_in.find(b => b.id === 'bed_queen'), {selectionCount: 1})), payload);
  await page.waitForTimeout(300);
  await shot('sheet-update');
  await page.locator('#closeSheet').click();
  await page.waitForTimeout(350);

  // Menu, settings, dark compact.
  await page.locator('#menuButton').click();
  await shot('menu');
  await page.locator('.menu-item', {hasText: 'Settings'}).click();
  await page.locator('[data-theme-choice="dark"]').click();
  await page.locator('[data-density="compact"]').click();
  await shot('settings-dark');
  await page.locator('#closeSettings').click();
  await page.locator('.chip[data-chip="all"]').click();
  await shot('library-dark-compact');
  await page.locator('#search').fill('hammock');
  await shot('empty-dark');

  assert.deepEqual(errors, [], 'page errors');
  await browser.close();
  console.log('Dialog UI verified.');
})().catch(e => { console.error(e); process.exit(1); });
