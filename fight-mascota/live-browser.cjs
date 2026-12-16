const {chromium}=require('playwright-core'),assert=require('node:assert/strict'),fs=require('node:fs/promises');
(async()=>{
 const dir='../fight-mascota-app/web/',url='https://appassets.androidplatform.net/assets/index.html',host='https://fight-mascota-qa-'+process.env.GITHUB_RUN_ID+'.pablo-prieto-recio.workers.dev';
 let ready=false;
 for(let attempt=0;attempt<24&&!ready;attempt++){
  try{const r=await fetch(host+'/beta',{method:'OPTIONS',headers:{origin:'https://appassets.androidplatform.net'}});ready=r.status===204&&r.headers.get('access-control-allow-origin')==='https://appassets.androidplatform.net'}catch{}
  if(!ready)await new Promise(resolve=>setTimeout(resolve,2500));
 }
 if(!ready)throw Error('El entorno aislado todavía no acepta solicitudes Android.');
 const browser=await chromium.launch({executablePath:'/usr/bin/google-chrome',args:['--no-sandbox']});
 try{
 const page=await browser.newPage({viewport:{width:393,height:873},deviceScaleFactor:2,isMobile:true});
 page.on('requestfailed',req=>console.log('Petición fallida',new URL(req.url()).pathname,req.failure()?.errorText));
 await page.route('https://appassets.androidplatform.net/assets/**',async route=>{
 const name=new URL(route.request().url()).pathname.split('/').pop();let type=name.split('.').pop();
 if(!['html','css','js','webp'].includes(type))return route.abort();
 if(name==='studio.js'){let js=await fs.readFile(dir+name,'utf8');return route.fulfill({contentType:'application/javascript',body:js.replace('https://fight-mascota-ilustrador.pablo-prieto-recio.workers.dev',host)})}
 return route.fulfill({path:dir+name,contentType:({js:'application/javascript',css:'text/css',html:'text/html',webp:'image/webp'})[type]});
 });
 await page.goto(url);const ticket=(await fs.readFile(process.env.RUNNER_TEMP+'/fm-invite','utf8')).trim();
 await page.locator('summary').click();await page.getByLabel('Invitación de prueba').fill(ticket);await page.getByRole('button',{name:'Activar invitación'}).click();await page.locator('summary').click();
 await page.getByLabel('Nombre de tu mascota').fill('Coral');
 await page.getByLabel('¿Cómo es tu criatura?').fill('Una osita de tormenta de color ciruela con grandes ojos miel, orejas redondas, una nube turquesa por cola y una marca blanca de estrella en la nariz');
 await page.getByRole('button',{name:'Dar vida a mi idea'}).click();
 const wait=async(test)=>{try{await page.waitForFunction(test,{},{timeout:130000})}catch(e){throw Error('Pantalla: '+await page.locator('#status').innerText())}};
 await wait(()=>!!JSON.parse(localStorage.getItem('fight-mascota-v1')).baby);
 const baby=await page.evaluate(()=>JSON.parse(localStorage.getItem('fight-mascota-v1')).baby);assert.ok(baby.startsWith('data:image/webp'));
 await fs.writeFile('/tmp/fight-generated.webp',Buffer.from(baby.split(',')[1],'base64'));
 const click=n=>page.getByRole('button',{name:n,exact:true}).click();
 await require('../fight-mascota-app/qa/hatch.cjs')(page);
 await click('Mostrar la palma');await click('Mostrar la palma');await click('Animar');await click('Entrar en mi primer duelo');await click('Entrar en la arena');await page.screenshot({path:'/tmp/fight-painted-arena.png'});
 while(await page.getByRole('button',{name:'Atacar',exact:true}).count()){const title=await page.locator('h1').innerText();await click(title.includes('salto')?'Esquivar':title.includes('aliento')?'Atacar':'Proteger');await page.waitForTimeout(510)}
 await click('Descubrir la evolución');await page.getByRole('button',{name:/Centella|Bastión/}).first().click();await page.getByRole('button',{name:/Generar evolución/}).click();
 await wait(()=>Object.keys(JSON.parse(localStorage.getItem('fight-mascota-v1')).drafts||{}).length>0);
 await page.getByRole('button',{name:/Aceptar evolución/}).click();await page.reload();
 const grown=await page.evaluate(()=>JSON.parse(localStorage.getItem('fight-mascota-v1')).evolved);await fs.writeFile('/tmp/fight-grown.webp',Buffer.from(grown.split(',')[1],'base64'));
 await page.getByText('Retar a otro cuidador',{exact:true}).click();await click('Crear mi código');await wait(()=>!!JSON.parse(localStorage.getItem('fight-mascota-v1')).challenge);
 const code=await page.evaluate(()=>JSON.parse(localStorage.getItem('fight-mascota-v1')).challenge);
 await page.getByText('Retar a otro cuidador',{exact:true}).click();await page.getByLabel('Código de reto').fill(code);await click('Jugar el reto');await page.getByRole('heading',{name:'Reto de Coral'}).waitFor();
 console.log('Cría pintada, evolución con referencia y reto asíncrono verificados en WebView simulado.');
 }finally{await browser.close()}
})().catch(err=>{console.error(err.message);process.exit(1)});
