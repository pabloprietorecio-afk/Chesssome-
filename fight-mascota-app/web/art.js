const cv=document.querySelector('#world'),ctx=cv.getContext('2d'),bg=document.createElement('canvas');bg.width=360;bg.height=270;let g=bg.getContext('2d');
function rect(c,x,y,w,h){g.fillStyle=c;g.fillRect(x|0,y|0,w,h)}
function poly(c,points){g.fillStyle=c;g.beginPath();points.forEach(([x,y],i)=>i?g.lineTo(x,y):g.moveTo(x,y));g.closePath();g.fill()}
function oval(c,x,y,rx,ry){for(let i=-ry;i<=ry;i++){let w=Math.round(rx*Math.sqrt(1-i*i/(ry*ry)));rect(c,x-w,y+i,w*2+1,1)}}
let rng=91;function rnd(){rng=(Math.imul(rng,1664525)+1013904223)>>>0;return rng/4294967296}
function scene(){let grad=g.createLinearGradient(0,0,0,210);grad.addColorStop(0,'#1c294b');grad.addColorStop(.68,'#837aa2');grad.addColorStop(1,'#e1ac99');g.fillStyle=grad;g.fillRect(0,0,360,270);for(let i=0;i<96;i++)rect(i%5?'#b9b8cb':'#fff0c9',rnd()*360,rnd()*115,1+i%2,1);oval('#e7c7ac',266,55,22,22);oval('#f9dabb',263,52,16,16);for(let j=0;j<3;j++){let pts=[[0,215]];for(let x=-8;x<377;x+=8)pts.push([x,109+j*22+Math.sin(x*.044+j)*15+Math.cos(x*.087)*6+rnd()*7]);pts.push([376,215]);poly(['#57537c','#444a70','#31445e'][j],pts)}rect('#648297',0,166,360,35);for(let i=0;i<100;i++)rect('#94a5ab',rnd()*360,168+rnd()*28,3+rnd()*14,1);
function pine(x,y,h,c){rect(c,x-1,y-h,3,h);for(let j=0;j<4;j++){let t=y-h+h*j*.18,w=h*(.12+j*.027);poly(c,[[x,t],[x+w,t+h*.45],[x-w,t+h*.45]])}}
for(let i=0;i<73;i++)pine(rnd()*360,165+rnd()*6,9+rnd()*21,'#304655');for(let side of [0,1])for(let i=0;i<16;i++){let d=rnd()*58;pine(side?360-d:d,192+d*.14,35+(55-d)*1.6+rnd()*20,i%2?'#203f49':'#1c3545')}
poly('#1e3e47',[[0,190],[50,176],[120,192],[200,187],[272,176],[360,182],[360,270],[0,270]]);oval('#375e5a',184,203,138,20);oval('#578573',183,199,125,16);oval('#668d74',183,196,105,10);for(let i=0;i<340;i++){let x=rnd()*360,y=190+rnd()*80;rect(y<215?'#73977b':'#365955',x,y,1+rnd()*3,1)}for(let i=0;i<28;i++){let x=rnd()*360,y=214+rnd()*55;rect('#466c62',x,y,1,5);rect(i%2?'#dfb488':'#bc98bc',x-1,y,3,2)}for(let x of [37,311,322]){let y=207+(x%7),h=x%2?14:22;poly('#6a99b6',[[x,y],[x-5,y-h+5],[x-1,y-h-3],[x+5,y-7]]);poly('#a6d9d4',[[x,y-2],[x-1,y-h-3],[x+5,y-7]])}}
scene();g=ctx;
function tint(c,n){return '#'+[1,3,5].map(i=>Math.max(0,Math.min(255,parseInt(c.slice(i,i+2),16)+n)).toString(16).padStart(2,'0')).join('')}
function creature(p,x,y,scale,t,flip=false,form=''){let c=p.color,d=tint(c,-51),l=tint(c,36),ink='#242c41',cream='#ffdfb4',a=palette[p.element];g.save();g.translate(x|0,y|0);g.scale(flip?-scale:scale,scale);oval('#39594f',0,0,20,3);g.translate(0,Math.round(Math.sin(t*2)*1.2));let ear=(pts)=>poly(ink,pts),body=(x,y,w,h)=>{oval(ink,x,y,w+1,h+1);oval(c,x,y,w,h)};let v=p.seed%3;
if(form==='Centella'||p.wings||p.type==='Dragón'){ear([[-7,-15],[-29,-34],[-28,-16],[-36,-19],[-26,-7],[-12,-5]]);poly(a,[[-10,-16],[-27,-30],[-24,-14],[-30,-16],[-24,-10]])}
if(p.type==='Zorro'||p.type==='Dragón'||p.fluffy){let dy=Math.round(Math.sin(t*3)*2);g.save();g.translate(0,dy);ear([[-6,-4],[-20,-1],[-29,-8],[-34,-22],[-24,-19],[-20,-22],[-16,-12],[-5,-12]]);poly(d,[[-7,-5],[-19,-3],[-27,-9],[-31,-19],[-23,-16],[-20,-19],[-17,-10]]);poly(cream,[[-31,-19],[-24,-16],[-20,-19],[-19,-13],[-24,-11],[-28,-13]]);g.restore()}
body(-2,-12,14,12);oval(cream,3,-11,8,8);for(let xx of [-10,7]){oval(ink,xx,-2,6,3);oval(d,xx,-3,5,2)}
let tall=p.type==='Conejo'?16:0;if(['Zorro','Conejo','Búho'].includes(p.type)){for(let xx of [-10,9]){ear([[xx-6,-30],[xx-5,-44-tall-v],[xx+4,-38-tall],[xx+7,-29]]);poly(c,[[xx-4,-30],[xx-3,-41-tall-v],[xx+3,-36-tall],[xx+5,-30]]);poly('#cb92a8',[[xx-1,-31],[xx-2,-38-tall],[xx+3,-32]])}}else if(p.type==='Oso'){body(-12,-34,6,6);body(12,-34,6,6)}else if(p.type==='Ajolote'){for(let dir of [-1,1])for(let k=0;k<3;k++)poly(a,[[dir*10,-27],[dir*(23+k%2*4),-41+k*7],[dir*19,-28+k*4],[dir*11,-22]])}
body(1,-25,16+v,13);oval(l,0,-31,10,5);oval(cream,4,-21,10,5);if(p.horns||p.type==='Dragón'||form==='Bastión'){for(let xx of [-10,9])poly(cream,[[xx-3,-35],[xx,-45],[xx+4,-36]])}
for(let xx of [-6,9]){rect(ink,xx,-28,4,Math.sin(t*.95)>.992?1:6);if(Math.sin(t*.95)<.992)rect('#fff',xx,-28,2,2)}rect('#ce9396',-12,-21,4,2);rect(ink,2,-22,3,2);if(p.type==='Búho')poly('#ffc765',[[0,-23],[5,-23],[3,-19]]);for(let j=0;j<2+v;j++)rect(a,-8+j*4,-34+(j%2),2,3);if(form){poly(a,[[-16,-16],[-8,-18],[1,-14],[12,-17],[9,-11],[1,-8],[-8,-12],[-15,-8]]);for(let i=0;i<4;i++){let yy=-29+Math.sin(t+i)*11;rect('#ffe1a0',Math.cos(t+i*1.6)*26,yy,2,2)}}g.restore()}
function paint(ms){
 const t=ms/1000,ratio=Math.min(2,window.devicePixelRatio||1);
 const height=state.stage===2?310:270;
 if(cv.width!==Math.round(360*ratio)||cv.height!==Math.round(height*ratio)){cv.width=Math.round(360*ratio);cv.height=Math.round(height*ratio)}
 ctx.setTransform(ratio,0,0,ratio,0,0);ctx.drawImage(valley.complete&&valley.naturalWidth?valley:bg,0,0,360,height);
 if(state.hatch)birthFrame(ms);
 else if(chase)chaseFrame(ms);
 else if(stream)streamFrame(ms);
 else if(state.stage===2)arenaScene(ms);
 else if(state.stage===1)refugeFrame(ms,activePet());
 else playerArt(activePet(),186,217,state.stage===0?2.45:2.2,t,false,previewForm||state.form);
 for(let i=0;i<10;i++){ctx.globalAlpha=.5+.3*Math.sin(t+i);rect('#f3d9a1',(i*41+t*(2+i%3))%360,134+Math.sin(t*.7+i)*16+i*7,1,1)}ctx.globalAlpha=1;
 requestAnimationFrame(paint)
}
