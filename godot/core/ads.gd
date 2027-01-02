class_name Ads
extends RefCounted
## Anuncios entre actividades (AdMob, plugin de Poing Studios, MIT). Reglas de producto (decisión de Pablo, 16 nov):
##  - Nunca en Kids, cine, partidas online, ni en mitad de una partida, problema o lección. Solo en pausas naturales.
##  - Pocos: el primero tras `first_s` segundos de uso real y luego uno cada `gap_s` como mínimo (`max_per_session`).
##  - Sin marca infantil (decisión de Pablo, 28 nov): Kids está oculto y en Play la edad objetivo es 13+. Antes todo
##    el tráfico iba como «dirigido a niños» y contenido G, lo que recortaba mucho los anuncios. Ahora el contenido
##    de los anuncios llega como mucho a T (adolescentes), porque hay jugadores de 13 a 15 años. Si Kids vuelve, sus
##    pantallas siguen sin anuncios; si la app pasa a dirigirse a menores de 13, hay que volver a marcarla.
## Lógica pura aquí (se prueba en tests/test_ads.gd); el puente con el plugin está en core/ads_admob.gd, que
## solo existe en las compilaciones de Android con el plugin (la CI lo crea de ads_admob.gdtxt). Sin él, no hace nada.

const BRIDGE := "res://core/ads_admob.gd"
const CONFIG := "res://data/ads.json"
const TEST_APP_ID := "ca-app-pub-3940256099942544~3347511713"

var cfg := {"first_s": 240, "gap_s": 420, "max_per_session": 6}
var active_s := 0.0
var last_shown_s := -1.0
var shown := 0
var _bridge: RefCounted = null
var _started := false
var _next_check := 0.0
var _completed_problems := 0
var _last_problem_run := -1
var _last_game_serial := -1
const PROBLEMS_PER_BREAK := 3
const WAIT_BANNER_DELAY_MS := 8000


## UMP se puede iniciar en Inicio o durante una espera activa. Nunca corta una partida o lección.
static func startup_allowed(screen: String, phase: String, intro: bool, foreground: bool, kids: bool, waiting_blocked: bool) -> bool:
	if intro or not foreground or kids:
		return false
	return screen == "home" or (screen == "online" and phase in ["searching", "waiting"] and not waiting_blocked)


static func waiting_banner_due(wait_ms: int, phase: String, on_wait_screen: bool, blocked: bool) -> bool:
	return on_wait_screen and not blocked and wait_ms >= WAIT_BANNER_DELAY_MS and phase in ["searching", "waiting"]


## Menús y resultados fuera del tablero. No permite compartir espacio con la espera online.
static func menu_banner_allowed(screen: String, blocked: bool) -> bool:
	return not blocked and screen in ["home", "game_setup", "result"]


func update_menu_banner(placement_id: int, budget_px: Vector2i) -> int:
	if Premium.no_auto_ads():
		placement_id = -1
		budget_px = Vector2i.ZERO
	if _bridge != null:
		return int(_bridge.call("update_menu_banner", placement_id, budget_px))
	return 0


func waiting_banner_supported() -> bool:
	return _bridge != null and bool(_bridge.call("waiting_banner_supported"))


## Devolver el alto solo tras una carga correcta, antes de mostrar la vista nativa.
func update_waiting_banner(search_id: int, budget_px: Vector2i, tall := false) -> int:
	if search_id >= 0 and Premium.no_auto_ads():
		search_id = -1
		budget_px = Vector2i.ZERO
	if _bridge != null:
		return int(_bridge.call("update_waiting_banner", search_id, budget_px, tall))
	return 0


func show_waiting_banner(search_id: int) -> void:
	if Premium.no_auto_ads():
		update_waiting_banner(-1, Vector2i.ZERO)
		return
	if _bridge != null:
		_bridge.call("show_waiting_banner", search_id)


static func waiting_banner_shape(canvas: Vector2) -> int:
	if canvas.x <= 0.0 or canvas.y < canvas.x * 1.55:
		return 0
	return 2 if canvas.y >= canvas.x * 1.95 else 1


static func waiting_banner_fits(ad: Vector2i, space: Vector2i) -> bool:
	return ad.x > 0 and ad.y > 0 and ad.x <= space.x and ad.y <= space.y


## ¿Toca enseñar un anuncio ahora? `blocked`: algo lo impide (Kids, online, cine, anuncio ya en pantalla…).
static func is_due(active: float, last_shown: float, count: int, config: Dictionary, blocked: bool, ready: bool) -> bool:
	if blocked or not ready:
		return false
	if count >= int(config.get("max_per_session", 6)):
		return false
	if last_shown < 0.0:
		return active >= float(config.get("first_s", 240))
	return active - last_shown >= float(config.get("gap_s", 420))


## Hay plugin y estamos en Android (si no, nada de lo demás se carga).
static func available() -> bool:
	return OS.has_feature("android") and Engine.has_singleton("PoingGodotAdMob") and ResourceLoader.exists(BRIDGE)


func load_config() -> void:
	if not FileAccess.file_exists(CONFIG):
		return
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(CONFIG))
	if parsed is Dictionary:
		for k in (parsed as Dictionary):
			cfg[k] = parsed[k]


## ¿Ya se ha arrancado (y pedido el consentimiento)?
func started() -> bool:
	return _started


## Una vez, con el inicio ya en pantalla (y nunca en Kids).
func start() -> void:
	if _started or not available():
		return
	_started = true
	load_config()
	var script: GDScript = load(BRIDGE)
	_bridge = script.new()
	_bridge.start(cfg)


## Llamar cada fotograma con el tiempo de uso real (se ignoran saltos largos, p. ej. tras minimizar).
func should_prepare() -> bool:
	if Premium.no_auto_ads():
		return false
	if shown >= int(cfg.max_per_session):
		return false
	var due := float(cfg.first_s) if shown == 0 else last_shown_s + float(cfg.gap_s)
	return active_s >= due - 60.0


func tick(delta: float, blocked := false) -> void:
	active_s += minf(delta, 1.0)
	if _bridge != null and not blocked and active_s >= _next_check:
		_next_check = active_s + 2.0
		_bridge.call("prepare", should_prepare())


## Una pausa natural. Devuelve true si el SDK ha aceptado la presentación.
func maybe_show(blocked: bool) -> bool:
	if _bridge == null or Premium.no_auto_ads():
		return false
	if not is_due(active_s, last_shown_s, shown, cfg, blocked, bool(_bridge.call("is_ready"))):
		return false
	if _bridge.call("show"):
		last_shown_s = active_s
		shown += 1
		return true
	return false


## Cada partida normal terminada es una oportunidad; repintar el resultado no lo vuelve a intentar.
func game_break(serial: int, blocked: bool) -> bool:
	if blocked or serial == _last_game_serial:
		return false
	_last_game_serial = serial
	return maybe_show(false)


## Como máximo una oportunidad por cada tres problemas resueltos, sin contar repintados.
func problem_break(run: int, blocked: bool) -> bool:
	if blocked or run == _last_problem_run:
		return false
	_last_problem_run = run
	_completed_problems += 1
	if _completed_problems < PROBLEMS_PER_BREAK:
		return false
	_completed_problems = 0
	return maybe_show(false)


func reward_ready(kind: String) -> bool:
	return _bridge != null and bool(_bridge.call("reward_ready", kind))


func show_reward(kind: String, account: String, earned: Callable, finished: Callable) -> bool:
	return _bridge != null and bool(_bridge.call("show_reward", kind, account, earned, finished))


## Opciones de privacidad de los anuncios (Opciones → «Privacidad de los anuncios»): solo si hay plugin y Google
## dice que este jugador necesita poder cambiar su consentimiento (UE, Reino Unido, Suiza).
func privacy_required() -> bool:
	return _bridge != null and bool(_bridge.call("privacy_required"))


func show_privacy() -> void:
	if _bridge != null:
		_bridge.call("show_privacy")
