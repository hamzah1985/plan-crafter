// Development-only contact sheet for the Plan Crafter drafting standard.
// Renders every built-in block with the dialog's pens, one PNG per room.
//   node scripts/review_drafting.cjs [category ...]
const fs = require('fs'), path = require('path');
const {execFileSync} = require('child_process');
const {chromium} = require('playwright');

const payloadPath = 'design/drafting-review-payload.json';
execFileSync('ruby', ['-Itest', '-e', 'require "./test/test_helper"; File.write("' + payloadPath + '", JSON.generate(Demchenko::CadDrawer.dialog_payload))']);
const data = JSON.parse(fs.readFileSync(payloadPath));
const only = process.argv.slice(2);
const pens = {
  thick: 'stroke="#1c1f22" stroke-width="1.6"',
  normal: 'stroke="#1c1f22" stroke-width="1.15"',
  thin: 'stroke="#6b7176" stroke-width="0.8"',
  dashed: 'stroke="#6b7176" stroke-width="0.8" stroke-dasharray="4 3"'
};
const escape = s => String(s).replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/"/g, '&quot;');

function svg(b) {
  // Same joining as the dialog: a segment continuing its pen's last one
  // extends that subpath, so dashes run along arcs.
  const xs = [], ys = [], paths = {thick: '', normal: '', thin: '', dashed: ''}, ends = {};
  b.segments.forEach((s, i) => {
    xs.push(s[0], s[2]); ys.push(-s[1], -s[3]);
    const pen = (b.lineStyles || [])[i] || 'normal', start = s[0] + ' ' + (-s[1]), end = s[2] + ' ' + (-s[3]);
    paths[pen] += (ends[pen] === start ? '' : 'M' + start) + 'L' + end;
    ends[pen] = end;
  });
  const minX = Math.min(...xs), maxX = Math.max(...xs), minY = Math.min(...ys), maxY = Math.max(...ys);
  const pad = Math.max(maxX - minX, maxY - minY) * 0.06;
  return '<svg viewBox="' + [minX - pad, minY - pad, maxX - minX + 2 * pad, maxY - minY + 2 * pad].join(' ') + '">' +
    Object.keys(paths).filter(k => paths[k]).map(k => '<path d="' + paths[k] + '" fill="none" ' + pens[k] +
      ' stroke-linecap="round" stroke-linejoin="round" vector-effect="non-scaling-stroke"/>').join('') + '</svg>';
}

const blocks = data.libraries.built_in;
const groups = data.categories.filter(c => !only.length || only.includes(c.id))
  .map(c => ({id: c.id, name: c.name, blocks: blocks.filter(b => b.cat === c.id)}));
const html = '<!doctype html><meta charset="utf-8"><title>Drafting review</title><style>' +
  '*{box-sizing:border-box}body{margin:0;background:#e9e9e5;font:14px "Segoe UI",sans-serif;color:#1c1f22}' +
  'section{background:#fff;width:1240px;padding:24px;margin:0 0 16px}h1{font-size:20px;margin:0 0 4px}' +
  'p{margin:0 0 16px;color:#62676c;font-size:13px}.grid{display:grid;grid-template-columns:repeat(6,1fr)}' +
  'article{border:1px solid #e1e2de;padding:10px;min-height:220px}svg{display:block;width:100%;height:160px;margin-bottom:8px}' +
  'b{display:block;font-size:12.5px;font-weight:600;line-height:1.3}small{color:#6d7277;font-size:11px}</style>' +
  groups.map(g => '<section id="' + g.id + '"><h1>' + escape(g.name) + '</h1><p>Plan Crafter drafting standard · ' +
    g.blocks.length + ' blocks · normal / thin / dashed pens</p><div class="grid">' +
    g.blocks.map(b => '<article>' + svg(b) + '<b>' + escape(b.name) + '</b><small>' + escape(b.id) + ' · ' +
      Math.round(b.w) + ' × ' + Math.round(b.d) + '</small></article>').join('') + '</div></section>').join('');
fs.writeFileSync('design/drafting-review.html', html);

(async () => {
  const browser = await chromium.launch({channel: 'chrome', headless: true});
  const page = await browser.newPage({viewport: {width: 1240, height: 900}, deviceScaleFactor: 1});
  await page.goto('file://' + path.resolve('design/drafting-review.html'));
  for (const g of groups) { await page.locator('#' + g.id).screenshot({path: 'design/drafting-' + g.id + '.png'}); }
  await browser.close();
  console.log('Rendered ' + groups.reduce((n, g) => n + g.blocks.length, 0) + ' blocks.');
})().catch(e => { console.error(e); process.exit(1); });
