extends SceneTree
## Anuncios entre actividades (core/ads.gd): cuándo tocan y cuándo no. La parte del plugin no se prueba aquí
## (sin Android no existe); sí que, sin él, la app no hace nada y el reloj de uso avanza.
## Uso: godot --headless --path godot -s tests/test_ads.gd

var fallos := 0
var hechos := 0
const C := {"first_s": 240, "gap_s": 420, "max_per_session": 3}


class FakeAds extends Ads:
	var starts := 0

	func start() -> void:
		starts += 1
		_started = true


class SpyBridge extends RefCounted:
	var shows := 0
	var banner_shows := 0
	var last_search := -2
	func is_ready() -> bool: return true
	func show() -> bool:
		shows += 1
		return true
	func update_waiting_banner(search_id: int, _budget: Vector2i, _tall: bool) -> int:
		last_search = search_id
		return 50 if search_id >= 0 else 0
	func show_waiting_banner(_search_id: int) -> void:
		banner_shows += 1
	func reward_ready(_kind: String) -> bool: return true


func _premium_ads() -> void:
	var spy := SpyBridge.new()
	var a := Ads.new()
	a._bridge = spy
	a.active_s = 9999
	Premium._loaded = true
	Premium.full_owned = false
	Premium.purchased = false
	Premium.test_on = false
	Premium.server = {}
	_ok(a.maybe_show(false) and spy.shows == 1, "gratis: el anuncio automático funciona")
	for plan in ["full", "tutor"]:
		Premium.full_owned = plan == "full"
		Premium.purchased = plan == "tutor"
		a.active_s += 1000
		_ok(Premium.no_auto_ads() and not a.should_prepare() and not a.maybe_show(false) and spy.shows == 1, "sin intersticial con " + plan)
		_ok(a.update_waiting_banner(1, Vector2i(320, 100)) == 0 and spy.last_search == -1, "sin banner con " + plan)
		a.show_waiting_banner(1)
		_ok(spy.banner_shows == 0 and a.reward_ready("pregunta"), "sin banner pero recompensa voluntaria con " + plan)
	Premium.full_owned = false
	Premium.purchased = false
	a.active_s += 1000
	_ok(not Premium.no_auto_ads() and a.maybe_show(false) and spy.shows == 2, "al caducar o reembolsar vuelve la publicidad normal")


func _menu_banners() -> void:
	for screen in ["home", "game_setup", "result"]:
		_ok(Ads.menu_banner_allowed(screen, false), "banner en " + screen)
		_ok(not Ads.menu_banner_allowed(screen, true), "banner bloqueado en " + screen)
	for screen in ["", "online", "course", "review", "cine"]:
		_ok(not Ads.menu_banner_allowed(screen, false), "sin banner en " + screen)


func _natural_breaks() -> void:
	var a := Ads.new()
	var spy := SpyBridge.new()
	a._bridge = spy
	a.active_s = 240.0
	_ok(not a.game_break(1, true), "una partida bloqueada no muestra")
	_ok(a.game_break(1, false), "fin de partida local")
	a.active_s += 420.0
	_ok(not a.game_break(1, false), "el mismo resultado no muestra dos veces")
	_ok(not a.problem_break(1, false), "primer problema sin anuncio")
	_ok(not a.problem_break(1, false), "problema repetido no cuenta")
	_ok(not a.problem_break(2, false), "segundo problema sin anuncio")
	_ok(a.problem_break(3, false), "tercer problema es oportunidad")
	_ok(spy.shows == 2, "dos anuncios en pausas naturales")


func _quick_search_boot() -> void:
	var demo: Control = (load("res://demo/demo.tscn") as PackedScene).instantiate()
	demo.use_settings = false
	var spy := FakeAds.new()
	demo.ads = spy
	root.add_child(demo)
	await process_frame
	demo.use_settings = true
	demo.online.set_process(false)
	demo.progress_kind = "home"
	demo._ads_start_later()
	# Reproduce ir a Online antes de que termine el retraso inicial de 1,5 s.
	demo.online_busy = true
	demo.online.phase = "waiting"
	demo._open_online()
	await create_timer(1.7).timeout
	_ok(demo.progress_kind == "online" and spy.starts == 1, "AdMob arranca sin volver al menú")
	demo._ads_start_later()
	_ok(spy.starts == 1, "volver a pedir el arranque no repite UMP")
	demo.queue_free()
	await process_frame


func _init() -> void:
	_premium_ads()
	_natural_breaks()
	_menu_banners()
	_ok(not AcwAnalytics.available() and AcwAnalytics.choice() == -1, "sin Android no hay Analytics")
	AcwAnalytics.set_choice(true)
	AcwAnalytics.suspend(false)
	AcwAnalytics.event("acw_game_start", "local")
	_ok(not Ads.is_due(239.0, -1.0, 0, C, false, true), "antes de los 4 minutos de uso no hay anuncio")
	_ok(Ads.is_due(240.0, -1.0, 0, C, false, true), "a los 4 minutos toca el primero")
	_ok(not Ads.is_due(2000.0, -1.0, 0, C, true, true), "bloqueado (Kids, online…): nunca")
	_ok(not Ads.is_due(2000.0, -1.0, 0, C, false, false), "sin anuncio cargado: no toca")
	_ok(not Ads.is_due(1000.0, 700.0, 1, C, false, true), "tras uno, hay que esperar el hueco")
	_ok(Ads.is_due(1120.0, 700.0, 1, C, false, true), "pasado el hueco, toca otro")
	_ok(not Ads.is_due(9999.0, 700.0, 3, C, false, true), "tope por sesión")
	_ok(not Ads.is_due(9999.0, -1.0, 3, C, false, true), "tope por sesión también sin último")
	_ok(Ads.startup_allowed("home", "idle", false, true, false, false), "Inicio mantiene el arranque normal")
	_ok(Ads.startup_allowed("online", "searching", false, true, false, false), "entrar rápido en Online no bloquea AdMob")
	_ok(Ads.startup_allowed("online", "waiting", false, true, false, false), "esperar rival también permite arrancar")
	for phase in ["idle", "joining", "playing", "ended"]:
		_ok(not Ads.startup_allowed("online", phase, false, true, false, false), "no arranca en fase " + phase)
	_ok(not Ads.startup_allowed("online", "waiting", true, true, false, false), "no cubre el vídeo inicial")
	_ok(not Ads.startup_allowed("online", "waiting", false, false, false, true), "no arranca en segundo plano")
	_ok(not Ads.startup_allowed("online", "waiting", false, true, true, true), "no arranca en Kids")
	_ok(not Ads.startup_allowed("online", "waiting", false, true, false, true), "no arranca si la espera está bloqueada")
	for screen in ["course", "review", ""]:
		_ok(not Ads.startup_allowed(screen, "waiting", false, true, false, false), "no corta otra actividad")
	_ok(not Ads.waiting_banner_due(7999, "waiting", true, false), "sin banner en emparejamientos rápidos")
	_ok(Ads.waiting_banner_due(8000, "searching", true, false), "el banner admite una búsqueda lenta")
	_ok(Ads.waiting_banner_due(8000, "waiting", true, false), "el banner admite esperar un rival")
	for phase in ["idle", "joining", "playing", "ended"]:
		_ok(not Ads.waiting_banner_due(60000, phase, true, false), "sin banner al pasar a " + phase)
	_ok(not Ads.waiting_banner_due(10000, "waiting", false, false), "cancelar o cerrar retira el banner")
	_ok(not Ads.waiting_banner_due(10000, "waiting", true, true), "sin banner en Premium, Kids o segundo plano")
	_ok(Ads.waiting_banner_shape(Vector2(393, 873)) == 2, "móvil alto: rectángulo 300 × 250")
	_ok(Ads.waiting_banner_shape(Vector2(393, 680)) == 1, "móvil corto: banner 320 × 100")
	_ok(Ads.waiting_banner_shape(Vector2(873, 393)) == 0, "horizontal: no reservar zona de anuncio")
	_ok(not Ads.waiting_banner_fits(Vector2i(300, 250), Vector2i(360, 221)), "un rectángulo que no cabe no se muestra")
	_ok(Ads.waiting_banner_fits(Vector2i(320, 100), Vector2i(360, 221)), "alternativa compacta si cabe")
	_ok(not Ads.waiting_banner_fits(Vector2i(-1, -1), Vector2i(360, 221)), "sin dimensiones de Android no se muestra")
	# Sin plugin (aquí): no está disponible y nada ocurre.
	var ads := Ads.new()
	_ok(not Ads.available(), "sin Android ni plugin no hay anuncios")
	ads.start()
	_ok(not ads.waiting_banner_supported(), "sin SDK no se reserva una franja")
	ads.update_waiting_banner(1, Vector2i(320, 50))
	ads.tick(0.5)
	ads.tick(30.0)  # un salto (la app estuvo minimizada): solo cuenta 1 s
	_ok(is_equal_approx(ads.active_s, 1.5), "el reloj de uso ignora los saltos largos")
	_ok(not ads.maybe_show(false), "sin puente no sale nada")
	ads.active_s = 179.0
	_ok(not ads.should_prepare(), "no precargar intersticiales al inicio")
	ads.active_s = 180.0
	_ok(ads.should_prepare(), "precarga un minuto antes")
	ads.shown = 1
	ads.last_shown_s = 240.0
	ads.active_s = 599.0
	_ok(not ads.should_prepare(), "no recargar justo después de mostrar")
	ads.active_s = 600.0
	_ok(ads.should_prepare(), "precarga antes del siguiente intervalo")
	ads.shown = 6
	_ok(not ads.should_prepare(), "no precargar tras agotar el límite")
	var cfg: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(Ads.CONFIG))
	_ok(str(cfg["app_id"]).contains("~") and str(cfg["interstitial"]).contains("/"), "ads.json: app_id lleva ~ y el bloque, /")
	_ok(int(cfg["first_s"]) == 240 and int(cfg["gap_s"]) == 420, "ads.json: 4 min y 7 min")
	call_deferred("_finish")


func _finish() -> void:
	await _quick_search_boot()
	print("%d comprobaciones, %d fallos" % [hechos, fallos])
	if fallos == 0:
		print("TODO OK")
	quit(1 if fallos > 0 else 0)


func _ok(cond: bool, nombre: String) -> void:
	hechos += 1
	if not cond:
		fallos += 1
		print("FALLO: " + nombre)
