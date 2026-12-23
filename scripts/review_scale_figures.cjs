// Render the actual placement geometry at one common scale for visual review.
const fs = require('fs'), path = require('path');
const {execFileSync} = require('child_process');
const {chromium} = require('playwright');
const ruby = 'require "./test/test_helper"; cd=Demchenko::CadDrawer; ' +
  'blocks=cd::BLOCKS.select { |b| b["id"].start_with?("person_") }; ' +
  'puts "FIGURES:"+JSON.generate(blocks.map { |b| cd.dialog_block(b) })';
const output = execFileSync('ruby', ['-Itest', '-EUTF-8:UTF-8', '-e', ruby], {encoding: 'utf8'});
const blocks = JSON.parse(output.match(/^FIGURES:(.*)$/m)[1]);
function svg(b) {
  const paths = {normal: '', thin: ''}, ends = {};
  b.segments.forEach((s, i) => {
    const pen = b.lineStyles[i] || 'normal', start = s[0] + ' ' + (-s[1]), end = s[2] + ' ' + (-s[3]);
    paths[pen] = (paths[pen] || '') + (ends[pen] === start ? '' : 'M' + start) + 'L' + end;
    ends[pen] = end;
  });
  const width = b.w * .24, height = b.d * .24;
  return '<svg width="' + width + '" height="' + height + '" viewBox="-8 ' + (-b.d - 8) + ' ' + (b.w + 16) + ' ' + (b.d + 16) + '">' +
    Object.keys(paths).filter(k => paths[k]).map(k => '<path d="' + paths[k] + '" fill="none" stroke="' + (k === 'thin' ? '#717875' : '#263a33') +
      '" stroke-width="' + (k === 'thin' ? '.8' : '1.25') + '" vector-effect="non-scaling-stroke" stroke-linecap="round" stroke-linejoin="round"/>').join('') + '</svg>';
}
const html = '<!doctype html><meta charset="utf-8"><title>Plan scale figures</title><style>' +
  '*{box-sizing:border-box}body{margin:0;padding:36px;background:#eeefea;color:#263a33;font:14px "Segoe UI",sans-serif}' +
  'main{width:1160px;background:#fff;padding:30px}h1{font-size:26px;margin:0 0 7px}p{margin:0 0 28px;color:#6b746e}' +
  '.grid{display:flex}article{width:220px;border-top:1px solid #cdd3cd;margin-right:10px}.drawing{height:320px;display:flex;align-items:center;justify-content:center}' +
  'h2{font-size:14px;margin:0 0 5px}small{color:#6b746e}footer{margin-top:25px;font-size:12px;color:#6b746e}</style><main>' +
  '<h1>People for floor plans</h1><p>Curved outlines, visible direction and distinct poses. All five figures shown at the same scale.</p><div class="grid">' +
  blocks.map(b => '<article><div class="drawing">' + svg(b) + '</div><h2>' + b.name + '</h2><small>' + b.w + ' × ' + b.d + ' mm</small></article>').join('') +
  '</div><footer>Plan Crafter · Actual catalog and component linework · Figures face upwards</footer></main>';
fs.writeFileSync('design/scale-figures-review.html', html);
(async () => {
  const browser = await chromium.launch({channel: 'chrome', headless: true});
  const page = await browser.newPage({viewport: {width: 1232, height: 580}, deviceScaleFactor: 2});
  await page.goto('file://' + path.resolve('design/scale-figures-review.html'));
  await page.screenshot({path: 'design/scale-figures-review.png', fullPage: true});
  await browser.close();
  console.log('Rendered ' + blocks.length + ' scale figures.');
})().catch(e => {console.error(e); process.exit(1);});
