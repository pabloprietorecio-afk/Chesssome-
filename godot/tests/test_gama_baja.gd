extends SceneTree
## Gama baja (core/device_profile.gd) y adaptación en demo.gd: criterio de clasificación, tablero
## simple forzado, aviso al pedir 3D y construcción diferida del tablero.
## Uso: godot --headless --path godot -s tests/test_gama_baja.gd

var fallos := 0
var hechos := 0


func _initialize() -> void:
	# Criterio: el Vivo de la reseña (3 GB, GPU débil) es gama baja; un gama alta no.
	_ok(DeviceProfile.classify("Android", 8, 3072, "PowerVR Rogue GE8320").low, "3 GB + PowerVR GE8320: gama baja")
	_ok(DeviceProfile.classify("Android", 8, 3072, "").low, "3 GB solo: gama baja")
	_ok(DeviceProfile.classify("Android", 4, 4096, "").low, "4 GB + 4 núcleos: gama baja")
	_ok(not DeviceProfile.classify("Android", 8, 12288, "Adreno (TM) 750").low, "12 GB gama alta: no")
	_ok(not DeviceProfile.classify("Android", 8, 8192, "Mali-G720").low, "8 GB gama media-alta: no")
	_ok(not DeviceProfile.classify("Windows", 4, 4096, "").low, "PC nunca es gama baja")
	_ok(not DeviceProfile.classify("Android", 0, 0, "").low, "sin datos no se clasifica")

	var demo: Control = (load("res://demo/demo.tscn") as PackedScene).instantiate()
	demo.use_settings = false
	root.add_child(demo)
	await _frames(6)
	_ok(demo.view.board._built, "el tablero diferido se construye tras los primeros fotogramas")
	_ok(not demo.low_end, "en el arnés (PC) no hay gama baja")
	_ok(demo.boot_times.has("inicio"), "hay tiempos de arranque registrados")

	# Simular gama baja: simple siempre y aviso al pedir figuras.
	demo.low_end = true
	demo.low_end_3d_ok = false
	demo.piece_set = "clasico"
	_ok(demo._shown_set() == "simple", "gama baja enseña el tablero simple")
	demo._set_pieces_index(0)
	await _frames(2)
	_ok(demo.confirm_node != null and is_instance_valid(demo.confirm_node), "pedir 3D en gama baja avisa")
	_ok(not demo.low_end_3d_ok, "sin aceptar, no se fuerza el 3D")
	demo._close_confirm()
	demo._set_pieces_index(2)
	_ok(demo.piece_set == "simple", "elegir simple no avisa ni fuerza nada")

	print("test_gama_baja: %d/%d" % [hechos - fallos, hechos])
	quit(1 if fallos > 0 else 0)


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _ok(cond: bool, nombre: String) -> void:
	hechos += 1
	if not cond:
		fallos += 1
		print("FALLO: " + nombre)
