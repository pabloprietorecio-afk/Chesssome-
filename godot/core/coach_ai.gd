class_name CoachAI
extends Node
## Profesor IA durante las partidas (premium). Corrige los errores del jugador mientras juega, con la voz de un
## profesor.
##
## Reparto del trabajo (docs/profesor-ia.md):
##   - **Qué** ha pasado lo decide la app, con hechos comprobados en el tablero (GameReview.analyze_move: mate que se
##     escapa, mate permitido, pieza a tiro, captura que no se hizo). La IA no calcula jugadas ni evalúa posiciones:
##     los modelos de lenguaje se equivocan a menudo en ajedrez.
##   - **Cómo** se cuenta lo redacta la IA (Claude Haiku): una explicación corta y cercana, a la medida del nivel.
##   - Comprobación de la respuesta: si nombra una casilla que no está en los hechos, se descarta y se enseña el
##     texto comprobado. Sin red, sin clave o con error, también.
##
## Conexión (data/coach_ai.json):
##   - "endpoint" vacío: llamada directa a la API de Claude con la clave de prueba que se pega en Opciones. Solo en
##     compilaciones de depuración: una clave dentro de un APK publicado la puede sacar cualquiera.
##   - "endpoint" con una URL: el servidor propio (worker/, Cloudflare Workers) recibe solo los hechos, construye
##     la petición y le pone la clave. La app nunca tiene la clave.
##
## Datos que salen del móvil: la posición (FEN), la jugada, los hechos comprobados, el nivel aproximado y el idioma.
## Nada personal. Nunca en el nivel Kids (Premium.coach_applies).

signal answered(run: int, ply: int, text: String, from_ai: bool)
## Tutor con Stockfish (worker/src/tutor.js): la valoración de una jugada y, aparte, la lección de Claude.
## `data` vacío = no ha llegado (sin red, tiempo agotado o respuesta rara): vale el motor local.
signal judged(run: int, gen: int, data: Dictionary)
signal lesson_ready(run: int, gen: int, data: Dictionary)
## Respuesta a una pregunta libre ({answer, show} o {_error: código HTTP, 0 sin conexión}).
signal asked(run: int, gen: int, data: Dictionary)
## Respuesta del asistente ({say, actions} o {_error}).
signal assisted(gen: int, data: Dictionary)
## El servidor manda el estado de la cuenta (Premium y cupo) con cada explicación, al darse de alta una compra o
## al consultarlo: la app lo guarda (Premium.set_status).
signal quota(status: Dictionary)
## Pruebas: sustituye al servidor en premium_call (path, payload) -> estado.
var fake_premium: Callable
## Elo de juego del jugador (para la curva de puntos esperados de las chapas). Lo pone la app al empezar la partida.
var player_elo := DEFAULT_ELO

const CONFIG := "res://data/coach_ai.json"
## Una casilla suelta o dentro de una jugada («Cxf5+», «exd5»): delante puede ir una pieza o la «x» de captura,
## pero no otra letra minúscula (así «abc1» no cuenta).
const SQUARE := "(?<![a-wyz])([a-h][1-8])(?![0-9])"

var cfg: Dictionary = {}
var busy := false
## Peticiones hechas en esta sesión (para las pruebas y para vigilar el gasto).
var calls := 0
## Pruebas: las preguntas no salen a la red y la respuesta la pone la prueba (llamando a la app directamente).
var hold_questions := false
## Pruebas: lo último que se mandó (o se iba a mandar) al pedir una lección o hacer una pregunta.
var last_sent := {}


func _init() -> void:
	cfg = load_config()
	# Con el ejecutable del editor (las pruebas y las capturas de la CI), sin servidor: las 5 partidas gratis harían
	# que cualquier prueba con una partida llamase a Stockfish y a Claude (y gastase). El móvil no lleva «editor».
	if OS.has_feature("editor"):
		cfg.erase("tutor")
		cfg["endpoint"] = ""
	# Versión de Steam: sin IA ni servidor (Edicion). El tutor valora con Stockfish en el PC y explica con los textos
	# comprobados de la app.
	if Edicion.offline():
		cfg = {}


static func load_config() -> Dictionary:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(CONFIG))
	return parsed if parsed is Dictionary else {}


## Dirección del tutor con Stockfish ("" = no hay: solo el motor local).
static func tutor_url(config: Dictionary) -> String:
	return str(config.get("tutor", ""))


const VERDICTS := ["brilliant", "best", "excellent", "good", "inaccuracy", "mistake", "blunder", "miss"]


## La respuesta del tutor tiene la forma esperada: una valoración conocida y la línea de la jugada, paso a paso.
static func remote_ok(data: Dictionary, fen: String = "", uci: String = "") -> bool:
	if not VERDICTS.has(str(data.get("verdict", ""))) or not (data.get("lines") is Dictionary):
		return false
	var lines: Dictionary = data["lines"]
	var root_fen := fen
	for key: String in ["played", "best"]:
		if not (lines.get(key) is Array):
			return false
		var expected := root_fen
		for i in (lines[key] as Array).size():
			var step: Variant = lines[key][i]
			if not (step is Dictionary):
				return false
			var step_fen := str(step.get("fen", ""))
			var step_uci := str(step.get("uci", ""))
			# No aceptar FEN arbitrarios: todos los pasos se encadenan desde la posición solicitada.
			if step_fen == "" or step_uci.length() < 4:
				return false
			if expected == "":
				expected = step_fen
				root_fen = expected
			var pos := Chess.from_fen(expected)
			# chess.js omite la casilla de captura al paso cuando no hay captura legal.
			var actual_parts := step_fen.split(" ", false)
			var expected_parts := pos.fen().split(" ", false)
			if actual_parts.size() != 6 or actual_parts[0] != expected_parts[0] or actual_parts[1] != expected_parts[1] or actual_parts[2] != expected_parts[2] or actual_parts[4] != expected_parts[4] or actual_parts[5] != expected_parts[5]:
				return false
			if actual_parts[3] != expected_parts[3]:
				for legal: int in pos.legal_moves():
					if (legal >> 15) == Chess.F_EN_PASSANT:
						return false
				if actual_parts[3] != "-":
					return false
			if i == 0 and key == "played" and uci != "" and step_uci != uci:
				return false
			if i == 0 and key == "best" and step_uci != str(data.get("best", "")):
				return false
			var m := pos.find_uci(step_uci)
			if m < 0:
				return false
			pos.apply(m)
			expected = pos.fen()
	return not (lines["played"] as Array).is_empty()


## Casillas que un texto nombra sueltas («el peón de e5»), en orden y sin repetir. Las que van dentro de una jugada
## («Cge2», «Dxe5») no cuentan: esas ya las marca la propia jugada.
static func squares_in(text: String) -> Array:
	var re := RegEx.create_from_string("(?<![A-Za-z0-9])[a-h][1-8](?![A-Za-z0-9])")
	var out: Array = []
	for m in re.search_all(text):
		if not out.has(m.get_string()):
			out.append(m.get_string())
	return out


## De las casillas que nombra un texto, las que tienen una pieza atacada por el bando contrario: esas son las que
## parpadean en rosa (la pieza amenazada de la que se habla). La que ataca no: Pablo vio parpadear la dama de b4 en
## «la dama de b4 lo ataca» y no se entendía (21 nov).
static func threatened(pos: Chess, names: Array) -> Array:
	var out: Array = []
	for name: Variant in names:
		var sq := Chess.sq_index(str(name))
		if sq < 0 or out.has(sq) or pos.b[sq] == 0:
			continue
		if pos.attacked(sq, 1 - Chess.color_of(pos.b[sq])):
			out.append(sq)
	return out


## Flechas del tutor ({from: "g1", to: "e2", tone}) como las quiere el tablero (casillas por índice).
static func board_arrows(step: Dictionary) -> Array:
	var out: Array = []
	var raw: Variant = step.get("arrows", [])
	if not (raw is Array):
		return out
	for a: Variant in raw:
		if not (a is Dictionary):
			continue
		var from := str((a as Dictionary).get("from", ""))
		var to := str((a as Dictionary).get("to", ""))
		if from.length() != 2 or to.length() != 2:
			continue
		var tone := str((a as Dictionary).get("tone", "info"))
		out.append({"from": Chess.sq_index(from), "to": Chess.sq_index(to), "tone": tone if ["good", "bad", "info"].has(tone) else "info"})
	return out


## Lo que se manda para pedir la lección de una jugada ya valorada.
static func lesson_payload(lesson: Dictionary, rating: float, language: String) -> Dictionary:
	var lines: Dictionary = lesson.get("lines", {})
	var ucis := func(steps: Variant) -> Array:
		var out: Array = []
		if steps is Array:
			for s: Variant in steps:
				out.append(str((s as Dictionary).get("uci", "")))
		return out
	return {
		"fen": str(lesson.get("fen", "")), "uci": str(lesson.get("uci", "")),
		"played": ucis.call(lines.get("played", [])), "best": ucis.call(lines.get("best", [])),
		"verdict": str(lesson.get("verdict", "good")), "win_best": int(lesson.get("win_best", -1)), "win_played": int(lesson.get("win_played", -1)),
		"rating": int(round(rating)), "language": language,
	}


## Cómo se llamaría ahora: "server" (servidor propio), "direct" (clave de prueba) o "" (no se puede: se queda el
## texto comprobado).
static func endpoint_mode(config: Dictionary, key: String, debug: bool) -> String:
	if str(config.get("endpoint", "")) != "":
		return "server"
	if debug and key.strip_edges() != "":
		return "direct"
	return ""


## Si el motor ve la jugada tan buena como la mejor (hasta estas centésimas de peón), se le cree aunque deje
## material a tiro: o hay compensación o se perdía igual.
const TRUST_LOSS := 30
const RANK := {"only": 0, "best": 0, "excellent": 1, "good": 1, "inaccuracy": 2, "mistake": 3, "blunder": 4}


## Valoración de una jugada para el profesor en vivo. Junta dos vistas:
##   - el motor de la app (GameDetail.entry): la mejor, buena, imprecisión, error, error grave. Sus umbrales son
##     anchos y su valoración mezcla material y posición: un peón regalado puede salirle «buena» (pierde 1 peón
##     pero «gana» desarrollo; partida de Pablo, 21-11: 12.Cge2 dejando e5 a la dama).
##   - lo que se ve en el tablero a una jugada vista (GameReview.analyze_move): pieza o peón a tiro, captura gratis
##     que no se hizo, mates en una. Si lo hay y el motor no ve la jugada casi igual que la mejor, la valoración
##     sube como mínimo a imprecisión (un peón) o error (una pieza), y la explicación es la de ese hecho, que dice
##     qué quedó a tiro y qué jugada lo evitaba.
## Devuelve la entrada de GameDetail con «short» (para la tarjeta), «full» (ventana) y, si subió, «raised».
static func judge(fen: String, uci: String, color: int, ply: int, seconds: float) -> Dictionary:
	var pos := Chess.from_fen(fen)
	var m := pos.find_uci(uci)
	if m < 0:
		return {}
	var e := GameDetail.entry(Bot.new(4), pos, m, color, ply, seconds)
	var paras: Array = e.get("paras", [])
	e["full"] = " ".join(paras).strip_edges()
	# En la tarjeta, lo que importa: qué permite y cuál era la mejor (sin la primera frase, que cuenta tu jugada).
	e["short"] = " ".join(paras.slice(1)).strip_edges() if paras.size() > 1 else str(e["full"])
	var verdict := str(e.get("verdict", ""))
	if int(RANK.get(verdict, 0)) == 0 or int(e.get("loss", 0)) <= TRUST_LOSS:
		return e
	var moment := GameReview.analyze_move(fen, uci, ply)
	if moment.is_empty():
		return e
	var least := material_floor(moment, pos, m)
	if int(RANK[least]) > int(RANK.get(verdict, 0)):
		e["verdict"] = least
		e["raised"] = true
	e["moment"] = str(moment["kind"])
	e["full"] = str(moment["text"])
	e["short"] = str(moment["text"])
	var better := pos.find_uci(str(moment.get("better", "")))
	if better >= 0:
		e["best_san"] = SanEs.san(pos, better)
		e["best_uci"] = Chess.uci(better)
	return e


## Valoración mínima por lo que se pierde a la vista: un peón, imprecisión; una pieza, error; un mate, error grave.
static func material_floor(moment: Dictionary, pos: Chess, m: int) -> String:
	match str(moment.get("kind", "")):
		"allowed_mate":
			return GameDetail.BLUNDER
		"missed_mate":
			return GameDetail.MISTAKE
		"hang":
			return GameDetail.MISTAKE if -GameReview.net(pos, m) >= 300 else GameDetail.INACCURACY
		"missed_capture":
			var better := pos.find_uci(str(moment.get("better", "")))
			var gain := (GameReview.net(pos, better) if better >= 0 else 0) - GameReview.net(pos, m)
			return GameDetail.MISTAKE if gain >= 300 else GameDetail.INACCURACY
	return GameDetail.GOOD


## Hechos de un error para el profesor. `moment`: lo que devuelve GameReview.analyze_move.
static func facts_for(moment: Dictionary, played_san: String, better_san: String, rating: float, language: String) -> Dictionary:
	return {
		"fen": str(moment.get("fen", "")),
		"kind": str(moment.get("kind", "")),
		"played": played_san,
		"better": better_san,
		"verified": str(moment.get("text", "")),
		"rating": int(round(rating)),
		"language": language,
	}


static func level_words(rating: int) -> String:
	if rating <= 0:
		return "nivel desconocido: trátalo como principiante"
	if rating < 1000:
		return "principiante (unos %d puntos)" % rating
	if rating < 1500:
		return "aficionado (unos %d puntos)" % rating
	if rating < 1900:
		return "jugador de club (unos %d puntos)" % rating
	return "jugador fuerte (unos %d puntos)" % rating


const KIND_WORDS := {
	"missed_mate": "tenía jaque mate en una jugada y no lo dio",
	"allowed_mate": "su jugada permite al rival dar jaque mate en una",
	"hang": "su jugada deja material a tiro: el rival puede capturar y ganarlo",
	"missed_capture": "podía capturar una pieza mal defendida y ganar material, y no lo hizo",
	"inaccuracy": "su jugada es imprecisa: había otra claramente mejor",
	"mistake": "su jugada es un error: según el análisis de la app pierde ventaja o material",
	"blunder": "su jugada es un error grave: según el análisis de la app pierde mucho material o permite un mate",
}


## Cuerpo de la petición a la API de mensajes de Claude.
static func build_body(facts: Dictionary, config: Dictionary) -> Dictionary:
	var lang := str(facts.get("language", "es"))
	var lang_name := str(Loc.NAMES.get(lang, "Español"))
	var system := "\n".join([
		"Eres el profesor de ajedrez de la app A Chess Way. Tu alumno juega una partida contra la app y acaba de cometer un error.",
		"Tu trabajo es explicárselo como un buen profesor: claro, cercano y breve, sin regañar.",
		"Reglas estrictas:",
		"- Usa SOLO los hechos que te doy. Están comprobados en el tablero. No calcules jugadas ni evalúes la posición por tu cuenta.",
		"- No nombres ninguna casilla ni jugada que no aparezca en los hechos.",
		"- Como mucho 3 frases. Termina con un consejo práctico para la próxima jugada.",
		"- Adapta el vocabulario al nivel del alumno.",
		"- Escribe en %s, con la notación de ajedrez de ese idioma. Sin markdown, sin listas, sin emojis." % lang_name,
	])
	var user := "\n".join([
		"Nivel del alumno: %s." % level_words(int(facts.get("rating", 0))),
		"Posición antes de su jugada (FEN): %s" % str(facts.get("fen", "")),
		"Jugada del alumno: %s" % str(facts.get("played", "")),
		"Qué ha pasado: %s." % str(KIND_WORDS.get(str(facts.get("kind", "")), "error")),
		"Jugada mejor (comprobada): %s" % (str(facts.get("better", "")) if str(facts.get("better", "")) != "" else "no indicada"),
		"Explicación comprobada (redáctala con tus palabras, sin añadir nada): %s" % str(facts.get("verified", "")),
	])
	return {
		"model": str(config.get("model", "claude-haiku-5-5")),
		"max_tokens": int(config.get("max_tokens", 220)),
		"system": system,
		"messages": [{"role": "user", "content": user}],
		# Solo hay que redactar: sin razonamiento previo, que gastaría los tokens antes de escribir.
		"thinking": {"type": "disabled"},
	}


## Casillas que la IA puede nombrar: las de los hechos (texto comprobado y jugadas).
static func allowed_squares(facts: Dictionary) -> Dictionary:
	var out := {}
	var re := RegEx.create_from_string(SQUARE)
	for field: String in ["verified", "played", "better"]:
		for m in re.search_all(str(facts.get(field, ""))):
			out[m.get_string(1)] = true
	return out


## La respuesta vale si no está vacía, no es enorme y no nombra casillas fuera de los hechos.
static func answer_ok(text: String, facts: Dictionary) -> bool:
	var t := text.strip_edges()
	if t.length() < 10 or t.length() > 700:
		return false
	var allowed := allowed_squares(facts)
	var re := RegEx.create_from_string(SQUARE)
	for m in re.search_all(t):
		if not allowed.has(m.get_string(1)):
			return false
	return true


## Texto de la respuesta de la API de mensajes ("" si no se entiende).
static func parse_answer(body: String) -> String:
	var data: Variant = JSON.parse_string(body)
	if not (data is Dictionary):
		return ""
	var content: Variant = (data as Dictionary).get("content", [])
	if not (content is Array):
		return ""
	var parts: Array[String] = []
	for c: Variant in content:
		if c is Dictionary and str((c as Dictionary).get("type", "")) == "text":
			parts.append(str((c as Dictionary)["text"]))
	return "".join(parts).strip_edges()


## Pide la explicación. Siempre acaba emitiendo `answered`: con el texto de la IA si llega y es válido; si no, con
## el texto comprobado (from_ai = false).
func ask(facts: Dictionary, run: int, ply: int) -> void:
	var verified := str(facts.get("verified", ""))
	var how := endpoint_mode(cfg, Premium.test_key, Premium.test_allowed())
	if how == "" or busy:
		answered.emit(run, ply, verified, false)
		return
	busy = true
	calls += 1
	var url := str(cfg.get("endpoint", "")) if how == "server" else str(cfg.get("api_url", "https://api.anthropic.com/v1/messages"))
	var headers := PackedStringArray(["content-type: application/json", "anthropic-version: 2023-06-01"])
	if how == "direct":
		headers.append("x-api-key: " + Premium.test_key.strip_edges())
	var req := HTTPRequest.new()
	req.timeout = float(cfg.get("timeout_s", 20))
	add_child(req)
	# Al servidor propio (worker/) solo van los hechos: el prompt lo construye él, con la clave.
	var payload: Dictionary = {"facts": facts} if how == "server" else build_body(facts, cfg)
	var err := req.request(url, headers, HTTPClient.METHOD_POST, JSON.stringify(payload))
	if err != OK:
		req.queue_free()
		busy = false
		answered.emit(run, ply, verified, false)
		return
	var r: Array = await req.request_completed
	req.queue_free()
	busy = false
	var code := int(r[1])
	var text := parse_answer((r[3] as PackedByteArray).get_string_from_utf8()) if code == 200 else ""
	if code != 200:
		push_warning("Profesor IA: respuesta %d" % code)
	if text != "" and answer_ok(text, facts):
		answered.emit(run, ply, text, true)
	else:
		answered.emit(run, ply, verified, false)


## POST con JSON; devuelve el diccionario de la respuesta o {} (sin red, error o respuesta que no es un objeto).
func _post(url: String, payload: Dictionary, seconds: float) -> Dictionary:
	var req := HTTPRequest.new()
	req.timeout = seconds
	add_child(req)
	var err := req.request(url, PackedStringArray(["content-type: application/json"]), HTTPClient.METHOD_POST, JSON.stringify(payload))
	if err != OK:
		req.queue_free()
		return {"_error": 0}
	var r: Array = await req.request_completed
	req.queue_free()
	if int(r[0]) != HTTPRequest.RESULT_SUCCESS or int(r[1]) != 200:
		if int(r[1]) != 0:
			push_warning("Tutor: respuesta %d" % int(r[1]))
		var err_out := {"_error": int(r[1])}
		# 402 (sin cupo): el motivo («premium» o «cupo») y el cupo, para ofrecer Premium o una recarga.
		var body: Variant = JSON.parse_string((r[3] as PackedByteArray).get_string_from_utf8()) if int(r[1]) != 0 else null
		if body is Dictionary and (body as Dictionary).get("detail") is Dictionary:
			var detail: Dictionary = body["detail"]
			err_out["_motivo"] = str(detail.get("motivo", ""))
			if detail.get("cupo") is Dictionary:
				quota.emit(detail["cupo"])
		return err_out
	var data: Variant = JSON.parse_string((r[3] as PackedByteArray).get_string_from_utf8())
	if data is Dictionary and (data as Dictionary).get("cupo") is Dictionary:
		quota.emit(data["cupo"])
	return data if data is Dictionary else {}


## Estado de la cuenta en el servidor (Premium, cupo) y alta de compras: /premium/estado, /premium/alta,
## /premium/recarga. Devuelve el estado o {"_error": código}.
func premium_call(path: String, payload: Dictionary) -> Dictionary:
	if fake_premium.is_valid():
		var faked: Dictionary = await fake_premium.call(path, payload)
		if not faked.has("_error"):
			quota.emit(faked)
		return faked
	var url := tutor_url(cfg)
	if url == "":
		return {"_error": -1}
	var body := payload.duplicate()
	body["cuenta"] = Premium.account_id()
	var data := await _post(url.trim_suffix("/tutor") + path, body, 20.0)
	if not data.has("_error"):
		quota.emit(data)
	return data


## Pide a Stockfish (por el servidor) la valoración de una jugada. Siempre acaba emitiendo `judged`.
## `engine`: los análisis de Stockfish ya hechos en el móvil ({A, B}, forma de LocalEngine): el servidor solo
## prepara las líneas y sus flechas, sin volver a analizar. Si el servidor no contesta, la valoración se hace aquí
## mismo con esos análisis (local_judge): las chapas salen igual sin conexión.
## `prev`: probabilidad de ganar del alumno tras su jugada anterior (−1 si no hay): para distinguir la oportunidad
## perdida del error.
func judge_remote(fen: String, uci: String, run: int, gen: int, engine: Dictionary = {}, prev: int = -1) -> void:
	var url := tutor_url(cfg)
	var data := {}
	if url != "":
		calls += 1
		var payload := {"fen": fen, "uci": uci, "rating": roundi(player_elo)}
		if prev >= 0:
			payload["prev"] = prev
		if not engine.is_empty():
			payload["engine"] = engine
		data = await _post(url, payload, float(cfg.get("tutor_timeout_s", 7)))
	if not remote_ok(data, fen, uci) and not engine.is_empty():
		data = local_judge(fen, uci, engine.get("A", {}), engine.get("B", {}), prev, player_elo)
	judged.emit(run, gen, data if remote_ok(data, fen, uci) else {})


# ---------------------------------------------------------------- valoración con el Stockfish del móvil

## Probabilidad de ganar (0–100) a partir de centésimas de peón: la fórmula de Lichess (ya solo para lo que no es
## una chapa; las chapas usan los puntos esperados por nivel, `expected`).
static func win_pct(cp: float) -> float:
	return 50.0 + 50.0 * (2.0 / (1.0 + exp(-0.00368208 * cp)) - 1.0)


## Puntos esperados según el nivel (22 nov, como chess.com: la evaluación del motor y el Elo de quien juega). La
## tabla (data/curva_puntos.json) está medida con partidas de Lichess (tools/curva/) y es la misma del servidor
## (worker/src/puntos.js).
const DEFAULT_ELO := 1500.0
static var _curve := {}


static func _curve_table() -> Dictionary:
	if _curve.is_empty():
		var data: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://data/curva_puntos.json"))
		_curve = data if data is Dictionary else {}
	return _curve


static func _along(xs: Array, x: float) -> Array:
	if x <= float(xs[0]):
		return [0, 0, 0.0]
	var last := xs.size() - 1
	if x >= float(xs[last]):
		return [last, last, 0.0]
	var i := 0
	while float(xs[i + 1]) < x:
		i += 1
	return [i, i + 1, (x - float(xs[i])) / (float(xs[i + 1]) - float(xs[i]))]


## Puntos esperados (0–100) del jugador de `elo` con la evaluación `cp` desde su lado, o mate (`mate` ≠ 0, positivo a
## su favor).
static func expected(cp: float, mate: int, elo: float = DEFAULT_ELO) -> float:
	var t := _curve_table()
	if t.is_empty():
		return 100.0 if mate > 0 else (0.0 if mate < 0 else win_pct(cp))
	if elo < 100.0 or elo > 3500.0:
		elo = DEFAULT_ELO
	var e: Array = _along(t["elos"], elo)
	if mate != 0:
		var row: Array = t["mate_a_favor"] if mate > 0 else t["mate_en_contra"]
		return 100.0 * lerpf(float(row[e[0]]), float(row[e[1]]), e[2])
	var c: Array = _along(t["cp"], cp)
	var rows: Array = t["puntos"]
	var at := func(i: int) -> float: return lerpf(float(rows[i][c[0]]), float(rows[i][c[1]]), c[2])
	return 100.0 * lerpf(at.call(e[0]), at.call(e[1]), e[2])


## Puntos esperados del jugador `player` (0 blancas, 1 negras) según un análisis (forma de LocalEngine / chess-api.com:
## valores desde las blancas).
static func expected_for(e: Dictionary, player: int, elo: float = DEFAULT_ELO) -> float:
	var sign := 1 if player == 0 else -1
	if e.get("mate") != null and int(e["mate"]) != 0:
		return expected(0.0, int(e["mate"]) * sign, elo)
	return expected(float(e.get("centipawns", 0)) * sign, 0, elo)


## Probabilidad de ganar de las blancas según un análisis (con la curva por nivel, para un jugador medio).
static func white_win(e: Dictionary) -> float:
	return expected_for(e, 0, DEFAULT_ELO)


## Centipeones desde el lado del jugador (mate: ±10000).
static func cp_for(e: Dictionary, player: int) -> float:
	var sign := 1 if player == 0 else -1
	if e.get("mate") != null and int(e["mate"]) != 0:
		return 10000.0 if int(e["mate"]) * sign > 0 else -10000.0
	return float(e.get("centipawns", 0)) * sign


## --- Red de seguridad del material (igual que worker/src/puntos.js) ---

const MATERIAL := [0, 1, 3, 3, 5, 9, 0]


static func _balance(pos: Chess, player: int) -> int:
	var s := 0
	for p: int in pos.b:
		if p != 0:
			s += (1 if Chess.color_of(p) == player else -1) * int(MATERIAL[Chess.type_of(p)])
	return s


## Material del jugador al final de una línea, sin cortar a mitad de un cambio: {bal, plies} o {}.
static func material_after(fen: String, ucis: Array, player: int, max_plies: int = 10) -> Dictionary:
	var pos := Chess.from_fen(fen)
	var plies: Array = []
	for u: Variant in ucis.slice(0, max_plies):
		var m := pos.find_uci(str(u))
		if m < 0:
			break
		var capture := pos.b[Chess.move_to(m)] != 0 or (m >> 15) == Chess.F_EN_PASSANT
		pos.apply(m)
		plies.append({"bal": _balance(pos, player), "capture": capture})
	if plies.is_empty():
		return {}
	var last: Dictionary = plies[-1]
	var settled := true
	if bool(last["capture"]):
		var target := Chess.sq_index(str(ucis[plies.size() - 1]).substr(2, 2))
		for reply: int in pos.legal_moves():
			if Chess.move_to(reply) == target and pos.b[target] != 0:
				settled = false
				break
	return {"bal": int(last["bal"]), "plies": plies.size(), "settled": settled}


## Nota mínima por material perdido sin compensación (el motor confirma al menos 1,5 peones): dos peones o más,
## «error»; torre o dama, «error grave» (como worker/src/puntos.js).
static func material_min_verdict(loss: int, cp_drop: float) -> String:
	if cp_drop < 150.0:
		return ""
	if loss >= 5:
		return "blunder"
	if loss >= 2:
		return "mistake"
	return ""


const _RANK := {"best": 0, "brilliant": 0, "excellent": 1, "good": 1, "inaccuracy": 2, "mistake": 3, "blunder": 4}


static func at_least(verdict: String, floor: String) -> String:
	if floor == "" or verdict == "best" or verdict == "brilliant":
		return verdict
	return floor if int(_RANK.get(floor, 0)) > int(_RANK.get(verdict, 0)) else verdict


## Umbrales de chess.com sobre los puntos esperados perdidos (igual que verdictFor en worker/src/tutor.js).
static func verdict_for(drop: float, is_best: bool, allows_mate: bool, missed_mate: bool) -> String:
	if is_best:
		return "best"
	if allows_mate or drop >= 20.0:
		return "blunder"
	if drop >= 10.0 or missed_mate:
		return "mistake"
	if drop >= 5.0:
		return "inaccuracy"
	return "good" if drop >= 2.0 else "excellent"


# Tablas comprobables con la posición (la repetición requiere el historial de la partida).
static func terminal_draw(pos: Chess) -> bool:
	if pos.is_stalemate() or pos.half >= 100:
		return true
	var minors := 0
	var bishop_color := -1
	var bishops_only := true
	for sq in 64:
		var piece := Chess.type_of(pos.b[sq])
		if piece == 0 or piece == Chess.KING:
			continue
		if piece != Chess.BISHOP and piece != Chess.KNIGHT:
			return false
		minors += 1
		if piece == Chess.KNIGHT:
			bishops_only = false
		else:
			var shade := (sq % 8 + (sq >> 3)) % 2
			if bishop_color >= 0 and shade != bishop_color:
				bishops_only = false
			bishop_color = shade
	return minors <= 1 or bishops_only


## La valoración entera en el móvil, con la misma forma que la del servidor (sin «brillante» ni las flechas de
## amenazas: esas las pone el servidor cuando hay conexión).
# Un score ausente nunca equivale a una posición igualada y una PV no empieza en otra jugada.
static func valid_engine(pos: Chess, e: Dictionary) -> bool:
	if pos.find_uci(str(e.get("move", ""))) < 0:
		return false
	var mate: Variant = e.get("mate")
	var cp: Variant = e.get("centipawns")
	var has_mate := (mate is int or mate is float) and is_finite(float(mate)) and float(mate) != 0.0
	var has_cp := (cp is int or cp is float) and is_finite(float(cp))
	if not has_mate and not has_cp:
		return false
	var pv: Variant = e.get("continuationArr", [])
	return pv is Array and (pv.is_empty() or str(pv[0]) == str(e["move"]))


static func local_judge(fen: String, uci: String, a: Dictionary, b: Dictionary, prev: int = -1, elo: float = DEFAULT_ELO) -> Dictionary:
	var pos := Chess.from_fen(fen)
	var m := pos.find_uci(uci)
	if m < 0 or not valid_engine(pos, a):
		return {}
	var player := pos.turn
	var after := Chess.from_fen(fen)
	after.apply(m)
	var mate_now := after.is_checkmate()
	var draw_now := not mate_now and terminal_draw(after)
	if not mate_now and not draw_now and not valid_engine(after, b):
		return {}
	if mate_now or draw_now:
		b = {}
	var mine := func(e: Dictionary) -> float: return expected_for(e, player, elo)
	var i_mate := func(e: Dictionary) -> bool: return not e.is_empty() and e.get("mate") != null and (int(e["mate"]) > 0) == (player == 0)
	var they_mate := func(e: Dictionary) -> bool: return not e.is_empty() and e.get("mate") != null and (int(e["mate"]) > 0) != (player == 0)
	var win_best: float = mine.call(a)
	var win_played: float = 100.0 if mate_now else (mine.call(b) if not b.is_empty() else 50.0)
	var is_best := uci == str(a["move"]) or mate_now
	if mate_now:
		win_best = 100.0
	elif is_best and draw_now:
		win_best = 50.0
	if is_best:
		win_played = win_best
	var drop := 0.0 if is_best else maxf(0.0, win_best - win_played)
	var allows: bool = they_mate.call(b) and not they_mate.call(a)
	var missed: bool = i_mate.call(a) and absi(int(a["mate"])) <= 3 and not i_mate.call(b) and not mate_now
	var verdict := verdict_for(drop, is_best, allows, missed)
	# Red de seguridad del material (como el servidor).
	var cp_best := cp_for(a, player)
	var cp_played := 10000.0 if mate_now else (cp_for(b, player) if not b.is_empty() else 0.0)
	var played_line: Array = [uci]
	if not b.is_empty():
		played_line.append_array(_chain(str(b["move"]), b.get("continuationArr", [])))
	var mat_best := material_after(fen, _chain(str(a["move"]), a.get("continuationArr", [])), player)
	var mat_played := material_after(fen, played_line, player)
	var loss := int(mat_best["bal"]) - int(mat_played["bal"]) if not mat_best.is_empty() and not mat_played.is_empty() else 0
	if not is_best and not allows and not b.is_empty() and bool(mat_best.get("settled", false)) and bool(mat_played.get("settled", false)) and absf(cp_best) < 10000.0 and absf(cp_played) < 10000.0:
		verdict = at_least(verdict, material_min_verdict(loss, cp_best - cp_played))
	# Oportunidad perdida: el rival le había regalado algo (10 puntos o más) y no queda peor que antes de su jugada
	# (como en el servidor).
	if (verdict == "mistake" or verdict == "blunder") and not allows and prev >= 0 and win_best >= float(prev) + 10.0 and win_played >= float(prev) - 5.0:
		verdict = "miss"
	var bad := verdict == "inaccuracy" or verdict == "mistake" or verdict == "blunder"
	var played: Array = [uci]
	if not b.is_empty():
		played.append_array(_chain(str(b["move"]), b.get("continuationArr", [])))
	var best: Array = [] if is_best else _chain(str(a["move"]), a.get("continuationArr", []))
	return {
		"verdict": verdict, "drop": snappedf(drop, 0.1), "win_best": roundi(win_best), "win_played": roundi(win_played),
		"best": uci if mate_now else str(a["move"]), "player": "w" if player == 0 else "b", "depth": int(a.get("depth", 0)), "local": true, "material": loss,
		"lines": {"played": _line(fen, played, player, "played", bad), "best": _line(fen, best, player, "best", bad)},
	}


## Explicación inmediata que no depende de la IA: respuesta del rival y motivo de la alternativa.
static func explain_judgment(data: Dictionary) -> String:
	var lines: Dictionary = data.get("lines", {})
	var played: Array = lines.get("played", [])
	if played.is_empty():
		return ""
	var root := Chess.from_fen(str(played[0]["fen"]))
	var bm := root.find_uci(str(data.get("best", "")))
	var parts: Array[String] = []
	if played.size() > 1 and str(data.get("verdict", "")) != "miss":
		var pos := Chess.from_fen(str(played[1]["fen"]))
		var reply := pos.find_uci(str(played[1]["uci"]))
		if reply >= 0:
			var pm := root.find_uci(str(played[0]["uci"]))
			var target := Chess.move_to(reply)
			if pm >= 0 and target != Chess.move_to(pm) and MoveWhy.attacks_from(root, Chess.move_from(pm)).has(target) and not MoveWhy.attacks_from(pos, Chess.move_to(pm)).has(target):
				parts.append(Loc.f("Al mover desde %s, esa pieza deja de controlar %s.", [Chess.sq_name(Chess.move_from(pm)), Chess.sq_name(target)]))
			var tag := MoveWhy.short_tag(pos, reply)
			parts.append(Loc.f("Permite %s%s.", [SanEs.san(pos, reply), (": " + tag) if tag != "" else ""]))
	if bm >= 0:
		var tag := MoveWhy.short_tag(root, bm)
		var better := Loc.f("La mejor era %s", SanEs.san(root, bm))
		parts.append(better + (": " + tag if tag != "" else "") + ".")
	return " ".join(parts)


static func _chain(first: String, rest: Variant) -> Array:
	var r: Array = rest if rest is Array else []
	if not r.is_empty() and str(r[0]) == first:
		return r.duplicate()
	return [first]


## Pasos de una línea (hasta 4 jugadas legales) con su posición de antes y la flecha de la jugada.
static func _line(fen: String, ucis: Array, player: int, kind: String, bad: bool) -> Array:
	var pos := Chess.from_fen(fen)
	var out: Array = []
	for u: Variant in ucis.slice(0, 4):
		var m := pos.find_uci(str(u))
		if m < 0:
			break
		var before := pos.fen()
		var mine := pos.turn == player
		var capture := pos.b[Chess.sq_index(str(u).substr(2, 2))] != 0
		pos.apply(m)
		var tone := "info"
		if mine:
			tone = "bad" if kind == "played" and out.is_empty() and bad else "good"
		elif kind == "played" and (capture or pos.in_check()):
			tone = "bad"
		out.append({"uci": str(u), "fen": before, "arrows": [{"from": str(u).substr(0, 2), "to": str(u).substr(2, 2), "tone": tone}]})
		if pos.is_checkmate():
			break
	return out


## Pide a Claude (por el servidor) la lección de una jugada ya valorada. Siempre acaba emitiendo `lesson_ready`.
func lesson_remote(payload: Dictionary, run: int, gen: int) -> void:
	last_sent = payload
	var url := tutor_url(cfg)
	if url == "":
		lesson_ready.emit(run, gen, {})
		return
	calls += 1
	var body := payload.duplicate()
	body["cuenta"] = Premium.account_id()
	var data := await _post(url + "/leccion", body, float(cfg.get("lesson_timeout_s", 30)))
	# Sin lección: {} (la app sigue con sus textos), salvo «sin cupo» (402), que se le dice al jugador.
	lesson_ready.emit(run, gen, data if data.get("played") is Array else (data if int(data.get("_error", 0)) == 402 else {}))


## Pregunta libre: la partida (las últimas 16 jugadas como mucho, desde la posición de antes), el color del alumno
## y la pregunta. `history`: posiciones (FEN) de la partida, una más que `moves`.
## `shown`: lo que el alumno tiene en pantalla si no es la partida en directo ({start, moves, label}; {} si es la
## partida). `previous`: las últimas preguntas y respuestas de esta partida ({q, a}), para seguir el hilo.
static func ask_payload(history: Array, moves: Array, color: int, question: String, rating: int, language: String, shown: Dictionary = {}, previous: Array = [], judged: Dictionary = {}) -> Dictionary:
	var k := maxi(0, moves.size() - 16)
	var start := str(history[k]) if k < history.size() else str(history[0])
	var out := {"start": start, "moves": moves.slice(k), "player": "w" if color == 0 else "b", "question": question.strip_edges().left(400), "rating": rating, "language": language}
	if not shown.is_empty():
		out["shown"] = shown
	var prev: Array = []
	for p: Variant in previous.slice(-3):
		if p is Dictionary:
			prev.append({"q": str(p.get("q", "")).left(300), "a": str(p.get("a", "")).left(500)})
	if not prev.is_empty():
		out["previous"] = prev
	if not judged.is_empty():
		out["judged"] = judged
	return out


## Respuesta a una pregunta válida: texto y, si la hay, la línea para el tablero (pasos con posición legal).
static func question_ok(data: Dictionary) -> bool:
	if str(data.get("answer", "")).length() < 3:
		return false
	var show: Variant = data.get("show")
	if show == null:
		return true
	if not (show is Dictionary) or not ((show as Dictionary).get("steps") is Array):
		return false
	for step: Variant in (show as Dictionary)["steps"]:
		if not (step is Dictionary):
			return false
		if str((step as Dictionary).get("fen", "")) == "" or str((step as Dictionary).get("uci", "")).length() < 4:
			return false
		var pos := Chess.from_fen(str((step as Dictionary)["fen"]))
		if pos.find_uci(str((step as Dictionary)["uci"])) < 0:
			return false
	return true


## Pregunta al tutor (Claude, con Stockfish como herramienta). Siempre acaba emitiendo `asked`.
func ask_remote(payload: Dictionary, run: int, gen: int) -> void:
	last_sent = payload
	var url := tutor_url(cfg)
	if url == "":
		asked.emit(run, gen, {"_error": -1})
		return
	calls += 1
	if hold_questions:
		return
	var body := payload.duplicate()
	body["cuenta"] = Premium.account_id()
	var data := await _post(url + "/pregunta", body, float(cfg.get("ask_timeout_s", 60)))
	if data.has("_error") or not question_ok(data):
		asked.emit(run, gen, {"_error": int(data.get("_error", 502)), "_motivo": str(data.get("_motivo", ""))})
		return
	asked.emit(run, gen, data)


## Dirección del dictado con Whisper (/voz), en el mismo servidor.
static func voice_url(config: Dictionary) -> String:
	var t := tutor_url(config)
	return t.trim_suffix("/tutor") + "/voz" if t != "" else ""


## Dirección del asistente (la del servidor del tutor, en /asistente).
static func assistant_url(config: Dictionary) -> String:
	var t := tutor_url(config)
	return t.trim_suffix("/tutor") + "/asistente" if t != "" else ""


## Respuesta válida del asistente: acciones y algo que decir o que hacer. Una respuesta vacía
## (sin frase y sin acciones) se pintaba como ventana en blanco con «Otra cosa»/«Entendido»:
## Pablo, 22 dic, preguntando en el análisis postpartida. Eso es un error, con reintento.
static func assistant_ok(data: Dictionary) -> bool:
	if not (data.get("actions") is Array):
		return false
	return str(data.get("say", "")).strip_edges() != "" or not (data["actions"] as Array).is_empty()


## El asistente: lo que pide el jugador y el estado de la app; vuelven una frase y acciones. Siempre emite `assisted`.
func assist_remote(text: String, state: Dictionary, language: String, gen: int) -> void:
	var url := assistant_url(cfg)
	if url == "":
		assisted.emit(gen, {"_error": -1})
		return
	calls += 1
	if hold_questions:
		return
	var data := await _post(url, {"cuenta": Premium.account_id(), "text": text.strip_edges().left(400), "state": state, "language": language}, float(cfg.get("ask_timeout_s", 60)))
	if data.has("_error") or not assistant_ok(data):
		assisted.emit(gen, {"_error": int(data.get("_error", 502)), "_motivo": str(data.get("_motivo",""))})
		return
	assisted.emit(gen, data)

