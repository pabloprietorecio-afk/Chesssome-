extends SceneTree
## Sin binario verifica el motor propio. Con ACW_STOCKFISH prueba además el motor real.

var failures := 0


func check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		print("FALLA ", label)


func _initialize() -> void:
	await process_frame
	# Ciclo compatible con la captura del 12 de diciembre, antes del tercer Df2+.
	var p := Chess.from_fen("r3b3/1p1kb1Q1/p1p5/3pPp2/3P4/7P/5q1K/8 w - - 0 40")
	var history := [p.fen()]
	var moves := ["h2h1", "f2f1", "h1h2", "f1f2", "h2h1", "f2f1", "h1h2"]
	for u in moves:
		var m := p.find_uci(u)
		if m < 0:
			print("FALLA ciclo ", u)
			quit(1)
			return
		p.apply(m)
		history.append(p.fen())
	var seen := Bot.counts(history, p.half)
	var cmd := LocalEngine.position(p, history, moves)
	check(cmd == history[0] + " moves " + " ".join(moves), "historial UCI")
	check(seen[Bot.repetition_key(p.after(p.find_uci("f1f2")))] == 2, "dos apariciones anteriores")
	for seed_value in 10:
		var bot := Bot.new(10, "", seed_value)
		bot.seen = seen
		var move := Chess.uci(bot.choose(p))
		print("Medio 1 interno ", move)
		check(move != "f1f2", "no repetir con ventaja")
	var lost := Chess.from_fen("6k1/8/8/8/8/8/8/K2Q4 b - - 8 40")
	var saving := lost.find_uci("g8h8")
	var defender := Bot.new(10, "", 42)
	defender.seen = {Bot.repetition_key(lost): 1, Bot.repetition_key(lost.after(saving)): 2}
	check(defender.choose(lost) == saving, "salvar medio punto")
	var ep := Chess.from_fen("4k3/8/8/3p4/8/8/8/4K3 w - d6 0 2")
	check(Bot.repetition_key(ep).ends_with(" -"), "al paso imposible")
	ep = Chess.from_fen("4k3/8/8/3pP3/8/8/8/4K3 w - d6 0 2")
	check(Bot.repetition_key(ep).ends_with(" d6"), "al paso legal")
	var engine := LocalEngine.new()
	root.add_child(engine)
	var rng := RandomNumberGenerator.new()
	rng.seed = 21
	var real := OS.get_environment("ACW_STOCKFISH") != ""
	if real:
		check(engine.available(), "Stockfish disponible")
	for lvl in Bot.LEVELS.size():
		if lvl in [5, 6, 0, 7, 8, 9, 1]:
			check(not Bot.uses_stockfish(lvl) and not LocalEngine.PROFILES.has(lvl), "interno %d" % lvl)
			var beginner := Bot.new(lvl, "", 42)
			beginner.seen = seen
			var chosen := beginner.choose(p)
			check(chosen >= 0 and Chess.uci(chosen) != "f1f2", "evitar tablas con ventaja %d" % lvl)
			continue
		check(Bot.uses_stockfish(lvl), "Stockfish %d" % lvl)
		if Bot.is_expert(lvl):
			if real:
				var n := Bot.sf_nodes(lvl)
				var expert_move := ""
				if n == 0:
					expert_move = await engine.play(cmd, 500, 0)
				else:
					var cut := await engine.play_cut(cmd, 1000, n, false, p.fen())
					expert_move = str(cut["move"])
				print(Bot.level_name(lvl), " Stockfish ", expert_move)
				check(p.find_uci(expert_move) >= 0 and expert_move != "f1f2", "experto %d" % lvl)
			continue
		check(LocalEngine.PROFILES.has(Bot.canonical_level(lvl)), "perfil %d" % lvl)
		if real:
			var u := await engine.play_level(cmd, p, 1000, lvl, seen, rng)
			print(Bot.level_name(lvl), " Stockfish ", u)
			check(p.find_uci(u) >= 0 and u != "f1f2", "evitar tercera repetición %d" % lvl)
	# En variantes secundarias poco profundas, no dejar el caballo en g5
	# aunque una jugada dudosa tenga casi la misma puntuación.
	var knight := Chess.from_fen("r2qkbnr/ppp2pp1/2n4p/4p1N1/P1bp3P/6N1/1P1PPPP1/R1BQKB1R w KQkq - 0 10")
	engine.fake = func(_f, _t): return "move=g5f3;cp=5|move=g5f3;cp=5|move=d1c2;cp=3"
	for i in 12:
		var saved := await engine.play_level(knight.fen(), knight, 800, 10, {}, rng)
		check(saved == "g5f3", "defender caballo en Medio 1")
	# Si la principal gana un peón limpio, la variedad de Medio 1 no debe
	# sustituir esa ganancia por una jugada de espera.
	var pawn := Chess.from_fen("r1bqkbnr/pppp1ppp/2n5/4p3/3PP3/8/PPP2PPP/RNBQKBNR b KQkq - 0 3")
	engine.fake = func(_f, _t): return "move=c6d4;cp=80|move=c6d4;cp=80|move=a7a5;cp=30"
	for i in 12:
		var capture := await engine.play_level(pawn.fen(), pawn, 800, 10, {}, rng)
		check(capture == "c6d4", "conservar el peón gratis en Medio 1")
	engine.fake = Callable()
	if real:
		var start := Chess.from_fen(Board3D.START_FEN)
		var openings := {}
		for i in 12:
			var u := await engine.play_level(start.fen(), start, 1000, 10, {}, rng)
			check(start.find_uci(u) >= 0, "apertura legal")
			openings[u] = true
		check(openings.size() >= 2, "variedad en Medio 1")
		print("Aperturas ", openings.keys())
		var review := await engine.analyze(start.fen(), 150)
		check(not review.is_empty(), "tutor después de MultiPV")
	print("TODO OK" if failures == 0 else "%d fallos" % failures)
	quit(0 if failures == 0 else 1)
