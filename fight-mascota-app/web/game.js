const $=id=>document.getElementById(id),panel=$('controls'),key='fight-mascota-v1',initial=()=>({stage:0,prompt:'Un zorro de tormenta con una cola de nube',name:'',pet:null,v:0,care:0,speed:0,guard:0,form:'',duels:0});
let state=initial();try{let s=JSON.parse(localStorage.getItem(key));if(s&&Number.isInteger(s.stage)&&s.stage>=0&&s.stage<=4&&typeof s.prompt==='string'&&(s.stage===0||s.pet?.color))state=s}catch{}
let battle=null,previewForm='',anim='',animEnd=0,msg='',turnTimer=null,turnToken=0,selected=false,resetting=false;
const foe=design('Dragón de lava con cuernos'),forms={Centella:'Tu golpe fuerte añade una descarga.',Bastión:'Al protegerse, devuelve parte del golpe.',Espejismo:'Al atacar, una copia añade un segundo impacto.'};
function activePet(){return state.pet||{type:'Tu criatura',element:'Por descubrir'}}
function save(){try{localStorage.setItem(key,JSON.stringify(state))}catch{msg='El navegador permite jugar durante esta sesión, pero el guardado está desactivado.'}}
function button(text,fn,cls=''){let b=document.createElement('button');b.textContent=text;b.className=cls;b.onclick=fn;return b}
function add(tag,text,cls=''){let el=document.createElement(tag);el.className=cls;el.textContent=text;panel.append(el);return el}
function primary(text,fn){panel.append(button(text,fn,'primary'))}
function row(){return add('div','','row')}
function advance(n){visit=null;state.stage=n;msg='';save();render()}
function input(tag,label,value,max){let l=add('label',label),el=document.createElement(tag);el.id=tag+'-campo';l.htmlFor=el.id;el.maxLength=max;el.value=value;panel.append(el);return el}
function meter(label,val,max){add('div',label+' · '+val+'/'+max,'progress');let line=add('div','','bar'),i=document.createElement('i');i.style.width=100*val/max+'%';line.append(i)}
function render(){document.body.classList.toggle("in-arena",state.stage===2);panel.replaceChildren();pad.hidden=true;let p=activePet();$('land').textContent=state.stage===2?'Claro de los duelos':'Valle Celeste';$('zone').textContent=state.stage===2?'ARENA':'REFUGIO';$('species').textContent=(state.form||previewForm||'Cría')+' · '+p.element;$('petname').textContent=state.name||p.type;$('hud').textContent=battle?'RONDA '+battle.round+'/6':'';document.querySelector('nav').replaceChildren(...['Diseño','Crianza','Duelo','Evolución'].map((n,i)=>{let e=document.createElement('span');e.textContent=n;e.className=i===Math.min(3,state.stage)?'current':i<state.stage?'past':'';return e}));$('status').textContent=msg;
if(busy){add('h1',state.stage===0?'Creando tu cría':'Creando la evolución');add('p','Puedes mantener esta pantalla abierta mientras llega el retrato.');return}
if(chase){chasePanel();return}
if(stream){streamPanel();return}
if(state.hatch){birthPanel();return}
if(state.stage===0){
 add('h1','Imagina tu mascota');add('p','¿Cómo se reconocería entre mil? Describe su silueta, sus colores y algún detalle único.');
 let idea=input('textarea','¿Cómo es tu criatura?',state.prompt,1200);idea.oninput=()=>{state.prompt=idea.value;save()};
 let name=input('input','Nombre de tu mascota',state.name,22);name.placeholder='Por ejemplo, Nimbo';name.oninput=()=>{state.name=name.value;$('petname').textContent=state.name||'Tu criatura';save()};
 primary('Dar vida a mi idea',()=>paintPet());panel.append(button('Jugar con Luma',adoptLuma,'secondary'));settingsPanel()
}
if(state.stage===1){refugePanel();if(!state.painted)panel.append(button('Reilustrar mi criatura',()=>paintPet('',true),'secondary'));if(state.duels)challengePanel();memoryPanel();settingsPanel()}
if(state.stage===2)arenaPanel();
if(state.stage===3){
 add('h1','Tu primera evolución');add('p','Elige una habilidad y compara la nueva silueta con tu recuerdo de la cría.');
 let paths=state.speed>=state.guard?['Centella','Espejismo']:['Bastión','Espejismo'];
 for(let f of paths){let b=button(f,()=>{previewForm=f;if(state.baby===starter){state.drafts={...state.drafts,[f]:({Centella:'luma-joven.webp',Bastión:'luma-bastion.webp',Espejismo:'luma-espejismo.webp'})[f]};save()}msg='';render()},'choice '+(previewForm===f?'sel':''));let detail=document.createElement('small');detail.textContent=forms[f];b.append(detail);panel.append(b)}
 if(previewForm && state.drafts?.[previewForm]){
 comparison(previewForm);primary('Aceptar evolución '+previewForm,()=>{state.evolved=state.drafts[previewForm];state.form=previewForm;state.drafts={};previewForm='';addMemory('Evolucionó a '+state.form+'.');tone(750);advance(4)})
 }else if(previewForm){aiNotice(true);primary('Generar evolución '+previewForm,()=>paintPet(previewForm))}
}
if(state.stage===4){identityPanel();add('h1',state.name+' · '+state.form);if(state.seals>=3)add('strong','✦ Guardián del Valle · Tres sellos');add('p','Forma joven · '+state.form+'. '+forms[state.form]);if(state.baby&&state.evolved)comparison(state.form);if(!state.painted)panel.append(button('Reilustrar mi criatura',()=>paintPet('',true),'secondary'));challengePanel();memoryPanel();settingsPanel();panel.append(button('Visitar el refugio',()=>advance(1)));primary((state.seals||0)>=3?'Volver a la cumbre':'Continuar la senda · '+((state.seals||0)+1)+'/3',()=>advance(2));panel.append(button(resetting?'Confirmar nueva crianza':'Criar otra mascota',()=>{if(!resetting){resetting=true;msg='Crear otra mascota sustituirá la partida guardada.';render();return}state=initial();resetting=false;advance(0)},'secondary'));if(resetting)panel.append(button('Conservar mi mascota',()=>{resetting=false;msg='';render()}))}}
render();requestAnimationFrame(paint);
