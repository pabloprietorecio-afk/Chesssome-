import { cleanupChat } from "./chat-cleanup.js";
import { ratingRoute } from "./rating.js";
export { OnlineRatings } from "./rating.js";
import { announce } from "./rivals.js";
import { paid, limited } from "./limits.js";
// Profesor IA de A Chess Way (docs/profesor-ia.md).
// POST /profesor  {"facts": {...}}  →  {"content": [{"type": "text", "text": "..."}]}
// La app manda solo los hechos comprobados de un error; el prompt se construye aquí, así nadie puede usar este
// servidor (ni la clave) para pedirle a Claude otra cosa que explicar un error de ajedrez.

import { judge, lesson, answerQuestion } from "./tutor.js";
import { rewardCallback } from "./reward.js";
import { assist, analysisDelegation } from "./assistant.js";
import { transcribe } from "./voice.js";
import { noCredit, noCreditError } from "./credit.js";
import { premiumRoute, withQuota } from "./cuentas.js";
export { Cuentas } from "./cuentas.js";

export const KINDS = {
  missed_mate: "tenía jaque mate en una jugada y no lo dio",
  allowed_mate: "su jugada permite al rival dar jaque mate en una",
  hang: "su jugada deja material a tiro: el rival puede capturar y ganarlo",
  missed_capture: "podía capturar una pieza mal defendida y ganar material, y no lo hizo",
  inaccuracy: "su jugada es imprecisa: había otra claramente mejor",
  mistake: "su jugada es un error: según el análisis de la app pierde ventaja o material",
  blunder: "su jugada es un error grave: según el análisis de la app pierde mucho material o permite un mate",
};

export const LANGUAGES = {
  es: "Español", en: "English", pt: "Português", fr: "Français", de: "Deutsch", it: "Italiano",
  ru: "Русский", hi: "हिन्दी", id: "Bahasa Indonesia", tr: "Türkçe", ar: "العربية", ja: "日本語", zh: "中文",
};

const FEN = /^[pnbrqkPNBRQK1-8]+(\/[pnbrqkPNBRQK1-8]+){7} [wb] (-|[KQkq]{1,4}) (-|[a-h][36]) \d{1,3} \d{1,4}$/;
const SAN = /^[KQRBNDTACRSPFLa-hO0x1-8=+#-]{1,10}$/u;

// Hechos válidos o null.
export function cleanFacts(f) {
  if (!f || typeof f !== "object") return null;
  const fen = String(f.fen ?? "");
  const kind = String(f.kind ?? "");
  const played = String(f.played ?? "");
  const better = String(f.better ?? "");
  const verified = String(f.verified ?? "");
  const rating = Number(f.rating ?? 0);
  const language = String(f.language ?? "es");
  if (!FEN.test(fen) || !(kind in KINDS)) return null;
  if (!SAN.test(played) || (better !== "" && !SAN.test(better))) return null;
  if (verified.length < 10 || verified.length > 600) return null;
  if (!Number.isFinite(rating) || rating < 0 || rating > 3500) return null;
  return { fen, kind, played, better, verified, rating: Math.round(rating), language: language in LANGUAGES ? language : "es" };
}

export function levelWords(r) {
  if (r <= 0) return "nivel desconocido: trátalo como principiante";
  if (r < 1000) return `principiante (unos ${r} puntos)`;
  if (r < 1500) return `aficionado (unos ${r} puntos)`;
  if (r < 1900) return `jugador de club (unos ${r} puntos)`;
  return `jugador fuerte (unos ${r} puntos)`;
}

// Igual que CoachAI.build_body en la app (godot/core/coach_ai.gd).
export function buildBody(f, model, maxTokens) {
  const system = [
    "Eres el profesor de ajedrez de la app A Chess Way. Tu alumno juega una partida contra la app y acaba de cometer un error.",
    "Tu trabajo es explicárselo como un buen profesor: claro, cercano y breve, sin regañar.",
    "Reglas estrictas:",
    "- Usa SOLO los hechos que te doy. Están comprobados en el tablero. No calcules jugadas ni evalúes la posición por tu cuenta.",
    "- No nombres ninguna casilla ni jugada que no aparezca en los hechos.",
    "- Como mucho 3 frases. Termina con un consejo práctico para la próxima jugada.",
    "- Adapta el vocabulario al nivel del alumno.",
    `- Escribe en ${LANGUAGES[f.language]}, con la notación de ajedrez de ese idioma. Sin markdown, sin listas, sin emojis.`,
  ].join("\n");
  const user = [
    `Nivel del alumno: ${levelWords(f.rating)}.`,
    `Posición antes de su jugada (FEN): ${f.fen}`,
    `Jugada del alumno: ${f.played}`,
    `Qué ha pasado: ${KINDS[f.kind]}.`,
    `Jugada mejor (comprobada): ${f.better || "no indicada"}`,
    `Explicación comprobada (redáctala con tus palabras, sin añadir nada): ${f.verified}`,
  ].join("\n");
  return { model, max_tokens: maxTokens, system, messages: [{ role: "user", content: user }] };
}

const json = (obj, status = 200) =>
  new Response(JSON.stringify(obj), { status, headers: { "content-type": "application/json; charset=utf-8" } });

// Rutas: /profesor (redactar un error ya comprobado por la app), /tutor (Stockfish valora la jugada) y
// /tutor/leccion (Claude la explica jugada a jugada) y /tutor/pregunta (preguntas libres del alumno). Cada una con su límite por IP.
const ROUTES = { "/rating": "RATING_IP", "/rival": "PER_IP", "/profesor": "PER_IP", "/tutor": "TUTOR_IP", "/tutor/leccion": "PER_IP", "/tutor/pregunta": "PER_IP", "/asistente": "ASSIST_IP", "/voz": "ASSIST_IP", "/premium/estado": "ASSIST_IP", "/premium/alta": "ASSIST_IP", "/premium/recarga": "ASSIST_IP" };

export default {
  async scheduled(_event, env, ctx) {
    ctx.waitUntil(cleanupChat(env).then(result => console.log("chat_cleanup", result)));
  },
  async fetch(request, env, ctx) {
    const url = new URL(request.url);
    if (url.pathname === "/admob/reward" && request.method === "GET") return rewardCallback(url, env);
    if (!(url.pathname in ROUTES)) return json({ error: "no existe" }, 404);
    // Mientras el alumno juega con el tutor, el Stockfish propio (worker/motor) se mantiene encendido: así una
    // pregunta no espera a que arranque. Se apaga solo tras 3 minutos sin consultas.
    if (url.pathname === "/tutor" && env.MOTOR && ctx?.waitUntil) ctx.waitUntil(env.MOTOR.fetch("https://motor/ping").catch(() => {}));
    if (request.method !== "POST") return json({ error: "solo POST" }, 405);
    const limiter = env[ROUTES[url.pathname]];
    if (limiter) {
      const ip = request.headers.get("cf-connecting-ip") || "?";
      const { success } = await limiter.limit({ key: ip });
      if (!success) return json({ error: "demasiadas peticiones" }, 429);
    }
    // El dictado trae audio (WAV de 16 kHz, unos 12 s como mucho); lo demás, poco texto.
    // La pregunta sobre un problema lleva más cosas (la variante en pantalla, lo que la app ya explicó, el hilo), y
    // en japonés o hindi cada letra son tres bytes.
    const maxBytes = url.pathname === "/voz" ? 1_600_000 : url.pathname === "/tutor/pregunta" ? 24000 : 10000;
    if (Number(request.headers.get("content-length") || 0) > maxBytes) return json({ error: "demasiado grande" }, 413);
    let body;
    try {
      body = await request.json();
    } catch {
      return json({ error: "json no válido" }, 400);
    }
    if (new TextEncoder().encode(JSON.stringify(body)).length > maxBytes) return json({error:"demasiado grande"},413);
    if (url.pathname !== "/profesor") {
      try {
        if (url.pathname === "/rival") return json(await announce(body,env));
        if (url.pathname === "/rating") return json(await ratingRoute(body,env));
        if (url.pathname === "/asistente") {
          // Una delegación no llama al modelo del asistente: el tutor aplica su propio cupo al responder.
          // Conserva el límite por IP de esta ruta, pero no descuenta dos consultas por una pregunta.
          const text = String(body?.text ?? "").trim();
          const delegated = text.length >= 2 ? analysisDelegation(text, body?.state) : null;
          if (delegated) return json(delegated);
          return json(await limited(env, body, request.headers.get("cf-connecting-ip") || "?", "assistant", () => assist(body, env)));
        }
        if (url.pathname === "/voz") return json(await limited(env, body, request.headers.get("cf-connecting-ip") || "?", "voice", () => transcribe(body, env)));
        if (url.pathname === "/tutor") return json(await judge(body, env, url.searchParams.get("debug") === "1"));
        if (url.pathname.startsWith("/premium/")) return json(await premiumRoute(url.pathname, body, env));
        // Las explicaciones gastan cupo (cuentas.js); si fallan, se devuelve.
        return json(await withQuota({ ...body, _ruta: url.pathname }, env, () => (url.pathname === "/tutor/pregunta" ? answerQuestion(body, env) : lesson(body, env))));
      } catch (e) {
        // Diagnóstico sin preguntas, posiciones, cuentas ni texto de la respuesta.
        if (url.pathname === "/asistente" || url.pathname === "/tutor/pregunta") {
          console.warn(JSON.stringify({ evento: "fallo_consulta_ia", ruta: url.pathname, status: e?.status || 502,
            tipo: e?.name || "Error", motivo: ["assistant", "global", "presupuesto", "premium", "cupo", "hoy"].includes(e?.detail?.motivo) ? e.detail.motivo : undefined }));
        }
        return json({ error: String(e?.message || e), ...(e?.detail ? { detail: e.detail } : {}) }, e?.status || 502);
      }
    }
    const facts = cleanFacts(body?.facts);
    if (!facts) return json({ error: "hechos no válidos" }, 400);
    if (!env.ANTHROPIC_API_KEY) return json({ error: "falta la clave en el servidor" }, 500);
    // Sin razonamiento previo (cuesta tokens y tiempo, y aquí solo hay que redactar). Si el modelo no admite
    // desactivarlo, se repite con margen para que piense y aun así escriba.
    const base = buildBody(facts, env.MODEL || "claude-haiku-5-5", Number(env.MAX_TOKENS || 220));
    const ask = (body) => paid(env, body, {
      method: "POST",
      headers: { "content-type": "application/json", "anthropic-version": "2023-06-01", "x-api-key": env.ANTHROPIC_API_KEY },
      body: JSON.stringify(body),
    });
    try {
      let r = await ask({ ...base, thinking: { type: "disabled" } });
      if (r.status === 400 && !(await noCredit(r))) r = await ask({ ...base, max_tokens: Number(env.MAX_TOKENS_THINKING || 1500) });
      if (!r.ok) return (await noCredit(r)) ? json({ error: "tutor no disponible (sin saldo)" }, 503) : json({ error: `api ${r.status}` }, 502);
      const data = await r.json();
      const text = (data.content || []).filter((c) => c.type === "text").map((c) => c.text).join("").trim();
      // Sin texto: datos para diagnosticar (sin la clave ni el prompt).
      if (!text) return json({ content: [{ type: "text", text: "" }], stop_reason: data.stop_reason ?? null, model: data.model ?? null, types: (data.content || []).map((c) => c.type), usage: data.usage ?? null });
      return json({ content: [{ type: "text", text }] });
    } catch (e) { return json({error:"IA no disponible"}, e.status || 502); }
  },
};
