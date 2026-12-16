const assert=require('node:assert/strict');
module.exports=async function duel(page){
 const names=['Ataque rápido','Golpe fuerte','Defender'];let n=0;
 const button=name=>page.getByRole('button',{name,exact:true});
 while(await button('Resolver asalto').count()){
  assert.ok(await button('Resolver asalto').isDisabled());
  const before=await page.evaluate(()=>[battle.hp,battle.enemy,battle.enemyOrder]);
  await button(names[before[2]]).click();
  await button(names[(before[2]+2)%3]).click();
  assert.deepEqual(await page.evaluate(()=>[battle.hp,battle.enemy,battle.enemyOrder]),before);
  await button('Resolver asalto').click();n++;
  if(await button('Siguiente asalto').count())await button('Siguiente asalto').click();
  if(n>6)throw Error('El duelo no terminó')
 }
 return n
}
