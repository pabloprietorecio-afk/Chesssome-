import { paid } from "./limits.js";
// Asistente de A Chess Way (/asistente): el jugador pide cosas con sus palabras («empieza una partida en nivel
// medio», «pon el tablero de mármol», «peón de rey dos pasos») y Claude elige acciones de una lista fija. La app
// las ejecuta (y las comprueba); aquí solo se validan su forma y sus valores. Petición de Pablo (21 nov).
import { noCredit, noCreditError } from "./credit.js";

const LEVELS = ["muy fácil", "fácil", "medio", "difícil", "muy difícil", "experto"];
const RHYTHMS = ["sin reloj", "3+2", "5+0", "10+0", "15+10", "30+0", "90+30"];
const SCREENS = ["inicio", "opciones", "jugar", "online", "mis_partidas", "entrenar", "aprender", "mi_nivel", "finales_campeones", "como_se_usa", "licencias", "reto_del_dia", "test_nivel", "repasar_fallos", "mi_icono", "idioma", "avisos", "campeonatos", "premium", "bloqueados", "normas", "copia", "importar", "otro_ritmo", "ultima"];
const THEMES = ["mi_nivel", "doble", "linea", "defensor", "mate", "peon", "caza", "otros"];
const SWITCHES = ["sonido", "contorno", "seguir_movil", "fijar_giro", "pista_gestos", "tutor", "pulsar_reloj", "aviso_reloj", "voz_tutor"];
const UCI = /^[a-h][1-8][a-h][1-8][qrbn]?$/;

const tool = (name, description, properties, required = []) => ({ name, description, input_schema: { type: "object", properties, required } });

const hour = {type:"integer", minimum:0, maximum:23};
const rhythm = {type:"string", description:"Minutos+incremento, p.ej. 0+0 sin reloj, 5+3, 10+5, 15+10, 20+0, 30+0."};
const extra = [
  tool("avisos_online","Activar, ajustar o desactivar las alertas de rivales. Solo por petición explícita. Conserva campos omitidos. start y end son horas locales de recepción (iguales: todo el día).",{
    activo:{type:"boolean"},mode:{type:"integer",enum:[0,1,2],description:"0 ambas, 1 clásica, 2 War Chess"},
    rhythm:{...rhythm,description:rhythm.description+" Vacío para cualquiera."},start:hour,end:hour,
    hours:{type:"integer",enum:[0,1,24],description:"Duración en horas, 0 siempre."},gap:{type:"integer",enum:[-1,0,5,15,60],description:"-1 inteligente, 0 todas, o minutos entre avisos. Omite si no se solicita cambiar la frecuencia."}
  },["activo"]),
  tool("estado_avisos","Consulta el estado de los avisos de rivales",{}),
  tool("buscar_online","Buscar una partida con una persona ahora, solo si pide jugar, nunca para consultar disponibilidad.",{ritmo:rhythm,war_chess:{type:"boolean"}},["ritmo"]),
  tool("recordatorio","Recordatorio diario del reto, hora local.",{activo:{type:"boolean"},hora:hour,minuto:{type:"integer",minimum:0,maximum:59}},["activo"]),
  tool("presentacion","Pantalla de inicio e introducción.",{inicio:{type:"string",enum:["lista","rejilla"]},intro:{type:"string",enum:["always","once","never"]}}),
  tool("historial","Estadísticas e historial por resultado.",{resultado:{type:"string",enum:["","ganadas","perdidas","tablas"]}},["resultado"]),
  tool("campeonato","Abrir la sala de un torneo.",{sala:{type:"string",enum:["escuela","centro_civico","club","casino","palacio","hotel"]}},["sala"]),
  tool("rendirse","Abrir la confirmación de rendición, solo a petición explícita.",{}),
];

export const TOOLS = [
  ...extra,
  tool("empezar_partida", "Empieza una partida contra la app.", {
    nivel: { type: "string", enum: LEVELS, description: "Nivel del rival. «Intermedio» = medio; «principiante» = muy fácil; «experto» = Stockfish (subniveles 1–3 con Elo 2100, 2400 y 2700; el 4, sin límite)." },
    subnivel: { type: "integer", description: "Escalón dentro del nivel (1 = el más fácil). Opcional." },
    color: { type: "string", enum: ["blancas", "negras", "azar"] },
    ritmo: { type: "string", enum: RHYTHMS },
    war_chess: { type: "boolean", description: "Variante War Chess de la app (piezas con armadura)." },
  }, ["nivel"]),
  tool("mover", "Juega una jugada en la partida en curso. Solo si le toca al jugador. Elige una de las jugadas legales que te doy (en UCI).", {
    uci: { type: "string", description: "La jugada en UCI, p. ej. e2e4. Tiene que estar en la lista de jugadas legales." },
  }, ["uci"]),
  tool("cambiar_piezas", "Cambia el juego de piezas.", { piezas: { type: "string", enum: ["figuras", "fichas", "simple"], description: "figuras = piezas 3D clásicas (lo que la gente llama «piezas 3D», «fichas 3D», «piezas de verdad»); fichas = discos planos con el icono; simple = tablero plano desde arriba." } }, ["piezas"]),
  tool("cambiar_material", "Cambia el material del tablero y de las piezas.", { material: { type: "string", enum: ["madera", "mármol", "metal", "ilustrado"] } }, ["material"]),
  tool("inclinar_tablero", "Cambia la inclinación de la vista: ángulo de la cámara sobre el tablero. 90 = desde arriba (en picado); 64 = la vista normal; 36 = lo más tumbado posible.", { grados: { type: "number" } }, ["grados"]),
  tool("cambiar_tema", "Tema claro u oscuro.", { tema: { type: "string", enum: ["claro", "oscuro"] } }, ["tema"]),
  tool("animaciones", "Cuánto se animan las piezas.", { modo: { type: "string", enum: ["completas", "rápidas", "mínimas", "sin"] } }, ["modo"]),
  tool("ajuste", "Enciende o apaga un ajuste.", { nombre: { type: "string", enum: SWITCHES }, activo: { type: "boolean" } }, ["nombre", "activo"]),
  tool("cambiar_idioma", "Cambia el idioma de la app.", { idioma: { type: "string", enum: ["es", "en", "fr", "it", "pt", "de", "ru", "ja", "hi", "id"] } }, ["idioma"]),
  tool("abrir", "Abre una pantalla de la app (ver «Qué hay en la app» para lo que tiene cada una).", { pantalla: { type: "string", enum: SCREENS } }, ["pantalla"]),
  tool("entrenar", "Empieza a resolver problemas de táctica: a tu nivel o de un tema.", {
    tema: { type: "string", enum: THEMES, description: "mi_nivel = problemas a su nivel (lo normal); doble = ataques dobles y descubiertas; linea = clavadas y enfiladas; defensor = desviar, atraer y quitar defensas; mate = mates; peon = peones y coronación; caza = piezas sin defensa o atrapadas; otros." },
  }, ["tema"]),
  tool("ver_partidas_online", "Mira cuánta gente está esperando rival online ahora mismo, por ritmo, y se lo enseña al jugador.", {}),
  tool("accion_partida", "Botones de la partida en curso.", { accion: { type: "string", enum: ["pista", "deshacer", "explicamelo"] } }, ["accion"]),
  tool("preguntar_tutor", "Pasa al tutor una pregunta de ajedrez sobre la partida, o sobre el problema del entrenamiento que el jugador tiene delante (el tutor la analiza con Stockfish y la contesta).", { pregunta: { type: "string" } }, ["pregunta"]),
];

// Lo único que se le enseña al jugador: el modelo debe usar herramientas siempre (tool_choice «any»), y el texto
// suelto que escriba (a veces su razonamiento, en inglés) se descarta (Pablo, 23 nov).
export const REPLY = tool("responder", "Lo que se le dice al jugador, en su idioma: una o dos frases. Úsalo solo si no hay nada que hacer con las otras herramientas, si no se puede hacer lo que pide (y qué puede hacer él) o si te ha preguntado algo. Si ya haces una acción, no hace falta confirmarla.", { texto: { type: "string" } }, ["texto"]);

const ENUMS = {};
for (const t of TOOLS) for (const [k, v] of Object.entries(t.input_schema.properties)) if (v.enum) ENUMS[`${t.name}.${k}`] = v.enum;

// Una acción válida (nombre conocido, valores dentro de lo permitido) o null.
export function cleanAction(name, input, state) {
  const t = TOOLS.find((x) => x.name === name);
  if (!t || !input || typeof input !== "object") return null;
  const out = {};
  for (const [k, spec] of Object.entries(t.input_schema.properties)) {
    if (!(k in input)) continue;
    let v = input[k];
    if (spec.enum && !spec.enum.includes(v)) return null;
    if (spec.type === "number" || spec.type === "integer") {
      v = Number(v);
      if (!Number.isFinite(v) || (spec.type === "integer" && !Number.isInteger(v)) || v < spec.minimum || v > spec.maximum) return null;
    }
    if (spec.type === "boolean" && typeof v !== "boolean") return null;
    if (spec.type === "string" && typeof v !== "string") return null;
    out[k] = v;
  }
  for (const r of t.input_schema.required || []) if (!(r in out)) return null;
  if (name === "avisos_online" || name === "buscar_online") {
    if (out.gap === -1 && !state?.smart_alerts) return null;
    const r = out.rhythm ?? out.ritmo;
    if (r && !/^(?:0\+0|(?:[1-9]\d?|1[0-7]\d|180)\+(?:[0-9]|[1-5]\d|60))$/.test(r)) return null;
    if (name === "buscar_online" && !r) return null;
  }
  if (state?.partida?.online && ["mover","accion_partida","preguntar_tutor"].includes(name)) return null;
  if (name === "mover") {
    const legal = Array.isArray(state?.legal) ? state.legal.map(String) : [];
    if (!UCI.test(out.uci) || !legal.some((l) => l.endsWith("=" + out.uci))) return null;
  }
  if (name === "preguntar_tutor") out.pregunta = out.pregunta.slice(0, 400);
  return { name, input: out };
}

export function assistantPrompt(text, state, language) {
  const s = state && typeof state === "object" ? state : {};
  const system = [
    "Eres el asistente de A Chess Way, una app de ajedrez para móvil. El jugador te pide cosas con sus palabras (escritas o dictadas por voz, con posibles faltas) y tú las haces usando las herramientas, que son acciones de la app.",
    "Reglas:",
    "- Si la app tiene acciones_v2 puedes usar todas las herramientas. En clientes antiguos no ofrezcas avisos, torneos, presentación, recordatorios ni gestión del historial. Nunca simules que has realizado una acción. Si pide ver rivales usa ver_partidas_online. Las horas de silencio se expresan como ventana de recepción inversa. Una petición de rendición solo abre la confirmación.",
    "- Responde siempre con herramientas. Si lo que pide se puede hacer, usa las acciones directamente (varias si hace falta, en orden) y nada más: la app ya enseña el cambio.",
    "- Para decirle algo al jugador usa «responder» (nunca texto suelto, que no le llega). No le cuentes tu razonamiento ni cómo has decidido. Si la petición es ambigua pero hay una opción razonable, hazla sin explicar.",
    "- Si no se puede, dilo con «responder», con amabilidad, en una o dos frases, y sugiere lo más parecido que sí se puede y cómo hacerlo (qué tocar en la app).",
    "- El texto suele venir del dictado por voz, que no sabe de ajedrez: «al fin» es «alfil», «peor» puede ser «peón», «reina» es la dama, «ce», «de», «e»… son columnas (c, d, e), y los números pueden venir en letra. Interprétalo siempre en clave de ajedrez.",
    "- Para mover: el jugador puede decir la jugada en notación («e4», «Cf3») o con palabras («peón de rey dos pasos», «enroque corto», «la dama come el alfil»). Elige la jugada de la lista de jugadas legales que te doy; si no está claro cuál es o no es legal, pregunta o explica por qué no se puede, sin mover.",
    "- No inventes funciones que la app no tiene. Si pide algo peligroso o irreversible (borrar el progreso, rendirse), explica cómo hacerlo él mismo y no lo hagas.",
    "- Las preguntas de ajedrez sobre la partida o sobre el problema que está resolviendo (por qué una jugada es mala, qué planea el rival, por qué se entrega una pieza) van al tutor con «preguntar_tutor».",
    `- Contesta en el idioma ${language}. Sin markdown ni emojis.`,
    "",
    "Qué hay en la app (pantallas y qué hacer en cada una; úsalo para proponer y hacer cosas):",
    "- inicio: saludo con el nivel de táctica, la racha de días y el Elo de juego; tarjetas a Reto del día, Entrenar (o el test de nivel si no lo ha hecho), Jugar una partida, Partida online, Aprende desde cero y Mi nivel y mi plan.",
    "- reto_del_dia: el objetivo de cada día (tres pasos: problemas, una partida, repasar…); cumplirlo mantiene la racha de días.",
    "- test_nivel: unos problemas para medir su nivel de táctica (si aún no lo ha hecho, o para repetirlo).",
    "- entrenar (pantalla): el camino de niveles de táctica 0–10, «Repasar mis fallos», «Finales de campeones» y los temas. Para ponerse a resolver directamente, usa la herramienta «entrenar».",
    "- repasar_fallos: vuelve a los problemas que falló.",
    "- finales_campeones: momentos de partidas famosas con vídeo; el jugador elige qué jugaría.",
    "- aprender: el curso «Aprende desde cero» (cómo se mueve cada pieza, jaque, enroque…), lección a lección.",
    "- jugar: partidas contra la app: niveles muy fácil (1–3), fácil (1–3), medio (1–3), difícil (1–2), muy difícil (único): 12 niveles propios, con su Elo; y «experto» (Stockfish dentro del móvil, Elo 2100, 2400, 2700 o sin límite; no en War Chess). Con o sin reloj, blancas, negras o al azar, y la variante War Chess (piezas con blindaje). Sin reloj hay deshacer, pista y el tutor IA; con reloj, no. Mejor usar «empezar_partida» si ya sabe qué quiere.",
    "- El antiguo Fácil 4 se ha unificado con Medio 1. Si lo pide para una partida nueva, usa «empezar_partida» con nivel «medio» y subnivel 1. Las partidas antiguas conservan el nombre Fácil 4 en el historial.",
    "- online: partidas contra personas por ritmos (sin reloj, 5+3, 10+5, 15+10, 20+0, 30+0…); se espera rival en un ritmo. Sin tutor ni pistas.",
    "- mis_partidas: el historial, con el análisis jugada a jugada de cada partida (con Stockfish si está en el móvil) y el nivel de juego.",
    "- mi_nivel: «Mi nivel y mi plan»: nivel de táctica, en qué falla por temas y qué le toca practicar; también su Elo de juego.",
    "- mi_icono: elegir el icono o foto del avatar.",
    "- opciones: piezas (figuras 3D, fichas, simple), material (madera, mármol, metal, ilustrado), tema claro/oscuro, inclinación del tablero, animaciones, sonido, idioma, tutor IA y otros ajustes; también «Cómo se usa» y las licencias.",
    "- El tutor IA (en partidas sin reloj contra la app): marca cada jugada (mejor, buena, imprecisión, error, error grave, oportunidad perdida), «Explícamelo» la enseña en el tablero, «Prueba otra vez» deja repetir una jugada mala y se le pueden hacer preguntas. También contesta preguntas mientras se resuelve un problema del entrenamiento (sin decir la solución antes de que se resuelva). Sin suscripción: 5 partidas gratis con el tutor y, después, una explicación o pregunta gratis al día en las partidas; en el entrenamiento, una pregunta gratis al día. Para más, la suscripción Tutor IA (el rival «experto», los campeonatos desde la tercera ronda y el gran hotel vienen con el «Juego completo», de pago único).",
    "Si lo que pide existe con otro nombre (p. ej. «el desafío de hoy» = reto_del_dia, «ejercicios» o «puzzles» = entrenar, «ver mis errores» = repasar_fallos), hazlo. Antes de decir que algo no existe, repasa esta lista. Usa el «perfil» del estado (nivel, Elo, reto de hoy, racha, si hay Stockfish) para recomendar con datos: p. ej. si el reto de hoy está a medias, dile cuánto le falta.",
  ].join("\n");
  const lines = [`Estado de la app ahora: ${JSON.stringify({ ...s, legal: undefined })}`];
  if (Array.isArray(s.legal) && s.legal.length) lines.push(`Jugadas legales del jugador ahora (notación=UCI): ${s.legal.slice(0, 120).join(", ")}`);
  lines.push("", `Lo que pide el jugador: «${String(text).slice(0, 400)}»`);
  return { system, user: lines.join("\n") };
}

// Con acciones hechas, el texto solo vale si es una frase corta de confirmación: un texto largo suele ser el
// razonamiento del modelo en voz alta (Pablo, 23 nov: «que haga el cambio y ya está»), y no se enseña.
export function trimSay(say, acted) {
  const s = String(say || "").trim();
  if (!acted) return s;
  return s.length > 120 ? "" : s;
}

// Pregunta de ajedrez en el análisis postpartida (Pablo, 24 dic: «¿Cómo continuarías en esta
// posición? El alfil blanco se come el peón negro en D5» acabó en error genérico): no hace falta
// que Haiku decida, va directa al tutor con el FEN visible. Sin llamada al modelo no hay respuesta
// vacía ni 502 transitorio en este salto, y el tutor ya contesta con Stockfish sobre esa posición.
// Las órdenes sin pregunta («pon el tablero de mármol») siguen pasando por el modelo.
const CHESS_QUESTION = /[?¿]|\b(posición|posicion|jugada|alfil|peón|peon|caballo|torre|dama|rey|mate|jaque|continuar|qué pasaría|que pasaria|por qué|por que)\b/iu;
export function analysisDelegation(text, state) {
  if (!state?.analisis || !state?.fen || state?.partida?.online) return null;
  if (!CHESS_QUESTION.test(text)) return null;
  return { say: "", actions: [{ name: "preguntar_tutor", input: { pregunta: `${text} (posición visible del análisis, FEN: ${state.fen})`.slice(0, 400) } }], dropped: 0 };
}

export async function assist(input, env) {
  const text = String(input?.text ?? "").trim();
  if (text.length < 2) throw Object.assign(new Error("petición vacía"), { status: 400 });
  const language = String(input?.language ?? "es").slice(0, 5);
  const state = input?.state && typeof input.state === "object" ? input.state : {};
  const delegated = analysisDelegation(text, state);
  if (delegated) return delegated;
  if (!env.ANTHROPIC_API_KEY) throw Object.assign(new Error("falta la clave en el servidor"), { status: 500 });
  const { system, user } = assistantPrompt(text, state, language);
  const available = state.acciones_v2 ? TOOLS : TOOLS.filter(t=>!extra.includes(t)).map(t=>{
    if (!["abrir","ajuste"].includes(t.name)) return t;
    const old = structuredClone(t);
    const field = t.name === "abrir" ? "pantalla" : "nombre";
    old.input_schema.properties[field].enum = old.input_schema.properties[field].enum.slice(0,field === "pantalla" ? 16 : 7);
    return old;
  });
  const base = { model: env.MODEL_ASSISTANT || "claude-haiku-5-5", max_tokens: 1024, system, tools: [...available, REPLY], messages: [{ role: "user", content: user }] };
  // Presupuesto de tiempo conjunto para los intentos, inferior al timeout de la app (60 s).
  const deadline = AbortSignal.timeout(45000);
  const call = (body) => paid(env, body, {
    method: "POST",
    signal: deadline,
    headers: { "content-type": "application/json", "anthropic-version": "2023-06-01", "x-api-key": env.ANTHROPIC_API_KEY },
    body: JSON.stringify(body),
  });
  let r = await call({ ...base, thinking: { type: "disabled" }, tool_choice: { type: "any" } });
  // Fallo transitorio de Anthropic (429/5xx): un reintento antes de dar el error genérico en la app.
  if (r.status === 429 || r.status >= 500) r = await call({ ...base, thinking: { type: "disabled" }, tool_choice: { type: "any" } });
  if (r.status === 400 && !(await noCredit(r))) r = await call({ ...base, max_tokens: 3000 });
  if (!r.ok) throw (await noCredit(r)) ? noCreditError() : Object.assign(new Error(`api ${r.status}`), { status: 502 });
  let data = await r.json();
  let parsed = parseAssist(data, state);
  // Respuesta vacía (sin frase ni acciones; Pablo, 22 dic): un reintento sin forzar herramienta
  // antes de devolverla, que la app la convierte en error con «Reintentar».
  if (!parsed.say && !parsed.actions.length) {
    const r2 = await call({ ...base, max_tokens: 3000 });
    if (r2.ok) { data = await r2.json(); parsed = parseAssist(data, state); }
  }
  if (!parsed.say && !parsed.actions.length) throw Object.assign(new Error("respuesta vacía del asistente"), { status: 502 });
  return parsed;
}

function parseAssist(data, state) {
  const content = data.content || [];
  const replies = content.filter((c) => c.type === "tool_use" && c.name === "responder").map((c) => String(c.input?.texto ?? "")).join(" ").trim();
  const loose = content.filter((c) => c.type === "text").map((c) => c.text).join(" ").trim();
  const actions = [];
  let dropped = 0;
  for (const c of content.filter((x) => x.type === "tool_use" && x.name !== "responder")) {
    const a = cleanAction(c.name, c.input, state);
    if (a) actions.push(a);
    else dropped += 1;
  }
  // El texto suelto solo cuenta si no hubo ni acciones ni «responder» (p. ej. en el reintento sin tool_choice).
  const say = trimSay(replies || (actions.length ? "" : loose), actions.length > 0).slice(0, 600);
  return { say, actions: actions.slice(0, 6), dropped };
}
