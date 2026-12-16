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
 anim=i===2?'shield':'attack';animEnd=performance.now()+360;tone(hit>=damage?560:310);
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
  return
 }
 add('p',challenger?'El rival ya tiene su orden preparada.':r.name+' suele elegir «'+orders[Math.max(0,circuit.indexOf(r))].name+'».');
 const group=add('div','','duel-orders');
 orders.forEach((order,i)=>{const btn=button('',()=>{b.selection=i;render();groupFocus(i)},'duel-order');btn.setAttribute('aria-label',order.name);btn.setAttribute('aria-pressed',String(b.selection===i));
 const title=document.createElement('strong'),hint=document.createElement('span');title.textContent=order.name;hint.textContent=order.rule;btn.append(title,hint);group.append(btn)});
 const confirm=button('Resolver asalto',resolveRound,'primary');confirm.disabled=b.selection===null;panel.append(confirm)
}
function groupFocus(index){document.querySelectorAll('.duel-order')[index]?.focus({preventScroll:true})}
function arenaScene(ms){
 const t=ms/1000,b=battle,r=b?.rival||opponent(),active=ms<animEnd;
 playerArt(activePet(),100,213,1.58,t,false,state.form);
 sprite(r.art,263,202,99,t+.5,true,active?'hit':'',r.tint);
 if(active&&anim==='shield'){g.save();g.strokeStyle='#adf8ee';g.lineWidth=3;g.beginPath();g.arc(104,163,49,-1.1,1.25);g.stroke();g.restore()}
 drawBurst(ms);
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
let displayBurst=null;
function drawBurst(ms){
 if(!displayBurst)return;
 const fraction=(ms-displayBurst.start)/500;
 if(fraction<0||fraction>=1)return;
 const {x,y,color}=displayBurst;g.save();g.globalAlpha=1-fraction;
 for(let n=0;n<9;n++){let angle=n*Math.PI*2/9+.2;
  const r=6+fraction*26;g.beginPath();g.moveTo(x+Math.cos(angle)*r,y+Math.sin(angle)*r);g.lineTo(x+Math.cos(angle)*(r+7),y+Math.sin(angle)*(r+7));g.strokeStyle=color;g.lineWidth=2;g.stroke()}
 g.restore()
}
