import { call, cleanAccount, dayOf } from "./cuentas.js";

const denied = motivo => Object.assign(new Error(motivo), {status: 429, detail: {motivo}});

// Cuentas serializa las reservas con las puertas de E/S del Durable Object.
// Una sola clave por contador, también después del cambio de día UTC.
export async function meter(storage, key, day, delta, limit) {
  const prev = await storage.get(key);
  if (prev && prev.day > day) return {ok:false};
  const used = prev?.day === day ? prev.used : 0;
  if (delta < 0 && prev?.day !== day) return {ok:true};
  const next = Math.max(0, used + delta);
  if (!Number.isFinite(limit) || !Number.isFinite(next) || (delta > 0 && next > limit)) return {ok:false};
  await storage.put(key, {day, used:next});
  return {ok:true, remaining:limit-next};
}

export async function limited(env, input, ip, kind, run) {
  const account = cleanAccount(input?.cuenta);
  // Versiones antiguas sin identificador. No guardar la IP.
  const key = account || "legacy:" + Array.from(new Uint8Array(await crypto.subtle.digest("SHA-256", new TextEncoder().encode(ip)))).join("-");
  const day = dayOf(Date.now());
  const take = (id,delta) => call(env,id,{op:"meter",key:kind,day,delta,global:id==="global:requests"});
  const personal = await take(key,1);
  if (!personal.ok) throw denied(kind);
  let global;
  try {
    global = await take("global:requests",1);
    if (!global.ok) throw denied("global");
    return {...await run(), restantes:personal.remaining};
  } catch (e) {
    await take(key,-1);
    if (global?.ok) await take("global:requests",-1);
    throw e;
  }
}

// Microdólares. Reservar por intento (incluidas las herramientas y los reintentos
// del tutor). Si se pierde la respuesta mantenemos la reserva por prudencia.
export async function paid(env, body, init) {
  const send = () => fetch("https://api.anthropic.com/v1/messages",init);
  if (env.AI_USD_DAY == null && !env.CUENTAS) return send(); // pruebas sin bindings
  const day = dayOf(Date.now());
  const adjust = delta => call(env,"global:usd",{op:"meter",key:"usd",day,delta});
  const bytes = new TextEncoder().encode(init.body).length;
  const haiku = body.model === "claude-haiku-5-5";
  const price = (i,o) => Math.ceil((haiku ? (i > 100000 ? 0.5 : 0.1) : 2) * (i + 5*o));
  const reserve = price(bytes+4096, body.max_tokens);
  if (!(await adjust(reserve)).ok) throw denied("presupuesto");
  const response = await send();
  const usage = response.ok ? (await response.clone().json()).usage : null;
  const cost = Number.isFinite(usage?.input_tokens) && Number.isFinite(usage?.output_tokens)
    ? price(usage.input_tokens,usage.output_tokens) : response.status >= 400 && response.status < 500 ? 0 : reserve;
  await adjust(cost-reserve);
  return response;
}
