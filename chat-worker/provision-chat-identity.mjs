// Explicit one-time bootstrap: create one Firebase Auth identity and put its
// refresh token directly into the dedicated chat Worker secret store.
// No tokens are logged or saved to artifacts. Never replace an existing identity.
import {spawnSync} from "node:child_process";
import {anonymousIdentity} from "./src/chat-auth.js";
const name="CHAT_FIREBASE_REFRESH_TOKEN";
const args=["--yes","wrangler@4","secret"];
const list=spawnSync("npx",[...args,"list","--format","json"],{encoding:"utf8"});
if(list.status!==0) throw Error("Cannot list Worker secrets; no identity created");
if(JSON.parse(list.stdout).some(s=>s.name===name)) { console.log("Cleanup identity already configured; retaining it."); process.exit(0); }
const identity=await anonymousIdentity();
if(!/^[A-Za-z0-9_-]{10,128}$/.test(identity.localId)) throw Error("Unexpected Firebase UID");
const put=spawnSync("npx",[...args,"put",name],{input:identity.refreshToken,encoding:"utf8"});
if(put.status!==0) throw Error("Worker secret storage failed; review Cloudflare and Firebase before retrying");
console.log("CHAT_CLEANUP_UID="+identity.localId);
