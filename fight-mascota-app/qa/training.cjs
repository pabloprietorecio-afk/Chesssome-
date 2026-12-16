const assert=require('node:assert/strict');
module.exports=async function training(page){
 const click=name=>page.getByRole('button',{name,exact:true}).click();
 const stats=()=>page.evaluate(()=>({attack:attributes().attack,defense:attributes().defense}));
 const before=await stats();
 for(const kind of ['Chispas','Pompas']){
  await click('Lanzar chispas y pompas');await click(kind);
  const scene=page.locator('#world');await scene.scrollIntoViewIfNeeded();
  const box=await scene.boundingBox(),x=box.x+box.width/2,y=box.y+box.height*.65;
  for(let i=0;i<3;i++){await page.mouse.move(x,y);await page.mouse.down();await page.mouse.move(x+(i%2?-75:75),y-35,{steps:5});await page.mouse.up();await page.waitForFunction(n=>document.getElementById('hud').textContent===n+' / 3',i+1)}
  await click('Volver al refugio')
 }
 await page.reload();assert.deepEqual(await stats(),{attack:before.attack+1,defense:before.defense+1});
 await click('Entrenar en el arroyo');
 for(const name of ['Guiar','Saltar','Cubrir']){
  const b=page.getByRole('button',{name,exact:true});await b.scrollIntoViewIfNeeded();
  await page.waitForFunction(()=>{const pos=parseFloat(document.querySelector('.river-track b').style.left);return pos>47&&pos<52});await b.click();
 }
 await page.getByText('Técnica aprendida · Custodia del farol',{exact:true}).waitFor();await click('Volver al refugio')
}
