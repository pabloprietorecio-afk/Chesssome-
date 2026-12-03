extends SceneTree
## Versión de PC (Steam, 29 nov): Stockfish como programa junto al ejecutable (DesktopStockfish), edición sin IA ni
## compras, y la pantalla horizontal (tablero a la izquierda, la app en una columna a la derecha).
## Uso: ACW_STEAM=1 ACW_STOCKFISH=$(which stockfish) godot --headless --path godot -s tests/test_pc.gd
## (sin ACW_STOCKFISH, las pruebas del motor se saltan).

var fallos := 0
var hechos := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	# Lectura de la salida UCI, igual que el complemento de Android.
	var raw := DesktopStockfish.parse("info depth 18 seldepth 25 multipv 1 score cp -34 nodes 1 nps 1 pv e7e5 g1f3 b8c6", "bestmove e7e5 ponder g1f3")
	_ok(raw == "move=e7e5;depth=18;cp=-34;nodes=1;pv=e7e5,g1f3,b8c6", "salida UCI → formato del complemento (%s)" % raw)
	var parsed := LocalEngine.parse(raw, "rnbqkbnr/pppppppp/8/8/4P3/8/PPPP1PPP/RNBQKBNR b KQkq - 0 1")
	_ok(int(parsed.get("centipawns", 0)) == 34 and parsed["move"] == "e7e5", "y desde las blancas (%s)" % str(parsed))
	_ok(DesktopStockfish.parse("info depth 9 score mate 2 pv a1a8", "bestmove a1a8") == "move=a1a8;depth=9;mate=2;pv=a1a8", "mate")

	_ok(Edicion.steam(), "ACW_STEAM=1: edición de Steam")
	_ok(Premium.full_game(), "Steam: el juego completo va incluido")
	_ok(not Premium.test_allowed(), "Steam: sin pruebas de Premium")
	var coach := CoachAI.new()
	_ok(CoachAI.tutor_url(coach.cfg) == "" and CoachAI.assistant_url(coach.cfg) == "" and CoachAI.endpoint_mode(coach.cfg, "", true) == "", "Steam: sin servidor ni IA")
	coach.free()

	if DesktopStockfish.binary_path() != "":
		var eng := LocalEngine.new()
		root.add_child(eng)
		_ok(eng.available(), "Stockfish en el PC disponible")
		var a := await eng.analyze("6k1/5ppp/8/8/8/8/5PPP/R5K1 w - - 0 1", 300)
		_ok(str(a.get("move", "")) == "a1a8" and a.get("mate") == 1, "ve el mate del pasillo (%s)" % str(a))
		var mv := await eng.play("rnbqkbnr/pppppppp/8/8/8/8/PPPPPPPP/RNBQKBNR w KQkq - 0 1", 100, 1400)
		_ok(Chess.from_fen("rnbqkbnr/pppppppp/8/8/8/8/PPPPPPPP/RNBQKBNR w KQkq - 0 1").find_uci(mv) >= 0, "juega como rival con su Elo (%s)" % mv)
		# «Experto» 1 a 3 (3 dic): a toda fuerza con el cálculo cortado por nodos. El análisis de antes fue con varios
		# hilos; la jugada cortada pasa a uno y no se pasa de su límite (con margen, por si el Stockfish de la máquina
		# es antiguo y cuenta distinto).
		var cut_mv := await eng.play_nodes("r2qkbnr/ppp2pp1/2n4p/4p1N1/P1bp3P/6N1/1P1PPPP1/R1BQKB1R w KQkq - 0 10", 1500, 600)
		_ok(Chess.from_fen("r2qkbnr/ppp2pp1/2n4p/4p1N1/P1bp3P/6N1/1P1PPPP1/R1BQKB1R w KQkq - 0 10").find_uci(cut_mv) >= 0 and eng.last_nodes_used > 0 and eng.last_nodes_used <= 1200,
			"juega con el cálculo cortado en 600 nodos (%s, gastó %d)" % [cut_mv, eng.last_nodes_used])
		# Y con la partida ya ganada (dama y torre contra rey) no se corta: remata a toda fuerza y sigue rematando.
		var won := "8/8/4k3/8/8/8/1Q1R4/4K3 w - - 0 1"
		var fin: Dictionary = await eng.play_cut(won, 1500, 600, false)
		_ok(Chess.from_fen(won).find_uci(str(fin["move"])) >= 0 and bool(fin["finishing"]) and eng.last_finished, "con la partida ganada, remata a toda fuerza (%s)" % str(fin))
		var a2 := await eng.analyze("6k1/5ppp/8/8/8/8/5PPP/R5K1 w - - 0 1", 300)
		_ok(str(a2.get("move", "")) == "a1a8", "y después el análisis sigue bien (%s)" % str(a2.get("move", "")))
		eng.queue_free()
		await process_frame
	else:
		print("(sin ACW_STOCKFISH: no se prueba el motor)")

	# Pantalla horizontal: la app en la columna de la derecha y el tablero a la izquierda, de arriba abajo.
	root.size = Vector2i(1920, 1080)
	root.content_scale_size = Vector2i(1080, 1920)
	var demo: Control = (load("res://demo/demo.tscn") as PackedScene).instantiate()
	demo.use_settings = false
	root.add_child(demo)
	for i in 10:
		await process_frame
	var canvas: Vector2 = demo.get_viewport_rect().size
	_ok(demo.wide, "horizontal: modo ancho (lienzo %s)" % str(canvas))
	_ok(absf(demo.size.x - roundf(canvas.y * demo.WIDE_COLUMN)) < 2.0, "la columna mide %.0f (lienzo %s)" % [demo.size.x, str(canvas)])
	_ok(demo.view.position.x < 0.0 and absf(demo.view.size.x + demo.view.position.x) < 2.0 and absf(demo.view.size.y - canvas.y) < 2.0, "el tablero ocupa la izquierda entera (%s, %s)" % [str(demo.view.position), str(demo.view.size)])
	_ok(demo.board_slot.custom_minimum_size.y == 0.0, "en la columna no hay hueco de tablero")
	root.size = Vector2i(1080, 2400)
	for i in 10:
		await process_frame
	_ok(not demo.wide and demo.offset_left == 0.0, "en vertical, como siempre")
	_ok(demo.board_slot.custom_minimum_size.y > 300.0, "y el tablero vuelve a su hueco (%.0f)" % demo.board_slot.custom_minimum_size.y)
	demo.queue_free()

	print("%d/%d comprobaciones" % [hechos - fallos, hechos])
	if fallos == 0:
		print("TODO OK")
	quit(1 if fallos > 0 else 0)


func _ok(cond: bool, what: String) -> void:
	hechos += 1
	if cond:
		print("ok  ", what)
	else:
		fallos += 1
		print("MAL ", what)
