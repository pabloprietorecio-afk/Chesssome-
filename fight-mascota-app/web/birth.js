const eggArt=new Image();eggArt.src='huevo.webp';
const gestureNames={tap:'Toca',up:'Arriba',down:'Abajo',left:'Izquierda',right:'Derecha'};
const arrows=['up','down','left','right'];
const pick=list=>list[Math.floor(Math.random()*list.length)];
function freshEgg(replay=false){
 const first=pick(arrows),second=pick(arrows.filter(x=>x!==first)),last=pick(arrows);
 return {rounds:[['tap','tap','tap'],[first],['tap','tap'],[second,second],['tap',last]],step:0,replay};
}
let pointer=null,hitAt=-10000,bornAt=-10000,jumpAt=null;
const reducedMotion=matchMedia('(prefers-reduced-motion: reduce)');
const seam=[[-.5,.57],[-.42,.51],[-.32,.56],[-.23,.47],[-.13,.54],[-.04,.48],[.06,.56],[.17,.46],[.27,.53],[.37,.47],[.5,.55]];
function resetBirthInput(){pointer=null;jumpAt=null;hitAt=-10000;bornAt=-10000}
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
const trialTime=18000;
function indexOfGesture(egg){return egg.rounds.slice(0,egg.step).flat().length+(egg.offset||0)}
function updateGuide(){
 const at=indexOfGesture(state.hatch);
 document.querySelectorAll('#gesture-guide .sigil').forEach((g,i)=>{g.classList.toggle('done',i<at);g.classList.toggle('now',i===at);if(i===at)g.setAttribute('aria-current','step');else g.removeAttribute('aria-current')});
}
function retryEgg(egg,message){
 egg.offset=0;egg.step=0;egg.deadline=0;msg=message;hitAt=-10000;save();render()
}
function clockEgg(egg){
 if(egg.step>=egg.rounds.length)return;
 const left=egg.deadline?egg.deadline-Date.now():trialTime;
 if(left<=0){retryEgg(egg,'Tiempo agotado. Toca para empezar desde el primer símbolo.');return}
 const clock=$('egg-time');if(clock){clock.textContent=Math.ceil(left/1000)+' s';$('egg-clock').value=left}
}
function receiveGesture(gesture){
 const egg=state.hatch;if(!egg||egg.step>=egg.rounds.length||jumpAt!==null)return;
 if(egg.deadline&&Date.now()>=egg.deadline){clockEgg(egg);return}
 if(gesture!==egg.rounds[egg.step][egg.offset||0]){tone(165);retryEgg(egg,'Ese gesto rompió el ritmo. Empieza por el primer símbolo.');return}
 if(!egg.deadline)egg.deadline=Date.now()+trialTime;
 const index=indexOfGesture(egg);hitAt=performance.now();tone((gesture==='tap'?350:510)+index*24);
 egg.offset=(egg.offset||0)+1;
 if(egg.offset===egg.rounds[egg.step].length){egg.step++;egg.offset=0;shellCrack(.45+egg.step*.12)}
 msg='';$('status').textContent='';
 if(egg.step===egg.rounds.length){bornAt=performance.now();egg.deadline=0;birthMusic();save();render()}else{save();updateGuide();clockEgg(egg)}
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
 const egg=state.hatch,open=egg.step===egg.rounds.length;
 $('zone').textContent='NACIMIENTO';$('land').textContent='Nido de la luna';$('species').textContent=open?'Recién nacida':'Cascarón lunar';$('hud').textContent='';
 pad.hidden=open;pad.setAttribute('aria-label','Huevo de '+state.name);
 if(open){add('h1',state.name+' ha nacido');add('p','Se asoma para verte. Ya puede dar su primer salto al valle.');const enter=button('Entrar en el refugio',goToValley,'primary');enter.id='birth-enter';enter.disabled=performance.now()-bornAt<2350;panel.append(enter);return}
 add('h1','Despierta a '+state.name);
 const guide=add('div','','gesture-guide');guide.id='gesture-guide';guide.setAttribute('aria-label','Patrón');
 egg.rounds.flat().forEach(t=>{const box=document.createElement('span');box.className='sigil';box.innerHTML=gestureIcon(t);const label=document.createElement('b');label.textContent=gestureNames[t];box.append(label);guide.append(box)});
 const clock=add('div','','egg-timing');clock.innerHTML='<span>Tiempo</span><progress id="egg-clock" max="18000" value="18000"></progress><b id="egg-time">18 s</b>';
 panel.append(pad);updateGuide();clockEgg(egg)
}
const pad=document.createElement('button');pad.id='egg-pad';pad.type='button';pad.hidden=true;pad.innerHTML='<strong>Zona de gestos</strong><small>Toca o desliza aquí siguiendo los símbolos</small>';
pad.addEventListener('pointerdown',e=>{
 if(pointer||!e.isPrimary||e.button!==0)return;e.preventDefault();
 pointer={id:e.pointerId,x:e.clientX,y:e.clientY,time:performance.now()};pad.setPointerCapture(e.pointerId)
});
pad.addEventListener('pointerup',e=>{
 if(!pointer||e.pointerId!==pointer.id)return;
 const p=pointer;pointer=null;const dx=e.clientX-p.x,dy=e.clientY-p.y,dist=Math.hypot(dx,dy),threshold=Math.max(16,Math.min(32,pad.clientWidth*.14));
 if(dist>=threshold){receiveGesture(Math.abs(dx)>Math.abs(dy)?(dx>0?'right':'left'):(dy>0?'down':'up'))}
 else if(dist<=threshold*.72&&performance.now()-p.time<600)receiveGesture('tap')
});
pad.addEventListener('pointercancel',()=>pointer=null);pad.addEventListener('lostpointercapture',()=>pointer=null);
pad.addEventListener('keydown',e=>{const t={Enter:'tap',' ':'tap',ArrowUp:'up',ArrowDown:'down',ArrowLeft:'left',ArrowRight:'right'}[e.key];if(t){e.preventDefault();if(!e.repeat)receiveGesture(t)}});
pad.addEventListener('click',e=>{if(e.detail===0&&!e.pointerType)receiveGesture('tap')});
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
  const reach=Math.min(edge.length,1+egg.step*2+(egg.offset?1:0));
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
