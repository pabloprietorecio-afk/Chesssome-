extends SceneTree
## Nombre de la pieza elegida bajo el tablero (cada pieza con su color, también en la silueta) y jugada
## preparada (premove) durante el turno rival: se ejecuta sola al llegar el turno si sigue legal, se
## cancela con aviso si no, se puede cancelar a mano y la promoción se elige al prepararla.
## Uso: godot --headless --path godot -s tests/test_premove.gd

var fallos := 0
var hechos := 0


func _initialize() -> void:
	_logic()
	await _screen()
	print("%d comprobaciones, %d fallos" % [hechos, fallos])
	quit(1 if fallos > 0 else 0)


func _logic() -> void:
	# Colores pedidos por Pablo y nombre de la app.
	_ok(Premove.color_of(Chess.PAWN) == Color("20242e"), "peón negro")
	_ok(Premove.color_of(Chess.BISHOP) == Color("2563eb"), "alfil azul")
	_ok(Premove.color_of(Chess.KNIGHT) == Color("1f9a52"), "caballo verde")
	_ok(Premove.color_of(Chess.ROOK) == Color("8a5a2b"), "torre marrón")
	_ok(Premove.color_of(Chess.QUEEN) == Color("e5484d"), "dama roja")
	_ok(Premove.color_of(Chess.KING) == Color("7c3aed"), "rey morado")

	# Destinos geométricos: la torre prepara tras su propio peón; el peón, una captura aún vacía.
	var start := Chess.from_fen(Board3D.START_FEN)
	var rook_dests := Premove.destinations(start, Chess.sq_index("a1"), 0)
	_ok(rook_dests.has(Chess.sq_index("a4")), "la torre puede preparar a4 tras el peón de a2")
	_ok(not rook_dests.has(Chess.sq_index("b1")), "pero no sobre el caballo propio de b1")
	var pawn_dests := Premove.destinations(start, Chess.sq_index("e2"), 0)
	_ok(pawn_dests.has(Chess.sq_index("d3")) and pawn_dests.has(Chess.sq_index("f3")),
			"el peón puede preparar capturas en casillas vacías")
	_ok(pawn_dests.has(Chess.sq_index("e4")), "y el avance doble")
	_ok(Premove.destinations(start, Chess.sq_index("e7"), 0).is_empty(), "sin pieza propia no hay destinos")

	# Enroque preparable desde la casilla de salida.
	var castle := Chess.from_fen("4k3/8/8/8/8/8/8/R3K2R w KQ - 0 1")
	var king_dests := Premove.destinations(castle, Chess.sq_index("e1"), 0)
	_ok(king_dests.has(Chess.sq_index("g1")) and king_dests.has(Chess.sq_index("c1")), "enroques preparables")

	# Promoción: las cuatro piezas al preparar.
	var promo := Chess.from_fen("4k3/P7/8/8/8/8/8/4K3 w - - 0 1")
	_ok(Premove.moves(promo, Chess.sq_index("a7"), 0).size() == 8, "cuatro promociones por destino (a8 y b8)")

	# Al llegar el turno: legal se resuelve, ilegal no.
	_ok(Premove.resolve(start, "g1f3") >= 0, "premove legal se resuelve")
	var check := Chess.from_fen("4k3/8/8/8/8/8/4q3/4K2R w - - 0 1")
	_ok(Premove.resolve(check, "h1h2") < 0, "premove que no atiende el jaque no se resuelve")
	var captured := Chess.from_fen("4k3/8/8/8/8/8/8/4K3 w - - 0 1")
	_ok(Premove.resolve(captured, "g1f3") < 0, "premove de pieza capturada no se resuelve")


func _screen() -> void:
	var demo: Control = (load("res://demo/demo.tscn") as PackedScene).instantiate()
	demo.use_settings = false
	root.add_child(demo)
	await _frames(6)
	# Partida contra la máquina con blancas: el primer turno es del jugador.
	demo._start_game({"variant": "", "level": 1, "title": "Partida", "text": "", "kids": "", "unit": "",
			"clock": []}, 0)
	await create_timer(0.8).timeout
	var view: BoardView3D = demo.view
	var board: Board3D = view.board
	board.anim_mode = Board3D.Anim.NONE

	# Nombre y color al seleccionar en el turno propio; silueta del mismo color.
	_pick(view, Chess.sq_index("g1"))
	await _frames(3)
	_ok(view._piece_pill.visible and view._piece_label.text == "Caballo · g1",
			"bajo el tablero: «%s»" % view._piece_label.text)
	_ok(view._piece_label.get_theme_color("font_color") == Premove.color_of(Chess.KNIGHT),
			"el nombre del caballo va en verde")
	_ok(view.neon.shown() and view.neon.neon == Premove.color_of(Chess.KNIGHT),
			"la silueta del caballo va en verde")
	_pick(view, Chess.sq_index("c1"))
	await _frames(3)
	_ok(view._piece_label.text == "Alfil · c1"
			and view._piece_label.get_theme_color("font_color") == Premove.color_of(Chess.BISHOP)
			and view.neon.neon == Premove.color_of(Chess.BISHOP), "alfil azul en nombre y silueta")
	board.deselect()
	await _frames(3)
	_ok(not view._piece_pill.visible, "al deseleccionar desaparece el nombre")

	# Jugada del jugador y turno rival: se prepara g1-f3 mientras piensa la máquina. Se para el hilo
	# del rival para que la posición no cambie durante la prueba; la respuesta se pone a mano.
	_pick(view, Chess.sq_index("e2"))
	await _frames(2)
	view._try_move(Chess.sq_index("e4"), false)
	demo._stop_game_thread()
	demo.run_id += 1  # la respuesta del rival, si quedó encolada, ya no vale: se pone a mano abajo
	await _frames(3)
	_ok(demo.game_state == "think" and view.premove_enabled, "en turno rival se puede preparar jugada")
	_pick(view, Chess.sq_index("g1"))
	await _frames(3)
	_ok(board.pre_selected == Chess.sq_index("g1"), "pieza propia elegida en turno rival")
	_ok(view._piece_label.text == "Caballo · g1", "y su nombre bajo el tablero")
	_pick(view, Chess.sq_index("f3"))
	await _frames(3)
	_ok(view.has_premove() and board.premove_uci() == "g1f3", "jugada preparada g1f3")
	_ok(view._piece_label.text == "Caballo · g1 → f3", "nombre con destino: «%s»" % view._piece_label.text)

	# Cancelar a mano tocando la misma pieza, y volver a prepararla.
	_pick(view, Chess.sq_index("g1"))
	await _frames(3)
	_ok(not view.has_premove(), "tocar la misma pieza cancela la jugada preparada")
	_pick(view, Chess.sq_index("g1"))
	await _frames(2)
	_pick(view, Chess.sq_index("f3"))
	await _frames(3)
	_ok(board.premove_uci() == "g1f3", "preparada otra vez")

	# Responde el rival (e7e5 a mano, como haría _game_bot_done) y la preparada se juega sola.
	var pos: Chess = board.chess.copy()
	var reply := pos.find_uci("e7e5")
	view.show_move("e7e5")
	demo.game_history.append(board.chess.fen())
	demo.game_moves.append("e7e5")
	demo.game_state = "play"
	view.interactive = true
	demo._refresh()
	demo._try_premove_now()
	await _frames(4)
	_ok(board.chess.b[Chess.sq_index("f3")] != 0 and board.chess.turn == 1,
			"la jugada preparada se ha jugado sola al llegar el turno")
	_ok(not view.has_premove() and not view._piece_pill.visible, "y ya no queda marcada")

	# Ilegal al llegar el turno: se cancela con aviso y no se juega otra cosa.
	demo._stop_game_thread()
	demo.game_state = "think"
	view.interactive = false
	demo._refresh()
	_pick(view, Chess.sq_index("d2"))
	await _frames(2)
	_pick(view, Chess.sq_index("d4"))
	await _frames(3)
	_ok(board.premove_uci() == "d2d4", "preparada d2d4")
	# El rival captura el peón de d2… no puede en una jugada: se pone la posición resultante a mano
	# (dama negra en d2, turno blanco) y se abre el turno.
	view.set_fen("rnb1kbnr/pppp1ppp/8/4p3/4P3/5N2/PPPq1PPP/RNBQKB1R w KQkq - 0 3")
	demo.game_state = "play"
	view.interactive = true
	var cancelled := [false]
	view.premove_cancelled.connect(func() -> void: cancelled[0] = true)
	demo._try_premove_now()
	await _frames(3)
	_ok(cancelled[0] and not view.has_premove(), "premove ilegal: cancelado con aviso")
	_ok(board.chess.turn == 0, "y no se ha jugado ninguna otra jugada")

	# Promoción preparada: se elige la pieza al preparar y corona esa.
	demo.game_state = "think"
	view.interactive = false
	view.set_fen("4k3/P7/8/8/8/8/8/4K3 b - - 0 1")
	demo._refresh()
	_pick(view, Chess.sq_index("a7"))
	await _frames(2)
	_pick(view, Chess.sq_index("a8"))
	await _frames(3)
	_ok(view._promo_panel.visible, "al preparar la coronación se elige pieza")
	view._on_promotion_chosen(Chess.KNIGHT)
	await _frames(3)
	_ok(board.premove_uci() == "a7a8n", "preparada a7a8n (caballo, no dama por defecto)")
	view.show_move("e8e7")
	demo.game_state = "play"
	view.interactive = true
	demo._try_premove_now()
	await _frames(4)
	_ok(Chess.type_of(board.chess.b[Chess.sq_index("a8")]) == Chess.KNIGHT,
			"corona el caballo elegido al preparar")
	demo._stop_game_thread()


func _pick(view: BoardView3D, sq: int) -> void:
	var cam := view.board.camera
	var at := view.view_to_local(cam.unproject_position(Board3D.sq_pos(sq) + Vector3(0.0, 0.35, 0.0)))
	view._on_press(at)
	view._on_release(at)


func _frames(n: int) -> void:
	for i in n:
		await create_timer(0.05).timeout


func _ok(cond: bool, what: String) -> void:
	hechos += 1
	if cond:
		print("ok - ", what)
	else:
		fallos += 1
		printerr("FALLO - ", what)
