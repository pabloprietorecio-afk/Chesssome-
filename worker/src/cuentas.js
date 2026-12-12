import { meter } from "./limits.js";
// Cuentas y cupo de las explicaciones (lecciones «Explícamelo» y preguntas al tutor), 22 nov (Pablo: «hazlo como has
// propuesto»). Desde el 2 dic, la monetización va en dos productos (Pablo):
//   - «Juego completo» («juego_completo», compra única): campeonatos, gran hotel y rival Experto. Es contenido del
//     móvil sin coste de servidor: lo comprueba la app con Google Play y aquí no pasa nada.
//   - Tutor IA (suscripción «tutor_mensual»): TUTOR_MONTHLY explicaciones o preguntas al mes (mes natural, UTC). El
//     cupo se cambia sin tocar el código con la variable CUPO_TUTOR (wrangler.toml), tras medir el coste real.
//   - Premium antiguo («premium_mensual», 4,99 €/mes, ya no se vende): quien lo tenga conserva sus 300 al mes y el
//     juego completo mientras siga suscrito («juego» en el estado).
//   - Recarga («explicaciones_100», 1,99 €): 100 más, que no caducan; se gastan cuando se acaba el cupo del mes.
//   - Gratis: un cupo pequeño de por vida (la app da 5 partidas con tutor; esto es la red del servidor).
//   - Gratis cada día (Pablo, 3 dic: «una consulta gratis en partida y una consulta gratis en entrenamiento»):
//     acabadas las 5 partidas de prueba, una explicación o pregunta al día en las partidas y, desde el primer día,
//     una pregunta al día en el entrenamiento (día natural, UTC). A la siguiente, 402 con el motivo «hoy» y la app
//     ofrece la suscripción. La app dice de dónde viene la petición («modo»: "partida" o "entrenamiento") y si la
//     partida es de las de prueba («prueba»). Las versiones anteriores no mandan «modo» y siguen como estaban.
//     Cuántas al día: GRATIS_DIA (wrangler.toml), sin tocar el código.
// La cuenta es un identificador anónimo que genera la app (no hay nombre ni correo). Cada compra se verifica con
// Google (Android Publisher API) con una cuenta de servicio (secreto GOOGLE_PLAY_SA); sin ella, no se dan de alta
// compras. El estado de cada cuenta vive en un Durable Object (uno por cuenta: sin carreras al descontar).

export const PREMIUM_MONTHLY = 300;
export const TUTOR_MONTHLY = 200;
export const FREE_TOTAL = 40;
export const FREE_DAILY = 1;
// De dónde viene una explicación o pregunta: cada sitio tiene su consulta gratis del día.
export const MODES = { partida: "day_game", entrenamiento: "day_train" };
export const cleanMode = (v) => (Object.hasOwn(MODES, String(v ?? "")) ? String(v) : "");
export const PACK_SIZE = 100;
export const PRODUCTS = { sub: "tutor_mensual", legacy: "premium_mensual", pack: "explicaciones_100", full: "juego_completo" };
const SUBS = [PRODUCTS.sub, PRODUCTS.legacy];

// El cupo al mes de una suscripción: el Premium antiguo conserva el suyo; el Tutor, el de CUPO_TUTOR (o el de serie).
export function tutorMonthly(env) {
  const n = Number(env?.CUPO_TUTOR);
  return Number.isInteger(n) && n > 0 ? n : TUTOR_MONTHLY;
}
export const monthlyFor = (rec, env) => (rec.sub?.product === PRODUCTS.legacy ? PREMIUM_MONTHLY : tutorMonthly(env));

// Consultas gratis al día en cada sitio (partida y entrenamiento): GRATIS_DIA, o la de serie. "0" las quita.
export function freeDaily(env) {
  const raw = String(env?.GRATIS_DIA ?? "").trim();
  const n = Number(raw);
  return raw !== "" && Number.isInteger(n) && n >= 0 ? n : FREE_DAILY;
}

const ACCOUNT = /^[a-f0-9]{32}$/;
export const cleanAccount = (v) => (ACCOUNT.test(String(v ?? "")) ? String(v) : null);
const TOKEN = /^[A-Za-z0-9._\-]{20,600}$/;
export const cleanToken = (v) => (TOKEN.test(String(v ?? "")) ? String(v) : null);

// Probadores (Pablo, 23 nov: «necesito probar todo»): cuentas que el servidor trata como premium sin compra ni
// cupo. Lista separada por comas en la variable PROBADORES (wrangler.toml); la cuenta sale en Opciones → Premium
// del APK de pruebas.
export function isTester(env, account) {
  return Boolean(account) && String(env?.PROBADORES ?? "").split(",").map((x) => x.trim()).filter(Boolean).includes(account);
}

export function testerStatus(now) {
  return { premium: true, tutor: true, juego: true, quedan: PREMIUM_MONTHLY, extra: 0, gratis: FREE_TOTAL, caduca: now + 30 * 24 * 3600 * 1000, mes: PREMIUM_MONTHLY, hoy: { dia: dayOf(now), partida: FREE_DAILY, entrenamiento: FREE_DAILY }, probador: true };
}

export const monthOf = (ms) => new Date(ms).toISOString().slice(0, 7);
export const dayOf = (ms) => new Date(ms).toISOString().slice(0, 10);

export function emptyRecord() {
  return { free_used: 0, month: "", used: 0, extra: 0, sub: null, day: "", day_game: 0, day_train: 0 };
}

// Lo gastado hoy de las consultas gratis del día en un sitio (0 si lo guardado es de otro día).
const dayUsed = (rec, now, key) => (rec.day === dayOf(now) ? Number(rec[key]) || 0 : 0);

// Lo que se le enseña a la app. «premium» y «tutor» dicen lo mismo (suscripción activa): «premium» se queda para
// las versiones de la app anteriores al 2 dic. «juego»: el Premium antiguo trae también el juego completo.
export function status(rec, now, env) {
  const premium = Boolean(rec.sub && rec.sub.expiry > now);
  const used = rec.month === monthOf(now) ? rec.used : 0;
  const monthly = monthlyFor(rec, env);
  return {
    premium,
    tutor: premium,
    juego: premium && rec.sub.product === PRODUCTS.legacy,
    quedan: premium ? Math.max(0, monthly - used) : 0,
    extra: rec.extra,
    pregunta_anuncio: Number(rec.ad_questions) || 0,
    ultimo_anuncio: rec.ad_day || "",
    gratis: Math.max(0, FREE_TOTAL - rec.free_used),
    caduca: premium ? rec.sub.expiry : 0,
    mes: monthly,
    // Consultas gratis que quedan hoy en cada sitio, y de qué día se habla (UTC): la app sabe así, sin preguntar,
    // si le toca la oferta.
    hoy: { dia: dayOf(now), partida: Math.max(0, freeDaily(env) - dayUsed(rec, now, MODES.partida)), entrenamiento: Math.max(0, freeDaily(env) - dayUsed(rec, now, MODES.entrenamiento)) },
  };
}

// Gasta una explicación. Devuelve { ok, rec, from } o { ok: false, reason: "cupo" | "premium" | "hoy" }.
// `where`: { modo, prueba } de la petición. Sin «modo» (versiones de la app anteriores al 3 dic) todo sigue como
// antes: suscripción, recargas y el cupo de por vida. Con «modo», lo gratis va antes que lo pagado: la partida de
// prueba tira del cupo de por vida, y después cada sitio tiene su consulta del día; las recargas, lo último.
export function spend(rec, now, env, where = {}) {
  const r = { ...rec };
  const month = monthOf(now);
  if (r.month !== month) { r.month = month; r.used = 0; }
  const sub = Boolean(r.sub && r.sub.expiry > now);
  if (sub && r.used < monthlyFor(r, env)) { r.used += 1; return { ok: true, rec: r, from: "mes" }; }
  const mode = cleanMode(where?.modo);
  if (!mode) {
    if (r.extra > 0) { r.extra -= 1; return { ok: true, rec: r, from: "extra" }; }
    if (!sub && r.free_used < FREE_TOTAL) { r.free_used += 1; return { ok: true, rec: r, from: "gratis" }; }
    return { ok: false, reason: sub ? "cupo" : "premium" };
  }
  if (!sub && mode === "partida" && where?.prueba === true && r.free_used < FREE_TOTAL) { r.free_used += 1; return { ok: true, rec: r, from: "gratis" }; }
  const key = MODES[mode];
  const day = dayOf(now);
  if (r.day !== day) { r.day = day; r.day_game = 0; r.day_train = 0; }
  if ((Number(r[key]) || 0) < freeDaily(env)) { r[key] = (Number(r[key]) || 0) + 1; return { ok: true, rec: r, from: key }; }
  if (r.extra > 0) { r.extra -= 1; return { ok: true, rec: r, from: "extra" }; }
  if (where.question && r.ad_questions > 0) {
    r.ad_questions -= 1;
    return { ok: true, rec: r, from: "ad_question" };
  }
  return { ok: false, reason: sub ? "cupo" : "hoy" };
}

// Devuelve lo gastado si la explicación falló (no se cobra lo que no llega).
export function refund(rec, from, now) {
  const r = { ...rec };
  if (from === "mes" && r.month === monthOf(now) && r.used > 0) r.used -= 1;
  if (from === "ad_question") r.ad_questions = (r.ad_questions || 0) + 1;
  if (from === "extra") r.extra += 1;
  if (from === "gratis" && r.free_used > 0) r.free_used -= 1;
  if (Object.values(MODES).includes(from) && r.day === dayOf(now) && r[from] > 0) r[from] -= 1;
  return r;
}

// Durable Object: una instancia por cuenta (idFromName), y otra por compra («compra:<token>») para que una recarga
// no se cobre dos veces ni la usen dos cuentas.
export class Cuentas {
  constructor(state, env) {
    this.storage = state.storage;
    this.env = env;
  }

  async fetch(request) {
    const { op, now = Date.now(), ...arg } = await request.json();
    const rec = { ...emptyRecord(), ...((await this.storage.get("rec")) || {}) };
    const reply = (o) => new Response(JSON.stringify(o), { headers: { "content-type": "application/json" } });
    if (op === "announce") {
      const last = await this.storage.get("last");
      if (last && (last.id === arg.id || now-last.at < 60000)) return reply({ok:false});
      await this.storage.put("last",{id:arg.id,at:now});
      return reply({ok:true});
    }
    if (op === "meter") {
      const env = this.env || {};
      const limit = arg.key === "usd" ? Number(env.AI_USD_DAY ?? 5)*1e6 :
        arg.global ? Number((arg.key === "voice" ? env.VOICE_GLOBAL : env.ASSIST_GLOBAL) ?? 500) :
        status(rec, now, env).premium ? Number(env.ASSIST_PAID ?? 20) : Number(env.ASSIST_FREE ?? 5);
      return reply(await meter(this.storage, "meter:"+arg.key, arg.day, arg.delta, limit));
    }
    if (op === "estado") return reply({ rec, status: status(rec, now, this.env) });
    if (op === "reward_question") {
      // La fecha viene de la impresión firmada. Las entregas tardías o duplicadas no suman otro crédito.
      const day = dayOf(arg.earnedAt);
      if ((!rec.ad_day || rec.ad_day < day) && !(rec.ad_questions > 0)) {
        rec.ad_day = day;
        rec.ad_questions = 1;
        await this.storage.put("rec", rec);
      }
      return reply({ ok: true });
    }
    if (op === "gastar") {
      const s = spend(rec, now, this.env, { modo: arg.modo, prueba: arg.prueba, question: arg.question === true });
      if (s.ok) await this.storage.put("rec", s.rec);
      return reply(s.ok ? { ok: true, from: s.from, status: status(s.rec, now, this.env) } : { ok: false, reason: s.reason, status: status(rec, now, this.env) });
    }
    if (op === "devolver") {
      const r = refund(rec, arg.from, now);
      await this.storage.put("rec", r);
      return reply({ status: status(r, now, this.env) });
    }
    if (op === "suscripcion") {
      rec.sub = { token: arg.token, product: arg.product, expiry: Number(arg.expiry) || 0, checked: now };
      await this.storage.put("rec", rec);
      return reply({ status: status(rec, now, this.env) });
    }
    if (op === "recarga") {
      rec.extra += PACK_SIZE;
      await this.storage.put("rec", rec);
      return reply({ status: status(rec, now, this.env) });
    }
    // Registro de una compra: la primera cuenta que la reclama se la queda.
    if (op === "reclamar") {
      const owner = await this.storage.get("owner");
      if (owner && owner !== arg.account) return reply({ ok: false, owner });
      if (!owner) await this.storage.put("owner", arg.account);
      return reply({ ok: true, fresh: !owner });
    }
    return new Response("op?", { status: 400 });
  }
}

// --- Google Play (Android Publisher API) con la cuenta de servicio ---

const b64url = (buf) => btoa(String.fromCharCode(...new Uint8Array(buf))).replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/, "");
const b64urlText = (s) => b64url(new TextEncoder().encode(s));
let cachedToken = null;

export async function googleToken(env, scope="https://www.googleapis.com/auth/androidpublisher") {
  if (!env.GOOGLE_PLAY_SA) throw Object.assign(new Error("compras no configuradas en el servidor"), { status: 503 });
  if (cachedToken && cachedToken.scope === scope && cachedToken.until > Date.now() && cachedToken.sa === env.GOOGLE_PLAY_SA) return cachedToken.value;
  let sa;
  try {
    sa = JSON.parse(env.GOOGLE_PLAY_SA || "");
  } catch {
    throw Object.assign(new Error("compras no configuradas en el servidor"), { status: 503 });
  }
  const now = Math.floor(Date.now() / 1000);
  const aud = sa.token_uri || "https://oauth2.googleapis.com/token";
  const head = b64urlText(JSON.stringify({ alg: "RS256", typ: "JWT" }));
  const claims = b64urlText(JSON.stringify({ iss: sa.client_email, scope, aud, iat: now, exp: now + 3600 }));
  const pem = String(sa.private_key || "").replace(/-----[^-]+-----/g, "").replace(/\s+/g, "");
  const der = Uint8Array.from(atob(pem), (c) => c.charCodeAt(0));
  const key = await crypto.subtle.importKey("pkcs8", der, { name: "RSASSA-PKCS1-v1_5", hash: "SHA-256" }, false, ["sign"]);
  const sig = await crypto.subtle.sign("RSASSA-PKCS1-v1_5", key, new TextEncoder().encode(`${head}.${claims}`));
  const r = await fetch(aud, {
    method: "POST",
    headers: { "content-type": "application/x-www-form-urlencoded" },
    body: `grant_type=${encodeURIComponent("urn:ietf:params:oauth:grant-type:jwt-bearer")}&assertion=${head}.${claims}.${b64url(sig)}`,
  });
  const j = await r.json().catch(() => ({}));
  if (!r.ok || !j.access_token) throw Object.assign(new Error("Google no acepta la cuenta de servicio"), { status: 503 });
  cachedToken = { scope, value: j.access_token, until: Date.now() + 50 * 60 * 1000, sa: env.GOOGLE_PLAY_SA };
  return j.access_token;
}

async function play(env, path) {
  const pkg = env.PACKAGE_NAME || "com.pabloprieto.chessome";
  const r = await fetch(`https://androidpublisher.googleapis.com/androidpublisher/v3/applications/${pkg}/purchases/${path}`, {
    headers: { authorization: `Bearer ${await googleToken(env)}` },
  });
  const j = await r.json().catch(() => ({}));
  if (r.status === 404 || r.status === 400 || r.status === 410) throw Object.assign(new Error("compra no encontrada"), { status: 400 });
  if (!r.ok) throw Object.assign(new Error(`Google ${r.status}`), { status: 502 });
  return j;
}

// Suscripción (Tutor o Premium antiguo): activa (o en periodo de gracia), hasta cuándo y cuál es.
export async function checkSubscription(env, token) {
  const j = await play(env, `subscriptionsv2/tokens/${encodeURIComponent(token)}`);
  const items = Array.isArray(j.lineItems) ? j.lineItems : [];
  const mine = items.filter((i) => SUBS.includes(i.productId));
  const expiry = Math.max(0, ...mine.map((i) => Date.parse(i.expiryTime) || 0));
  const active = ["SUBSCRIPTION_STATE_ACTIVE", "SUBSCRIPTION_STATE_IN_GRACE_PERIOD"].includes(j.subscriptionState);
  const product = mine.some((i) => i.productId === PRODUCTS.sub) ? PRODUCTS.sub : PRODUCTS.legacy;
  return { valid: mine.length > 0, active, expiry: active ? expiry : 0, product };
}

// Recarga: comprada (purchaseState 0).
export async function checkPack(env, token) {
  const j = await play(env, `products/${PRODUCTS.pack}/tokens/${encodeURIComponent(token)}`);
  return { valid: j.purchaseState === 0 };
}

// --- Rutas ---

const obj = (env, name) => env.CUENTAS.get(env.CUENTAS.idFromName(name));
export async function call(env, name, body) {
  const r = await obj(env, name).fetch("https://cuentas/", { method: "POST", body: JSON.stringify(body) });
  return r.json();
}

// /premium/estado, /premium/alta (suscripción), /premium/recarga. Si la suscripción guardada ya pasó de fecha, se
// vuelve a mirar en Google (se renueva sola cada mes).
export async function premiumRoute(path, input, env) {
  const account = cleanAccount(input?.cuenta);
  if (!account) throw Object.assign(new Error("cuenta no válida"), { status: 400 });
  if (path === "/premium/estado" && isTester(env, account)) return testerStatus(Date.now());
  if (!env.CUENTAS) throw Object.assign(new Error("cuentas no configuradas"), { status: 503 });
  if (path === "/premium/estado") {
    const { rec, status: st } = await call(env, account, { op: "estado" });
    if (rec.sub && !st.premium && rec.sub.token && env.GOOGLE_PLAY_SA && Date.now() - (rec.sub.checked || 0) > 60 * 60 * 1000) {
      try {
        const s = await checkSubscription(env, rec.sub.token);
        return (await call(env, account, { op: "suscripcion", token: rec.sub.token, product: s.valid ? s.product : rec.sub.product, expiry: s.expiry })).status;
      } catch {
        // Sin respuesta de Google: vale lo guardado.
      }
    }
    return st;
  }
  const token = cleanToken(input?.token);
  if (!token) throw Object.assign(new Error("compra no válida"), { status: 400 });
  if (path === "/premium/alta") {
    const s = await checkSubscription(env, token);
    if (!s.valid) throw Object.assign(new Error("no es una suscripción de A Chess Way"), { status: 400 });
    return (await call(env, account, { op: "suscripcion", token, product: s.product, expiry: s.expiry })).status;
  }
  if (path === "/premium/recarga") {
    const s = await checkPack(env, token);
    if (!s.valid) throw Object.assign(new Error("recarga no pagada"), { status: 400 });
    const claim = await call(env, `compra:${token}`, { op: "reclamar", account });
    if (!claim.ok) throw Object.assign(new Error("esa recarga ya es de otra cuenta"), { status: 409 });
    if (!claim.fresh) return (await call(env, account, { op: "estado" })).status;
    return (await call(env, account, { op: "recarga" })).status;
  }
  throw Object.assign(new Error("no existe"), { status: 404 });
}

// Para /tutor/leccion y /tutor/pregunta: gasta una (o dice por qué no) y, si la explicación falla, la devuelve.
// Sin cuenta (versiones de la app anteriores al cupo) se deja pasar mientras REQUIRE_ACCOUNT no sea "1".
export async function withQuota(input, env, run) {
  const account = cleanAccount(input?.cuenta);
  if (isTester(env, account)) return { ...logUsage(await run(), input?._ruta), cupo: testerStatus(Date.now()) };
  if (!account || !env.CUENTAS) {
    if (env.REQUIRE_ACCOUNT === "1") throw Object.assign(new Error("actualiza la app"), { status: 426 });
    return logUsage(await run(), input?._ruta);
  }
  const s = await call(env, account, { op: "gastar", modo: cleanMode(input?.modo), prueba: input?.prueba === true, question: input?._ruta === "/tutor/pregunta" });
  if (!s.ok) throw Object.assign(new Error(s.reason === "cupo" ? "cupo agotado" : s.reason === "hoy" ? "consulta gratis de hoy gastada" : "hace falta premium"), { status: 402, detail: { motivo: s.reason, cupo: s.status } });
  try {
    const out = logUsage(await run(), input?._ruta);
    return { ...out, cupo: s.status };
  } catch (e) {
    await call(env, account, { op: "devolver", from: s.from }).catch(() => {});
    throw e;
  }
}

// Coste real de cada explicación (Pablo, 2 dic: «calcular el coste medio de cada explicación»): cada lección o
// pregunta deja en el registro de Cloudflare (Workers Logs, [observability] en wrangler.toml) una línea
// {"evento":"uso_ia", ruta, modelo, entrada, salida, cache_lectura, cache_escritura, llamadas} con los tokens de todas
// las llamadas a la API. No lleva la cuenta ni el texto. «_uso» no llega a la app.
export function logUsage(out, ruta) {
  if (!out || typeof out !== "object" || !out._uso) return out;
  const { _uso, ...rest } = out;
  console.log(JSON.stringify({ evento: "uso_ia", ruta: ruta || "", ..._uso }));
  return rest;
}

// Suma el «usage» de una respuesta de la API a lo acumulado de una explicación.
export function addUsage(acc, model, usage) {
  const a = acc || { modelo: model, entrada: 0, salida: 0, cache_lectura: 0, cache_escritura: 0, llamadas: 0 };
  const u = usage || {};
  a.entrada += Number(u.input_tokens) || 0;
  a.salida += Number(u.output_tokens) || 0;
  a.cache_lectura += Number(u.cache_read_input_tokens) || 0;
  a.cache_escritura += Number(u.cache_creation_input_tokens) || 0;
  a.llamadas += 1;
  return a;
}
