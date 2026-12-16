const furniture={
 bell:{name:'campanilla',x:57,y:174,action:'hace sonar la campanilla',symbol:'♫'},
 berries:{name:'cesta de bayas',x:136,y:207,action:'olfatea las bayas y prueba una',symbol:'♥'},
 ball:{name:'pelota',x:225,y:184,action:'empuja la pelota para verla rodar',symbol:'✧'},
 nest:{name:'nido',x:301,y:200,action:'se acurruca entre las hojas del nido',symbol:'z'}
};
let visit=null,walker={x:180,y:194},lastFrame=0,scenePaths=null,sourcePaths=null;
function chooseObject(profile,habits,previous,random=Math.random){
 const weights=Object.keys(furniture).map(id=>{
  let w=2+(id===profile.favorite?6:0)+(habits?.[id]||0);
  if(id==='ball')w+=profile.energy;
  if(id==='nest')w+=6-profile.energy;
  if(id==='bell')w+=profile.boldness;
  return [id,id===previous?w*.18:w];
 });
 let sample=random()*weights.reduce((sum,e)=>sum+e[1],0);
 for(const [id,w] of weights){sample-=w;if(sample<=0)return id}
 return 'nest';
}
function newVisit(id,ms){visit={id,arrived:false,taught:false,until:ms,paused:0};}
function refugeFrame(ms,p){
 const profile=state.personality,dt=Math.min(.09,Math.max(0,(ms-lastFrame)/1000));lastFrame=ms;
 if(profile&&(!visit||(visit.arrived&&ms>visit.until))){newVisit(chooseObject(profile,state.habits,visit?.id),ms);refugeLine()}
 if(visit?.paused&&ms>=visit.paused){visit.paused=0;refugeLine()}
 const obj=visit&&furniture[visit.id];
 if(obj&&ms>=visit.paused&&!visit.arrived){
  const dest=obj.x+(obj.x>190?-19:19),dx=dest-walker.x,dy=obj.y-walker.y,len=Math.hypot(dx,dy),step=(20+profile.energy*6)*dt;
  if(len<=Math.max(step,1)){walker={x:dest,y:obj.y};visit.arrived=true;visit.until=ms+6500;refugeLine()}
  else{walker.x+=dx/len*step;walker.y+=dy/len*step}
 }
 const active=visit?.arrived&&ms>visit.paused?visit.id:'';
 const layers=Object.entries(furniture).map(([id,f])=>({y:f.y,draw:()=>drawProp(id,f,ms/1000,id===active)}));
 layers.push({y:walker.y-.1,draw:()=>{
  const moving=visit&&!visit.arrived&&ms>=visit.paused;
  const bob=moving?Math.abs(Math.sin(ms*.011))*3:Math.sin(ms*.003)*.8;
  const x=walker.x,y=walker.y-bob;
  if(state.vectorPaths&&!state.form&&typeof Path2D!=='undefined'){
   if(sourcePaths!==state.vectorPaths){sourcePaths=state.vectorPaths;scenePaths=sourcePaths.map(s=>[s.fill,new Path2D(s.d)])}
   g.save();oval('#35524b',x,y,18,3);g.translate(x-37,y-67);g.scale(.29,.29);
   for(const [color,path] of scenePaths){g.fillStyle=color;g.fill(path)}g.restore()
  }else playerArt(p,x,y,1,ms/1000,false,state.form);
  if(ms<affectionUntil){g.fillStyle='#ffcbcf';g.font='bold 16px sans-serif';g.fillText('♥',x+16,y-56+(affectionUntil-ms)*.004)}
  if(active){g.fillStyle='#ffe2a0';g.font='bold 14px sans-serif';g.fillText(furniture[active].symbol,x+15,y-49+Math.sin(ms*.004)*2)}
 }});
 layers.sort((a,b)=>a.y-b.y).forEach(item=>item.draw());
}
function drawProp(id,f,t,active){
 const x=f.x,y=f.y,s=active?Math.sin(t*5):0;g.save();g.translate(x,y);
 oval('#38594c',0,1,15,3);
 if(id==='bell'){
  rect('#5c4243',-13,-31,4,32);rect('#ac7957',-12,-31,2,30);rect('#b2835e',-13,-32,23,4);
  g.translate(5,-27);g.rotate(s*.2);rect('#ddd2a4',-1,-1,2,5);oval('#eec671',0,12,6,8);rect('#f8df98',-8,16,16,3);rect('#a97b54',-1,19,3,3)
 }else if(id==='berries'){
  g.strokeStyle='#c39870';g.lineWidth=2;g.beginPath();g.arc(0,-8,10,Math.PI,0);g.stroke();
  for(let i=0;i<7;i++){let xx=(i%4)*5-8,yy=-7-Math.floor(i/4)*4;oval(i%2?'#bc596a':'#e99490',xx,yy-(active&&i===5?Math.abs(s)*4:0),3,3);rect('#a2c891',xx,yy-3,2,1)}
  poly('#aa7052',[[-13,-8],[13,-8],[9,0],[-9,0]]);rect('#e4b87b',-13,-8,26,2)
 }else if(id==='ball'){
  g.translate(s*6,0);oval('#523e57',0,-8,10,10);oval('#dc8078',0,-9,9,9);poly('#ffe3a2',[[-8,-12],[-4,-17],[7,-5],[4,-2]]);rect('#fff0bc',-4,-16,3,2)
 }else{
  oval('#7d5b45',0,-4,18,6);oval('#c59c6c',0,-6,16,5);oval('#696b53',0,-7,11,3);
  for(let i=0;i<5;i++)poly(i%2?'#81a979':'#adc38d',[[-14+i*6,-4],[-20+i*6,-13-i%2*3],[-11+i*6,-10],[-8+i*6,-5]])
 }
 g.restore()
}
function refugeLine(){
 const node=$('refuge-action');if(!node||!visit)return;
 const f=furniture[visit.id];
 node.textContent=state.name+' '+(performance.now()<visit.paused?'se detiene ante tu señal.':visit.arrived?f.action+'.':'se acerca a su '+f.name+'.');
 for(const b of document.querySelectorAll('.lesson'))b.disabled=visit.taught;
}
function teach(wait){
 if(!visit||visit.taught)return;
 visit.taught=true;state.habits||={};const f=furniture[visit.id];state.care=Math.min(3,state.care+1);
 if(wait){state.waitLessons=(state.waitLessons||0)+1;state.guard++;visit.paused=performance.now()+Math.min(4500,1600+700*state.waitLessons);visit.until=Math.max(visit.until,visit.paused+1800);msg=state.waitLessons>=2?'Reconoce la palma y espera contigo.':'Al ver tu palma se detiene un instante.'}
 else{state.habits[visit.id]=Math.min(10,(state.habits[visit.id]||0)+2);state.speed++;msg='Has celebrado su interés por su '+f.name+'. Volverá a buscarla con más frecuencia.'}
 if(wait&&state.waitLessons===2)addMemory('Aprendió tu señal de espera.');tone(wait?350:640);save();render()
}
async function discoverProfile(){
 if(busy)return;busy=true;msg='Descubriendo su carácter…';render();
 try{const v=await requestStudio({task:'personality',prompt:state.prompt});if(!v.personality)throw Error(v.error||'No se pudo descubrir su carácter.');state.personality=v.personality;save();msg='Ya puedes observar qué le llama la atención.'}
 catch(e){msg=e.message}finally{busy=false;render()}
}
function refugePanel(){
 add('h1','El refugio de '+state.name);
 identityPanel();panel.append(button('Lanzar chispas y pompas',enterChase,'secondary'));
 if(!state.personality){add('p','Claude puede descubrir el carácter de tu mascota a partir de su descripción.');primary('Descubrir su carácter',discoverProfile);return}
 panel.append(button("Entrenar en el arroyo",enterStream,"secondary"));
 const p=state.personality;
 add('strong',p.trait);add('p',p.note);
 const line=add('p','','refuge-action');line.id='refuge-action';line.setAttribute('aria-live','polite');
 add('p','Toca un objeto del valle para invitarla a acercarse. También puedes animarla o enseñarle a esperar.');
 const r=row();r.append(button('Animar',()=>teach(false),'lesson'),button('Mostrar la palma',()=>teach(true),'lesson'));
 if(!visit)newVisit(chooseObject(p,state.habits),performance.now());refugeLine();
 if(state.care<3)meter('Momentos compartidos',state.care,3);
 if((state.waitLessons||0)>0)add('small','Señal «espera» · '+(state.waitLessons>=2?'aprendida':'en práctica'));
 if(state.care>=3)primary(state.form?'Volver a la ficha':'Entrar en mi primer duelo',()=>advance(state.form?4:2))
}
let invitation=null,affectionUntil=0;
function offerObject(id){
 if(state.stage!==1||!state.personality||!furniture[id])return;
 const now=performance.now();
 if(invitation&&now-invitation.time<1000)return;
 invitation={id,time:now};
 const profile=state.personality,interest=id===profile.favorite||id===visit?.id||Math.random()<(profile.boldness+1)/7;
 if(!interest){msg=state.name+' levanta la mirada y sigue con lo que estaba haciendo.';tone(300);$('status').textContent=msg;return}
 // An invitation can redirect a visit, but does not award another lesson immediately.
 const taught=Boolean(visit?.taught&&visit?.id===id);
 newVisit(id,now);visit.taught=taught;msg=state.name+' ha visto tu gesto y se acerca.';tone(510);render()
}
cv.addEventListener('pointerup',event=>{
 if(chase||stream||state.hatch||state.stage!==1)return;const box=cv.getBoundingClientRect(),x=(event.clientX-box.left)*360/box.width,y=(event.clientY-box.top)*270/box.height;
 let nearest=null,d=30;for(const [id,p] of Object.entries(furniture)){let n=Math.hypot(x-p.x,y-p.y+7);if(n<d){nearest=id;d=n}}
 if(Math.hypot(x-walker.x,y-walker.y+32)<26){
  affectionUntil=performance.now()+1600;tone(700);
  const day=new Date().toLocaleDateString('sv-SE');
  if(state.greeted!==day){state.greeted=day;state.heartDays=(state.heartDays||0)+1;addMemory('Respondió a tu caricia en el refugio.');save()}
  $('status').textContent=state.name+' se apoya en tu mano.';return
 }
 if(nearest)offerObject(nearest)
});
