extends SceneTree
## Rival en 12 niveles activos agrupados en los cinco de siempre: al tocar un nivel sale una ventana con sus
## subniveles y «Cancelar». Fácil 4 se conserva en el historial y pasa a Medio 1 en las partidas normales nuevas.
## Uso: godot --headless --path godot -s tests/test_niveles.gd

var fallos := 0
var hechos := 0


func _initialize() -> void:
	var demo: Control = (load("res://demo/demo.tscn") as PackedScene).instantiate()
	demo.use_settings = false
	root.add_child(demo)
	await _frames(4)
	# Migración de la preferencia que cambia de grupo, sin sobrescribir una elección explícita de Medio.
	var old_subs := {"1": 1}
	var migrated: Dictionary = demo._migrate_game_sublevels(old_subs)
	_ok(migrated == {"1": 9, "2": 10}, "Fácil 4 pasa a Medio 1 y Fácil recuerda su último escalón activo")
	_ok(old_subs == {"1": 1} and demo._migrate_game_sublevels(migrated) == migrated, "la migración no modifica su entrada y es idempotente")
	_ok(demo._migrate_game_sublevels({"1": 1, "2": 11}) == {"1": 9, "2": 11}, "se conserva la elección explícita de Medio 2")
	var chosen := {"0": 6, "1": 8, "2": 2, "5": 15}
	_ok(demo._migrate_game_sublevels(chosen) == chosen, "las demás preferencias no cambian")
	demo.game_sublevels = migrated
	demo._open_game_setup()
	await _frames(3)
	var groups := _buttons(demo.progress, Bot.GROUPS)
	_ok(groups.size() == 5, "cinco niveles en «Jugar una partida» (%d)" % groups.size())
	groups[1].emit_signal("pressed")
	await _frames(3)
	_ok(_buttons(demo.confirm_node, ["Fácil 1", "Fácil 2", "Fácil 3"]).size() == 3 and _buttons(demo.confirm_node, ["Fácil 4"]).is_empty(),
		"Fácil ofrece tres escalones consecutivos, sin el nivel unificado")
	demo._close_confirm()
	await _frames(2)

	# Medio: ventana con Medio 1, 2 y 3, de más fácil a más difícil (sin Elo) y «Cancelar».
	groups[2].emit_signal("pressed")
	await _frames(3)
	_ok(demo.confirm_node != null and is_instance_valid(demo.confirm_node), "tocar «Medio» abre la ventana de subniveles")
	var subs := _buttons(demo.confirm_node, ["Medio 1", "Medio 2", "Medio 3"])
	_ok(subs.size() == 3, "con Medio 1, 2 y 3 (%d)" % subs.size())
	_ok(_has_text(demo.confirm_node, Loc.t("El más fácil del grupo.")) and _has_text(demo.confirm_node, Loc.t("El más difícil del grupo.")), "de más fácil a más difícil")
	_ok(not _has_text(demo.confirm_node, Loc.f("Elo %d", Bot.level_elo(2))) and not _has_text(demo.progress, Loc.f("Elo %d–%d", [Bot.level_elo(10), Bot.level_elo(2)])), "sin el Elo de los motores (se confundía con el de las personas)")
	var cancel := _buttons(demo.confirm_node, ["Cancelar"])
	_ok(cancel.size() == 1, "y «Cancelar»")
	cancel[0].emit_signal("pressed")
	await _frames(3)
	_ok(demo.confirm_node == null and demo.progress_kind == "game_setup" and demo.mode != "game", "«Cancelar» cierra la ventana y sigue en la misma página")

	# Elegir Medio 1: partida contra ese nivel.
	_buttons(demo.progress, Bot.GROUPS)[2].emit_signal("pressed")
	await _frames(3)
	_buttons(demo.confirm_node, ["Medio 1"])[0].emit_signal("pressed")
	await _frames(4)
	_ok(demo.mode == "game" and int(demo.game.get("level", -1)) == 10, "Medio 1 empieza la partida contra el nivel 10")
	_ok(str(demo.game.get("title", "")) == Loc.f("Partida · %s", "Medio 1"), "con su nombre: «Partida · Medio 1»")
	_ok(int(demo.game_sublevels.get("2", -1)) == 10, "y se recuerda el subnivel elegido")
	demo._stop_game_thread()

	# Muy difícil (un solo escalón): directo.
	demo._open_game_setup()
	await _frames(3)
	_buttons(demo.progress, Bot.GROUPS)[4].emit_signal("pressed")
	await _frames(4)
	_ok(demo.confirm_node == null and demo.mode == "game" and int(demo.game.get("level", -1)) == 4, "«Muy difícil» empieza directamente")
	demo._stop_game_thread()

	# Los accesos antiguos se convierten antes de elegir el grupo, escribir preferencias o formar el título.
	demo._start_level(1)
	await _frames(3)
	_ok(int(demo.game.get("level", -1)) == 10 and demo.game_bot.level == 10, "empezar Fácil 4 por ID usa el rival Medio 1")
	_ok(str(demo.game.get("title", "")) == Loc.f("Partida · %s", "Medio 1"), "el título de la partida nueva usa Medio 1")
	_ok(demo.game_sublevels.get("1") == 9 and demo.game_sublevels.get("2") == 10, "la elección canónica se recuerda en Medio, sin mezclar los grupos")
	demo._stop_game_thread()
	var legacy_cfg := {"variant": "", "level": 1, "title": Loc.f("Partida · %s", "Fácil"), "clock": []}
	var cfg_before := legacy_cfg.duplicate(true)
	demo._start_game(legacy_cfg, 0)
	await _frames(2)
	_ok(int(demo.game.get("level", -1)) == 10 and str(demo.game.get("title", "")) == Loc.f("Partida · %s", "Medio 1"),
		"la entrada central convierte también configuraciones antiguas")
	_ok(legacy_cfg == cfg_before, "empezar la partida no reescribe la configuración del llamador")
	demo._stop_game_thread()
	await demo._run_assistant_action("empezar_partida", {"nivel": "fácil", "subnivel": 4, "color": "blancas"})
	await _frames(2)
	_ok(int(demo.game.get("level", -1)) == 10, "pedir Fácil 4 al asistente resuelve el alias, sin recortarlo a Fácil 3")
	demo._stop_game_thread()

	# El curso normal adopta el nivel activo; la guerra de peones conserva el rival que se diseñó para esa variante.
	var course_before: Array = demo.course.duplicate(true)
	demo._start_unit_game("especiales")
	await _frames(2)
	_ok(int(demo.game.get("level", -1)) == 10 and str(demo.game.get("title", "")) == Loc.f("Partida · %s", "Medio 1"),
		"la partida normal del curso usa Medio 1 con su nombre actual")
	demo._stop_game_thread()
	demo._start_unit_game("capturar")
	await _frames(2)
	_ok(int(demo.game.get("level", -1)) == 1 and demo.game_bot.level == 1 and str(demo.game.get("variant", "")) == "peones",
		"peones y caballos mantiene el ID 1 y su comportamiento original")
	_ok(demo.course == course_before, "empezar las partidas no cambia la definición del curso")
	demo._stop_game_thread()

	# Las partidas ya guardadas siguen contando con su rival: «bot:2» es el Medio de siempre (hoy, Medio 3).
	var log := {"partidas": [{"rival_id": "bot:2", "resultado": 1, "jugadas": 30}]}
	var r := GameLog.game_rating(log)
	_ok(int(r.get("n", 0)) <= 1, "una partida antigua contra «Medio» se sigue leyendo")
	_ok(Bot.level_name(2) == "Medio 3" and Bot.LEVELS[2].has("elo"), "el Medio de antes es Medio 3, con su Elo medido")
	var old_game := {"fecha": 1796300000, "rival_id": "bot:1", "rival_nombre": "Ordenador · Fácil 4", "color": 0,
		"resultado": 1, "motivo": "Se rindió el rival.", "inicio": Board3D.START_FEN, "jugadas": ["e2e4", "e7e5"],
		"rival_elo": 1193.0, "rival_rd": 31.0}
	demo.game_log = {"partidas": [old_game]}
	var log_before: Dictionary = demo.game_log.duplicate(true)
	var rating_before := GameLog.game_rating(log_before)
	demo._open_saved_game(0)
	await _frames(2)
	_ok(bool(demo.game.get("saved", false)) and str(demo.game.get("title", "")) == "Ordenador · Fácil 4",
		"abrir una partida guardada conserva el nombre histórico Fácil 4")
	_ok(demo.game_log == log_before and GameLog.game_rating(demo.game_log) == rating_before,
		"el ID, las instantáneas y el nivel de juego del historial quedan intactos")
	demo._stop_game_thread()
	print("%d comprobaciones, %d fallos" % [hechos, fallos])
	if fallos == 0:
		print("TODO OK")
	quit(1 if fallos > 0 else 0)


## Botones cuyo texto principal es uno de `labels`, en ese orden.
func _buttons(n: Node, labels: Array) -> Array:
	var found := {}
	_collect(n, labels, found)
	var out: Array = []
	for l: String in labels:
		if found.has(Loc.t(l)):
			out.append(found[Loc.t(l)])
	return out


func _collect(n: Node, labels: Array, found: Dictionary) -> void:
	if n is Button:
		var label := _first_label(n)
		for l: String in labels:
			if label == Loc.t(l) and not found.has(label):
				found[label] = n
	for c in n.get_children():
		_collect(c, labels, found)


func _first_label(n: Node) -> String:
	if n is Label:
		return (n as Label).text
	for c in n.get_children():
		var t := _first_label(c)
		if t != "":
			return t
	return ""


func _has_text(n: Node, text: String) -> bool:
	if n is Label and (n as Label).text.contains(text):
		return true
	for c in n.get_children():
		if _has_text(c, text):
			return true
	return false


func _frames(k: int) -> void:
	for i in k:
		await process_frame


func _ok(cond: bool, nombre: String) -> void:
	hechos += 1
	if not cond:
		fallos += 1
		print("FALLO: " + nombre)
