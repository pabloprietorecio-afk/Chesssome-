import {publish} from "./src/rivals.js";
if (process.env.GOOGLE_PLAY_SA) {
  const r = await publish(process.env,{id:"test"},true);
  console.log("FCM validate_only",r.status);
  if (!r.ok) console.warn("::warning::FCM pendiente: "+(await r.json()).error?.status);
}
