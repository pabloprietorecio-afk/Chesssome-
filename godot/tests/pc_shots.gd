extends Node
## Capturas de la versión de PC (pantalla horizontal): inicio, Entrenar, un problema, una partida y Opciones.
## Uso: xvfb-run -s "-screen 0 1920x1080x24" godot --path godot --rendering-driver vulkan --rendering-method mobile
##      --resolution 1920x1080 res://tests/pc_shots.tscn   (salida: SHOTS_DIR)

var out_dir := ""


func _ready() -> void:
	out_dir = OS.get_environment("SHOTS_DIR")
	if out_dir == "":
		out_dir = OS.get_user_data_dir().path_join("pc_shots")
	DirAccess.make_dir_recursive_absolute(out_dir)
	var demo: Control = (load("res://demo/demo.tscn") as PackedScene).instantiate()
	demo.use_settings = false
	add_child(demo)
	await _frames(20)
	var p: Dictionary = Assessment.start_test("never")
	p["done"] = true
	p["rating"]["r"] = 1272.0
	demo.player = p
	demo.view.board.anim_mode = Board3D.Anim.NONE
	demo._open_home()
	await _frames(10)
	await _shot("pc1_inicio")
	demo._open_train_hub()
	await _frames(10)
	await _shot("pc2_entrenar")
	demo._start_training()
	await _frames(30)
	await _shot("pc3_problema")
	# Una jugada mala: la explicación en la columna, las flechas en el tablero de la izquierda.
	var wrong := _wrong_move(demo)
	if wrong != "":
		demo.view.board.play_move(demo.view.board.chess.find_uci(wrong))
		demo._on_move_played(wrong)
		await _frames(40)
		await _shot("pc3b_problema_fallo")
	print("STOCKFISH ", demo.local_engine.available())
	if demo.local_engine.available():
		var r: Dictionary = await demo.local_engine.analyze("rnbqkbnr/pppppppp/8/8/4P3/8/PPPP1PPP/RNBQKBNR b KQkq - 0 1", 300)
		print("ANALISIS ", r)
	demo._start_game({"variant": "", "level": 1, "title": "Partida · Medio", "text": "", "kids": "", "unit": "", "clock": [10, 0]}, 0)
	await _frames(30)
	await _shot("pc4_partida")
	demo._open_options()
	await _frames(10)
	await _shot("pc5_opciones")
	print("SHOTS DONE")
	get_tree().quit()


## Una jugada legal que no es la de la solución.
func _wrong_move(demo: Control) -> String:
	var sol: Array = demo.puzzle.get("moves", [])
	var good := str(sol[demo.step]) if demo.step < sol.size() else ""
	var chess: Chess = demo.view.board.chess
	for m in chess.legal_moves():
		if Chess.uci(m) != good:
			return Chess.uci(m)
	return ""


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _shot(shot_name: String) -> void:
	await RenderingServer.frame_post_draw
	var image := get_viewport().get_texture().get_image()
	image.save_png(out_dir.path_join(shot_name + ".png"))
	print("SHOT ", shot_name)
