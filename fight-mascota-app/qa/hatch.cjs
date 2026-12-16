const assert=require('node:assert/strict');
module.exports=async function hatch(page){
 const pad=page.locator('#egg-pad');await pad.waitFor();
 const cdp=await page.context().newCDPSession(page);
 const touch=(type,touchPoints)=>cdp.send('Input.dispatchTouchEvent',{type,touchPoints});
 const point=async zone=>{const box=await pad.getByRole('button',{name:'Sello '+zone}).boundingBox();return {x:Math.round(box.x+box.width/2),y:Math.round(box.y+box.height/2)}};
 async function gesture(type,zone){
  if(type==='both'){
   const sun={...await point('Sol'),id:1},moon={...await point('Luna'),id:2};
   await touch('touchStart',[sun]);await touch('touchStart',[sun,moon]);await touch('touchEnd',[]);return
  }
  const pos=await point(zone);await touch('touchStart',[pos]);
  if(type==='hold')await page.waitForTimeout(540);
  const delta={left:[-34,0],right:[34,0],down:[0,34],up:[0,-34]}[type];
  if(delta)await touch('touchMove',[{x:pos.x+delta[0],y:pos.y+delta[1]}]);
  await touch('touchEnd',[])
 }
 for(let step=0;step<8;step++){
  await pad.scrollIntoViewIfNeeded();
  assert.equal(await page.locator('#hud').innerText(),'COMBINACIÓN '+(step+1)+' / 8');
  const moves=await page.locator('#gesture-guide .sigil').evaluateAll(nodes=>nodes.map(n=>[n.dataset.type,n.dataset.zone]));
  if(step===1){
   await gesture(...moves[0]);await gesture('tap',moves[0][1]);assert.equal(await page.locator('.sigil.done').count(),0);
   await gesture(...moves[0]);await page.waitForFunction(()=>document.querySelectorAll('.sigil.done').length===0);
   assert.equal(await page.locator('#hud').innerText(),'COMBINACIÓN 2 / 8');
   await page.reload();await pad.waitFor();await pad.scrollIntoViewIfNeeded()
  }
  if(step===4)await page.screenshot({path:'/tmp/fm-huevo.png'});
  for(const move of moves)await gesture(...move)
 }
 await page.getByRole('button',{name:'Entrar en el refugio'}).waitFor();
 await page.waitForTimeout(2000);await page.screenshot({path:'/tmp/fm-cascaron.png'});
 await page.getByRole('button',{name:'Entrar en el refugio'}).click();await page.getByRole('button',{name:'Mostrar la palma'}).waitFor();await cdp.detach()
}
