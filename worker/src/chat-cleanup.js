import { googleToken } from "./cuentas.js";

const DB = "https://a-chess-way-default-rtdb.europe-west1.firebasedatabase.app";
const DAY = 86400000;
const BATCH = 50;
const SCOPE = "https://www.googleapis.com/auth/firebase.database https://www.googleapis.com/auth/userinfo.email";

// The index contains only room IDs and server-validated game start timestamps.
// A room is closed by security rules at 24h; the cron removes the actual data.
export async function cleanChat(db, now = Date.now()) {
  let rooms = 0, reports = 0;
  for (const [index, order, cutoff] of [["chatExpiry", "$value", now - DAY], ["chatReports", "t", now - 30 * DAY]]) {
    for (;;) {
      const rows = await db(index, "GET", undefined, new URLSearchParams({orderBy: JSON.stringify(order), endAt: String(cutoff), limitToFirst: String(BATCH)}));
      const ids = Object.keys(rows || {});
      if (!ids.length) break;
      const patch = {};
      for (const id of ids) {
        patch[index + "/" + id] = null;
        if (index === "chatExpiry") patch["chatPartidas/" + id] = null;
      }
      await db("", "PATCH", patch);
      if (index === "chatExpiry") rooms += ids.length; else reports += ids.length;
      if (ids.length < BATCH) break;
    }
  }
  // Fail closed: if the scheduler or permissions fail, no new chat content is accepted.
  await db("chatMaintenance", "PUT", {".sv":"timestamp"});
  return {rooms, reports};
}

export async function cleanupChat(env) {
  const token = await googleToken(env.CHAT_FIREBASE_SA ? {GOOGLE_PLAY_SA:env.CHAT_FIREBASE_SA} : env, SCOPE);
  const db = async (path, method, body, query) => {
    const res = await fetch(DB + "/" + path + ".json" + (query ? "?" + query : ""), {
      method, headers: {authorization:"Bearer " + token, "content-type":"application/json"},
      body: body === undefined ? undefined : JSON.stringify(body)
    });
    if (!res.ok) throw new Error("Chat cleanup RTDB HTTP " + res.status);
    return res.json();
  };
  return cleanChat(db);
}
