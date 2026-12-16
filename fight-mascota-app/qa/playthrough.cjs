const {chromium}=require('playwright-core');
const fs=require('node:fs/promises'),assert=require('node:assert/strict');
(async()=>{
 const browser=await chromium.launch({executablePath:'/usr/bin/google-chrome',headless:true,args:['--no-sandbox']});
 try{
 const page=await browser.newPage({viewport:{width:393,height:873},deviceScaleFactor:2,isMobile:true,hasTouch:true});
 const errors=[];page.on('pageerror',err=>errors.push(err.message));
 await page.route('https://appassets.androidplatform.net/assets/**',async route=>{
 const name=new URL(route.request().url()).pathname.split('/').pop();try{await route.fulfill({path:'web/'+name,contentType:({js:'application/javascript',css:'text/css',html:'text/html',webp:'image/webp'})[name.split('.').pop()]})}catch{await route.abort()}});
 await page.goto('https://appassets.androidplatform.net/assets/index.html');
 const click=async n=>page.getByRole('button',{name:n,exact:true}).click();
 await click('Jugar con Luma');await require('./hatch.cjs')(page);await click('Mostrar la palma');await click('Mostrar la palma');await click('Animar');await click('Entrar en mi primer duelo');await click('Entrar en la arena');
 await page.screenshot({path:'/tmp/fm-duel.png'});let n=0;while(await page.getByRole('button',{name:'Atacar',exact:true}).count()){const title=await page.locator('h1').innerText();await click(title.includes('salto')?'Esquivar':title.includes('aliento')?'Atacar':'Proteger');await page.waitForTimeout(510);if(++n>7)throw Error('duel did not terminate')}
 await click('Descubrir la evolución');await page.getByRole('button',{name:/Centella|Bastión/}).first().click();await page.getByRole('button',{name:/Aceptar evolución/}).click();await page.reload();
 const save=await page.evaluate(()=>JSON.parse(localStorage.getItem('fight-mascota-v1')));assert.equal(save.stage,4);assert.ok(save.evolved);assert.equal(save.waitLessons,2);assert.ok(save.journal.length>=3);assert.equal(save.seals,1);
 await click('Visitar el refugio');await page.screenshot({path:'/tmp/fm-refuge.png'});
 assert.deepEqual(errors,[]);console.log(JSON.stringify({name:save.name,form:save.form,seals:save.seals,rounds:n,errors}));
 }finally{await browser.close()}
})().catch(e=>{console.error(e);process.exit(1)});
