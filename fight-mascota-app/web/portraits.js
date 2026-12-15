const portraitCache = new Map();
let busy=false;
function showPortrait(src,x,y,size,t) {
  let img = portraitCache.get(src);
  if (!img) { img = new Image(); img.src = src; portraitCache.set(src,img); }
  if (!img.complete || !img.naturalWidth) return;
  let top = Math.round(y-size+Math.sin(t*2)*1.6);
  g.save();
  g.beginPath(); g.arc(x,top+size/2,size/2+2,0,Math.PI*2); g.fillStyle='#bad0b2'; g.fill();
  g.beginPath(); g.arc(x,top+size/2,size/2,0,Math.PI*2); g.clip();
  g.imageSmoothingEnabled=true; g.drawImage(img,x-size/2,top,size,size); g.restore();
}
function playerArt(p,x,y,scale,t,flip,form) {
  let src=state.drafts?.[form]||currentSprite();
  if(state.stage===0||state.painted||src===starter||src==='luma-joven.webp'){
   sprite(src,x,y,scale*64,t,flip,performance.now()<animEnd?anim:'');return
  }
  if(state.vectorPaths&&!state.form&&typeof Path2D!=='undefined'){
   if(sourcePaths!==state.vectorPaths){sourcePaths=state.vectorPaths;scenePaths=sourcePaths.map(s=>[s.fill,new Path2D(s.d)])}
   g.save();g.translate(x-scale*36,y-scale*66);g.scale(scale*.28,scale*.28);for(const [fill,path] of scenePaths){g.fillStyle=fill;g.fill(path)}g.restore();return
  }
  if(state.baby)showPortrait(src,x,y,Math.round(scale*62),t);else creature(p,x,y,scale,t,flip,form);
}
function legacyReference() {
  const tile=document.createElement('canvas');tile.width=tile.height=384;
  let prev=g;
  try { g=tile.getContext('2d'); g.fillStyle='#172438'; g.fillRect(0,0,384,384); creature(state.pet,192,305,5,0,false,''); }
  finally {g=prev}
  return tile.toDataURL('image/png');
}
function makeVector(paths, raster) {
  const valid=Array.isArray(paths)&&paths.length&&paths.every(p=>typeof p.d==='string'&&/^[MLHVCSQTAZmlhvcsqtaz0-9., +\-\s]+$/.test(p.d)&&/^#[0-9a-f]{6}$/i.test(p.fill));
  if(!valid)throw Error('El ilustrador devolvió un dibujo incompleto.');
  if(raster&&!/^data:image\/(png|webp|jpeg);base64,[A-Za-z0-9+/=]+$/.test(raster))throw Error('Retrato original no válido.');
  const backdrop=raster?'<image width="256" height="256" href="'+raster+'"/>':'<rect width="256" height="256" fill="#172438"/>';
  const svg='<svg xmlns="http://www.w3.org/2000/svg" width="512" height="512" viewBox="0 0 256 256">'+backdrop+paths.map(p=>'<path fill="'+p.fill+'" d="'+p.d+'"/>').join('')+'</svg>';
  return 'data:image/svg+xml;base64,'+btoa(svg);
}
function storeChange(next) {
  localStorage.setItem(key,JSON.stringify(next)); state=next;
}
async function generatePortrait(form='') {
  if(busy)return;
  if(!state.prompt.trim()){ $('status').textContent='Describe primero tu mascota.';return; }
  busy=true;msg=form?'Dando forma a su evolución…':'Ilustrando tu criatura…';render();
  try {
    const baby=form?(state.baby||legacyReference()):null;
    const base=state.vectorPaths;
    const reference=form?(base?{paths:base}:{raster:baby}):null;
    const result=await fetch('/api/ilustrar',{method:'POST',headers:{'content-type':'application/json'},body:JSON.stringify({prompt:state.prompt,form,reference})});
    const answer=await result.json();
    if(!result.ok)throw Error(answer.error||'El dibujo no se ha completado.');
    if(!form&&!answer.personality)throw Error('La cría todavía no tiene carácter. Vuelve a intentarlo.');
    const paths=answer.paths;
    const src=makeVector(form&&base?[...base,...paths]:paths,form&&!base?baby:null);
    const check=new Image();check.src=src;await check.decode();
    const next=form?{...state,baby,drafts:{...state.drafts,[form]:src}}:{...state,baby:src,personality:answer.personality,vectorPaths:paths,evolved:null,drafts:{},pet:{type:'Criatura',element:'Original',color:'#b8a7dd'},name:state.name.trim()||'Mi criatura',stage:1};
    storeChange(next);portraitCache.clear();msg=form?'Compara los dos retratos antes de decidir.':'Tu cría ya está en el valle.';
  } catch(e) {
    msg=e.name==='QuotaExceededError'?'No hay espacio suficiente para guardar el retrato.':(e.message||'La generación no se completó.');
  } finally {busy=false;render()}
}
function aiNotice(edit=false) {
  add('p',edit?'Claude dibujará la evolución sobre el retrato original.':'Oso Studio genera tu dibujo con Claude a partir de esta descripción.','ai-note');
}
function comparison(form) {
  const gallery=add('div','','portraits');
  for(const [label,src] of [['Cría',state.baby],[form,state.evolved||state.drafts?.[form]]]) {
    const fig=document.createElement('figure'),image=new Image(),caption=document.createElement('figcaption');
    image.src=src;image.alt=state.name+' · '+label;caption.textContent=label;fig.append(image,caption);gallery.append(fig);
  }
}
