const instincts=[
 {name:'Impulso',text:'El primer ataque del duelo inflige +1.',type:0},
 {name:'Reflejos',text:'Tu primer golpe fuerte suma +1 si conecta.',type:1},
 {name:'Guardián',text:'La primera protección del duelo devuelve +1.',type:2}
];
function attributes(){
 const p=state.personality||{},type=p.favorite==='nest'?2:p.favorite==='bell'?1:p.energy>=4?0:1;
 return {attack:2+(type===0?1:0)+(state.sparkRank||0),defense:1+(type===2?1:0)+(state.bubbleRank||0),skill:instincts[type]}
}
function identityPanel(){
 const stats=attributes(),sheet=add('details','','pet-sheet'),summary=document.createElement('summary');summary.textContent='Ficha de '+state.name+' · ATQ '+stats.attack+' · DEF '+stats.defense;sheet.append(summary);
 for(const line of ['Ataque '+stats.attack+' · Daño base de tus ataques.','Defensa '+stats.defense+' · Daño que bloqueas. A partir de 3, cada punto también refuerza el contraataque de una protección acertada.','Habilidad básica · '+stats.skill.name+'. '+stats.skill.text]){const p=document.createElement('p');p.textContent=line;sheet.append(p)}
}
let chase=null,chaseFinger=null;
function enterChase(){
 chase={kind:'spark',x:180,y:195,prev:performance.now(),shot:null,score:0,result:''};msg='';render()
}
function throwToy(dx,dy){
 if(!chase||chase.shot||chase.score===3||Math.hypot(dx,dy)<12)return;
 const clamp=(n,min,max)=>Math.max(min,Math.min(max,n));
 if(chase.score===0)document.querySelectorAll('.training-kind').forEach(b=>b.disabled=true);
 chase.shot={at:performance.now(),x:clamp(chase.x+dx*1.35,28,332),y:clamp(chase.y+dy*.6,144,211),fromX:chase.x,fromY:chase.y,px:chase.x,py:chase.y};
 tone(chase.kind==='spark'?660:480)
}
function chasePanel(){
 const bubble=chase.kind==='bubble';$('zone').textContent='ENTRENAMIENTO';$('land').textContent='Pradera de destellos';$('hud').textContent=chase.score+' / 3';$('species').textContent=bubble?'Pompas de jabón':'Chispas de luz';
 add('h1',chase.score===3?'¡Tres capturas!':'Lanza y persigue');
 if(chase.score===3){add('strong',chase.result);identityPanel();primary('Volver al refugio',()=>{chase=null;advance(1)});return}
 add('p','Desliza el dedo sobre el valle para lanzar. Las chispas entrenan ataque y las pompas, defensa. Atrapa tres del mismo tipo.');
 const options=row();for(const [id,title] of [['spark','Chispas'],['bubble','Pompas']]){const b=button(title,()=>{chase.kind=id;render()},'training-kind '+(chase.kind===id?'sel':''));b.disabled=!!chase.shot||chase.score>0;options.append(b)}
 const keys=row();keys.append(button('Lanzar a la izquierda',()=>throwToy(-95,-48)),button('Lanzar a la derecha',()=>throwToy(95,-48)));
 panel.append(button('Salir de la pradera',()=>{chase=null;advance(1)},'secondary'))
}
cv.addEventListener('pointerdown',e=>{if(!chase||!e.isPrimary)return;chaseFinger={id:e.pointerId,x:e.clientX,y:e.clientY};cv.setPointerCapture(e.pointerId)});
cv.addEventListener('pointerup',e=>{if(!chaseFinger||e.pointerId!==chaseFinger.id)return;const f=chaseFinger;chaseFinger=null;const scale=360/cv.getBoundingClientRect().width;throwToy((e.clientX-f.x)*scale,(e.clientY-f.y)*scale)});
cv.addEventListener('pointercancel',()=>chaseFinger=null);
function chaseFrame(ms){
 const c=chase,shot=c.shot,dt=Math.min(.09,Math.max(0,(ms-c.prev)/1000)),bubble=c.kind==='bubble';c.prev=ms;
 if(shot){
  const age=Math.max(0,(ms-shot.at)/1000),u=Math.min(1,age/(bubble?1.5:.85));
  shot.px=shot.fromX+(shot.x-shot.fromX)*u;shot.py=shot.fromY+(shot.y-shot.fromY)*u-Math.sin(Math.PI*u)*(bubble?50:34);
  const dx=shot.px-c.x,dy=shot.py-c.y,d=Math.hypot(dx,dy),step=Math.min(1,(72+6*(state.personality?.energy||2))*dt/Math.max(1,d));
  if(age>.18){c.x+=dx*step;c.y+=dy*step}
  if(u===1&&d<9){c.shot=null;c.score++;tone(bubble?730:850);
   if(c.score===3){const key=bubble?'bubbleRank':'sparkRank',val=state[key]||0;state[key]=Math.min(3,val+1);const label=bubble?'Defensa':'Ataque';c.result=val===3?label+' al máximo de entrenamiento':label+' +1 · '+attributes()[bubble?'defense':'attack']+' puntos';addMemory('Pradera: '+c.result+'.');save()}render()}
 }
 sprite(currentSprite(),c.x,c.y,82,ms/1000);
 if(c.shot){const x=shot.px,y=shot.py-30;g.save();if(bubble){const glass=g.createRadialGradient(x-4,y-4,1,x,y,13);glass.addColorStop(0,'#ddffff');glass.addColorStop(.3,'rgba(169,220,239,.16)');glass.addColorStop(.8,'rgba(209,171,234,.42)');glass.addColorStop(1,'#93e7df');g.fillStyle=glass;g.beginPath();g.arc(x,y,13,0,Math.PI*2);g.fill()}else{g.fillStyle='#ffeb99';g.shadowColor='#ffc750';g.shadowBlur=14;g.beginPath();for(let i=0;i<8;i++){const a=i*Math.PI/4,r=i%2?3:12;g.lineTo(x+Math.cos(a)*r,y+Math.sin(a)*r)}g.closePath();g.fill()}g.restore()}
}
