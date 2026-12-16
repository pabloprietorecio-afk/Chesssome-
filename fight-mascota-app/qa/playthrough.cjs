const {chromium}=require('playwright-core');
const fs=require('node:fs/promises'),assert=require('node:assert/strict');
(async()=>{
 const browser=await chromium.launch({executablePath:process.env.CHROME_BIN||'/usr/bin/google-chrome',headless:true,args:['--no-sandbox']});
 try{
 const page=await browser.newPage({viewport:{width:393,height:873},deviceScaleFactor:2,isMobile:true,hasTouch:true});
 const errors=[];page.on('pageerror',err=>errors.push(err.message));
 await page.route('https://appassets.androidplatform.net/assets/**',async route=>{
 const name=new URL(route.request().url()).pathname.split('/').pop();try{await route.fulfill({path:'web/'+name,contentType:({js:'application/javascript',css:'text/css',html:'text/html',webp:'image/webp'})[name.split('.').pop()]})}catch{await route.abort()}});
 await page.goto('https://appassets.androidplatform.net/assets/index.html');
 const click=async n=>page.getByRole('button',{name:n,exact:true}).click();
 await click('Jugar con Luma');await require('./hatch.cjs')(page);await require('./training.cjs')(page);await click('Mostrar la palma');await click('Mostrar la palma');await click('Animar');await click('Entrar en mi primer duelo');await click('Entrar en la arena');
 // Draw the same opponent frame with its normal art and with a failed image.
 await page.waitForFunction(()=>spriteCache.get('ambar.webp')?.naturalWidth>0);
 const visible=await page.evaluate(async()=>{
  const mini=new Image();mini.src=arenaMiniatures['ambar.webp'];await mini.decode();
  spriteCache.set(mini.src,mini);const original=spriteCache.get('ambar.webp');
  const tile=document.createElement('canvas');tile.width=360;tile.height=310;
  const previous=g,ink=()=>g.getImageData(180,50,180,210).data.filter((v,i)=>i%4===3&&v>100).length;
  try{g=tile.getContext('2d');drawOpponent(battle.rival,268,239,121,0);const normal=ink();
   g.clearRect(0,0,360,310);spriteCache.set('ambar.webp',new Image());drawOpponent(battle.rival,268,239,121,0);return [normal,ink()]
  }finally{spriteCache.set('ambar.webp',original);g=previous}
 });assert.ok(visible.every(pixels=>pixels>1200),'El rival debe ocupar su mitad de la arena con ambos retratos');
 await page.screenshot({path:'/tmp/fm-duel.png'});let n=0;n=await require('./cards.cjs')(page);
 await click('Descubrir la evolución');await page.getByRole('button',{name:/Centella|Bastión/}).first().click();await page.getByRole('button',{name:/Aceptar evolución/}).click();await page.reload();
 const save=await page.evaluate(()=>JSON.parse(localStorage.getItem('fight-mascota-v1')));assert.equal(save.stage,4);assert.ok(save.evolved);assert.equal(save.waitLessons,2);assert.ok(save.journal.length>=3);assert.equal(save.seals,1);
 await click('Visitar el refugio');await page.screenshot({path:'/tmp/fm-refuge.png'});
 assert.deepEqual(errors,[]);console.log(JSON.stringify({name:save.name,form:save.form,seals:save.seals,rounds:n,errors}));
 }finally{await browser.close()}
})().catch(e=>{console.error(e);process.exit(1)});
