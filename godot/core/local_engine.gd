class_name LocalEngine
extends Node
## Stockfish 19 dentro del móvil: puente con el complemento de Android «MotorStockfish» (android_motor/). Devuelve
## los análisis con la misma forma que el servicio del servidor (chess-api.com), con los valores desde las blancas:
## {move, depth, centipawns, mate, continuationArr, type: "bestmove"}. En el PC, el mismo programa junto al ejecutable
## (DesktopStockfish). Sin ninguno de los dos (pruebas, APK sin Gradle) `available()` es false y el tutor usa el
## Stockfish del servidor.

const SINGLETON := "MotorStockfish"
## Tiempo por posición: en un móvil actual, profundidad 18–22.
const THINK_MS := 800

## Pruebas: un Callable(fen, millis) -> String con la respuesta en bruto del complemento («move=…;cp=…;pv=…»).
var fake: Callable
## Pruebas: el Elo de la última jugada pedida con play() y los nodos de la última pedida con play_nodes().
var last_play_elo := -1
var last_play_nodes := -1
## Los nodos que gastó de verdad Stockfish en la última jugada pedida con play_nodes() (−1: aún ninguna, o no lo dijo).
## Se ve al pie de Opciones: si el corte funciona en el aparato, queda cerca de los nodos del nivel.
var last_nodes_used := -1
## Valoración de la última jugada pedida con play_nodes() y con play(): centipeones desde el bando que mueve
## (MATE_CP si da mate, −MATE_CP si lo recibe, 0 si el motor no la dio).
var last_cut_cp := 0
var last_play_cp := 0
## La última jugada de play_cut() fue de remate (a toda fuerza): se ve al pie de Opciones como «n=max».
var last_finished := false

const MATE_CP := 100000
## El remate de «Experto» 1 a 3 (3 dic 2026, docs/errores-rival.md). Con el cálculo cortado y la memoria vacía,
## Stockfish no sabe ganar lo ganado: con rey y torre contra rey da vueltas hasta las tablas de las 50 jugadas, porque
## no llega a ver el mate y todas las jugadas le parecen igual de buenas. Así que, en cuanto la jugada cortada ya ve
## la partida ganada (WON_CP: más o menos una pieza de ventaja; o FEW_CP en un final de FEW_MEN piezas o menos, donde
## Stockfish valora bajo finales ganados como alfil y caballo), deja de cortarse y remata a toda fuerza, FINISH_MS por
## jugada y sin vaciar la memoria, hasta que la ventaja desaparezca. No hace más difícil ganarle: solo evita que
## regale las tablas cuando ya ha ganado.
const WON_CP := 400
const FEW_MEN := 5
const FEW_CP := 150
const FINISH_MS := 300
var _p: Object
var _wired := false
var _next := 0
var _results := {}

signal _arrived(id: int)


func _plugin() -> Object:
	if _p == null and OS.has_feature("android") and Engine.has_singleton(SINGLETON):
		_p = Engine.get_singleton(SINGLETON)
	# En el PC (versión de Steam): el mismo Stockfish, como programa junto al ejecutable (core/desktop_stockfish.gd).
	if _p == null and not OS.has_feature("android") and DesktopStockfish.binary_path() != "":
		var d := DesktopStockfish.new()
		add_child(d)
		_p = d
	if _p != null and not _wired:
		_wired = true
		_p.connect("analisis", _on_result, CONNECT_DEFERRED)
	return _p


func available() -> bool:
	if fake.is_valid():
		return true
	var p := _plugin()
	return p != null and bool(p.call("available"))


## Analiza `fen` durante `millis` ms. {} si no hay motor o falla.
func analyze(fen: String, millis: int = THINK_MS) -> Dictionary:
	if fake.is_valid():
		await get_tree().process_frame
		return parse(str(fake.call(fen, millis)), fen)
	var p := _plugin()
	if p == null:
		return {}
	_next += 1
	var id := _next
	p.call("analyze", id, fen, millis)
	while not _results.has(id):
		await _arrived
	var raw: String = _results[id]
	_results.erase(id)
	return parse(raw, fen)


## Jugada del rival (UCI) pensada `millis` ms con la fuerza limitada a `elo` (0: sin límite). "" si no hay motor o
## falla (entonces juega el rival de la app).
func play(fen: String, millis: int, elo: int) -> String:
	last_play_elo = elo
	var raw := ""
	if fake.is_valid():
		await get_tree().process_frame
		raw = str(fake.call(fen, millis))
	else:
		var p := _plugin()
		if p == null:
			return ""
		_next += 1
		var id := _next
		p.call("play", id, fen, millis, elo)
		while not _results.has(id):
			await _arrived
		raw = _results[id]
		_results.erase(id)
	last_play_cp = score_of(raw)
	return _move_of(raw)


## Jugada del rival (UCI) a toda fuerza, con el cálculo cortado en `nodes` posiciones y `millis` ms como mucho: sin
## el modo de fuerza limitada de Stockfish, que elige adrede jugadas peores. "" si no hay motor o falla.
func play_nodes(fen: String, millis: int, nodes: int) -> String:
	return _move_of((await _bounded(fen, millis, nodes, 1)).get_slice("|", 0))


func _bounded(fen: String, millis: int, nodes: int, width: int) -> String:
	last_play_nodes = nodes
	var raw := ""
	if fake.is_valid():
		await get_tree().process_frame
		raw = str(fake.call(fen, millis))
	else:
		var p := _plugin()
		if p == null:
			return ""
		_next += 1
		var id := _next
		if width > 1:
			p.call("play_candidates", id, fen, millis, nodes, width)
		else:
			p.call("play_nodes", id, fen, millis, nodes)
		while not _results.has(id):
			await _arrived
		raw = _results[id]
		_results.erase(id)
	last_nodes_used = -1
	for part in raw.get_slice("|", 0).split(";", false):
		if part.begins_with("nodes=") and part.substr(6).is_valid_int():
			last_nodes_used = int(part.substr(6))
	last_cut_cp = score_of(raw.get_slice("|", 0))
	return raw

## Para UCI basta la posición tras la última captura o movimiento de peón.
## Se reconstruye el tramo reversible, también al reanudar o deshacer.
static func position(pos: Chess, history: Array, moves: Array) -> String:
	if history.size() != moves.size() + 1 or pos.half == 0 or moves.is_empty():
		return pos.fen()
	var start := maxi(0, moves.size() - pos.half)
	var replay := Chess.from_fen(str(history[start]))
	var initial := replay.fen()
	var line := PackedStringArray()
	for i in range(start, moves.size()):
		var m := replay.find_uci(str(moves[i]))
		if m < 0:
			return pos.fen()
		line.append(Chess.uci(m))
		replay.apply(m)
	if replay.fen() != pos.fen():
		return pos.fen()
	return initial + " moves " + " ".join(line)


## Ajuste de la transición desde Fácil 3 en docs/calibracion-transicion.md.
## Medio 2 a Muy difícil calibrados el 12 dic 2026 contra el rival interno de su nivel
## (docs/calibracion-perfiles.md): cada perfil juega cerca del Elo declarado en Bot.LEVELS.
## [variantes, nodos totales, % de explorar otra opción, pérdida máxima en cp].
const PROFILES := {
	10: [15, 1500, 84, 180], 11: [10, 1200, 58, 120], 2: [8, 1100, 50, 100],
	12: [6, 1000, 46, 88], 3: [5, 950, 30, 55], 4: [4, 900, 28, 52],
}


func play_level(command: String, pos: Chess, ms: int, level: int, seen: Dictionary, rng: RandomNumberGenerator) -> String:
	if not PROFILES.has(level):
		return ""
	var profile: Array = PROFILES[level]
	var legal := {}
	for move in pos.legal_moves():
		legal[Chess.uci(move)] = move
	if legal.is_empty():
		return ""
	var width := mini(int(profile[0]), legal.size())
	# En la salida, variar entre líneas principales sin recurrir a salidas marginales.
	if level == 10 and pos.full == 1:
		width = mini(width, 5)
	last_finished = false
	var raw := await _bounded(command, maxi(100, ms), int(profile[1]), width)
	var lines := raw.split("|", false)
	if lines.is_empty():
		return ""
	var best := _move_of(lines[0])
	if not legal.has(best):
		return ""
	var cp := score_of(lines[0])
	# Confirmar una victoria o una repetición inminente sin ruido ni MultiPV.
	# Si las tablas son lo mejor, Stockfish puede elegirlas.
	var next := pos.after(int(legal[best]))
	if finishes(pos.fen(), cp) or int(seen.get(Bot.repetition_key(next), 0)) >= 2:
		var sure := await play(command, mini(FINISH_MS, maxi(100, ms)), 0)
		if legal.has(sure):
			last_finished = true
			return sure
	if lines.size() < 3 or absi(cp) == MATE_CP or rng.randi_range(0, 99) >= int(profile[2]):
		return best
	# Desde Medio, una línea secundaria de poca profundidad puede dejar una
	# pieza en el aire. Solo se filtran alternativas, nunca la principal.
	# Medio 1 admite una diferencia de un peón en la alternativa. Mantener el
	# límite por debajo del valor de una pieza menor incluso al cambiarla por peón.
	var gain := Bot._immediate_material(pos, int(legal[best]))
	# Si se puede ganar material a la vista, preservar esa oportunidad.
	var margin := 115 if level == 10 and gain <= 0 else 50
	var floor_cp := mini(100, gain) - margin
	var choices := []
	var top := maxi(cp, score_of(lines[1]))
	for i in range(1, lines.size()):
		var mv := _move_of(lines[i])
		var score := score_of(lines[i])
		if mv == best or score < top - int(profile[3]) or score <= -MATE_CP:
			continue
		var m := int(legal.get(mv, -1))
		if m == -1:
			continue
		if Bot._immediate_material(pos, m) < floor_cp:
			continue
		var child := pos.after(m)
		if child.half >= 100 or child.is_stalemate() or int(seen.get(Bot.repetition_key(child), 0)) >= (1 if top > 150 else 2):
			continue
		choices.append(mv)
	return best if choices.is_empty() else str(choices[rng.randi_range(0, choices.size() - 1)])


## Jugada de «Experto» 1 a 3: cortada por nodos y, con la partida ya ganada, de remate (ver WON_CP). `finishing` dice
## si su jugada anterior en esta partida ya fue de remate: entonces no se corta ni se vacía la memoria (así encuentra
## también los mates largos). Devuelve {"move": jugada o "", "finishing": si la siguiente debe seguir rematando}.
func play_cut(fen: String, millis: int, nodes: int, finishing: bool, current: String = "") -> Dictionary:
	if current == "":
		current = fen
	var move := ""
	last_finished = false
	if not finishing:
		move = await play_nodes(fen, millis, nodes)
		if move == "" or not finishes(current, last_cut_cp):
			return {"move": move, "finishing": false}
	var sure := await play(fen, mini(FINISH_MS, maxi(100, millis)), 0)
	if sure == "":
		return {"move": move, "finishing": false}
	last_finished = true
	return {"move": sure, "finishing": finishes(current, last_play_cp)}


## ¿Está la partida ya ganada para el bando que mueve, con esa valoración suya (centipeones)?
static func finishes(fen: String, cp: int) -> bool:
	if cp >= WON_CP:
		return true
	if cp < FEW_CP:
		return false
	var men := 0
	for ch in fen.get_slice(" ", 0):
		if (ch >= "a" and ch <= "z") or (ch >= "A" and ch <= "Z"):
			men += 1
	return men <= FEW_MEN


## Valoración de una respuesta en bruto del complemento («move=…;cp=35;…» o «…;mate=3;…»), desde el bando que mueve.
static func score_of(raw: String) -> int:
	for part in raw.split(";", false):
		if part.begins_with("mate=") and part.substr(5).is_valid_int():
			return MATE_CP if int(part.substr(5)) > 0 else -MATE_CP
		if part.begins_with("cp=") and part.substr(3).is_valid_int():
			return int(part.substr(3))
	return 0


## Del rival solo hace falta la jugada (sin puntuación, que con poca reflexión puede no venir).
static func _move_of(raw: String) -> String:
	for part in raw.split(";", false):
		if part.begins_with("move="):
			var mv := part.substr(5)
			return mv if mv.length() >= 4 and mv != "(none)" else ""
	return ""


func _on_result(id: int, raw: String) -> void:
	_results[id] = raw
	_arrived.emit(id)


## «move=e2e4;depth=20;cp=35;pv=e2e4,e7e5» (valores desde el bando que mueve) → forma del servidor, desde las blancas.
static func parse(raw: String, fen: String) -> Dictionary:
	var kv := {}
	for part in raw.split(";", false):
		var i := part.find("=")
		if i > 0:
			kv[part.left(i)] = part.substr(i + 1)
	var move := str(kv.get("move", ""))
	if kv.has("error") or move.length() < 4 or move == "(none)":
		return {}
	var sign := -1 if fen.get_slice(" ", 1) == "b" else 1
	var out := {"type": "bestmove", "move": move, "depth": int(kv.get("depth", "0")), "mate": null, "centipawns": null}
	if kv.has("mate") and str(kv["mate"]).is_valid_int() and int(kv["mate"]) != 0:
		out["mate"] = int(kv["mate"]) * sign
	elif kv.has("cp") and str(kv["cp"]).is_valid_int():
		out["centipawns"] = int(kv["cp"]) * sign
	else:
		return {}
	out["continuationArr"] = Array(str(kv.get("pv", move)).split(",", false))
	return out if CoachAI.valid_engine(Chess.from_fen(fen), out) else {}

