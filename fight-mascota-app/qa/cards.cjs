module.exports=async function duel(page){
 let n=0;
 while(await page.locator('.battle-card').count()){
  const title=await page.locator('h1').innerText(),type=title.includes('salto')?1:title.includes('aliento')?0:2,cards=page.locator('.battle-card');
  const match=page.locator('.battle-card[data-type="'+type+'"]'),attack=page.locator('.battle-card[data-type="0"]');
  await (await match.count()?match:await attack.count()?attack:cards).first().click();await page.waitForTimeout(520);if(++n>6)throw Error('El duelo no terminó')
 }
 return n
}
