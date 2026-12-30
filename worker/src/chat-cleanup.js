import { chatIdToken, chatDatabase } from "./chat-auth.js";

const DAY = 86400000;
const BATCH = 50;

// The index contains only room IDs and server-validated game start timestamps.
// A room is closed by security rules at 24h; the cron removes the actual data.
export async function cleanChat(db, now = Date.now()) {
  let rooms = 0, reports = 0;
  await db("chatCleanupCutoffs", "PUT", {rooms:now-DAY,reports:now-30*DAY});
  for (const [index, order, cutoff] of [["chatExpiry", "$value", now - DAY], ["chatReports", "t", now - 30 * DAY]]) {
    for (;;) {
      const rows = await db(index, "GET", undefined, new URLSearchParams({orderBy: JSON.stringify(order), startAt: "0", endAt: String(cutoff), limitToFirst: String(BATCH)}));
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
  const token = await chatIdToken(env.CHAT_FIREBASE_REFRESH_TOKEN);
  // A small grace period prevents server clock skew from requesting unexpired rows.
  return cleanChat(chatDatabase(token), Date.now()-10000);
}
