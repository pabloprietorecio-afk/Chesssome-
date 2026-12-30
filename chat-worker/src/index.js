import {cleanupChat} from "./chat-cleanup.js";
export default {
  async scheduled(_event, env, ctx) {
    ctx.waitUntil(cleanupChat(env).then(result => console.log("chat_cleanup", result)));
  },
  fetch() { return new Response("Not found", {status:404}); }
};
