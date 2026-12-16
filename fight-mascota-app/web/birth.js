const eggArt=new Image();eggArt.src='huevo.webp';
const gestureNames={tap:'Toca',up:'Arriba',down:'Abajo',left:'Izquierda',right:'Derecha'};
const roundTitles=['Primer latido','Eco en el nido','Viento cruzado','Lluvia de estrellas','Dos corazones','Marea lunar','Constelación','Último latido'];
Object.assign(gestureNames,{hold:'Mantén',both:'Juntos'});
function freshEgg(replay=false){
 const sun=Math.random()<.5?'Sol':'Luna',moon=sun==='Sol'?'Luna':'Sol';
 const inward=z=>z==='Sol'?'right':'left';
 const vertical=Math.random()<.5?'up':'down';
 const rounds=[
  [['tap',sun],['tap',sun],['tap',moon]],
  [['tap',moon],['tap',sun],['tap',moon],['tap',sun]],
  [[inward(sun),sun],[inward(moon),moon],['tap',sun]],
  [['hold',moon],['tap',sun],['tap',sun]],
  [['tap',sun],['both','Ambos'],['tap',moon]],
  [[vertical,moon],['hold',sun],[vertical,moon]],
  [['both','Ambos'],[inward(moon),moon],['tap',sun],['both','Ambos']],
  [['tap',moon],['tap',sun],[vertical,sun],['hold',moon],['both','Ambos']]
 ];
 return {version:2,rounds,step:0,offset:0,deadline:0,replay}
}
const contacts=new Map();
let partialZone=null,hitAt=-10000,bornAt=-10000,jumpAt=null;
const reducedMotion=matchMedia('(prefers-reduced-motion: reduce)');
const seam=[[-.5,.57],[-.42,.51],[-.32,.56],[-.23,.47],[-.13,.54],[-.04,.48],[.06,.56],[.17,.46],[.27,.53],[.37,.47],[.5,.55]];
function resetBirthInput(){contacts.clear();partialZone=null;jumpAt=null;hitAt=-10000;bornAt=-10000}
function rememberBirth(){
 resetBirthInput();state.hatch=freshEgg(true);state.stage=1;msg='';save();render();
}
function goToValley(){
 if(jumpAt!==null)return;
 jumpAt=performance.now();tone(760);
 const button=document.querySelector('#controls .primary');if(button)button.disabled=true;
}
function finishBirth(){
 const replay=state.hatch.replay;delete state.hatch;resetBirthInput();
 if(!replay)addMemory('Rompió el cascarón y dio su primer salto al valle.');
 visit=null;walker={x:180,y:194};advance(1)
}
function roundTime(egg){return [4200,4000,4500,4400,4700,4500,5200,5600][egg.step]}
function updateGuide(){
 const egg=state.hatch,at=egg.offset||0,step=egg.rounds[egg.step][at];
 document.querySelectorAll('#gesture-guide .sigil').forEach((g,i)=>{g.classList.toggle('done',i<at);g.classList.toggle('now',i===at);if(i===at)g.setAttribute('aria-current','step');else g.removeAttribute('aria-current')});
 for(const tile of pad.children)tile.classList.toggle('lit',step[1]===tile.dataset.zone||step[1]==='Ambos'&&partialZone!==tile.dataset.zone);
 const cue=$('birth-cue');
 if(step[0]==='both')cue.textContent=egg.oneFinger?(partialZone?'Ahora toca el otro sello.':'Toca Sol y después Luna, o al revés.'):'Toca Sol y Luna a la vez con dos dedos.';
 else cue.textContent=step[0]==='hold'?'Mantén medio segundo en '+step[1]+' y suelta.':step[0]==='tap'?'Toca '+step[1]+'.':'Desde '+step[1]+', desliza hacia '+({left:'la izquierda',right:'la derecha',up:'arriba',down:'abajo'}[step[0]])+'.'
}
function retryEgg(egg,message){
 contacts.clear();partialZone=null;egg.offset=0;egg.deadline=0;msg=message;hitAt=-10000;save();render()
}
function clockEgg(egg){
 if(egg.step>=egg.rounds.length)return;
 const left=egg.deadline?egg.deadline-Date.now():roundTime(egg);
 if(left<=0){retryEgg(egg,'Tiempo agotado. Repite esta combinación.');return}
 const clock=$('egg-time');if(clock){clock.textContent=(Math.ceil(left/100)/10).toFixed(1)+' s';$('egg-clock').value=left}
}
function startClock(egg){if(!egg.deadline){egg.deadline=Date.now()+roundTime(egg);save()}}
function receiveGesture(gesture,zone){
 const egg=state.hatch;if(!egg||egg.step>=egg.rounds.length)return;
 if(egg.deadline&&Date.now()>=egg.deadline){clockEgg(egg);return}
 startClock(egg);
 const [type,target]=egg.rounds[egg.step][egg.offset||0];
 if(type==='both'&&egg.oneFinger&&gesture==='tap'){
  if(!partialZone){partialZone=zone;updateGuide();tone(450);return}
  if(zone!==partialZone){gesture='both';zone='Ambos'}
 }
 partialZone=null;
 if(gesture!==type||zone!==target){tone(165);retryEgg(egg,'Se perdió el ritmo. Repite esta combinación.');return}
 hitAt=performance.now();tone(380+egg.step*25+egg.offset*45);egg.offset++;
 msg='';$('status').textContent='';
 if(egg.offset<egg.rounds[egg.step].length){updateGuide();clockEgg(egg);save();return}
 contacts.clear();egg.step++;egg.offset=0;egg.deadline=0;shellCrack(.45+egg.step*.08);
 if(egg.step===egg.rounds.length){bornAt=performance.now();birthMusic()}
 save();render()
}
function shellCrack(strength){
 if(!soundOn||!audioContext)return;
 const ac=audioContext,t=ac.currentTime;
 for(const [delay,length,hz] of [[0,.09,2400],[.045,.055,3900],[.105,.12,1300]]){
  const n=Math.ceil(ac.sampleRate*length),buf=ac.createBuffer(1,n,ac.sampleRate),data=buf.getChannelData(0);
  for(let i=0;i<n;i++)data[i]=(Math.random()*2-1)*Math.pow(1-i/n,3);
  const src=ac.createBufferSource(),filter=ac.createBiquadFilter(),gain=ac.createGain();src.buffer=buf;filter.type='bandpass';filter.frequency.value=hz;gain.gain.value=.26*strength;src.connect(filter).connect(gain).connect(ac.destination);src.start(t+delay)
 }
}
function birthMusic(){
 if(!soundOn||!audioContext)return;
 const ac=audioContext,t=ac.currentTime;
 function note(hz,when,length,type,level){
  const osc=ac.createOscillator(),gain=ac.createGain();osc.type=type;osc.frequency.value=hz;const start=t+when;
  gain.gain.setValueAtTime(.0001,start);gain.gain.exponentialRampToValueAtTime(level,start+.06);gain.gain.exponentialRampToValueAtTime(.0001,start+length);
  osc.connect(gain).connect(ac.destination);osc.start(start);osc.stop(start+length)
 }
 [[146.83,220,293.66],[116.54,174.61,233.08],[130.81,196,261.63],[146.83,220,369.99]].forEach((chord,i)=>chord.forEach((hz,j)=>{note(hz,.14+i*.68,1.35,'triangle',.063);note(hz*2,.24+i*.68+j*.14,1,'sine',.041)}));
 [440,523.25,587.33,739.99,880].forEach((hz,i)=>note(hz,.62+i*.42,i===4?1.8:.7,'triangle',.065));
}
function gestureIcon(type){
 const stroke=type==='tap'?'<circle cx="23" cy="21" r="13" fill="none" stroke="#e6c481" stroke-width="2"/><circle cx="23" cy="21" r="7" fill="#ffd889"/><path d="M25 42l-8-9q-2-4 2-4l4 3-3-13q0-4 4-3l4 12q5-4 10 2l2 7-5 7z" fill="#ffeac3" stroke="#624e44" stroke-width="1.8"/>':
 '<g transform="rotate('+({up:0,right:90,down:180,left:270}[type])+' 24 24)"><path d="M19 36V23l-8 2L24 8l13 17-8-2v13z" fill="#ffdb8d" stroke="#ffedc6" stroke-width="1.8" stroke-linejoin="round"/><path d="M19 39h10m-8 4h6" stroke="#89cfc1" stroke-width="2" stroke-linecap="round"/></g>';
 return '<svg viewBox="0 0 48 48" aria-hidden="true">'+stroke+'</svg>'
}
function birthPanel(){
 let egg=state.hatch;
 if(egg.version!==2){const old=egg;egg=state.hatch=freshEgg(old.replay);egg.step=Math.min(8,Math.floor(old.step*8/old.rounds.length));save()}
 const open=egg.step===egg.rounds.length;
 $('zone').textContent='NACIMIENTO';$('land').textContent='Nido de la luna';$('species').textContent=open?'Recién nacida':'Cascarón lunar';$('hud').textContent='';
 pad.hidden=open;pad.setAttribute('aria-label','Huevo de '+state.name);
 if(open){add('h1',state.name+' ha nacido');add('p','Se asoma para verte. Ya puede dar su primer salto al valle.');const enter=button('Entrar en el refugio',goToValley,'primary');enter.id='birth-enter';enter.disabled=performance.now()-bornAt<2350;panel.append(enter);return}
 $('hud').textContent='COMBINACIÓN '+(egg.step+1)+' / 8';
 add('h1',roundTitles[egg.step]);
 const guide=add('div','','gesture-guide');guide.id='gesture-guide';guide.setAttribute('aria-label','Patrón');
 egg.rounds[egg.step].forEach(([type,zone])=>{const box=document.createElement('span');box.className='sigil';box.dataset.type=type;box.dataset.zone=zone;
 box.innerHTML=type==='both'?'<i>☀ ☾</i>':type==='hold'?'<i>◉</i>':gestureIcon(type);
 const label=document.createElement('b');label.textContent=gestureNames[type]+' · '+zone;box.append(label);guide.append(box)});
 const clock=add('div','','egg-timing');clock.innerHTML='<span>Tiempo</span><progress id="egg-clock"></progress><b id="egg-time"></b>';$('egg-clock').max=roundTime(egg);
 add('p','','birth-cue').id='birth-cue';panel.append(pad);
 const mode=button('Modo un dedo',()=>{egg.oneFinger=!egg.oneFinger;retryEgg(egg,'')},'birth-mode');mode.setAttribute('aria-pressed',String(!!egg.oneFinger));panel.append(mode);
 updateGuide();clockEgg(egg)
}
const pad=document.createElement('div');pad.id='egg-pad';pad.hidden=true;pad.setAttribute('role','group');
for(const [zone,symbol] of [['Sol','☀'],['Luna','☾']]){
 const tile=document.createElement('button');tile.type='button';tile.dataset.zone=zone;tile.setAttribute('aria-label','Sello '+zone);tile.innerHTML='<i>'+symbol+'</i><strong>'+zone+'</strong>';pad.append(tile);
 tile.addEventListener('keydown',e=>{const t={Enter:'tap',' ':'tap',ArrowUp:'up',ArrowDown:'down',ArrowLeft:'left',ArrowRight:'right',h:'hold',j:'both'}[e.key];if(t){e.preventDefault();if(!e.repeat)receiveGesture(t,t==='both'?'Ambos':zone)}});
 tile.addEventListener('click',e=>{if(e.detail===0&&!e.pointerType)receiveGesture('tap',zone)})
}
pad.addEventListener('pointerdown',e=>{
 const tile=e.target.closest('button'),egg=state.hatch;if(!tile||e.button!==0||!egg||egg.step>=8)return;e.preventDefault();
 if(egg.deadline&&Date.now()>=egg.deadline){clockEgg(egg);return}
 startClock(egg);const point={zone:tile.dataset.zone,x:e.clientX,y:e.clientY,time:performance.now(),used:false};contacts.set(e.pointerId,point);pad.setPointerCapture(e.pointerId);
 if(contacts.size===2){const other=[...contacts.values()].find(c=>c!==point);
  if(!other.used&&other.zone!==point.zone&&point.time-other.time<350){
   other.used=point.used=true;receiveGesture('both','Ambos')
  }
 }
});
pad.addEventListener('pointerup',e=>{
 const p=contacts.get(e.pointerId);contacts.delete(e.pointerId);if(!p||p.used)return;
 const dx=e.clientX-p.x,dy=e.clientY-p.y,dist=Math.hypot(dx,dy),elapsed=performance.now()-p.time;
 if(dist>=22)receiveGesture(Math.abs(dx)>Math.abs(dy)?(dx>0?'right':'left'):(dy>0?'down':'up'),p.zone);
 else if(dist<15)receiveGesture(elapsed>=430?'hold':'tap',p.zone)
});
for(const event of ['pointercancel','lostpointercapture'])pad.addEventListener(event,e=>contacts.delete(e.pointerId));
function drawEgg(ctx,x,y,w,h){
 if(eggArt.complete&&eggArt.naturalWidth){ctx.drawImage(eggArt,x,y,w,h);return}
 ctx.fillStyle='#eee0bd';ctx.beginPath();ctx.ellipse(x+w/2,y+h/2,w/2,h/2,0,0,Math.PI*2);ctx.fill()
}
function crack(ctx,points,color,width){
 ctx.beginPath();points.forEach(([x,y],i)=>i?ctx.lineTo(x,y):ctx.moveTo(x,y));ctx.strokeStyle=color;ctx.lineWidth=width;ctx.lineJoin='round';ctx.lineCap='round';ctx.stroke()
}
function birthFrame(ms){
 const egg=state.hatch,open=egg.step>=egg.rounds.length,soft=reducedMotion.matches;
 if(!open)clockEgg(egg);else if(ms-bornAt>=2350&&$('birth-enter')&&jumpAt===null)$('birth-enter').disabled=false;
 const jump=jumpAt===null?0:Math.min(1,(ms-jumpAt)/(soft?200:850));
 if(jump>=1){finishBirth();return}
 const age=Math.max(0,ms-bornAt),shine=Math.max(0,1-(ms-hitAt)/360),w=124,h=146,x=180,y=72;
 ctx.save();ctx.fillStyle='rgba(16,22,44,.34)';ctx.beginPath();ctx.ellipse(x,219,64,8,0,0,Math.PI*2);ctx.fill();
 const halo=ctx.createRadialGradient(x,151,3,x,151,105);halo.addColorStop(0,'rgba(255,215,140,.34)');halo.addColorStop(1,'rgba(255,211,135,0)');ctx.fillStyle=halo;ctx.fillRect(64,39,232,206);
 ctx.translate(x,y);if(!open&&!soft){ctx.translate(0,h);ctx.rotate(.014*Math.sin(ms*.0027)+shine*.07*Math.sin(ms*.065));ctx.translate(0,-h)}
 const edge=seam.map(([a,b])=>[a*w,b*h]);
 if(!open){
  drawEgg(ctx,-w/2,0,w,h);
  const reach=Math.min(edge.length,1+Math.floor((egg.step+(egg.offset||0)/egg.rounds[egg.step].length)*10/8));
  if(reach>1){let lines=edge.slice(0,reach);crack(ctx,lines,'#523c55',3.3);crack(ctx,lines,'#ffe7a4',1.25);
   if(egg.step>=2)crack(ctx,[edge[3],[-.26*w,.38*h],[-.21*w,.30*h]],'#78556b',1.8);
   if(egg.step>=3)crack(ctx,[edge[5],[0,.63*h],[-.05*w,.69*h]],'#856477',1.8)}
 }else{
  const reveal=soft?1:Math.min(1,Math.max(0,(age-380)/1200));
  function piece(upper){ctx.beginPath();ctx.moveTo(-w/2,upper?-2:h+2);for(const [a,b] of edge)ctx.lineTo(a,b);ctx.lineTo(w/2,upper?-2:h+2);ctx.closePath();ctx.clip();drawEgg(ctx,-w/2,0,w,h)}
  if(reveal<1){ctx.save();ctx.globalAlpha=1-reveal;ctx.translate(reveal*40,-reveal*83);ctx.rotate(reveal*.34);piece(true);ctx.restore()}
  ctx.fillStyle='#694c63';ctx.beginPath();ctx.ellipse(0,h*.515,w*.492,10,0,0,Math.PI*2);ctx.fill();
  const baby=state.baby||starter;let img=spriteCache.get(baby);if(!img){img=new Image();img.src=baby;spriteCache.set(baby,img)}
  const drawBaby=()=>{if(!img.complete||!img.naturalWidth)return;const height=113,ww=height*img.naturalWidth/img.naturalHeight;const top=h*.52-reveal*68+Math.sin(ms*.003)*1.6;
   ctx.save();if(jump===0){ctx.beginPath();ctx.rect(-w/2,-80,w,80+h*.56);ctx.clip()}ctx.drawImage(img,-ww/2+jump*73,top+jump*24-(soft?0:Math.sin(Math.PI*jump)*54),ww,height);ctx.restore()};
  if(jump<.32)drawBaby();ctx.save();piece(false);ctx.restore();crack(ctx,edge,'#f3d9a8',2.4);if(jump>=.32)drawBaby()
 }
 if(open&&age<2250){
  const phase=age/2250,flare=Math.sin(Math.PI*Math.min(1,phase*2.7)/2)*Math.pow(1-phase,1.5),radius=45+195*Math.min(1,phase*3);
  ctx.save();ctx.translate(0,h*.50);ctx.globalAlpha=flare*(soft?.35:1);const glow=ctx.createRadialGradient(0,0,1,0,0,radius);glow.addColorStop(0,'#fffef2');glow.addColorStop(.28,'#fff2be');glow.addColorStop(.66,'rgba(255,209,127,.51)');glow.addColorStop(1,'rgba(252,193,118,0)');ctx.fillStyle=glow;ctx.fillRect(-radius,-radius,2*radius,2*radius);
  if(!soft){for(let j=0;j<14;j++){ctx.save();ctx.rotate(j*2.4+phase*.18);ctx.fillStyle='rgba(255,245,197,.50)';ctx.beginPath();ctx.moveTo(-2,0);ctx.lineTo(-5,-radius*(.54+j%3*.17));ctx.lineTo(3,0);ctx.fill();ctx.restore()}
   for(let j=0;j<12;j++){const v=(j-5.5)*16,xx=v*phase*1.6,yy=-Math.sin(j*1.7)*12-190*phase+220*phase*phase;ctx.save();ctx.translate(xx,yy);ctx.rotate(j+phase*5);ctx.fillStyle=j%2?'#faf0c8':'#d4adc2';ctx.beginPath();ctx.moveTo(-3,-2);ctx.lineTo(4,-3);ctx.lineTo(1,5);ctx.fill();ctx.restore()}}
  ctx.restore()
 }
 if(!soft){for(let i=0;i<9;i++){const t=ms*.001+i*2.7,a=.3+t*.4,r=64+(i%3)*7;ctx.globalAlpha=.25+.45*Math.abs(Math.sin(t));ctx.fillStyle='#ffe2a1';const xx=Math.cos(a)*r,yy=70+Math.sin(a)*74;ctx.fillRect(xx-2,yy,4,1);ctx.fillRect(xx,yy-2,1,4)}}
 ctx.restore()
}
