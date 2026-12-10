extends SceneTree

class Demo:
	extends "res://demo/demo.gd"
	var day := 100
	var delivered: Callable
	var dismissed: Callable
	var offers := 0
	var opened := 0

	func _daily_limits_apply() -> bool:
		return true

	func _prog_day() -> int:
		return day

	func _offer_reward(_kind: String, _label: String, earned: Callable, finished: Callable) -> void:
		offers += 1
		delivered = earned
		dismissed = finished

	func enter() -> void:
		opened += 1

	func _begin_lesson(selected: Dictionary) -> void:
		lesson = selected
		enter()

	func _open_game_record(_record: Dictionary, _imported: bool) -> void:
		enter()

var failures := 0

func check(condition: bool, label: String) -> void:
	if not condition:
		failures += 1
		printerr(label)

func _initialize() -> void:
	var demo := Demo.new()
	demo.use_settings = false
	demo._daily_activity("cine", "", demo.enter)
	demo._daily_activity("analisis", "", demo.enter)
	check(demo.opened == 2 and demo.offers == 0, "Cupos gratuitos independientes")
	demo._daily_activity("cine", "", demo.enter)
	check(demo.opened == 2 and demo.offers == 1, "Cancelar o no tener inventario no abre el final")
	demo._daily_activity("analisis", "", demo.enter)
	demo.delivered.call()
	demo.delivered.call()
	demo.dismissed.call()
	check(demo.opened == 3, "Una impresión desbloquea una entrada")
	demo._daily_activity("analisis", "", demo.enter)
	check(demo.opened == 3 and demo.offers == 3, "El análisis siguiente requiere otro anuncio")
	demo.delivered.call()
	var path := "user://test-accesos-diarios.json"
	check(Progress.save_state(demo._prog(), path), "Guardar el anuncio completado")
	demo.prog = Progress.load_state(path)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	demo.day += 1
	demo._daily_activity("analisis", "", demo.enter)
	demo._daily_activity("analisis", "", demo.enter)
	demo._daily_activity("analisis", "", demo.enter)
	demo._daily_activity("cine", "", demo.enter)
	check(demo.opened == 6 and demo.offers == 4, "Al cambiar de día se conserva el crédito y se renuevan ambos cupos")
	var routes := Demo.new()
	routes.use_settings = false
	var lessons := Cine.lessons()
	routes._start_lesson(str(lessons[0]["id"]))
	routes._next_lesson()
	check(routes.opened == 1 and routes.offers == 1, "Siguiente final usa el mismo cupo que el catálogo")
	routes.delivered.call()
	routes.dismissed.call()
	check(routes.opened == 2 and routes.lesson["id"] == lessons[1]["id"], "Se abre el final elegido")
	routes.import_store = {"lichess": {"partidas": [{"jugadas": ["e2e4"]}]}, "chesscom": {"partidas": [{"jugadas": ["d2d4"]}]}}
	routes.import_source = "lichess"
	routes._open_imported_game(3)
	routes._open_imported_game(0)
	routes.import_source = "chesscom"
	routes._open_imported_game(0)
	check(routes.opened == 3 and routes.offers == 2, "Un solo cupo de análisis entre proveedores")
	routes.free()
	demo.free()
	print("Accesos diarios: %d fallos" % failures)
	quit(1 if failures else 0)
