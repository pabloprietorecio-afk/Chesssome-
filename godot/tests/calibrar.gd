extends SceneTree
## Mide la fuerza de los niveles del rival de la app (core/bot.gd) jugando partidas: contra Stockfish con fuerza
## limitada (UCI_LimitStrength + UCI_Elo, anclado a CCRL 40/4 según la documentación de Stockfish) o contra otro
## nivel. Se usa en la CI (.github/workflows/calibrar-bot.yml); el ajuste final lo hace tools/calibrar/ajustar.py.
##
## Uso: godot --headless --path godot -s tests/calibrar.gd -- --a 3 --b sf:1320 --partidas 24 --salida res.json
##      [--stockfish /usr/games/stockfish] [--semilla 1] [--apertura-offset 0]
##      [--hibrido '{"mean_loss":140}']  A juega el híbrido de su nivel (core/hybrid_rival.gd, Stockfish
##      MultiPV por ACW_STOCKFISH o --stockfish) contra el rival interno B; el JSON sobrescribe parámetros
##      del híbrido (nodes, multipv, mean_loss, max_loss, second_repeat) para iterar sin tocar PARAMS.
## Stockfish juega con reloj de 60 s + 0,6 s por jugada, el ritmo con el que está calibrado su UCI_Elo.
##   --a      nivel del bot (índice de Bot.LEVELS: 0–12)
##   --b      otro nivel («2»), Stockfish con un Elo («sf:1320») o Stockfish a toda fuerza con el cálculo cortado por
##            nodos («sfn:600»: así juegan los escalones 1 a 3 de «Experto» desde el 3 dic 2026; como la app, vacía
##            la memoria del motor antes de cada jugada cortada y, con la partida ya ganada, remata a toda fuerza:
##            LocalEngine.finishes)
##   --pa/--pb (opcional) cambios de parámetros para A/B, en JSON ({"noise":90}). Se combinan con el nivel
##            original: omitir «blunder» o «material_guard» conserva sus protecciones. --pb solo vale contra Bot.
##   --apertura-offset desplaza la primera pareja de aperturas, para reservar otras parejas a la validación.
## El resultado guarda las configuraciones efectivas, cambios pedidos, semillas y huellas del código. Una jugada
## ilegal, un fallo de Stockfish o argumentos inválidos hacen fallar la tanda; nunca cuentan como tablas.
## Colores alternos y aperturas variadas (líneas conocidas de unas pocas jugadas), para que los niveles sin ruido
## no repitan siempre la misma partida. Más de 160 jugadas (medias) = tablas.

const OPENINGS := [
	"",
	"e2e4 e7e5 g1f3 b8c6 f1c4 f8c5",
	"e2e4 c7c5 g1f3 d7d6 d2d4 c5d4 f3d4 g8f6",
	"e2e4 e7e6 d2d4 d7d5",
	"e2e4 c7c6 d2d4 d7d5",
	"d2d4 d7d5 c2c4 e7e6 b1c3 g8f6",
	"d2d4 g8f6 c2c4 g7g6 b1c3 f8g7",
	"c2c4 e7e5 b1c3 g8f6",
	"e2e4 d7d5 e4d5 d8d5 b1c3 d5a5",
	"e2e4 e7e5 g1f3 b8c6 f1b5 a7a6",
	"g1f3 d7d5 g2g3 g8f6 f1g2",
	"e2e4 g7g6 d2d4 f8g7",
]

var _sf_pipe: FileAccess
var _sf_pid := -1
## Con «sfn:N»: nodos por jugada (0: Stockfish juega con su Elo y su reloj).
var _sf_nodes := 0
## Con «sfn:N»: Stockfish está rematando (su jugada anterior ya vio la partida ganada).
var _sf_finishing := false
## Cómo acabó la última partida (mate, ahogado, repetición, 50 jugadas, sin material, límite de 160 jugadas…) y su
## última posición: unas tablas por el límite de jugadas pueden esconder una posición ganada.
var _end := ""
var _end_fen := ""
const SF_START_MS := 60000.0
const SF_INC_MS := 600.0


const GAME_ERROR := 2
const ARGUMENTS := ["a", "b", "partidas", "salida", "semilla", "pa", "pb", "etiqueta", "stockfish", "apertura-offset", "hibrido"]
const PARAMETER_KEYS := ["depth", "sure", "noise", "random", "think", "blunder", "guard", "material_guard"]
const HYBRID_KEYS := ["nodes", "multipv", "mean_loss", "max_loss", "second_repeat"]
## Con --hibrido: motor local y parámetros efectivos de A; métricas de sus jugadas para el informe.
var _hybrid_params := {}
var _engine: LocalEngine
var _hybrid_ms := 0
var _hybrid_moves := 0
var _hybrid_loss := 0
var _hybrid_target := 0
var _error := ""
var _sf_name := ""
var _sf_elo_min := 0
var _sf_elo_max := 0


func _initialize() -> void:
	var parsed := parse_args(OS.get_cmdline_user_args())
	if parsed.has("error"):
		_fail(str(parsed["error"]))
		return
	var args: Dictionary = parsed["values"]
	var checked := settings(args)
	if checked.has("error"):
		_fail(str(checked["error"]))
		return
	var a := int(checked["a"])
	var b := str(checked["b"])
	var games := int(checked["partidas"])
	var seed_base := int(checked["semilla"])
	var opening_offset := int(checked["apertura_offset"])
	var config_a: Dictionary = checked["config_a"]
	var config_b: Dictionary = checked["config_b"]
	_hybrid_params = checked.get("hibrido", {})
	if not _hybrid_params.is_empty():
		if args.has("stockfish"):
			OS.set_environment("ACW_STOCKFISH", str(args["stockfish"]))
		_engine = LocalEngine.new()
		root.add_child(_engine)
		await process_frame
		if not _engine.available():
			_fail("híbrido: Stockfish no disponible (ACW_STOCKFISH o --stockfish)")
			return
	var sf := b.begins_with("sf:") or b.begins_with("sfn:")
	if b.begins_with("sfn:"):
		_sf_nodes = int(b.substr(4))
	if sf and not _sf_start(str(args.get("stockfish", "stockfish")), 0 if _sf_nodes > 0 else int(b.substr(3))):
		_fail(_error if _error != "" else "no se puede arrancar Stockfish")
		return
	var score := 0.0
	var results: Array = []
	for g in games:
		var a_white := g % 2 == 0
		var opening_index := (opening_offset + g / 2) % OPENINGS.size()
		var opening: String = OPENINGS[opening_index]
		var seed_a := seed_base * 1000 + g
		var seed_b := seed_base * 1000 + g + 500
		var bot_a := Bot.new(a, "", seed_a)
		bot_a.params = config_a.duplicate(true)
		var bot_b: Bot = null if sf else Bot.new(int(b), "", seed_b)
		if bot_b != null:
			bot_b.params = config_b.duplicate(true)
		# También hace reproducible el vaivén de nodos de sfn:N (Stockfish UCI_Elo tiene su propio azar).
		seed(seed_base * 1000 + g + 750)
		var r := await _play(bot_a, bot_b, a_white, opening)
		if r == GAME_ERROR:
			_fail("partida %d: %s" % [g + 1, _error])
			return
		# r: 1 gana blancas, 0 tablas, −1 ganan negras → puntos de A
		var pts := 0.5 if r == 0 else (1.0 if (r == 1) == a_white else 0.0)
		score += pts
		results.append({"partida": g, "a_blancas": a_white, "apertura": opening, "apertura_indice": opening_index,
			"semilla_a": seed_a, "semilla_b": seed_b, "puntos_a": pts, "fin": _end, "fen": _end_fen})
		print("partida %d: A %s · %s → %.1f (total %.1f/%d) · %s · %s" % [g + 1, "blancas" if a_white else "negras", "inicial" if opening == "" else opening.substr(0, 20), pts, score, g + 1, _end, _end_fen])
	_stop_sf()
	var data := {"a": a, "b": b, "partidas": games, "puntos_a": score,
		"hibrido": _hybrid_params,
		"hibrido_ms_por_jugada": float(_hybrid_ms) / maxi(1, _hybrid_moves),
		"hibrido_jugadas": _hybrid_moves,
		"hibrido_perdida_media": float(_hybrid_loss) / maxi(1, _hybrid_moves),
		"hibrido_objetivo_medio": float(_hybrid_target) / maxi(1, _hybrid_moves),
		"reloj_stockfish": "nodos" if _sf_nodes > 0 else "60+0.6", "resultados": results,
		"config_a": config_a, "config_b": config_b, "semilla": seed_base, "apertura_offset": opening_offset,
		"etiqueta": str(args.get("etiqueta", "")), "validas": true,
		"procedencia": {"bot_sha256": FileAccess.get_sha256("res://core/bot.gd"),
			"arnes_sha256": FileAccess.get_sha256("res://tests/calibrar.gd"),
			"hibrido_sha256": FileAccess.get_sha256("res://core/hybrid_rival.gd"),
			"godot": str(Engine.get_version_info().get("string", "")), "stockfish": _sf_name,
			"fecha_utc": Time.get_datetime_string_from_system(true), "max_medias_jugadas": 160}}
	# Mantener «pa» compatible con los resultados anteriores: la configuración efectiva completa.
	if args.has("pa"):
		data["pa"] = config_a
		data["overrides_a"] = JSON.parse_string(str(args["pa"]))
	if args.has("pb"):
		data["pb"] = config_b
		data["overrides_b"] = JSON.parse_string(str(args["pb"]))
	var out_path := str(args.get("salida", "res.json"))
	var f := FileAccess.open(out_path, FileAccess.WRITE)
	if f == null:
		_fail("no se puede escribir %s (error %d)" % [out_path, FileAccess.get_open_error()])
		return
	f.store_string(JSON.stringify(data, "  "))
	var write_error := f.get_error()
	f.close()
	if write_error != OK:
		_fail("no se pudo guardar %s (error %d)" % [out_path, write_error])
		return
	print("HECHO %s" % JSON.stringify({"a": a, "b": b, "partidas": games, "puntos_a": score, "etiqueta": str(args.get("etiqueta", ""))}))
	quit()


## Funciones puras para poder comprobar los argumentos sin jugar una tanda.
static func parse_args(list: PackedStringArray) -> Dictionary:
	var out := {}
	var i := 0
	while i < list.size():
		var k := str(list[i])
		if not k.begins_with("--") or not ARGUMENTS.has(k.substr(2)):
			return {"error": "argumento desconocido: %s" % k}
		if i + 1 >= list.size() or str(list[i + 1]).begins_with("--"):
			return {"error": "falta el valor de %s" % k}
		var key := k.substr(2)
		if out.has(key):
			return {"error": "argumento repetido: %s" % k}
		out[key] = str(list[i + 1])
		i += 2
	return {"values": out}


static func candidate_config(lvl: int, raw: String, option: String) -> Dictionary:
	if lvl < 0 or lvl >= Bot.LEVELS.size() or Bot.uses_stockfish(lvl):
		return {"error": "%s: nivel de Bot inválido: %d" % [option, lvl]}
	var parser := JSON.new()
	if parser.parse(raw) != OK:
		return {"error": "%s debe ser un objeto JSON válido: %s" % [option, parser.get_error_message()]}
	var changes: Variant = parser.data
	if not changes is Dictionary:
		return {"error": "%s debe ser un objeto JSON válido" % option}
	var cfg: Dictionary = (Bot.LEVELS[lvl] as Dictionary).duplicate(true)
	for key: String in changes:
		if not PARAMETER_KEYS.has(key):
			return {"error": "%s: parámetro desconocido o no ajustable: %s" % [option, key]}
		var value: Variant = changes[key]
		if (typeof(value) != TYPE_INT and typeof(value) != TYPE_FLOAT) or not is_finite(float(value)):
			return {"error": "%s: %s debe ser numérico y finito" % [option, key]}
		if key in ["depth", "sure", "noise", "blunder", "guard", "material_guard"] and float(value) != floorf(float(value)):
			return {"error": "%s: %s debe ser entero" % [option, key]}
		cfg[key] = value
	if int(cfg["depth"]) < 1 or int(cfg["depth"]) > 24:
		return {"error": "%s: depth debe estar entre 1 y 24" % option}
	if cfg.has("sure") and (int(cfg["sure"]) < 1 or int(cfg["sure"]) > int(cfg["depth"])):
		return {"error": "%s: sure debe estar entre 1 y depth" % option}
	if float(cfg["random"]) < 0.0 or float(cfg["random"]) > 1.0 or float(cfg["think"]) <= 0.0:
		return {"error": "%s: random debe estar entre 0 y 1 y think debe ser positivo" % option}
	for key: String in ["noise", "blunder", "guard", "material_guard"]:
		if float(cfg.get(key, 0)) < 0.0:
			return {"error": "%s: %s no puede ser negativo" % [option, key]}
	return {"config": cfg}


static func hybrid_config(lvl: int, raw: String) -> Dictionary:
	if not HybridRival.applies(lvl):
		return {"error": "--hibrido: el nivel %d no lo juega el híbrido" % lvl}
	var parser := JSON.new()
	if parser.parse(raw) != OK:
		return {"error": "--hibrido debe ser un objeto JSON válido: %s" % parser.get_error_message()}
	var changes: Variant = parser.data
	if not changes is Dictionary:
		return {"error": "--hibrido debe ser un objeto JSON válido"}
	var cfg := HybridRival.params_for(lvl)
	for key: String in changes:
		if not HYBRID_KEYS.has(key):
			return {"error": "--hibrido: parámetro desconocido: %s" % key}
		var value: Variant = changes[key]
		if (typeof(value) != TYPE_INT and typeof(value) != TYPE_FLOAT) or not is_finite(float(value)):
			return {"error": "--hibrido: %s debe ser numérico y finito" % key}
		if key != "mean_loss" and float(value) != floorf(float(value)):
			return {"error": "--hibrido: %s debe ser entero" % key}
		cfg[key] = value
	if int(cfg["nodes"]) < 100 or int(cfg["multipv"]) < 1 or int(cfg["multipv"]) > 32 \
			or float(cfg["mean_loss"]) < 0.0 or int(cfg["max_loss"]) < 0 or int(cfg["second_repeat"]) < 0:
		return {"error": "--hibrido: valores fuera de rango"}
	return {"config": cfg}


static func settings(args: Dictionary) -> Dictionary:
	for key: String in ["a", "partidas", "semilla", "apertura-offset"]:
		if args.has(key) and not str(args[key]).is_valid_int():
			return {"error": "--%s debe ser un entero" % key}
	var a := int(args.get("a", "0"))
	var b := str(args.get("b", "1"))
	var games := int(args.get("partidas", "10"))
	var seed_base := int(args.get("semilla", "1"))
	var offset := int(args.get("apertura-offset", "0"))
	if games <= 0 or seed_base < 0 or offset < 0:
		return {"error": "partidas debe ser positivo; semilla y apertura-offset no pueden ser negativos"}
	if str(args.get("salida", "res.json")).strip_edges() == "":
		return {"error": "--salida no puede estar vacía"}
	var ca := candidate_config(a, str(args.get("pa", "{}")), "--pa")
	if ca.has("error"):
		return ca
	var hybrid := {}
	if args.has("hibrido"):
		var ch := hybrid_config(a, str(args["hibrido"]))
		if ch.has("error"):
			return ch
		hybrid = ch["config"]
	var cb := {}
	var sf := b.begins_with("sf:") or b.begins_with("sfn:")
	if sf and not hybrid.is_empty():
		return {"error": "--hibrido: B debe ser un nivel del rival interno, no Stockfish"}
	if sf:
		var amount := b.substr(4 if b.begins_with("sfn:") else 3)
		if not amount.is_valid_int() or int(amount) <= 0:
			return {"error": "--b requiere un Elo o un número de nodos positivo"}
		if args.has("pb"):
			return {"error": "--pb solo se admite cuando B es otro nivel de Bot"}
		cb = {"motor": "Stockfish", "modo": "nodos" if b.begins_with("sfn:") else "UCI_Elo", "valor": int(amount)}
	else:
		if not b.is_valid_int():
			return {"error": "--b debe ser un nivel, sf:Elo o sfn:Nodos"}
		var candidate_b := candidate_config(int(b), str(args.get("pb", "{}")), "--pb")
		if candidate_b.has("error"):
			return candidate_b
		cb = candidate_b["config"]
	return {"a": a, "b": b, "partidas": games, "semilla": seed_base, "apertura_offset": offset,
		"config_a": ca["config"], "config_b": cb, "hibrido": hybrid}


func _fail(message: String) -> void:
	_error = message
	print("ERROR: %s" % message)
	_stop_sf()
	quit(1)


func _stop_sf() -> void:
	if _sf_pid >= 0:
		if OS.is_process_running(_sf_pid):
			_sf_send("quit")
			OS.kill(_sf_pid)
		if _sf_pipe != null:
			_sf_pipe.close()
		_sf_pid = -1


## Una partida. Devuelve 1 (ganan blancas), 0 (tablas), −1 (ganan negras) o GAME_ERROR.
func _play(bot_a: Bot, bot_b: Bot, a_white: bool, opening: String) -> int:
	var pos := Chess.from_fen(Bot.OPENING_START)
	var played: Array = []
	var history: Array = [pos.fen()]
	for u in opening.split(" ", false):
		var m0 := pos.find_uci(u)
		if m0 < 0:
			_error = "apertura ilegal: %s en %s" % [u, pos.fen()]
			return GAME_ERROR
		pos.apply(m0)
		played.append(u)
		history.append(pos.fen())
	var start := Bot.OPENING_START
	var sf_ms := SF_START_MS
	_sf_finishing = false
	_end = "límite de 160 jugadas"
	for ply in 160:
		_end_fen = pos.fen()
		if pos.legal_moves().is_empty():
			if pos.in_check():
				_end = "mate"
				return -1 if pos.turn == 0 else 1
			_end = "ahogado"
			return 0
		if pos.half >= 100 or _bare(pos):
			_end = "50 jugadas" if pos.half >= 100 else "sin material"
			return 0
		# El historial llega a ambos rivales, como en la app: sin él se regalan tablas por repetición.
		var seen := WarChess.count_positions(history)
		if int(seen.get(pos.position_key(), 0)) >= 3:
			_end = "repetición"
			return 0
		bot_a.seen_positions = seen
		if bot_b != null:
			bot_b.seen_positions = seen
		var a_turn := (pos.turn == 0) == a_white
		var m := -1
		if a_turn and not _hybrid_params.is_empty():
			var hybrid := HybridRival.new()
			var t_h := Time.get_ticks_msec()
			var uci := await hybrid.choose(_engine, bot_a, pos, seen,
					int(float(Bot.LEVELS[bot_a.level]["think"]) * 1000.0), _hybrid_params)
			_hybrid_ms += Time.get_ticks_msec() - t_h
			_hybrid_moves += 1
			_hybrid_loss += int(hybrid.last_pick.get("loss", 0))
			_hybrid_target += int(hybrid.last_pick.get("target", 0))
			m = pos.find_uci(uci)
			if m < 0:
				_error = "el híbrido no contestó una jugada válida (%s)" % uci
				return GAME_ERROR
		elif a_turn:
			m = bot_a.choose(pos)
		elif bot_b != null:
			m = bot_b.choose(pos)
		else:
			var t0 := Time.get_ticks_msec()
			m = pos.find_uci(_sf_move(start, played, sf_ms, pos.fen()))
			sf_ms -= float(Time.get_ticks_msec() - t0)
			if sf_ms <= 0.0:
				_error = "Stockfish agotó su tiempo; la tanda no sirve para calibrar su fuerza"
				return GAME_ERROR
			sf_ms += SF_INC_MS
		if m < 0 or not pos.legal_moves().has(m):
			_error = "jugada no válida en %s%s" % [pos.fen(), " · " + _error if _error != "" else ""]
			return GAME_ERROR
		played.append(Chess.uci(m))
		pos.apply(m)
		history.append(pos.fen())
	_end_fen = pos.fen()
	# Un mate en la última media jugada permitida también es victoria, no tablas por el límite.
	if pos.legal_moves().is_empty():
		_end = "mate" if pos.in_check() else "ahogado"
		return (-1 if pos.turn == 0 else 1) if pos.in_check() else 0
	return 0


func _bare(pos: Chess) -> bool:
	var minors := 0
	for p in pos.b:
		if p == 0:
			continue
		var t := Chess.type_of(p)
		if t == Chess.PAWN or t == Chess.ROOK or t == Chess.QUEEN:
			return false
		if t == Chess.KNIGHT or t == Chess.BISHOP:
			minors += 1
	return minors <= 1


# ---------------------------------------------------------------- Stockfish por UCI

func _sf_start(path: String, elo: int) -> bool:
	var info := OS.execute_with_pipe(path, [])
	if info.is_empty():
		return false
	_sf_pipe = info["stdio"]
	_sf_pid = int(info["pid"])
	_sf_send("uci")
	if _sf_wait("uciok") == "":
		return false
	if elo > 0 and (_sf_elo_min <= 0 or _sf_elo_max <= 0 or elo < _sf_elo_min or elo > _sf_elo_max):
		_error = "Stockfish admite UCI_Elo entre %d y %d; se pidió %d" % [_sf_elo_min, _sf_elo_max, elo]
		return false
	_sf_send("setoption name Threads value 1")
	_sf_send("setoption name Hash value 16")
	if elo > 0:
		_sf_send("setoption name UCI_LimitStrength value true")
		_sf_send("setoption name UCI_Elo value %d" % elo)
	_sf_send("isready")
	return _sf_wait("readyok") != ""


func _sf_send(line: String) -> void:
	_sf_pipe.store_string(line + "\n")
	_sf_pipe.flush()


func _sf_wait(prefix: String) -> String:
	var until := Time.get_ticks_msec() + 30000
	while Time.get_ticks_msec() < until:
		var line := _sf_pipe.get_line()
		if line.begins_with("id name "):
			_sf_name = line.substr(8)
		if line.begins_with("option name UCI_Elo type spin "):
			var words := line.split(" ", false)
			var lo := words.find("min")
			var hi := words.find("max")
			if lo >= 0 and lo + 1 < words.size() and hi >= 0 and hi + 1 < words.size():
				_sf_elo_min = int(words[lo + 1])
				_sf_elo_max = int(words[hi + 1])
		if line.begins_with(prefix):
			return line
		if line == "":
			OS.delay_msec(2)
	_error = "Stockfish no responde (%s)" % prefix
	return ""


func _sf_move(start: String, played: Array, clock_ms: float, fen: String = "") -> String:
	var position := "position fen %s moves %s" % [start, " ".join(PackedStringArray(played))] if not played.is_empty() else "position fen %s" % start
	var c := int(clock_ms)
	if _sf_nodes > 0:
		# Como la app (LocalEngine.play_cut): cortado por nodos, con la memoria vacía y un vaivén del 80 al 125 %; con la
		# partida ya ganada, remata a toda fuerza sin vaciar la memoria, hasta que la ventaja desaparezca.
		var move := ""
		if not _sf_finishing:
			_sf_send("ucinewgame")
			_sf_send("isready")
			if _sf_wait("readyok") == "":
				return ""
			_sf_send(position)
			var cut := _sf_go("go nodes %d" % maxi(1, int(_sf_nodes * randf_range(0.8, 1.25))))
			move = str(cut[0])
			_sf_finishing = LocalEngine.finishes(fen, int(cut[1]))
		if _sf_finishing:
			_sf_send(position)
			var sure := _sf_go("go movetime %d" % LocalEngine.FINISH_MS)
			move = str(sure[0])
			_sf_finishing = LocalEngine.finishes(fen, int(sure[1]))
		return move
	_sf_send(position)
	_sf_send("go wtime %d btime %d winc %d binc %d" % [c, c, int(SF_INC_MS), int(SF_INC_MS)])
	var line := _sf_wait("bestmove")
	return line.split(" ")[1] if line.split(" ").size() > 1 else ""


## Manda un «go …» y espera la jugada. Devuelve [jugada, valoración en centipeones desde el bando que mueve].
func _sf_go(command: String) -> Array:
	_sf_send(command)
	var last := ""
	var until := Time.get_ticks_msec() + 30000
	while Time.get_ticks_msec() < until:
		var line := _sf_pipe.get_line()
		if line == "":
			OS.delay_msec(1)
			continue
		if line.begins_with("info ") and line.contains(" pv ") and line.contains(" score ") and not line.contains(" upperbound") and not line.contains(" lowerbound"):
			last = line
		elif line.begins_with("bestmove"):
			return [line.split(" ")[1] if line.split(" ").size() > 1 else "", LocalEngine.score_of(DesktopStockfish.parse(last, line))]
	_error = "Stockfish no responde (bestmove)"
	return ["", 0]
