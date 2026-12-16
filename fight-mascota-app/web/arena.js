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
const intention=[
 ['prepara un salto','Sigue el salto con la mirada y esquiva.',1],
 ['toma aliento','Es la ocasión de atacar.',0],
 ['levanta una onda','Cúbrete antes de que llegue la onda.',2]
];
function cue(){
 const b=battle;
 const index=challenger?([0,1,2][challenger.moves[(b.round-1)%challenger.moves.length]]):((b.last+1+Math.floor(Math.random()*2))%3);
 b.last=index;b.cue=intention[index];b.beat=performance.now();
}
const deck=[
 {type:0,title:'Zarpazo',detail:'Golpe rápido'},
 {type:1,title:'Paso de bruma',detail:'Evita un salto'},
 {type:2,title:'Custodia',detail:'Gana una carga'},
 {type:0,title:'Estallido',detail:'Libera tus cargas'},
 {type:1,title:'Finta lunar',detail:'Esquiva y carga'},
 {type:2,title:'Coraza',detail:'Cubre y carga'}
];
function playCard(id){
 const b=battle;if(!b||b.done||!b.hand.includes(id)||performance.now()<b.locked)return;
 const slot=b.hand.indexOf(id);b.hand.splice(slot,1);b.hand.push(b.draw.shift());b.draw.push(id);
 strike(deck[id].type,id)
}
function beginDuel(){
 const rival=opponent();battle={hp:14,max:14,enemy:rival.hp,rival,round:1,last:Math.floor(Math.random()*3),done:false,charge:0,hand:[0,1,2],draw:[3,4,5],moves:[],locked:0};cue();tone();msg='';render()
}
function strike(i,id){
 const b=battle,now=performance.now();if(!b||b.done||now<b.locked)return;
 const good=i===b.cue[2],beat=(now-b.beat)%1500,perfect=good&&beat>=880&&beat<=1380;
 const form=good&&['Espejismo','Centella','Bastión'][i]===state.form;
 const taught=good&&i===2&&(state.waitLessons||0)>=2;
 const bonus=id===3?b.charge*2:id===2&&state.streamGuard?1:0;
 if(id===3)b.charge=0;else if(i===2||id===4)b.charge=Math.min(2,b.charge+1);
 const stats=attributes(),basic=!b.skillUsed&&i===stats.skill.type;
 if(basic)b.skillUsed=true;
 const rival=b.rival.fighter,enemyMove=b.last;
 const enemyPower=rival?(enemyMove===0?rival.attack:3):3+circuit.indexOf(b.rival);
 const enemyBasic=rival&&!b.enemySkillUsed&&enemyMove===rival.skill;
 if(enemyBasic)b.enemySkillUsed=true;
 const counter=i===2&&good?Math.max(0,stats.defense-2):0;
 const block=rival&&enemyMove===2&&!good?rival.defense:0;
 const hit=Math.max(0,counter-block+bonus+Number(basic)+(i===0?stats.attack-2:0)+(good?3+Number(perfect)+Number(form)+Number(taught):i===0?2:1));
 const incoming=Math.max(3,enemyPower)+Number(Boolean(enemyBasic));
 const damage=good?0:Math.max(0,incoming-(i===2?stats.defense:0));
 displayBurst={start:now,x:good?258:104,y:155,color:perfect?'#ffcd6a':good?'#fff5d4':'#ee926f'};b.moves.push(i);b.enemy=Math.max(0,b.enemy-hit);b.hp=Math.max(0,b.hp-damage);
 if(good&&i===1)state.speed++;if(good&&i===2)state.guard++;
 anim=i===1?'dodge':i===2?'shield':'attack';animEnd=now+420;b.locked=now+480;
 msg=(perfect?'¡Pulso perfecto! ':good?'¡Buena lectura! ':'El rival se adelantó. ')+(taught?'Reconoció tu palma. ':'')+(basic?stats.skill.name+' +1. ':'')+'Daño '+hit+' · Recibido '+damage+'.';tone(perfect?780:good?570:220);
 if(!b.enemy||!b.hp||b.round===6){
  b.done=true;b.result=b.enemy===b.hp?'Empate en el valle':b.enemy<b.hp?'¡Victoria de '+state.name+'!':'Victoria de '+b.rival.name;
  state.duels++;recordDuel(b);save()
 }else{b.round++;cue()}render()
}
function arenaPanel(){
 const r=battle?.rival||opponent();$('land').textContent=r.title;
 if(!battle){add('h1',challenger?'Reto de '+r.name:'Duelo con '+r.name);add('p',challenger?'Te enfrentarás a su criatura y a las decisiones que guardó en su último duelo.':'Lee el gesto del rival y elige una respuesta. Acertar en la zona dorada del pulso añade daño.');if(!challenger&&(state.seals||0)>=3){const q=row();circuit.forEach((op,index)=>q.append(button(op.name,()=>{rematch=index;render()},index===rematch?'sel':'')))}
 add('small','Mazo de seis cartas. Juega una, conserva dos y roba otra. Carga al cubrirte y libera la energía con Estallido.');
 primary('Entrar en la arena',beginDuel);if(!state.painted)panel.append(button('Reilustrar mi criatura',()=>paintPet('',true),'secondary'));panel.append(button('Volver al refugio',()=>{challenger=null;advance(1)},'secondary'));return}
 const b=battle;add('h1',b.done?b.result:r.name+' '+b.cue[0]);const bars=add('div','','vitals');
 for(const [name,value,max] of [[state.name,b.hp,b.max],[r.name,b.enemy,r.hp]]){
 const line=document.createElement('div'),label=document.createElement('b'),bar=document.createElement('progress');label.textContent=name+' · '+value+'/'+max;bar.max=max;bar.value=value;line.append(label,bar);bars.append(line)}
 if(b.done){
 add('p','Sellos del valle · '+(state.seals||0)+'/3');
 primary(state.form?'Volver a mi criatura':'Descubrir la evolución',()=>{battle=null;challenger=null;advance(state.form?4:3)});return
 }
 add('p',b.cue[1]);const beat=add('div','','beat');beat.setAttribute('aria-label','Pulso de combate');beat.append(document.createElement('i'));
 add('small','Carga de '+state.name+' · '+b.charge+'/2');
 const hand=add('div','','card-hand');b.hand.forEach(id=>{
  const c=deck[id],label=['Atacar','Esquivar','Proteger'][c.type],card=button('',()=>playCard(id),'battle-card');
  card.dataset.type=c.type;card.setAttribute('aria-label',label+' · '+(id===2&&state.streamGuard?'Custodia del farol':c.title));
  for(const [tag,value] of [['i',['✦','☾','⬡'][c.type]],['small',label],['strong',id===2&&state.streamGuard?'Custodia del farol':c.title],['span',c.type===0?'Daño '+(attributes().attack+(id===3?b.charge*2:0)):c.type===2?'Bloquea '+attributes().defense:c.detail]]){const el=document.createElement(tag);el.textContent=value;card.append(el)}
  hand.append(card)
 });

}
function arenaScene(ms){
 const t=ms/1000,b=battle,r=b?.rival||opponent(),active=ms<animEnd;
 playerArt(activePet(),100,213,1.58,t,false,state.form);
 sprite(r.art,263,202,99,t+.5,true,active?'hit':'',r.tint);
 if(active&&anim==='shield'){g.save();g.strokeStyle='#adf8ee';g.lineWidth=3;g.beginPath();g.arc(104,163,49,-1.1,1.25);g.stroke();g.restore()}
 drawBurst(ms);
 if(b&&!b.done){const beat=document.querySelector('.beat i');if(beat)beat.style.left=(((ms-b.beat)%1500)/15)+'%'}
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
