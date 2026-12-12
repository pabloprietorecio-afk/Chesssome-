extends SceneTree
## El híbrido con un Stockfish de verdad (no simulado): candidatas MultiPV por el camino entero del PC
## (core/desktop_stockfish.gd, igual que el complemento de Android), elección de «Medio 1» legal y que el
## análisis y el rival cortado siguen funcionando después de una búsqueda MultiPV (la opción se resetea a 1).
## Hace falta un Stockfish: ACW_STOCKFISH=/ruta/stockfish. Sin él no comprueba nada (por eso no va en la CI).
## Uso: ACW_STOCKFISH=/usr/games/stockfish godot --headless --path godot -s tests/test_hybrid_real.gd

var fallos := 0
var hechos := 0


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
	var pos := Chess.from_fen("r3kbnr/1bqppp1p/p5p1/p1pPP3/2B5/2N2P2/PPP3PP/R2QK1NR w KQkq - 0 12")
	var t0 := Time.get_ticks_msec()
	var cands: Array = await engine.play_multi(pos.fen(), 1500, 12000, 10)
	var ms := Time.get_ticks_msec() - t0
	_ok(cands.size() >= 5, "MultiPV devuelve candidatas de verdad: %d en %d ms" % [cands.size(), ms])
	var sorted := true
	var legal := true
	for i in cands.size():
		if pos.find_uci(str(cands[i]["move"])) < 0:
			legal = false
		if i > 0 and HybridRival.candidate_cp(cands[i]) > HybridRival.candidate_cp(cands[i - 1]):
			sorted = false
	_ok(legal and sorted, "candidatas legales y de mejor a peor: %s" % str(cands))
	var uci: String = await HybridRival.new().choose(engine, Bot.new(10, "", 3), pos, {}, 1500)
	_ok(pos.find_uci(uci) >= 0, "«Medio 1» híbrido juega una jugada legal con Stockfish real: %s" % uci)
	# Tras MultiPV, el análisis del tutor y el rival cortado de «Experto» siguen a una variante.
	var a: Dictionary = await engine.analyze(pos.fen(), 200)
	_ok(not a.is_empty() and pos.find_uci(str(a["move"])) >= 0, "el análisis sigue funcionando tras MultiPV")
	_ok(await engine.play_nodes("3rk3/8/8/8/3Q4/8/8/4K3 b - - 0 1", 1500, 600) == "d8d4",
			"y el rival cortado por nodos sigue capturando la dama gratis")
	print("Híbrido real: %d comprobaciones, %d fallos" % [hechos, fallos])
	print("TODO OK" if fallos == 0 else "HAY FALLOS: %d" % fallos)
	quit(0 if fallos == 0 else 1)


func _ok(cond: bool, what: String) -> void:
	hechos += 1
	if not cond:
		fallos += 1
		print("FALLA " + what)
