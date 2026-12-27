import { Chess } from "chess.js";
import { update } from "../../src/core/glicko2.ts";

const DB = "https://a-chess-way-default-rtdb.europe-west1.firebasedatabase.app";
const LOOKUP = "https://identitytoolkit.googleapis.com/v1/accounts:lookup?key=AIzaSyDCBUYJqrn1Q6AKB9rA5eSBzIUw3dpTWe4";
const ID = /^\d{8}-\d{6}-[a-z0-9]{6}$/;
const POOLS = ["bullet", "blitz", "general"];
const response = (data, status = 200) => Response.json(data, {status});
const fail = (status, msg) => Object.assign(new Error(msg), {status});
const initial = () => ({r:1500, rd:350, vol:.06, n:0});
const clamp = (v, min, max) => Math.max(min, Math.min(max,v));

export function poolFor(rhythm) {
  if (typeof rhythm !== "string" || !/^(0\+0|([1-9]|[1-9][0-9]|1[0-7][0-9]|180)\+([0-9]|[1-5][0-9]|60))$/.test(rhythm)) return null;
  const [m,s] = rhythm.split("+").map(Number);
  const duration = m*60 + s*40;
  return duration === 0 || duration >= 480 ? "general" : duration < 180 ? "bullet" : "blitz";
}

export function pairedRatings(white, black, score) {
  return [white,black].map((p,i) => {
    const next = update(p,[{opponent:i ? white : black, score:i ? 1-score : score}]);
    return {...next,r:clamp(next.r,100,3500),rd:clamp(next.rd,30,350),n:p.n+1};
  });
}
function players(doc) {
  if (doc?.ratedHost !== true || doc?.ratedGuest !== true || !Number.isSafeInteger(doc.listo)
      || !Number.isSafeInteger(doc.unidoEn) || doc.listo < doc.unidoEn
      || !doc.creador || !doc.rival || doc.creador === doc.rival || !poolFor(doc.ritmo)) return null;
  return doc.unidoEn % 2 === 0 ? [doc.creador,doc.rival] : [doc.rival,doc.creador];
}
function sequence(raw, max) {
  if (!raw) return [];
  const keys = Object.keys(raw).filter(k => raw[k] != null);
  if (keys.length > max || keys.some(k => !/^(0|[1-9][0-9]*)$/.test(k))) return null;
  const a = Array.from({length:keys.length},(_,i)=>raw[i]);
  return a.some(x=>x == null) ? null : a;
}
function hasMaterial(chess, side) {
  const pieces = chess.board().flat().filter(p=>p && p.color === side);
  // Same conservative flag rule as the app; do not award a win with just a king or one minor.
  return pieces.some(p=>"pqr".includes(p.type)) || pieces.filter(p=>"bn".includes(p.type)).length >= 2;
}
export function verifiedResult(doc) {
  const uids = players(doc);
  if (!uids) return {state:"unrated"};
  const moves = sequence(doc.jugadas, 1000);
  const pulses = sequence(doc.pulsos,1000);
  if (!moves || !pulses || pulses.length > moves.length) return {state:"invalid"};
  const chess = new Chess();
  const [m,s] = doc.ritmo.split("+").map(Number);
  const remaining = [m*60000,m*60000];
  let since = doc.listo, flag = -1;
  for (let i=0;i<moves.length;i++) {
    if (chess.isGameOver() || typeof moves[i]!=="string" || !/^[a-h][1-8][a-h][1-8][qrbn]?$/.test(moves[i])) return {state:"invalid"};
    try { chess.move({from:moves[i].slice(0,2),to:moves[i].slice(2,4),promotion:moves[i][4]}); } catch {return {state:"invalid"};}
    if (i < pulses.length) {
      const t=pulses[i];
      if (!Number.isSafeInteger(t) || t < since) return {state:"invalid"};
      if (m) {
        remaining[i%2] -= t-since;
        if (remaining[i%2] < 0 && flag < 0) flag=i%2;
        remaining[i%2] += s*1000;
      }
      since=t;
      if (flag >= 0 && i < moves.length-1) return {state:"invalid"};
    }
  }
  if (pulses.length < Math.max(0,moves.length-1) || (!m && pulses.length !== moves.length)) return {state:"pending"};
  const done = (score,reason) => moves.length ? {state:"rated",score,reason,pool:poolFor(doc.ritmo),uids} : {state:"unrated",reason,score};
  function timeResult(loser) {
    return done(hasMaterial(chess,loser===0?"b":"w") ? loser===0?0:1 : .5,"time:"+loser);
  }
  // Match the existing app: a final move played before the clock is pressed ends the game.
  if (flag>=0) return timeResult(flag);
  if (chess.isCheckmate()) return done(chess.turn()==="w"?0:1,"mate");
  if (chess.isDraw()) return done(.5,"draw");
  const f=doc.fin;
  if (f && Number.isSafeInteger(f.t) && f.t>=since && [0,1].includes(f.pierde) &&
      f.tipo==="rendicion" && f.de===uids[f.pierde]) return done(f.pierde===0?0:1,"resign");
  // A time/absence claim is never a terminal database write. Verify its timestamp and
  // actual server clock; invalid claims have no effect and the match can continue.
  const claims=Object.entries(doc.claims||{}).filter(([uid,c])=>c?.de===uid && uids.includes(uid))
    .map(([,c])=>c).sort((a,b)=>a.t-b.t);
  for (const c of claims) {
    if (!Number.isSafeInteger(c.t) || c.t<since || ![0,1].includes(c.pierde)) continue;
    if (c.tipo==="tiempo" && m && c.pierde===pulses.length%2 && c.t-since>=remaining[c.pierde]) return timeResult(c.pierde);
    if (c.tipo==="abandono" && c.de===uids[1-c.pierde] && c.pierde===pulses.length%2) {
      const idle = m ? Math.min(300000,Math.max(60000,m*60000/5))+45000 : 240000;
      const last = m ? Math.max(since, Number(doc.sigo?.[uids[c.pierde]])||0) : since;
      if (c.t-last>=idle) return done(c.pierde===0?0:1,"abandon:"+c.pierde);
    }
  }
  return f ? {state:"invalid"} : {state:"pending"};
}

const publicRating = p => ({r:Math.round(p.r),rd:Math.round(p.rd),n:p.n,provisional:p.n<10});
const cleanName = name => typeof name==="string" ? name.replace(/[\u0000-\u001f\u007f]/g,"").trim().slice(0,16) || "Jugador" : "Jugador";
export class OnlineRatings {
  constructor(state) {
    this.storage=state.storage;
    this.sql=state.storage.sql;
    this.sql.exec("CREATE TABLE IF NOT EXISTS rating(uid TEXT, pool TEXT, name TEXT, r REAL, rd REAL, vol REAL, n INTEGER, PRIMARY KEY(uid,pool))");
    this.sql.exec("CREATE INDEX IF NOT EXISTS ranking ON rating(pool,n,r)");
    this.sql.exec("CREATE TABLE IF NOT EXISTS games(id TEXT PRIMARY KEY, pool TEXT, white TEXT, black TEXT, score REAL, reason TEXT, at INTEGER, wr0 INTEGER, wr1 INTEGER, br0 INTEGER, br1 INTEGER)");
    this.sql.exec("CREATE INDEX IF NOT EXISTS white_history ON games(white,pool,at)");
    this.sql.exec("CREATE INDEX IF NOT EXISTS black_history ON games(black,pool,at)");
  }
  row(uid,pool) { return [...this.sql.exec("SELECT * FROM rating WHERE uid=? AND pool=?",uid,pool)][0] || initial(); }
  receipt(id,uid) {
    const g=[...this.sql.exec("SELECT * FROM games WHERE id=?",id)][0];
    if (!g || ![g.white,g.black].includes(uid)) return null;
    const w=g.white===uid;
    return {state:"rated",pool:g.pool,before:w?g.wr0:g.br0,after:w?g.wr1:g.br1,score:w?g.score:1-g.score,reason:g.reason};
  }
  settle(id,r,doc,uid) {
    return this.storage.transactionSync(()=>{
      const previous=this.receipt(id,uid);
      if (previous) return previous;
      // The same id can never be reused, even by other participants.
      if ([...this.sql.exec("SELECT id FROM games WHERE id=?",id)].length) throw fail(409,"id ya registrado");
      const [w,b]=r.uids, p=r.pool;
      const before=[this.row(w,p),this.row(b,p)];
      const after=pairedRatings(...before,r.score);
      for (let i=0;i<2;i++) {
        const player=r.uids[i], a=after[i];
        this.sql.exec("INSERT INTO rating VALUES (?,?,?,?,?,?,?) ON CONFLICT(uid,pool) DO UPDATE SET name=excluded.name,r=excluded.r,rd=excluded.rd,vol=excluded.vol,n=excluded.n",player,p,cleanName(doc.perfiles?.[player]?.nombre),a.r,a.rd,a.vol,a.n);
      }
      this.sql.exec("INSERT INTO games VALUES (?,?,?,?,?,?,?,?,?,?,?)",id,p,w,b,r.score,r.reason,Date.now(),Math.round(before[0].r),Math.round(after[0].r),Math.round(before[1].r),Math.round(after[1].r));
      return this.receipt(id,uid);
    });
  }
  profile(uid,pool) {
    const p=this.row(uid,pool);
    const rank=p.n<10?null:[...this.sql.exec("SELECT COUNT(*)+1 AS rank FROM rating WHERE pool=? AND n>=10 AND (r>? OR (r=? AND uid<?))",pool,p.r,p.r,uid)][0].rank;
    const history=[...this.sql.exec("SELECT * FROM games WHERE pool=? AND (white=? OR black=?) ORDER BY at DESC LIMIT 50",pool,uid,uid)].reverse().map(g=>({at:g.at,r:g.white===uid?g.wr1:g.br1}));
    const top=[...this.sql.exec("SELECT name,r,n FROM rating WHERE pool=? AND n>=10 ORDER BY r DESC, uid ASC LIMIT 50",pool)].map((g,i)=>({name:g.name,r:Math.round(g.r),n:g.n,rank:i+1}));
    return {...publicRating(p),rank,history,top};
  }
  async fetch(request) {
    try {
      const {op, uid, id, doc, pool}=await request.json();
      if (op==="receipt") return response(this.receipt(id,uid)||{state:"pending"});
      if (op==="profile") return response(this.profile(uid,pool));
      if (op==="players") {
        const p=players(doc);
        if (!p || !p.includes(uid)) return response({state:"unrated"});
        return response({state:"rated",pool:poolFor(doc.ritmo),mine:publicRating(this.row(uid,poolFor(doc.ritmo))),rival:publicRating(this.row(p.find(x=>x!==uid),poolFor(doc.ritmo)))});
      }
      if (op==="settle") {
        const r=verifiedResult(doc);
        if (!players(doc)?.includes(uid)) return response({state:"unrated"});
        return response(r.state==="rated"?this.settle(id,r,doc,uid):{state:r.state,reason:r.reason});
      }
      return response({error:"operación no válida"},400);
    } catch (e) {return response({error:"rating no disponible"},e.status||500);}
  }
}
export async function ratingRoute(input, env) {
  const {token,op,pool,id}=input||{};
  if (typeof token!=="string" || token.length>4096 || !["profile","players","settle"].includes(op)) throw fail(400,"rating no válido");
  if (op==="profile" ? !POOLS.includes(pool) : !ID.test(id||"")) throw fail(400,"rating no válido");
  const auth=await fetch(LOOKUP,{method:"POST",headers:{"content-type":"application/json"},body:JSON.stringify({idToken:token})});
  if (!auth.ok) throw fail(401,"sesión no válida");
  const uid=(await auth.json()).users?.[0]?.localId;
  if (!uid) throw fail(401,"sesión no válida");
  if (!env.ONLINE_RATINGS) throw fail(503,"clasificación no disponible");
  const stub=env.ONLINE_RATINGS.get(env.ONLINE_RATINGS.idFromName("all"));
  const invoke=async data=>{
    const r=await stub.fetch("https://rating/",{method:"POST",body:JSON.stringify(data)});
    if (!r.ok) throw fail(r.status,"clasificación no disponible");
    return r.json();
  };
  if (op==="profile") return invoke({op,uid,pool});
  if (op==="settle") {
    const old=await invoke({op:"receipt",uid,id});
    if (old.state==="rated") return old;
  }
  const game=await fetch(DB+"/partidas/"+id+".json?auth="+encodeURIComponent(token));
  if (!game.ok) throw fail(503,"partida no disponible");
  const doc=await game.json();
  // Never accept scores, ratings, names, UIDs, or move lists supplied in the HTTP body.
  if (!doc || ![doc.creador,doc.rival].includes(uid)) return {state:"unrated"};
  return invoke({op,uid,id,doc});
}
