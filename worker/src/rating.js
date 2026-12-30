import { Chess } from "chess.js";
import { update } from "../../src/core/glicko2.ts";

const DB = "https://a-chess-way-default-rtdb.europe-west1.firebasedatabase.app";
const LOOKUP = "https://identitytoolkit.googleapis.com/v1/accounts:lookup?key=AIzaSyDCBUYJqrn1Q6AKB9rA5eSBzIUw3dpTWe4";
const ID = /^\d{8}-\d{6}-[a-z0-9]{6}$/;
const POOLS = ["bullet", "blitz", "general"];
const LICHESS_ACCOUNT = "https://lichess.org/api/account";
// General uses rapid (not an average, not classical or tactics).
const LICHESS_PERFS = {bullet:"bullet", blitz:"blitz", general:"rapid"};
export function lichessSeedRatings(account) {
  const values = {};
  for (const [pool,perf] of Object.entries(LICHESS_PERFS)) {
    const r=account?.perfs?.[perf]?.rating;
    if (Number.isSafeInteger(r) && r>=100 && r<=3500) values[pool]=r;
  }
  return values;
}
const response = (data, status = 200) => Response.json(data, {status});
const fail = (status, msg) => Object.assign(new Error(msg), {status});
// Only these self-declared levels are accepted; the server fixes the choice once per UID.
const START_RATINGS = Object.freeze({never:400, rules:800, casual:1200, regular:1600});
const DEFAULT_START = 800, LEGACY_START = 1500;
const NEW_GAMES = 15, LEGACY_GAMES = 10;
const initial = (r) => ({r, rd:350, vol:.06, n:0});
const validExperience = x => typeof x === "string" && Object.hasOwn(START_RATINGS,x);
const clamp = (v, min, max) => Math.max(min, Math.min(max,v));

export function poolFor(rhythm) {
  if (typeof rhythm !== "string" || !/^(0\+0|([1-9]|[1-9][0-9]|1[0-7][0-9]|180)\+([0-9]|[1-5][0-9]|60))$/.test(rhythm)) return null;
  const [m,s] = rhythm.split("+").map(Number);
  const duration = m*60 + s*40;
  return duration === 0 || duration >= 480 ? "general" : duration < 180 ? "bullet" : "blitz";
}

export function pairedRatings(white, black, score, calibration = [LEGACY_GAMES,LEGACY_GAMES]) {
  return [white,black].map((p,i) => {
    // Keep sufficient uncertainty through the first 15 games for new profiles only.
    // Glicko-2 still calculates the actual change from the opponent and result.
    const provisional = calibration[i] === NEW_GAMES && p.n < NEW_GAMES;
    const player = provisional ? {...p,rd:Math.max(p.rd,150)} : p;
    const next = update(player,[{opponent:i ? white : black, score:i ? 1-score : score}]);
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
      // A new client can claim earlier only after a real, server-stamped probe
      // sent in the current turn, with no newer activity from the opponent.
      const gestures=Object.values(doc.gestos||{});
      const asked=Math.max(0,...gestures.filter(g=>g?.de===c.de && g.g==="pregunta"
        && Number.isSafeInteger(g.t) && g.t>=since && g.t<=c.t).map(g=>g.t));
      const answered=Number(doc.sigo?.[uids[c.pierde]])>=asked ||
        gestures.some(g=>g?.de===uids[c.pierde] && Number.isSafeInteger(g.t) && g.t>=asked);
      if (asked>0 && c.t-asked>=20000 && !answered && moves.length===pulses.length
          && (!m || c.t-since<remaining[c.pierde])) return done(c.pierde===0?0:1,"abandon:"+c.pierde);
      if (c.t-last>=idle) return done(c.pierde===0?0:1,"abandon:"+c.pierde);
    }
  }
  return f ? {state:"invalid"} : {state:"pending"};
}

const publicRating = (p, games) => ({r:Math.round(p.r),rd:Math.round(p.rd),n:p.n,provisional:p.n<games,provisionalGames:games});
const cleanName = name => typeof name==="string" ? name.replace(/[\u0000-\u001f\u007f]/g,"").trim().slice(0,16) || "Jugador" : "Jugador";
export class OnlineRatings {
  constructor(state) {
    this.storage=state.storage;
    this.sql=state.storage.sql;
    this.sql.exec("CREATE TABLE IF NOT EXISTS rating(uid TEXT, pool TEXT, name TEXT, r REAL, rd REAL, vol REAL, n INTEGER, PRIMARY KEY(uid,pool))");
    this.sql.exec("CREATE INDEX IF NOT EXISTS ranking ON rating(pool,n,r)");
    // No UPDATE or backfill of rating rows: even old zero-game seeds stay intact.
    this.sql.exec("CREATE TABLE IF NOT EXISTS rating_start(uid TEXT PRIMARY KEY, initial_r INTEGER NOT NULL, provisional_games INTEGER NOT NULL)");
    // Non-destructive schema migration: one verified Lichess identity can seed one ACW uid.
    // No OAuth token, username, or external game data is stored.
    this.sql.exec("CREATE TABLE IF NOT EXISTS lichess_seed_link(uid TEXT PRIMARY KEY, lichess_id TEXT UNIQUE NOT NULL)");
    this.sql.exec("CREATE TABLE IF NOT EXISTS rating_seed(uid TEXT, pool TEXT, initial_r INTEGER, PRIMARY KEY(uid,pool))");
    this.sql.exec("CREATE TABLE IF NOT EXISTS games(id TEXT PRIMARY KEY, pool TEXT, white TEXT, black TEXT, score REAL, reason TEXT, at INTEGER, wr0 INTEGER, wr1 INTEGER, br0 INTEGER, br1 INTEGER)");
    this.sql.exec("CREATE INDEX IF NOT EXISTS white_history ON games(white,pool,at)");
    this.sql.exec("CREATE INDEX IF NOT EXISTS black_history ON games(black,pool,at)");
  }
  stored(uid,pool) { return [...this.sql.exec("SELECT * FROM rating WHERE uid=? AND pool=?",uid,pool)][0]; }
  startInfo(uid) {
    const saved=[...this.sql.exec("SELECT * FROM rating_start WHERE uid=?",uid)][0];
    if (saved) return saved;
    const legacy=[...this.sql.exec("SELECT uid FROM rating WHERE uid=? LIMIT 1",uid)].length>0;
    return {initial_r:legacy?LEGACY_START:DEFAULT_START,provisional_games:legacy?LEGACY_GAMES:NEW_GAMES};
  }
  register(uid, experience) {
    const info=this.startInfo(uid);
    const r=info.provisional_games===NEW_GAMES && validExperience(experience)?START_RATINGS[experience]:info.initial_r;
    this.sql.exec("INSERT INTO rating_start VALUES (?,?,?) ON CONFLICT(uid) DO NOTHING",uid,r,info.provisional_games);
    return this.startInfo(uid);
  }
  row(uid,pool) { return this.stored(uid,pool) || initial(this.startInfo(uid).initial_r); }
  public(uid,pool) { return publicRating(this.row(uid,pool),this.startInfo(uid).provisional_games); }
  eligible(uid) { return POOLS.filter(pool=>!this.stored(uid,pool)); }
  profiles(uid) { return Object.fromEntries(POOLS.map(pool=>[pool,this.profile(uid,pool)])); }
  seed(uid,account,values,experience) {
    return this.storage.transactionSync(()=>{
      const previous=[...this.sql.exec("SELECT lichess_id FROM lichess_seed_link WHERE uid=?",uid)][0];
      const other=[...this.sql.exec("SELECT uid FROM lichess_seed_link WHERE lichess_id=?",account)][0];
      if ((previous && previous.lichess_id!==account) || (other && other.uid!==uid))
        return {state:"conflict",profiles:this.profiles(uid)};
      this.register(uid,experience);
      const pools=this.eligible(uid).filter(pool=>Number.isSafeInteger(values?.[pool]) && values[pool]>=100 && values[pool]<=3500);
      if (pools.length) {
        this.sql.exec("INSERT INTO lichess_seed_link VALUES (?,?) ON CONFLICT(uid) DO NOTHING",uid,account);
        for (const pool of pools) {
          this.sql.exec("INSERT INTO rating VALUES (?,?,?,?,?,?,?)",uid,pool,"Jugador",values[pool],350,.06,0);
          this.sql.exec("INSERT INTO rating_seed VALUES (?,?,?)",uid,pool,values[pool]);
        }
      }
      return {state:pools.length?"seeded":"unchanged",profiles:this.profiles(uid)};
    });
  }
  // Lock the initial value when a classified match actually starts. No late import can
  // change a player's initial value while the game is in progress, even with zero receipts.
  matchRatings(doc,uid,p) {
    return this.storage.transactionSync(()=>{
      const pool=poolFor(doc.ritmo);
      for (const player of p) {
        this.register(player);
        if (!this.stored(player,pool)) {
          const a=this.row(player,pool);
          this.sql.exec("INSERT INTO rating VALUES (?,?,?,?,?,?,?)",player,pool,cleanName(doc.perfiles?.[player]?.nombre),a.r,a.rd,a.vol,a.n);
        }
      }
      return {state:"rated",pool,mine:this.public(uid,pool),rival:this.public(p.find(x=>x!==uid),pool)};
    });
  }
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
      const policies=[this.register(w),this.register(b)];
      const before=[this.row(w,p),this.row(b,p)];
      const after=pairedRatings(...before,r.score,policies.map(x=>x.provisional_games));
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
    const games=this.startInfo(uid).provisional_games;
    const confirmed="n>=COALESCE((SELECT provisional_games FROM rating_start WHERE rating_start.uid=rating.uid),10)";
    const rank=p.n<games?null:[...this.sql.exec("SELECT COUNT(*)+1 AS rank FROM rating WHERE pool=? AND "+confirmed+" AND (r>? OR (r=? AND uid<?))",pool,p.r,p.r,uid)][0].rank;
    const history=[...this.sql.exec("SELECT * FROM games WHERE pool=? AND (white=? OR black=?) ORDER BY at DESC LIMIT 50",pool,uid,uid)].reverse().map(g=>({at:g.at,r:g.white===uid?g.wr1:g.br1}));
    const top=[...this.sql.exec("SELECT name,r,n FROM rating WHERE pool=? AND "+confirmed+" ORDER BY r DESC, uid ASC LIMIT 50",pool)].map((g,i)=>({name:g.name,r:Math.round(g.r),n:g.n,rank:i+1}));
    const seed=[...this.sql.exec("SELECT initial_r FROM rating_seed WHERE uid=? AND pool=?",uid,pool)][0];
    return {...publicRating(p,games),rank,history,top,seedable:!this.stored(uid,pool),...(seed?{initialSource:"lichess",initialRating:seed.initial_r}:{})};
  }
  async fetch(request) {
    try {
      const {op, uid, id, doc, pool, account, values, experience}=await request.json();
      if (op==="receipt") return response(this.receipt(id,uid)||{state:"pending"});
      if (op==="profile") return response(this.storage.transactionSync(()=>{this.register(uid,experience);return this.profile(uid,pool);}));
      if (op==="seed_status") {
        const eligible=this.eligible(uid);
        return response({eligible,...(eligible.length?{}:{profiles:this.profiles(uid)})});
      }
      if (op==="seed_verified") return response(this.seed(uid,account,values,experience));
      if (op==="players") {
        const p=players(doc);
        if (!p || !p.includes(uid)) return response({state:"unrated"});
        return response(this.matchRatings(doc,uid,p));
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
  const {token,op,pool,id,lichessToken,experience}=input||{};
  if (typeof token!=="string" || token.length>4096 || !["profile","players","settle","seed_lichess"].includes(op)) throw fail(400,"rating no válido");
  if (op==="profile" ? !POOLS.includes(pool) : op==="seed_lichess" ? typeof lichessToken!=="string" || !/^[\x21-\x7e]{1,2048}$/.test(lichessToken) : !ID.test(id||"")) throw fail(400,"rating no válido");
  if (experience!==undefined && (!["profile","seed_lichess"].includes(op) || !validExperience(experience))) throw fail(400,"nivel inicial no válido");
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
  if (op==="profile") return invoke({op,uid,pool,experience});
  if (op==="seed_lichess") {
    const status=await invoke({op:"seed_status",uid});
    if (!status.eligible?.length) return {state:"unchanged",profiles:status.profiles};
    // The mobile app cannot choose its initial rating or claim an arbitrary username.
    // Only the authenticated Lichess account response is trusted; the bearer is neither
    // stored nor passed into the Durable Object. Refuse redirects and bound request time.
    let account;
    try {
      const me=await fetch(LICHESS_ACCOUNT,{headers:{Authorization:"Bearer "+lichessToken,Accept:"application/json","User-Agent":"A Chess Way (achessway.com)"},redirect:"error",signal:AbortSignal.timeout(8000)});
      if (!me.ok) return {state:"unavailable"};
      account=await me.json();
    } catch {return {state:"unavailable"};}
    const externalId=typeof account?.id==="string"?account.id.toLowerCase():"";
    if (!/^[a-z0-9_-]{1,40}$/.test(externalId)) return {state:"unavailable"};
    return invoke({op:"seed_verified",uid,account:externalId,values:lichessSeedRatings(account),experience});
  }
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
