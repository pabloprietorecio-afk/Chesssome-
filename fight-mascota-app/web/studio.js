const androidBeta=location.hostname==='appassets.androidplatform.net';
const spriteCache=new Map();
const valley=new Image();valley.src='valle.webp';
const studioPet={name:'Luma',prompt:'Una marta lunar de pelo índigo con luna de marfil en la frente, gorguera turquesa y cola color melocotón',personality:{trait:'Exploradora nocturna',note:'Inclina las orejas antes de acercarse a una campanilla.',favorite:'bell',energy:4,boldness:3}};
const starter='luma.webp',amber='ambar.webp';
function currentSprite(){return state.evolved||state.baby||starter}
function addMemory(text){
 state.journal=[{text,at:Date.now()},...(state.journal||[])].slice(0,20);
}
async function requestStudio(input){
 const headers={'content-type':'application/json'};
 if(androidBeta){const invite=localStorage.getItem('fm-invitation');if(!invite)throw Error('Activa tu invitación de tester para usar la IA o los retos. Puedes jugar con Luma sin conexión.');headers.authorization='Bearer '+invite}
 const response=await fetch(androidBeta?'https://fight-mascota-ilustrador.pablo-prieto-recio.workers.dev/beta':'/api/ilustrar',{method:'POST',headers,body:JSON.stringify(input)});
 const data=await response.json();if(!response.ok)throw Error(data.error||'El estudio de ilustración no está disponible.');return data
}
async function imageOf(src){const img=new Image();img.src=src;await img.decode();return img}
async function smallImage(src,size,type='image/png',solid=false){
 const image=await imageOf(src),tile=document.createElement('canvas');tile.width=tile.height=size;const c=tile.getContext('2d');
 if(solid){c.fillStyle='#eeeeef';c.fillRect(0,0,size,size)}
 const k=Math.min(size/image.width,size/image.height);c.drawImage(image,(size-image.width*k)/2,(size-image.height*k)/2,image.width*k,image.height*k);return tile.toDataURL(type,.84)
}
async function cutSprite(src){
 const img=await imageOf(src),tile=document.createElement('canvas');tile.width=tile.height=480;const c=tile.getContext('2d');c.drawImage(img,0,0,480,480);
 const pixels=c.getImageData(0,0,480,480),a=pixels.data,N=480*480,seen=new Uint8Array(N),queue=new Int32Array(N);let start=0,end=0;
 function offer(i){if(seen[i])return;seen[i]=1;let p=i*4;if(a[p+1]>80&&a[p+1]>a[p]*1.18+13&&a[p+1]>a[p+2]*1.16+12){queue[end++]=i;a[p+3]=0}}
 for(let k=0;k<480;k++){offer(k);offer(N-1-k);offer(k*480);offer(k*480+479)}
 while(start<end){let i=queue[start++],x=i%480;if(x)offer(i-1);if(x<479)offer(i+1);if(i>=480)offer(i-480);if(i<N-480)offer(i+480)}
 if(end<.04*N||end>.92*N)throw Error('La silueta no quedó limpia. Tu partida está guardada. Prueba otra ilustración.');
 let left=479,right=0,top=479,bottom=0;
 for(let i=0;i<N;i++){const j=i*4;if(!a[j+3])continue;let x=i%480,y=Math.floor(i/480);left=Math.min(left,x);right=Math.max(right,x);top=Math.min(top,y);bottom=Math.max(bottom,y)}
 c.putImageData(pixels,0,0);const out=document.createElement('canvas');out.width=right-left+1;out.height=bottom-top+1;out.getContext('2d').drawImage(tile,left,top,out.width,out.height,0,0,out.width,out.height);return out.toDataURL('image/webp',.91)
}
function sprite(src,x,y,height,t,flip=false,motion='',tint=0){
 if(!src)return;let image=spriteCache.get(src);if(!image){image=new Image();image.src=src;spriteCache.set(src,image)}
 if(!image.complete||!image.naturalWidth)return;
 const bob=Math.sin(t*2.7)*1.3,energy=Math.max(0,Math.min(1,(animEnd-performance.now())/420)),pulse=Math.sin(energy*Math.PI);
 let hop=motion==='dodge'?pulse*17:motion==='hit'?pulse*4:0,lunge=motion==='attack'?pulse*23:0;
 const h=height*(1+.012*Math.sin(2.7*t)),w=Math.min(height*1.45,h*image.naturalWidth/image.naturalHeight);
 g.save();g.fillStyle='rgba(20,31,53,.28)';g.beginPath();g.ellipse(x,y+1,w*.32,4,0,0,Math.PI*2);g.fill();g.translate(x+(flip?-1:1)*lunge,y+bob-hop);g.scale(flip?-1:1,1);g.rotate(motion==='hit'?pulse*-.08:Math.sin(t*1.35)*.012);
 if(tint)g.filter='hue-rotate('+tint+'deg)';g.imageSmoothingEnabled=true;g.drawImage(image,-w/2,-h,w,h);g.restore();return true
}
function adoptLuma(){
 const name=state.name.trim()||studioPet.name;state={...initial(),stage:1,hatch:freshEgg(),prompt:studioPet.prompt,name,pet:{type:'Marta lunar',element:'Luna',color:'#b8a7dd'},personality:{...studioPet.personality},baby:starter,painted:true};
 visit=null;resetBirthInput();msg='';save();render()
}
async function studioDrawing(data,base){
 if(data.image)return cutSprite(data.image);
 if(!Array.isArray(data.paths)||!data.paths.length)throw Error('El dibujo llegó incompleto.');
 const tile=document.createElement('canvas');tile.width=tile.height=480;const c=tile.getContext('2d');
 if(base){const img=await imageOf(base),scale=480/Math.max(img.width,img.height);c.drawImage(img,(480-img.width*scale)/2,(480-img.height*scale)/2,img.width*scale,img.height*scale)}
 c.scale(480/256,480/256);
 for(const path of data.paths){c.fillStyle=path.fill;c.fill(new Path2D(path.d))}
 const pixels=c.getImageData(0,0,480,480).data;let left=480,top=480,right=-1,bottom=-1;
 for(let i=3;i<pixels.length;i+=4){if(pixels[i]<8)continue;const pos=(i-3)/4,x=pos%480,y=Math.floor(pos/480);left=Math.min(left,x);right=Math.max(right,x);top=Math.min(top,y);bottom=Math.max(bottom,y)}
 if(right<=left||bottom<=top)throw Error('La silueta está vacía. Vuelve a intentarlo.');
 const out=document.createElement('canvas');out.width=right-left+1;out.height=bottom-top+1;out.getContext('2d').drawImage(tile,-left,-top);return out.toDataURL('image/webp',.94)
}
async function paintPet(form='',repaint=false){
 if(busy)return;if(!state.prompt.trim()){msg='Describe primero tu criatura.';render();return}
 busy=true;msg=form?'Ilustrando su forma joven…':'Dibujando tu criatura…';render();
 try{
  const raster=(form||repaint)?await smallImage(state.baby||legacyReference(),384,'image/png',true):null;
  const data=await requestStudio({task:'paint',acceptPaths:true,prompt:state.prompt,form,repaint,reference:raster?{raster}:null});
  const src=await studioDrawing(data,form?state.baby:null);
  if(form){storeChange({...state,drafts:{...state.drafts,[form]:src}})}
  else if(repaint){
   let evolved=null;
   if(state.form){const second=await requestStudio({task:'paint',acceptPaths:true,prompt:state.prompt,form:state.form,reference:{raster:await smallImage(src,384,'image/png',true)}});evolved=await studioDrawing(second,src)}
   storeChange({...state,baby:src,evolved,painted:true,vectorPaths:null,drafts:{},personality:state.personality||data.personality})
  }
  else{resetBirthInput();storeChange({...state,stage:1,hatch:freshEgg(),name:state.name.trim()||'Mi criatura',pet:{type:'Criatura',element:'Original',color:'#b8a7dd'},painted:true,personality:data.personality,baby:src,vectorPaths:null})}
  msg=form?'Su nueva forma está lista.':repaint?'Nueva ilustración guardada.':'El huevo ya está listo.';
 }catch(e){msg=e.name==='QuotaExceededError'?'No hay espacio para guardar la ilustración.':e.message}
 finally{busy=false;render()}
}
function settingsPanel(){
 const details=document.createElement('details'),summary=document.createElement('summary');summary.textContent=androidBeta?'Acceso de prueba y privacidad':'Invitaciones Android y privacidad';details.append(summary);panel.append(details);
 const sound=button(soundOn?'Sonido activado':'Sonido desactivado',()=>{soundOn=!soundOn;localStorage.setItem('fm-sound',soundOn?'on':'off');sound.textContent=soundOn?'Sonido activado':'Sonido desactivado';if(soundOn)tone()});details.append(sound);
 const info=document.createElement('p');info.textContent='El progreso se guarda en este dispositivo. Al generar, la descripción y, al evolucionar, el retrato se envían a Oso Studio, Anthropic y Cloudflare. Los retos compartidos incluyen apodo, ilustración y movimientos durante siete días.';details.append(info);
 const privacy=document.createElement('a');privacy.href='https://fight-mascota-ilustrador.pablo-prieto-recio.workers.dev/privacidad';privacy.textContent='Política de privacidad y contacto';privacy.target=androidBeta?'_self':'_blank';privacy.rel='noopener';details.append(privacy);
 if(state.baby){const reason=document.createElement('select');reason.setAttribute('aria-label','Motivo del aviso');for(const text of ['Ilustración inadecuada','Contenido ofensivo','Otro problema']){const opt=document.createElement('option');opt.textContent=text;reason.append(opt)}details.append(reason,button('Avisar al estudio sobre esta imagen',async()=>{try{await requestStudio({task:'flag',reason:reason.value,sprite:await smallImage(currentSprite(),160,'image/webp')});info.textContent='Aviso enviado a Oso Studio.'}catch(e){info.textContent=e.message}}))}
 if(androidBeta){
 const field=document.createElement('textarea');field.placeholder='Pega la invitación de Oso Studio';field.setAttribute('aria-label','Invitación de prueba');details.append(field,button('Activar invitación',()=>{let code=field.value.trim();if(!/^\d{13}\.[a-f0-9]{32}\.[A-Za-z0-9_-]+$/.test(code)||Number(code.split('.')[0])<Date.now()){info.textContent='Esa invitación no es válida o ha caducado.';return}localStorage.setItem('fm-invitation',code);info.textContent='Invitación guardada. Ya puedes usar la IA y los retos.'}))
 }else{
 details.append(button('Revisar avisos del estudio',async()=>{try{const {reports}=await requestStudio({task:'flags'});info.textContent=reports.length?'Avisos recibidos · '+reports.length:'No hay avisos pendientes.';for(const report of reports){const image=new Image(72,72);image.src=report.sprite;image.alt=report.reason;details.append(image,document.createTextNode(report.reason))}}catch(e){info.textContent=e.message}}));
 details.append(button('Crear invitación para un tester',async()=>{try{let r=await fetch('/api/invitar',{method:'POST',headers:{'content-type':'application/json'},body:'{}'});if(!r.ok)throw Error();let v=await r.json();let field=document.createElement('textarea');field.readOnly=true;field.value=v.ticket;field.setAttribute('aria-label','Invitación personal de 30 días');details.append(field);field.select();info.textContent='Comparte este código solo con el tester. Dura 30 días.'}catch{info.textContent='No se pudo crear la invitación.'}}))
 }
}
