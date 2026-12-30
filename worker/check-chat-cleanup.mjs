// Confirm a real scheduled cleanup (not just deployment), without reading message contents.
import { googleToken } from "./src/cuentas.js";
const env = process.env.CHAT_FIREBASE_SA ? {GOOGLE_PLAY_SA:process.env.CHAT_FIREBASE_SA} : process.env;
const token = await googleToken(env, "https://www.googleapis.com/auth/firebase.database https://www.googleapis.com/auth/userinfo.email");
const start = Date.now();
for (let i=0; i<20; i++) {
  const res = await fetch("https://a-chess-way-default-rtdb.europe-west1.firebasedatabase.app/chatMaintenance.json", {headers:{authorization:"Bearer "+token}});
  if (!res.ok) throw Error("Chat cleanup verification: RTDB HTTP "+res.status);
  const heartbeat = await res.json();
  if (typeof heartbeat==="number" && heartbeat>=start) {
    console.log("Verified scheduled chat cleanup");
    process.exit(0);
  }
  await new Promise(resolve=>setTimeout(resolve,30000));
}
throw Error("No new cleanup heartbeat after deployment");
