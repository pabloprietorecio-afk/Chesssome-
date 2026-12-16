let stream=null;
const streamSignals=['Guiar','Saltar','Cubrir'];
function enterStream(){
 stream={caught:0,misses:0,start:performance.now(),message:'Guía a tu mascota cuando el farol llegue al círculo.'};msg='';render()
}
function streamX(ms){
 const seconds=Math.max(0,ms-stream.start)/1000;
 return 28+304*((seconds/(4.8-.13*(state.personality?.boldness||0)))%1)
}
function guideLantern(action){
 if(!stream||stream.caught===3)return;
 const x=streamX(performance.now());
 if(action!==stream.caught||Math.abs(x-193)>41){
  stream.misses++;stream.message=action!==stream.caught?'Mira el obstáculo y cambia de señal.':'Espera a que el farol entre en el círculo dorado.';tone(230)
 }else{
  stream.caught++;tone(520+stream.caught*110);stream.start=performance.now();
  stream.message=['','Hay un tronco. Salta al paso del segundo farol.','Empieza a llover. Cubre el último farol al llegar.','Has mantenido encendidos los tres faroles.'][stream.caught];
  if(stream.caught===3){if(!state.streamGuard)addMemory('Aprendió a proteger la luz en el arroyo.');state.streamGuard=true;state.streamBest=Math.min(state.streamBest??Infinity,stream.misses);save()}
 }
 render()
}
function streamPanel(){
 $('land').textContent='Arroyo de los farolillos';$('zone').textContent='ENTRENAMIENTO';$('hud').textContent=stream.caught+' / 3';$('species').textContent='Guía del arroyo';
 add('h1',stream.caught===3?'Luz a salvo':'Sigue la corriente');add('p',stream.message);
 if(stream.caught===3){add('strong','Técnica aprendida · Custodia del farol');add('p','Tu contraataque al defender devuelve un punto de daño adicional. Mejor marca: '+state.streamBest+' fallos.');primary('Volver al refugio',()=>{stream=null;advance(1)});return}
 const bar=add('div','','river-track');bar.setAttribute('aria-label','Posición del farol');bar.innerHTML='<i></i><b>✧</b>';
 const actions=row();streamSignals.forEach((s,i)=>actions.append(button(s,()=>guideLantern(i),'move')));
 panel.append(button('Salir del arroyo',()=>{stream=null;advance(1)},'secondary'))
}
function streamFrame(ms){
 const x=streamX(ms),n=stream.caught,water=g.createLinearGradient(0,166,0,239);water.addColorStop(0,'#426f76');water.addColorStop(1,'#18394b');
 g.save();g.fillStyle=water;g.fillRect(0,169,360,61);
 for(let i=0;i<28;i++){const xx=(ms*.018+i*57)%380-20,yy=175+(i*19)%49;g.fillStyle=i%2?'#689b9b':'#426575';g.fillRect(xx,yy,7+i%9,1)}
 g.strokeStyle='#ffdb90';g.lineWidth=2;g.beginPath();g.ellipse(193,196,40,12,0,0,Math.PI*2);g.stroke();
 if(n===1){g.fillStyle='#77553e';g.fillRect(162,185,57,9);g.fillStyle='#b59564';g.fillRect(162,186,55,2)}
 const jump=n===2?Math.max(0,1-(ms-stream.start)/850):0;
 sprite(currentSprite(),148,185-Math.sin(jump*Math.PI)*29,62,ms/1000);
 if(n<3){const yy=189+Math.sin(ms*.006)*2;const halo=g.createRadialGradient(x,yy,1,x,yy,24);halo.addColorStop(0,'#ffdea4');halo.addColorStop(1,'rgba(255,209,111,0)');g.fillStyle=halo;g.fillRect(x-25,yy-25,50,50);g.fillStyle='#e69360';g.fillRect(x-7,yy-12,14,15);g.fillStyle='#ffedb2';g.fillRect(x-3,yy-11,6,13);g.fillStyle='#644a43';g.fillRect(x-9,yy-14,18,3);g.fillRect(x-9,yy+3,18,3)}
 if(n===2){g.strokeStyle='rgba(183,225,249,.56)';g.beginPath();for(let i=0;i<32;i++){const yy=(ms*.16+i*19)%215,xx=(i*59-yy*.24+360)%360;g.moveTo(xx,yy);g.lineTo(xx-3,yy+8)}g.stroke()}
 g.restore();const dot=document.querySelector('.river-track b');if(dot)dot.style.left=(x/360*100)+'%'
}
