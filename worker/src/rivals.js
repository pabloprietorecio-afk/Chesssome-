import {call, googleToken} from "./cuentas.js";

const db = "https://a-chess-way-default-rtdb.europe-west1.firebasedatabase.app";
const lookup = "https://identitytoolkit.googleapis.com/v1/accounts:lookup?key=AIzaSyDCBUYJqrn1Q6AKB9rA5eSBzIUw3dpTWe4";
const endpoint = "https://fcm.googleapis.com/v1/projects/a-chess-way/messages:send";
const topic = "rivales_v1";
const json = {"content-type":"application/json"};
const invalid = () => Object.assign(new Error("espera no válida"), {status:400});

// El tema es público. No publicar perfiles, identificadores persistentes ni la lista de bloqueos.
async function fingerprint(id,uid) {
  const digest = await crypto.subtle.digest("SHA-256",new TextEncoder().encode(id+":"+uid));
  return Array.from(new Uint8Array(digest,0,12),x=>x.toString(16).padStart(2,"0")).join("");
}

// Caduca cada cinco minutos y coincide con la consulta local de la sala.
export function playerTag(uid, now) {
  return fingerprint("rival-"+Math.floor(now/300000),uid);
}

export async function publish(env, data, validate_only=false) {
  const token = await googleToken(env,"https://www.googleapis.com/auth/firebase.messaging");
  return fetch(endpoint,{method:"POST",headers:{...json,Authorization:"Bearer "+token},
    body:JSON.stringify({validate_only,message:{topic,data,android:{priority:"high",ttl:"25s",collapse_key:"rival"}}})});
}

export async function announce(input,env) {
  const {id,token} = input || {};
  if (!/^\d{8}-\d{6}-[a-z0-9]{6}$/.test(id) || typeof token!=="string" || token.length>4096) throw invalid();
  const auth = await fetch(lookup,{method:"POST",headers:json,body:JSON.stringify({idToken:token})});
  if (!auth.ok) throw invalid();
  const who = (await auth.json()).users?.[0]?.localId;
  if (!who) throw invalid();
  const read = async path => {
    const r=await fetch(db+"/"+path+"/"+id+".json?auth="+encodeURIComponent(token));
    if (!r.ok) throw invalid();
    return r.json();
  };
  const [row,game] = await Promise.all([read("espera"),read("partidas")]);
  if (row?.creador!==who || game?.creador!==who || game.rival || game.fin ||
      !row.ritmo || game.ritmo!==row.ritmo || !(Math.abs(Date.now()-row.latido)<20000)) throw invalid();
  const allowed = await call(env,"rival:"+who,{op:"announce",id});
  if (!allowed.ok) return {ok:false};
  const excluded=Object.keys(row.no || {});
  if (excluded.length>50) return {ok:false};
  const data={id, player:await playerTag(who,Date.now()), rhythm:row.ritmo, at:String(row.latido), owner:await fingerprint(id,who),
    excluded:(await Promise.all(excluded.map(uid=>fingerprint(id,uid)))).join(",")};
  const res=await publish(env,data);
  if (!res.ok) console.warn("FCM",res.status);
  return {ok:res.ok};
}
