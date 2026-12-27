class_name Premium
extends RefCounted
## Lo que se paga en A Chess Way. Desde el 2 dic (decisión de Pablo) son dos productos independientes:
##   - Gratis para todos: las chapas de cada jugada (Stockfish) y el asistente. Las explicaciones («Explícamelo») y las
##     preguntas al tutor, en las 5 primeras partidas con tutor.
##   - Juego completo («juego_completo», compra única): campeonatos desde la tercera ronda, el torneo del gran hotel
##     y el rival «Experto» (Stockfish). Todo es del móvil, sin servidor: lo da Google Play (core/pagos.gd) y se
##     guarda aquí sin fecha (`full_owned`), para jugar sin conexión. `full_game()`.
##   - Tutor IA (suscripción «tutor_mensual»): un cupo de explicaciones o preguntas al mes. La verifica el servidor,
##     que lleva el cupo (worker/src/cuentas.js): la app nunca se da a sí misma el tutor. `purchased` viene del
##     servidor. `tutor()`.
##   - Recargas («explicaciones_100»): 100 más, para quien agote el cupo (o sin suscripción).
##   - Una consulta gratis al día (decisión de Pablo, 3 dic): sin suscripción, acabadas las 5 partidas de prueba queda
##     una explicación o pregunta al día en las partidas, y otra pregunta al día en el entrenamiento (desde el primer
##     día). Las cuenta el servidor («hoy» en su estado, por día UTC): a la siguiente, la app ofrece la suscripción.
##   - Premium antiguo («premium_mensual», ya no se vende): el servidor lo da como Tutor y, mientras dure, también el
##     juego completo («juego» en su estado).
##   - «Premium de prueba»: un interruptor en Opciones que solo sale en las compilaciones de depuración (el APK de
##     la CI). En el AAB de publicación no aparece y no cuenta aunque quede guardado.
##
## Se guarda aparte de los ajustes (user://premium.cfg), junto con la clave de la API de las pruebas: así la clave
## nunca viaja en el repositorio ni en el paquete de la app; solo está en el móvil de quien la pega.

const PATH := "user://premium.cfg"

## Suscripción del tutor activa (lo dice el servidor).
static var purchased := false
## Juego completo comprado en Google Play (no caduca; si Google lo devuelve, Pagos lo quita).
static var full_owned := false
## Cuenta anónima de este móvil para el servidor (cupo y compras): 32 cifras hexadecimales al azar.
static var account := ""
## Último estado que dio el servidor: {premium, quedan, extra, gratis, caduca, mes, hoy: {dia, partida, entrenamiento}}.
static var server := {}
## Sitios con consulta gratis al día (los nombres que entiende el servidor).
const PLACE_GAME := "partida"
const PLACE_TRAIN := "entrenamiento"
static var test_on := false
## Clave de la API de Claude para probar sin servidor propio. Solo en depuración (ver CoachAI.endpoint_mode).
static var test_key := ""
## El profesor durante las partidas (lo elige el jugador; hace falta premium).
static var coach_on := true
## Prueba gratis para todos (decisión de Pablo, 21 nov): las 5 primeras partidas con profesor no piden premium.
## Cuenta una partida en cuanto el profesor mira la primera jugada; esa partida sigue con profesor hasta el final.
const TRIAL_GAMES := 5
static var trial_used := 0
## Partida (run_id de la app) que ya ha gastado su turno de prueba: no vuelve a contar.
static var trial_run := -1
## Ya se avisó de que la prueba se acabó (el aviso sale una vez).
static var trial_told := false
static var _loaded := false


static func load_state() -> void:
	_loaded = true
	var cfg := ConfigFile.new()
	if cfg.load(PATH) != OK:
		_ensure_account()
		return
	purchased = bool(cfg.get_value("premium", "comprado", false))
	full_owned = bool(cfg.get_value("juego", "comprado", false))
	# Premium guardado de otra sesión: vale hasta su fecha (luego lo confirma el servidor).
	var until := int((cfg.get_value("cuenta", "estado", {}) as Dictionary).get("caduca", 0)) if cfg.get_value("cuenta", "estado", {}) is Dictionary else 0
	if purchased and until > 0 and until < int(Time.get_unix_time_from_system() * 1000.0):
		purchased = false
	test_on = bool(cfg.get_value("premium", "prueba", false))
	test_key = str(cfg.get_value("premium", "clave_prueba", ""))
	coach_on = bool(cfg.get_value("profesor", "activo", true))
	trial_used = int(cfg.get_value("profesor", "partidas_gratis", 0))
	trial_told = bool(cfg.get_value("profesor", "aviso_fin_prueba", false))
	account = str(cfg.get_value("cuenta", "id", ""))
	var st: Variant = cfg.get_value("cuenta", "estado", {})
	server = st if st is Dictionary else {}
	_ensure_account()


## La cuenta anónima (se crea la primera vez).
static func account_id() -> String:
	_ensure_account()
	return account


static func _ensure_account() -> void:
	if account.length() == 32:
		return
	account = Crypto.new().generate_random_bytes(16).hex_encode()
	save_state()


static func save_state() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("premium", "comprado", purchased)
	cfg.set_value("juego", "comprado", full_owned)
	cfg.set_value("premium", "prueba", test_on)
	cfg.set_value("premium", "clave_prueba", test_key)
	cfg.set_value("profesor", "activo", coach_on)
	cfg.set_value("profesor", "partidas_gratis", trial_used)
	cfg.set_value("profesor", "aviso_fin_prueba", trial_told)
	cfg.set_value("cuenta", "id", account)
	cfg.set_value("cuenta", "estado", server)
	cfg.save(PATH)


## Las pruebas solo valen en depuración.
static func test_allowed() -> bool:
	return OS.is_debug_build() and not Edicion.offline()


## Juego completo: campeonatos enteros, gran hotel y rival «Experto».
static func full_game() -> bool:
	# Steam: el juego se compra entero (Edicion).
	if Edicion.steam():
		return true
	if not _loaded:
		load_state()
	return full_owned or _legacy_full() or (test_on and test_allowed())


## Suscripción del tutor (o Premium antiguo) activa. En Steam no hay IA: el tutor usa los textos de la app, sin cupo.
static func tutor() -> bool:
	if Edicion.steam():
		return true
	if not _loaded:
		load_state()
	return purchased or (test_on and test_allowed())


## Las dos compras que ya suprimían el banner de espera también quitan los anuncios
## automáticos del inicio. Las recompensas que el jugador elige voluntariamente se mantienen.
static func no_auto_ads() -> bool:
	return full_game() or tutor()


## El Premium antiguo trae el juego completo mientras siga activo.
static func _legacy_full() -> bool:
	return bool(server.get("juego", false)) and int(server.get("caduca", 0)) > int(Time.get_unix_time_from_system() * 1000.0)


## Google Play dice si el juego completo está comprado (compra nueva, restaurada o devuelta).
static func set_full(on: bool) -> void:
	if not _loaded:
		load_state()
	if full_owned == on:
		return
	full_owned = on
	save_state()


## Partidas gratis con profesor que quedan.
static func trial_left() -> int:
	if not _loaded:
		load_state()
	return maxi(0, TRIAL_GAMES - trial_used)


## Las chapas (Stockfish) son para todos: el tutor puede ir en cualquier partida que lo admita.
static func coach_allowed(_run: int = -1) -> bool:
	return true


## Explicaciones y preguntas (gastan IA): premium, una partida gratis (la que ya cuenta o una que quede), recargas
## o la consulta gratis de hoy. El servidor tiene la última palabra (cupo: 402 si no hay).
static func explain_allowed(run: int = -1) -> bool:
	return tutor() or in_trial(run) or int(server.get("extra", 0)) > 0 or daily_left(PLACE_GAME)


## La partida `run` va con las explicaciones de prueba: es una de las 5 gratis, o todavía queda alguna.
static func in_trial(run: int = -1) -> bool:
	return (run >= 0 and trial_run == run) or trial_left() > 0


## Se acabó la prueba para la partida `run`: ni suscripción, ni recargas, ni partidas gratis. Queda la consulta del día.
static func trial_over(run: int = -1) -> bool:
	return not tutor() and not in_trial(run) and int(server.get("extra", 0)) <= 0


## Preguntar al tutor en el entrenamiento: premium, recargas o la consulta gratis de hoy.
static func train_ask_allowed() -> bool:
	return tutor() or int(server.get("extra", 0)) > 0 or daily_left(PLACE_TRAIN)


## El día de hoy como lo cuenta el servidor (UTC).
static func today() -> String:
	return Time.get_date_string_from_system(true)


## Queda la consulta gratis de hoy en ese sitio. Solo es «no» cuando el servidor ya ha dicho que la de hoy está
## gastada: sin noticias (o con las de otro día) se pregunta, y el servidor decide.
static func daily_left(place: String) -> bool:
	if not _loaded:
		load_state()
	var hoy: Variant = server.get("hoy")
	if not (hoy is Dictionary) or str((hoy as Dictionary).get("dia", "")) != today():
		return true
	return int((hoy as Dictionary).get(place, 0)) > 0


## Quien pregunta va con lo gratis del día: sin suscripción ni recargas (y, en una partida, sin partidas de prueba).
static func on_daily(place: String, run: int = -1) -> bool:
	if tutor() or int(server.get("extra", 0)) > 0:
		return false
	return place == PLACE_TRAIN or not in_trial(run)


## El estado que manda el servidor (tras una explicación, una compra o al abrir la app).
static func set_status(st: Dictionary) -> void:
	if not _loaded:
		load_state()
	if not st.has("premium"):
		return
	server = st
	purchased = bool(st.get("tutor", st["premium"]))
	save_state()


## La partida `run` empieza a usar el profesor: sin premium, gasta una de las gratis (una vez por partida).
## Devuelve qué partida gratis es (1…5), o 0 si no cuenta (premium, o ya no quedan).
static func use_trial(run: int) -> int:
	if tutor():
		return 0
	if trial_run == run:
		return trial_used
	if trial_left() <= 0:
		return 0
	trial_used += 1
	trial_run = run
	save_state()
	return trial_used


## Si el profesor tiene que comentar esta partida: premium (o partida gratis), elegido por el jugador, y una
## partida normal sin reloj, sin red y fuera del nivel Kids (con reloj no hay pistas, como en una partida oficial).
static func coach_applies(kids: bool, online: bool, clocked: bool, variant: String, run: int = -1) -> bool:
	return coach_allowed(run) and coach_on and not kids and not online and not clocked and variant == ""
