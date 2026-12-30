// Confirm a new real scheduled cleanup heartbeat after deployment. The emulator
// tests actual expiration and denial of non-chat/fresh records. For live proof
// an admin seeds isolated old/fresh fixtures and inspects the exact paths.
import {anonymousIdentity, chatDatabase, FIREBASE_KEY} from "./src/chat-auth.js";
const start=Date.now();
const account=await anonymousIdentity();
const db=chatDatabase(account.idToken);
try {
  for(let i=0;i<20;i++) {
    const heartbeat=await db("chatMaintenance");
    if(typeof heartbeat==="number"&&heartbeat>=start) {
      console.log("Verified fresh scheduled chat cleanup heartbeat");
      break;
    }
    if(i===19) throw Error("No fresh scheduled cleanup heartbeat");
    await new Promise(resolve=>setTimeout(resolve,30000));
  }
} finally {
  // Retire only the temporary identity that this check created.
  const res=await fetch("https://identitytoolkit.googleapis.com/v1/accounts:delete?key="+FIREBASE_KEY,{
    method:"POST",headers:{"content-type":"application/json"},body:JSON.stringify({idToken:account.idToken})
  });
  if(!res.ok) throw Error("Temporary verification identity cleanup failed");
}
