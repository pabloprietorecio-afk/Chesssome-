import {test} from "node:test";
import assert from "node:assert/strict";
import {cleanChat} from "./src/chat-cleanup.js";
const day=86400000, now=40*day;
test("deletes expired rooms and index together, leaves fresh rooms and reported evidence separately", async()=>{
  const state={chatExpiry:{old:now-day,fresh:now-day+1},chatPartidas:{old:{a:"voice"},fresh:{b:"text"}},chatReports:{old:{t:now-30*day},fresh:{t:now-1}}};
  const db=async(path,method,body,q)=>{
    if(method==="GET") return Object.fromEntries(Object.entries(state[path]).filter(([,v])=>(typeof v==="number"?v:v.t)<=Number(q.get("endAt"))).slice(0,Number(q.get("limitToFirst"))));
    if(method==="PATCH") for(const k of Object.keys(body)){const [p,id]=k.split("/");delete state[p][id];}
    if(method==="PUT") state[path]=body;
  };
  assert.deepEqual(await cleanChat(db,now),{rooms:1,reports:1});
  assert.deepEqual(state.chatPartidas,{fresh:{b:"text"}});
  assert.deepEqual(state.chatExpiry,{fresh:now-day+1});
  assert.deepEqual(state.chatReports,{fresh:{t:now-1}});
  assert.deepEqual(state.chatMaintenance,{".sv":"timestamp"});
});
test("does not renew heartbeat when cleanup fails",async()=>{
  let heartbeat=false;
  await assert.rejects(cleanChat(async(path,method)=>{if(path==="chatMaintenance"&&method==="PUT")heartbeat=true;throw Error("denied")},now));
  assert.equal(heartbeat,false);
});

test("uses Firebase ID token and never falls back to Google Play credentials", async()=>{
  const {cleanupChat}=await import("./src/chat-cleanup.js");
  const original=globalThis.fetch;
  const calls=[];
  globalThis.fetch=async (url,options)=>{
    calls.push({url,method:options.method,body:options.body});
    if(url.startsWith("https://securetoken.googleapis.com/")) return Response.json({id_token:"test-id",user_id:"cleaner"});
    const u=new URL(url);
    assert.equal(u.searchParams.get("auth"),"test-id");
    if(options.method==="GET") {
      assert.equal(u.searchParams.get("startAt"),"0");
      assert.equal(u.searchParams.get("limitToFirst"),"50");
      return Response.json(null);
    }
    assert.ok(["/chatMaintenance.json","/chatCleanupCutoffs.json"].includes(u.pathname));
    return Response.json(1234);
  };
  try {
    await assert.rejects(cleanupChat({GOOGLE_PLAY_SA:"unrelated"}),/not configured/);
    assert.equal(calls.length,0);
    assert.deepEqual(await cleanupChat({CHAT_FIREBASE_REFRESH_TOKEN:"synthetic-refresh"}),{rooms:0,reports:0});
    assert.equal(calls[0].body.get("refresh_token"),"synthetic-refresh");
    assert.equal(calls.length,5);
  } finally {globalThis.fetch=original;}
});
