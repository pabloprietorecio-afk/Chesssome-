// Verify the real scheduled cleanup against isolated synthetic records. Never inspect user messages.
import { randomUUID } from "node:crypto";
import assert from "node:assert/strict";
import { googleToken } from "./src/cuentas.js";
const env = process.env.CHAT_FIREBASE_SA ? {GOOGLE_PLAY_SA:process.env.CHAT_FIREBASE_SA} : process.env;
const token = await googleToken(env, "https://www.googleapis.com/auth/firebase.database https://www.googleapis.com/auth/userinfo.email");
const base = "https://a-chess-way-default-rtdb.europe-west1.firebasedatabase.app/";
const db = async (path, method = "GET", body) => {
  const res = await fetch(base + path + ".json", {method, headers:{authorization:"Bearer "+token,"content-type":"application/json"}, body: body === undefined ? undefined : JSON.stringify(body), signal:AbortSignal.timeout(20000)});
  if (!res.ok) throw Error(`Chat cleanup verification: ${method} RTDB HTTP ${res.status}`);
  return res.json();
};
const day = 86400000;
const id = "__chat_cleanup_probe_" + randomUUID();
const old = id + "_expired", fresh = id + "_fresh";
const start = Date.now();
const fixture = {
  ["chatExpiry/"+old]:start-day-3600000,
  ["chatExpiry/"+fresh]:start,
  ["chatPartidas/"+old]:{probe:{m00:{kind:"text",body:"Synthetic cleanup probe",t:start-day-3600000}}},
  ["chatPartidas/"+fresh]:{probe:{m00:{kind:"text",body:"Synthetic cleanup probe",t:start}}},
  ["chatReports/"+old]:{t:start-30*day-3600000,body:"Synthetic cleanup probe"},
  ["chatReports/"+fresh]:{t:start,body:"Synthetic cleanup probe"}
};
const expired = Object.keys(fixture).filter(p=>p.endsWith(old));
const current = Object.keys(fixture).filter(p=>p.endsWith(fresh));
const keys = Object.keys(fixture);
// Check the unique paths are vacant before creating or deleting anything.
assert.ok((await Promise.all(keys.map(p=>db(p)))).every(v=>v===null), "Probe paths already exist");
try {
  await db("", "PATCH", fixture);
  for (let i=0; i<20; i++) {
    const [heartbeat,...states] = await Promise.all([db("chatMaintenance"),...expired.map(p=>db(p)),...current.map(p=>db(p))]);
    const expiredValues = states.slice(0,expired.length), currentValues = states.slice(expired.length);
    for (let j=0;j<current.length;j++) assert.deepEqual(currentValues[j],fixture[current[j]],"A fresh synthetic record was changed or removed");
    if (typeof heartbeat==="number" && heartbeat>=start && expiredValues.every(v=>v===null)) {
      console.log("Verified scheduled chat cleanup: expired room, expiry index and report deleted; fresh records preserved");
      break;
    }
    if (i===19) throw Error("No verified scheduled deletion of synthetic expired chat data after deployment");
    await new Promise(resolve=>setTimeout(resolve,30000));
  }
} finally {
  // Remove only this run's synthetic paths, even when the verification fails.
  await db("", "PATCH", Object.fromEntries(keys.map(p=>[p,null])));
  assert.ok((await Promise.all(keys.map(p=>db(p)))).every(v=>v===null),"Probe cleanup did not complete");
}
