extends SceneTree
## El rival «Experto» con un Stockfish de verdad (no simulado): a toda fuerza y con el cálculo cortado por nodos
## (3 dic 2026, docs/errores-rival.md). Comprueba el camino entero del PC (core/desktop_stockfish.gd), que habla con
## el motor igual que el complemento de Android: que contesta, que no falla las jugadas evidentes, que no se pasa de
## los nodos de su nivel aunque el análisis use varios hilos (el rival cortado piensa con uno), que el tutor sigue
## analizando a toda fuerza después y que la memoria del motor se vacía antes de cada jugada del rival.
## El complemento de Android se prueba aparte, ejecutándolo de verdad: android_motor/pruebas/probar.sh.
## Hace falta un Stockfish: ACW_STOCKFISH=/ruta/stockfish. Sin él no comprueba nada (por eso no va en la CI).
## Uso: ACW_STOCKFISH=/usr/games/stockfish godot --headless --path godot -s tests/test_stockfish_real.gd

var fallos := 0
var hechos := 0

## Jugadas evidentes: una dama gratis (Txd4), una torre gratis (Cxd5) y cambiar la torre por la dama (Txd4).
const FREE_QUEEN := "3rk3/8/8/8/3Q4/8/8/4K3 b - - 0 1"
const FREE_ROOK := "4k3/8/8/3r4/8/2N5/PPP5/4K3 w - - 0 1"
const ROOK_FOR_QUEEN := "3r2k1/5ppp/8/8/3q4/8/5PPP/3RQ1K1 w - - 0 1"
## Aquí la buena es Cd5 y hay que calcular cinco jugadas para verla: con 30 nodos y la memoria vacía Stockfish juega
## h4; si la memoria guardara un análisis largo de la posición, jugaría Cd5 (comprobado con Stockfish 18).
const DEEP := "r3r1k1/p1p1qppp/1p1p4/2b4P/4P1b1/1PNP2P1/P1P4Q/R1B2K1R w - - 0 23"
## La partida de Pablo del 3 dic: el caballo de g5 atacado por el peón de h6.
const PABLO_B := "r2qkbnr/ppp2pp1/2n4p/4p1N1/P1bp3P/6N1/1P1PPPP1/R1BQKB1R w KQkq - 0 10"


func _initialize() -> void:
	if OS.get_environment("ACW_STOCKFISH") == "":
		print("Sin ACW_STOCKFISH: no se comprueba nada.")
		print("TODO OK")
		quit(0)
		return
	var engine := LocalEngine.new()
	root.add_child(engine)
	await process_frame
	_ok(engine.available(), "Stockfish disponible (%s)" % OS.get_environment("ACW_STOCKFISH"))
	# El análisis, con dos hilos (como en casi todos los móviles), aunque esta máquina tenga pocos procesadores: así
	# se prueba el paso a un hilo antes de cada jugada cortada y la vuelta a dos para el análisis.
	var desktop := engine.get_child(0) as DesktopStockfish
	desktop.analysis_threads = 2
	var over := 0
	var most := 0.0
	# Los tres escalones cortados por nodos, con el vaivén que les da la app.
	for lvl in Bot.LEVELS.size():
		var nodes := Bot.sf_nodes(lvl)
		if nodes <= 0:
			continue
		var bad := 0
		var kept := 0
		var first := {}
		for k in 12:
			var n := int(nodes * (0.8 + 0.45 * float(k) / 11.0))
			# Un análisis antes (el tutor), con sus dos hilos.
			await engine.analyze(PABLO_B, 60)
			if await engine.play_nodes(FREE_QUEEN, 1500, n) != "d8d4":
				bad += 1
			if await engine.play_nodes(FREE_ROOK, 1500, n) != "c3d5":
				bad += 1
			if await engine.play_nodes(ROOK_FOR_QUEEN, 1500, n) != "d1d4":
				bad += 1
			var b := await engine.play_nodes(PABLO_B, 1500, n)
			most = maxf(most, float(engine.last_nodes_used) / float(n))
			if engine.last_nodes_used <= 0 or engine.last_nodes_used > int(n * 1.3) + 20:
				over += 1
			# El caballo se retira o se cambia por el alfil (b3, d3, Dc2, e3 y e4 atacan el de c4); lo que no vale es
			# dejarlo por un peón, como f4.
			if ["g5f3", "g5h3", "g5e4", "b2b3", "d2d3", "d1c2", "e2e3", "e2e4"].has(b):
				kept += 1
			first[await engine.play_nodes(Board3D.START_FEN, 1500, n)] = true
		_ok(bad == 0, "%s (%d nodos): no falla ninguna jugada evidente (%d fallos en 36)" % [Bot.level_name(lvl), nodes, bad])
		_ok(kept == 12, "%s: en la partida de Pablo no regala el caballo (%d de 12)" % [Bot.level_name(lvl), kept])
		var legal := true
		for u: String in first:
			legal = legal and Chess.from_fen(Board3D.START_FEN).find_uci(u) >= 0
		_ok(legal and not first.is_empty(), "%s: jugadas legales en la salida (%s)" % [Bot.level_name(lvl), str(first.keys())])
	_ok(over == 0, "ninguna jugada cortada se pasa de sus nodos, con el análisis a dos hilos (%d de 36; la que más, un %d %% de su límite)" % [over, roundi(most * 100.0)])
	# El tutor sigue analizando a toda fuerza después de una jugada cortada.
	var a: Dictionary = await engine.analyze(PABLO_B, 400)
	_ok(not a.is_empty() and int(a.get("depth", 0)) >= 10, "después, el análisis va a toda fuerza (profundidad %d en 0,4 s)" % int(a.get("depth", 0)))
	# La memoria se vacía antes de cada jugada cortada: tras un análisis largo, 30 nodos dan lo mismo que con el motor
	# recién abierto. Si no se vaciara, «Experto 1» jugaría como Stockfish entero siempre que el tutor (que analiza
	# cada posición a toda fuerza) estuviera encendido.
	var deep: Dictionary = await engine.analyze(DEEP, 1200)
	var after_deep := await engine.play_nodes(DEEP, 1500, 30)
	var fresh := LocalEngine.new()
	root.add_child(fresh)
	await process_frame
	var cold := await fresh.play_nodes(DEEP, 1500, 30)
	_ok(str(deep.get("move", "")) == "c3d5" and after_deep == cold,
		"la memoria del motor se vacía antes de jugar (30 nodos: %s tras el análisis, %s recién abierto; el análisis daba %s)" % [after_deep, cold, str(deep.get("move", ""))])
	if cold == "c3d5":
		# Con otras versiones (Stockfish 16) los 30 nodos ya dan Cd5 y esta posición no distingue; la de abajo sí.
		print("     (con este Stockfish la posición no distingue una memoria llena de una vacía)")
	# Con un hilo y la memoria vacía, la jugada cortada no depende de lo que el motor hiciera antes: da lo mismo
	# tras un análisis a dos hilos que con un motor recién abierto.
	var same := 0
	var tried := 0
	for fen: String in [DEEP, PABLO_B, ROOK_FOR_QUEEN, Board3D.START_FEN, "r1bqkbnr/pppp1ppp/2n5/4p3/2B1P3/5N2/PPPP1PPP/RNBQK2R b KQkq - 3 3"]:
		for n: int in [200, 600, 2000]:
			await engine.analyze(fen, 150)
			tried += 1
			if await engine.play_nodes(fen, 1500, n) == await fresh.play_nodes(fen, 1500, n):
				same += 1
	_ok(same == tried, "la jugada cortada es la misma tras un análisis que con el motor recién abierto (%d de %d)" % [same, tried])
	# El remate: con el cálculo cortado y la memoria vacía Stockfish no sabe ganar lo ganado (con torre y rey da
	# vueltas hasta las tablas). «Experto» 1 a 3 rematan a toda fuerza cuando ya ven la partida ganada: aquí, contra
	# la mejor defensa (otro Stockfish entero), tienen que dar mate.
	for lvl in Bot.LEVELS.size():
		var cut_nodes := Bot.sf_nodes(lvl)
		if cut_nodes <= 0:
			continue
		for end: Array in [["torre y rey", "8/8/8/4k3/8/8/1R6/4K3 w - - 0 1", 32], ["dama y rey", "8/8/8/4k3/8/8/8/1Q2K3 w - - 0 1", 20],
				["alfil y caballo", "8/8/8/4k3/8/8/2BN4/4K3 w - - 0 1", 50], ["torre, caballo y dos peones (como en una partida contra «Muy difícil»)", "4k3/8/5p2/7p/8/2nr4/5K2/8 b - - 6 81", 25]]:
			var moves := await _mate_in(engine, fresh, str(end[1]), cut_nodes, int(end[2]))
			_ok(moves > 0, "%s remata con %s: mate en %d jugadas (tope %d)" % [Bot.level_name(lvl), end[0], moves, int(end[2])])
	# Y si no va ganando, no remata: sigue cortado.
	var even: Dictionary = await engine.play_cut(PABLO_B, 1500, 600, false)
	_ok(not bool(even["finishing"]) and not engine.last_finished and engine.last_nodes_used <= 800, "sin la partida ganada sigue cortado (%s, %d nodos)" % [str(even["move"]), engine.last_nodes_used])
	# «Experto 4»: sin límite.
	var top := await engine.play(ROOK_FOR_QUEEN, 300, 0)
	_ok(top == "d1d4", "sin límite: cambia la torre por la dama (%s)" % top)
	engine.queue_free()
	fresh.queue_free()
	await process_frame
	print("%d comprobaciones, %d fallos" % [hechos, fallos])
	print("TODO OK" if fallos == 0 else "HAY FALLOS: %d" % fallos)
	quit(0 if fallos == 0 else 1)


## Juega `fen` hasta el mate: el bando que mueve, como «Experto» con `nodes` nodos (play_cut, con su remate); el otro,
## Stockfish entero (otro motor). Devuelve las jugadas que tarda en dar mate, o −1 si no lo da en `limit`.
func _mate_in(engine: LocalEngine, defender: LocalEngine, fen: String, nodes: int, limit: int) -> int:
	var pos := Chess.from_fen(fen)
	var side := pos.turn
	var finishing := false
	for ply in limit * 2:
		if pos.legal_moves().is_empty():
			return (ply + 1) / 2 if pos.in_check() and pos.turn != side else -1
		var uci := ""
		if pos.turn == side:
			var r: Dictionary = await engine.play_cut(pos.fen(), 1500, nodes, finishing)
			uci = str(r["move"])
			finishing = bool(r["finishing"])
		else:
			uci = await defender.play(pos.fen(), 50, 0)
		var m := pos.find_uci(uci)
		if m < 0:
			return -1
		pos.apply(m)
	return -1


func _ok(cond: bool, msg: String) -> void:
	hechos += 1
	print(("ok   " if cond else "FALLA ") + msg)
	if not cond:
		fallos += 1
