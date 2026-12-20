import { paid } from "./limits.js";
// Tutor de A Chess Way (docs/profesor-ia.md): Stockfish dice la verdad y Claude la explica.
//
//   POST /tutor          {fen, uci}                       → valoración de la jugada y dos líneas para enseñar
//   POST /tutor/leccion  {fen, uci, played, best, ...}    → un texto del profesor por cada jugada de esas líneas
//   POST /tutor/pregunta {start, moves, question, ...}    → respuesta a una pregunta libre, en una partida o, con
//                                                           «problema», en un problema del entrenamiento
//
// Stockfish se consulta en un servicio externo (STOCKFISH_URL; por defecto chess-api.com). Todo lo que se dice de
// una jugada (qué pieza mueve, qué captura, qué ataca) lo calcula aquí chess.js; Claude solo lo cuenta.
import { Chess } from "chess.js";
import { noCredit, noCreditError } from "./credit.js";
import { addUsage } from "./cuentas.js";
import { expectedFor, materialAfter, materialFloor, atLeast, cleanElo } from "./puntos.js";

export const VALUE = { p: 1, n: 3, b: 3, r: 5, q: 9, k: 100 };
const UCI = /^[a-h][1-8][a-h][1-8][qrbn]?$/;
const LINE_MAX = 4;
const PIECE_ES = { p: "peón", n: "caballo", b: "alfil", r: "torre", q: "dama", k: "rey" };
export const LANGUAGES = {
  es: "Español", en: "English", pt: "Português", fr: "Français", de: "Deutsch", it: "Italiano",
  ru: "Русский", hi: "हिन्दी", id: "Bahasa Indonesia", ja: "日本語",
};
// Letras de las piezas en la notación de cada idioma (las mismas que en la app: core/i18n/loc.gd).
const LETTERS = {
  es: { N: "C", B: "A", R: "T", Q: "D", K: "R" }, it: { N: "C", B: "A", R: "T", Q: "D", K: "R" },
  fr: { N: "C", B: "F", R: "T", Q: "D", K: "R" }, pt: { N: "C", B: "B", R: "T", Q: "D", K: "R" },
  de: { N: "S", B: "L", R: "T", Q: "D", K: "K" }, ru: { N: "К", B: "С", R: "Л", Q: "Ф", K: "Кр" },
};
export const localSan = (san, lang) => (LETTERS[lang] ? san.replace(/[NBRQK]/g, (c) => LETTERS[lang][c]) : san);

// Probabilidad de ganar (0–100) a partir de centésimas de peón: la fórmula de Lichess.
export const winPct = (cp) => 50 + 50 * (2 / (1 + Math.exp(-0.00368208 * cp)) - 1);

// Respuesta del servicio de Stockfish, normalizada. Valores desde el punto de vista de las blancas.
export function readEngine(d, fen = null) {
  if (Array.isArray(d)) d = d.find((x) => x && x.type === "bestmove") || d[d.length - 1];
  if (!d || typeof d !== "object") return null;
  const move = String(d.move || d.lan || `${d.from || ""}${d.to || ""}${d.promotion || ""}`);
  if (!UCI.test(move)) return null;
  const numeric = (v) => (typeof v === "number" || (typeof v === "string" && v.trim() !== "")) && Number.isFinite(Number(v));
  let mate = d.mate === null || d.mate === undefined || d.mate === "" ? null : Number(d.mate);
  let cp;
  if (mate !== null && Number.isInteger(mate) && mate !== 0) {
    cp = mate > 0 ? 10000 : -10000;
  } else {
    mate = null;
    if (numeric(d.centipawns)) cp = Number(d.centipawns);
    else if (numeric(d.eval)) cp = Math.round(Number(d.eval) * 100);
    else return null;
  }
  let win = Number(d.winChance);
  if (!numeric(d.winChance) || win < 0 || win > 100 || mate !== null) win = winPct(cp);
  let line = [];
  for (const u of Array.isArray(d.continuationArr) ? d.continuationArr.map(String) : []) {
    if (!UCI.test(u)) break;
    line.push(u);
  }
  if (line.length && line[0] !== move) return null;
  if (fen !== null) {
    const pos = new Chess(fen);
    if (!play(pos, move)) return null;
    line = buildLine(fen, line.length ? line : [move], 10).map((s) => s.uci);
  }
  return { move, cp, mate, win, line, depth: Number(d.depth) || 0 };
}

// Stockfish: el propio (worker/motor, un contenedor de Cloudflare) si está montado; si no contesta, chess-api.com.
// `ms`: lo que se espera como mucho a cada uno.
async function askEngine(fen, env, raw, ms = 10000) {
  if (env.MOTOR) {
    try {
      return await askOwnEngine(fen, env, raw, ms);
    } catch (e) {
      if (raw) raw.push({ error: `motor: ${String(e?.message || e)}` });
    }
  }
  const r = await fetch(env.STOCKFISH_URL || "https://chess-api.com/v1", {
    method: "POST",
    headers: { "content-type": "application/json" },
    // taskId: el servicio empareja cada respuesta con su petición.
    body: JSON.stringify({ fen, depth: Number(env.STOCKFISH_DEPTH || 18), maxThinkingTime: 100, variants: 1, taskId: Math.random().toString(36).slice(2, 11) }),
    signal: AbortSignal.timeout(env.MOTOR ? Math.min(ms, 5000) : ms),
  });
  if (!r.ok) throw new Error(`stockfish ${r.status}`);
  const data = await r.json();
  if (raw) raw.push(data);
  const out = readEngine(data, fen);
  if (!out) throw new Error("stockfish sin jugada");
  return out;
}

// Nuestro Stockfish (worker/motor/servidor.py): misma forma de respuesta que chess-api.com. Piensa `MOTOR_MS`
// (1 s por defecto; chess-api.com piensa 0,1 s, pero con muchos más núcleos).
async function askOwnEngine(fen, env, raw, ms) {
  const r = await env.MOTOR.fetch("https://motor/analizar", {
    method: "POST",
    headers: { "content-type": "application/json" },
    body: JSON.stringify({ fen, ms: Number(env.MOTOR_MS || 1000) }),
    signal: AbortSignal.timeout(ms),
  });
  if (!r.ok) throw new Error(`motor ${r.status}`);
  const data = await r.json();
  if (raw) raw.push(data);
  const out = readEngine(data, fen);
  if (!out) throw new Error("motor sin jugada");
  return out;
}

const play = (chess, uci) => {
  try {
    return chess.move({ from: uci.slice(0, 2), to: uci.slice(2, 4), promotion: uci[4] });
  } catch {
    return null;
  }
};

// Lo que pasa en el tablero con una jugada (ya hecha en `chess`): qué ataca la pieza movida y quién la ataca.
function facts(chess, mv) {
  const me = mv.color;
  const them = me === "w" ? "b" : "w";
  const attacks = [];
  for (const row of chess.board()) {
    for (const p of row) {
      if (p && p.color === them && chess.attackers(p.square, me).includes(mv.to)) {
        attacks.push({ piece: p.type, square: p.square, defended: chess.attackers(p.square, them).length > 0 });
      }
    }
  }
  const piece = mv.promotion || mv.piece;
  const attackedBy = chess.attackers(mv.to, them).map((sq) => ({ piece: chess.get(sq).type, square: sq }));
  const defenders = chess.attackers(mv.to, me).length;
  return {
    uci: mv.from + mv.to + (mv.promotion || ""), san: mv.san, color: me, piece, from: mv.from, to: mv.to,
    captured: mv.captured || "", captureSquare: mv.isEnPassant?.() || mv.flags.includes("e") ? mv.to[0] + mv.from[1] : mv.to, promotion: mv.promotion || "", check: chess.inCheck(), mate: chess.isCheckmate(),
    castle: mv.isKingsideCastle?.() || mv.isQueensideCastle?.() || /[kq]/.test(mv.flags), attacks, attackedBy, defenders,
  };
}

// Una línea de jugadas (UCI) desde `fen`: se corta en la primera ilegal. Cada paso lleva sus hechos y la posición
// de antes.
export function buildLine(fen, ucis, max) {
  const chess = new Chess(fen);
  const steps = [];
  for (const uci of ucis.slice(0, max)) {
    const before = chess.fen();
    const prev = new Chess(before);
    const mv = UCI.test(uci) ? play(chess, uci) : null;
    if (!mv) break;
    steps.push({ ...facts(chess, mv), ...solves(prev, chess, mv), fen: before });
    if (chess.isGameOver()) break;
  }
  return steps;
}

// Lo que la jugada resuelve: si para un jaque (y cómo) y qué piezas propias amenazadas pasa a defender o salva.
// Con esto el profesor puede decir lo importante: «para el jaque y a la vez defiende el alfil de c4» (Pablo, 21 nov).
export function solves(prev, after, mv) {
  const me = mv.color;
  const them = me === "w" ? "b" : "w";
  let parries = "";
  if (prev.inCheck()) {
    const kingSq = prev.board().flat().find((p) => p && p.type === "k" && p.color === me).square;
    const checkers = prev.attackers(kingSq, them);
    if (mv.piece === "k") parries = "mueve el rey";
    else if (mv.captured && checkers.includes(mv.to)) parries = "captura la pieza que daba jaque";
    else parries = "se interpone";
  }
  // Piezas propias (no el rey) atacadas por el rival: antes sin defensa, o que la movida defiende ahora.
  const defends = [];
  const saved = [];
  for (const row of after.board()) {
    for (const p of row) {
      if (!p || p.color !== me || p.type === "k" || p.square === mv.to) continue;
      if (!after.attackers(p.square, them).length) {
        if (prev.attackers(p.square, them).length && prev.get(p.square)?.type === p.type) saved.push({ piece: p.type, square: p.square, how: "ya no está atacada" });
        continue;
      }
      const byMoved = after.attackers(p.square, me).includes(mv.to);
      const before = prev.get(p.square)?.type === p.type ? prev.attackers(p.square, me).length : -1;
      if (byMoved) defends.push({ piece: p.type, square: p.square, wasUndefended: before === 0 });
    }
  }
  const lostControl = [];
  for (const file of "abcdefgh") for (const rank of "12345678") {
    const sq = file + rank;
    if (prev.attackers(sq, me).includes(mv.from) && !after.attackers(sq, me).includes(mv.to)) lostControl.push(sq);
  }
  return { parries, defends, saved, lostControl };
}

// ¿Entrega material la jugada? La pieza movida (no un peón ni el rey) queda donde el rival la gana: sin defensa, o
// atacada por algo que vale menos. Cuenta lo que capturó al llegar y lo que recuperaría al recapturar.
export function isSacrifice(step) {
  const v = VALUE[step.piece];
  if (step.piece === "p" || step.piece === "k" || step.mate) return false;
  const takers = step.attackedBy.filter((a) => a.piece !== "k" || step.defenders === 0);
  if (!takers.length) return false;
  const cheapest = Math.min(...takers.map((a) => VALUE[a.piece]));
  const got = step.captured ? VALUE[step.captured] : 0;
  const back = step.defenders > 0 ? Math.min(cheapest, 9) : 0;
  if (step.defenders > 0 && cheapest >= v) return false;
  return v - got - back >= 2;
}

const chain = (first, rest) => (rest[0] === first ? rest : [first]);

// Flechas de un paso: la jugada (verde si es del alumno y buena, roja si es su error o el castigo del rival) y
// las amenazas de verdad que crea (a algo sin defender o que vale más).
function arrows(step, player, lineKind, index, bad) {
  const mine = step.color === player;
  let tone = "info";
  if (mine) tone = lineKind === "played" && index === 0 && bad ? "bad" : "good";
  else if (lineKind === "played" && (step.captured || step.check)) tone = "bad";
  const out = [{ from: step.from, to: step.to, tone }];
  const threats = step.attacks
    .filter((a) => a.piece !== "k" && (!a.defended || VALUE[a.piece] > VALUE[step.piece]))
    .sort((a, b) => VALUE[b.piece] - VALUE[a.piece])
    .slice(0, 2);
  for (const t of threats) out.push({ from: step.to, to: t.square, tone: mine ? "good" : "bad" });
  return out;
}

const publicLine = (steps, player, kind, bad) =>
  steps.map((s, i) => ({ uci: s.uci, fen: s.fen, arrows: arrows(s, player, kind, i, bad) }));

// Umbrales de chess.com (modelo de puntos esperados): excelente menos de 2, buena 2–5, imprecisión 5–10, error 10–20, error grave 20 o más puntos
// esperados perdidos (puntos.js: según el Elo del jugador, como chess.com). Antes, los de Lichess (error grave desde 15): perder un peón en una posición igualada
// salía «error grave» y Pablo lo vio exagerado (21 nov).
export function verdictFor(drop, isBest, allowsMate, missedMate) {
  if (isBest) return "best";
  if (allowsMate || drop >= 20) return "blunder";
  if (drop >= 10 || missedMate) return "mistake";
  if (drop >= 5) return "inaccuracy";
  return drop >= 2 ? "good" : "excellent";
}

// Valoración de una jugada con Stockfish. Lanza Error con `status` si la petición no vale.
export async function judge(input, env, debug) {
  const fen = String(input?.fen ?? "");
  const uci = String(input?.uci ?? "");
  let chess;
  try {
    chess = new Chess(fen);
  } catch {
    throw Object.assign(new Error("posición no válida"), { status: 400 });
  }
  if (!UCI.test(uci)) throw Object.assign(new Error("jugada no válida"), { status: 400 });
  const player = chess.turn();
  const after = new Chess(fen);
  if (!play(after, uci)) throw Object.assign(new Error("jugada ilegal"), { status: 400 });
  const raw = debug ? [] : null;
  // Con Stockfish en el móvil, la app manda sus análisis (engine.A antes de la jugada, engine.B después, con la forma
  // de chess-api.com): aquí solo se preparan las líneas y las flechas. Si no vienen o no valen, se analiza aquí.
  const eng = input?.engine && typeof input.engine === "object" ? input.engine : null;
  const given = (e, at) => {
    return eng ? readEngine(e, at) : null;
  };
  const localA = given(eng?.A, fen);
  const localB = after.isGameOver() ? null : given(eng?.B, after.fen());
  // Una consulta detrás de otra: dos a la vez contra el servicio se quedaban colgadas (21 nov).
  let A = localA || (await askEngine(fen, env, raw));
  let B = after.isGameOver() ? null : localB || (await askEngine(after.fen(), env, raw));
  const fromPhone = Boolean(localA && (localB || after.isGameOver()));
  // Puntos esperados según el nivel del jugador (puntos.js: curva medida por Elo, como chess.com), no una curva única.
  const elo = cleanElo(input?.rating);
  const mine = (e) => expectedFor(e, player, elo);
  // Evaluación en centipeones desde el lado del jugador (mate: ±10000), para la red de seguridad del material.
  const cpMine = (e) => (e.mate !== null ? ((e.mate > 0) === (player === "w") ? 10000 : -10000) : player === "w" ? e.cp : -e.cp);
  const iMate = (e) => e && e.mate !== null && e.mate > 0 === (player === "w");
  const theyMate = (e) => e && e.mate !== null && e.mate > 0 !== (player === "w");
  // Una valoración es indivisible: puntuación, mate, profundidad y PV pertenecen a los mismos análisis.
  const evaluate = () => {
    const isBest = uci === A.move || after.isCheckmate();
    const winBest = after.isCheckmate() ? 100 : isBest && after.isGameOver() ? 50 : mine(A);
    const winPlayed = isBest ? winBest : B ? mine(B) : 50;
    const drop = isBest ? 0 : Math.max(0, winBest - winPlayed);
    const allowsMate = Boolean(theyMate(B) && !theyMate(A));
    const missedMate = Boolean(iMate(A) && Math.abs(A.mate) <= 3 && !iMate(B) && !after.isCheckmate());
    const cpBest = cpMine(A);
    const cpPlayed = after.isCheckmate() ? 10000 : B ? cpMine(B) : 0;
    const matBest = materialAfter(fen, chain(A.move, A.line), player);
    const matPlayed = materialAfter(fen, [uci, ...(B ? chain(B.move, B.line) : [])], player);
    const materialLoss = matBest && matPlayed ? matBest.bal - matPlayed.bal : 0;
    let verdict = verdictFor(drop, isBest, allowsMate, missedMate);
    if (!isBest && !allowsMate && B && matBest?.settled && matPlayed?.settled && Math.abs(cpBest) < 10000 && Math.abs(cpPlayed) < 10000) {
      verdict = atLeast(verdict, materialFloor(materialLoss, cpBest - cpPlayed));
    }
    return { isBest, winBest, winPlayed, drop, allowsMate, missedMate, materialLoss, verdict };
  };
  let result = evaluate();
  let confirmed = null;
  const doubtful = ["inaccuracy", "mistake", "blunder"].includes(result.verdict);
  if (doubtful && !after.isGameOver()) {
    try {
      const P = await askEngine(after.fen(), env, raw, 5000);
      if (fromPhone) {
        const Q = await askEngine(fen, env, raw, 5000);
        // No mezclar una PV móvil con la evaluación de una PV distinta ni aceptar una búsqueda menos profunda.
        if (Q.depth >= A.depth && P.depth >= B.depth) {
          A = Q;
          B = P;
          confirmed = mine(P);
        }
      } else if (P.depth >= B.depth) {
        B = P;
        confirmed = mine(P);
      }
      result = evaluate();
    } catch (e) {
      if (raw) raw.push({ error: String(e?.message || e) });
    }
  }
  let { isBest, winBest, winPlayed, drop, allowsMate, materialLoss, verdict } = result;

  // Oportunidad perdida (como «Miss» en chess.com): la jugada no deja al alumno peor que antes de la jugada del
  // rival (`prev`: su probabilidad tras su jugada anterior), pero el rival le había dejado algo mucho mejor. No es un
  // error suyo: no ha estropeado nada, no ha visto el regalo (Pablo, 22 nov: d3 marcada «error grave» cuando el rival
  // acababa de permitir e6+).
  // Además, el rival tiene que haberle regalado algo (al menos 10 puntos, lo que chess.com llama un error del rival):
  // si la posición ya estaba perdida y no ha cambiado, perder una pieza no es una oportunidad perdida (Pablo, 22 nov:
  // Ce4 con un 8 % → 4 %).
  const prev = input?.prev == null || input.prev === "" ? NaN : Number(input.prev);
  const gift = Number.isFinite(prev) && prev >= 0 && prev <= 100 && winBest >= prev + 10;
  if ((verdict === "mistake" || verdict === "blunder") && !allowsMate && gift && winPlayed >= prev - 5) {
    verdict = "miss";
  }
  const bad = verdict === "inaccuracy" || verdict === "mistake" || verdict === "blunder" || verdict === "miss";
  // Dos líneas para enseñar, cortas (cuatro jugadas): lo que jugó y cómo sigue, y la mejor. Si Stockfish no dio
  // la continuación de la mejor (con poco tiempo a veces solo da la primera jugada), se le pregunta.
  const playedSteps = buildLine(fen, [uci, ...(B ? chain(B.move, B.line) : [])], LINE_MAX);
  let bestUcis = isBest ? [] : chain(A.move, A.line);
  if (bad && bestUcis.length < 2 && !fromPhone) {
    const next = new Chess(fen);
    if (play(next, A.move) && !next.isGameOver()) {
      try {
        const C = await askEngine(next.fen(), env, raw);
        bestUcis = [A.move, ...chain(C.move, C.line)];
      } catch {
        // Sin continuación: la línea buena se queda en una jugada.
      }
    }
  }
  const bestSteps = buildLine(fen, bestUcis, LINE_MAX);
  // Brillante: la mejor jugada, que entrega una pieza, sin estar ya ganado del todo ni quedar peor.
  if (verdict === "best" && playedSteps.length && isSacrifice(playedSteps[0]) && winPlayed >= 45 && winBest <= 97) {
    verdict = "brilliant";
  }
  const out = {
    verdict, drop: Math.round(drop * 10) / 10, win_best: Math.round(winBest), win_played: Math.round(winPlayed),
    best: after.isCheckmate() ? uci : A.move, player, depth: B ? Math.min(A.depth, B.depth) : A.depth, elo, material: materialLoss, ...(confirmed !== null ? { second: Math.round(confirmed) } : {}), ...(fromPhone ? { phone: true } : {}),
    lines: {
      played: publicLine(playedSteps, player, "played", bad && verdict !== "miss"),
      best: publicLine(bestSteps, player, "best", bad),
    },
  };
  if (raw) out.raw = raw;
  return out;
}

// ---------------------------------------------------------------- lección de Claude

const SQUARE = /(?<![a-wyz])([a-h][1-8])(?![0-9])/g;

function describeBoard(fen) {
  const chess = new Chess(fen);
  const sides = { w: [], b: [] };
  for (const row of chess.board()) for (const p of row) if (p) sides[p.color].push(`${PIECE_ES[p.type]} ${p.square}`);
  return { text: `Blancas: ${sides.w.join(", ")}.\nNegras: ${sides.b.join(", ")}.`, squares: chess.board().flat().filter(Boolean).map((p) => p.square) };
}

function describeStep(s, i, player, lang) {
  const who = s.color === player ? "ALUMNO" : "RIVAL";
  const bits = [`${i + 1}. [${who}] ${localSan(s.san, lang)}: ${PIECE_ES[s.promotion ? "p" : s.piece]} de ${s.from} a ${s.to}`];
  if (s.parries) bits.push(`PARA EL JAQUE (${s.parries})`);
  if (s.defends?.length) bits.push("la pieza movida DEFIENDE a: " + s.defends.map((d) => `${PIECE_ES[d.piece]} de ${d.square}, que está atacada${d.wasUndefended ? " y antes no tenía defensa" : ""}`).join(", "));
  if (s.saved?.length) bits.push("deja de estar atacada: " + s.saved.map((d) => `${PIECE_ES[d.piece]} de ${d.square}`).join(", "));
  if (s.castle) bits.push("es un enroque");
  if (s.promotion) bits.push(`corona ${PIECE_ES[s.promotion]}`);
  if (s.captured) bits.push(`captura ${PIECE_ES[s.captured]} en ${s.captureSquare}`);
  if (s.mate) bits.push("es jaque mate");
  else if (s.check) bits.push("da jaque");
  if (s.attacks.length) bits.push("la pieza movida ataca: " + s.attacks.map((a) => `${PIECE_ES[a.piece]} de ${a.square}${a.defended ? "" : " (sin defensa)"}`).join(", "));
  if (s.attackedBy.length) bits.push(`queda atacada por: ${s.attackedBy.map((a) => `${PIECE_ES[a.piece]} de ${a.square}`).join(", ")}; ${s.defenders ? "está defendida" : "NO está defendida"}`);
  return bits.join("; ") + ".";
}

function material(steps, player) {
  let net = 0;
  for (const s of steps) {
    const gain = (s.captured ? VALUE[s.captured] : 0) + (s.promotion ? VALUE[s.promotion] - VALUE.p : 0);
    net += (s.color === player ? 1 : -1) * gain;
  }
  if (net === 0) return "sin cambio neto de material en esta variante";
  return net > 0 ? `el alumno gana ${net} punto(s) de material` : `el alumno pierde ${-net} punto(s) de material`;
}

const VERDICT_ES = {
  brilliant: "brillante: la mejor jugada, y además entrega una pieza", best: "la mejor jugada", excellent: "excelente: casi tan buena como la mejor", good: "buena",
  inaccuracy: "imprecisión", mistake: "error", blunder: "error grave",
  miss: "oportunidad perdida: queda cerca de la valoración que tenía antes de jugar el rival, que le había dejado una jugada mucho mejor que no vio",
};

export function lessonPrompt(fen, played, best, info) {
  const lang = info.language in LANGUAGES ? info.language : "es";
  const board = describeBoard(fen);
  const player = new Chess(fen).turn();
  const good = !best.length;
  const system = [
    "Eres un profesor de ajedrez sentado junto a tu alumno, delante del tablero de la app A Chess Way.",
    "El alumno acaba de jugar. Vas a enseñarle sobre el tablero, jugada a jugada, qué pasa con su jugada" + (good ? "." : " y qué pasaría con la mejor."),
    "La app mueve las piezas y pinta flechas mientras se lee tu texto: escribe UN texto por cada jugada de cada línea, en el mismo orden.",
    "Habla como un profesor: cercano, de tú, sin regañar. En la línea buena usa el condicional: «Si hubieras jugado…, estarías atacando…».",
    "Reglas estrictas:",
    "- Usa SOLO los hechos que te doy: los ha comprobado Stockfish y un programa. No calcules jugadas ni evalúes por tu cuenta.",
    "- No nombres casillas, piezas ni jugadas que no aparezcan en los datos. Escribe las jugadas exactamente como te las doy.",
    "- Si la valoración es «oportunidad perdida», explica la ocasión concreta que el rival le había dejado, sin afirmar que no pierde nada ni confundir esta categoría con una pérdida forzada de material.",
    "- Cada texto: 1 o 2 frases cortas. Empieza por lo MÁS importante de esa jugada: si para un jaque, si defiende o salva una pieza amenazada, si captura, si deja algo sin defensa. Si hace varias cosas a la vez (p. ej. para el jaque y además defiende una pieza), dilo: es lo que el alumno tiene que aprender.",
    "- El resumen debe comparar ambas líneas: qué respuesta concreta permite la jugada, qué amenaza crea y cómo la alternativa la evita o mejora. Distingue la variante hipotética de lo que realmente ocurrió. No declares una pérdida de material al final de una variante corta como forzada.",
    "- No digas lo obvio (de qué casilla sale la pieza) si hay algo más importante que decir.",
    `- Escribe en ${LANGUAGES[lang]}. Sin markdown ni emojis.`,
    "Devuelve SOLO un objeto JSON, sin nada antes ni después, con esta forma:",
    `{"resumen": "1-2 frases con la idea clave", "jugada": [${played.length} textos], "mejor": [${best.length} textos], "consejo": "una frase práctica para la próxima vez"}`,
  ].join("\n");
  const user = [
    `Nivel del alumno: ${info.rating > 0 ? `unos ${info.rating} puntos` : "desconocido, trátalo como principiante"}.`,
    `El alumno juega con ${player === "w" ? "blancas" : "negras"}.`,
    "Posición antes de su jugada:",
    board.text,
    `Valoración de Stockfish para su jugada: ${VERDICT_ES[info.verdict] || "buena"}.` + (info.win_best >= 0 && info.win_played >= 0 && !good ? ` Sus puntos esperados (estimación según el nivel, incluyendo tablas) pasan de ${info.win_best}% (con la mejor) a ${info.win_played}% (con la suya).` : ""),
    "",
    `LÍNEA «jugada» (lo que jugó y cómo sigue según Stockfish), ${played.length} jugadas. Al final: ${material(played, player)}.`,
    ...played.map((s, i) => describeStep(s, i, player, lang)),
    ...(played.length > 1 && played[0].lostControl.includes(played[1].to) ? [`HECHO CLAVE: al mover de ${played[0].from} a ${played[0].to}, esa pieza deja de controlar ${played[1].to}, casilla que usa la respuesta del rival ${localSan(played[1].san, lang)}.`] : []),
    ...(best.length ? ["", `LÍNEA «mejor» (lo que recomienda Stockfish), ${best.length} jugadas. Al final: ${material(best, player)}.`, ...best.map((s, i) => describeStep(s, i, player, lang))] : []),
  ].join("\n");
  const allowed = new Set(board.squares);
  for (const s of [...played, ...best]) {
    allowed.add(s.from);
    allowed.add(s.to);
  }
  return { system, user, allowed };
}

// Texto válido: ni vacío ni enorme, y sin casillas ajenas a los datos. Si no, "" (la app pone su texto propio).
export function cleanText(text, allowed, max = 420) {
  const t = typeof text === "string" ? text.trim() : "";
  if (t.length < 3 || t.length > max) return "";
  for (const m of t.matchAll(SQUARE)) if (!allowed.has(m[1])) return "";
  return t;
}

export function parseLesson(raw, nPlayed, nBest, allowed) {
  let data = null;
  try {
    const a = raw.indexOf("{");
    const b = raw.lastIndexOf("}");
    data = JSON.parse(raw.slice(a, b + 1));
  } catch {
    return null;
  }
  if (!data || typeof data !== "object") return null;
  const list = (v, n) => Array.from({ length: n }, (_, i) => cleanText(Array.isArray(v) ? v[i] : "", allowed));
  return {
    summary: cleanText(data.resumen, allowed, 500), advice: cleanText(data.consejo, allowed, 300),
    played: list(data.jugada, nPlayed), best: list(data.mejor, nBest),
  };
}

export async function lesson(input, env) {
  const fen = String(input?.fen ?? "");
  try {
    new Chess(fen);
  } catch {
    throw Object.assign(new Error("posición no válida"), { status: 400 });
  }
  const ucis = (v) => (Array.isArray(v) ? v.map(String).slice(0, LINE_MAX) : []);
  const playedUcis = ucis(input?.played);
  const played = buildLine(fen, playedUcis, LINE_MAX);
  const bestUcis = ucis(input?.best);
  const best = buildLine(fen, bestUcis, LINE_MAX);
  if (!played.length || played.length !== playedUcis.length || best.length !== bestUcis.length || (input?.uci && played[0].uci !== input.uci)) throw Object.assign(new Error("línea no válida"), { status: 400 });
  const num = (v, lo, hi) => (Number.isFinite(Number(v)) && Number(v) >= lo && Number(v) <= hi ? Math.round(Number(v)) : -1);
  const info = {
    language: String(input?.language ?? "es"), verdict: String(input?.verdict ?? "good"),
    rating: Math.max(0, num(input?.rating, 0, 3500)), win_best: num(input?.win_best, 0, 100), win_played: num(input?.win_played, 0, 100),
  };
  const { system, user, allowed } = lessonPrompt(fen, played, best, info);
  if (!env.ANTHROPIC_API_KEY) throw Object.assign(new Error("falta la clave en el servidor"), { status: 500 });
  const base = { model: env.MODEL_TUTOR || "claude-sonnet-5-5", max_tokens: Number(env.MAX_TOKENS_TUTOR || 1200), system, messages: [{ role: "user", content: user }] };
  const ask = (body) => paid(env, body, {
    method: "POST",
    headers: { "content-type": "application/json", "anthropic-version": "2023-06-01", "x-api-key": env.ANTHROPIC_API_KEY },
    body: JSON.stringify(body),
  });
  let r = await ask({ ...base, thinking: { type: "disabled" } });
  if (r.status === 400 && !(await noCredit(r))) r = await ask({ ...base, max_tokens: base.max_tokens + 2500 });
  if (!r.ok) throw (await noCredit(r)) ? noCreditError() : Object.assign(new Error(`api ${r.status}`), { status: 502 });
  const data = await r.json();
  const text = (data.content || []).filter((c) => c.type === "text").map((c) => c.text).join("");
  const out = parseLesson(text, played.length, best.length, allowed);
  if (!out) throw Object.assign(new Error("respuesta sin forma"), { status: 502, detail: { stop_reason: data.stop_reason ?? null, types: (data.content || []).map((c) => c.type) } });
  // Comprueba las referencias de cada texto contra SU posición y jugada, no todas las casillas de las variantes.
  const verified = (text, steps) => {
    if (!text) return "";
    const ctx = { lang: info.language, proof: { boards: [fen], captures: new Set(), checkedCaptures: new Set(), attackers: new Set(), captured: new Set(), percentages: new Set([info.win_best, info.win_played]), checked: [] } };
    if (steps.length === 1) ctx.proof.boards = [];
    rememberSteps(ctx, steps);
    return evidenceError(text, ctx) ? "" : text;
  };
  out.summary = verified(out.summary, [...played, ...best]);
  out.advice = verified(out.advice, [...played, ...best]);
  out.played = out.played.map((t, i) => verified(t, [played[i]]));
  out.best = out.best.map((t, i) => verified(t, [best[i]]));
  return { ...out, _uso: addUsage(null, data.model || base.model, data.usage) };
}

// ---------------------------------------------------------------- preguntas libres (/tutor/pregunta)
// El alumno pregunta lo que quiera durante la partida («¿por qué no puedo comer en e5?», «¿y si muevo el
// caballo?»). Claude contesta como profesor, pero no calcula: para cualquier jugada o línea pide a Stockfish que la
// analice con la herramienta «analizar». Si quiere enseñar algo en el tablero, devuelve la línea y el servidor la
// comprueba (legal) antes de mandarla a la app.

const HISTORY_MAX = 16;
const TOOL_ROUNDS = 3;
// Jugadas de un ejemplo en pantalla (una variante «Qué pasaría» de un problema llega a 9) y del resto de la solución
// de un problema.
const SHOWN_MAX = 12;
const REST_MAX = 12;

export const ASK_TOOL = {
  name: "analizar",
  description: "Juega en el tablero una o varias jugadas (UCI, p. ej. g1f3) desde una posición de la partida y pide a Stockfish su valoración y cómo seguiría. Úsala SIEMPRE antes de afirmar qué pasa con una jugada.",
  input_schema: {
    type: "object",
    properties: {
      desde: { type: "integer", description: "Número de la posición desde la que jugar (de las que te doy). Si no lo pones: la que el alumno tiene en pantalla." },
      jugadas: { type: "array", items: { type: "string" }, description: "Jugadas en UCI, en orden, de 1 a 4. Vacío: solo valorar la posición." },
    },
    required: ["jugadas"],
  },
};

// Replay de la partida que manda la app: posiciones (FEN) y jugadas, desde `start`.
export function replay(start, moves) {
  const chess = new Chess(start);
  const fens = [chess.fen()];
  const done = [];
  for (const uci of moves.slice(-HISTORY_MAX)) {
    const mv = UCI.test(uci) ? play(chess, uci) : null;
    if (!mv) throw Object.assign(new Error("partida no válida"), { status: 400 });
    done.push({ uci, san: mv.san, color: mv.color });
    fens.push(chess.fen());
  }
  return { fens, done };
}

// Lo que el alumno tiene en pantalla si no es la partida en directo (un paso de la lección, una jugada anterior):
// sus posiciones se añaden detrás de las de la partida. Sin «at», la última es la que está mirando; con «at» (una
// variante de un problema, que se recorre jugada a jugada), mira la de después de sus primeras `at` jugadas y el
// profesor sabe también cómo sigue.
export function addShown(ctx, shown) {
  if (!shown || typeof shown !== "object") return;
  const label = String(shown.label ?? "").slice(0, 200);
  let chess;
  try {
    chess = new Chess(String(shown.start ?? ""));
  } catch {
    return;
  }
  const first = ctx.fens.length;
  ctx.fens.push(chess.fen());
  ctx.shownMoves = [];
  const hasAt = Number.isInteger(shown.at);
  for (const uci of (Array.isArray(shown.moves) ? shown.moves.map(String) : []).slice(0, hasAt ? SHOWN_MAX : LINE_MAX + 1)) {
    const mv = UCI.test(uci) ? play(chess, uci) : null;
    if (!mv) break;
    ctx.shownMoves.push({ uci, san: mv.san, color: mv.color });
    ctx.fens.push(chess.fen());
  }
  const end = ctx.fens.length - 1;
  ctx.shown = { first, last: hasAt ? Math.max(first, Math.min(end, first + shown.at)) : end, end, label };
}

// Número de la posición que el alumno tiene en pantalla: la del ejemplo o, si no hay, la última de la partida.
export const viewIndex = (ctx) => (ctx.shown ? ctx.shown.last : ctx.fens.length - 1);

// El FEN fotografiado por la app al pulsar Preguntar es la fuente de verdad.
// Una variante reconstruida es contexto auxiliar, nunca sustituye a ese tablero.
export function setVisible(ctx, fen) {
  if (fen === undefined) return; // compatibilidad con versiones anteriores
  let actual;
  try { actual = new Chess(String(fen)).fen(); }
  catch { throw Object.assign(new Error("posición visible no válida"), { status: 400 }); }
  ctx.visible = true;
  if (!sameSpot(ctx.fens[viewIndex(ctx)], actual)) {
    if (ctx.shown) {
      ctx.fens.length = ctx.shown.first;
      ctx.shown = null;
      ctx.shownMoves = [];
    }
    addShown(ctx, { start: actual, moves: [], label: "posición exacta del tablero visible" });
  }
  ctx.fens[viewIndex(ctx)] = actual;
  ctx.proof = { boards: [actual], captures: new Set(), checkedCaptures: new Set(), attackers: new Set(), captured: new Set(), percentages: new Set(), checked: [] };
}

// Preguntas sobre una jugada futura: no basta valorar la posición sin jugarla.
const hypothetical = (q, lang) => /(?:\bsi\b|\bwhat if\b|\bif\b|\bwenn\b|\bfalls\b|если|もし|場合|अगर|もしも|\bjika\b|\bkalau\b)/iu.test(q) || (["pt", "it"].includes(lang) && /\bse\b/iu.test(q));
// A comparison such as "instead of castling, a2-a3?" refers to the position
// BEFORE that move even when the lesson displays the board AFTER castling.
function castleProposal(question) {
  if (!/(?:en vez de|en lugar de|instead of|au lieu de|statt|em vez de|invece di)/iu.test(question)
      || !/(?:enroc|castl|roqu|roch|arrocc)/iu.test(question)) return null;
  const pair = question.match(/\b([a-h][1-8])\s*[-–—→]\s*([a-h][1-8])\b/iu);
  return pair ? (pair[1] + pair[2]).toLowerCase() : null;
}

function castleAlternative(ctx, proposed) {
  if (!ctx.visible || !proposed) return null;
  const shown = viewIndex(ctx);
  const target = ctx.fens[shown];
  const check = (idx, move) => {
    if (idx < 0 || !move) return null;
    const pos = new Chess(ctx.fens[idx]);
    const castle = play(pos, move.uci);
    if (!castle || !(castle.isKingsideCastle() || castle.isQueensideCastle()) || !sameSpot(pos.fen(), target)) return null;
    return { from: idx, proposed, castle: move.uci, shown };
  };
  if (ctx.shown && shown > ctx.shown.first) {
    const fork = check(shown - 1, ctx.shownMoves[shown - ctx.shown.first - 1]);
    if (fork) return fork;
  }
  for (let i = ctx.done.length - 1; i >= 0; i--) {
    if (sameSpot(ctx.fens[i + 1], target)) {
      const fork = check(i, ctx.done[i]);
      if (fork) return fork;
    }
  }
  return null;
}

const hypothesisOrigin = (ctx) => ctx.fork?.from ?? viewIndex(ctx);
const hypothesisConsult = (ctx, c) => c.from === hypothesisOrigin(ctx) && c.moves.length > 0 && c.validated
  && (!ctx.fork || c.moves[0] === ctx.fork.proposed);
const pairKey = (piece, square) => piece + ":" + square;
const sanKey = (san) => san.replace(/[+#]/g, "");

function rememberSteps(ctx, steps) {
  if (!ctx.proof || !steps.length) return;
  for (const s of steps) {
    const c = new Chess(s.fen);
    ctx.proof.boards.push(c.fen());
    if (s.captured) {
      ctx.proof.captures.add(sanKey(localSan(s.san, ctx.lang)));
      ctx.proof.checkedCaptures.add(localSan(s.san, ctx.lang));
      ctx.proof.captured.add(pairKey(s.captured, s.captureSquare || s.to));
    }
    for (const a of s.attackedBy) ctx.proof.attackers.add(pairKey(a.piece, a.square));
    play(c, s.uci);
    ctx.proof.boards.push(c.fen());
  }
}

// Filtro determinista de referencias explícitas. Las piezas no se validan
// contra todas las casillas históricas: solo el tablero visible y líneas consultadas.
const PIECE_WORDS = {
  peón: "p", peon: "p", pawn: "p", caballo: "n", knight: "n", alfil: "b", bishop: "b",
  torre: "r", rook: "r", dama: "q", reina: "q", queen: "q", rey: "k", king: "k",
};
const NAMED_PIECE = /\b(peón|peon|pawn|caballo|knight|alfil|bishop|torre|rook|dama|reina|queen|rey|king)(?:\s+(blanc[oa]|negr[oa]|white|black))?\s*(?:(?:de|en|on|at|from|of)\s+)?([a-h][1-8])\b/giu;
export function evidenceError(answer, ctx) {
  if (!ctx.proof) return "";
  const { boards, captures, checkedCaptures, attackers, captured, percentages, checked } = ctx.proof;
  if (ctx.hypothetical && !checked.some((c) => hypothesisConsult(ctx, c))) {
    return "Analiza primero la jugada propuesta desde el tablero visible, no solo la posición.";
  }
  if (ctx.hypothetical && !checked.some((c) => hypothesisConsult(ctx, c) && c.legal.length > 0)
      && !/(?:no es legal|no puede|ilegal|illegal|not legal|cannot|can't|impossible|imposible|illegale|illegaler|não pode|não é legal|不可|できない|нельзя|tidak bisa|अवैध)/iu.test(answer)) {
    return "La jugada propuesta es ilegal: explica esa ilegalidad sin valorar una posición que no existe.";
  }
  const positions = boards.map((fen) => new Chess(fen));
  for (const m of answer.matchAll(NAMED_PIECE)) {
    const type = PIECE_WORDS[m[1].toLowerCase()];
    const name = (m[2] || "").toLowerCase();
    const color = /^(blanc|white)/.test(name) ? "w" : /^(negr|black)/.test(name) ? "b" : null;
    const sq = m[3].toLowerCase();
    if (!positions.some((p) => { const piece = p.get(sq); return piece?.type === type && (!color || piece.color === color); })) {
      return "No existe la pieza que nombras en esa casilla: " + m[0] + ".";
    }
    const before = answer.slice(Math.max(0, m.index - 40), m.index);
    if (/(?:atacad[oa] por|attacked by)\s+(?:la |el |the )?$/iu.test(before) && !attackers.has(pairKey(type, sq))) {
      return "Ese atacante no está acreditado por la línea analizada: " + m[0] + ".";
    }
    if (/(?:captura|come|captures|takes)\s+(?:al? |el |la |the )?$/iu.test(before) && !captured.has(pairKey(type, sq))) {
      return "Esa captura no está acreditada por la línea analizada: " + m[0] + ".";
    }
  }
  for (const m of answer.matchAll(/\b(?:[NBRQKCATDSFЛСКФ]?[a-h1-8]?x[a-h][1-8](?:=[NBRQKCATDSF])?)[+#]?(?![\p{L}\p{N}+#])/gu)) {
    const san = m[0];
    if (!captures.has(sanKey(san))) return "La captura " + san + " no figura en las jugadas comprobadas.";
    if (/[+#]$/.test(san) && !checkedCaptures.has(san)) return "La captura " + san + " no da el jaque o mate indicado en la línea comprobada.";
    if (ctx.fork) {
      // If the explanation mentions a specific capture in the hypothetical PV,
      // don't compress two moves of the same side into consecutive plies.
      const options = checked.filter((c) => hypothesisConsult(ctx, c)).map((c) => buildLine(ctx.fens[ctx.fork.from], c.legal, LINE_MAX));
      const prefix = answer.slice(0, m.index);
      const lines = options.map((line) => {
        const at = line.findIndex((st) => sanKey(localSan(st.san, ctx.lang)) === sanKey(san));
        return at >= 2 ? line.slice(0, at) : [];
      }).filter((line) => line.length > 0);
      if (lines.length && !lines.some((line) => {
        let start = 0;
        for (const st of line) {
          const escaped = sanKey(localSan(st.san, ctx.lang)).replace(/[.*+?^${}()|[\]\\]/g, "\\$&");
          const found = prefix.slice(start).match(new RegExp(`(?:^|[^\\p{L}\\p{N}])${escaped}(?![\\p{L}\\p{N}])`, "u"));
          if (!found) return false;
          start += found.index + found[0].length;
        }
        return true;
      })) return "Al citar " + san + ", incluye primero todas las jugadas intermedias de la misma variante, por orden.";
    }
  }
  for (const m of answer.matchAll(/\b(\d{1,3})(?:[.,]\d+)?\s*%/gu)) {
    if (!percentages.has(Number(m[1])) || /[.,]/.test(m[0])) return "Ese porcentaje no procede del análisis de Stockfish: " + m[0] + ".";
  }
  return "";
}

// Un problema del entrenamiento (3 dic, Pablo: «en el entrenamiento el tutor también podría funcionar»). La app
// manda en `start` y `moves` las jugadas del problema que ya están en el tablero, y aquí lo demás:
//   resto: lo que falta de la solución (UCI), desde la última posición; resuelto: ya la ha encontrado o la ha visto;
//   tema: el motivo táctico; intento: la jugada que probó y falló; dicho: lo que la app ya le explicó de ella.
// Mientras no esté resuelto, la solución es secreta: el profesor la conoce para que sus pistas apunten bien, pero
// no puede decirla ni enseñarla (parseAnswer lo comprueba).
export function addProblem(ctx, problem) {
  if (!problem || typeof problem !== "object") return;
  const last = ctx.fens[ctx.fens.length - 1];
  const rest = buildLine(last, (Array.isArray(problem.resto) ? problem.resto.map(String) : []).slice(0, REST_MAX), REST_MAX);
  const solved = problem.resuelto === true;
  const tried = UCI.test(String(problem.intento ?? "")) ? buildLine(last, [String(problem.intento)], 1) : [];
  ctx.problem = {
    at: ctx.fens.length - 1, rest, solved, tried: tried[0] || null,
    theme: String(problem.tema ?? "").replace(/[\r\n«»"]/g, " ").trim().slice(0, 60),
    told: String(problem.dicho ?? "").replace(/\s+/g, " ").trim().slice(0, 700),
  };
}

function legalList(fen, lang) {
  return new Chess(fen).moves({ verbose: true }).map((m) => `${localSan(m.san, lang)}=${m.from}${m.to}${m.promotion || ""}`).join(", ");
}

const pctFor = (e, side) => Math.round(side === "w" ? e.win : 100 - e.win);

// Lo que devuelve la herramienta: las jugadas con sus hechos, la valoración y cómo seguiría Stockfish.
export async function runTool(input, ctx, env) {
  const idx = Number.isInteger(input?.desde) ? input.desde : hypothesisOrigin(ctx);
  if (idx < 0 || idx >= ctx.fens.length) return { text: `Error: «desde» va de 0 a ${ctx.fens.length - 1}.` };
  if (ctx.hypothetical && idx !== hypothesisOrigin(ctx)) return { text: ctx.fork
    ? "Error: compara las dos jugadas desde la posición verificada anterior al enroque."
    : "Error: analiza la hipótesis desde la posición visible del alumno." };
  const where = ctx.shown && idx >= ctx.shown.first ? " (del ejemplo en pantalla)" : "";
  const fen = ctx.fens[idx];
  const ucis = Array.isArray(input?.jugadas) ? input.jugadas.map(String).slice(0, LINE_MAX) : [];
  if (ctx.fork && ![ctx.fork.proposed, ctx.fork.castle].includes(ucis[0])) {
    return { text: "Error: la comparación debe empezar por la alternativa preguntada o por el enroque real." };
  }
  const steps = buildLine(fen, ucis, LINE_MAX);
  if (steps.length !== ucis.length) {
    const bad = ucis[steps.length];
    const at = new Chess(fen);
    for (const s of steps) play(at, s.uci);
    if (ctx.proof) ctx.proof.checked.push({ from: idx, moves: ucis, validated: true, legal: [] });
    return { text: `Error: ${bad} no es legal en esa posición. Jugadas legales allí: ${legalList(at.fen(), ctx.lang)}.` };
  }
  const proof = { from: idx, moves: ucis, validated: false, legal: [...ucis] };
  if (ctx.proof) {
    ctx.proof.checked.push(proof);
    ctx.proof.boards.push(fen);
    rememberSteps(ctx, steps);
  }
  const end = new Chess(fen);
  for (const s of steps) play(end, s.uci);
  for (const s of steps) {
    ctx.allowed.add(s.from);
    ctx.allowed.add(s.to);
    for (const a of s.attacks) ctx.allowed.add(a.square);
    for (const a of s.attackedBy) ctx.allowed.add(a.square);
  }
  const lines = [`Desde la posición ${idx}${where}${idx === viewIndex(ctx) ? " (la que ve el alumno)" : ""}. ${situation(fen, ctx.player)}`];
  if (steps.length) lines.push(...steps.map((s, i) => describeStep(s, i, ctx.player, ctx.lang)));
  if (end.isCheckmate()) {
    proof.validated = true;
    lines.push("La posición final es jaque mate.");
    return { text: lines.join("\n") };
  }
  if (end.isDraw()) {
    proof.validated = true;
    lines.push("La posición final es tablas.");
    return { text: lines.join("\n") };
  }
  let E;
  try {
    E = await askEngine(end.fen(), env, null);
  } catch {
    lines.push("Stockfish no ha contestado: no afirmes nada de la valoración.");
    return { text: lines.join("\n") };
  }
  const cont = buildLine(end.fen(), chain(E.move, E.line), LINE_MAX);
  proof.validated = true;
  proof.legal.push(...cont.map((s) => s.uci));
  if (ctx.proof) {
    rememberSteps(ctx, cont);
    if (!ctx.fork) ctx.proof.percentages.add(pctFor(E, ctx.player));
  }
  for (const s of cont) {
    ctx.allowed.add(s.from);
    ctx.allowed.add(s.to);
  }
  const mate = E.mate !== null ? ` Hay mate en ${Math.abs(E.mate)} para las ${E.mate > 0 ? "blancas" : "negras"}.` : "";
  const advantage = E.cp > 0 ? "blancas" : E.cp < 0 ? "negras" : "ningún bando";
  lines.push(`Valoración de Stockfish (profundidad ${E.depth}, signo positivo para blancas): ${E.cp} centipeones; favorece a ${advantage}.${mate}`);
  if (!ctx.fork) lines.push(`Índice orientativo del alumno (${ctx.player === "w" ? "blancas" : "negras"}): ${pctFor(E, ctx.player)}%; no es una probabilidad real de ganar.`);
  if (cont.length) {
    lines.push(`Cómo seguiría (lo mejor para ambos, según Stockfish) — ${material(cont, ctx.player)}:`);
    lines.push(...cont.map((s, i) => describeStep(s, i, ctx.player, ctx.lang)));
  }
  return { text: lines.join("\n") };
}

function situation(fen, player) {
  const c = new Chess(fen);
  const turn = c.turn();
  const who = turn === player ? "le toca al alumno" : "le toca al rival";
  const check = c.isCheckmate() ? ", y es JAQUE MATE" : c.inCheck() ? `, y el rey de las ${turn === "w" ? "blancas" : "negras"} ESTÁ EN JAQUE` : ", sin jaque";
  return `Mueven las ${turn === "w" ? "blancas" : "negras"} (${who})${check}.`;
}

export function askPrompt(ctx, question, rating, previous = []) {
  const lang = ctx.lang;
  const gameLast = ctx.shown ? ctx.shown.first - 1 : ctx.fens.length - 1;
  const P = ctx.problem;
  // Lo que mira el alumno: el ejemplo en pantalla o, si no hay, la partida en directo.
  const now = ctx.fens[viewIndex(ctx)];
  const live = ctx.fens[gameLast];
  for (const sq of describeBoard(live).squares) ctx.allowed.add(sq);
  const board = describeBoard(now);
  for (const sq of board.squares) ctx.allowed.add(sq);
  for (const m of new Chess(now).moves({ verbose: true })) {
    ctx.allowed.add(m.from);
    ctx.allowed.add(m.to);
  }
  for (const d of [...ctx.done, ...(ctx.shownMoves || [])]) {
    ctx.allowed.add(d.uci.slice(0, 2));
    ctx.allowed.add(d.uci.slice(2, 4));
  }
  const stepSquares = (steps) => {
    for (const st of steps) {
      ctx.allowed.add(st.from);
      ctx.allowed.add(st.to);
      for (const x of st.attacks) ctx.allowed.add(x.square);
      for (const x of st.attackedBy) ctx.allowed.add(x.square);
    }
  };
  const secret = P && !P.solved;
  const system = [
    P
      ? "Eres el profesor de ajedrez de la app A Chess Way, sentado junto a tu alumno mientras resuelve un problema de táctica del entrenamiento (una posición de una partida real: el rival acaba de equivocarse y hay una solución)."
      : "Eres el profesor de ajedrez de la app A Chess Way, sentado junto a tu alumno mientras juega contra la app.",
    "El alumno te hace una pregunta (escrita o dictada por voz: puede venir con faltas o con las jugadas mal dichas; el dictado no sabe de ajedrez: «al fin» es «alfil», «peor» puede ser «peón», «reina» es la dama, «ce», «de», «e» son columnas). Contesta como un buen profesor: claro, cercano, de tú, sin regañar, y breve (2 a 4 frases).",
    "Reglas estrictas:",
    "- No calcules jugadas ni valores posiciones de cabeza. Para cualquier jugada o línea de la que vayas a hablar, usa antes la herramienta «analizar» (Stockfish) y basa tu respuesta en lo que devuelve.",
    "- No nombres casillas, piezas ni jugadas que no salgan en los datos o en lo que devuelve la herramienta.",
    ...(ctx.visible ? [
      "- El FEN visible y su inventario son la única referencia para «aquí» o «ahora». Las respuestas anteriores pueden contener errores: no son hechos comprobados.",
      "- Para capturas, amenazas, piezas o porcentajes, cita exclusivamente los hechos que devuelve analizar. Si Stockfish no responde, no inventes una valoración.",
      ...(ctx.fork ? [
        "- El tablero visible es posterior al enroque. Se ha recuperado del historial la posición exacta anterior: usa solo esa posición para comparar el enroque con la alternativa explícita.",
        "- No des porcentajes. Distingue la jugada real de cada continuación del motor: «una línea es…», nunca que el jugador hará esas jugadas. Si mencionas una secuencia táctica, incluye las respuestas intermedias de ambos colores.",
      ] : ctx.hypothetical ? ["- Esta es una hipótesis: llama a analizar con las jugadas concretas desde la posición visible antes de responder, aunque ya haya una respuesta anterior."] : []),
    ] : []),
    P
      ? "- Si la pregunta no es de ajedrez ni de este problema, contesta en una frase que solo puedes ayudar con el problema."
      : "- Si la pregunta no es de ajedrez ni de esta partida, contesta en una frase que solo puedes ayudar con la partida.",
    "- Si con la jugada del alumno el rival tiene algo mejor, dilo. Si la jugada del alumno era buena, explica por qué.",
    ...(P
      ? [
          secret
            ? "- EL ALUMNO TODAVÍA NO HA RESUELTO EL PROBLEMA. La solución es SECRETA: no digas la jugada que hay que hacer ni la casilla a la que va la pieza, ni la enseñes en «mostrar», aunque te la pida. Ayúdale a encontrarla él: qué mirar, qué pieza del rival está mal defendida o atada, qué idea táctica hay. Si te pide la solución, dile que para eso tiene debajo del tablero los botones de pista, de un paso y de solución, y dale tú una pista."
            : "- El problema ya está resuelto (o el alumno ha visto la solución): puedes explicar la solución entera, por qué funciona y por qué fallan otras jugadas.",
          "- Sí puedes explicar con todo detalle las jugadas que ya están en el tablero o en el ejemplo que mira (también las del rival: por qué las hace y qué pasa si hace otra cosa) y por qué falla una jugada que él proponga (analízala antes).",
          "- Habla SIEMPRE de la posición que el alumno tiene en pantalla (te la doy abajo). Si está mirando una variante o una posición anterior, «esto», «aquí», «la dama», «si como» se refieren a eso, no a la posición del problema. No mezcles las dos.",
        ]
      : [
          "- Nunca le digas qué jugar ahora si no te lo pide; si te pide ayuda para la jugada actual, dale una pista (qué mirar), no la jugada, salvo que la pida expresamente.",
          "- Habla SIEMPRE de la posición que el alumno tiene en pantalla (te la doy abajo). Si está mirando un ejemplo de la lección o una jugada anterior, «esto», «aquí», «el peón», «si como» se refieren a ese ejemplo, no a la partida en directo. No mezcles las dos: si mencionas la partida en directo, dilo claramente.",
        ]),
    "- No digas que hay jaque, mate o una amenaza si no sale en los datos de esa posición.",
    `- Escribe en ${LANGUAGES[lang]}, con la notación de ajedrez de ese idioma. Sin markdown ni emojis.`,
    "Cuando tengas la respuesta, devuelve SOLO un objeto JSON, sin nada antes ni después:",
    '{"respuesta": "tu texto", "mostrar": {"desde": número de posición, "jugadas": ["uci", ...]} o null}',
    "«mostrar» es una línea de 1 a 4 jugadas (UCI, ya analizadas con la herramienta) que la app enseñará en el tablero, moviendo las piezas y con flechas, mientras el alumno lee. Úsala cuando ayude a ver lo que explicas.",
  ].join("\n");
  const who = (c) => (c === ctx.player ? "ALUMNO" : "RIVAL");
  const hist = ctx.done.map((d, i) => `${i}→${i + 1}: ${who(d.color)} ${localSan(d.san, lang)} (${d.uci})`);
  const lines = [`Nivel del alumno: ${rating > 0 ? `unos ${rating} puntos` : "desconocido, trátalo como principiante"}.`];
  if (P) {
    // Las jugadas del problema, con sus hechos (qué captura, qué ataca, si da jaque): son pocas y evitan vueltas.
    const told = buildLine(ctx.fens[0], ctx.done.map((d) => d.uci), HISTORY_MAX);
    stepSquares(told);
    lines.push(
      `El alumno resuelve con ${ctx.player === "w" ? "blancas" : "negras"}.`,
      `PROBLEMA. Jugadas que ya están en el tablero (la posición 0 es la de antes de la primera; la del problema ahora es la ${gameLast}):`,
      told.length ? told.map((st, i) => `${i}→${i + 1}: ${describeStep(st, i, ctx.player, lang)}`).join("\n") : "(ninguna todavía)",
      `En el problema: ${situation(live, ctx.player)}`,
    );
    if (P.theme) lines.push(`Tema táctico del problema: «${P.theme}»${secret ? " (es una pista: insinúalo, y dilo si te pide una pista)" : ""}.`);
    if (secret) {
      stepSquares(P.rest);
      lines.push(
        "",
        P.rest.length
          ? `SOLUCIÓN SECRETA (el alumno NO la ha encontrado; desde la posición ${gameLast}). No la digas ni la enseñes:`
          : "El alumno todavía no ha resuelto el problema y no tienes la solución: no le digas qué jugar, ayúdale a mirar.",
        ...P.rest.map((st, i) => describeStep(st, i, ctx.player, lang)),
      );
    } else {
      lines.push("El problema ya está resuelto o el alumno ha visto la solución: las jugadas de arriba son la solución y puedes explicarla entera.");
      if (P.rest.length) {
        stepSquares(P.rest);
        lines.push(`Lo que falta de la solución (desde la posición ${gameLast}):`, ...P.rest.map((st, i) => describeStep(st, i, ctx.player, lang)));
      }
    }
    if (P.tried) {
      stepSquares([P.tried]);
      lines.push("", `El alumno acaba de probar aquí (posición ${gameLast}) una jugada que NO es la solución: ${describeStep(P.tried, 0, ctx.player, lang)}`);
    }
    if (P.told) {
      for (const m of P.told.matchAll(SQUARE)) ctx.allowed.add(m[1]);
      lines.push(`Lo que la app ya le ha explicado en pantalla (comprobado con el motor; no lo contradigas): «${P.told}»`);
    }
  } else {
    lines.push(
      `El alumno juega con ${ctx.player === "w" ? "blancas" : "negras"}.`,
      `PARTIDA EN DIRECTO. Últimas jugadas (la posición 0 es la de antes de la primera; la de ahora en la partida es la ${gameLast}):`,
      hist.length ? hist.join("\n") : "(ninguna todavía)",
      `En la partida en directo: ${situation(live, ctx.player)}`,
    );
  }
  if (ctx.shown) {
    const sh = ctx.shownMoves.map((d, i) => `${ctx.shown.first + i}→${ctx.shown.first + i + 1}: ${who(d.color)} ${localSan(d.san, lang)} (${d.uci})`);
    const end = ctx.shown.end ?? ctx.shown.last;
    lines.push(
      "",
      `LO QUE EL ALUMNO TIENE AHORA EN PANTALLA no es ${P ? "la posición del problema" : "la partida en directo"}: ${ctx.shown.label || "un ejemplo"}.`,
      `Posiciones del ejemplo: de la ${ctx.shown.first} a la ${end} (la ${ctx.shown.last} es la que ve${end > ctx.shown.last ? "; las siguientes son cómo sigue el ejemplo, que también puede recorrer" : ""}). Jugadas del ejemplo:`,
      sh.length ? sh.join("\n") : "(ninguna: es esa posición tal cual)",
    );
  }
  lines.push(
    "",
    `Posición que ve el alumno (número ${viewIndex(ctx)}): ${situation(now, ctx.player)}`,
    ...(ctx.visible ? [`FEN exacto del tablero visible: ${now}`] : []),
    board.text,
    `Jugadas legales en esa posición (notación=UCI): ${legalList(now, lang)}`,
  );
  if (ctx.fork) {
    const f = ctx.fork;
    lines.push(`Comparación pedida: posición ${f.from} ANTES del enroque (FEN exacto: ${ctx.fens[f.from]}). Desde ese mismo FEN compara ${f.proposed} con ${f.castle}. El tablero en pantalla es la posición posterior ${f.shown}.`);
  }
  const j = ctx.fork ? null : ctx.judged;
  if (j && typeof j === "object" && UCI.test(String(j.uci)) && VERDICT_ES[j.verdict]) {
    const nums = Number.isFinite(j.win_best) && Number.isFinite(j.win_played) && j.win_best >= 0 ? ` (según ese análisis, su probabilidad de ganar pasó de ${j.win_best}% a ${j.win_played}%)` : "";
    lines.push(
      "",
      `La app marcó la última jugada del alumno (${j.uci}) como «${VERDICT_ES[j.verdict]}», con el análisis de Stockfish${nums}. El alumno ve esa marca y es la valoración de la app: tu respuesta no puede contradecirla.`,
      `Si pregunta por la marca, explícala con esos números (cuánto bajó su probabilidad de ganar) y con lo que hacía mejor la mejor jugada. No digas que no es una ${VERDICT_ES[j.verdict]}, ni que «no es mala jugada», ni que «mirándola con más calma» es otra cosa. Si la herramienta te da cifras algo distintas (cada análisis llega a una profundidad), no las uses para corregir la marca.`,
    );
  }
  const prev = (Array.isArray(previous) ? previous : []).slice(-3);
  if (prev.length) {
    lines.push("", `Lo que ya te ha preguntado en ${P ? "este problema" : "esta partida"} (por si la pregunta sigue el hilo):`);
    for (const p of prev) lines.push(`- Alumno: «${String(p?.q ?? "").slice(0, 300)}» / Tú: «${String(p?.a ?? "").slice(0, 600)}»`);
  }
  lines.push("", `Pregunta del alumno: «${question}»`);
  const user = lines.join("\n");
  return { system, user };
}

// La jugada secreta de un problema sin resolver, tal como se escribiría (en el idioma del alumno y en inglés), si
// es reconocible en un texto: las de peón sin captura («e4») son solo una casilla y no se pueden distinguir.
// No cuenta si esa misma escritura ya está a la vista (una jugada hecha o del ejemplo en pantalla).
export function secretSans(ctx) {
  const key = secretMove(ctx);
  if (key < 0) return [];
  const mv = ctx.problem.rest[key];
  const bare = (x) => x.replace(/[+#]/g, "");
  const seen = new Set([...ctx.done, ...(ctx.shownMoves || [])].flatMap((d) => [bare(d.san), bare(localSan(d.san, ctx.lang))]));
  return [...new Set([bare(mv.san), bare(localSan(mv.san, ctx.lang))])].filter((x) => x.length >= 3 && !seen.has(x));
}

// Qué jugada de lo que falta de la solución es la que el alumno tiene que encontrar ahora: la primera suya (tras
// «Un paso» lo que falta empieza por la respuesta del rival). −1 si no hay secreto.
function secretMove(ctx) {
  const P = ctx.problem;
  return P && !P.solved ? P.rest.findIndex((st) => st.color === ctx.player) : -1;
}

export function parseAnswer(raw, ctx) {
  let data = null;
  try {
    data = JSON.parse(raw.slice(raw.indexOf("{"), raw.lastIndexOf("}") + 1));
  } catch {
    return null;
  }
  const answer = cleanText(data?.respuesta, ctx.allowed, 900);
  if (!answer) return null;
  const invalid = evidenceError(answer, ctx);
  if (invalid) return { invalid };
  // Un problema sin resolver: la respuesta no puede llevar escrita la jugada de la solución.
  if (secretSans(ctx).some((san) => answer.includes(san))) return { spoiler: true };
  let show = null;
  const m = data?.mostrar;
  if (m && typeof m === "object" && Array.isArray(m.jugadas)) {
    const idx = Number.isInteger(m.desde) ? m.desde : hypothesisOrigin(ctx);
    if (idx >= 0 && idx < ctx.fens.length && (!ctx.fork || idx === ctx.fork.from)) {
      const ucis = m.jugadas.map(String).slice(0, LINE_MAX);
      const steps = buildLine(ctx.fens[idx], ucis, LINE_MAX);
      // Ni enseñarla en el tablero: una línea que, desde la posición del problema, sigue la solución hasta la
      // jugada que el alumno tiene que encontrar, no sale.
      const key = secretMove(ctx);
      const spoils = key >= 0 && steps.length > key && sameSpot(ctx.fens[idx], ctx.fens[ctx.problem.at]) && ctx.problem.rest.slice(0, key + 1).every((st, i) => steps[i].uci === st.uci);
      const verified = (!ctx.fork || ucis[0] === ctx.fork.proposed) && (!ctx.proof || ctx.proof.checked.some((c) => c.from === idx && c.validated && ucis.every((u, i) => c.legal[i] === u)));
      if (steps.length && steps.length === ucis.length && !spoils && verified) {
        show = { from: idx, steps: publicLine(steps, ctx.player, "best", false) };
      }
    }
  }
  if (!show && ctx.fork) {
    const checked = ctx.proof.checked.find((c) => hypothesisConsult(ctx, c) && c.legal.length > 0);
    if (checked) {
      const steps = buildLine(ctx.fens[ctx.fork.from], checked.legal, LINE_MAX);
      if (steps.length) show = { from: ctx.fork.from, steps: publicLine(steps, ctx.player, "best", false) };
    }
  }
  return { answer, show };
}

// La misma posición (piezas, turno, enroques y al paso), sin mirar los contadores.
const sameSpot = (a, b) => String(a).split(" ").slice(0, 4).join(" ") === String(b).split(" ").slice(0, 4).join(" ");

export async function answerQuestion(input, env) {
  const question = String(input?.question ?? "").trim().slice(0, 400);
  if (question.length < 2) throw Object.assign(new Error("pregunta vacía"), { status: 400 });
  const moves = Array.isArray(input?.moves) ? input.moves.map(String) : [];
  let ctx;
  try {
    const { fens, done } = replay(String(input?.start ?? ""), moves);
    ctx = { fens, done, lang: String(input?.language ?? "es") in LANGUAGES ? String(input?.language ?? "es") : "es", allowed: new Set() };
  } catch (e) {
    throw Object.assign(new Error(e?.status ? e.message : "posición no válida"), { status: 400 });
  }
  ctx.player = input?.player === "b" ? "b" : "w";
  // El problema, antes que el ejemplo en pantalla: su solución sale de la última posición de las jugadas hechas.
  addProblem(ctx, input?.problema);
  addShown(ctx, input?.shown);
  setVisible(ctx, input?.visible_fen);
  const proposed = ctx.problem ? null : castleProposal(question);
  // Older clients sometimes sent only a fully replayable shown line. Do not
  // infer a board from a castling-shaped arrangement of king and rook alone.
  if (proposed && !ctx.visible && ctx.shown && ctx.shown.last > ctx.shown.first) {
    setVisible(ctx, ctx.fens[ctx.shown.last]);
  }
  ctx.fork = castleAlternative(ctx, proposed);
  if (proposed && !ctx.fork) {
    throw Object.assign(new Error("no consta la posición exacta anterior al enroque"), { status: 422 });
  }
  ctx.hypothetical = !!ctx.visible && (ctx.fork !== null || hypothetical(question, ctx.lang));
  ctx.judged = ctx.problem ? null : input?.judged;
  const rating = Math.max(0, Math.min(3500, Math.round(Number(input?.rating) || 0)));
  const { system, user } = askPrompt(ctx, question, rating, input?.previous);
  if (!env.ANTHROPIC_API_KEY) throw Object.assign(new Error("falta la clave en el servidor"), { status: 500 });
  const call = (body) => paid(env, body, {
    method: "POST",
    headers: { "content-type": "application/json", "anthropic-version": "2023-06-01", "x-api-key": env.ANTHROPIC_API_KEY },
    body: JSON.stringify(body),
  });
  const messages = [{ role: "user", content: user }];
  if (ctx.fork) {
    const f = ctx.fork;
    const [trial, castle] = await Promise.all([f.proposed, f.castle].map((uci) => runTool({ desde: f.from, jugadas: [uci] }, ctx, env)));
    messages[0].content += `\n\nVerificación automática de la alternativa (${f.proposed}):\n${trial.text}\n\nVerificación automática del enroque (${f.castle}):\n${castle.text}`;
  }
  const base = { model: env.MODEL_TUTOR || "claude-sonnet-5-5", max_tokens: Number(env.MAX_TOKENS_ASK || 1000), system, tools: [ASK_TOOL] };
  let tools = 0;
  let retried = 0;
  let uso = null;
  for (let round = 0; round <= TOOL_ROUNDS + 2; round++) {
    // En la última vuelta ya no se ofrece la herramienta: tiene que contestar.
    const body = { ...base, messages, ...(round >= TOOL_ROUNDS ? { tool_choice: { type: "none" } } : ctx.hypothetical && !ctx.proof.checked.some((c) => hypothesisConsult(ctx, c)) ? { tool_choice: { type: "any" } } : {}) };
    let r = await call({ ...body, thinking: { type: "disabled" } });
    if (r.status === 400 && !(await noCredit(r))) r = await call({ ...body, max_tokens: base.max_tokens + 2500 });
    // Anthropic rechaza (400) forzar la herramienta con tool_choice en las preguntas hipotéticas
    // (visto en producción el 20 dic 2026: toda pregunta «¿y si…?» con posición visible fallaba
    // al momento). Sin forzarla, el modelo la usa igual y la evidencia se sigue exigiendo abajo.
    if (r.status === 400 && body.tool_choice && !(await noCredit(r))) {
      const { tool_choice, ...sinForzar } = body;
      r = await call({ ...sinForzar, thinking: { type: "disabled" } });
      if (r.status === 400 && !(await noCredit(r))) r = await call({ ...sinForzar, max_tokens: base.max_tokens + 2500 });
    }
    if (!r.ok) throw (await noCredit(r)) ? noCreditError() : Object.assign(new Error(`api ${r.status}`), { status: 502 });
    const data = await r.json();
    uso = addUsage(uso, data.model || base.model, data.usage);
    const content = data.content || [];
    const uses = content.filter((c) => c.type === "tool_use");
    if (!uses.length || round >= TOOL_ROUNDS) {
      const text = content.filter((c) => c.type === "text").map((c) => c.text).join("");
      const out = parseAnswer(text, ctx);
      if (out && !out.spoiler && !out.invalid) return { ...out, tools, _uso: uso };
      // Una segunda oportunidad: casillas que no salen en los datos (o sin el JSON). Se le dice cuáles.
      const strange = [...new Set([...text.matchAll(SQUARE)].map((m) => m[1]).filter((sq) => !ctx.allowed.has(sq)))];
      // Dos oportunidades para corregirse; después, error (con el motivo, para el registro).
      if (retried >= 2) throw Object.assign(new Error(out?.spoiler ? "respuesta con la solución" : "respuesta sin forma"), { status: 502, detail: { stop_reason: data.stop_reason ?? null, strange, text: out?.spoiler ? "" : text.slice(0, 300) } });
      retried += 1;
      messages.push({ role: "assistant", content });
      messages.push({ role: "user", content: out?.spoiler
        ? "Tu respuesta dice la jugada de la solución, y el alumno todavía no ha resuelto el problema. Reescríbela como una pista (qué mirar, qué idea hay), sin decir la jugada ni la casilla a la que va, y devuelve el JSON."
        : out?.invalid
        ? out.invalid + " Corrige la respuesta usando únicamente los hechos verificados y devuelve el JSON."
        : strange.length
        ? `Tu respuesta nombra casillas que no salen en los datos ni en lo analizado: ${strange.join(", ")}. Analízalas con la herramienta o quítalas, y devuelve el JSON.`
        : "Devuelve la respuesta en el JSON pedido, sin nada más." });
      continue;
    }
    messages.push({ role: "assistant", content });
    const results = [];
    for (const u of uses) {
      tools += 1;
      const res = u.name === ASK_TOOL.name ? await runTool(u.input, ctx, env) : { text: "Herramienta desconocida." };
      results.push({ type: "tool_result", tool_use_id: u.id, content: res.text });
    }
    messages.push({ role: "user", content: results });
  }
  throw Object.assign(new Error("sin respuesta"), { status: 502 });
}

