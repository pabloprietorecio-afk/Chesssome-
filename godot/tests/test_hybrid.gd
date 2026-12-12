extends SceneTree
## Prototipo híbrido Stockfish + rival interno desde «Medio 1» (core/hybrid_rival.gd):
##   - qué niveles lo juegan y parámetros calibrados contra el interno (docs/prototipo-hibrido.md)
##   - parseo de candidatas MultiPV (LocalEngine y el Stockfish de escritorio)
##   - elección con pérdida controlada: nunca por encima del máximo del nivel, y con errores de verdad
##   - anti-repetición: ganando o igualado no se repite por tercera vez; perdiendo claramente, sí
##   - mate en una siempre; filtro material de Medio 1 y 2
##   - el rival interno también respeta el historial (Bot.seen_positions)
##   - sin candidatas de Stockfish, el híbrido devuelve "" y demo.gd cae al rival interno
## Uso: godot --headless --path godot -s tests/test_hybrid.gd

var fallos := 0
var hechos := 0


func _initialize() -> void:
	# Niveles: Medio 1 (10) a Muy difícil (4); ni Fácil ni Experto.
	_ok(HybridRival.applies(10) and HybridRival.applies(11) and HybridRival.applies(2)
			and HybridRival.applies(12) and HybridRival.applies(3) and HybridRival.applies(4),
			"el híbrido juega de Medio 1 a Muy difícil")
	_ok(not HybridRival.applies(9) and not HybridRival.applies(13) and not HybridRival.applies(0),
			"ni Fácil 3 ni Experto van por el híbrido")
	var ladder := [10, 11, 2, 12, 3, 4]
	var mono := true
	for i in range(1, ladder.size()):
		var a := HybridRival.params_for(ladder[i - 1])
		var b := HybridRival.params_for(ladder[i])
		mono = mono and int(b["nodes"]) > int(a["nodes"])
		# La pérdida baja de Medio 1 a Difícil 2. Muy difícil es la excepción medida: el interno solo
		# gana +37 Elo sobre Difícil 2 y el híbrido busca con 120.000 nodos, así que necesita más
		# pérdida sorteada para no pasarse de fuerza (calibración en docs/prototipo-hibrido.md).
		if ladder[i] != 4:
			mono = mono and float(b["mean_loss"]) < float(a["mean_loss"]) \
					and int(b["max_loss"]) < int(a["max_loss"])
	_ok(mono, "más nodos al subir de nivel; menos pérdida hasta Difícil 2 (Muy difícil, excepción medida)")

	# Parseo de candidatas.
	var cands := LocalEngine.parse_candidates("move=e2e4;depth=14;cp=35;nodes=12000;pv=e2e4;cand=e2e4:35,d2d4:28,g1f3:m2,h2h3:m-4")
	_ok(cands.size() == 4 and str(cands[0]["move"]) == "g1f3" and int(cands[0]["mate"]) == 2
			and str(cands[1]["move"]) == "e2e4" and int(cands[1]["cp"]) == 35 and int(cands[3]["mate"]) == -4,
			"candidatas MultiPV parseadas, con mates a favor y en contra: %s" % str(cands))
	var dup := LocalEngine.parse_candidates("move=g1e2;cp=-82;cand=g1e2:-82,d1e2:181,g1e2:-56")
	_ok(dup.size() == 2 and str(dup[0]["move"]) == "d1e2" and int(dup[1]["cp"]) == -56,
			"candidatas duplicadas por el corte a media iteración: una por jugada, ordenadas: %s" % str(dup))
	_ok(LocalEngine.parse_candidates("move=e2e4;cp=35;pv=e2e4").is_empty(),
			"sin campo cand (complemento antiguo): sin candidatas, a caer al rival interno")
	var lines := {2: "info depth 14 multipv 2 score cp 28 nodes 9000 pv d2d4 d7d5",
			1: "info depth 14 multipv 1 score cp 35 nodes 9000 pv e2e4 e7e5",
			3: "info depth 14 multipv 3 score mate 2 nodes 9000 pv g1f3 g8f6"}
	_ok(DesktopStockfish.candidates_of(lines) == "e2e4:35,d2d4:28,g1f3:m2",
			"el Stockfish de escritorio ordena las candidatas por MultiPV: %s" % DesktopStockfish.candidates_of(lines))

	# Pérdida controlada en la posición inicial: candidatas con pérdidas 0, 50, 100, 150, 200 y una de 330
	# que el máximo de Medio 1 (260) debe filtrar siempre. Con muchas semillas: errores de verdad, sin pasarse.
	var start := Chess.from_fen(Board3D.START_FEN)
	var start_cands := [
		{"move": "e2e4", "cp": 30, "mate": 0}, {"move": "d2d4", "cp": -20, "mate": 0},
		{"move": "c2c4", "cp": -70, "mate": 0}, {"move": "g1f3", "cp": -120, "mate": 0},
		{"move": "g2g3", "cp": -170, "mate": 0}, {"move": "a2a3", "cp": -300, "mate": 0},
	]
	var rng := RandomNumberGenerator.new()
	rng.seed = 42
	var total_loss := 0
	var not_best := 0
	var over := 0
	for i in 400:
		var picked := HybridRival.pick(start_cands, start, {}, HybridRival.params_for(10), rng)
		total_loss += int(picked["loss"])
		if str(picked["move"]) != "e2e4":
			not_best += 1
		if int(picked["loss"]) > 260 or str(picked["move"]) == "a2a3":
			over += 1
	var mean_loss := float(total_loss) / 400.0
	_ok(over == 0, "Medio 1 nunca pasa de su pérdida máxima (260 cp)")
	_ok(not_best > 100 and mean_loss > 25.0 and mean_loss < 130.0,
			"Medio 1 se equivoca de verdad sin regalar: pérdida media %.0f cp, no la mejor %d/400" % [mean_loss, not_best])

	# Anti-repetición del híbrido: dama y rey contra rey, ganando de sobra. Repetir por tercera vez, fuera;
	# por segunda vez, penalizado; perdiendo claramente, la repetición salva y se permite.
	var won := Chess.from_fen("4k3/8/8/8/8/8/8/3QK3 w - - 0 40")
	var repeat_key := won.after(won.find_uci("d1d2")).position_key()
	var won_cands := [{"move": "d1d2", "cp": 900, "mate": 0}, {"move": "d1h5", "cp": 860, "mate": 0}]
	var calm := {"mean_loss": 0.0, "max_loss": 200, "second_repeat": 150, "material_guard": 0}
	rng.seed = 7
	_ok(str(HybridRival.pick(won_cands, won, {repeat_key: 2}, calm, rng)["move"]) == "d1h5",
			"ganando, el híbrido no repite la posición por tercera vez")
	rng.seed = 7
	_ok(str(HybridRival.pick(won_cands, won, {repeat_key: 1}, calm, rng)["move"]) == "d1h5",
			"ganando, repetir por segunda vez se penaliza y se prefiere progresar")
	var lost_cands := [{"move": "d1d2", "cp": -500, "mate": 0}, {"move": "d1h5", "cp": -520, "mate": 0}]
	rng.seed = 7
	_ok(str(HybridRival.pick(lost_cands, won, {repeat_key: 2}, calm, rng)["move"]) == "d1d2",
			"perdiendo claramente, repetir por tercera vez salva las tablas y se permite")
	# Remate: con la partida ganada no se sortea debilidad.
	rng.seed = 7
	var finish_pick := HybridRival.pick(won_cands, won, {}, HybridRival.params_for(10), rng)
	_ok(bool(finish_pick["finishing"]) and int(finish_pick["target"]) == 0,
			"con +9 no se sortea pérdida: toca rematar")

	# Mate en una siempre, aunque otra candidata valga más en centipeones.
	var mate := Chess.from_fen("6k1/5ppp/8/8/8/8/5PPP/R5K1 w - - 0 1")
	var mate_cands := [{"move": "a1a2", "cp": 900, "mate": 0}, {"move": "a1a8", "cp": 0, "mate": 1}]
	rng.seed = 7
	_ok(str(HybridRival.pick(mate_cands, mate, {}, HybridRival.params_for(10), rng)["move"]) == "a1a8",
			"el híbrido da el mate en una")

	# Filtro material de Medio 1: la mejor candidata deja la dama a tiro de un peón; se elige la segura.
	var hang := Chess.from_fen("4k3/8/8/2p5/3Q4/8/8/4K3 w - - 0 20")
	var hang_cands := [{"move": "d4b4", "cp": 100, "mate": 0}, {"move": "d4d1", "cp": 50, "mate": 0}]
	var guarded := {"mean_loss": 0.0, "max_loss": 200, "second_repeat": 150, "material_guard": 120}
	rng.seed = 7
	_ok(str(HybridRival.pick(hang_cands, hang, {}, guarded, rng)["move"]) == "d4d1",
			"con material_guard, no deja la dama a tiro aunque Stockfish la valore mejor")

	# El rival interno con historial: todas las jugadas repetirían por tercera vez menos Dh5; juega Dh5.
	var bot := Bot.new(10, "", 7)
	var seen_all := {}
	for m in won.legal_moves():
		if Chess.uci(m) != "d1h5":
			seen_all[won.after(m).position_key()] = 2
	bot.seen_positions = seen_all
	_ok(Chess.uci(bot.choose(won)) == "d1h5",
			"el rival interno, con el historial puesto, no cierra la triple repetición yendo ganando")
	# Y si todas repetirían, sigue habiendo jugada (no se queda sin mover).
	var bot2 := Bot.new(10, "", 7)
	var seen_every := {}
	for m in won.legal_moves():
		seen_every[won.after(m).position_key()] = 2
	bot2.seen_positions = seen_every
	_ok(bot2.choose(won) >= 0, "si todas las jugadas repiten, el rival interno juega igualmente")

	# Sin candidatas de Stockfish: "" y demo.gd cae al rival interno. Con candidatas: una de ellas.
	var engine := LocalEngine.new()
	root.add_child(engine)
	await process_frame
	await process_frame
	var mid := Chess.from_fen("r3kbnr/1bqppp1p/p5p1/p1pPP3/2B5/2N2P2/PPP3PP/R2QK1NR w KQkq - 0 12")
	engine.fake = func(_fen: String, _ms: int) -> String: return "move=g1e2;depth=20;cp=30;pv=g1e2"
	var no_cands: String = await HybridRival.new().choose(engine, Bot.new(10, "", 3), mid, {}, 1000)
	_ok(no_cands == "", "sin candidatas MultiPV, el híbrido devuelve \"\" para caer al rival interno")
	engine.fake = func(_fen: String, _ms: int) -> String:
		return "move=g1e2;depth=14;cp=30;nodes=12000;pv=g1e2;cand=g1e2:30,d1d2:10,f3f4:-40"
	var with_cands: String = await HybridRival.new().choose(engine, Bot.new(10, "", 3), mid, {}, 1000)
	_ok(with_cands in ["g1e2", "d1d2", "f3f4"] and engine.last_multi_nodes == 12000 and engine.last_multi_pv == 10,
			"con candidatas, Medio 1 elige entre ellas pidiendo sus nodos y su MultiPV (%s)" % with_cands)
	engine.queue_free()

	print("Híbrido: %d comprobaciones, %d fallos" % [hechos, fallos])
	print("TODO OK" if fallos == 0 else "HAY FALLOS: %d" % fallos)
	quit(0 if fallos == 0 else 1)


func _ok(cond: bool, what: String) -> void:
	hechos += 1
	if not cond:
		fallos += 1
		print("FALLA " + what)
