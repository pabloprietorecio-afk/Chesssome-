const circuit=[
 {name:'Ámbar',title:'Claro de los duelos',art:'ambar.webp',hp:12,tint:0},
 {name:'Selene',title:'Paso de la Luna',art:'luma-joven.webp',hp:14,tint:0},
 {name:'Ópalo',title:'Cumbre de cristal',art:'opalo.webp',hp:16,tint:0}
];
let challenger=null,soundOn=localStorage.getItem('fm-sound')!=='off',audioContext;
function tone(high=480){
 if(!soundOn)return;
 try{audioContext||=new (window.AudioContext||window.webkitAudioContext)();audioContext.resume().catch(()=>{});const osc=audioContext.createOscillator(),gain=audioContext.createGain(),now=audioContext.currentTime;osc.type='sine';osc.frequency.setValueAtTime(high,now);osc.frequency.exponentialRampToValueAtTime(high*1.35,now+.10);gain.gain.setValueAtTime(.055,now);gain.gain.exponentialRampToValueAtTime(.001,now+.16);osc.connect(gain);gain.connect(audioContext.destination);osc.start(now);osc.stop(now+.17)}catch{}
}
let rematch=2;
function opponent(){return challenger||circuit[(state.seals||0)>=3?rematch:Math.min(2,state.seals||0)]}
function recordDuel(b){
 state.lastMoves=b.moves.slice();const a=attributes();state.lastFighter={attack:a.attack,defense:a.defense,skill:a.skill.type};const win=b.enemy<b.hp;
 if(!challenger&&win)state.seals=Math.min(3,(state.seals||0)+1);
 addMemory((win?'Victoria ante ':b.enemy===b.hp?'Empate con ':'Duelo con ')+b.rival.name+' en '+b.rival.title+'.');
}
const orders=[
 {name:'Ataque rápido',rule:'Interrumpe el golpe fuerte.'},
 {name:'Golpe fuerte',rule:'Rompe la defensa.'},
 {name:'Defender',rule:'Bloquea el ataque rápido y contraataca.'}
];
function prepareRound(){
 const b=battle;
 // Commit before the player selects. Shared rivals replay their saved orders.
 const favorite=circuit.indexOf(b.rival)%3;
 b.enemyOrder=challenger?challenger.moves[(b.round-1)%challenger.moves.length]:
  Math.random()<.54?Math.max(0,favorite):Math.floor(Math.random()*3);
 b.selection=null;b.phase='choose';msg='';render()
}
function beginDuel(){
 const rival=opponent();battle={hp:14,max:14,enemy:rival.hp,rival,round:1,done:false,moves:[],skillUsed:false,enemySkillUsed:false};
 tone();prepareRound()
}
function orderDamage(order,other,stats,bonus){
 if(order===0)return other===2?Math.max(0,stats.attack+bonus-stats.block-2):stats.attack+bonus;
 if(order===1)return other===0?0:stats.attack+1+bonus;
 return other===0?1+Math.max(0,stats.defense-2)+bonus:0
}
function resolveRound(){
 const b=battle;if(!b||b.phase!=='choose'||b.selection===null)return;
 const i=b.selection,j=b.enemyOrder,stats=attributes(),r=b.rival;
 const rival=r.fighter||{attack:2+Math.max(0,circuit.indexOf(r)),defense:2,skill:-1};
 const basic=!b.skillUsed&&i===stats.skill.type,enemyBasic=!b.enemySkillUsed&&j===rival.skill;
 const bonus=Number(basic)+Number(['Espejismo','Centella','Bastión'][i]===state.form)+Number(i===2&&!!state.streamGuard)+Number(i===2&&(state.waitLessons||0)>=2);
 const hit=orderDamage(i,j,{...stats,block:rival.defense},bonus);
 const damage=orderDamage(j,i,{...rival,block:stats.defense},Number(enemyBasic));
 b.skillUsed||=basic;b.enemySkillUsed||=enemyBasic;b.moves.push(i);
 b.hp=Math.max(0,b.hp-damage);b.enemy=Math.max(0,b.enemy-hit);b.phase='result';
 if(i===1&&hit)state.speed++;if(i===2&&hit)state.guard++;
 b.hit=hit;b.damage=damage;
 b.started=performance.now();b.duration=reducedMotion.matches?320:1080;
 playClash(i,j,b.duration,hit+damage);
 if(!b.hp||!b.enemy||b.round===6){
  b.done=true;b.result=b.enemy===b.hp?'Empate en el valle':b.enemy<b.hp?'¡Victoria de '+state.name+'!':'Victoria de '+r.name;
  state.duels++;recordDuel(b);save()
 }
 render()
}
function arenaPanel(){
 const b=battle,r=b?.rival||opponent();$('land').textContent=r.title;
 $('species').textContent='Tu mascota';$('petname').textContent=state.name;
 if(!b){
  add('h1',challenger?'Reto de '+r.name:'Duelo con '+r.name);
  add('p',challenger?'Jugarás contra las órdenes que su cuidador guardó en un duelo anterior.':'Elige una orden y confirma. Los dos bandos actúan a la vez.');
  add('small','Gana quien deje al rival sin vida o conserve más vida tras seis asaltos.');
  if(!challenger&&(state.seals||0)>=3){const q=row();circuit.forEach((op,index)=>q.append(button(op.name,()=>{rematch=index;render()},index===rematch?'sel':'')))}
  primary('Entrar en la arena',beginDuel);if(!state.painted)panel.append(button('Reilustrar mi criatura',()=>paintPet('',true),'secondary'));panel.append(button('Volver al refugio',()=>{challenger=null;advance(1)},'secondary'));return
 }
 add('h1',b.done?b.result:'Asalto '+b.round+' de 6');
 const teams=add('div','','duel-teams');
 [[state.name,b.hp,b.max,b.selection],[r.name,b.enemy,r.hp,b.enemyOrder]].forEach(([name,hp,max,order],side)=>{
  const team=document.createElement('section'),tag=document.createElement('small'),title=document.createElement('strong'),health=document.createElement('span'),bar=document.createElement('progress'),command=document.createElement('b');
  tag.textContent=side?'Rival':'Tu mascota';title.textContent=name;health.textContent='Vida '+hp+' / '+max;bar.max=max;bar.value=hp;bar.setAttribute('aria-label','Vida de '+name);
  command.textContent=b.phase==='result'?orders[order].name+' · −'+(side?b.hit:b.damage)+' vida':side?'Orden preparada':order===null?'Elige una orden':orders[order].name;
  team.append(tag,title,health,bar,command);teams.append(team)
 });
 if(b.phase==='result'){
  if(b.selection===b.enemyOrder)add('p',b.selection===2?'Los dos se cubren. Ninguno recibe daño.':'Los dos atacan al mismo tiempo.');
  else add('p',[orders[0].rule,orders[1].rule,orders[2].rule][(b.selection+1)%3===b.enemyOrder?b.selection:b.enemyOrder]);
  if(b.done){add('small','Sellos del valle · '+(state.seals||0)+'/3');primary(state.form?'Volver a mi criatura':'Descubrir la evolución',()=>{battle=null;challenger=null;advance(state.form?4:3)})}
  else primary('Siguiente asalto',()=>{b.round++;prepareRound()});
  const next=panel.querySelector('.primary');const remaining=b.started+b.duration-performance.now();
  if(next&&remaining>0){next.disabled=true;setTimeout(()=>{if(battle===b&&next.isConnected)next.disabled=false},remaining)}
  return
 }
 add('p',challenger?'El rival ya tiene su orden preparada.':r.name+' suele elegir «'+orders[Math.max(0,circuit.indexOf(r))].name+'».');
 const group=add('div','','duel-orders');
 orders.forEach((order,i)=>{const btn=button('',()=>{b.selection=i;render();groupFocus(i)},'duel-order');btn.setAttribute('aria-label',order.name);btn.setAttribute('aria-pressed',String(b.selection===i));
 const icon=document.createElement('span');icon.className='order-icon';icon.setAttribute('aria-hidden','true');
 icon.innerHTML='<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linejoin="round" stroke-linecap="round">'+[
 '<path d="m4 18 11-11 5-2-2 5L7 21zM4 13l6 6M2 9l5-3"/>',
 '<path d="m5 17 10-12 5-2-1 6L8 20zM3 15l7 6M5 18l-3 4"/>',
 '<path d="M12 2c3 3 6 4 9 4 0 7-3 12-9 16C6 18 3 13 3 6c3 0 6-1 9-4zM12 7v9"/>'
 ][i]+'</svg>';
 const title=document.createElement('strong');title.textContent=order.name;btn.title=order.rule;btn.append(icon,title);group.append(btn)});
 add('small',b.selection===null?'Elige una orden.':orders[b.selection].rule,'order-hint');
 const confirm=button('Resolver asalto',resolveRound,'primary');confirm.disabled=b.selection===null;panel.append(confirm)
}
function groupFocus(index){document.querySelectorAll('.duel-order')[index]?.focus({preventScroll:true})}
function playClash(left,right,duration,totalDamage){
 if(!soundOn)return;
 try{
  audioContext||=new (window.AudioContext||window.webkitAudioContext)();const ac=audioContext;
  ac.resume().catch(()=>{});
  function note(wave,from,to,offset,length,volume,pan){
   const o=ac.createOscillator(),gain=ac.createGain(),start=ac.currentTime+offset;
   o.type=wave;o.frequency.setValueAtTime(from,start);o.frequency.exponentialRampToValueAtTime(to,start+length);
   gain.gain.setValueAtTime(.0001,start);gain.gain.exponentialRampToValueAtTime(volume,start+.016);gain.gain.exponentialRampToValueAtTime(.0001,start+length);
   o.connect(gain);if(ac.createStereoPanner){const p=ac.createStereoPanner();p.pan.value=pan;gain.connect(p).connect(ac.destination)}else gain.connect(ac.destination);o.start(start);o.stop(start+length)
  }
  const impact=.48*duration/1000;
  [left,right].forEach((order,side)=>{
   const pan=side?.48:-.48,offset=side*.035;
   if(order===0)note('triangle',420,1300,offset,.14,.075,pan);
   if(order===1)note('sawtooth',55,165,offset,impact,.046,pan);
   if(order===2){note('sine',530,790,impact+offset,.27,.078,pan);note('triangle',1050,900,impact+.05+offset,.18,.04,pan)}
  });
  if(totalDamage)note('triangle',156,38,impact,.25,.19,0)
 }catch{}
}
const rivalStandIn={type:'Zorro',element:'Brasa',color:'#f4a257',seed:2};
function drawOpponent(r,x,y,size,t){
 if(sprite(r.art,x,y,size,t,true,'',r.tint))return;
 const miniature=arenaMiniatures[r.art];
 if(miniature&&sprite(miniature,x,y,size,t,true))return;
 creature(rivalStandIn,x,y,size/54,t,true)
}
function actPose(order,phase,direction,received,soft){
 const pulse=(from,to)=>phase<from||phase>to?0:Math.sin(Math.PI*(phase-from)/(to-from));
 const advance=phase<.48?Math.max(0,(phase-.16)/.32):Math.max(0,1-(phase-.48)/.42);
 const wind=pulse(0,.27),recoil=pulse(.49,.86);
 let x=order===2?0:advance*(order===1?52:58)-wind*(order===1?12:5);
 if(received)x-=12*recoil;
 return {x:soft?0:direction*x,y:soft?0:order===1?-20*pulse(.2,.62):0,angle:soft?0:direction*(order===2?-.08*advance:.13*advance-.10*wind),guard:order===2?Math.sin(phase*Math.PI):0}
}
function arenaScene(ms){
 const b=battle,r=b?.rival||opponent(),t=ms/1000;
 const playing=b?.phase==='result'&&ms<b.started+b.duration,phase=playing?Math.max(0,(ms-b.started)/b.duration):0;
 for(let side=0;side<2;side++){
  const dir=side?-1:1,received=side?b?.hit:b?.damage,order=side?b?.enemyOrder:b?.selection;
  const pose=actPose(order,phase,dir,received,reducedMotion.matches),x=(side?268:92)+pose.x,y=239+pose.y;
  g.save();g.translate(x,y);g.rotate(pose.angle);
  if(side)drawOpponent(r,0,0,121,t+.4);else playerArt(activePet(),0,0,1.92,t,false,state.form);
  if(pose.guard>.02){g.globalAlpha=pose.guard;g.strokeStyle='#b9ffef';g.fillStyle='rgba(99,228,220,.20)';g.lineWidth=3;g.beginPath();g.ellipse(dir*32,-51,18,42,dir*.14,0,Math.PI*2);g.fill();g.stroke()}
  g.restore();
  if(playing&&phase>=.48&&received){const age=(phase-.48)/.52;g.save();g.globalAlpha=Math.min(1,(1-age)*3);g.font='bold 21px system-ui';g.textAlign='center';g.strokeStyle='#372939';g.lineWidth=3;g.fillStyle='#ffe2a0';const yy=117-(reducedMotion.matches?0:age*18);g.strokeText('−'+received,x,yy);g.fillText('−'+received,x,yy);g.restore()}
 }
 if(playing&&phase>.42&&phase<.67&&(b.hit||b.damage)&&!reducedMotion.matches){const f=(phase-.42)/.25;g.save();g.translate(180,184);g.globalAlpha=1-f;g.strokeStyle='#ffe7a9';g.lineWidth=2;for(let i=0;i<8;i++){const a=i*Math.PI/4+.2;g.beginPath();g.moveTo(Math.cos(a)*(3+15*f),Math.sin(a)*(3+15*f));g.lineTo(Math.cos(a)*(8+26*f),Math.sin(a)*(8+26*f));g.stroke()}g.restore()}
}
async function shareDuel(){
 try{
 if(!state.lastMoves?.length)throw Error('Completa un duelo para grabar tus movimientos.');
 const v=await requestStudio({task:'duel-share',ghost:{name:state.name,moves:state.lastMoves,fighter:state.lastFighter,sprite:await smallImage(currentSprite(),160,'image/webp')}});
 state.challenge=v.code;save();msg='Tu código de reto es '+v.code+'. Válido durante siete días.';render()
 }catch(e){$('status').textContent=e.message}
}
function challengePanel(){
 const d=document.createElement('details'),s=document.createElement('summary');s.textContent='Retar a otro cuidador';d.append(s);panel.append(d);
 const desc=document.createElement('p');desc.textContent='Comparte los movimientos de tu último duelo o introduce el código de otra persona.';d.append(desc);
 if(state.lastMoves)d.append(button('Crear mi código',shareDuel));
 if(state.challenge){const code=document.createElement('strong');code.textContent='Tu reto · '+state.challenge;d.append(code)}
 const field=document.createElement('input');field.placeholder='Código de 12 caracteres';field.maxLength=12;field.setAttribute('aria-label','Código de reto');d.append(field);
 d.append(button('Jugar el reto',async()=>{try{const code=field.value.trim().toUpperCase();if(!/^[A-F0-9]{12}$/.test(code))throw Error('Introduce un código de 12 caracteres.');
 const {ghost}=await requestStudio({task:'duel-read',code});challenger={name:ghost.name,title:'Arena de cuidadores',art:ghost.sprite,moves:ghost.moves,fighter:ghost.fighter,hp:14,tint:0};battle=null;advance(2)
 }catch(e){desc.textContent=e.message}}))
}
function memoryPanel(){
 const d=document.createElement('details'),s=document.createElement('summary');s.textContent='Diario de '+state.name;d.append(s);panel.append(d);if(state.baby)d.append(button('Revivir el nacimiento',rememberBirth));
 for(const entry of state.journal||[]){const p=document.createElement('p');p.textContent=entry.text;d.append(p)}
}
