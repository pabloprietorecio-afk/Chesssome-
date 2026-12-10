import { call, cleanAccount } from "./cuentas.js";

const keyUrl = "https://www.gstatic.com/admob/reward/verifier-keys.json";
let cache;

// AdMob firma con ECDSA P-256 en DER; Web Crypto espera r y s de 32 bytes cada uno.
function rawSignature(bytes) {
  if (bytes[0] !== 48 || bytes[1] !== bytes.length - 2) throw Error("firma DER");
  const raw = new Uint8Array(64);
  let at = 2;
  for (const end of [32, 64]) {
    if (bytes[at++] !== 2) throw Error("entero DER");
    const length = bytes[at++];
    if (!length || length > 33 || at + length > bytes.length) throw Error("longitud DER");
    let number = bytes.subarray(at, at + length);
    at += length;
    if (number[0] === 0) number = number.subarray(1);
    if (!number.length || number.length > 32) throw Error("coordenada DER");
    raw.set(number, end - number.length);
  }
  if (at !== bytes.length) throw Error("firma DER");
  return raw;
}
const decode = (value) => Uint8Array.from(atob(value.replace(/-/g, "+").replace(/_/g, "/")), c => c.charCodeAt(0));

export async function rewardCallback(url, env) {
  const match = /^(.+)&signature=([^&]+)&key_id=(\d+)$/.exec(url.search.slice(1));
  if (!match) return new Response("firma", { status: 400 });
  const [, signed, sig, keyId] = match;
  const p = new URLSearchParams(signed);
  const account = cleanAccount(p.get("user_id"));
  // La consola de AdMob puede enviar un bloque y un premio de ejemplo.
  const probe = p.get("custom_data") === "verificacion_admob";
  const unit = p.get("ad_unit");
  const validUnit = env.ADMOB_TUTOR_UNIT && (unit === env.ADMOB_TUTOR_UNIT || unit === "ca-app-pub-6179885431224418/" + env.ADMOB_TUTOR_UNIT);
  if (!probe && (!validUnit || p.get("custom_data") !== "pregunta" || !account ||
      p.get("reward_amount") !== "1" || p.get("reward_item") !== "pregunta" || !p.get("transaction_id"))) return new Response("recompensa", { status: 400 });
  const timestamp = Number(p.get("timestamp"));
  const earnedAt = timestamp > 1e14 ? Math.floor(timestamp / 1000) : timestamp;
  if (!Number.isSafeInteger(earnedAt) || earnedAt <= 0 || earnedAt > Date.now() + 300000) return new Response("fecha", { status: 400 });
  try {
    if (!cache || cache.until < Date.now()) {
      const response = await fetch(keyUrl);
      if (!response.ok) throw Error("claves");
      cache = { keys: (await response.json()).keys, until: Date.now() + 3600000 };
    }
    const key = cache.keys.find(k => String(k.keyId) === keyId);
    if (!key) return new Response("clave", { status: 403 });
    const cryptoKey = await crypto.subtle.importKey("spki", decode(key.base64), { name: "ECDSA", namedCurve: "P-256" }, false, ["verify"]);
    let signature;
    try { signature = rawSignature(decode(decodeURIComponent(sig))); } catch { return new Response("firma", { status: 400 }); }
    if (!await crypto.subtle.verify({ name: "ECDSA", hash: "SHA-256" }, cryptoKey, signature, new TextEncoder().encode(signed))) {
      return new Response("firma", { status: 403 });
    }
    if (probe) return new Response("verificado");
    await call(env, account, { op: "reward_question", earnedAt });
    return new Response("ok");
  } catch {
    return new Response("reintentar", { status: 503 });
  }
}
