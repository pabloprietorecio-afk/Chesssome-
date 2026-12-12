class_name DesktopStockfish
extends Node
## Stockfish en el PC (Windows, Linux): hace lo mismo que el complemento de Android «MotorStockfish»
## (android_motor/MotorStockfish.java), con los mismos métodos y la misma señal, para que LocalEngine no note la
## diferencia. El programa va junto al ejecutable (stockfish/stockfish.exe) o donde diga ACW_STOCKFISH; se le habla
## por UCI desde un hilo aparte (leer de la tubería bloquea).
##
## Stockfish es GPL v3: se usa sin cambios, como programa aparte; la licencia y el enlace al código van en
## Opciones → Licencias (android_motor/LEEME.md).

signal analisis(id: int, raw: String)

var _path := ""
var _thread: Thread
var _sem := Semaphore.new()
var _mutex := Mutex.new()
var _queue: Array = []
var _quit := false
var _pipe: FileAccess
var _pid := -1
## Hilos del análisis (tutor, pistas, «Experto 4»). El PC va sobrado, pero la app dibuja el 3D a la vez: como mucho 4.
var analysis_threads := clampi(OS.get_processor_count() - 1, 1, 4)
## Hilos con los que está configurado el motor ahora (el rival cortado por nodos piensa con uno).
var _threads := 0


static func binary_path() -> String:
	var env := OS.get_environment("ACW_STOCKFISH")
	if env != "":
		return env
	if OS.has_feature("editor") or OS.has_feature("android"):
		return ""
	var dir := OS.get_executable_path().get_base_dir().path_join("stockfish")
	for name in ["stockfish.exe", "stockfish"]:
		var p := dir.path_join(name)
		if FileAccess.file_exists(p):
			return p
	return ""


func _init() -> void:
	_path = binary_path()


func available() -> bool:
	return _path != ""


func analyze(id: int, fen: String, millis: int) -> void:
	_push([id, fen, millis, 0, 0, 1])


func play(id: int, fen: String, millis: int, elo: int) -> void:
	_push([id, fen, millis, elo, 0, 1])


## A toda fuerza, con el cálculo cortado en `nodes` posiciones (y `millis` ms como mucho): igual que en Android.
func play_nodes(id: int, fen: String, millis: int, nodes: int) -> void:
	_push([id, fen, millis, 0, maxi(1, nodes), 1])


## Rival híbrido: a toda fuerza, cortado en `nodes` y con `multipv` candidatas (core/hybrid_rival.gd).
func play_multi(id: int, fen: String, millis: int, nodes: int, multipv: int) -> void:
	_push([id, fen, millis, 0, maxi(1, nodes), clampi(multipv, 1, 32)])


func _push(job: Array) -> void:
	if _thread == null:
		_thread = Thread.new()
		_thread.start(_loop)
	_mutex.lock()
	_queue.append(job)
	_mutex.unlock()
	_sem.post()


func _exit_tree() -> void:
	_stop()


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		_stop()


func _stop() -> void:
	if _thread == null:
		return
	_quit = true
	_sem.post()
	_thread.wait_to_finish()
	_thread = null


func _loop() -> void:
	while true:
		_sem.wait()
		if _quit:
			break
		_mutex.lock()
		var job: Array = _queue.pop_front() if not _queue.is_empty() else []
		_mutex.unlock()
		if job.is_empty():
			continue
		var raw := _run(str(job[1]), int(job[2]), int(job[3]), int(job[4]), int(job[5]))
		if raw == "":
			_shutdown()
			raw = "error=motor"
		analisis.emit.call_deferred(int(job[0]), raw)
	if _pipe != null:
		_send("quit")
	_shutdown()


func _start() -> bool:
	var info := OS.execute_with_pipe(_path, [])
	if info.is_empty():
		return false
	_pipe = info["stdio"]
	_pid = int(info["pid"])
	_send("uci")
	if _wait("uciok") == "":
		return false
	_send("setoption name Threads value %d" % analysis_threads)
	_threads = analysis_threads
	_send("setoption name Hash value 64")
	_send("isready")
	return _wait("readyok") != ""


func _shutdown() -> void:
	if _pid > 0 and OS.is_process_running(_pid):
		OS.kill(_pid)
	_pid = -1
	_pipe = null


func _send(line: String) -> void:
	_pipe.store_string(line + "\n")
	_pipe.flush()


## Lee líneas hasta una que empiece por `prefix` ("" si el motor se cierra o tarda más de 20 s).
func _wait(prefix: String) -> String:
	var until := Time.get_ticks_msec() + 20000
	while Time.get_ticks_msec() < until and not _quit:
		var line := _pipe.get_line().strip_edges()
		if line.begins_with(prefix):
			return line
		if line == "":
			if _pipe.get_error() != OK or not OS.is_process_running(_pid):
				return ""
			OS.delay_msec(2)
	return ""


## «move=e2e4;depth=20;cp=35;nodes=812345;pv=e2e4,e7e5», como el complemento de Android ("" si falla).
func _run(fen: String, millis: int, elo: int, nodes: int = 0, multipv: int = 1) -> String:
	if _pipe == null or not OS.is_process_running(_pid):
		if not _start():
			return ""
	if elo > 0:
		_send("setoption name UCI_LimitStrength value true")
		_send("setoption name UCI_Elo value %d" % clampi(elo, 1320, 3190))
	else:
		_send("setoption name UCI_LimitStrength value false")
	# El rival cortado por nodos piensa con un solo hilo. Con más, Stockfish solo vigila la cuenta en el hilo principal
	# y los demás se pasan del límite (medido el 3 dic 2026 con Stockfish 18: límite 200 y 4 hilos, 2.000 nodos de
	# mediana y hasta 12.000): jugaría más fuerte de lo medido, y distinto en cada aparato.
	var want := 1 if nodes > 0 else analysis_threads
	if want != _threads:
		_send("setoption name Threads value %d" % want)
		_threads = want
		_send("isready")
		if _wait("readyok") == "":
			return ""
	if nodes > 0:
		# Memoria del motor vacía: que no aproveche lo que dejaron calculado el tutor o la jugada anterior.
		_send("ucinewgame")
		_send("isready")
		if _wait("readyok") == "":
			return ""
	_send("setoption name MultiPV value %d" % clampi(multipv, 1, 32))
	_send("position fen " + fen)
	if nodes > 0:
		_send("go nodes %d movetime %d" % [nodes, clampi(millis, 50, 5000)])
	else:
		_send("go movetime %d" % clampi(millis, 50, 5000))
	var last := ""
	var lines := {}
	var until := Time.get_ticks_msec() + 20000
	while Time.get_ticks_msec() < until and not _quit:
		var line := _pipe.get_line().strip_edges()
		if line == "":
			if _pipe.get_error() != OK or not OS.is_process_running(_pid):
				return ""
			OS.delay_msec(2)
			continue
		if line.begins_with("info ") and line.contains(" pv ") and line.contains(" score ") and not line.contains(" upperbound") and not line.contains(" lowerbound"):
			last = line
			lines[depth_of(line) * 100 + multipv_index(line)] = line
		elif line.begins_with("bestmove"):
			var raw := parse(last, line)
			if multipv > 1:
				raw += ";cand=" + candidates_of(lines, multipv)
			return raw
	return ""


static func parse(info: String, best: String) -> String:
	var b := best.split(" ", false)
	var r := "move=" + (b[1] if b.size() > 1 else "")
	var t := info.split(" ", false)
	for i in t.size():
		if t[i] == "depth" and i + 1 < t.size():
			r += ";depth=" + t[i + 1]
		if t[i] == "nodes" and i + 1 < t.size():
			r += ";nodes=" + t[i + 1]
		if t[i] == "score" and i + 2 < t.size():
			r += ";" + t[i + 1] + "=" + t[i + 2]
		if t[i] == "pv":
			r += ";pv=" + ",".join(t.slice(i + 1))
			break
	return r


## Profundidad de una línea info (0 si no la trae).
static func depth_of(line: String) -> int:
	var t := line.split(" ", false)
	for i in t.size():
		if t[i] == "depth" and i + 1 < t.size() and t[i + 1].is_valid_int():
			return int(t[i + 1])
	return 0


## Índice MultiPV de una línea info (1 si no lo trae: búsqueda de una sola variante).
static func multipv_index(line: String) -> int:
	var t := line.split(" ", false)
	for i in t.size():
		if t[i] == "multipv" and i + 1 < t.size() and t[i + 1].is_valid_int():
			return int(t[i + 1])
	return 1


## «e2e4:35,d2d4:28,g1f3:m2» desde las líneas info de cada variante, en orden MultiPV. Solo valen las de
## una misma profundidad (la mayor completa; si el corte por nodos dejó la última a medias, la anterior):
## mezclando profundidades salen jugadas duplicadas con valores distintos.
static func candidates_of(lines: Dictionary, multipv: int = 0) -> String:
	var by_depth := {}
	for k: int in lines:
		var depth := depth_of(str(lines[k]))
		if not by_depth.has(depth):
			by_depth[depth] = {}
		by_depth[depth][k] = lines[k]
	var depths: Array = by_depth.keys()
	depths.sort()
	var chosen: Dictionary = {}
	for depth: int in depths:
		if multipv <= 0 or (by_depth[depth] as Dictionary).size() >= multipv:
			chosen = by_depth[depth]
	if chosen.is_empty() and not depths.is_empty():
		chosen = by_depth[depths[-1]]
	var keys: Array = chosen.keys()
	keys.sort()
	var out: Array = []
	var seen_moves := {}
	for k: int in keys:
		var t := str(chosen[k]).split(" ", false)
		var score := ""
		var move := ""
		for i in t.size():
			if t[i] == "score" and i + 2 < t.size():
				score = ("m" + t[i + 2]) if t[i + 1] == "mate" else t[i + 2]
			if t[i] == "pv" and i + 1 < t.size():
				move = t[i + 1]
				break
		if move.length() >= 4 and score != "" and not seen_moves.has(move):
			seen_moves[move] = true
			out.append(move + ":" + score)
	return ",".join(out)
