extends SceneTree
## Auditoría de los errores básicos del rival (core/bot.gd): cuánto material regala cada nivel «a la vista».
##
## Cada nivel juega partidas enteras (contra sí mismo o contra otro nivel) y, de cada jugada suya, un árbitro exacto
## (sin ruido ni azar) mira lo que vería un jugador atento: esa jugada, la mejor respuesta del otro y las capturas que
## siguen. La «pérdida a la vista» es lo que la jugada deja peor que la mejor jugada con esa misma mirada corta: dejar
## una pieza a tiro, no retirar una pieza atacada o no comerse algo gratis cuentan; un sacrificio que solo se entiende
## calculando más lejos, también (por eso un nivel fuerte puede tener alguna).
##
## Uso: godot --headless --path godot -s tests/auditar_rival.gd -- --nivel 11 --partidas 8 --salida audit-11.json
##      [--rival 2] [--tope 1.0] [--semilla 1] [--jugadas 120] [--pa '{"depth":3,…}']
##   --nivel   índice de Bot.LEVELS que se audita
##   --rival   índice del otro bando (por defecto, el mismo nivel: se auditan los dos bandos)
##   --tope    segundos como mucho por jugada (para que los niveles altos no tarden horas)
##   --pa      parámetros de prueba para el nivel auditado (como en calibrar.gd)
## La salida lleva cada jugada (posición, jugada, pérdida a la vista) para que un juez externo (Stockfish:
## tools/calibrar/errores_sf.py) mida también la pérdida real.

const OPENINGS := [
	"",
	"e2e4 e7e5 g1f3 b8c6 f1c4 f8c5",
	"e2e4 c7c5 g1f3 d7d6 d2d4 c5d4 f3d4 g8f6",
	"e2e4 e7e6 d2d4 d7d5",
	"e2e4 c7c6 d2d4 d7d5",
	"d2d4 d7d5 c2c4 e7e6 b1c3 g8f6",
	"d2d4 g8f6 c2c4 g7g6 b1c3 f8g7",
	"c2c4 e7e5 b1c3 g8f6",
	"e2e4 d7d5 e4d5 d8d5 b1c3 d5a5",
	"e2e4 e7e5 g1f3 b8c6 f1b5 a7a6",
	"g1f3 d7d5 g2g3 g8f6 f1g2",
	"e2e4 g7g6 d2d4 f8g7",
]
## Umbrales de la pérdida a la vista (centipeones): un peón, una pieza (o caballo por peón) y una torre o más.
const PAWN_LOSS := 80
const PIECE_LOSS := 180
const ROOK_LOSS := 400

var _ref: Bot


func _initialize() -> void:
	var args := _args()
	var lvl := int(args.get("nivel", "0"))
	var rival := int(args.get("rival", str(lvl)))
	var games := int(args.get("partidas", "4"))
	var cap := float(args.get("tope", "0"))
	var seed_base := int(args.get("semilla", "1"))
	var max_plies := int(args.get("jugadas", "120"))
	var pa := {}
	if str(args.get("pa", "")) != "":
		var parsed: Variant = JSON.parse_string(str(args["pa"]))
		if parsed is Dictionary:
			pa = parsed
	_ref = Bot.new(4, "", 1)
	var rows: Array = []
	var t0 := Time.get_ticks_msec()
	for g in games:
		var a_white := g % 2 == 0
		var bots: Array = [null, null]
		var a := Bot.new(lvl, "", seed_base * 1000 + g)
		if not pa.is_empty():
			a.params = pa
		var b := Bot.new(rival, "", seed_base * 1000 + g + 500)
		if not pa.is_empty() and rival == lvl:
			b.params = pa
		for x: Bot in [a, b]:
			if cap > 0.0:
				x.time_cap = cap
		bots[0 if a_white else 1] = a
		bots[1 if a_white else 0] = b
		var pos := Chess.from_fen(Board3D.START_FEN)
		# Contra sí mismo, una apertura distinta por partida: un nivel sin ruido repetiría la misma con los colores
		# cambiados. Contra otro nivel, cada apertura con los dos colores.
		var opening := g % OPENINGS.size() if rival == lvl else (g / 2) % OPENINGS.size()
		for u in str(OPENINGS[opening]).split(" ", false):
			var m0 := pos.find_uci(u)
			if m0 < 0:
				break
			pos.apply(m0)
		var seen := {}
		for ply in max_plies:
			if pos.legal_moves().is_empty() or pos.half >= 100:
				break
			var key := " ".join(pos.fen().split(" ").slice(0, 4))
			seen[key] = int(seen.get(key, 0)) + 1
			if int(seen[key]) >= 3:
				break
			var mover: Bot = bots[pos.turn]
			var audited := mover == a or rival == lvl
			var m := mover.choose(pos)
			if m < 0:
				break
			if audited:
				# La mirada corta: la jugada, la mejor respuesta y las capturas que siguen (profundidad 2, exacta).
				var view := _ref.analyse(pos, m, 2, 60.0)
				var top := int(view["best_score"])
				# Con el mate ya a la vista (a favor o en contra), los centipeones no dicen nada.
				if int(view["depth"]) == 2 and absi(top) < Bot.MATE / 2:
					rows.append({"g": g, "ply": ply, "fen": pos.fen(), "uci": Chess.uci(m), "vista": top - int(view["played_score"]), "mejor": top})
			pos.apply(m)
		print("partida %d/%d (%d jugadas auditadas, %d s)" % [g + 1, games, rows.size(), (Time.get_ticks_msec() - t0) / 1000])
	var n := rows.size()
	var pawn := 0
	var piece := 0
	var rook := 0
	var sum := 0
	for r: Dictionary in rows:
		var l := int(r["vista"])
		sum += mini(l, 900)
		if l >= ROOK_LOSS:
			rook += 1
		if l >= PIECE_LOSS:
			piece += 1
		if l >= PAWN_LOSS:
			pawn += 1
	var label := Bot.level_name(lvl) if pa.is_empty() else str(args.get("etiqueta", "prueba"))
	var data := {"nivel": lvl, "nombre": label, "rival": rival, "partidas": games, "jugadas": n, "peon": pawn, "pieza": piece, "torre": rook,
		"media": float(sum) / maxf(1.0, float(n)), "filas": rows}
	if not pa.is_empty():
		data["pa"] = pa
	var f := FileAccess.open(str(args.get("salida", "audit.json")), FileAccess.WRITE)
	f.store_string(JSON.stringify(data))
	f.close()
	print("HECHO %s: %d jugadas · regala un peón o más %d (%.1f %%) · una pieza o más %d (%.1f %%) · una torre o más %d (%.1f %%) · media %.0f cp" % [
		label, n, pawn, 100.0 * pawn / maxf(1.0, n), piece, 100.0 * piece / maxf(1.0, n), rook, 100.0 * rook / maxf(1.0, n), float(sum) / maxf(1.0, float(n))])
	quit(0)


func _args() -> Dictionary:
	var out := {}
	var list := OS.get_cmdline_user_args()
	var i := 0
	while i < list.size():
		var k := str(list[i])
		if k.begins_with("--") and i + 1 < list.size():
			out[k.substr(2)] = str(list[i + 1])
			i += 2
		else:
			i += 1
	return out
