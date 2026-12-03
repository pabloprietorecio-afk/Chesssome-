extends SceneTree
## Profesor IA (premium): qué detecta en directo, qué se le manda a la IA y cuándo se descarta su respuesta. Sin red:
## la llamada real a la API no se prueba aquí.
## Uso: godot --headless --path godot -s tests/test_profesor_ia.gd

var fallos := 0
var hechos := 0


func _init() -> void:
	# Pieza a tiro: tras 1.e4 e5 2.Cf3, la dama a h4 queda a tiro del caballo.
	var fen := "rnbqkbnr/pppp1ppp/8/4p3/4P3/5N2/PPPP1PPP/RNBQKB1R b KQkq - 1 2"
	var m := GameReview.analyze_move(fen, "d8h4", 3)
	_ok(not m.is_empty() and str(m["kind"]) == "hang", "Dh4?? deja la dama a tiro del caballo (hang)")
	_ok(int(m.get("ply", -1)) == 3 and str(m.get("fen", "")) == fen and str(m.get("played", "")) == "d8h4", "el momento lleva jugada, posición y número")
	_ok(GameReview.analyze_move(fen, "b8c6", 3).is_empty(), "Cc6, jugada normal: el profesor no dice nada")
	_ok(GameReview.analyze_move(fen, "a1a1", 3).is_empty(), "jugada que no existe: nada")
	# Un peón suelto (la partida de Pablo, 21-11): 1.e4 Cf6 2.Ch3?, el peón de e4 sigue sin defensa.
	var pawn_fen := "rnbqkb1r/pppppppp/5n2/8/4P3/8/PPPP1PPP/RNBQKBNR w KQkq - 1 2"
	var pm := GameReview.analyze_move(pawn_fen, "g1h3", 2)
	_ok(not pm.is_empty() and str(pm["kind"]) == "hang" and str(pm["text"]).contains("e4"), "2.Ch3: el peón de e4 queda a tiro: %s" % str(pm.get("text", "")))
	_ok(GameReview.analyze_move(pawn_fen, "b1c3", 2).is_empty(), "2.Cc3, que lo defiende: nada")
	_ok(GameReview.analyze(["rnbqkbnr/pppppppp/8/8/8/8/PPPPPPPP/RNBQKBNR w KQkq - 0 1", "rnbqkbnr/pppppppp/8/8/4P3/8/PPPP1PPP/RNBQKBNR b KQkq - 0 1", pawn_fen, "rnbqkb1r/pppppppp/5n2/8/4P3/7N/PPPP1PPP/RNBQKB1R b KQkq - 2 2"], ["e2e4", "g8f6", "g1h3"], 0).filter(func(x: Dictionary) -> bool: return str(x["kind"]) == "hang").is_empty(), "en el análisis de después, un peón sigue sin ser un momento")
	# Con el motor (lo que usa el profesor en vivo): 2.Ch3 no es «buena».
	var pe := GameDetail.entry(Bot.new(4), Chess.from_fen(pawn_fen), Chess.from_fen(pawn_fen).find_uci("g1h3"), 0, 2, 0.8)
	_ok([GameDetail.INACCURACY, GameDetail.MISTAKE, GameDetail.BLUNDER].has(str(pe.get("verdict", ""))), "2.Ch3 para el motor: %s (pierde %d) · %s" % [str(pe.get("verdict", "")), int(pe.get("loss", 0)), " ".join(pe.get("paras", []))])
	# Lo que se cuenta de la mejor jugada (no jugada) va como hipótesis, en todos los idiomas.
	_ok(GameDetail.after_best("El peón de h4 es pasado.") == "Si la hubieras jugado: El peón de h4 es pasado.", "la frase sobre la mejor jugada dice que es «si la hubieras jugado»")
	var was := Loc.language
	for lang: String in Loc.NAMES.keys():
		Loc.apply(lang)
		var t := GameDetail.after_best("X")
		_ok(t.ends_with("X") and t.length() > 3 and (lang == "es" or not t.begins_with("Si la hubieras")), "traducida en %s: %s" % [lang, t])
	Loc.apply(was)
	# Un peón regalado que al motor le sale «buena» (Pablo, 21-11): 12.Cge2 deja e5 a la dama de c7.
	var gift := "r3kbnr/1bqppp1p/p5p1/p1pPP3/2B5/2N2P2/PPP3PP/R2QK1NR w KQkq - 0 12"
	var raw := GameDetail.entry(Bot.new(4), Chess.from_fen(gift), Chess.from_fen(gift).find_uci("g1e2"), 0, 22, 0.8)
	var j := CoachAI.judge(gift, "g1e2", 0, 22, 0.8)
	print("12.Cge2: motor %s (pierde %d) → profesor %s · %s" % [raw.get("verdict"), int(raw.get("loss", 0)), j.get("verdict"), j.get("short")])
	_ok(str(j.get("verdict", "")) == GameDetail.INACCURACY or int(CoachAI.RANK[str(j.get("verdict", "good"))]) > 2, "12.Cge2 regalando e5: como mínimo, imprecisión (%s)" % j.get("verdict"))
	_ok(str(j.get("short", "")).contains("e5") and str(j.get("full", "")).contains("e5"), "y la explicación dice que el peón de e5 quedó a tiro")
	_ok(str(j.get("best_san", "")) != "" and str(j.get("full", "")).contains(str(j.get("best_san", ""))), "con la jugada que lo evitaba: %s" % j.get("best_san"))
	var fine := CoachAI.judge(gift, "f3f4", 0, 22, 0.8)
	_ok(int(CoachAI.RANK[str(fine.get("verdict", "blunder"))]) <= 1, "12.f4, que defiende el peón: buena o la mejor (%s)" % fine.get("verdict"))
	var hung := CoachAI.judge(fen, "d8h4", 1, 3, 0.8)
	_ok(int(CoachAI.RANK[str(hung.get("verdict", "good"))]) >= 3 and str(hung.get("full", "")).contains("h4"), "dama regalada: error o error grave, y se dice dónde (%s)" % hung.get("verdict"))
	_ok(CoachAI.material_floor({"kind": "allowed_mate"}, Chess.from_fen(gift), 0) == GameDetail.BLUNDER, "permitir mate en una: error grave como mínimo")
	# Mate en una que se escapa: la dama blanca da mate en f7 y el jugador juega otra cosa.
	var mate_fen := "r1bqkbnr/pppp1ppp/2n5/4p2Q/2B1P3/8/PPPP1PPP/RNB1K1NR w KQkq - 4 4"
	var mm := GameReview.analyze_move(mate_fen, "g1f3", 6)
	_ok(not mm.is_empty() and str(mm["kind"]) == "missed_mate" and str(mm["better"]) == "h5f7", "se escapa Dxf7#: missed_mate con la jugada buena")

	# Lo que sale hacia la IA.
	var facts := CoachAI.facts_for(m, "Dh4", "Cc6", 1180.0, "es")
	var body := CoachAI.build_body(facts, CoachAI.load_config())
	var user := str((body["messages"] as Array)[0]["content"])
	_ok(str(body["model"]) == "claude-haiku-5-5", "modelo: Claude Haiku 5.5")
	_ok(user.contains(fen) and user.contains("Dh4") and user.contains("aficionado"), "la petición lleva la posición, la jugada y el nivel")
	_ok(str(body["system"]).contains("SOLO los hechos"), "el sistema le prohíbe calcular por su cuenta")
	_ok(not user.contains("@") and not user.to_lower().contains("nombre"), "nada personal en la petición")
	_ok(CoachAI.level_words(0).contains("principiante"), "sin nivel: como principiante")

	# Comprobación de la respuesta.
	var ok_text := "Cuidado: con Dh4 tu dama quedó en h4, donde el caballo puede capturarla. Antes de mover, mira qué piezas tuyas quedan atacadas."
	_ok(CoachAI.answer_ok(ok_text, facts), "respuesta con casillas de los hechos: vale")
	_ok(not CoachAI.answer_ok("Mejor era Ag4 para clavar el caballo.", facts), "nombra una casilla que no está en los hechos (g4): se descarta")
	_ok(not CoachAI.answer_ok("", facts), "respuesta vacía: se descarta")
	_ok(CoachAI.allowed_squares({"verified": "capturar con Cxf5+ o exd5"}).has("f5") and CoachAI.allowed_squares({"verified": "exd5"}).has("d5"), "las casillas dentro de capturas cuentan")
	_ok(CoachAI.parse_answer('{"content":[{"type":"text","text":" Hola profe "}]}') == "Hola profe", "lee el texto de la API de mensajes")
	_ok(CoachAI.parse_answer("no es json") == "", "respuesta rota: vacía")

	# Cómo se llama.
	_ok(CoachAI.endpoint_mode({"endpoint": ""}, "", true) == "", "sin servidor ni clave: no se llama (texto comprobado)")
	_ok(CoachAI.endpoint_mode({"endpoint": ""}, "sk-ant-x", true) == "direct", "clave de prueba en depuración: directo")
	_ok(CoachAI.endpoint_mode({"endpoint": ""}, "sk-ant-x", false) == "", "en publicación, la clave de prueba no sirve")
	_ok(CoachAI.endpoint_mode({"endpoint": "https://ejemplo.test/profesor"}, "", false) == "server", "con servidor propio: servidor")

	# Premium y cuándo comenta.
	Premium.purchased = false
	Premium.full_owned = false
	Premium.test_on = false
	Premium.coach_on = true
	Premium._loaded = true
	_ok(not Premium.tutor() and not Premium.full_game(), "sin compra ni prueba: no es premium")
	# Las 5 partidas gratis (para todos).
	Premium.trial_used = 0
	Premium.trial_run = -1
	_ok(Premium.coach_applies(false, false, false, "", 101) and Premium.trial_left() == 5, "sin premium: 5 partidas gratis con profesor")
	_ok(Premium.use_trial(101) == 1 and Premium.use_trial(101) == 1 and Premium.trial_left() == 4, "una partida cuenta una vez, aunque se juegue entera")
	for r in [102, 103, 104, 105]:
		Premium.use_trial(r)
	_ok(Premium.trial_left() == 0 and Premium.coach_applies(false, false, false, "", 105), "la quinta sigue con profesor hasta el final")
	# Acabada la prueba queda la consulta gratis del día (3 dic): una en las partidas y otra en el entrenamiento.
	Premium.server = {}
	_ok(Premium.explain_allowed(105) and Premium.in_trial(105) and not Premium.in_trial(106) and Premium.trial_over(106) and not Premium.trial_over(105), "la quinta sigue de prueba; la sexta ya no")
	_ok(Premium.explain_allowed(106) and Premium.train_ask_allowed() and Premium.on_daily("partida", 106) and Premium.on_daily("entrenamiento") and not Premium.on_daily("partida", 105), "la sexta: la consulta gratis de hoy (sin noticias del servidor, se pregunta)")
	Premium.server = {"hoy": {"dia": Premium.today(), "partida": 0, "entrenamiento": 1}}
	_ok(Premium.explain_allowed(105) and not Premium.explain_allowed(106) and Premium.train_ask_allowed(), "gastada la de las partidas: la sexta ya no explica; la del entrenamiento sigue")
	Premium.server = {"hoy": {"dia": Premium.today(), "partida": 1, "entrenamiento": 0}}
	_ok(Premium.explain_allowed(106) and not Premium.train_ask_allowed(), "y al revés")
	Premium.server = {"hoy": {"dia": "2001-01-01", "partida": 0, "entrenamiento": 0}}
	_ok(Premium.explain_allowed(106) and Premium.train_ask_allowed() and Premium.today().length() == 10, "lo gastado otro día no cuenta hoy")
	Premium.server = {"hoy": {"dia": Premium.today(), "partida": 0, "entrenamiento": 0}}
	_ok(Premium.coach_applies(false, false, false, "", 106) and Premium.use_trial(106) == 0, "la sexta: chapas sí (gratis para todos), sin gastar partida gratis")
	Premium.server = {"extra": 20, "hoy": {"dia": Premium.today(), "partida": 0, "entrenamiento": 0}}
	_ok(Premium.explain_allowed(106) and Premium.train_ask_allowed() and not Premium.on_daily("partida", 106) and not Premium.trial_over(106), "con recargas, explicaciones aunque no sea premium (y sin el aviso de la consulta gratis)")
	Premium.server = {}
	Premium.set_status({"premium": true, "quedan": 299, "extra": 0, "gratis": 0, "caduca": 0, "mes": 300})
	_ok(Premium.purchased and Premium.tutor(), "el servidor dice premium: premium")
	Premium.set_status({"premium": false, "quedan": 0, "extra": 0, "gratis": 0, "caduca": 0, "mes": 300})
	_ok(not Premium.purchased, "y si deja de serlo, deja de serlo")
	_ok(Premium.account_id().length() == 32 and Premium.account_id() == Premium.account, "cuenta anónima de 32 cifras, siempre la misma")
	_ok(not Premium.coach_applies(true, false, false, "", 105), "Kids: nunca, tampoco gratis")
	Premium.test_on = true
	_ok(Premium.tutor() == OS.is_debug_build() and Premium.full_game() == OS.is_debug_build(), "premium de prueba: solo en depuración")
	Premium.purchased = true
	_ok(Premium.coach_applies(false, false, false, ""), "premium y partida normal: comenta")
	_ok(not Premium.coach_applies(true, false, false, ""), "nivel Kids: nunca")
	_ok(not Premium.coach_applies(false, true, false, ""), "online: no")
	_ok(not Premium.coach_applies(false, false, true, ""), "con reloj: no")
	_ok(not Premium.coach_applies(false, false, false, "war"), "War Chess y variantes: no")
	Premium.coach_on = false
	_ok(not Premium.coach_applies(false, false, false, ""), "apagado por el jugador: no")

	# Sin clave, `ask` contesta enseguida con el texto comprobado.
	Premium.coach_on = true
	Premium.test_key = ""
	var coach := CoachAI.new()
	coach.cfg = {"endpoint": ""}
	var got: Array = []
	coach.answered.connect(func(run: int, ply: int, text: String, from_ai: bool) -> void: got.append([run, ply, text, from_ai]))
	coach.ask(facts, 7, 3)
	_ok(got.size() == 1 and int(got[0][0]) == 7 and str(got[0][2]) == str(m["text"]) and not bool(got[0][3]), "sin clave: texto comprobado, sin IA")
	_ok(coach.calls == 0, "sin clave no se gasta ninguna petición")
	coach.free()

	print("profesor IA: %d de %d bien" % [hechos - fallos, hechos])
	if fallos == 0:
		print("TODO OK")
	quit(1 if fallos > 0 else 0)


func _ok(cond: bool, what: String) -> void:
	hechos += 1
	if not cond:
		fallos += 1
		print("FALLO: " + what)
