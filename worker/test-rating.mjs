import { test } from "node:test";
import assert from "node:assert/strict";
import { DatabaseSync } from "node:sqlite";
import { poolFor, pairedRatings, verifiedResult, OnlineRatings, ratingRoute, lichessSeedRatings } from "./src/rating.js";

const start=1_000_000;
const game=(rhythm="10+5",moves=["f2f3","e7e5","g2g4","d8h4"])=>({
  ratedHost:true,ratedGuest:true,creador:"a",rival:"b",unidoEn:start,listo:start,ritmo:rhythm,
  jugadas:moves,pulsos:moves.map((_,i)=>start+(i+1)*1000),perfiles:{a:{nombre:"Pablo"},b:{nombre:"Rival"}}
});
test("three independent pools, exact thresholds and War Chess excluded",()=>{
  for (const [rhythm,pool] of [["1+0","bullet"],["2+1","bullet"],["3+0","blitz"],["5+3","blitz"],["7+1","blitz"],["8+0","general"],["10+5","general"],["30+0","general"],["0+0","general"],["w5+3",null],["0+1",null]]) assert.equal(poolFor(rhythm),pool,rhythm);
});
test("Glicko-2 simultaneous updates from the same before-state",()=>{
  const initial={r:1500,rd:350,vol:.06,n:0};
  const [a,b]=pairedRatings(initial,initial,1);
  assert.ok(a.r>1500 && b.r<1500);
  assert.ok(Math.abs(a.r+b.r-3000)<1e-8);
  assert.equal(a.n,1);
  assert.ok(a.rd<350 && b.rd<350);
  const tie=pairedRatings(initial,initial,.5);
  assert.equal(tie[0].r,1500); assert.equal(tie[1].r,1500);
});
test("large rating gaps reward upsets, not predictable wins",()=>{
  const high={r:2000,rd:60,vol:.06,n:100}, low={...high,r:1000};
  const normal=pairedRatings(high,low,1);
  assert.equal(Math.round(normal[0].r),2000);
  assert.equal(Math.round(normal[1].r),1000);
  const upset=pairedRatings(high,low,0);
  assert.ok(upset[0].r<1980 && upset[1].r>1020);
});
test("verified checkmate, both colors, illegal moves, missing pulses and legacy",()=>{
  assert.equal(verifiedResult(game()).score,0);
  const swapped=game(); swapped.unidoEn--; assert.deepEqual(verifiedResult(swapped).uids,["b","a"]);
  assert.equal(verifiedResult(game("10+5",["e2e5"])).state,"invalid");
  const gap=game(); gap.jugadas={0:"e2e4",2:"g1f3"}; assert.equal(verifiedResult(gap).state,"invalid");
  const missing=game(); missing.pulsos=[]; assert.equal(verifiedResult(missing).state,"pending");
  const legacy=game(); delete legacy.ratedGuest; assert.equal(verifiedResult(legacy).state,"unrated");
  assert.equal(verifiedResult(game("w10+5")).state,"unrated");
});
test("resignation, no moves, fake result, earlier time claims and verified timeout",()=>{
  const g=game("1+0",["e2e4"]); g.fin={tipo:"rendicion",pierde:1,de:"b",t:start+2000};
  assert.equal(verifiedResult(g).score,1);
  g.fin.de="a"; assert.equal(verifiedResult(g).state,"invalid");
  delete g.fin; g.claims={a:{tipo:"tiempo",pierde:1,de:"a",t:start+2000}}; assert.equal(verifiedResult(g).state,"pending");
  g.claims.a.t=start+61001; assert.equal(verifiedResult(g).score,1);
  const empty=game("1+0",[]); empty.fin={tipo:"rendicion",pierde:1,de:"b",t:start+1};
  assert.equal(verifiedResult(empty).state,"unrated");
});
test("abandonment is scored only after verified on-turn inactivity",()=>{
  const g=game("0+0",["e2e4"]); g.claims={a:{tipo:"abandono",pierde:1,de:"a",t:start+240999}}; assert.equal(verifiedResult(g).state,"pending");
  g.claims.a.t=start+241000; assert.equal(verifiedResult(g).score,1);
  g.claims.a.pierde=0;g.claims.a.de="b"; assert.equal(verifiedResult(g).state,"pending");
});
test("early abandonment requires unanswered server-stamped probe and current opponent turn",()=>{
  for(const rhythm of ["0+0","5+3","1+0"]) {
    const g=game(rhythm,["e2e4"]);
    const probe=start+12000;
    g.gestos={p:{de:"a",g:"pregunta",t:probe}};
    g.claims={a:{tipo:"abandono",pierde:1,de:"a",t:probe+19999}};
    assert.equal(verifiedResult(g).state,"pending");
    g.claims.a.t=probe+20000;
    assert.equal(verifiedResult(g).score,1);
    g.sigo={b:probe+1000};
    assert.equal(verifiedResult(g).state,"pending");
    delete g.sigo;
    g.gestos.reply={de:"b",g:"saludo",t:probe+1000};
    assert.equal(verifiedResult(g).state,"pending");
    delete g.gestos.reply;
    g.gestos.p.de="b";
    assert.equal(verifiedResult(g).state,"pending");
    g.gestos.p.de="a";
    g.jugadas.push("e7e5");
    assert.equal(verifiedResult(g).state,"pending");
    g.pulsos.push(probe+1000);
    assert.equal(verifiedResult(g).state,"pending");
  }
});
function store() {
  const db=new DatabaseSync(":memory:");
  return new OnlineRatings({storage:{
    sql:{exec:(q,...v)=>{const s=db.prepare(q);return /^SELECT/i.test(q)?s.all(...v):(s.run(...v),[]);}},
    transactionSync:fn=>{db.exec("BEGIN");try {const r=fn(); db.exec("COMMIT"); return r;} catch(e){db.exec("ROLLBACK");throw e;}}
  }});
}
test("one receipt, both players, retries/concurrent requests, isolated pools and real ranking",async()=>{
  const rating=store();
  const doc=game();
  const r=verifiedResult(doc);
  const [a,b]=await Promise.all([Promise.resolve().then(()=>rating.settle("g1",r,doc,"a")),Promise.resolve().then(()=>rating.settle("g1",r,doc,"b"))]);
  assert.equal(a.before,800);assert.equal(b.before,800);
  assert.ok(a.after<800 && b.after>800);
  assert.equal(rating.row("a","general").n,1);
  assert.equal(rating.row("b","general").n,1);
  assert.deepEqual(rating.settle("g1",r,doc,"a"),a);
  assert.equal(rating.profile("a","general").top.length,0);
  assert.equal(rating.profile("a","bullet").r,800);
  for(let i=2;i<=15;i++) rating.settle("g"+i,r,doc,"a");
  assert.equal(rating.profile("b","general").rank,1);
  assert.equal(rating.profile("a","general").rank,2);
  assert.equal(rating.profile("b","general").history.length,15);
  assert.equal(rating.profile("b","general").top[0].name,"Rival");
  assert.equal(rating.profile("b","general").provisional,false);
  assert.equal(rating.profile("b","blitz").n,0);
  const blitz=game("5+0"); rating.settle("blitz",verifiedResult(blitz),blitz,"b");
  assert.equal(rating.profile("b","blitz").n,1);
  assert.equal(rating.profile("b","general").n,15);
  assert.equal(rating.receipt("g1","outsider"),null);
});
test("route does not accept unauthenticated or fabricated game data",async()=>{
  const old=globalThis.fetch;
  try {
    globalThis.fetch=async()=>Response.json({}, {status:401});
    await assert.rejects(ratingRoute({op:"settle",token:"forged",id:"20261227-211000-abc123",score:1,uid:"a"},{}),/sesión no válida/);
    await assert.rejects(ratingRoute({op:"profile",token:"x",pool:"war"},{}),/rating no válido/);
  } finally { globalThis.fetch=old; }
});

test("official Lichess ratings map per pool, never average or substitute other categories",()=>{
  assert.deepEqual(lichessSeedRatings({perfs:{bullet:{rating:1250},blitz:{rating:1502},rapid:{rating:1358},classical:{rating:2500},puzzle:{rating:2700}}}),{bullet:1250,blitz:1502,general:1358});
  assert.deepEqual(lichessSeedRatings({perfs:{bullet:{rating:"1500"},blitz:{rating:1600.5},rapid:{rating:3501},classical:{rating:1500}}}),{});
  assert.deepEqual(lichessSeedRatings(null),{});
});
test("seed provisional only once per pool; ratings and confirmed history never overwritten",()=>{
  const rating=store();
  const g=game("5+3"); rating.settle("old",verifiedResult(g),g,"a");
  const old=rating.row("a","blitz");
  const a=rating.seed("a","lichess-a",{bullet:1710,blitz:2400,general:1358});
  assert.equal(a.state,"seeded");
  assert.equal(a.profiles.bullet.r,1710);
  assert.equal(a.profiles.general.r,1358);
  assert.equal(a.profiles.general.n,0);
  assert.equal(a.profiles.general.rd,350);
  assert.equal(a.profiles.general.rank,null);
  assert.equal(a.profiles.general.initialSource,"lichess");
  assert.equal(a.profiles.general.initialRating,1358);
  assert.equal(a.profiles.general.provisional,true);
  assert.equal(a.profiles.general.history.length,0);
  assert.equal(a.profiles.general.top.length,0);
  assert.deepEqual(rating.row("a","blitz"),old);
  assert.equal(rating.seed("a","lichess-a",{bullet:2800,general:2900}).state,"unchanged");
  assert.equal(rating.seed("a","other",{bullet:2800,general:2900}).state,"conflict");
  assert.equal(rating.seed("c","lichess-a",{bullet:2800,general:2900}).state,"conflict");
  assert.equal(rating.row("c","bullet").r,800);
  const match=game();
  const rec=rating.settle("new",verifiedResult(match),match,"a");
  assert.equal(rec.before,1358);
  assert.equal(rating.profile("a","general").n,1);
  assert.equal(rating.profile("a","general").initialRating,1358);
  assert.equal(rating.seed("a","lichess-a",{general:2500}).state,"unchanged");
  assert.equal(rating.profile("a","general").r,rec.after);
});
test("missing category can be seeded later by the same linked account if not already started",()=>{
  const rating=store();
  assert.equal(rating.seed("a","lichess-a",{bullet:1660}).state,"seeded");
  assert.equal(rating.profile("a","general").seedable,true);
  assert.equal(rating.profile("a","general").r,800);
  assert.equal(rating.seed("a","lichess-b",{general:3000}).state,"conflict");
  assert.equal(rating.seed("a","lichess-a",{general:1338}).profiles.general.r,1338);
  const g=game("5+3");
  const started=rating.matchRatings(g,"a",["a","b"]);
  assert.equal(started.mine.r,800);
  assert.equal(rating.profile("a","blitz").seedable,false);
  assert.equal(rating.seed("a","lichess-a",{blitz:1900}).state,"unchanged");
  assert.equal(rating.row("a","blitz").r,800);
});
test("seed route authenticates Firebase and Lichess; never trusts client ratings or forwards bearer to storage",async()=>{
  const rating=store(), old=globalThis.fetch;
  const requests=[], storageCalls=[];
  const env={ONLINE_RATINGS:{idFromName:()=>1,get:()=>({fetch:async(url,options)=>{
    storageCalls.push(JSON.parse(options.body));
    return rating.fetch(new Request(url,options));
  }})}};
  const linked={id:"Pablo",username:"Pablo",perfs:{bullet:{rating:1200},blitz:{rating:1300},rapid:{rating:1358}}};
  try {
    globalThis.fetch=async (url,options)=>{
      requests.push({url,options});
      if (url.startsWith("https://identitytoolkit")) return Response.json({users:[{localId:"firebase-a"}]});
      assert.equal(url,"https://lichess.org/api/account");
      assert.equal(options.headers.Authorization,"Bearer valid-token");
      assert.equal(options.redirect,"error");
      return Response.json(linked);
    };
    const x=await ratingRoute({op:"seed_lichess",token:"firebase-token",lichessToken:"valid-token",values:{general:3000},account:"victim",uid:"victim"},env);
    assert.equal(x.state,"seeded"); assert.equal(x.profiles.general.r,1358);
    assert.equal(x.profiles.blitz.r,1300); assert.equal(x.profiles.bullet.r,1200);
    assert.equal(rating.row("victim","general").r,800);
    assert.equal(storageCalls.some(c=>JSON.stringify(c).includes("valid-token")),false);
    assert.equal(storageCalls.at(-1).account,"pablo");
    const calls=requests.length;
    const retry=await ratingRoute({op:"seed_lichess",token:"firebase-token",lichessToken:"valid-token"},env);
    assert.equal(retry.state,"unchanged");
    assert.equal(retry.profiles.general.r,1358);
    assert.equal(requests.length,calls+1); // only Firebase auth, no second external request
    await assert.rejects(ratingRoute({op:"seed_verified",token:"x",account:"victim",values:{general:3400}},env),/rating no válido/);
    await assert.rejects(ratingRoute({op:"seed_lichess",token:"x",lichessToken:"x\r\n"},env),/rating no válido/);
  } finally {globalThis.fetch=old;}
});
test("unavailable Lichess, malformed profile or unauthenticated request does not alter rating",async()=>{
  const rating=store(), old=globalThis.fetch;
  const env={ONLINE_RATINGS:{idFromName:()=>1,get:()=>({fetch:(url,options)=>rating.fetch(new Request(url,options))})}};
  try {
    for (const external of [()=>Response.json({}, {status:401}),()=>Response.json({}, {status:429}),()=>Response.json({perfs:{rapid:{rating:3000}}}),()=>{throw new Error("offline")}]) {
      globalThis.fetch=async (url)=>url.startsWith("https://identitytoolkit")?Response.json({users:[{localId:"a"}]}):external();
      const p=await ratingRoute({op:"seed_lichess",token:"firebase-token",lichessToken:"token"},env);
      assert.equal(p.state,"unavailable");
      assert.equal(rating.profile("a","general").r,800);
      assert.equal(rating.profile("a","general").seedable,true);
    }
    globalThis.fetch=async()=>Response.json({}, {status:401});
    await assert.rejects(ratingRoute({op:"seed_lichess",token:"fake",lichessToken:"token"},env),/sesión no válida/);
  } finally {globalThis.fetch=old;}
});

test("new self-declared levels are fixed once, default 800, independent pools and Lichess precedence", async()=>{
  const rating=store();
  for (const [level,value] of [["never",400],["rules",800],["casual",1200],["regular",1600],[undefined,800]]) {
    const uid=level||"default";
    const p=await (await rating.fetch(new Request("https://rating/",{method:"POST",body:JSON.stringify({op:"profile",uid,pool:"general",experience:level})}))).json();
    assert.equal(p.r,value);
    assert.equal(p.provisionalGames,15);
    assert.equal(rating.profile(uid,"blitz").r,value);
    rating.register(uid,"regular");
    assert.equal(rating.profile(uid,"bullet").r,value);
    assert.equal(rating.seed(uid,"lichess-"+uid,{bullet:1462}).profiles.bullet.r,1462);
    assert.equal(rating.profile(uid,"general").r,value);
  }
  assert.equal(rating.register("malformed","constructor").initial_r,800);
});
test("migration never changes stored old ratings, even zero-game rows, and legacy ranks stay confirmed",()=>{
  const r=store();
  r.sql.exec("INSERT INTO rating VALUES (?,?,?,?,?,?,?)","legacy","general","Veteran",1732.25,79,.07,12);
  r.sql.exec("INSERT INTO rating VALUES (?,?,?,?,?,?,?)","legacy","bullet","Veteran",1500,350,.06,0);
  const oldGeneral=r.row("legacy","general"),oldBullet=r.row("legacy","bullet");
  r.register("legacy","never");
  assert.deepEqual(r.row("legacy","general"),oldGeneral);
  assert.deepEqual(r.row("legacy","bullet"),oldBullet);
  assert.equal(r.profile("legacy","blitz").r,1500);
  assert.equal(r.profile("legacy","general").rank,1);
  assert.equal(r.profile("legacy","general").provisionalGames,10);
  assert.equal(r.profile("legacy","bullet").seedable,false);
  const profiles=r.seed("legacy","legacy-lichess",{general:2500,bullet:2300,blitz:1800}).profiles;
  assert.equal(profiles.general.r,1732);
  assert.equal(profiles.bullet.r,1500);
  assert.equal(profiles.blitz.r,1800);
  assert.deepEqual(r.row("legacy","general"),oldGeneral);
  assert.deepEqual(r.row("legacy","bullet"),oldBullet);
});
test("new users remain provisional after 14 ranked games; legacy rankings unaffected; higher calibration",()=>{
  const rating=store(),doc=game(),result=verifiedResult(doc);
  rating.register("a","rules"); rating.register("b","rules");
  for(let i=1;i<=14;i++) rating.settle("g"+i,result,doc,"a");
  assert.equal(rating.profile("a","general").n,14);
  assert.equal(rating.profile("a","general").rank,null);
  assert.equal(rating.profile("a","general").top.length,0);
  rating.settle("g15",result,doc,"a");
  assert.equal(rating.profile("a","general").provisional,false);
  assert.equal(rating.profile("b","general").rank,1);
  const stronger={r:800,rd:70,vol:.06,n:14};
  const normal=pairedRatings(stronger,stronger,1,[10,10]);
  const provisional=pairedRatings(stronger,stronger,1,[15,15]);
  assert.ok(provisional[0].r>normal[0].r);
  const settled={...stronger,n:15};
  assert.deepEqual(pairedRatings(settled,settled,1,[15,15]),pairedRatings(settled,settled,1,[10,10]));
});
