// Render real Ruby-generated face linework and exercise the actual dialog.
const fs = require('fs');
const path = require('path');
const {execFileSync} = require('child_process');
const {chromium} = require('playwright');
const ruby = 'require "./test/test_helper"; cd=Demchenko::CadDrawer; ' +
  'wall=[[[0,0],[4000,0],[4000,300],[0,300]]]; ' +
  'floor=[[[0,0],[4200,0],[4200,3200],[2000,3200],[2000,1800],[0,1800]],[[2600,800],[2600,1400],[3200,1400],[3200,800]]]; ' +
  'items=%w[single double window boards tiles hatch].map { |mode| opts=cd.face_draft_options({"mode"=>mode,"spacing"=>mode=="boards" ? 150 : (mode=="tiles" ? 600 : 80),"length"=>mode=="tiles" ? 600 : 1200}.merge(mode=="window" ? {"window_id"=>"window_slider"} : {})); ' +
  '{"mode"=>mode,"lines"=>cd.face_draft_lines(%w[single double window].include?(mode) ? wall : floor,opts)} }; ' +
  'windows=%w[custom_window window_fixed window_slider window_double_hung window_casement window_awning window_bay window_corner].map { |id| src=cd.face_window_source("window_id"=>id); type=cd.face_window_type(src); depth=type=="corner" ? 1200 : 100; ' +
  '{"name"=>cd::FACE_WINDOW_NAMES[type],"depth"=>depth,"lines"=>cd.face_draft_lines([[[0,0],[2400,0],[2400,depth],[0,depth]]],cd.face_draft_options("mode"=>"window","window_id"=>id))} }; ' +
  'puts "REVIEW:"+JSON.generate({"items"=>items,"windows"=>windows,"payload"=>cd.dialog_payload,"sliderPreview"=>cd.dialog_block(cd.resized_block(cd.block_by_id("window_slider"),{},{"panels"=>"4"}))})';
const output = execFileSync('ruby', ['-Itest', '-EUTF-8:UTF-8', '-e', ruby], {encoding:'utf8', maxBuffer:32*1024*1024});
const data = JSON.parse(output.match(/^REVIEW:(.*)$/m)[1]);
const names = {single:'Single wall',double:'Double wall · 70 mm brick leaves',window:'Sliding window · fit selected opening',boards:'Staggered floor boards',tiles:'Floor tiles',hatch:'Floor hatch'};
function svg(item) {
  const wall = /single|double|window/.test(item.mode);
  return '<svg viewBox="-70 -70 4340 ' + (wall ? '440' : '3340') + '">' + item.lines.map(([a,b,style]) =>
    '<path d="M'+a[0]+' '+a[1]+'L'+b[0]+' '+b[1]+'" fill="none" stroke="'+(style==='thin'?'#89918d':'#19231e')+'" stroke-width="'+(style==='thin'?'.7':'1.6')+'" vector-effect="non-scaling-stroke"/>').join('') + '</svg>';
}
const html = '<!doctype html><meta charset="utf-8"><title>CAD from faces</title><style>*{box-sizing:border-box}body{margin:0;background:#f1f2ee;color:#19231e;font:14px "Segoe UI",sans-serif;padding:32px}main{max-width:1150px;margin:auto}h1{font-size:28px;margin:0 0 8px}p{color:#66716b;margin:0 0 24px}.walls,.floors{display:flex}.walls article{width:33.33%}.floors article{width:33.33%}article{padding:18px;background:white;border:1px solid #d9ded8;margin:0 12px 12px 0;border-radius:12px}h2{font-size:15px;margin:0 0 16px}svg{display:block;width:100%;height:auto}.floors svg{height:280px}</style><main><h1>CAD drawing from selected faces</h1><p>Actual generated geometry · wall leaves and cavity · floors clipped around concave boundaries and a hole</p><section class="walls">'+data.items.slice(0,3).map(i=>'<article><h2>'+names[i.mode]+'</h2>'+svg(i)+'</article>').join('')+'</section><section class="floors">'+data.items.slice(3).map(i=>'<article><h2>'+names[i.mode]+'</h2>'+svg(i)+'</article>').join('')+'</section></main>';
fs.writeFileSync('design/face-drafting-review.html',html);
const windowHTML='<!doctype html><meta charset="utf-8"><title>Catalog windows from faces</title><style>body{margin:0;padding:32px;background:#f1f2ee;color:#19231e;font:14px "Segoe UI",sans-serif}h1{margin:0 0 8px}p{color:#66716b;margin:0 0 24px}.grid{display:grid;grid-template-columns:repeat(4,1fr)}article{padding:16px;background:white;border:1px solid #d9ded8;margin:0 12px 12px 0;border-radius:10px}h2{font-size:14px;margin:0 0 12px}svg{display:block;width:100%;height:200px}</style><h1>Catalog windows from selected faces</h1><p>Real generated linework · opening faces shown in pale blue · 2400 mm width at one common scale</p><div class="grid">'+data.windows.map(w=>'<article><h2>'+w.name+'</h2><svg viewBox="-80 -80 2560 1440"><rect width="2400" height="'+w.depth+'" fill="#e7effc"/>'+w.lines.map(([a,b,style])=>'<path d="M'+a[0]+' '+a[1]+'L'+b[0]+' '+b[1]+'" fill="none" stroke="'+(style==='thin'?'#89918d':'#19231e')+'" stroke-width="'+(style==='thin'?'.7':'1.3')+'" '+(style==='dashed'?'stroke-dasharray="7 5" ':'')+'vector-effect="non-scaling-stroke"/>').join('')+'</svg></article>').join('')+'</div>';
fs.writeFileSync('design/face-window-types-review.html',windowHTML);
(async()=>{
  const browser=await chromium.launch({channel:'chrome',headless:true});
  try {
    const page=await browser.newPage({viewport:{width:1200,height:720},deviceScaleFactor:1.5});
    const errors=[]; page.on('pageerror',e=>errors.push(e.message));
    await page.goto('file:///'+path.resolve('design/face-drafting-review.html').replace(/\\/g,'/'));
    await page.screenshot({path:'design/face-drafting-review.png',fullPage:true});
    await page.goto('file:///'+path.resolve('design/face-window-types-review.html').replace(/\\/g,'/'));
    await page.screenshot({path:'design/face-window-types-review.png',fullPage:true});
    await page.setViewportSize({width:380,height:680});
    await page.goto('file:///'+path.resolve('cad_drawer/html/dialog.html').replace(/\\/g,'/'));
    await page.evaluate(input=>{
      const payload=input.payload;
      window.faceCalls=[];
      window.sketchup={draft_faces:function(raw){window.faceCalls.push(JSON.parse(raw));CD.faceDraftStatus('Applied to 2 faces. One Undo reverts it.',false);},
        dimensions:function(raw,action){const request=JSON.parse(raw);if(action==='preview'&&request.id==='window_slider'){CD.dimensionsReady({sequence:request.sequence,block:input.sliderPreview});}}};
      CD.init(payload); CD.modelSelection({count:2,faces:2,editable:false});
    },{payload:data.payload,sliderPreview:data.sliderPreview});
    await page.selectOption('#faceDraftMode','double');
    await page.locator('#applyFaceDraft').click();
    await page.waitForFunction(()=>window.faceCalls.length===1);
    await page.screenshot({path:'design/face-drafting-panel.png'});
    await page.selectOption('#faceDraftMode','boards');
    await page.locator('#faceDraftSpacing').fill('175 mm');
    await page.locator('#applyFaceDraft').click();
    const result=await page.evaluate(()=>({calls:window.faceCalls,overflow:document.documentElement.scrollWidth>innerWidth,buttonVisible:document.getElementById('applyFaceDraft').getBoundingClientRect().bottom<=innerHeight}));
    if(errors.length||result.overflow||!result.buttonVisible||result.calls[1].spacing!==175)throw new Error(JSON.stringify({errors,result}));
    await page.evaluate(()=>CD.setTheme && CD.setTheme('dark'));
    await page.evaluate(()=>document.documentElement.setAttribute('data-theme','dark'));
    await page.screenshot({path:'design/face-drafting-panel-dark.png'});
    await page.selectOption('#faceDraftMode','window');
    await page.locator('#applyFaceDraft').click();
    const windowResult=await page.evaluate(()=>({call:window.faceCalls[2],fieldsHidden:document.getElementById('faceDraftPatternFields').hidden}));
    if(windowResult.call.mode!=='window'||windowResult.call.window_id!=='window_slider'||!windowResult.fieldsHidden)throw new Error(JSON.stringify(windowResult));
    if(await page.locator('#faceDraftWindow').count())throw new Error('Window-type dropdown should be removed');
    const windowChoices=await page.locator('#faceDraftMode option').evaluateAll(nodes=>nodes.filter(n=>n.value==='window').map(n=>n.textContent));
    if(windowChoices.length!==1||!windowChoices[0].includes('Sliding window'))throw new Error(JSON.stringify(windowChoices));
    await page.locator('#search').fill('sliding window');
    await page.locator('.tile[data-id="window_slider"]').click();
    if(await page.locator('#faceDraftMode').inputValue()!=='window')throw new Error('Sliding Window card did not select face conversion');
    await page.locator('#dockAdjust').click();
    await page.locator('select[data-option="panels"]').selectOption('4');
    await page.locator('#closeSheet').click();
    await page.locator('#faceDraftWindowFlip').check();
    await page.locator('#applyFaceDraft').click();
    const selected=await page.evaluate(()=>window.faceCalls[window.faceCalls.length-1]);
    if(selected.window_id!=='window_slider'||selected.window_configuration.panels!=='4'||!selected.window_flip)throw new Error(JSON.stringify(selected));
    await page.waitForTimeout(400);
    await page.evaluate(()=>window.scrollTo(0,0));
    await page.screenshot({path:'design/face-drafting-window-panel.png'});
    console.log(JSON.stringify({passed:true,errors,windowChoices,selected,overflow:result.overflow,buttonVisible:result.buttonVisible}));
  } finally { await browser.close(); }
})().catch(e=>{console.error(e);process.exitCode=1;});
