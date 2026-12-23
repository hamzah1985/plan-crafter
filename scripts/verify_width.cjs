// Layout regression check using the saved catalog; no SketchUp/Ruby required.
// Run: node scripts/verify_width.cjs
const { chromium } = require('playwright');
const fs = require('fs');
const path = require('path');
const { pathToFileURL } = require('url');
const assert = require('assert');

const root = path.resolve(__dirname, '..');
const payload = JSON.parse(fs.readFileSync(path.join(root, 'design/plugin-preview-payload.json'), 'utf8'));

(async () => {
  const browser = await chromium.launch({ channel: 'chrome', headless: true });
  try {
    const page = await browser.newPage();
    await page.addInitScript(() => localStorage.clear());
    const errors = [];
    page.on('pageerror', error => errors.push(error.message));
    async function check(selector, name) {
      const failures = await page.locator(selector).evaluate(root => {
        const bounds = root.getBoundingClientRect();
        return Array.from(root.querySelectorAll('button,input,select,.option-control')).filter(el => {
          const r = el.getBoundingClientRect();
          return r.width && r.height && (r.left < bounds.left - 1 || r.right > bounds.right + 1 ||
            (el.tagName === 'BUTTON' && el.scrollWidth > el.clientWidth + 1));
        }).map(el => el.id || el.textContent.trim() || el.className);
      });
      assert.deepStrictEqual(failures, [], name + ': overflowing controls');
    }
    for (const width of [360, 380, 420]) {
      await page.setViewportSize({ width, height: 680 });
      await page.goto(pathToFileURL(path.join(root, 'cad_drawer/html/dialog.html')).href);
      await page.evaluate(data => CD.init(data), payload);
      await page.addStyleTag({ content: '* { transition: none !important; }' });
      await check('.top', width + ' filters');
      assert(await page.locator('.top').evaluate(el => el.getBoundingClientRect().height <= 150), 'filters leave room for the catalog');
      await page.locator('#roomFilter').selectOption('living');
      assert.equal(await page.locator('.group-head').count(), 1, 'room filter shows one room');
      assert.equal(await page.locator('#roomFilter').evaluate(el => el === document.activeElement), true, 'room filter keeps keyboard focus');
      await page.locator('#roomFilter').selectOption('all');
      const first = page.locator('.tile').first();
      await first.focus();
      await page.keyboard.press('ArrowRight');
      assert.equal(await page.locator('.tile').nth(1).evaluate(el => el === document.activeElement), true, 'arrow keys navigate the catalog');
      await page.locator('#search').fill('sofa');
      assert(await page.locator('.tile').count() > 0, 'search still finds catalog items');
      await page.locator('#roomFilter').selectOption('bedroom');
      assert.equal(await page.locator('#search').inputValue(), '', 'choosing a room clears global search');
      await page.locator('#roomFilter').selectOption('all');
      if (width === 380) await page.screenshot({ path: path.join(root, 'design/width-library-after.png') });
      const ids = await page.locator('.tile').evaluateAll(tiles => tiles.map(tile => tile.dataset.id));
      for (const id of ids) {
        await page.evaluate(id => {
          document.getElementById('closeSheet').click();
          Array.from(document.querySelectorAll('.tile')).find(tile => tile.dataset.id === id).click();
          document.getElementById('dockAdjust').click();
          if (document.getElementById('drawingSection').open) throw new Error('Drawing options must start collapsed');
          document.getElementById('drawingSection').open = true;
        }, id);
        await check('#dock', width + ' dock ' + id);
        await check('#sheet', width + ' details ' + id);
      }
      await page.evaluate(() => {
        document.getElementById('closeSheet').click();
        document.querySelector('.tile').click();
        document.getElementById('dockAdjust').click();
        document.getElementById('optionsSection').scrollIntoView();
      });
      if (width === 380) await page.screenshot({ path: path.join(root, 'design/width-options-after.png') });
      await page.evaluate(() => {
        document.getElementById('closeSheet').click();
        document.getElementById('menuButton').click();
      });
      await check('#menu', width + ' menu');
      await page.getByRole('menuitem', { name: 'Settings', exact: true }).click();
      await check('#settingsPanel', width + ' settings');
      await page.getByRole('button', { name: 'Dark', exact: true }).click();
      await page.setViewportSize({ width, height: 480 });
      await check('#settingsPanel', width + ' short dark settings');
      if (width === 380) await page.screenshot({ path: path.join(root, 'design/width-settings-after.png') });
      console.log(width + 'px: filters, ' + ids.length + ' block details/docks, menu and settings fit');
    }
    assert.deepStrictEqual(errors, [], 'browser errors');
  } finally {
    await browser.close();
  }
})().catch(error => { console.error(error); process.exitCode = 1; });
