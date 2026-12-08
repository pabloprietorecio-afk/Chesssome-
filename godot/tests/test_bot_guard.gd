extends SceneTree
## Errores básicos del rival (core/bot.gd; docs/errores-rival.md). Pablo, 1 dic: «que Medio 1 no se deje comer piezas
## grandes ni deje de comer piezas por error»; 3 dic: «son errores demasiado básicos para un nivel intermedio» (Medio 2
## le regaló un peón y, a la jugada siguiente, no salvó un caballo atacado por un peón).
##   - desde «Medio», ninguna jugada regala a la vista más de medio peón: con muchas semillas, en las dos posiciones
##     de esa partida y en otras de manual (dama atacada, dama gratis, peón gratis, pieza atacada por un peón)
##   - los despistes de «Fácil 3» y «Fácil 4» tienen tope (una torre, una pieza menor); los de más abajo, no
##   - cada nivel acaba siempre su profundidad aunque el tiempo de pensar sea mínimo (un móvil lento no juega peor)
##     y, con la misma semilla, juega siempre igual
##   - un sacrificio que la búsqueda entera ve bueno se sigue jugando
## Uso: godot --headless --path godot -s tests/test_bot_guard.gd

var fallos := 0
var _ref: Bot

## La partida de Pablo del 3 dic (Medio 2 con blancas). A: el caballo de g5 está atacado por el peón de h6 y el
## rival jugó c4, que además regala un peón (Axc4). B: una jugada después, con el caballo todavía atacado, jugó f4.
const PABLO_A := "r2qkbnr/ppp2pp1/2n4p/3bp1N1/P2p3P/6N1/1PPPPPP1/R1BQKB1R w KQkq - 0 9"
const PABLO_B := "r2qkbnr/ppp2pp1/2n4p/4p1N1/P1bp3P/6N1/1P1PPPP1/R1BQKB1R w KQkq - 0 10"
## De manual: dama atacada por un peón, dama rival gratis, peón rival gratis y caballo atacado por un peón.
const QUEEN_HIT := "4k3/8/8/3q4/4P3/8/8/4K3 b - - 0 1"
const QUEEN_FREE := "3rk3/8/8/8/3Q4/8/8/4K3 b - - 0 1"
const PAWN_FREE := "r1bqkbnr/pppp1ppp/2n5/4p3/3PP3/8/PPP2PPP/RNBQKBNR b KQkq - 0 3"
const KNIGHT_HIT := "rnbqkb1r/pppppppp/5n2/4P3/8/8/PPPP1PPP/RNBQKBNR b KQkq - 0 2"


func _ok(cond: bool, msg: String) -> void:
	print(("ok   " if cond else "FALLA ") + msg)
	if not cond:
		fallos += 1


func _level(name: String, sub: int) -> int:
	for i in Bot.LEVELS.size():
		if str(Bot.LEVELS[i]["name"]) == name and int(Bot.LEVELS[i].get("sub", 0)) == sub and not (Bot.LEVELS[i] as Dictionary).has("sf_elo"):
			return i
	return -1


## Lo que la jugada `m` regala a la vista (centipeones): la mejor jugada con la mirada corta menos esta.
func _seen_loss(pos: Chess, m: int) -> int:
	var a := _ref.analyse(pos, m, 2, 60.0)
	return int(a["best_score"]) - int(a["played_score"])


## Lo peor que regala a la vista el nivel en `fen` con `n` semillas, y con qué jugada.
func _worst(lvl: int, fen: String, n: int, params: Dictionary = {}) -> Array:
	var worst := 0
	var move := ""
	for k in n:
		var bot := Bot.new(lvl, "", 700 + k)
		if not params.is_empty():
			bot.params = params
		var pos := Chess.from_fen(fen)
		var m := bot.choose(pos)
		if bool(bot.last.get("sacrifice", false)):
			continue
		var loss := _seen_loss(pos, m)
		if loss > worst:
			worst = loss
			move = Chess.uci(m)
	return [worst, move]


func _initialize() -> void:
	_ref = Bot.new(4, "", 1)
	var medio1 := _level("Medio", 1)
	var medio2 := _level("Medio", 2)
	var medio3 := _level("Medio", 3)
	var dificil1 := _level("Difícil", 1)
	# 1) Los parámetros: desde «Medio 1» no se regala nada a la vista ni se juega al azar.
	for lvl: int in [medio1, medio2, medio3, dificil1, _level("Difícil", 2), 4]:
		var cfg: Dictionary = Bot.LEVELS[lvl]
		_ok(int(cfg.get("blunder", 0)) > 0 and int(cfg.get("blunder", 0)) <= 60 and float(cfg["random"]) == 0.0,
			"%s: como mucho regala medio peón a la vista y no juega al azar" % Bot.level_name(lvl))
	_ok(int(Bot.LEVELS[_level("Fácil", 4)].get("guard", 0)) == 350 and int(Bot.LEVELS[_level("Fácil", 3)].get("guard", 0)) == 550,
		"los despistes de Fácil 4 y Fácil 3 tienen tope: una pieza menor y una torre")
	_ok(int(Bot.LEVELS[_level("Fácil", 2)].get("guard", 0)) == 0 and int(Bot.LEVELS[_level("Muy fácil", 3)].get("guard", 0)) == 0,
		"Fácil 2 y Muy fácil siguen sin tope: pueden regalar cualquier cosa")
	# 2) La partida de Pablo y las posiciones de manual: desde «Medio», nada de regalos a la vista.
	var cases := {"partida de Pablo, antes de c4": PABLO_A, "partida de Pablo, antes de f4": PABLO_B, "dama atacada por un peón": QUEEN_HIT,
		"dama rival gratis": QUEEN_FREE, "peón rival gratis": PAWN_FREE, "caballo atacado por un peón": KNIGHT_HIT}
	for lvl: int in [medio1, medio2, medio3, dificil1]:
		var seeds := 40 if lvl != dificil1 else 4
		for what: String in cases:
			var w := _worst(lvl, str(cases[what]), seeds)
			_ok(int(w[0]) <= 60, "%s · %s: lo peor en %d intentos regala %d (%s)" % [Bot.level_name(lvl), what, seeds, int(w[0]), str(w[1])])
	# En concreto: ni c4 ni f4, y la dama gratis se come siempre.
	for lvl: int in [medio1, medio2, medio3]:
		var bad := 0
		var missed := 0
		for k in 40:
			var a := Chess.uci(Bot.new(lvl, "", 900 + k).choose(Chess.from_fen(PABLO_A)))
			var b := Chess.uci(Bot.new(lvl, "", 900 + k).choose(Chess.from_fen(PABLO_B)))
			if a == "c2c4" or b == "f2f4":
				bad += 1
			if Chess.uci(Bot.new(lvl, "", 900 + k).choose(Chess.from_fen(QUEEN_FREE))) != "d8d4":
				missed += 1
		_ok(bad == 0, "%s: ni c4 ni f4 en la partida de Pablo (%d de 40)" % [Bot.level_name(lvl), bad])
		_ok(missed == 0, "%s: no se le escapa la dama gratis (%d de 40)" % [Bot.level_name(lvl), missed])
	# 3) Sin nada en juego siguen variando (no se vuelven una máquina que repite la misma partida).
	for lvl: int in [medio1, medio2]:
		var seen := {}
		for k in 40:
			seen[Bot.new(lvl, "", 300 + k).choose(Chess.from_fen(Board3D.START_FEN))] = true
		_ok(seen.size() >= 4, "%s: en la salida sigue variando (%d jugadas distintas)" % [Bot.level_name(lvl), seen.size()])
	# Repertorio: validar todas las secuencias con el generador de jugadas legales.
	var repertoire_ok := true
	for sequence: String in Bot.OPENING_LINES:
		var pos := Chess.from_fen(Bot.OPENING_START)
		for uci in sequence.split(" ", false):
			var m := pos.find_uci(uci)
			if m < 0 or not Bot.opening_candidates(pos).has(m):
				repertoire_ok = false
				break
			pos.apply(m)
	_ok(repertoire_ok, "todas las líneas del repertorio son legales y reconocidas")
	# Mismas respuestas humanas, al menos cuatro defensas diferentes contra 1.e4.
	var e4 := Chess.from_fen(Bot.OPENING_START)
	e4.apply(e4.find_uci("e2e4"))
	for lvl: int in [medio1, medio2, medio3, dificil1, _level("Difícil", 2), 4]:
		var replies := {}
		for seed_value in range(40):
			var bot := Bot.new(lvl, "", 200 + seed_value)
			var m := bot.choose(e4)
			if bool(bot.last.get("opening", false)) and e4.legal_moves().has(m):
				replies[Chess.uci(m)] = true
		_ok(replies.size() == 4, "%s: cuatro defensas contra e4 (%s)" % [Bot.level_name(lvl), str(replies.keys())])
	# Fuera del repertorio no se impone ninguna secuencia. El desarrollo de una pieza
	# sin mover debe pesar más que recolocar un caballo que ya está desarrollado.
	var offbook := Chess.from_fen("rnbqkbnr/pppppppp/8/8/8/5N1P/PPPPPPP1/RNBQKB1R w KQkq - 0 2")
	var dev := Bot.new(medio1, "", 1)
	_ok(Bot.opening_candidates(offbook).is_empty(), "fuera del repertorio decide el motor")
	_ok(dev._opening_preference(offbook, offbook.find_uci("b1c3")) > dev._opening_preference(offbook, offbook.find_uci("f3g5")), "apertura: desarrollar antes de repetir caballo sin necesidad")
	# 4) Los despistes con tope: con el azar forzado al 100 %, Fácil 4 no deja la dama a tiro ni se salta una dama
	#    gratis; Fácil 3 tampoco (una dama por un peón pasa de su tope). Fácil 2, sin tope, sí puede.
	for sub: int in [4, 3, 2]:
		var lvl := _level("Fácil", sub)
		var forced: Dictionary = (Bot.LEVELS[lvl] as Dictionary).duplicate()
		forced["random"] = 1.0
		var w1 := _worst(lvl, QUEEN_HIT, 60, forced)
		var w2 := _worst(lvl, QUEEN_FREE, 60, forced)
		var cap := int(forced.get("guard", 0))
		if cap > 0:
			_ok(int(w1[0]) <= cap and int(w2[0]) <= cap, "Fácil %d: sus despistes no pasan de %d (peor: %d y %d)" % [sub, cap, int(w1[0]), int(w2[0])])
		else:
			_ok(int(w1[0]) > 550 or int(w2[0]) > 550, "Fácil %d: sin tope, un despiste puede costar la dama (peor: %d y %d)" % [sub, int(w1[0]), int(w2[0])])
	# 5) Cada nivel acaba su profundidad aunque el tiempo de pensar sea mínimo (antes, en un móvil lento, cortaba el
	#    reloj y el nivel jugaba a menos profundidad de la medida). Con el reloj de la partida apurado, sí se corta.
	for lvl: int in [_level("Fácil", 4), medio1, medio2, medio3, dificil1, _level("Difícil", 2), 4]:
		var slow: Dictionary = (Bot.LEVELS[lvl] as Dictionary).duplicate()
		slow["think"] = 0.001
		var bot := Bot.new(lvl, "", 5)
		bot.params = slow
		bot.choose(Chess.from_fen(PABLO_B))
		var sure := int(slow.get("sure", slow["depth"]))
		_ok(int(bot.last.get("depth", 0)) == sure, "%s: acaba su profundidad (%d) aunque el tiempo de pensar sea mínimo (%d ms)" % [Bot.level_name(lvl), sure, int(bot.last.get("ms", 0))])
	var hurried := Bot.new(dificil1, "", 5)
	hurried.time_cap = 0.02
	hurried.choose(Chess.from_fen(PABLO_B))
	_ok(int(hurried.last.get("depth", 9)) < 4, "con el reloj apurado manda el reloj: Difícil 1 se queda en profundidad %d" % int(hurried.last.get("depth", 9)))
	# 6) Misma semilla, misma partida (sin depender de lo rápido que vaya el aparato).
	var lines: Array = []
	for round in 2:
		var bots := [Bot.new(medio2, "", 41), Bot.new(medio1, "", 42)]
		var pos := Chess.from_fen(Board3D.START_FEN)
		var line := ""
		for ply in 16:
			var m: int = (bots[pos.turn] as Bot).choose(pos)
			line += Chess.uci(m) + " "
			pos.apply(m)
		lines.append(line)
	_ok(lines[0] == lines[1], "misma semilla, misma partida (%s)" % str(lines[0]).substr(0, 40))
	# 7) Un sacrificio que la búsqueda entera ve bueno se sigue jugando: Txd5 entrega la torre por un caballo (a la
	#    vista regala 200), pero tras Dxd5 viene Ce7+, que gana la dama. Medio 3 y Difícil 1 lo calculan; Medio 1 y
	#    Medio 2, que no ven más allá de la respuesta, no (y juegan una tranquila: tampoco regalan nada).
	for lvl: int in [medio3, dificil1]:
		var sac := Bot.new(lvl, "", 1)
		var sac_pos := Chess.from_fen(SACRIFICE_FEN)
		var sm := sac.choose(sac_pos)
		_ok(Chess.uci(sm) == SACRIFICE_MOVE and bool(sac.last.get("sacrifice", false)), "%s: el sacrificio que gana se juega (%s, a la vista regala %d)" % [Bot.level_name(lvl), Chess.uci(sm), _seen_loss(sac_pos, sm)])
	for lvl: int in [medio1, medio2]:
		var shy := Bot.new(lvl, "", 1)
		var shy_pos := Chess.from_fen(SACRIFICE_FEN)
		var shy_m := shy.choose(shy_pos)
		_ok(Chess.uci(shy_m) != SACRIFICE_MOVE and _seen_loss(shy_pos, shy_m) <= 60, "%s no lo ve y juega una tranquila (%s)" % [Bot.level_name(lvl), Chess.uci(shy_m)])
	# Auditoría de los 13 niveles propios: legalidad y mate forzado independientemente de la evaluación.
	# Captura del 8 dic reconstruida antes de ...f5: el caballo negro de e4 está atacado por f3.
	# El número de jugada y los derechos de enroque reales no se conocen; no afectan a fxe4.
	var screenshot := "r1bqkb1r/p1pppppp/p7/4P3/3Pn3/5P2/PPP3PP/RNBQK1NR b KQkq - 0 1"
	var mate_fen := "6k1/5ppp/8/8/8/8/5PPP/R5K1 w - - 0 1"
	var checked_levels := 0
	for lvl in Bot.LEVELS.size():
		if Bot.uses_stockfish(lvl):
			continue
		checked_levels += 1
		var legal_ok := true
		var mate_ok := true
		for seed_value in [3, 17, 91]:
			var pos := Chess.from_fen(screenshot)
			var m := Bot.new(lvl, "", seed_value).choose(pos)
			legal_ok = legal_ok and pos.legal_moves().has(m)
			var mate_pos := Chess.from_fen(mate_fen)
			var mm := Bot.new(lvl, "", seed_value).choose(mate_pos)
			mate_ok = mate_ok and mm >= 0 and mate_pos.after(mm).is_checkmate()
		_ok(legal_ok and mate_ok, "%s: legalidad y mate inmediato (3 semillas)" % Bot.level_name(lvl))
	_ok(checked_levels == 13, "auditoría de los 13 niveles propios")
	# La captura original no demuestra un regalo evitable: el caballo está encerrado.
	# Comprobar con las reglas, no con la evaluación de Bot, que todas sus retiradas
	# admiten una captura legal inmediata y que ...f5 permite recuperar el peón.
	var trapped := Chess.from_fen(screenshot)
	var retreats := 0
	var exposed := 0
	for m in trapped.legal_moves():
		if Chess.move_from(m) != Chess.sq_index("e4"):
			continue
		retreats += 1
		var child := trapped.after(m)
		for reply in child.legal_moves():
			if Chess.move_to(reply) == Chess.move_to(m):
				exposed += 1
				break
	_ok(retreats == 8 and exposed == retreats, "captura original: las 8 retiradas del caballo permiten una captura legal")
	var f5 := trapped.find_uci("f7f5")
	var recovers := false
	if f5 >= 0:
		var pushed := trapped.after(f5)
		var take := pushed.find_uci("f3e4")
		if take >= 0:
			recovers = pushed.after(take).find_uci("f5e4") >= 0
	_ok(recovers, "captura original: ...f5 fxe4 fxe4 recupera un peón")
	# Caso contrafactual: sin el peón blanco de h2, g3 es una retirada segura.
	# Aquí sí es un error evitable perder el caballo por un peón con ...f5.
	var escape_fen := "r1bqkb1r/p1pppppp/p7/4P3/3Pn3/5P2/PPP3P1/RNBQK1NR b KQkq - 0 1"
	var escape := Chess.from_fen(escape_fen)
	var retreat := escape.find_uci("e4g3")
	var safe_retreat := retreat >= 0
	if safe_retreat:
		for reply in escape.after(retreat).legal_moves():
			if Chess.move_to(reply) == Chess.sq_index("g3"):
				safe_retreat = false
	_ok(safe_retreat, "posición de control: el caballo sí puede escapar a g3")
	for lvl: int in [medio1, medio2]:
		var gifts := 0
		for seed_value in range(12):
			var pos := Chess.from_fen(escape_fen)
			var m := Bot.new(lvl, "", seed_value).choose(pos)
			if Chess.uci(m) == "f7f5":
				gifts += 1
		_ok(gifts == 0, "%s: evita ...f5 cuando existe una retirada segura (%d de 12)" % [Bot.level_name(lvl), gifts])
	# Forzar el corte exactamente al entrar en la búsqueda, sin depender de un dispositivo lento.
	for lvl: int in [medio1, medio2, medio3, dificil1, _level("Difícil", 2), 4]:
		var bot := Bot.new(lvl, "", 7)
		var pos := Chess.from_fen(KNIGHT_HIT)
		bot.nodes = 255
		bot._deadline = -1
		var safe := bot._safe_moves(pos, pos.legal_moves(), 50)
		var rescued := safe.size() == 1 and Chess.move_from(int(safe[0])) == Chess.sq_index("f6")
		_ok(bot._stopped and rescued, "%s: el corte del filtro no vuelve a habilitar jugadas peligrosas" % Bot.level_name(lvl))
	for sub in [3, 4]:
		var bot := Bot.new(_level("Fácil", sub), "", 7)
		var pos := Chess.from_fen(QUEEN_FREE)
		bot.nodes = 255
		bot._deadline = -1
		var m := bot._lapse_move(pos, pos.legal_moves(), int(Bot.LEVELS[bot.level]["guard"]))
		_ok(bot._stopped and Chess.uci(m) == "d8d4", "Fácil %d: el corte no convierte el despiste protegido en azar puro" % sub)
	# 8) La escalera de «Medio»: cada escalón calcula una jugada más que el anterior, y «Difícil 1», cuatro.
	_ok(int(Bot.LEVELS[medio1]["depth"]) == 1 and int(Bot.LEVELS[medio2]["depth"]) == 2 and int(Bot.LEVELS[medio3]["depth"]) == 3 and int(Bot.LEVELS[dificil1]["depth"]) == 4,
		"Medio 1, 2 y 3 calculan una, dos y tres jugadas; Difícil 1, cuatro")
	print("TODO OK" if fallos == 0 else "HAY FALLOS: %d" % fallos)
	quit(1 if fallos > 0 else 0)


## Una posición donde la mejor jugada regala material a la vista y lo recupera con creces dos jugadas después:
## 1. Txd5! Dxd5 2. Ce7+ y 3. Cxd5. Comprobada con Stockfish 18 (3 dic 2026): Txd5 +4,8; la siguiente, +0,7.
const SACRIFICE_FEN := "5rk1/pp3ppp/2q5/3n1N2/8/7P/PP3PP1/Q2R2K1 w - - 0 1"
const SACRIFICE_MOVE := "d1d5"
