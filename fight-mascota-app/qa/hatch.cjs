const assert=require('node:assert/strict');
module.exports=async function hatch(page){
 const pad=page.locator('#egg-pad'),delta={Toca:[0,0],Arriba:[0,-43],Abajo:[0,43],Izquierda:[-43,0],Derecha:[43,0]};
 await pad.waitFor();await pad.scrollIntoViewIfNeeded();const box=await pad.boundingBox(),x=box.x+box.width/2,y=box.y+box.height/2;
 async function gesture(name){const [dx,dy]=delta[name];await page.mouse.move(x,y);await page.mouse.down();if(dx||dy)await page.mouse.move(x+dx,y+dy,{steps:4});await page.mouse.up()}
 const sequence=await page.locator('#gesture-guide b').allTextContents();assert.equal(sequence.length,10);
 await gesture('Toca');await gesture('Arriba');assert.equal(await page.locator('.sigil.done').count(),0);
 await gesture('Toca');await page.clock.install();await page.clock.fastForward(19000);await page.waitForFunction(()=>document.querySelectorAll('.sigil.done').length===0);
 await page.screenshot({path:'/tmp/fm-huevo.png'});
 for(const name of sequence)await gesture(name);
 await page.getByRole('button',{name:'Entrar en el refugio'}).waitFor();
 await page.waitForTimeout(2000);await page.screenshot({path:'/tmp/fm-cascaron.png'});
 await page.getByRole('button',{name:'Entrar en el refugio'}).click();await page.getByRole('button',{name:'Mostrar la palma'}).waitFor()
}
