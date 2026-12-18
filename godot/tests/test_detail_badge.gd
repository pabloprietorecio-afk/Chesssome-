extends SceneTree
## El título y la chapa del análisis deben corresponder al mismo veredicto, en ambos temas.
## Uso: godot --headless --path godot -s tests/test_detail_badge.gd

var fallos := 0

func _initialize() -> void:
	var demo: Control = (load("res://demo/demo.tscn") as PackedScene).instantiate()
	demo.use_settings = false
	root.add_child(demo)
	for i in 4:
		await process_frame
	demo._online_started(1)
	for i in 4:
		await process_frame
	demo.mode = "game"
	demo.kids = false
	var fen := "rnbqkbnr/pppppppp/8/8/8/8/PPPPPPPP/RNBQKBNR w KQkq - 0 1"
	demo.game_color = 0
	for dark: bool in [false, true]:
		demo.dark = dark
		for verdict: String in GameDetail.LABELS:
			# Incluso si una entrada antigua conserva un nombre o una chapa incoherentes,
			# la interfaz deriva ambos del veredicto.
			demo.detail = [{"ply": 0, "n": 1, "san": "e4", "fen": fen, "uci": "e2e4", "paras": [], "arrows": [], "verdict": verdict, "label": "antiguo", "badge": "wrong"}]
			await demo._detail_show(0)
			var badge: Node3D = demo.view.board._badge
			_ok(demo.title.text.ends_with(Loc.t(GameDetail.LABELS[verdict])), "nombre: " + verdict)
			# Si falta una evaluación válida, no se puede atribuir una chapa engañosa.
			# El título usa el color neutro del tema y se elimina cualquier chapa previa.
			if verdict == "unrated":
				_ok(GameDetail.BADGE[verdict] == "", "sin valoración: no asignar chapa")
				_ok(badge == null, "sin valoración: tablero sin chapa")
				_ok(demo.title.get_theme_color("font_color").is_equal_approx(demo._c("ink")), "sin valoración: color neutro")
				continue
			var color: Color = demo.BADGES[GameDetail.BADGE[verdict]][1]
			_ok(demo.title.get_theme_color("font_color").is_equal_approx(color), "color de texto: " + verdict)
			_ok(badge != null and (badge.get_child(0) as Sprite3D).modulate.is_equal_approx(color), "color de chapa: " + verdict)
	print("Fallos: %d" % fallos)
	if fallos == 0:
		print("TODO OK")
	quit(1 if fallos > 0 else 0)

func _ok(cond: bool, nombre: String) -> void:
	if not cond:
		fallos += 1
		push_error(nombre)
