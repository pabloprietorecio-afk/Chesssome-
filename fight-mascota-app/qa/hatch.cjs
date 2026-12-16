const assert=require('node:assert/strict');
module.exports=async function hatch(page){
 const pad=page.locator('#egg-pad'),names={Toca:[0,0],Arriba:[0,-43],Abajo:[0,43],Izquierda:[-43,0],Derecha:[43,0]};
 await pad.waitFor();await page.screenshot({path:'/tmp/fm-huevo.png'});
 for(let step=0;step<5;step++){
  const moves=await page.locator('#gesture-guide b').allTextContents();
  assert.ok(moves.length);
  const box=await pad.boundingBox(),x=box.x+box.width/2,y=box.y+box.height/2;
  for(const name of moves){const [dx,dy]=names[name];await page.mouse.move(x,y);await page.mouse.down();if(dx||dy)await page.mouse.move(x+dx,y+dy,{steps:4});await page.mouse.up()}
  if(step===1){await page.reload();await pad.waitFor();assert.equal(await page.locator('h1').innerText(),'Doble toque')}
 }
 await page.getByRole('button',{name:'Entrar en el refugio'}).waitFor();
 await page.waitForTimeout(950);await page.screenshot({path:'/tmp/fm-cascaron.png'});
 await page.getByRole('button',{name:'Entrar en el refugio'}).click();await page.getByRole('button',{name:'Mostrar la palma'}).waitFor();
}
