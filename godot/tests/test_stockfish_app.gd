extends SceneTree
## Stockfish del móvil fuera del tutor (22 nov): rival «Experto», «Pista» y el análisis de la partida. Desde el 3 dic
## «Experto» 1 a 3 juegan a toda fuerza con el cálculo cortado por nodos (no con UCI_Elo) y abren variado.
## Stockfish simulado (LocalEngine.fake): contesta con la primera jugada legal, o con la que se le diga.
## Uso: godot --headless --path godot -s tests/test_stockfish_app.gd

const GIFT := "r3kbnr/1bqppp1p/p5p1/p1pPP3/2B5/2N2P2/PPP3PP/R2QK1NR w KQkq - 0 12"

var fallos := 0
var hechos := 0
## Jugada que el Stockfish simulado da en una posición (FEN sin contadores), si no, la primera legal.
var answers := {}
## Veces que se le ha preguntado.
var calls := 0
## Valoración (centipeones, desde el bando que mueve) que el Stockfish simulado da en una posición; si no, 30.
var scores := {}


class PresenceDouble extends Online:
	var checks := 0
	var probes := 0
	var gestures: Array[String] = []
	var answer := "gone"

	func send_presence_probe() -> String:
		probes += 1
		return "probe"

	func check_presence(_probe: String) -> String:
		checks += 1
		return answer

	func send_gesture(kind: String) -> bool:
		gestures.append(kind)
		return true

	var claims := 0
	signal claim_ready

	func claim_abandon(_loser: int, _probe: String = "") -> String:
		claims += 1
		await claim_ready
		return "pending"


func _fake(fen: String, _ms: int) -> String:
	calls += 1
	if fen.contains(" moves "):
		var replay := Chess.from_fen(fen.get_slice(" moves ", 0))
		for u in fen.get_slice(" moves ", 1).split(" "):
			replay.apply(replay.find_uci(u))
		fen = replay.fen()
	var key := " ".join(Array(fen.split(" ")).slice(0, 4))
	var pos := Chess.from_fen(fen)
	var mv := str(answers.get(key, ""))
	if mv == "":
		mv = Chess.uci(pos.legal_moves()[0])
	return "move=%s;depth=20;cp=%d;nodes=203;pv=%s" % [mv, int(scores.get(key, 30)), mv]


func _initialize() -> void:
	_ok(GameDetail._engine_score({"mate": 3, "centipawns": null}) == Bot.MATE - 3 and GameDetail._engine_score({"mate": null, "centipawns": -80}) == -80, "puntuación de Stockfish en la escala de la app")
	# Análisis: la misma valoración con un error en una posición ya ganada (+9) no es «error grave».
	var pos := Chess.from_fen(GIFT)
	var m := pos.find_uci("g1e2")
	var won := GameDetail.pre_from_engine(pos, m, {"move": "f3f4", "centipawns": 900, "mate": null, "depth": 20}, {"move": "c7e5", "centipawns": 600, "mate": null, "depth": 20})
	var e_won := GameDetail.entry(null, pos, m, 0, 22, 0.6, won)
	# Con la curva medida (22 nov), un 1500 convierte +6 bastante peor que +9 (un 80 % frente a un 91 %): puede ser
	# «error», pero nunca «error grave». Un 2200 convierte casi igual: como mucho, imprecisión.
	_ok(float(won["drop"]) < 20.0 and e_won["verdict"] != GameDetail.BLUNDER, "ganando de sobra, perder 3 peones de ventaja no es error grave (%s, baja %.1f)" % [e_won["verdict"], float(won["drop"])])
	var won_2200 := GameDetail.pre_from_engine(pos, m, {"move": "f3f4", "centipawns": 900, "mate": null, "depth": 20}, {"move": "c7e5", "centipawns": 600, "mate": null, "depth": 20}, 2200.0)
	var e_won_2200 := GameDetail.entry(null, pos, m, 0, 22, 0.6, won_2200)
	_ok(e_won_2200["verdict"] == GameDetail.GOOD or e_won_2200["verdict"] == GameDetail.INACCURACY, "y para un 2200, como mucho imprecisión (%s, baja %.1f)" % [e_won_2200["verdict"], float(won_2200["drop"])])
	var even := GameDetail.pre_from_engine(pos, m, {"move": "f3f4", "centipawns": 40, "mate": null, "depth": 20}, {"move": "c7e5", "centipawns": -300, "mate": null, "depth": 20})
	var e_even := GameDetail.entry(null, pos, m, 0, 22, 0.6, even)
	_ok(e_even["verdict"] == GameDetail.BLUNDER and e_even["best_san"] == "f4" and str(e_even["paras"]).contains("Dxe5"), "igualado y pierdes una pieza: error grave, la mejor era f4 y permite Dxe5 (%s)" % str(e_even["paras"]))

	# Banco de casos de las chapas (22 nov), igual que en el servidor (worker/test.mjs): regalar un caballo con la
	# partida perdida nunca es «buena», y la curva de puntos esperados es la misma tabla.
	var ce4 := "r4rk1/pp3ppp/5n2/5q2/8/1PN5/P1P1QPPP/6K1 w - - 0 16"
	var ce4_a := {"move": "e2e3", "centipawns": -650, "mate": null, "depth": 16, "continuationArr": ["e2e3", "f5c2", "e3e7", "c2b2"]}
	var ce4_b := {"move": "f5e4", "centipawns": -900, "mate": null, "depth": 16, "continuationArr": ["f5e4", "e2e4", "f6e4", "a2a3"]}
	for elo: float in [800.0, 1500.0, 2200.0]:
		var j := CoachAI.local_judge(ce4, "c3e4", ce4_a, ce4_b, -1, elo)
		_ok(j["verdict"] == "mistake" or j["verdict"] == "blunder", "Ce4 regalando el caballo (Elo %d): %s, pierde %d" % [elo, j["verdict"], int(j.get("material", 0))])
		# Ya perdida antes de la jugada del rival: no le había regalado nada, así que no es «oportunidad perdida».
		var jp := CoachAI.local_judge(ce4, "c3e4", ce4_a, ce4_b, roundi(CoachAI.expected(-650.0, 0, elo)), elo)
		_ok(jp["verdict"] == "mistake" or jp["verdict"] == "blunder", "Ce4 con la partida ya perdida antes (Elo %d): %s" % [elo, jp["verdict"]])
	var pos_ce4 := Chess.from_fen(ce4)
	var pre_ce4 := GameDetail.pre_from_engine(pos_ce4, pos_ce4.find_uci("c3e4"), ce4_a, ce4_b, 1500.0)
	var e_ce4 := GameDetail.entry(null, pos_ce4, pos_ce4.find_uci("c3e4"), 0, 30, 0.6, pre_ce4)
	_ok(e_ce4["verdict"] == GameDetail.MISTAKE or e_ce4["verdict"] == GameDetail.BLUNDER, "y en el análisis de la partida: %s" % e_ce4["verdict"])
	# «Ver cómo seguiría» la mejor: la línea de Stockfish (comprobada jugada a jugada), no una rehecha por el rival de
	# la app con una búsqueda de 0,2 s (Pablo, 30-11: nada de variantes que Stockfish no da por buenas).
	_ok(e_ce4.get("best_line", []) == ["e2e3", "f5c2", "e3e7", "c2b2"], "la mejor con la línea de Stockfish: %s" % str(e_ce4.get("best_line", [])))
	_ok(GameDetail.legal_line(pos_ce4, ["e2e3", "f5c2", "a1a8"], 6) == ["e2e3", "f5c2"], "la línea se corta en la primera jugada ilegal")
	_ok(absf(CoachAI.expected(0.0, 0, 1500.0) - 50.0) < 1.5 and CoachAI.expected(300.0, 0, 1500.0) > CoachAI.expected(100.0, 0, 1500.0), "curva de puntos esperados cargada")
	# El remate de «Experto» 1 a 3 (3 dic): cuándo se da la partida por ganada y cómo se lee la valoración.
	_ok(LocalEngine.finishes(Board3D.START_FEN, 400) and not LocalEngine.finishes(Board3D.START_FEN, 399), "con una pieza de ventaja (400) ya remata; con menos, no")
	_ok(LocalEngine.finishes("8/8/8/4k3/8/8/2BN4/4K3 w - - 0 1", 150) and not LocalEngine.finishes("8/8/8/4k3/8/8/2BN4/4K3 w - - 0 1", 149)
		and not LocalEngine.finishes("4k3/8/5p2/7p/8/2nr1K2/8/8 b - - 6 81", 399), "en un final de cinco piezas o menos basta con 150; con seis, no")
	_ok(LocalEngine.score_of("move=a1a8;depth=9;mate=2;pv=a1a8") == LocalEngine.MATE_CP and LocalEngine.score_of("move=a1a2;mate=-3;pv=a1a2") == -LocalEngine.MATE_CP
		and LocalEngine.score_of("move=e7e5;depth=18;cp=-34;nodes=1;pv=e7e5") == -34 and LocalEngine.score_of("move=e7e5") == 0, "valoración de la respuesta del motor: mate a favor, mate en contra, centipeones y sin dato")
	var demo: Control = (load("res://demo/demo.tscn") as PackedScene).instantiate()
	demo.use_settings = false
	root.add_child(demo)
	await _frames(4)
	demo.view.board.anim_mode = Board3D.Anim.NONE
	demo.gesture_hint = false
	Premium.coach_on = false

	# Sin Stockfish: los cinco niveles de siempre.
	_ok(demo._level_groups() == [0, 1, 2, 3, 4], "sin Stockfish en el móvil, sin «Experto»")
	demo.local_engine.fake = _fake
	_ok(demo._level_groups() == [0, 1, 2, 3, 4, 5], "con Stockfish: «Experto»")
	demo.game_war = true
	_ok(not demo._level_groups().has(5), "en War Chess, no")
	demo.game_war = false

	# Rival «Experto 1»: juega Stockfish a toda fuerza con el cálculo cortado en sus 600 nodos (con el vaivén del 80
	# al 125 %), no con UCI_Elo.
	var cfg := {"variant": "", "level": 13, "title": "Partida", "text": "", "kids": "", "unit": "", "fen": GIFT}
	demo._start_game(cfg, 0)
	await _frames(4)
	answers["r3kbnr/1bqppp1p/p5p1/p1pPP3/2B5/2N2P2/PPP1N1PP/R2QK2R b KQkq -"] = "c7e5"
	demo.view.show_move("g1e2")
	demo._game_move("g1e2")
	await _until(func() -> bool: return demo.game_state == "play" and demo.game_moves.size() == 2)
	_ok(demo.game_moves.size() == 2 and str(demo.game_moves[1]) == "c7e5" and demo.local_engine.last_play_nodes >= 480 and demo.local_engine.last_play_nodes <= 750
		and demo.local_engine.last_play_elo == -1 and demo.local_engine.last_nodes_used == 203,
		"«Experto 1»: contesta Stockfish cortado por nodos, sin UCI_Elo (%s, %d nodos pedidos, Elo %d)" % [str(demo.game_moves), demo.local_engine.last_play_nodes, demo.local_engine.last_play_elo])

	# Pista: la de Stockfish.
	answers[" ".join(Array(demo.view.board.chess.fen().split(" ")).slice(0, 4))] = "d1d4"
	demo._game_hint()
	await _until(func() -> bool: return not demo._hint_busy)
	await _frames(2)
	_ok(demo.game_note.contains("Dd4"), "pista de Stockfish: %s" % demo.game_note)

	# Análisis de la partida: con Stockfish, una entrada por jugada de ambos bandos.
	demo._open_detail()
	await _until(func() -> bool: return demo.detail_done)
	_ok(demo.detail_done and demo.detail.size() == 2 and str(demo.detail[0]["uci"]) == "g1e2" and bool(demo.detail[1]["mine"]) == false and str(demo.detail[0]["verdict"]) != "", "análisis con Stockfish: %s" % str(demo.detail.map(func(x: Dictionary) -> String: return "%s %s" % [x["san"], x["verdict"]])))

	# Pantalla encendida: en la partida sin reloj mientras se toca; a los 5 minutos sin tocar, ya no; en un menú, no.
	var t0 := Time.get_ticks_msec()
	demo._close_progress()
	demo.mode = "game"
	demo.game_state = "play"
	demo._last_touch_ms = t0
	_ok(demo._screen_wanted(t0 + 1000), "partida sin reloj, tocando: encendida")
	_ok(not demo._screen_wanted(t0 + demo.SCREEN_IDLE_MS + 1000), "5 minutos sin tocar: se deja apagar")
	demo.game_clocked = true
	_ok(demo._screen_wanted(t0 + demo.SCREEN_IDLE_MS + 1000), "con reloj: siempre encendida")
	demo.game_state = "over"
	_ok(not demo._screen_wanted(t0 + 61000), "online o con reloj, partida terminada y sin tocar: se deja apagar")
	demo.game_state = "play"
	demo.game_clocked = false
	demo._open_home()
	await _frames(2)
	_ok(not demo._screen_wanted(t0 + 1000), "en el inicio, como cualquier app")

	# Gesto «?» (22 nov): sin respuesta del rival en 20 s, aviso; si contesta, se acaba.
	var row: Control = demo._gesture_row(true)
	var grid: GridContainer = row.get_child(0)
	var inline: Control = demo._gesture_row()
	_ok(grid.get_child_count() == 7 and grid.columns == 4 and (grid.get_child(0) as Button).custom_minimum_size.x >= 160.0 and (inline.get_child(0) as GridContainer).columns == 4, "gestos: siete (con «?»), grandes, en dos filas (también en la tarjeta)")
	inline.free()
	row.free()
	var original: Online = demo.online
	var presence_double := PresenceDouble.new()
	demo.online = presence_double
	presence_double.phase = "playing"
	presence_double.game_id = "fixture"
	presence_double.my_color = 0
	presence_double._applied = 1
	demo.game_color = 0
	presence_double._track_turn()
	presence_double._turn_at = Time.get_ticks_msec() - 31000
	demo._reset_presence()
	demo._online_idle_tick()
	_ok(presence_double.probes == 1 and demo._ping_id == "probe", "al tardar el rival se comprueba sin tocar nada")
	demo._online_idle_tick()
	_ok(presence_double.probes == 1, "no repite una comprobación pendiente")
	demo._ping_at = Time.get_ticks_msec() - 25000
	presence_double.rival_alive_at = -1000000
	await demo._ping_tick()
	_ok(demo._ping_offer and demo._idle_offer_node != null and demo.confirm_node == demo._idle_offer_node and _has_button(demo.confirm_node, "Ganar por abandono"), "sin respuesta confirmada: oferta de ganar")
	presence_double.rival_alive_at = Time.get_ticks_msec() + 1
	await demo._ping_tick()
	_ok(demo._ping_id == "" and not demo._ping_offer and demo.confirm_node == null, "respuesta tardía cierra la oferta sin ventana intrusiva")
	demo._reset_presence()
	demo._hurry_rival()
	_ok(presence_double.probes == 2 and presence_double.gestures == ["tiempo"], "Tu tiempo envía gesto y comprueba presencia")
	demo._ping_at = Time.get_ticks_msec() - 25000
	presence_double.rival_alive_at = -1000000
	presence_double.answer = "unknown"
	await demo._ping_tick()
	_ok(not demo._ping_offer, "fallo de nuestra conexión no da victoria")
	demo._reset_presence()
	demo._ask_rival_here()
	presence_double.rival_alive_at = Time.get_ticks_msec() + 1
	await demo._ping_tick()
	_ok(demo._thinking_node != null and demo.confirm_node == demo._thinking_node and demo._recheck_button.disabled, "respuesta manual: Tu rival está pensando")
	demo._recheck_at = Time.get_ticks_msec() - 1
	demo._recheck_tick()
	_ok(not demo._recheck_button.disabled and (demo._recheck_button.get_meta("label_node") as Label).text == Loc.t("Volver a comprobar"), "a los 20 s se puede volver a comprobar")
	demo._close_thinking()
	demo._reset_presence()
	demo._ping_id = "probe"
	demo._claim_ping_win()
	_ok(presence_double.claims == 1 and demo._abandon_claim_busy and demo.confirm_node != null, "primer toque muestra confirmación y envía")
	demo._claim_ping_win()
	_ok(presence_double.claims == 1, "doble toque no duplica el envío")
	presence_double.claim_ready.emit()
	_ok(not demo._abandon_claim_busy and demo.confirm_node != null, "reclamación pendiente conserva feedback")
	demo._close_confirm()
	demo._reset_presence()
	demo.online = original
	presence_double.free()

	# Comprobación a la vista (3 dic): las jugadas de «Experto» que contesta Stockfish se cuentan y, si no contesta,
	# juega el rival de la app y queda apuntado. Se ve al pie de Opciones.
	_ok(demo.sf_played == 1 and demo.sf_failed == 0, "la jugada de «Experto 1» quedó contada como de Stockfish (%d/%d)" % [demo.sf_played, demo.sf_failed])
	demo._start_game({"variant": "", "level": 14, "title": "Partida", "text": "", "kids": "", "unit": "", "fen": GIFT}, 0)
	await _frames(4)
	answers["r3kbnr/1bqppp1p/p5p1/p1pPP3/2B5/2N2P2/PPP1N1PP/R2QK2R b KQkq -"] = "zzzz"
	demo.view.show_move("g1e2")
	demo._game_move("g1e2")
	await _until(func() -> bool: return demo.game_state == "play" and demo.game_moves.size() == 2)
	_ok(demo.game_moves.size() == 2 and demo.sf_failed == 1 and demo.sf_played == 1, "si Stockfish no da una jugada válida, juega el rival de la app y queda apuntado (%s, %d/%d)" % [str(demo.game_moves), demo.sf_played, demo.sf_failed])
	demo._open_options()
	await _frames(6)
	_ok(_has_text(demo, "Stockfish: OK (d20) · 1/2 · n=203"), "al pie de Opciones: Stockfish responde, cuántas jugadas ha contestado y los nodos de la última cortada")
	demo._open_home()
	await _frames(2)

	# Cada escalón pide más nodos que el anterior, y «Experto 4» juega sin límite (ni de nodos ni de Elo).
	answers.clear()
	var asked: Array = []
	for lv: int in [13, 14, 15]:
		demo._start_game({"variant": "", "level": lv, "title": "Partida", "text": "", "kids": "", "unit": "", "fen": GIFT}, 0)
		await _frames(4)
		demo.view.show_move("g1e2")
		demo._game_move("g1e2")
		await _until(func() -> bool: return demo.game_state == "play" and demo.game_moves.size() == 2)
		asked.append(demo.local_engine.last_play_nodes)
	_ok(asked[0] >= 480 and asked[0] <= 750 and asked[1] >= 1600 and asked[1] <= 2500 and asked[2] >= 4800 and asked[2] <= 7500 and demo.local_engine.last_play_elo == -1,
		"«Experto» 1, 2 y 3 piden 600, 2000 y 6000 nodos (con su vaivén): %s" % str(asked))
	demo._start_game({"variant": "", "level": 16, "title": "Partida", "text": "", "kids": "", "unit": "", "fen": GIFT}, 0)
	await _frames(4)
	demo.view.show_move("g1e2")
	demo._game_move("g1e2")
	await _until(func() -> bool: return demo.game_state == "play" and demo.game_moves.size() == 2)
	_ok(demo.game_moves.size() == 2 and demo.local_engine.last_play_elo == 0 and demo.local_engine.last_play_nodes == asked[2], "«Experto 4»: Stockfish sin límite (Elo %d)" % demo.local_engine.last_play_elo)

	# La primera jugada, variada y sin preguntar a Stockfish: abre con una de las cuatro de siempre y contesta a
	# 1.e4 con una de las cuatro de siempre.
	var before := calls
	var played_before: int = demo.sf_played
	demo._start_game({"variant": "", "level": 13, "title": "Partida", "text": "", "kids": "", "unit": ""}, 1)
	await _until(func() -> bool: return demo.game_state == "play" and demo.game_moves.size() == 1)
	_ok(demo.game_moves.size() == 1 and ["e2e4", "d2d4", "c2c4", "g1f3"].has(str(demo.game_moves[0])) and calls == before and demo.sf_played == played_before,
		"«Experto» con blancas abre con una jugada de siempre, sin preguntar a Stockfish (%s)" % str(demo.game_moves))
	demo._start_game({"variant": "", "level": 15, "title": "Partida", "text": "", "kids": "", "unit": ""}, 0)
	await _frames(4)
	demo.view.show_move("e2e4")
	demo._game_move("e2e4")
	await _until(func() -> bool: return demo.game_state == "play" and demo.game_moves.size() == 2)
	_ok(demo.game_moves.size() == 2 and ["e7e5", "c7c5", "e7e6", "c7c6"].has(str(demo.game_moves[1])) and calls == before,
		"y a 1.e4 contesta con una defensa de siempre, sin preguntar a Stockfish (%s)" % str(demo.game_moves))
	demo.view.show_move("g1f3")
	demo._game_move("g1f3")
	await _until(func() -> bool: return demo.game_state == "play" and demo.game_moves.size() == 4)
	_ok(demo.game_moves.size() == 4 and calls == before + 1 and demo.sf_played == played_before + 1, "desde la segunda jugada ya decide Stockfish (%s)" % str(demo.game_moves))

	# El remate: cuando la jugada cortada ya ve la partida ganada, «Experto» pregunta otra vez a toda fuerza (sin
	# límite) y juega esa; mientras siga ganada, las siguientes van directas a toda fuerza, sin cortar; y si la
	# ventaja se va, vuelve al cálculo cortado.
	var after_gift := "r3kbnr/1bqppp1p/p5p1/p1pPP3/2B5/2N2P2/PPP1N1PP/R2QK2R b KQkq -"
	demo._start_game({"variant": "", "level": 13, "title": "Partida", "text": "", "kids": "", "unit": "", "fen": GIFT}, 0)
	await _frames(4)
	scores[after_gift] = 900
	answers[after_gift] = "c7e5"
	before = calls
	demo.view.show_move("g1e2")
	demo._game_move("g1e2")
	await _until(func() -> bool: return demo.game_state == "play" and demo.game_moves.size() == 2)
	var cut_asked: int = demo.local_engine.last_play_nodes
	_ok(demo.game_moves.size() == 2 and str(demo.game_moves[1]) == "c7e5" and calls == before + 2 and demo.local_engine.last_play_elo == 0 and demo.local_engine.last_finished,
		"con la partida ganada, «Experto 1» remata: jugada cortada y otra a toda fuerza (%d preguntas)" % (calls - before))
	var foot := Label.new()
	root.add_child(foot)
	await demo._engine_check(foot)
	_ok(foot.text.contains(" · n=max"), "y al pie de Opciones se ve que la última fue de remate (%s)" % foot.text.strip_edges())
	foot.queue_free()
	# Siguiente jugada: sigue ganada → directa a toda fuerza (una sola pregunta, sin pedir nodos).
	var white_move := Chess.uci(demo.view.board.chess.legal_moves()[0])
	var probe: Chess = demo.view.board.chess.copy()
	probe.apply(probe.find_uci(white_move))
	var next_key := " ".join(Array(probe.fen().split(" ")).slice(0, 4))
	scores[next_key] = 900
	demo.local_engine.last_play_nodes = -7
	before = calls
	demo.view.show_move(white_move)
	demo._game_move(white_move)
	await _until(func() -> bool: return demo.game_state == "play" and demo.game_moves.size() == 4)
	_ok(demo.game_moves.size() == 4 and calls == before + 1 and demo.local_engine.last_play_nodes == -7 and demo.local_engine.last_finished, "mientras siga ganada, la siguiente va directa a toda fuerza (%d pregunta)" % (calls - before))
	# La ventaja se va (valoración 30): esa jugada aún es a toda fuerza, y la de después vuelve a ir cortada.
	for step in 2:
		white_move = Chess.uci(demo.view.board.chess.legal_moves()[0])
		before = calls
		demo.view.show_move(white_move)
		demo._game_move(white_move)
		await _until(func() -> bool: return demo.game_state == "play" and demo.game_moves.size() == 6 + step * 2)
	_ok(demo.game_moves.size() == 8 and calls == before + 1 and demo.local_engine.last_play_nodes >= 480 and not demo.local_engine.last_finished, "si la ventaja se va, vuelve al cálculo cortado (%d nodos)" % demo.local_engine.last_play_nodes)
	# Deshacer rompe la racha de remate: la siguiente empieza cortada aunque antes estuviera rematando. (Sin
	# deshacer, con esta marca la siguiente iría directa a toda fuerza: es el caso de arriba.)
	demo._sf_finish_at = demo.game_moves.size() - 1
	demo._game_undo()
	await _frames(2)
	white_move = Chess.uci(demo.view.board.chess.legal_moves()[0])
	demo.local_engine.last_play_nodes = -7
	demo.view.show_move(white_move)
	demo._game_move(white_move)
	await _until(func() -> bool: return demo.game_state == "play" and demo.view.board.chess.turn == 0 and demo.local_engine.last_play_nodes != -7)
	_ok(demo.local_engine.last_play_nodes >= 480, "tras deshacer una jugada, «Experto» vuelve a empezar cortado")
	scores.clear()
	answers.clear()

	# Comprobar la ruta de partida real desde todos los grupos con respaldo.
	for lvl in [5, 6, 0, 7, 8, 9, 10, 11, 2, 12, 3, 4]:
		var previous_calls := calls
		before = demo.sf_played
		demo._start_game({"variant": "", "level": lvl, "title": "Partida", "text": "", "kids": "", "unit": ""}, 1)
		await _until(func() -> bool: return demo.game_state == "play" and demo.game_moves.size() == 1)
		_ok(demo.game_moves.size() == 1, "primera jugada de " + Bot.level_name(lvl))
		if lvl in [5, 6, 0, 7, 8, 9]:
			_ok(calls == previous_calls and demo.sf_played == before, "motor interno con Stockfish disponible en " + Bot.level_name(lvl))
		else:
			_ok(demo.sf_played == before + 1 and demo.local_engine.last_play_nodes == LocalEngine.PROFILES[lvl][1], "Stockfish con el perfil de " + Bot.level_name(lvl))

	print("TODO OK" if fallos == 0 else "FALLOS: %d de %d" % [fallos, hechos])
	quit(1 if fallos > 0 else 0)


func _has_text(node: Node, text: String) -> bool:
	if node is Label and (node as Label).text.contains(text):
		return true
	for c in node.get_children():
		if _has_text(c, text):
			return true
	return false


func _has_button(node: Node, text: String) -> bool:
	if node is Button and str(node.get_meta("label", "")) == text:
		return true
	for c in node.get_children():
		if _has_button(c, text):
			return true
	return false


func _until(cond: Callable) -> void:
	for i in 1500:
		if cond.call():
			return
		await process_frame


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _ok(cond: bool, what: String) -> void:
	hechos += 1
	if not cond:
		fallos += 1
		print("FALLO: " + what)
