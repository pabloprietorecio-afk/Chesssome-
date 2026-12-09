extends SceneTree
## Prueba del rival de las partidas (core/bot.gd):
##   - nunca propone una jugada ilegal y, sin jugadas, devuelve −1
##   - en todos los niveles da el mate en una cuando lo hay y, desde «Medio», no deja una dama a tiro gratis
##   - piensa dentro de su tiempo
##   - la guerra de peones: quién gana y que el rival corona cuando puede
##   - partidas enteras entre niveles: el más fuerte gana casi siempre al más flojo
## Uso: godot --headless --path godot -s tests/test_bot.gd

var fallos := 0
var hechos := 0


func _init() -> void:
	# Mate en una: Ta8#.
	var mate := Chess.from_fen("6k1/5ppp/8/8/8/8/5PPP/R5K1 w - - 0 1")
	for lvl in Bot.LEVELS.size():
		var bot := Bot.new(lvl, "", 7)
		_comprueba(Chess.uci(bot.choose(mate)) == "a1a8", "nivel %d: da el mate en una" % lvl)
	# Dama negra a tiro gratis en d5 (Cxd5).
	var free := Chess.from_fen("4k3/8/8/3q4/8/2N5/8/4K3 w - - 0 1")
	# Desde «Medio» (los niveles sin jugadas al azar).
	var steady: Array = []
	for lvl in Bot.LEVELS.size():
		if Bot.group_of(lvl) >= 2 and float(Bot.LEVELS[lvl]["random"]) == 0.0:
			steady.append(lvl)
	for lvl: int in steady:
		_comprueba(Chess.uci(Bot.new(lvl, "", 3).choose(free)) == "c3d5", "nivel %d: captura la dama gratis" % lvl)
	# Con la dama atacada por un peón, desde «Medio» la aparta.
	var hang := Chess.from_fen("4k3/8/8/2p5/3Q4/8/8/4K3 w - - 0 1")
	for lvl: int in steady:
		var m := Bot.new(lvl, "", 5).choose(hang)
		var after := hang.after(m)
		_comprueba(not after.attacked(Chess.move_to(m), 1) or Chess.move_to(m) == Chess.sq_index("c5"), "nivel %d: no deja la dama a tiro (%s)" % [lvl, Chess.uci(m)])
	# Sin jugadas.
	_comprueba(Bot.new(2).choose(Chess.from_fen("7k/5Q2/6K1/8/8/8/8/8 b - - 0 1")) == -1, "ahogado: sin jugada")
	# Tiempo: el nivel más alto en la posición inicial.
	var t0 := Time.get_ticks_msec()
	var top := Bot.new(4, "", 1)
	var first := top.choose(Chess.from_fen(Board3D.START_FEN))
	var ms := Time.get_ticks_msec() - t0
	print("Muy difícil, posición inicial: %s en %d ms, %d nodos" % [Chess.uci(first), ms, top.nodes])
	_comprueba(ms < int(float(Bot.LEVELS[4]["think"]) * 1000.0) + 1500, "piensa dentro de su tiempo (%d ms)" % ms)
	# 12 niveles propios activos: 3, 3, 3, 2 y 1 escalones. Los 13 índices históricos y los cuatro de Stockfish
	# permanecen en LEVELS; Fácil 4 (1) se sustituye por Medio 1 (10) al crear una elección nueva.
	var counts: Array = []
	for g in Bot.GROUPS.size():
		counts.append(Bot.group_levels(g).size())
	_comprueba(Bot.LEVELS.size() == 17 and counts == [3, 3, 3, 2, 1, 4], "12 niveles activos de la app y 4 de Stockfish; 17 índices conservados: %s" % str(counts))
	_comprueba(Bot.group_levels(1) == [7, 8, 9] and Bot.group_levels(2) == [10, 11, 2],
		"la selección ofrece Fácil 1–3 y Medio 1–3, sin repetir el antiguo Fácil 4")
	_comprueba(Bot.legacy_group_levels(1) == [7, 8, 9, 1] and Bot.canonical_group_levels(1) == [7, 8, 9, 10],
		"el campeonato conserva el extremo superior del rango Fácil mediante el sustituto vigente")
	_comprueba(Bot.canonical_level(1) == 10 and Bot.canonical_level(10) == 10 and Bot.canonical_level(13) == 13,
		"solo el índice retirado se redirige; Medio 1 y Experto conservan sus identificadores")
	_comprueba(not Bot.is_active_level(1) and Bot.is_active_level(10) and Bot.is_active_level(13)
		and not Bot.is_active_level(-1) and Bot.canonical_level(-1) == -1 and Bot.canonical_level(99) == -1,
		"el catálogo distingue índices activos, retirados e inexistentes")
	_comprueba(Bot.new(1).level == 1 and Bot.group_of(1) == 1 and Bot.level_name(1) == "Fácil 4",
		"el constructor y el nombre del índice histórico no se reinterpretan como Medio 1")
	_comprueba(Bot.uses_stockfish(13) and Bot.sf_elo(13) == 2200 and Bot.sf_elo(14) == 2500 and Bot.sf_elo(15) == 2800 and Bot.sf_elo(16) == 0 and not Bot.uses_stockfish(4),
		"«Experto»: Stockfish con su fuerza medida (el último, sin límite)")
	# Desde el 3 dic, «Experto» 1 a 3 no usan el modo de fuerza limitada de Stockfish (regala jugadas evidentes):
	# juegan a toda fuerza con el cálculo cortado por nodos, cada escalón con más que el anterior.
	_comprueba(Bot.sf_nodes(13) == 600 and Bot.sf_nodes(14) == 2000 and Bot.sf_nodes(15) == 6000 and Bot.sf_nodes(16) == 0 and Bot.sf_nodes(4) == 0,
		"«Experto» 1 a 3: cálculo cortado por nodos, de menos a más; el 4 y los niveles de la app, sin ese límite")
	# Su primera jugada: variada (cortado, Stockfish abriría casi siempre igual) y siempre de las de toda la vida.
	var book_rng := RandomNumberGenerator.new()
	book_rng.seed = 5
	var openings := {}
	var replies := {}
	for i in 400:
		openings[Bot.sf_first_move(Chess.from_fen(Board3D.START_FEN), book_rng)] = true
		replies[Bot.sf_first_move(Chess.from_fen("rnbqkbnr/pppppppp/8/8/4P3/8/PPPP1PPP/RNBQKBNR b KQkq e3 0 1"), book_rng)] = true
	var opening_list := openings.keys()
	opening_list.sort()
	var reply_list := replies.keys()
	reply_list.sort()
	_comprueba(opening_list == ["c2c4", "d2d4", "e2e4", "g1f3"] and reply_list == ["c7c5", "c7c6", "e7e5", "e7e6"],
		"«Experto» abre variado (%s) y contesta variado a 1.e4 (%s)" % [str(opening_list), str(reply_list)])
	var book_legal := true
	for key: String in Bot.SF_FIRST:
		var book_pos := Chess.from_fen(key + " KQkq - 0 1")
		for option: Array in Bot.SF_FIRST[key]:
			if book_pos.find_uci(str(option[0])) < 0 or int(option[1]) <= 0:
				book_legal = false
	_comprueba(book_legal and Bot.SF_FIRST.size() == 5, "las primeras jugadas del libro son legales en su posición")
	_comprueba(Bot.sf_first_move(Chess.from_fen("rnbqkbnr/pppp1ppp/8/4p3/4P3/8/PPPP1PPP/RNBQKBNR w KQkq e6 0 2"), book_rng) == ""
		and Bot.sf_first_move(Chess.from_fen("rnbqkbnr/pppppppp/8/8/8/1P6/P1PPPPPP/RNBQKBNR b KQkq - 0 1"), book_rng) == "",
		"a partir de ahí (o ante una primera jugada rara) decide Stockfish")
	_comprueba(not Bot.uses_stockfish(Bot.closest_level(3000.0)), "el rival de la espera online nunca es Stockfish")
	var closest_active := true
	for lvl in 13:
		closest_active = closest_active and Bot.is_active_level(Bot.closest_level(float(Bot.LEVELS[lvl]["elo"])))
	_comprueba(closest_active and Bot.closest_level(float(Bot.LEVELS[1]["elo"])) != 1,
		"buscar un rival por Elo nunca devuelve el índice retirado, tampoco con su rating histórico")
	for g in 5:
		_comprueba(Bot.legacy_group_levels(g)[-1] == g and Bot.canonical_group_levels(g)[-1] == Bot.canonical_level(g),
			"el extremo histórico del grupo %d conserva su identidad y tiene un sustituto vigente" % g)
	_comprueba(Bot.level_name(10) == "Medio 1" and Bot.level_name(2) == "Medio 3" and Bot.level_name(4) == "Muy difícil", "nombres: «Medio 1», «Medio 3», «Muy difícil»")
	_comprueba(Bot.level_elo(2) == 1640 and Bot.level_elo(10) == 1250, "Elo medido, redondeado a la decena")
	# Tras volver a medir la escalera el 3 dic, todos los niveles de la app guardan la fuerza medida de antes, para
	# las partidas ya jugadas (las nuevas llevan la del día).
	var with_old := 0
	for old_i in 13:
		if (Bot.LEVELS[old_i] as Dictionary).has("elo0") and (Bot.LEVELS[old_i] as Dictionary).has("rd0"):
			with_old += 1
	_comprueba(with_old == 13 and float(Bot.LEVELS[10]["elo0"]) == 1229.0 and float(Bot.LEVELS[2]["elo0"]) == 1626.0 and float(Bot.LEVELS[4]["elo0"]) == 1920.0,
		"los trece niveles de la app guardan su Elo de antes de volver a medir")
	# «Experto»: su fuerza medida («elo») va aparte de la etiqueta que reparte a los rivales del hotel («sf_elo»).
	_comprueba(float(Bot.LEVELS[13]["elo"]) == 2500.0 and float(Bot.LEVELS[14]["elo"]) == 2800.0 and float(Bot.LEVELS[15]["elo"]) == 3000.0 and not (Bot.LEVELS[16] as Dictionary).has("elo"),
		"«Experto» 1 a 3 cuentan con su fuerza medida; el 4 no cuenta")
	_comprueba(Bot.rank(5) == 0 and Bot.rank(10) == 6 and Bot.rank(2) == 8 and Bot.rank(12) == 9 and Bot.rank(4) == 11,
		"puesto en la escalera activa: Muy fácil 1 el primero, Medio 1 el séptimo")
	_comprueba(Bot.rank(1) == Bot.rank(10) and Bot.rank(-1) == -1,
		"el índice retirado se compara por su sustituto y los índices inexistentes no tienen puesto")
	# Todos medidos y, dentro de cada grupo y entre grupos, de menos a más.
	var ladder: Array = []
	for g in Bot.APP_GROUPS:
		for lv: int in Bot.group_levels(g):
			ladder.append(float(Bot.LEVELS[lv].get("elo", -1.0)))
	var rising := not ladder.has(-1.0)
	for k in range(1, ladder.size()):
		rising = rising and float(ladder[k]) > float(ladder[k - 1])
	_comprueba(ladder.size() == 12 and rising, "los 12 niveles activos medidos, de menos a más fuerte: %s" % str(ladder))
	# Guerra de peones.
	var peones := Chess.from_fen("8/pppppppp/8/8/8/8/PPPPPPPP/8 w - - 0 1")
	var e4 := peones.find_uci("e2e4")
	_comprueba(Bot.peones_result(peones.after(e4), e4) == -1, "peones: al empezar no gana nadie")
	var promo_pos := Chess.from_fen("8/P7/8/8/8/8/p7/8 w - - 0 1")
	var a8 := promo_pos.find_uci("a7a8q")
	_comprueba(Bot.peones_result(promo_pos.after(a8), a8) == 0, "peones: corona blancas")
	var last := Chess.from_fen("8/8/8/8/8/1p6/2P5/8 w - - 0 1")
	var take := last.find_uci("c2b3")
	_comprueba(Bot.peones_result(last.after(take), take) == 0, "peones: negras sin piezas")
	var stuck := Chess.from_fen("8/8/8/8/8/p7/P7/8 w - - 0 1")
	_comprueba(Bot.new(2, "peones").choose(stuck) == -1, "peones: blancas sin jugadas")
	# El caballo puede capturar el peón que va a coronar: lo hace.
	var defend := Chess.from_fen("8/8/8/8/8/1p6/8/2N5 w - - 0 1")
	_comprueba(Chess.uci(Bot.new(2, "peones", 4).choose(defend)) == "c1b3", "peones: el caballo captura el peón que iba a coronar")
	var race := Chess.from_fen("8/1P6/8/8/8/8/6p1/8 w - - 0 1")
	_comprueba(Chess.uci(Bot.new(0, "peones", 2).choose(race)) == "b7b8q", "peones: corona cuando puede")
	# Guerra de peones entera: «Medio» contra «Muy fácil».
	var won := 0
	for g in 2:
		var r := _play_peones(2, 0, g == 0, 50 + g)
		print("Guerra de peones nivel 2 contra nivel 0: %s" % r)
		if r == "fuerte":
			won += 1
	_comprueba(won >= 1, "peones: el nivel 2 gana al 0")
	# Partidas: cada nivel contra el más flojo.
	for lvl in [2, 4]:
		var wins := 0
		# El nivel más alto piensa segundos por jugada: una sola partida, para que la prueba no tarde demasiado.
		var games := 2 if lvl < 4 else 1
		for g in games:
			var r := _play(lvl, 0, g % 2 == 0, 100 + g)
			if r == "fuerte":
				wins += 1
			print("Partida nivel %d contra nivel 0 (%s): %s" % [lvl, "blancas" if g % 2 == 0 else "negras", r])
		_comprueba(wins >= games - (1 if games > 1 else 0), "nivel %d gana al nivel 0 (%d de %d)" % [lvl, wins, games])
	# Notación en español.
	var start := Chess.from_fen(Board3D.START_FEN)
	_comprueba(SanEs.san(start, start.find_uci("g1f3")) == "Cf3", "notación: Cf3")
	_comprueba(SanEs.san(mate, mate.find_uci("a1a8")) == "Ta8#", "notación: Ta8#")
	var two := Chess.from_fen("4k3/8/8/8/8/8/4K3/R6R w - - 0 1")
	_comprueba(SanEs.san(two, two.find_uci("a1d1")) == "Tad1", "notación: Tad1 (%s)" % SanEs.san(two, two.find_uci("a1d1")))
	var castle_pos := Chess.from_fen("4k3/8/8/8/8/8/8/R3K2R w KQ - 0 1")
	_comprueba(SanEs.san(castle_pos, castle_pos.find_uci("e1g1")) == "O-O", "notación: O-O")
	var ep_pos := Chess.from_fen("4k3/8/8/3pP3/8/8/8/4K3 w - d6 0 1")
	_comprueba(SanEs.san(ep_pos, ep_pos.find_uci("e5d6")) == "exd6", "notación: exd6")
	print("Rival: %d comprobaciones, %d fallos" % [hechos, fallos])
	print("TODO OK" if fallos == 0 else "HAY FALLOS: %d" % fallos)
	quit(0 if fallos == 0 else 1)


## Juega una partida entera; devuelve "fuerte", "flojo" o "tablas".
func _play(strong: int, weak: int, strong_white: bool, seed_value: int) -> String:
	var pos := Chess.from_fen(Board3D.START_FEN)
	var bots := [Bot.new(strong if strong_white else weak, "", seed_value), Bot.new(weak if strong_white else strong, "", seed_value + 1)]
	for ply in 240:
		var m: int = bots[pos.turn].choose(pos)
		if m < 0:
			if not pos.in_check():
				return "tablas"
			var loser_white := pos.turn == 0
			return "flojo" if loser_white == strong_white else "fuerte"
		_comprueba(pos.legal_moves().has(m), "jugada legal en la partida (%s)" % Chess.uci(m))
		pos.apply(m)
		if pos.half >= 100:
			return "tablas"
	return "tablas"


func _play_peones(strong: int, weak: int, strong_white: bool, seed_value: int) -> String:
	var pos := Chess.from_fen("8/pppppppp/8/8/8/8/PPPPPPPP/8 w - - 0 1")
	var bots := [Bot.new(strong if strong_white else weak, "peones", seed_value), Bot.new(weak if strong_white else strong, "peones", seed_value + 1)]
	for ply in 200:
		var me := pos.turn
		var m: int = bots[me].choose(pos)
		if m < 0:
			return "flojo" if (me == 0) == strong_white else "fuerte"
		pos.apply(m)
		var w := Bot.peones_result(pos, m)
		if w >= 0:
			return "fuerte" if (w == 0) == strong_white else "flojo"
	return "tablas"


func _comprueba(cierto: bool, mensaje: String) -> void:
	hechos += 1
	if not cierto:
		fallos += 1
		if fallos <= 20:
			print("FALLA " + mensaje)
