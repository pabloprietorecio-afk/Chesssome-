const forms=['Centella','Bastión','Espejismo'];
const encoder=new TextEncoder();
const json=(data,status=200)=>Response.json(data,{status,headers:{'cache-control':'no-store'}});
function validPaths(paths){
 return Array.isArray(paths)&&paths.length>0&&paths.length<=64&&paths.every(p=>p&&typeof p.d==='string'&&p.d.length<=2300&&/^[MLHVCSQTAZmlhvcsqtaz0-9., +\-\s]+$/.test(p.d)&&/^#[0-9a-f]{6}$/i.test(p.fill));
}
export async function illustrate(input,env){
 const {prompt,form='',reference}=input;
 if(typeof prompt!=='string'||!prompt.trim()||prompt.length>1200||(form&&!forms.includes(form)))return json({error:'Descripción o evolución no válida.'},400);
 if(form&&!validPaths(reference?.paths)&&!(typeof reference?.raster==='string'&&/^data:image\/(png|webp|jpeg);base64,[A-Za-z0-9+/=]+$/.test(reference.raster)))return json({error:'Falta el retrato original.'},400);
 const rules='You illustrate exquisite expressive full-body fantasy game creatures as layered flat vector art. Coordinate space 256x256, face right, ample margin (all art inside 28..228). Plain transparent background; no backdrop. Use organic flowing cubic curves, a readable silhouette, eye glints, distinct materials and markings. Interpret every physical trait in the description, however unusual. Output ONLY JSON {"paths":[{"d":"SVG path data","fill":"#rrggbb"}]}. Order back to front. Absolute or relative path commands; all colors six-digit hex. Aim for 16-28 compact paths for babies, 4-10 for evolution. No stroke, scripts, markup or text.';
 const profileRules=` Invent an individual temperament tied to the creature description. Include field personality with {trait: a distinctive short Spanish nickname for its temperament, note: one short Spanish sentence describing a visible behavioral quirk, favorite: one of bell,berries,ball,nest, boldness: integer 1..5, energy: integer 1..5}. Vary preferences and traits between individuals.`;
 const onlyProfile=input.task==="personality"&&!form;
 const content=[{type:'text',text:JSON.stringify({description:prompt,task:form?'Draw ONLY visible additions (ornament, armor, or wings) to overlay on the original creature, aligning to its coordinates. Leave the face and identity markings visible.':'Draw the baby creature.',form,originalPaths:form?reference.paths:undefined})}];
 if(form&&reference.raster){const [head,data]=reference.raster.split(',');content.unshift({type:'image',source:{type:'base64',media_type:head.slice(5,-7),data}})}
 const result=await fetch('https://api.anthropic.com/v1/messages',{method:'POST',headers:{'content-type':'application/json','anthropic-version':'2023-06-01','x-api-key':env.ANTHROPIC_API_KEY},body:JSON.stringify({model:env.MODEL||'claude-haiku-5-5',max_tokens:onlyProfile?300:4700,system:onlyProfile?'Return ONLY JSON containing personality.'+profileRules:rules+(form?'':profileRules),messages:[{role:'user',content}]})});
 if(!result.ok)return json({error:result.status===429?'Claude está ocupado. Prueba en un momento.':'El servicio de ilustración no está disponible.'},503);
 const answer=await result.json();let parsed;
 try{const raw=answer.content.filter(b=>b.type==='text').map(b=>b.text).join('').trim().replace(/^\x60{3}(?:json)?\s*/i,'').replace(/\s*\x60{3}$/,'');parsed=JSON.parse(raw)}catch{}
 const p=parsed?.personality;
 if(!form&&(!p||typeof p.trait!=='string'||!p.trait.trim()||typeof p.note!=='string'||!p.note.trim()||!['bell','berries','ball','nest'].includes(p.favorite)||![p.boldness,p.energy].every(n=>Number.isInteger(n)&&n>=1&&n<=5)))return json({error:'No se completó el carácter de la mascota. Inténtalo otra vez.'},502);
 const personality=form?undefined:{trait:p.trait.slice(0,60),note:p.note.slice(0,200),favorite:p.favorite,boldness:p.boldness,energy:p.energy};
 if(onlyProfile)return json({personality});
 if(!validPaths(parsed?.paths))return json({error:'El dibujo llegó incompleto. Puedes volver a generarlo.'},502);
 return json({personality,paths:parsed.paths.map(({d,fill})=>({d,fill}))});
}
export default {async fetch(req,env){
 if(req.method==='GET'&&new URL(req.url).pathname==='/privacidad')return new Response("<!doctype html><html lang=\"es\"><meta charset=\"utf-8\"><meta name=\"viewport\" content=\"width=device-width,initial-scale=1\"><title>Privacidad · Fight Mascota</title><style>html{background:#111b2b;color:#f0ede2;font:17px/1.6 system-ui}main{max-width:680px;margin:6vh auto;padding:20px}a{color:#a6e2d4}h1,h2{line-height:1.2}small{color:#b4c7cc}</style><main><small>Oso Studio Games · Edición de pruebas · 16 de diciembre de 2026</small><h1>Privacidad de Fight Mascota</h1><p>Oso Studio Games ofrece este juego de crianza de criaturas. Puedes adoptar a Luma y recorrer la senda sin conexión. La partida, el diario, los hábitos y las ilustraciones se guardan en los datos de la aplicación de tu dispositivo.</p><h2>Creación con IA</h2><p>Si eliges generar una mascota, la descripción se transmite a la infraestructura de Oso Studio en Cloudflare y a Anthropic para interpretar su carácter. El generador de imágenes de Cloudflare procesa la descripción y, para una evolución o una nueva ilustración, el dibujo de referencia. Introduce descripciones de criaturas ficticias. La app muestra el resultado y lo guarda en tu dispositivo.</p><h2>Invitaciones, retos y avisos</h2><p>La edición Android comprueba una invitación de prueba para acceder a las funciones en línea. El servicio utiliza su identificador para limitar el uso. Una invitación dura 30 días. Cuando compartes un reto, el servicio conserva el nombre de la criatura, una miniatura y una secuencia de movimientos durante siete días. Quien tenga el código puede jugar contra esa copia.</p><p>Cuando envías un aviso, Oso Studio recibe la miniatura y el motivo elegido para revisar el contenido. Puedes pedir la eliminación de un reto o de un aviso indicando el código de reto o la fecha y una descripción del aviso. Los proveedores de infraestructura pueden procesar información técnica de conexión para prestar el servicio y resolver incidencias.</p><h2>Datos del dispositivo</h2><p>La partida se borra al eliminar los datos de Fight Mascota desde los ajustes de Android o al desinstalar la aplicación. En la edición web puedes borrar los datos del sitio en el navegador. La edición de pruebas no contiene anuncios, compras ni un SDK de análisis publicitario.</p><h2>Contacto del estudio</h2><p>Para consultas o solicitudes sobre tus datos, escribe a <a href=\"mailto:pablo.prieto.recio@gmail.com\">pablo.prieto.recio@gmail.com</a>.</p></main></html>\n",{headers:{'content-type':'text/html; charset=utf-8','cache-control':'public, max-age=3600'}});
 if(new URL(req.url).pathname==='/beta'){
  const headers={'access-control-allow-origin':nativeOrigin,'access-control-allow-headers':'content-type,authorization','access-control-allow-methods':'POST, OPTIONS','vary':'Origin'};
  if(req.headers.get('origin')!==nativeOrigin)return new Response('',{status:403});
  if(req.method==='OPTIONS')return new Response(null,{status:204,headers});
  const id=await checkedTicket(req,env);if(!id||req.method!=='POST')return Response.json({error:'Activa una invitación de prueba válida.'},{status:403,headers});
  try{const raw=await req.text();if(raw.length>900000)return new Response('',{status:413,headers});const r=await betaAction(JSON.parse(raw),env,id);return new Response(r.body,{status:r.status,headers:{...headers,'content-type':'application/json','cache-control':'no-store'}})}catch{return Response.json({error:'Servicio temporalmente no disponible.'},{status:503,headers})}
 }
 if(req.method!=='POST'||new URL(req.url).pathname!=='/illustrate')return new Response('',{status:404});
 const time=req.headers.get('x-issued'),signature=req.headers.get('x-signature');
 if(!signature||!time||Math.abs(Date.now()-Number(time))>90000||!Number.isFinite(Number(time)))return new Response('',{status:403});
 const raw=await req.text();if(raw.length>900000)return new Response('',{status:413});
 try{const key=await crypto.subtle.importKey('jwk',JSON.parse(env.SITE_PUBLIC_JWK),{name:'ECDSA',namedCurve:'P-256'},false,['verify']);const ok=await crypto.subtle.verify({name:'ECDSA',hash:'SHA-256'},key,Uint8Array.from(atob(signature),c=>c.charCodeAt(0)),encoder.encode(time+'\n'+raw));if(!ok)return new Response('',{status:403})}catch{return new Response('',{status:403})}
 try{return await betaAction(JSON.parse(raw),env,null)}catch{return json({error:'La ilustración no se completó.'},502)}
}};


export class BetaStore {
 constructor(ctx){this.db=ctx.storage}
 async fetch(req){
  const u=new URL(req.url);
  if(u.pathname==='/quota'){
   const key=new Date().toISOString().slice(0,10);
   const ok=await this.db.transaction(async tx=>{const n=await tx.get('today');const used=n?.key===key?n.used:0;if(used>=12)return false;await tx.put('today',{key,used:used+1});return true});return json({ok},ok?200:429);
  }
  if(u.pathname==='/report'){
   const report=await req.json();await this.db.put('flag:'+crypto.randomUUID(),report);return json({ok:true});
  }
  if(u.pathname==='/reports')return json({reports:Array.from((await this.db.list({prefix:'flag:',limit:100})).values())});
  if(u.pathname==='/save'){
   await this.db.put('ghost',await req.json());await this.db.setAlarm(Date.now()+7*86400000);return json({ok:true});
  }
  return json({ghost:(await this.db.get('ghost'))||null});
 }
 async alarm(){await this.db.deleteAll()}
}
const nativeOrigin='https://appassets.androidplatform.net';
const imagePrefix='data:image/';
async function checkedTicket(req,env){
 const auth=req.headers.get('authorization')||'';
 try{
  const [exp,id,sig]=auth.replace(/^Bearer /,'').split('.');
  if(!/^[a-f0-9]{32}$/.test(id)||!/^\d{13}$/.test(exp)||+exp<Date.now()||+exp>Date.now()+31*86400000)return;
  for(const jwk of [env.INVITE_PUBLIC_JWK,env.SITE_PUBLIC_JWK].filter(Boolean)){const key=await crypto.subtle.importKey('jwk',JSON.parse(jwk),{name:'ECDSA',namedCurve:'P-256'},false,['verify']);
  if(await crypto.subtle.verify({name:'ECDSA',hash:'SHA-256'},key,Uint8Array.from(atob(sig.replace(/-/g,'+').replace(/_/g,'/')),c=>c.charCodeAt(0)),encoder.encode('beta.'+exp+'.'+id)))return id;}
 }catch{}
}
async function paintedPet(input,env){
 if(typeof input.prompt!=='string'||!input.prompt.trim()||input.prompt.length>1200||input.form&&!forms.includes(input.form))return json({error:'Descripción no válida.'},400);
 const details=await illustrate({prompt:input.prompt,task:'personality'},env);
 if(!details.ok)return details;
 const {personality}=await details.json();
 const fd=new FormData();
 let directive='Invent a baby creature following the full player description: '+input.prompt;
 if(input.form||input.repaint){
  const ref=input.reference?.raster;
  if(typeof ref!=='string'||ref.length>630000||!/^data:image\/(png|jpeg|webp);base64,[a-z0-9+/=]+$/i.test(ref))return json({error:'Falta la imagen de referencia.'},400);
  const bytes=Uint8Array.from(atob(ref.split(',')[1]),c=>c.charCodeAt(0));
  fd.append('input_image_0',new Blob([bytes],{type:ref.slice(5,ref.indexOf(';'))}),'original.png');
  directive+='. The reference is the SAME individual. Keep facial markings, palette, species, limb count, ears and tail. '+(input.repaint?'Redraw its anatomy expressively, with a larger appealing face and clear eyes.':'Evolve it into a proud juvenile with '+({Centella:'swept-back lightning crests and luminous paw markings',Bastión:'rounded protective armor along the shoulders',Espejismo:'translucent iridescent fins and shimmering ear tips'}[input.form])+'.');
 }
 fd.set('prompt',directive+' Interpret as a family-friendly, clothed or furred nonhuman creature for a gentle fantasy game. One single full-body original Japanese fantasy monster game sprite, 3/4 facing right, head large and expressive, two bright catchlights, strong tapered dark-violet ink contours, carefully layered colorful cel shading, tactile fur or materials, clean readable silhouette, polished collectible illustration. All extremities visible, margins 8%. Perfectly flat solid chroma green (#00FF00) background to remove in game. No ground, text, gradients in background, shadows behind subject, green spill, props or frame.');
 fd.set('width','512');fd.set('height','512');
 let output;
 for(let attempt=0;attempt<2;attempt++){
  try{const part=new Response(fd);
   output=await env.AI.run('@cf/black-forest-labs/flux-2-klein-4b',{multipart:{body:part.body,contentType:part.headers.get('content-type')}});
   if(typeof output?.image==='string')break
  }catch{}
 }
 if(typeof output?.image!=='string'){
  if(!input.acceptPaths)return json({error:'El pintor está ocupado. Puedes volver a intentarlo.'},503);
  const sketch=await illustrate({prompt:input.prompt,form:input.form,reference:input.reference},env);
  if(!sketch.ok)return sketch;
  const {paths}=await sketch.json();return json({personality,paths})
 }
 const mime=output.image.startsWith('iVBOR')?'png':output.image.startsWith('UklGR')?'webp':'jpeg';
 return json({personality,image:imagePrefix+mime+';base64,'+output.image});
}
async function betaAction(input,env,id){
 const db=(key)=>env.BETA.get(env.BETA.idFromName(key));
 if(input.task==='flag'){
  if(!['Ilustración inadecuada','Contenido ofensivo','Otro problema'].includes(input.reason)||typeof input.sprite!=='string'||input.sprite.length>90000||!/^data:image\/webp;base64,[a-z0-9+/=]+$/i.test(input.sprite))return json({error:'Aviso no válido.'},400);
  if(id&&!(await db('reports-quota:'+id).fetch('https://store/quota')).ok)return json({error:'Límite diario alcanzado.'},429);
  return db('studio-reports').fetch('https://store/report',{method:'POST',body:JSON.stringify({reason:input.reason,sprite:input.sprite,at:Date.now()})});
 }
 if(input.task==='flags'&&!id)return db('studio-reports').fetch('https://store/reports');
 if(input.task==='duel-read'){
  if(!/^[A-F0-9]{12}$/.test(input.code))return json({error:'Código no válido.'},400);
  const res=await db('ghost:'+input.code).fetch('https://store/read');const {ghost}=await res.json();return ghost?json({ghost}):json({error:'El reto no existe o ha caducado.'},404)
 }
 if(input.task==='duel-share'){
  const v=input.ghost;
  if(!v||typeof v.name!=='string'||v.name.length>22||!Array.isArray(v.moves)||v.moves.length<1||v.moves.length>6||!v.moves.every(x=>Number.isInteger(x)&&x>=0&&x<=2)||typeof v.sprite!=='string'||v.sprite.length>90000||!/^data:image\/webp;base64,[a-z0-9+/=]+$/i.test(v.sprite))return json({error:'No se pudo preparar el reto.'},400);
  const fighter=v.fighter;
  if(fighter!=null&&(!Number.isInteger(fighter.attack)||fighter.attack<2||fighter.attack>6||!Number.isInteger(fighter.defense)||fighter.defense<1||fighter.defense>5||![0,1,2].includes(fighter.skill)))return json({error:'Ficha de combate no válida.'},400);
  if(id&&!(await db('challenge-quota:'+id).fetch('https://store/quota')).ok)return json({error:'Límite diario de retos alcanzado.'},429);
  const code=crypto.randomUUID().replaceAll('-','').slice(0,12).toUpperCase();
  await db('ghost:'+code).fetch('https://store/save',{method:'POST',body:JSON.stringify({name:v.name,sprite:v.sprite,moves:v.moves,fighter:fighter?{attack:fighter.attack,defense:fighter.defense,skill:fighter.skill}:null})});return json({code})
 }
 if(input.task==='paint'||input.task==='personality'){
  if(id&&!(await db('quota:'+id).fetch('https://store/quota')).ok)return json({error:'Has alcanzado el cupo de ilustraciones de hoy.'},429);
  return input.task==='paint'?paintedPet(input,env):illustrate(input,env);
 }
 return id?json({error:'Operación desconocida.'},400):illustrate(input,env);
}

export {paintedPet as illustratePaintedForTest};
