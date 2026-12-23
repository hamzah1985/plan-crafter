"use strict";
const assert = require("assert");
const path = require("path");
const {pathToFileURL} = require("url");
const {chromium} = require("playwright");

(async function () {
  const browser = await chromium.launch({channel:"chrome", headless:true});
  try {
    const page = await browser.newPage({viewport:{width:400,height:800}});
    await page.addInitScript(() => {
      window.calls = [];
      window.sketchup = new Proxy({}, {get:(_,name)=>(...args)=>window.calls.push([name,...args])});
    });
    await page.goto(pathToFileURL(path.resolve(__dirname,"../cad_drawer/html/dialog.html")).href);
    await page.evaluate(() => {
      const blocks = ["chair","sofa"].map(id => ({id,name:id,cat:"living",source:"built_in",w:600,d:600,segments:[[0,0,600,600]]}));
      CD.init({blocks,categories:[{id:"living",name:"Living"}],activeSource:"built_in",preferences:{view:"all"},placement:{active:false}});
    });
    const tile = page.locator('.tile[data-id="sofa"]');
    const star = tile.locator(".favorite-button");
    for (const key of ["Enter","Space"]) {
      const before = await page.evaluate(()=>window.calls.length);
      await star.focus();
      await page.keyboard.press(key);
      const actions = await page.evaluate(i=>window.calls.slice(i).map(c=>c[0]),before);
      assert(actions.includes("favorite"),JSON.stringify(actions));
      assert(!actions.includes("place"));
    }
    await tile.click();
    await page.locator("#dockPlace").focus();
    for (let i=0;i<20;i++) {
      await page.keyboard.press("Tab");
      assert(!await page.evaluate(()=>!!document.activeElement.closest("#sheet")), "closed sheet accepted tab focus");
    }
    await page.evaluate(()=>CD.updatePlacement({active:true,id:"chair",name:"Chair",anchors:["center"],angle:0}));
    await tile.dblclick();
    assert.equal(await page.evaluate(()=>window.calls.filter(c=>c[0]==="place").length),1);
    const rotate = page.getByRole("button",{name:"Rotate clockwise 90 degrees",exact:true});
    const rect = await rotate.boundingBox();
    await page.mouse.move(rect.x+rect.width/2, rect.y+rect.height/2);
    await page.mouse.down();
    await page.evaluate(()=>CD.updatePlacement({active:true,id:"chair",name:"Chair",anchors:["center"],angle:45}));
    await page.mouse.up();
    assert.equal(await page.evaluate(()=>window.calls.filter(c=>c[0]==="placement_action" && c[1]==="rotate").length),1);
    assert.equal(await page.evaluate(()=>window.calls.filter(c=>c[0]==="placement_action" && c[1]==="rotate").pop()[2]),-90);
    const suite = {id:"compact",name:"Compact loveseat",cat:"living",w:3000,d:2300,
      dimensions:{width:3000,depth:2300},segments:[[500,300,2300,300],[2300,300,2300,1800]]};
    const pocket = {id:"custom_pocket_door",name:"Pocket door",cat:"openings",custom:true,w:1880,d:100,
      clear_w:900,segments:[[0,0,1880,0],[1880,0,1880,100]]};
    const sofa = {id:"sofa",name:"Sofa",cat:"living",w:2100,d:900,dimensions:{width:2100,depth:900},segments:[[0,0,2100,0]]};
    await page.evaluate(blocks=>CD.init({blocks,categories:[{id:"living",name:"Living"},{id:"openings",name:"Openings"}],
      activeSource:"built_in",preferences:{view:"all"},placement:{active:false}}),[suite,pocket,sofa]);
    async function adjust(id) {
      await page.locator('.tile[data-id="'+id+'"]').click();
      await page.locator("#dockAdjust").click();
    }
    await adjust("compact");
    assert(await page.locator("#detailPreview svg").evaluate(svg=>{
      const v=svg.viewBox.baseVal;
      return Array.from(svg.querySelectorAll("path.dim")).every(p=>{
        const r=p.getBBox();
        return r.x>=v.x && r.y>=v.y && r.x+r.width<=v.x+v.width && r.y+r.height<=v.y+v.height;
      }) && svg.querySelectorAll("path.dim").length===2;
    }), "both overall dimension paths must fit the viewBox");
    assert(await page.locator("#anchorPicker svg").evaluate(svg=>{
      const dot=svg.querySelector('[data-anchor="corner"]'), matrix=svg.querySelector("g.ghost").transform.baseVal.consolidate().matrix;
      const origin=new DOMPoint(0,-2300).matrixTransform(matrix);
      return Math.abs(dot.cx.baseVal.value-origin.x)<0.002 && Math.abs(dot.cy.baseVal.value-origin.y)<0.002;
    }), "the corner dot must project the nominal back corner");
    await page.locator("#closeSheet").click();
    await adjust("sofa");
    const oldWidth=await page.locator("#anchorPicker .footprint").getAttribute("height");
    await page.locator("#dim_width").fill("3500");
    await page.waitForFunction(()=>window.calls.some(c=>c[0]==="dimensions" && JSON.parse(c[1]).dimensions.width==="3500"));
    await page.evaluate(block=>{
      const req=JSON.parse(window.calls.filter(c=>c[0]==="dimensions").pop()[1]);
      CD.dimensionsReady({id:"sofa",sequence:req.sequence,block:Object.assign({},block,{w:3500,segments:[[0,0,3500,0]]})});
    },sofa);
    assert.notEqual(await page.locator("#anchorPicker .footprint").getAttribute("height"),oldWidth);
    await page.locator("#closeSheet").click();
    await adjust("custom_pocket_door");
    assert.match(await page.locator("#detailPreview path.dim-width").getAttribute("d"),/^M40 0V[^M]+M940 0V/);
    await page.locator("#closeSheet").click();
    await page.evaluate(()=>CD.modelSelection({count:1,faces:1}));
    await page.locator("#faceMode").selectOption("double");
    await page.locator("#applyFace").click();
    assert.deepEqual(await page.evaluate(()=>JSON.parse(window.calls.filter(c=>c[0]==="face_draft").pop()[1])),{mode:"double"});
    console.log("Chromium passed favorite keys, closed-sheet tab order, double-click replacement, and rotation during a status update.");
  } finally { await browser.close(); }
})().catch(error => { console.error(error); process.exitCode=1; });

