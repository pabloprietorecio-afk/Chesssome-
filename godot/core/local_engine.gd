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
## Pruebas y diagnóstico: nodos y MultiPV de la última jugada híbrida pedida con play_multi().
var last_multi_nodes := -1
var last_multi_pv := -1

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
		p.call("play_nodes", id, fen, millis, nodes)
		while not _results.has(id):
			await _arrived
		raw = _results[id]
		_results.erase(id)
	last_nodes_used = -1
	for part in raw.split(";", false):
		if part.begins_with("nodes=") and part.substr(6).is_valid_int():
			last_nodes_used = int(part.substr(6))
	last_cut_cp = score_of(raw)
	return _move_of(raw)


## Candidatas del rival híbrido (core/hybrid_rival.gd): Stockfish a toda fuerza, cálculo cortado en `nodes`
## posiciones y `multipv` jugadas candidatas con su valoración desde el bando que mueve, de mejor a peor:
## [{"move": UCI, "cp": int, "mate": int}, …] (mate 0 si no hay mate; cp 0 si la valoración es de mate).
## [] si no hay motor, falla o el complemento es antiguo y no sabe MultiPV (entonces juega el rival interno).
func play_multi(fen: String, millis: int, nodes: int, multipv: int) -> Array:
	last_multi_nodes = nodes
	last_multi_pv = multipv
	var raw := ""
	if fake.is_valid():
		await get_tree().process_frame
		raw = str(fake.call(fen, millis))
	else:
		var p := _plugin()
		if p == null or not p.has_method("play_multi"):
			return []
		_next += 1
		var id := _next
		p.call("play_multi", id, fen, millis, nodes, multipv)
		while not _results.has(id):
			await _arrived
		raw = _results[id]
		_results.erase(id)
	return parse_candidates(raw)


## «…;cand=e2e4:35,d2d4:28,g1f3:m2,h2h3:m-4» → candidatas de mejor a peor, sin duplicadas (con el corte por
## nodos, la última iteración puede quedar a medias y repetir una jugada de la anterior con otro valor).
## Sin campo cand (complemento antiguo): [].
static func parse_candidates(raw: String) -> Array:
	var out: Array = []
	for part in raw.split(";", false):
		if not part.begins_with("cand="):
			continue
		for item in part.substr(5).split(",", false):
			var bits := item.split(":", false)
			if bits.size() != 2 or bits[0].length() < 4:
				continue
			var cand := {"move": bits[0], "cp": 0, "mate": 0}
			if bits[1].begins_with("m") and bits[1].substr(1).is_valid_int():
				cand["mate"] = int(bits[1].substr(1))
			elif bits[1].is_valid_int():
				cand["cp"] = int(bits[1])
			else:
				continue
			out.append(cand)
	var by_move := {}
	for cand: Dictionary in out:
		var prev: Dictionary = by_move.get(str(cand["move"]), {})
		if prev.is_empty() or HybridRival.candidate_cp(cand) > HybridRival.candidate_cp(prev):
			by_move[str(cand["move"])] = cand
	out = by_move.values()
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return HybridRival.candidate_cp(a) > HybridRival.candidate_cp(b))
	return out


## Jugada de «Experto» 1 a 3: cortada por nodos y, con la partida ya ganada, de remate (ver WON_CP). `finishing` dice
## si su jugada anterior en esta partida ya fue de remate: entonces no se corta ni se vacía la memoria (así encuentra
## también los mates largos). Devuelve {"move": jugada o "", "finishing": si la siguiente debe seguir rematando}.
func play_cut(fen: String, millis: int, nodes: int, finishing: bool) -> Dictionary:
	var move := ""
	last_finished = false
	if not finishing:
		move = await play_nodes(fen, millis, nodes)
		if move == "" or not finishes(fen, last_cut_cp):
			return {"move": move, "finishing": false}
	var sure := await play(fen, mini(FINISH_MS, maxi(100, millis)), 0)
	if sure == "":
		return {"move": move, "finishing": false}
	last_finished = true
	return {"move": sure, "finishing": finishes(fen, last_play_cp)}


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
	if kv.has("mate"):
		out["mate"] = int(kv["mate"]) * sign
	elif kv.has("cp"):
		out["centipawns"] = int(kv["cp"]) * sign
	else:
		return {}
	out["continuationArr"] = Array(str(kv.get("pv", move)).split(",", false))
	return out
