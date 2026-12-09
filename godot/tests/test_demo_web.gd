extends SceneTree
## Demo web (achessway.com/demo/, preset «Web Demo»): edición sin servidor ni compras, inicio recortado con la
## entrada a la app completa, y el trabajo en segundo plano sin hilos (la exportación web va sin hilos).
## Uso: ACW_DEMO=1 godot --headless --path godot -s tests/test_demo_web.gd

var fallos := 0
var hechos := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_ok(Edicion.demo() and Edicion.offline() and not Edicion.steam(), "ACW_DEMO=1: edición demo, sin servidor")
	_ok(not Premium.test_allowed(), "demo: sin pruebas de Premium")
	var coach := CoachAI.new()
	_ok(CoachAI.tutor_url(coach.cfg) == "" and CoachAI.endpoint_mode(coach.cfg, "", true) == "", "demo: sin servidor ni IA")
	coach.free()
	_ok(Loc.shown_languages() == Loc.LANGUAGES, "fuera del navegador se ofrecen los diez idiomas")

	var demo: Control = (load("res://demo/demo.tscn") as PackedScene).instantiate()
	demo.use_settings = false
	root.add_child(demo)
	for i in 10:
		await process_frame
	var titles: Array = []
	for it: Array in demo._home_items():
		titles.append(str(it[2]))
	_ok(titles.has("Campeonato") and titles.has("Partida online") and titles.back() == "La app completa", "se ven todas las opciones y, al final, la app completa (%s)" % str(titles))
	# Lo de la app completa se puede mirar, pero al empezarlo sale la ventana de Google Play.
	demo._open_campeonato()
	await process_frame
	_ok(demo.confirm_node != null and is_instance_valid(demo.confirm_node) and demo.progress_kind != "campeonato", "campeonato: ventana de la app completa")
	demo._close_confirm()
	demo._open_online_home()
	await process_frame
	_ok(demo.confirm_node != null and is_instance_valid(demo.confirm_node) and demo.progress_kind != "online", "online: ventana de la app completa")
	demo._close_confirm()
	var hard := -1
	var medio1 := -1
	for i in Bot.LEVELS.size():
		if str(Bot.LEVELS[i]["name"]) == "Difícil" and int(Bot.LEVELS[i]["sub"]) == 1:
			hard = i
		if str(Bot.LEVELS[i]["name"]) == "Medio" and int(Bot.LEVELS[i]["sub"]) == 1:
			medio1 = i
	var runs: int = demo.run_id
	demo._start_level(hard)
	await process_frame
	_ok(demo.run_id == runs and demo.confirm_node != null, "rival Difícil 1 (desde la lista de niveles): no empieza, sale la ventana")
	demo._close_confirm()
	demo._start_level(Bot.LEVELS.size() - 1)
	await process_frame
	_ok(demo.run_id == runs and demo.confirm_node != null, "el nivel más alto tampoco")
	demo._close_confirm()
	# El límite va por el puesto en la escalera, no por el Elo (que cambia al volver a medir): Medio 2 ya no entra.
	demo._start_game({"level": Bot.group_levels(2)[1]}, 0)
	await process_frame
	_ok(demo.run_id == runs and demo.confirm_node != null, "rival Medio 2: no empieza, sale la ventana")
	demo._close_confirm()
	demo._start_game({"level": medio1}, 0)
	await process_frame
	_ok(demo.run_id == runs + 1 and demo.mode == "game", "rival Medio 1: empieza la partida")
	demo._start_game({"level": 1}, 0)
	await process_frame
	_ok(demo.run_id == runs + 2 and int(demo.game.get("level", -1)) == medio1,
		"el antiguo Fácil 4 abre Medio 1 y respeta el mismo límite de la demo")
	var was: bool = Premium.coach_on
	demo._on_tutor_toggle()
	await process_frame
	_ok(Premium.coach_on != was and demo.find_children("*", "PanelContainer", true, false).size() > 0, "al tocar el tutor sale el aviso del tutor IA de la app completa")
	demo._on_tutor_toggle()
	demo._go_home_now()
	# Visita guiada del tablero: corre, cambia el tablero y al saltarla vuelve a lo elegido.
	demo._demo_tour(true)
	for i in 30:
		await process_frame
	await create_timer(5.0).timeout
	_ok(demo._tour_card != null, "la visita guiada se ve")
	demo._tour_end()
	await create_timer(0.4).timeout
	_ok(demo._tour_card == null and demo.view.board.piece_set == demo.piece_set, "al saltarla vuelve a las piezas elegidas (%s)" % demo.view.board.piece_set)
	# Entera: acaba sola y deja las piezas sencillas sobre metal, como estaban.
	demo.piece_set = "simple"
	demo.board_style = "metal"
	demo._sync_piece_set()
	demo.view.set_board_style("metal", demo.board_outline)
	demo._demo_tour(true)
	await create_timer(26.0).timeout
	_ok(demo._tour_card == null and demo.view.board.piece_set == "simple" and demo.view.board.style == "metal", "la visita entera acaba sola y vuelve a sencillas sobre metal (%s, %s)" % [demo.view.board.piece_set, demo.view.board.style])

	# Trabajo en segundo plano: con hilos, un hilo; el resultado llega igual por call_deferred.
	var got := []
	var t: Thread = demo._spawn(func() -> void: got.append(1))
	if t != null:
		t.wait_to_finish()
	await process_frame
	_ok(got == [1], "el trabajo en segundo plano se hace (%s)" % ("hilo" if t != null else "sin hilos"))
	# En el navegador el rival acaba siempre la profundidad de su nivel, aunque vaya lento.
	var fen := "r2q1rk1/pp2bppp/2np1n2/2p1p3/2P1P1b1/2NP1NP1/PP2QPBP/R1B2RK1 w - - 0 9"
	# (Con «Medio 2», que calcula tres jugadas: «Medio 1» calcula dos desde el 3 dic y acaba casi siempre a tiempo.)
	var medio2: int = Bot.group_levels(2)[1]
	var short := Bot.new(medio2, "", 1)
	short.time_cap = 0.02
	short.choose(Chess.from_fen(fen))
	var full := Bot.new(medio2, "", 1)
	full.time_cap = 0.02
	full.reach_depth = int(Bot.LEVELS[medio2]["depth"])
	full.choose(Chess.from_fen(fen))
	_ok(int(full.last.get("depth", 0)) == int(Bot.LEVELS[medio2]["depth"]) and int(short.last.get("depth", 9)) < int(full.last.get("depth", 0)),
		"con reach_depth el rival busca entero (profundidad %d frente a %d)" % [int(full.last.get("depth", 0)), int(short.last.get("depth", 0))])
	# Sin hilos (la web): lo que tarda el rival va a su reloj, no al del jugador.
	demo._run_blocking(func() -> void: OS.delay_msec(120), true)
	_ok(demo._blocked_ms >= 110.0 and demo._blocked_bot_ms >= 110.0, "sin hilos se apunta lo que tardó el rival (%.0f ms)" % demo._blocked_bot_ms)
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
