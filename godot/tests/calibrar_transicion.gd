extends SceneTree
## Partidas por parejas con colores invertidos. Uso con ACW_STOCKFISH y Godot:
## --headless --path godot -s tests/calibrar_transicion.gd -- superior inferior primera parejas
## Niveles activos no expertos. Cada línea RESULT incluye las jugadas para revisión.

# Las 12 primeras parejas sirven para ajuste. Las seis últimas se reservan para validar.
const OPENINGS = preload("res://tests/calibrar.gd").OPENINGS + [
	"e2e4 e7e5 g1f3 g8f6 f3e5 d7d6 e5f3 f6e4",
	"d2d4 g8f6 c2c4 e7e6 b1c3 f8b4",
	"e2e4 c7c5 b1c3 b8c6 g2g3 g7g6",
	"g1f3 d7d5 d2d4 g8f6 c1f4 e7e6",
	"c2c4 c7c5 b1c3 b8c6 g2g3 g7g6",
	"d2d4 f7f5 g2g3 g8f6 f1g2 g7g6",
]


func _initialize() -> void:
	await process_frame
	var args := OS.get_cmdline_user_args()
	if args.size() != 4:
		quit(1)
		return
	for arg in args:
		if not arg.is_valid_int():
			quit(1)
			return
	var high := int(args[0])
	var low := int(args[1])
	var first := int(args[2])
	var pairs := int(args[3])
	var engine := LocalEngine.new()
	root.add_child(engine)
	if not Bot.is_active_level(high) or not Bot.is_active_level(low) or high == low \
			or Bot.is_expert(high) or Bot.is_expert(low) or first < 0 or pairs <= 0:
		quit(1)
		return
	if Bot.uses_stockfish(high) or Bot.uses_stockfish(low):
		if not engine.available() or engine.get_child_count() == 0 or not engine.get_child(0) is DesktopStockfish:
			quit(1)
			return
		(engine.get_child(0) as DesktopStockfish).analysis_threads = 1
	for i in range(first * 2, (first + pairs) * 2):
		var pos := Chess.from_fen(Board3D.START_FEN)
		var history := [pos.fen()]
		var moves := []
		for u in str(OPENINGS[(i >> 1) % OPENINGS.size()]).split(" ", false):
			var opening_move := pos.find_uci(u)
			if opening_move < 0:
				quit(1)
				return
			pos.apply(opening_move)
			moves.append(u)
			history.append(pos.fen())
		var bots := [Bot.new(high, "", 9120+i), Bot.new(low, "", 7010+i)]
		var outcome := "limit"
		for ply in 161:
			var side := pos.turn ^ (i % 2)
			var b: Bot = bots[side]
			b.seen = Bot.counts(history, pos.half)
			if pos.is_checkmate():
				outcome = "win" if side == 1 else "loss"
				break
			if pos.is_stalemate() or pos.half >= 100 or b.seen.get(Bot.repetition_key(pos), 0) >= 3 or bare(pos):
				outcome = "draw"
				break
			if ply == 160:
				break
			var m := -1
			if Bot.uses_stockfish(b.level):
				var u := await engine.play_level(LocalEngine.position(pos, history, moves), pos, 1500, b.level, b.seen, b.rng)
				m = pos.find_uci(u)
			else:
				m = b.choose(pos)
			if m == -1 or not pos.legal_moves().has(m):
				push_error("Jugada inválida en " + pos.fen())
				quit(1)
				return
			pos.apply(m)
			moves.append(Chess.uci(m))
			history.append(pos.fen())
		print("RESULT ", high, " ", low, " ", i, " ", outcome, " ", " ".join(moves))
	quit()


func bare(pos: Chess) -> bool:
	var minors := 0
	for p in pos.b:
		if p == 0 or Chess.type_of(p) == Chess.KING:
			continue
		if Chess.type_of(p) not in [Chess.BISHOP, Chess.KNIGHT]:
			return false
		minors += 1
	return minors <= 1
