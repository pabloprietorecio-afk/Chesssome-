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
 if(req.method!=='POST'||new URL(req.url).pathname!=='/illustrate')return new Response('',{status:404});
 const time=req.headers.get('x-issued'),signature=req.headers.get('x-signature');
 if(!signature||!time||Math.abs(Date.now()-Number(time))>90000||!Number.isFinite(Number(time)))return new Response('',{status:403});
 const raw=await req.text();if(raw.length>900000)return new Response('',{status:413});
 try{const key=await crypto.subtle.importKey('jwk',JSON.parse(env.SITE_PUBLIC_JWK),{name:'ECDSA',namedCurve:'P-256'},false,['verify']);const ok=await crypto.subtle.verify({name:'ECDSA',hash:'SHA-256'},key,Uint8Array.from(atob(signature),c=>c.charCodeAt(0)),encoder.encode(time+'\n'+raw));if(!ok)return new Response('',{status:403})}catch{return new Response('',{status:403})}
 try{return await illustrate(JSON.parse(raw),env)}catch{return json({error:'La ilustración no se completó.'},502)}
}};
