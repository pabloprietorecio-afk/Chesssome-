extends SceneTree
## Batería de jugadas únicas evidentes (tools/calibrar/experto/unicas.json: 60 posiciones donde una sola
## jugada es buena, la segunda es ≥2,5 peones peor; «hondo» 1–2 = a la vista, ≥3 = de calcular) pasada al
## rival híbrido y al interno del mismo nivel, para comprobar que el híbrido no regala piezas a la vista
## más que el interno (docs/errores-rival.md, docs/prototipo-hibrido.md).
## Uso: ACW_STOCKFISH=/ruta/stockfish godot --headless --path godot -s tests/unicas_hibrido.gd -- \
##        [--nivel 10] [--repeticiones 6] [--hibrido '{"mean_loss":140}'] [--unicas /ruta/unicas.json]

func _initialize() -> void:
	var args := {}
	var list := OS.get_cmdline_user_args()
	var i := 0
	while i + 1 < list.size():
		args[str(list[i]).trim_prefix("--")] = str(list[i + 1])
		i += 2
	var lvl := int(args.get("nivel", "10"))
	var reps := int(args.get("repeticiones", "6"))
	var override: Dictionary = {}
	if args.has("hibrido"):
		var parsed: Variant = JSON.parse_string(str(args["hibrido"]))
		if parsed is Dictionary:
			override = parsed
	var path := str(args.get("unicas", ProjectSettings.globalize_path("res://../tools/calibrar/experto/unicas.json")))
	var cases: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not cases is Array or OS.get_environment("ACW_STOCKFISH") == "":
		print("ERROR: faltan unicas.json o ACW_STOCKFISH")
		quit(1)
		return
	var engine := LocalEngine.new()
	root.add_child(engine)
	await process_frame
	if not engine.available():
		print("ERROR: Stockfish no disponible")
		quit(1)
		return
	var stats := {"hibrido": [0, 0, 0, 0], "interno": [0, 0, 0, 0]}  # fallos fáciles, fáciles, fallos hondos, hondos
	for c: Dictionary in cases:
		var pos := Chess.from_fen(str(c["fen"]))
		var easy := int(c["hondo"]) < 3
		for r in reps:
			var bot := Bot.new(lvl, "", 7000 + r)
			var uci := await HybridRival.new().choose(engine, bot, pos, {}, 1500, override)
			_count(stats["hibrido"], uci == str(c["best"]), easy)
			var inner := Bot.new(lvl, "", 7000 + r)
			_count(stats["interno"], Chess.uci(inner.choose(pos)) == str(c["best"]), easy)
	for who: String in stats:
		var s: Array = stats[who]
		print("%s nivel %d: a la vista falla %d de %d (%.1f %%) · de calcular falla %d de %d" % [
				who, lvl, s[0], s[1], 100.0 * float(s[0]) / maxi(1, int(s[1])), s[2], s[3]])
	quit(0)


func _count(s: Array, ok: bool, easy: bool) -> void:
	if easy:
		s[1] += 1
		s[0] += 0 if ok else 1
	else:
		s[3] += 1
		s[2] += 0 if ok else 1
