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
	return _move_of(raw)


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
