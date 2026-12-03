extends SceneTree
## Sello de OsoStudio (ui/oso_splash.gd): se dibuja, se anima, un toque lo salta y avisa al terminar.
## Uso: godot --headless --path godot -s tests/test_intro_oso.gd

var fallos := 0
var hechos := 0
var _fin := false


func _initialize() -> void:
	_ok(OsoSplashData.SO.size() == 2 and OsoSplashData.STUDIO.size() == 6, "datos: «so» y «Studio»")
	var holder := Control.new()
	holder.size = Vector2(1080, 2160)
	root.add_child(holder)
	await process_frame
	var s := OsoSplash.new()
	s.finished.connect(func(): _fin = true)
	holder.add_child(s)
	await process_frame
	await process_frame
	_ok(s.size == holder.size, "tapa toda la pantalla")
	_ok(s._letters.size() == 8 and s._ears.size() == 2, "8 letras y 2 orejas")
	var todas := true
	for t in [s._bear] + s._ears + s._letters:
		if t.texture == null:
			todas = false
	_ok(todas, "todas las piezas tienen imagen (el SVG se rasteriza)")
	await create_timer(2.0).timeout
	_ok(is_equal_approx(s._bear.scale.x, 1.0) and absf(s._letters[7].position.x) < 1.0, "la animación llega a su sitio")
	_ok(not _fin, "aún no ha terminado a los 2 s")
	await create_timer(1.5).timeout
	_ok(_fin, "avisa al terminar sola")
	var s2 := OsoSplash.new()
	var f2 := [false]
	# «leaving» avisa antes de fundirse, con el sello aún opaco: ahí es donde la app mete debajo la intro del caballo.
	var l2 := [false, -1.0, false]
	s2.finished.connect(func(): f2[0] = true)
	s2.leaving.connect(func():
		l2[0] = true
		l2[1] = s2.modulate.a
		l2[2] = f2[0])
	holder.add_child(s2)
	await process_frame
	var ev := InputEventMouseButton.new()
	ev.pressed = true
	ev.button_index = MOUSE_BUTTON_LEFT
	s2._gui_input(ev)
	_ok(l2[0] and is_equal_approx(float(l2[1]), 1.0) and not l2[2], "avisa de que se va antes de empezar a fundirse (opaco, sin terminar)")
	await create_timer(OsoSplash.FADE + 0.3).timeout
	_ok(f2[0], "un toque la salta")
	print("%d comprobaciones, %d fallos" % [hechos, fallos])
	if fallos == 0:
		print("TODO OK")
	quit(1 if fallos > 0 else 0)


func _ok(cond: bool, nombre: String) -> void:
	hechos += 1
	if not cond:
		fallos += 1
		print("FALLO: " + nombre)
