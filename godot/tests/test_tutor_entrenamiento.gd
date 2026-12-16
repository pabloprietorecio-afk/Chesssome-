extends SceneTree
## El tutor IA también en el entrenamiento (3 dic; Pablo preguntó «¿por qué sacrifica a la reina?» mirando una
## variante de un problema y solo se le dijo que el tutor era para las partidas), y la consulta gratis del día: una
## en las partidas y otra en el entrenamiento; a la siguiente, la oferta de la suscripción. Sin red: las respuestas
## del servidor se simulan.
## Uso: godot --headless --path godot -s tests/test_tutor_entrenamiento.gd

var fallos := 0
var hechos := 0
var demo: Control


func _initialize() -> void:
	demo = (load("res://demo/demo.tscn") as PackedScene).instantiate()
	demo.use_settings = false
	root.add_child(demo)
	await _frames(6)
	demo.gesture_hint = false
	demo.tutor_speech.mute_output = true
	Premium._loaded = true
	Premium.purchased = false
	Premium.test_on = false
	Premium.server = {}
	Premium.trial_used = 0
	Premium.trial_run = -1
	demo.player = Assessment.start_test("casual")
	demo.player["done"] = true
	demo.mode = "train"
	demo._close_progress()

	# Sin servidor del tutor (la versión sin IA) no hay nada que preguntar.
	demo.coach.cfg = {"endpoint": ""}
	await _solving("En2NL")
	_ok(not demo._tutor_can_ask() and _ask_button(demo.card_body) == null, "sin servidor del tutor: ni se puede preguntar ni sale el botón")

	# Problema En2NL (mate de Legal): 5…Axd1? 6.Axf7+ Re7 7.Cd5#. Resuelven las blancas.
	demo.coach.cfg = {"endpoint": "", "tutor": "http://127.0.0.1:9/tutor", "tutor_timeout_s": 1, "ask_timeout_s": 1}
	demo.coach.hold_questions = true
	demo._refresh()
	await _frames(2)
	_ok(demo._tutor_can_ask() and demo._train_can_ask() and _ask_button(demo.card_body) != null, "resolviendo un problema se puede preguntar al tutor: botón en la ficha")
	var moves: Array = demo.puzzle["moves"]
	var p: Dictionary = demo._train_ask_payload("  ¿qué miro?  ")
	_ok(p["start"] == str(demo.puzzle["fen"]) and p["moves"] == [moves[0]] and p["player"] == "w" and p["question"] == "¿qué miro?", "se manda el problema desde su posición de partida, con la jugada del rival")
	var prob: Dictionary = p["problema"]
	_ok(prob["resto"] == moves.slice(1) and prob["resuelto"] == false and prob["tema"] == "Ataque a f2 o f7" and not prob.has("intento"), "y lo que falta de la solución, marcada como sin resolver, con el tema")
	_ok(not p.has("shown"), "con el tablero en la posición del problema no hay «ejemplo en pantalla»")

	# La consulta gratis de hoy: se avisa en la ventana antes de gastarla.
	demo._open_ask()
	await _frames(2)
	_ok(demo.ask_state == "edit" and demo.ask_mode == "tutor" and _has_text(demo.confirm_node, "Pregunta al tutor"), "se abre la ventana de preguntas")
	_ok(_has_text(demo.confirm_node, "¿Qué tengo que mirar aquí?") and _has_text(demo.confirm_node, "Es tu consulta gratis de hoy al tutor."), "con ideas del problema y el aviso de que es la consulta gratis de hoy")
	var why := _button_with(demo.confirm_node, "¿Por qué ha jugado eso el rival?")
	_ok(why != null, "el tutor recomienda primero la explicación de la jugada del rival")
	if why != null:
		var calls_before: int = demo.coach.calls
		why.pressed.emit()
		await _frames(2)
		_ok(demo.move_why_open and demo.confirm_node == null and demo.coach.calls == calls_before, "abre la explicación en el tablero sin consultar a la IA")
		demo._toggle_move_why()
		demo._open_ask()
		await _frames(2)
	var help_before := str(demo._try.get("help", ""))
	demo._ask_idea("¿Qué tengo que mirar aquí?")
	await _frames(2)
	var sent: Dictionary = demo.coach.last_sent
	_ok(demo.ask_state == "wait" and sent.get("modo", "") == "entrenamiento" and not sent.has("prueba") and (sent["problema"] as Dictionary)["resuelto"] == false, "al preguntar: se dice que es del entrenamiento (su consulta del día)")
	_ok(help_before == "" and str(demo._try.get("help", "")) == "" and not bool(demo._try["recorded"]), "preguntar no cuenta como ayuda mientras no llegue la respuesta")
	# Mientras piensa, el alumno toca el tablero (cambia el número de tanda): la respuesta vale igual.
	demo.run_id += 3
	demo._on_tutor_answer(0, demo._ask_gen, {"answer": "Mira el rey negro: sigue en e8 y f7 solo lo defiende él.", "show": {"from": 1, "steps": [{"uci": "c4f7", "fen": demo._puzzle_pos(1).fen(), "arrows": []}, {"uci": "e8e7", "fen": demo._puzzle_pos(2).fen(), "arrows": []}]}, "cupo": {}})
	await _frames(2)
	_ok(demo.ask_state == "answer" and _has_text(demo.confirm_node, "Mira el rey negro"), "llega la respuesta aunque el tablero se haya movido entretanto")
	_ok(str(demo._try.get("help", "")) == "tutor" and bool(demo._try["recorded"]), "con la respuesta, el intento cuenta como ayudado (igual que la pista)")
	var show_b := _button_with(demo.confirm_node, "Enséñamelo en el tablero")
	_ok(show_b != null and not show_b.disabled, "con línea: «Enséñamelo en el tablero», activo también en un problema")

	# La línea de la respuesta se recorre como una variante, y de ella se vuelve a resolver.
	demo._open_answer_lesson()
	await _frames(4)
	_ok(not demo.line_on.is_empty() and bool(demo.line_on.get("tutor", false)) and demo.line_ply == 0 and demo.confirm_node == null, "se enseña en el tablero, jugada a jugada")
	_ok(str(demo.line_on["text"]) == "6. Axf7+ Re7" and _has_text(demo.card_body, "El tutor te lo enseña") and _button_with(demo.card_body, "Volver") != null, "con sus jugadas escritas («%s») y el botón para volver" % str(demo.line_on["text"]))
	var on_line: Dictionary = demo._train_ask_payload("¿y luego?")
	_ok((on_line["shown"] as Dictionary)["at"] == 1 and str((on_line["shown"] as Dictionary)["label"]).contains("la línea que enseñaste"), "preguntar desde ahí: el tutor sabe que se mira su línea y por dónde va")
	demo._leave_line()
	await _frames(4)
	_ok(demo.line_on.is_empty() and demo.phase == demo.Phase.SOLVING and demo.view.interactive and _same(demo.view.board.chess.fen(), demo._puzzle_pos(1).fen()), "al volver: la posición del problema, lista para jugar")

	# El servidor ya ha dicho que la de hoy está gastada: la oferta, sin llegar a preguntar.
	Premium.set_status({"premium": false, "tutor": false, "quedan": 0, "extra": 0, "gratis": 40, "caduca": 0, "mes": 200, "hoy": {"dia": Premium.today(), "partida": 1, "entrenamiento": 0}})
	_ok(not Premium.train_ask_allowed() and Premium.daily_left("partida") and Premium.explain_allowed(-1), "gastada la del entrenamiento, la de las partidas sigue")
	var calls: int = demo.coach.calls
	demo._open_ask()
	await _frames(2)
	_ok(demo.confirm_node == demo._premium_offer_node and demo._premium_offer_reason == "hoy" and _has_text(demo.confirm_node, "Ya has usado tu consulta gratis de hoy al tutor. Mañana tienes otra."), "segunda pregunta del día: la ventana de la suscripción, con su motivo")
	_ok(_has_text(demo.confirm_node, "Tutor IA"), "y la suscripción Tutor IA a la vista")
	demo._close_confirm()
	demo.ask_mode = "tutor"
	demo.ask_text = "otra pregunta"
	demo._send_question()
	await _frames(2)
	_ok(demo.coach.calls == calls and demo._premium_offer_reason == "hoy" and demo.confirm_node == demo._premium_offer_node, "tampoco por el asistente o una idea: no se gasta una petición")
	demo._close_confirm()
	# Lo de ayer no cuenta: se pregunta, y decide el servidor.
	Premium.set_status({"premium": false, "tutor": false, "quedan": 0, "extra": 0, "gratis": 40, "caduca": 0, "mes": 200, "hoy": {"dia": "2000-01-01", "partida": 0, "entrenamiento": 0}})
	_ok(Premium.train_ask_allowed() and Premium.explain_allowed(-1), "un estado de otro día no bloquea: mañana hay otra")
	# Con recargas o con la suscripción no hay aviso de «consulta gratis».
	Premium.set_status({"premium": false, "tutor": false, "quedan": 0, "extra": 5, "gratis": 40, "caduca": 0, "mes": 200, "hoy": {"dia": Premium.today(), "partida": 0, "entrenamiento": 0}})
	demo._open_ask()
	await _frames(2)
	_ok(demo.ask_state == "edit" and not _has_text(demo.confirm_node, "Es tu consulta gratis de hoy al tutor."), "con recargas se pregunta sin más, aunque la del día esté gastada")
	demo._close_confirm()
	Premium.set_status({"premium": false, "tutor": false, "quedan": 0, "extra": 0, "gratis": 40, "caduca": 0, "mes": 200})

	# El servidor contesta 402 «hoy» (otra sesión la gastó): la misma oferta.
	demo._open_ask()
	demo.ask_text = "¿por qué ha comido la dama?"
	demo._send_question()
	await _frames(2)
	demo._on_tutor_answer(demo.run_id, demo._ask_gen, {"_error": 402, "_motivo": "hoy"})
	await _frames(2)
	_ok(demo._premium_offer_reason == "hoy" and demo.confirm_node == demo._premium_offer_node, "402 «hoy» del servidor: la oferta de la suscripción")
	demo._close_confirm()

	# Una jugada fallada y su variante «Qué pasaría»: se manda lo que probó y lo que la app ya explicó.
	await _solving("En2NL")
	demo.view.show_move("e5f7")
	demo._on_move_played("e5f7")
	await _until(func() -> bool: return demo.phase == demo.Phase.WRONG)
	await _frames(4)
	_ok(demo._train_can_ask() and _ask_button(demo.card_body) != null, "tras fallar también se puede preguntar")
	var wrong: Dictionary = demo._train_ask_payload("¿por qué no vale?")
	var wprob: Dictionary = wrong["problema"]
	_ok(wprob.get("intento", "") == "e5f7" and wprob["resuelto"] == false and wprob["resto"] == moves.slice(1), "va la jugada que probó; el problema sigue sin resolver")
	_ok(str(wprob.get("dicho", "")).length() > 10 and not str(wprob["dicho"]).contains("Axf7"), "y lo que la app le explicó, sin la frase que dice cuál era la buena: «%s»" % str(wprob.get("dicho", "")).left(90))
	var line: Dictionary = {}
	for l: Dictionary in (demo._shown_exp()["levels"][2] as Dictionary)["lines"]:
		if str(l.get("tone", "")) == "bad":
			line = l
	demo._step_line(line, 1)
	await _frames(4)
	_ok(_ask_button(demo.card_body) != null, "recorriendo «Qué pasaría», el botón de preguntar está en su bloque")
	var onl: Dictionary = demo._train_ask_payload("¿Por qué sacrifica a la reina? No lo entiendo.")
	var shown: Dictionary = onl["shown"]
	_ok(shown["start"] == str(line["fen"]) and shown["moves"] == (line["ucis"] as Array).slice(0, 12) and shown["at"] == 2 and str(shown["label"]).contains("Qué pasaría"), "se manda la variante entera y por qué jugada va (%d de %d)" % [int(shown["at"]), (line["ucis"] as Array).size()])
	_ok(str((onl["problema"] as Dictionary).get("dicho", "")).contains("La dama estaba atacada por el caballo de f7"), "con la nota de esa jugada, que es lo que tiene delante")
	_ok(demo._ask_ideas().has("¿Por qué juega eso?"), "y las ideas para empezar son de la variante")
	demo._leave_line()
	await _frames(4)

	# El asistente lleva la pregunta al tutor también aquí (antes: «solo contesta en una partida»).
	var before_calls: int = demo.coach.calls
	var note: String = await demo._run_assistant_action("preguntar_tutor", {"pregunta": "¿Por qué sacrifica a la reina?"})
	await _frames(2)
	_ok(note == "" and demo.ask_mode == "tutor" and demo.ask_state == "wait" and demo.coach.calls == before_calls + 1, "«preguntar_tutor» del asistente: la pregunta sale hacia el tutor")
	# Una respuesta de otro problema no se enseña.
	var gen: int = demo._ask_gen
	demo._ask_puzzle = "otro"
	demo._on_tutor_answer(demo.run_id, gen, {"answer": "Respuesta de otro problema."})
	_ok(demo.ask_state == "wait", "la respuesta de otro problema se descarta")
	demo._ask_puzzle = "En2NL"
	demo._on_tutor_answer(demo.run_id, gen, {"answer": "Porque así gana tiempo."})
	await _frames(2)
	_ok(demo.ask_state == "answer" and demo.ask_history.size() == 2 and str(demo.ask_history[0]["a"]).begins_with("Mira el rey negro"), "el hilo de preguntas sigue mientras sea el mismo problema")
	demo._close_confirm()

	# Resuelto: ya no hay secreto.
	await _solving("s0EyX")
	# La respuesta del problema anterior no se queda en la ventana de este.
	demo.ask_state = "answer"
	demo._open_ask()
	await _frames(2)
	_ok(demo.ask_state == "edit" and not _has_text(demo.confirm_node, "Porque así gana tiempo."), "al abrir en otro problema, la ventana empieza limpia")
	demo.ask_text = "¿qué miro?"
	demo._send_question()
	_ok(demo.ask_history.is_empty() and not (demo.coach.last_sent as Dictionary).has("previous") and (demo.coach.last_sent as Dictionary)["player"] == "b", "en otro problema el hilo empieza de cero (y resuelven las negras)")
	demo._on_tutor_answer(demo.run_id, demo._ask_gen, {"_error": 0})
	await _frames(2)
	_ok(demo.ask_state == "error" and str(demo._try.get("help", "")) == "", "sin conexión: lo dice, y no cuenta como ayuda")
	demo._close_confirm()
	await _solving("En2NL")
	demo.view.show_move("c4f7")
	demo._on_move_played("c4f7")
	await _until(func() -> bool: return demo.phase == demo.Phase.SOLVING and demo.ask_step == 3)
	var mid: Dictionary = demo._train_ask_payload("¿y ahora?")
	_ok(mid["moves"] == moves.slice(0, 3) and (mid["problema"] as Dictionary)["resto"] == [moves[3]] and (mid["problema"] as Dictionary)["resuelto"] == false, "a mitad del problema: lo jugado hasta ahí y lo que falta")
	demo.view.show_move("c3d5")
	demo._on_move_played("c3d5")
	await _until(func() -> bool: return demo.phase == demo.Phase.SOLVED)
	await _frames(4)
	demo.result_popup = false
	demo._close_confirm()
	demo._refresh()
	await _frames(2)
	var done: Dictionary = demo._train_ask_payload("¿por qué funciona?")
	_ok(done["moves"] == moves and (done["problema"] as Dictionary)["resuelto"] == true and (done["problema"] as Dictionary)["resto"] == [], "resuelto: va la solución entera y se puede explicar")
	_ok(demo._train_can_ask() and demo._ask_ideas().has("¿Por qué funciona la solución?"), "y se puede seguir preguntando, con ideas de problema resuelto")

	# Donde no: el test de nivel y el nivel Kids.
	demo.mode = "test"
	_ok(not demo._train_can_ask(), "en el test de nivel no hay tutor")
	demo.mode = "train"
	demo.kids = true
	_ok(not demo._train_can_ask(), "ni en el nivel Kids")
	demo.kids = false
	# Ni con el inicio (u otra página) encima: el problema no está a la vista.
	demo._open_home()
	await _frames(4)
	_ok(not demo._train_can_ask() and not demo._tutor_can_ask(), "con el inicio encima no se pregunta por un problema que no se ve")
	demo._close_progress()
	await _frames(2)
	_ok(demo._train_can_ask(), "de vuelta en el problema, sí")

	# Notación de una línea que empiezan las negras.
	_ok(SanEs.line_text("8/1k3p2/1p1b2p1/3bN3/3R1PP1/1P6/8/6K1 b - - 0 34", ["d6c5", "e5d3", "c5d4"]) == "34… Ac5 35. Cd3 Axd4+", "línea desde las negras: «34… Ac5 35. Cd3 Axd4+»")

	Premium.server = {}
	Premium.save_state()
	print("TODO OK" if fallos == 0 else "FALLOS: %d de %d" % [fallos, hechos])
	quit(1 if fallos > 0 else 0)


## Empieza el problema y espera a que le toque a quien resuelve.
func _solving(id: String) -> void:
	demo._start(int(demo._index_of[id]))
	await create_timer(0.5).timeout
	demo._begin()
	await _until(func() -> bool: return demo.phase == demo.Phase.SOLVING)
	await _frames(2)


func _same(a: String, b: String) -> bool:
	return Array(a.split(" ")).slice(0, 4) == Array(b.split(" ")).slice(0, 4)


func _ask_button(node: Node) -> Button:
	if node is Button and bool(node.get_meta("ask_tutor", false)) and (node as Button).is_visible_in_tree():
		return node as Button
	for c in node.get_children():
		var b := _ask_button(c)
		if b != null:
			return b
	return null


func _has_text(node: Node, text: String) -> bool:
	if node == null:
		return false
	if (node is Label and (node as Label).text.contains(Loc.t(text))) or (node is Button and str(node.get_meta("label", "")).contains(text)):
		return true
	for c in node.get_children():
		if _has_text(c, text):
			return true
	return false


func _button_with(node: Node, text: String) -> Button:
	if node == null:
		return null
	if node is Button and str(node.get_meta("label", "")).contains(text):
		return node as Button
	for c in node.get_children():
		var b := _button_with(c, text)
		if b != null:
			return b
	return null


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _until(cond: Callable, seconds: float = 20.0) -> void:
	var t0 := Time.get_ticks_msec()
	while not cond.call() and Time.get_ticks_msec() - t0 < int(seconds * 1000.0):
		await process_frame


func _ok(cond: bool, what: String) -> void:
	hechos += 1
	if cond:
		print("ok    " + what)
	else:
		fallos += 1
		print("FALLO: " + what)
