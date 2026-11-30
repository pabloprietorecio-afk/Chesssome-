extends SceneTree
## Demo web (achessway.com/demo/, preset «Web Demo»): edición sin servidor ni compras, inicio recortado con la
## entrada a la app completa, y el trabajo en segundo plano sin hilos (la exportación web va sin hilos).
## Uso: ACW_DEMO=1 godot --headless --path godot -s tests/test_demo_web.gd

var fallos := 0
var hechos := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_ok(Edicion.demo() and Edicion.offline() and not Edicion.steam(), "ACW_DEMO=1: edición demo, sin servidor")
	_ok(not Premium.test_allowed(), "demo: sin pruebas de Premium")
	var coach := CoachAI.new()
	_ok(CoachAI.tutor_url(coach.cfg) == "" and CoachAI.endpoint_mode(coach.cfg, "", true) == "", "demo: sin servidor ni IA")
	coach.free()
	_ok(Loc.shown_languages() == Loc.LANGUAGES, "fuera del navegador se ofrecen los diez idiomas")

	var demo: Control = (load("res://demo/demo.tscn") as PackedScene).instantiate()
	demo.use_settings = false
	root.add_child(demo)
	for i in 10:
		await process_frame
	var titles: Array = []
	for it: Array in demo._home_items():
		titles.append(str(it[2]))
	_ok(not titles.has("Campeonato") and not titles.has("Partida online") and not titles.has("Modo Kids"), "inicio sin campeonato, online ni Kids (%s)" % str(titles))
	_ok(titles.has("Jugar una partida") and titles.back() == "La app completa", "con partida y, al final, la app completa")
	demo._open_full_app()
	await process_frame
	_ok(demo.confirm_node != null and is_instance_valid(demo.confirm_node), "la app completa abre su ventana")
	demo._close_confirm()

	# Trabajo en segundo plano: con hilos, un hilo; el resultado llega igual por call_deferred.
	var got := []
	var t: Thread = demo._spawn(func() -> void: got.append(1))
	if t != null:
		t.wait_to_finish()
	await process_frame
	_ok(got == [1], "el trabajo en segundo plano se hace (%s)" % ("hilo" if t != null else "sin hilos"))
	demo.queue_free()

	print("%d/%d comprobaciones" % [hechos - fallos, hechos])
	if fallos == 0:
		print("TODO OK")
	quit(1 if fallos > 0 else 0)


func _ok(cond: bool, what: String) -> void:
	hechos += 1
	if cond:
		print("ok  ", what)
	else:
		fallos += 1
		print("MAL ", what)
