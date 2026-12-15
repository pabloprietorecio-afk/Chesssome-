// Nearest-centroid text classifier. Each prototype is fitted on short Spanish examples.
const families={
 Zorro:'zorro zorra zorrito vulpino lobo lobito perro canino cachorro gato felino lince pantera leon tigre orejas puntiagudas cola peluda mapache huron',
 Dragón:'dragon dragoncito dinosaurio reptil lagarto serpiente escamas alado cocodrilo salamandra wyvern triceratops tiranosaurio',
 Búho:'buho lechuza ave aguila pajarito pajaro plumas alas pico volador cuervo fenix halcon pollito',
 Conejo:'conejo conejito liebre orejas largas saltarin chinchilla raton ardilla hamster',
 Ajolote:'ajolote axolote pez rana anfibio triton acuatico aletas branquias tiburon ballena medusa pulpo',
 Oso:'oso osito panda koala tejón robusto redondo peluche perezoso'
};
const elements={Tormenta:'tormenta trueno rayo relampago electrico chispa nube electricidad centella',Brasa:'fuego lava volcan llama ceniza ardiente magma brasas solar',Marea:'agua mar ola hielo nieve rio burbuja oceano glaciar escarcha',Bosque:'bosque hoja hojas flor planta musgo raiz hierba tierra naturaleza',Astral:'luna estrella sombra noche cristal galaxia cosmico espacio astral luz'};
const colors={rojo:'#ef655d',rosa:'#f099c1',azul:'#72bced',verde:'#80d9a1',morado:'#b59af0',violeta:'#af8afa',negro:'#75829e',blanco:'#dfe6dc',naranja:'#eea15f',amarillo:'#f1cf68',turquesa:'#69d8cd',dorado:'#efbd5d'};
const palette={Tormenta:'#c0a3ed',Brasa:'#ef955b',Marea:'#77d5eb',Bosque:'#8bd89a',Astral:'#ac93e5'};
function norm(s){return s.toLowerCase().normalize('NFD').replace(/[\u0300-\u036f]/g,'').replace(/[^a-z0-9 ]/g,' ')}
function features(word){let f=new Set(['='+word]);word='^'+word+'$';for(let i=0;i<word.length-2;i++)f.add(word.slice(i,i+3));return f}
function train(data){return Object.entries(data).map(([name,s])=>[name,norm(s).split(/\s+/).map(features)])}
const models=[train(families),train(elements)];
function predict(model,words,fallback){let best=.19,out=fallback;for(const [name,examples] of model){let total=0;for(const w of words){let peak=0;for(const e of examples){let hit=0;for(const k of w)if(e.has(k))hit+=k.startsWith('=')?3:1;peak=Math.max(peak,hit/Math.sqrt(w.size*e.size))}if(peak>.25)total+=peak*peak}if(total>best){best=total;out=name}}return out}
function design(prompt,v=0){let s=norm(prompt),words=s.split(/\s+/).filter(w=>w.length>2&&!['con','una','que','sus','del','las','los','muy','como','para','color'].includes(w)).map(features),seed=Array.from(s).reduce((a,c)=>(Math.imul(a,31)+c.charCodeAt(0))>>>0,71);let type=predict(models[0],words,Object.keys(families)[seed%6]),element=predict(models[1],words,Object.keys(elements)[seed%5]);let hue=Object.keys(colors).find(k=>s.split(' ').some(w=>w===k||w===k.replace(/o$/,'a')));return {type,element,color:colors[hue]||palette[element],seed:(seed+v*173)>>>0,v,horns:/cuerno|asta/.test(s),wings:/alas|alad/.test(s),fluffy:/nube|pelud|esponj/.test(s)}}
