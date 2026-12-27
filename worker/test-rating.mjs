import { test } from "node:test";
import assert from "node:assert/strict";
import { DatabaseSync } from "node:sqlite";
import { poolFor, pairedRatings, verifiedResult, OnlineRatings, ratingRoute } from "./src/rating.js";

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
  assert.equal(a.before,1500);assert.equal(b.before,1500);
  assert.ok(a.after<1500 && b.after>1500);
  assert.equal(rating.row("a","general").n,1);
  assert.equal(rating.row("b","general").n,1);
  assert.deepEqual(rating.settle("g1",r,doc,"a"),a);
  assert.equal(rating.profile("a","general").top.length,0);
  assert.equal(rating.profile("a","bullet").r,1500);
  for(let i=2;i<=10;i++) rating.settle("g"+i,r,doc,"a");
  assert.equal(rating.profile("b","general").rank,1);
  assert.equal(rating.profile("a","general").rank,2);
  assert.equal(rating.profile("b","general").history.length,10);
  assert.equal(rating.profile("b","general").top[0].name,"Rival");
  assert.equal(rating.profile("b","general").provisional,false);
  assert.equal(rating.profile("b","blitz").n,0);
  const blitz=game("5+0"); rating.settle("blitz",verifiedResult(blitz),blitz,"b");
  assert.equal(rating.profile("b","blitz").n,1);
  assert.equal(rating.profile("b","general").n,10);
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
