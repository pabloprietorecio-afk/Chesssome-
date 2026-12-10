import assert from "node:assert/strict";
import { generateKeyPairSync, sign } from "node:crypto";
import test from "node:test";
import { Cuentas, spend, refund } from "./src/cuentas.js";
import { rewardCallback } from "./src/reward.js";

test("un anuncio firmado da una pregunta al día y un error de IA devuelve el crédito", async () => {
  const account = "a".repeat(32);
  const records = new Map();
  const storage = { get: async k => records.get(k), put: async (k, v) => records.set(k, structuredClone(v)) };
  const env = { ADMOB_TUTOR_UNIT: "4650869360", GRATIS_DIA: "0" };
  const object = new Cuentas({ storage }, env);
  env.CUENTAS = { idFromName: id => id, get: id => {
    assert.equal(id, account);
    return { fetch: (url, opts) => object.fetch(new Request(url, opts)) };
  } };
  const { privateKey, publicKey } = generateKeyPairSync("ec", { namedCurve: "prime256v1" });
  const originalFetch = globalThis.fetch;
  globalThis.fetch = async () => Response.json({ keys: [{ keyId: 7, base64: publicKey.export({ type: "spki", format: "der" }).toString("base64") }] });
  try {
    const query = new URLSearchParams({ ad_unit: env.ADMOB_TUTOR_UNIT, custom_data: "pregunta", reward_amount: "1", reward_item: "pregunta", timestamp: String(Date.now()), transaction_id: "abc123", user_id: account }).toString();
    const signature = sign("sha256", Buffer.from(query), privateKey).toString("base64url");
    const url = new URL("https://example.test/admob/reward?" + query + "&signature=" + signature + "&key_id=7");
    const probe = new URLSearchParams(query);
    probe.set("custom_data", "verificacion_admob");
    probe.set("ad_unit", "test");
    const probeSig = sign("sha256", Buffer.from(probe.toString()), privateKey).toString("base64url");
    const probeUrl = new URL("https://example.test/admob/reward?" + probe + "&signature=" + probeSig + "&key_id=7");
    assert.equal((await rewardCallback(probeUrl, env)).status, 200);
    probeUrl.searchParams.set("ad_unit", "otra");
    assert.equal((await rewardCallback(probeUrl, env)).status, 403);
    assert.equal(records.size, 0);
    const changed = new URL(url);
    changed.searchParams.set("user_id", "b".repeat(32));
    assert.equal((await rewardCallback(changed, env)).status, 403);
    assert.equal(records.size, 0);
    assert.equal((await rewardCallback(url, env)).status, 200);
    assert.equal((await rewardCallback(url, env)).status, 200);
    const rec = records.get("rec");
    assert.equal(rec.ad_questions, 1);
    assert.equal(spend(rec, Date.now(), env, { modo: "entrenamiento" }).ok, false);
    const result = spend(rec, Date.now(), env, { modo: "entrenamiento", question: true });
    assert.equal(result.from, "ad_question");
    assert.equal(result.rec.ad_questions, 0);
    records.set("rec", result.rec);
    assert.equal((await rewardCallback(url, env)).status, 200);
    assert.equal(records.get("rec").ad_questions, 0);
    assert.equal(refund(result.rec, result.from, Date.now()).ad_questions, 1);
  } finally { globalThis.fetch = originalFetch; }
});
