class_name Lichess
extends Node
## Partida contra un humano de Lichess desde el tablero de la app, con la Board API oficial
## (https://lichess.org/api#tag/Board). Prototipo (21/12/2026): cuando no hay nadie en el online
## propio, se busca rival en el lobby de Lichess.
##
## Cuenta: la normal del jugador, con OAuth 2.0 + PKCE (sin secreto de cliente ni registro de la
## app: Lichess acepta cualquier client_id y cualquier redirect_uri). En Android el navegador
## vuelve por el esquema propio de la app (com.achessway://lichess-callback, actividad
## LichessCallback en android_espera/): el retorno a http://localhost falló en un móvil real
## (21/12/2026), porque depende de alcanzar un servidor dentro de una app en segundo plano.
## Fuera de Android queda ese servidor local efímero, y en ambos casos el código se puede pegar
## a mano (submit_code). El intento pendiente (verificador/estado) se guarda solo en el
## dispositivo unos minutos para sobrevivir a que Android mate la app con el navegador abierto;
## el token también vive solo en el dispositivo (user://chessome_lichess.cfg), nunca en el
## repo ni en los registros.
## Permiso pedido: solo «board:play» (jugar partidas con la Board API).
##
## Límites de Lichess para clientes de terceros: las búsquedas abiertas (seek) son de rápidas en
## adelante (10+0 como mínimo; blitz y bullet quedan para sus apps) y durante la partida no puede
## haber ayuda de motor (la app apaga tutor y pistas en este modo, como en el online propio).
##
## Flujo: abrir el stream de eventos ANTES del seek (para no perder el gameStart), POST
## /api/board/seek manteniendo la conexión abierta (cerrarla cancela la búsqueda), stream de la
## partida (gameFull y luego gameState en NDJSON), jugadas UCI por POST, tablas y rendición por
## POST. Los relojes vienen en cada gameState (wtime/btime en ms).
## Colores: 0 blancas, 1 negras (como en Chess).

signal account_changed
signal _profile_request_finished
signal auth_completed
signal auth_failed(message: String)
signal started(color: int)
signal move_received(uci: String)
signal clock_changed
signal draw_changed
signal opponent_gone(claim_secs: int)
signal ended(reason: String, winner: int)
signal result_rating_changed(id: String)
signal failed(message: String)

const HOST := "https://lichess.org"
## Identificador de cliente para Lichess: espera un dominio del cliente no registrado.
## OJO: Lichess NO rotula la pantalla de autorización con el client_id, sino con el
## origen del redirect_uri (comprobado en móvil el 22/12/2026: con client_id
## «A Chess Way» y vuelta com.pabloprieto.chessome:// decía «Allow
## com.pabloprieto.chessome://»). La vuelta Android es com.achessway:// (dominio
## invertido de achessway.com) y la pantalla dice «Allow com.achessway://», sin el
## nombre personal. OJO: achessway:// a secas lo rechaza Lichess («exotic
## redirect_uri scheme not allowed», móvil real 22/12/2026, interna 0.1.569):
## exige notación de dominio invertido tipo com.example://.
const CLIENT_ID := "achessway.com"
const SCOPE := "board:play"
const SAVE_PATH := "user://chessome_lichess.cfg"
const CALLBACK_PORTS := [8765, 8766, 8767, 8768]
const ANDROID_REDIRECT := "com.achessway://lichess-callback"
## Esquemas anteriores: se siguen aceptando al recibir, por si una autorización
## empezada con una versión vieja vuelve tras actualizar (hasta 0.1.566 el de
## com.pabloprieto.chessome; la interna 0.1.569 usó achessway://, rechazado).
const ANDROID_REDIRECT_LEGACY := "com.pabloprieto.chessome://lichess-callback"
const ANDROID_REDIRECT_EXOTIC := "achessway://lichess-callback"
const AUTH_TIMEOUT_MS := 300000
const USER_AGENT := "A Chess Way (achessway.com)"

## idle, auth, seeking, playing, ended
var phase := "idle"
var username := ""
var rival_name := ""
var rival_rating := 0
var my_rating := 0
var rival_provisional := false
var my_provisional := false
var game_id := ""
## Recibo oficial de esta partida, nunca calculado con el perfil ni con el ELO propio.
var result_rating := {}
var result_rating_state := "pending"
var _stream_outcome := {}
var my_color := -1
var rated := true
var clock := [10, 0]
## Oferta de tablas vigente de cada bando (wdraw/bdraw del último gameState).
var draw_offer := [false, false]
## Segundos para reclamar victoria si el rival se fue (−1: no se puede o no se ha ido).
var claim_secs := -1

var _profile_loading := false
var _profile_owner := ""
var _profile_cache := {}
var _profile_until := 0
var _profile_retry_at := 0

var _token := ""
var _expires_at := 0.0
var _verifier := ""
var _state := ""
var _redirect := ""
var _auth_server: TCPServer = null
var _auth_peer: StreamPeerTCP = null
var _auth_buf := ""
var _auth_since := 0
var _rng := RandomNumberGenerator.new()
var _gen := 0
## Jugadas ya aplicadas en el tablero (las mías cuentan al jugarlas; el eco del stream no se repite).
var _applied := 0
var _moves: Array = []
var _left := [600000.0, 600000.0]
var _left_at := 0
var _status := ""
var _started_sent := false
var _ended_sent := false
## Streams NDJSON en marcha: clave → {client, state, path, buf, wait}. state: 0 parado (espera
## para reconectar), 1 conectando, 2 pidiendo, 3 recibiendo.
var _streams := {}
var _seek_client: HTTPClient = null
var _seek_state := 0
var _seek_body := ""


func _ready() -> void:
	_rng.randomize()
	var cfg := ConfigFile.new()
	if cfg.load(SAVE_PATH) == OK:
		_token = str(cfg.get_value("cuenta", "token", ""))
		username = str(cfg.get_value("cuenta", "usuario", ""))
		_expires_at = float(cfg.get_value("cuenta", "caduca", 0.0))
		if _token != "" and _expires_at > 0.0 and _expires_at < Time.get_unix_time_from_system():
			_token = ""
			username = ""
		_verifier = str(cfg.get_value("pendiente", "verificador", ""))
		_state = str(cfg.get_value("pendiente", "estado", ""))
		_redirect = str(cfg.get_value("pendiente", "vuelta", ""))
		_auth_since = int(cfg.get_value("pendiente", "desde", 0))
		if _verifier != "" and _state != "" and _redirect != "" \
				and Time.get_unix_time_from_system() - float(_auth_since) < AUTH_TIMEOUT_MS / 1000.0:
			phase = "auth"
		else:
			_clear_pending()


func connected() -> bool:
	return _token != "" and username != ""


## Solo para verificar la cuenta vinculada al inicializar el ELO en nuestro servidor.
## El Worker usa el token con /api/account y lo descarta; no se guardan las credenciales allí.
func rating_seed_token() -> String:
	return _token if connected() else ""


## Puntuaciones oficiales de ajedrez estándar; no se mezclan ni se inventan categorías.
const PROFILE_PERFS := ["ultraBullet", "bullet", "blitz", "rapid", "classical", "correspondence"]


static func parse_profile_ratings(account: Variant) -> Dictionary:
	if not account is Dictionary or not account.get("perfs") is Dictionary:
		return {}
	var out := {}
	for key: String in PROFILE_PERFS:
		var perf: Variant = account["perfs"].get(key)
		if not perf is Dictionary:
			continue
		var value: Variant = perf.get("rating")
		if not (value is int or value is float) or not is_finite(float(value)) or float(value) <= 0 or float(value) != floor(float(value)):
			continue
		out[key] = {"r": int(value), "provisional": perf.get("prov", false) == true}
	return out


## Consulta de solo lectura con el token de la cuenta vinculada. Si se desconecta o cambia
## mientras la petición está en curso, no se muestran datos de la cuenta anterior.
func profile_ratings() -> Dictionary:
	if not connected():
		return {}
	var account_token := _token
	var account_name := username
	# Una sola consulta de perfil a la vez; una breve caché evita peticiones al navegar.
	while _profile_loading:
		await _profile_request_finished
	if not connected() or _token != account_token or username != account_name:
		return {}
	var now := Time.get_ticks_msec()
	if now < _profile_retry_at:
		return {}
	if _profile_owner == account_name and now < _profile_until:
		return _profile_cache.duplicate(true)
	_profile_loading = true
	var result := await _http(HTTPClient.METHOD_GET, HOST + "/api/account", account_token, "", "")
	var current := connected() and _token == account_token and username == account_name
	var code := int(result["code"])
	var ratings := {}
	if code == 429:
		_profile_retry_at = Time.get_ticks_msec() + 60000
	if current and code == 200:
		var data: Variant = JSON.parse_string(str(result["body"]))
		if data is Dictionary and str(data.get("username", "")).nocasecmp_to(account_name) == 0:
			ratings = parse_profile_ratings(data)
	if current:
		_profile_owner = account_name
		_profile_cache = ratings
		_profile_until = Time.get_ticks_msec() + (5000 if ratings.is_empty() else 20000)
	_profile_loading = false
	_profile_request_finished.emit()
	return ratings.duplicate(true)


func _clear_profile_cache() -> void:
	_profile_owner = ""
	_profile_cache = {}
	_profile_until = 0


# ---------------------------------------------------------------- funciones puras (con prueba)

## Verificador PKCE: 64 caracteres del alfabeto sin reservar (RFC 7636: 43–128).
static func make_verifier(rng: RandomNumberGenerator) -> String:
	var chars := "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~"
	var out := ""
	for i in 64:
		out += chars[rng.randi_range(0, chars.length() - 1)]
	return out


## Reto PKCE S256: base64url(SHA-256(verificador)), sin relleno.
static func pkce_challenge(verifier: String) -> String:
	var ctx := HashingContext.new()
	ctx.start(HashingContext.HASH_SHA256)
	ctx.update(verifier.to_utf8_buffer())
	return Marshalls.raw_to_base64(ctx.finish()).replace("+", "-").replace("/", "_").trim_suffix("=")


static func auth_url(redirect: String, challenge: String, state: String) -> String:
	return HOST + "/oauth?response_type=code&client_id=" + CLIENT_ID.uri_encode() \
		+ "&redirect_uri=" + redirect.uri_encode() + "&scope=" + SCOPE.uri_encode() \
		+ "&code_challenge_method=S256&code_challenge=" + challenge.uri_encode() \
		+ "&state=" + state.uri_encode()


## Parámetros de una URL de vuelta («http://localhost:8765/callback?code=…&state=…») o de una
## petición HTTP («GET /callback?code=… HTTP/1.1»). {} si no hay «?».
static func parse_query(text: String) -> Dictionary:
	var q := text.find("?")
	if q < 0:
		return {}
	var rest := text.substr(q + 1)
	var end := rest.find(" ")
	if end >= 0:
		rest = rest.substr(0, end)
	var out := {}
	for pair in rest.split("&"):
		var eq := pair.find("=")
		if eq > 0:
			out[pair.substr(0, eq).uri_decode()] = pair.substr(eq + 1).uri_decode()
	return out


## ¿Es la vuelta OAuth de la app (esquema propio) y no cualquier enlace?
static func is_app_callback(uri: String) -> bool:
	for base in [ANDROID_REDIRECT, ANDROID_REDIRECT_LEGACY, ANDROID_REDIRECT_EXOTIC]:
		if uri.begins_with(base + "?") or uri == base:
			return true
	return false


## Página que sirve la vuelta local (fuera de Android): enseña el código grande con botón de
## copiar, en vez de dar la cuenta por conectada antes de canjearlo. El código se escapa.
static func callback_page(code: String) -> String:
	var safe := code.xml_escape()
	return "<!doctype html><html lang=\"es\"><meta charset=\"utf-8\">" \
		+ "<meta name=\"viewport\" content=\"width=device-width,initial-scale=1\">" \
		+ "<title>A Chess Way</title><body style=\"font-family:sans-serif;text-align:center;padding:2em\">" \
		+ "<h2>Vuelve a A Chess Way</h2>" \
		+ "<p>Si la app no se conecta sola, copia este código y pégalo en la app:</p>" \
		+ "<p id=\"codigo\" style=\"font-size:1.4em;word-break:break-all\"><b>" + safe + "</b></p>" \
		+ "<button style=\"font-size:1.1em;padding:.6em 1.2em\" " \
		+ "onclick=\"navigator.clipboard.writeText(document.getElementById('codigo').innerText)\">" \
		+ "Copiar el código</button></body></html>"


## Trocea un stream NDJSON: devuelve {lines: [objetos], buffer: resto sin terminar}. Las líneas
## vacías son el «keep alive» de Lichess (cada 7 s) y se saltan.
static func ndjson_push(buffer: String, text: String) -> Dictionary:
	var buf := buffer + text
	var lines: Array = []
	var nl := buf.find("\n")
	while nl >= 0:
		var line := buf.substr(0, nl).strip_edges()
		buf = buf.substr(nl + 1)
		if line != "":
			var parsed: Variant = JSON.parse_string(line)
			if parsed is Dictionary:
				lines.append(parsed)
		nl = buf.find("\n")
	return {"lines": lines, "buffer": buf}


## Cuerpo del seek (formulario). Solo rápidas en adelante: menos de 10 minutos no vale en la
## Board API para búsquedas abiertas, así que se corrige a 10+0.
static func seek_body(minutes: int, increment: int, rated_game: bool) -> String:
	var mins := maxi(minutes, 10)
	var inc := clampi(increment, 0, 60)
	return "rated=%s&time=%d&increment=%d&color=random&variant=standard" % [
		"true" if rated_game else "false", mins, inc]


## Estado de una partida a partir de un gameFull o un gameState, para `me` (mi usuario):
## {moves, left [ms blancas, ms negras], status, winner (−1 tablas/sin ganador, 0, 1),
##  draw [oferta blancas, oferta negras], my_color, rival, rival_rating, clock [min, inc], rated}.
## En gameState faltan los jugadores: my_color/rival quedan a −1/"" y los pone quien llama.
static func parse_state(ev: Dictionary, me: String) -> Dictionary:
	var st: Dictionary = ev.get("state", ev) if str(ev.get("type", "")) == "gameFull" else ev
	var moves_text := str(st.get("moves", "")).strip_edges()
	var moves: Array = [] if moves_text == "" else Array(moves_text.split(" "))
	var winner := -1
	match str(st.get("winner", "")):
		"white":
			winner = 0
		"black":
			winner = 1
	var out := {
		"moves": moves,
		"left": [float(st.get("wtime", 0)), float(st.get("btime", 0))],
		"status": str(st.get("status", "")),
		"winner": winner,
		"draw": [bool(st.get("wdraw", false)), bool(st.get("bdraw", false))],
		"my_color": -1,
		"rival": "",
		"rival_rating": 0,
		"my_rating": 0,
		"rival_provisional": false,
		"my_provisional": false,
		"clock": [],
		"rated": bool(ev.get("rated", false)),
	}
	if str(ev.get("type", "")) == "gameFull":
		var white: Dictionary = ev.get("white", {})
		var black: Dictionary = ev.get("black", {})
		if str(white.get("id", "")).to_lower() == me.to_lower():
			out["my_color"] = 0
			out["rival"] = str(black.get("name", ""))
			out["rival_rating"] = int(black.get("rating", 0))
			out["my_rating"] = int(white.get("rating", 0))
			out["rival_provisional"] = bool(black.get("provisional", false))
			out["my_provisional"] = bool(white.get("provisional", false))
		elif str(black.get("id", "")).to_lower() == me.to_lower():
			out["my_color"] = 1
			out["rival"] = str(white.get("name", ""))
			out["rival_rating"] = int(white.get("rating", 0))
			out["my_rating"] = int(black.get("rating", 0))
			out["rival_provisional"] = bool(white.get("provisional", false))
			out["my_provisional"] = bool(black.get("provisional", false))
		var clk: Dictionary = ev.get("clock", {})
		if not clk.is_empty():
			out["clock"] = [int(round(float(clk.get("initial", 600000)) / 60000.0)),
				int(round(float(clk.get("increment", 0)) / 1000.0))]
	return out


## Resultado del servidor: sin ganador en el stream no significa necesariamente tablas.
## En el export final, outoftime sin winner sí representa tablas (mate imposible).
static func parse_result_outcome(data: Variant, id: String) -> Dictionary:
	if not data is Dictionary or id.is_empty() or str(data.get("id", "")) != id:
		return {}
	var status := str(data.get("status", ""))
	if not is_over(status):
		return {}
	var winner: Variant = data.get("winner")
	if status in ["aborted", "noStart"]:
		return {"reason": status, "winner": -1} if winner == null else {}
	if status in ["draw", "stalemate"]:
		return {"reason": status, "winner": -1} if winner == null else {}
	if winner == "white" or winner == "black":
		return {"reason": status, "winner": 0 if winner == "white" else 1}
	if winner == null and status in ["timeout", "outoftime"]:
		return {"reason": status, "winner": -1}
	return {}


## El stream es una segunda fuente oficial solo si el resultado es inequívoco.
static func stream_result_outcome(status: String, winner: int) -> Dictionary:
	if not is_over(status):
		return {}
	if status in ["aborted", "noStart", "draw", "stalemate"]:
		return {"reason": status, "winner": -1} if winner == -1 else {}
	if winner in [0, 1]:
		return {"reason": status, "winner": winner}
	return {}


## El export JSON de una partida terminada contiene el rating ANTERIOR y ratingDiff
## de cada color. Cero es un cambio válido; un campo ausente nunca equivale a cero.
static func parse_result_rating(data: Variant, id: String, color: int) -> Dictionary:
	if not data is Dictionary or str(data.get("id", "")) != id or id.is_empty() or color not in [0, 1]:
		return {}
	var status := str(data.get("status", ""))
	if not is_over(status) or status in ["aborted", "noStart"] or data.get("rated") != true:
		return {}
	var players: Variant = data.get("players")
	if not players is Dictionary:
		return {}
	var out := {}
	for i in 2:
		var player: Variant = players.get("white" if i == 0 else "black")
		if not player is Dictionary:
			continue
		var previous: Variant = player.get("rating")
		var delta: Variant = player.get("ratingDiff")
		if not _integer_number(previous) or not _integer_number(delta):
			continue
		if int(previous) <= 0 or int(previous) + int(delta) <= 0:
			continue
		out["mine" if i == color else "rival"] = {"before": int(previous), "after": int(previous) + int(delta), "delta": int(delta)}
	return out


static func _integer_number(value: Variant) -> bool:
	return (value is int or value is float) and is_finite(float(value)) and float(value) == floor(float(value)) and absf(float(value)) < 1000000.0


## ¿La partida ha terminado? Lichess: created/started = en curso; el resto, fin
## (mate, resign, stalemate, timeout, draw, outoftime, cheat, noStart, unknownFinish, aborted…).
static func is_over(status: String) -> bool:
	return status != "" and status != "created" and status != "started"


## Relojes ahora: a quien le toca se le descuenta lo pasado desde el último gameState.
static func clock_left(left: Array, moves_count: int, at_ms: int, now_ms: int, over: bool) -> Array:
	var out := [maxf(0.0, float(left[0])), maxf(0.0, float(left[1]))]
	if not over and now_ms > at_ms:
		var side := moves_count % 2
		out[side] = maxf(0.0, float(out[side]) - float(now_ms - at_ms))
	return out


# ---------------------------------------------------------------- cuenta (OAuth PKCE)

## Abre el navegador en Lichess para autorizar. La vuelta llega al servidor local; si el móvil
## mata la app mientras tanto, el código se puede pegar con submit_code al volver a intentarlo
## (el verificador vive solo en memoria: hay que empezar de nuevo).
func connect_account() -> void:
	if phase == "auth":
		return
	_stop_auth_server()
	_verifier = make_verifier(_rng)
	_state = make_verifier(_rng).left(24)
	_auth_since = int(Time.get_unix_time_from_system())
	if _android_bridge() != null:
		# Android: esquema propio de la app; el navegador reabre A Chess Way con el código y la
		# actividad de vuelta lo deja guardado para recogerlo aquí (ver _poll_app_callback).
		_redirect = ANDROID_REDIRECT
		_android_bridge().call("lichessCallbackClear")
	else:
		_auth_server = TCPServer.new()
		var port := 0
		for p in CALLBACK_PORTS:
			if _auth_server.listen(p, "127.0.0.1") == OK:
				port = p
				break
		if port == 0:
			_auth_server = null
			_clear_pending()
			auth_failed.emit("No se pudo abrir el puerto local para la vuelta de Lichess.")
			return
		_redirect = "http://localhost:%d/callback" % port
	_save_pending()
	phase = "auth"
	OS.shell_open(auth_url(_redirect, pkce_challenge(_verifier), _state))


## En Android con el complemento presente, la vuelta es por el esquema propio de la app.
## OJO: no comprobar bridge.has_method("lichessCallback"): los métodos @UsedByGodot se
## resuelven al llamar y has_method no los enumera (ver demo.gd), así que esa comprobación
## daba siempre falso en el móvil y la 0.1.555 seguía abriendo Lichess con vuelta a
## http://localhost. El Java va en el mismo APK que este script: si está el complemento,
## tiene lichessCallback.
static func use_app_redirect(os_name: String, has_bridge: bool) -> bool:
	return os_name == "Android" and has_bridge


func _android_bridge() -> Object:
	if use_app_redirect(OS.get_name(), Engine.has_singleton("EsperaOnline")):
		return Engine.get_singleton("EsperaOnline")
	return null


func _save_pending() -> void:
	var cfg := ConfigFile.new()
	cfg.load(SAVE_PATH)
	cfg.set_value("pendiente", "verificador", _verifier)
	cfg.set_value("pendiente", "estado", _state)
	cfg.set_value("pendiente", "vuelta", _redirect)
	cfg.set_value("pendiente", "desde", _auth_since)
	cfg.save(SAVE_PATH)


func _clear_pending() -> void:
	_verifier = ""
	_state = ""
	_redirect = ""
	var cfg := ConfigFile.new()
	if cfg.load(SAVE_PATH) == OK and cfg.has_section("pendiente"):
		cfg.erase_section("pendiente")
		cfg.save(SAVE_PATH)


## Vuelta por el esquema de la app: la actividad Android guardó la URI entera; se consume una
## sola vez y se canjea el código si el estado cuadra con el intento pendiente.
func _poll_app_callback() -> void:
	if phase != "auth" or _redirect != ANDROID_REDIRECT:
		return
	var bridge := _android_bridge()
	if bridge == null:
		return
	var uri := str(bridge.call("lichessCallback"))
	if uri == "":
		return
	if not is_app_callback(uri):
		return
	_handle_callback_params(parse_query(uri))


func _handle_callback_params(params: Dictionary) -> void:
	_stop_auth_server()
	if str(params.get("state", "")) != _state:
		phase = "idle"
		_clear_pending()
		auth_failed.emit("La vuelta de Lichess no cuadraba. Inténtalo otra vez.")
		return
	if params.has("error"):
		phase = "idle"
		_clear_pending()
		auth_failed.emit("No se autorizó el acceso a Lichess.")
		return
	_exchange(str(params.get("code", "")))


## Código pegado a mano (la vuelta automática no llegó): vale el de la URL del navegador.
func submit_code(code: String) -> void:
	var clean := code.strip_edges()
	# Si pega la URL entera, se saca el código de ella.
	if clean.contains("code="):
		var params := parse_query(clean)
		if params.has("state") and str(params.get("state", "")) != _state:
			auth_failed.emit("Ese código no es de este intento. Vuelve a pulsar «Conectar Lichess».")
			return
		clean = str(params.get("code", ""))
	if clean == "" or _verifier == "":
		auth_failed.emit("Ese código no vale. Vuelve a pulsar «Conectar Lichess».")
		return
	_exchange(clean)


func cancel_auth() -> void:
	if phase == "auth":
		phase = "idle"
	_clear_pending()
	_stop_auth_server()


func disconnect_account() -> void:
	_clear_profile_cache()
	var old := _token
	_token = ""
	username = ""
	_expires_at = 0.0
	var cfg := ConfigFile.new()
	cfg.save(SAVE_PATH)
	account_changed.emit()
	if old != "":
		# Revocar en Lichess, sin esperar: si falla, el token caduca solo y ya no está en el móvil.
		_http(HTTPClient.METHOD_DELETE, HOST + "/api/token", old, "", "")


func _stop_auth_server() -> void:
	if _auth_peer != null:
		_auth_peer.disconnect_from_host()
		_auth_peer = null
	if _auth_server != null:
		_auth_server.stop()
		_auth_server = null
	_auth_buf = ""


func _auth_tick() -> void:
	if phase != "auth":
		return
	if Time.get_unix_time_from_system() - float(_auth_since) > AUTH_TIMEOUT_MS / 1000.0:
		phase = "idle"
		_clear_pending()
		_stop_auth_server()
		auth_failed.emit("Lichess no contestó a tiempo. Inténtalo otra vez.")
		return
	_poll_app_callback()
	if phase != "auth" or _auth_server == null:
		return
	if _auth_peer == null and _auth_server.is_connection_available():
		_auth_peer = _auth_server.take_connection()
		_auth_buf = ""
	if _auth_peer == null:
		return
	_auth_peer.poll()
	if _auth_peer.get_status() != StreamPeerTCP.STATUS_CONNECTED:
		_auth_peer = null
		return
	var avail := _auth_peer.get_available_bytes()
	if avail <= 0:
		return
	var data := _auth_peer.get_data(mini(avail, 8192))
	if int(data[0]) != OK:
		return
	_auth_buf += (data[1] as PackedByteArray).get_string_from_utf8()
	if not _auth_buf.contains("\r\n\r\n") and not _auth_buf.contains("\n\n"):
		return
	var params := parse_query(_auth_buf.split("\n")[0])
	var page := callback_page(str(params.get("code", "")))
	var resp := "HTTP/1.1 200 OK\r\nContent-Type: text/html; charset=utf-8\r\nContent-Length: %d\r\nConnection: close\r\n\r\n%s" % [page.to_utf8_buffer().size(), page]
	_auth_peer.put_data(resp.to_utf8_buffer())
	_handle_callback_params(params)


func _exchange(code: String) -> void:
	if code == "":
		phase = "idle"
		auth_failed.emit("Lichess no devolvió ningún código.")
		return
	phase = "auth"
	_stop_auth_server()
	var body := "grant_type=authorization_code&code=" + code.uri_encode() \
		+ "&code_verifier=" + _verifier.uri_encode() \
		+ "&redirect_uri=" + _redirect.uri_encode() + "&client_id=" + CLIENT_ID.uri_encode()
	var r := await _http(HTTPClient.METHOD_POST, HOST + "/api/token", "",
		"application/x-www-form-urlencoded", body)
	_clear_pending()
	if int(r["code"]) != 200:
		phase = "idle"
		auth_failed.emit("Lichess rechazó el código (¿caducado?). Inténtalo otra vez.")
		return
	var j: Variant = JSON.parse_string(str(r["body"]))
	if not (j is Dictionary) or str((j as Dictionary).get("access_token", "")) == "":
		phase = "idle"
		auth_failed.emit("Lichess no devolvió el acceso. Inténtalo otra vez.")
		return
	_clear_profile_cache()
	_token = str((j as Dictionary)["access_token"])
	_expires_at = Time.get_unix_time_from_system() + float((j as Dictionary).get("expires_in", 0))
	var me := await _http(HTTPClient.METHOD_GET, HOST + "/api/account", _token, "", "")
	var mj: Variant = JSON.parse_string(str(me["body"]))
	username = str((mj as Dictionary).get("username", "")) if mj is Dictionary else ""
	phase = "idle"
	if username == "":
		_token = ""
		auth_failed.emit("No se pudo leer tu cuenta de Lichess. Inténtalo otra vez.")
		return
	var cfg := ConfigFile.new()
	cfg.set_value("cuenta", "token", _token)
	cfg.set_value("cuenta", "usuario", username)
	cfg.set_value("cuenta", "caduca", _expires_at)
	cfg.save(SAVE_PATH)
	account_changed.emit()
	auth_completed.emit()


# ---------------------------------------------------------------- buscar y jugar

## Busca partida 10+0 / 10+5 (rápidas: lo mínimo que Lichess deja buscar desde fuera).
func seek(minutes: int, increment: int, rated_game: bool) -> void:
	if not connected() or phase in ["seeking", "playing", "auth"]:
		return
	_gen += 1
	phase = "seeking"
	rated = rated_game
	clock = [maxi(minutes, 10), clampi(increment, 0, 60)]
	game_id = ""
	result_rating = {}
	result_rating_state = "pending"
	_stream_outcome = {}
	_started_sent = false
	_ended_sent = false
	_applied = 0
	_moves = []
	claim_secs = -1
	draw_offer = [false, false]
	# Primero el stream de eventos: si el seek encuentra rival al instante, el gameStart no se pierde.
	_open_stream("event", "/api/stream/event")
	_seek_body = seek_body(minutes, increment, rated_game)
	_seek_state = 0
	_seek_client = null


func cancel_seek() -> void:
	if phase != "seeking":
		return
	_gen += 1
	phase = "idle"
	_close_seek()
	_close_stream("event")


## Jugada propia (el tablero ya la ha hecho): va a Lichess tal cual, sin pulsar reloj.
func play(uci: String) -> void:
	if phase != "playing" or game_id == "":
		return
	_applied += 1
	_moves.append(uci)
	var gen := _gen
	var r := await _http(HTTPClient.METHOD_POST,
		"%s/api/board/game/%s/move/%s" % [HOST, game_id, uci], _token, "", "")
	if gen != _gen or phase != "playing":
		return
	if int(r["code"]) != 200:
		# Un reintento: si la jugada ya entró, Lichess contesta error y el stream manda.
		r = await _http(HTTPClient.METHOD_POST,
			"%s/api/board/game/%s/move/%s" % [HOST, game_id, uci], _token, "", "")
	if gen == _gen and phase == "playing" and int(r["code"]) != 200 and _moves.size() == _applied:
		failed.emit("Lichess no aceptó la jugada. Revisa tu conexión; la partida sigue en Lichess.")


func resign() -> void:
	if phase != "playing" or game_id == "":
		return
	var gen := _gen
	var reply := await _http(HTTPClient.METHOD_POST, "%s/api/board/game/%s/resign" % [HOST, game_id], _token, "", "")
	if gen == _gen and phase == "playing" and int(reply["code"]) != 200:
		failed.emit("Lichess no ha confirmado la rendición. Revisa tu conexión.")


## Ofrecer tablas, o aceptar las del rival (el mismo endpoint: draw/yes).
func offer_draw() -> void:
	if phase != "playing" or game_id == "":
		return
	_http(HTTPClient.METHOD_POST, "%s/api/board/game/%s/draw/yes" % [HOST, game_id], _token, "", "")


func decline_draw() -> void:
	if phase != "playing" or game_id == "":
		return
	_http(HTTPClient.METHOD_POST, "%s/api/board/game/%s/draw/no" % [HOST, game_id], _token, "", "")


func claim_victory() -> void:
	if phase != "playing" or game_id == "":
		return
	_http(HTTPClient.METHOD_POST, "%s/api/board/game/%s/claim-victory" % [HOST, game_id], _token, "", "")


## Salir de la partida en la app (no la abandona en Lichess: sigue viva allí y el reloj corre).
func leave() -> void:
	_gen += 1
	phase = "idle"
	_close_seek()
	_close_stream("event")
	_close_stream("game")
	game_id = ""
	result_rating = {}
	result_rating_state = "pending"
	_stream_outcome = {}


func clock_now() -> Dictionary:
	var over := is_over(_status)
	return {"left": clock_left(_left, _moves.size(), _left_at, Time.get_ticks_msec(), over),
		"side": _moves.size() % 2}


func _on_event(ev: Dictionary) -> void:
	match str(ev.get("type", "")):
		"gameStart":
			var g: Dictionary = ev.get("game", {})
			var id := str(g.get("id", ""))
			if id == "" or (phase != "seeking" and phase != "playing"):
				return
			if game_id == id:
				return
			game_id = id
			phase = "playing"
			_close_seek()
			_open_stream("game", "/api/board/game/stream/" + id)
		"gameFinish":
			# El fin con detalle (motivo y ganador) llega por el stream de la partida.
			pass


func _on_game(ev: Dictionary) -> void:
	var kind := str(ev.get("type", ""))
	if kind == "opponentGone":
		claim_secs = int(ev.get("claimWinInSeconds", -1)) if bool(ev.get("gone", false)) else -1
		opponent_gone.emit(claim_secs)
		return
	if kind != "gameFull" and kind != "gameState":
		return
	var st := parse_state(ev, username)
	if kind == "gameFull":
		if int(st["my_color"]) >= 0:
			my_color = int(st["my_color"])
		rival_name = str(st["rival"])
		rival_rating = int(st["rival_rating"])
		my_rating = int(st["my_rating"])
		rival_provisional = bool(st["rival_provisional"])
		my_provisional = bool(st["my_provisional"])
		if not (st["clock"] as Array).is_empty():
			clock = st["clock"]
		rated = bool(st["rated"])
		if not _started_sent:
			_started_sent = true
			started.emit(my_color)
	var moves: Array = st["moves"]
	_left = st["left"]
	_left_at = Time.get_ticks_msec()
	_status = str(st["status"])
	var new_draw: Array = st["draw"]
	if new_draw != draw_offer:
		draw_offer = new_draw
		draw_changed.emit()
	# Jugadas nuevas: las mías ya están en el tablero (eco); las del rival se enseñan en orden.
	while _applied < moves.size():
		var uci := str(moves[_applied])
		var mover := _applied % 2
		_applied += 1
		if _moves.size() < _applied:
			_moves.append(uci)
		if mover != my_color and not _ended_sent:
			move_received.emit(uci)
	_moves = moves.duplicate()
	clock_changed.emit()
	if is_over(_status) and not _ended_sent:
		_ended_sent = true
		phase = "ended"
		_close_stream("game")
		_close_stream("event")
		_clear_profile_cache()
		var finished_id := game_id
		var finished_gen := _gen
		result_rating_state = "pending" if rated and _status not in ["aborted", "noStart"] else "unrated"
		_stream_outcome = stream_result_outcome(_status, int(st["winner"]))
		if _status in ["aborted", "noStart"]:
			ended.emit(_status, -1)
			return
		# Detener el tablero sin guardar ni anunciar un resultado aún no contrastado.
		ended.emit("pending", -2)
		if finished_gen == _gen and finished_id == game_id:
			_fetch_result_rating(finished_id, finished_gen)


## Se consulta la partida exacta, también en amistosas. Resultado y rating se
## contrastan con el export final; los del perfil y el reloj local no son recibos.
func _fetch_result_rating(id: String, gen: int) -> void:
	if id.is_empty() or gen != _gen or id != game_id or phase != "ended":
		return
	var color := my_color
	var outcome := {}
	for attempt in 3:
		if attempt > 0:
			await get_tree().create_timer(2.0 * attempt).timeout
		if gen != _gen or id != game_id or phase != "ended":
			return
		var reply := await _http(HTTPClient.METHOD_GET, HOST + "/game/export/" + id.uri_encode() + "?moves=false&clocks=false", _token, "", "")
		if gen != _gen or id != game_id or phase != "ended":
			return
		var code := int(reply["code"])
		if code == 200:
			var data: Variant = JSON.parse_string(str(reply["body"]))
			var confirmed := parse_result_outcome(data, id)
			if not confirmed.is_empty():
				if confirmed != outcome:
					result_rating = {}
				outcome = confirmed
				if data.get("rated") == false or outcome.reason in ["aborted", "noStart"]:
					result_rating_state = "unrated"
					break
				var receipt := parse_result_rating(data, id, color)
				result_rating.merge(receipt, true)
				if result_rating.has("mine") and result_rating.has("rival"):
					result_rating_state = "rated"
					break
		if code == 429:
			_profile_retry_at = Time.get_ticks_msec() + 60000
		if code == 429 or code in [401, 403]:
			# No insistir si el servicio pide limitar las consultas.
			break
	if result_rating_state == "pending":
		result_rating_state = "unavailable"
	_clear_profile_cache()
	if outcome.is_empty():
		outcome = _stream_outcome
	if outcome.is_empty():
		ended.emit("unavailable", -2)
	else:
		ended.emit(str(outcome.reason), int(outcome.winner))
	if gen == _gen and id == game_id:
		result_rating_changed.emit(id)


# ---------------------------------------------------------------- red: peticiones y streams

func _http(method: HTTPClient.Method, url: String, token: String, content_type: String, body: String) -> Dictionary:
	var req := HTTPRequest.new()
	req.timeout = 20.0
	add_child(req)
	var headers := PackedStringArray(["User-Agent: " + USER_AGENT, "Accept: application/json"])
	if token != "":
		headers.append("Authorization: Bearer " + token)
	if content_type != "":
		headers.append("Content-Type: " + content_type)
	if req.request(url, headers, method, body) != OK:
		req.queue_free()
		return {"code": 0, "body": ""}
	var r: Array = await req.request_completed
	req.queue_free()
	return {"code": int(r[1]), "body": (r[3] as PackedByteArray).get_string_from_utf8()}


func _open_stream(key: String, path: String) -> void:
	_close_stream(key)
	_streams[key] = {"client": null, "state": 0, "path": path, "buf": "", "wait": 0.0}


func _close_stream(key: String) -> void:
	if _streams.has(key):
		var s: Dictionary = _streams[key]
		if s["client"] != null:
			(s["client"] as HTTPClient).close()
		_streams.erase(key)


func _close_seek() -> void:
	if _seek_client != null:
		_seek_client.close()
		_seek_client = null
	_seek_state = 0


func _process(delta: float) -> void:
	_auth_tick()
	for key in _streams.keys():
		_stream_tick(str(key), delta)
	_seek_tick()


func _stream_tick(key: String, delta: float) -> void:
	if not _streams.has(key):
		return
	var s: Dictionary = _streams[key]
	if int(s["state"]) == 0:
		s["wait"] = float(s["wait"]) - delta
		if float(s["wait"]) > 0.0:
			return
		var client := HTTPClient.new()
		if client.connect_to_host(HOST) != OK:
			s["wait"] = 2.0
			return
		s["client"] = client
		s["state"] = 1
		s["buf"] = ""
		return
	var client: HTTPClient = s["client"]
	client.poll()
	match client.get_status():
		HTTPClient.STATUS_CONNECTED:
			if int(s["state"]) == 1:
				var headers := PackedStringArray(["User-Agent: " + USER_AGENT,
					"Accept: application/x-ndjson", "Authorization: Bearer " + _token])
				if client.request(HTTPClient.METHOD_GET, str(s["path"]), headers) != OK:
					_stream_fail(key)
					return
				s["state"] = 2
			else:
				_stream_fail(key)
		HTTPClient.STATUS_BODY:
			if int(s["state"]) == 2:
				var code := client.get_response_code()
				if code != 200:
					_stream_fail(key)
					if code == 401 and phase in ["seeking", "playing"]:
						phase = "idle"
						failed.emit("Tu acceso a Lichess ya no vale. Vuelve a conectar la cuenta.")
					return
				s["state"] = 3
				if key == "event" and phase == "seeking" and _seek_state == 0:
					# Eventos abiertos: ya se puede buscar sin perder el gameStart.
					_seek_state = 1
			var guard := 0
			while guard < 20:
				guard += 1
				var chunk := client.read_response_body_chunk()
				if chunk.is_empty():
					break
				var res := ndjson_push(str(s["buf"]), chunk.get_string_from_utf8())
				s["buf"] = str(res["buffer"])
				for evv in res["lines"]:
					if key == "event":
						_on_event(evv)
					else:
						_on_game(evv)
					if not _streams.has(key):
						return
		HTTPClient.STATUS_DISCONNECTED, HTTPClient.STATUS_CANT_CONNECT, \
		HTTPClient.STATUS_CANT_RESOLVE, HTTPClient.STATUS_CONNECTION_ERROR, \
		HTTPClient.STATUS_TLS_HANDSHAKE_ERROR:
			_stream_fail(key)


func _stream_fail(key: String) -> void:
	if not _streams.has(key):
		return
	var s: Dictionary = _streams[key]
	if s["client"] != null:
		(s["client"] as HTTPClient).close()
	s["client"] = null
	s["state"] = 0
	s["wait"] = 2.0
	s["buf"] = ""


## El seek es una petición que se queda abierta: mientras vive, la búsqueda está en el lobby;
## cerrarla la cancela. Solo se abre cuando el stream de eventos ya recibe (ver _stream_tick).
func _seek_tick() -> void:
	if phase != "seeking":
		return
	if _seek_state == 1:
		_seek_client = HTTPClient.new()
		if _seek_client.connect_to_host(HOST) != OK:
			_seek_state = 0
			return
		_seek_state = 2
		return
	if _seek_state < 2 or _seek_client == null:
		return
	_seek_client.poll()
	match _seek_client.get_status():
		HTTPClient.STATUS_CONNECTED:
			if _seek_state == 2:
				var headers := PackedStringArray(["User-Agent: " + USER_AGENT,
					"Content-Type: application/x-www-form-urlencoded",
					"Authorization: Bearer " + _token])
				if _seek_client.request(HTTPClient.METHOD_POST, "/api/board/seek", headers, _seek_body) != OK:
					_seek_failed()
					return
				_seek_state = 3
			elif _seek_state == 3:
				# Conectado tras pedir: la respuesta aún no llega; se sigue esperando.
				pass
		HTTPClient.STATUS_BODY:
			if _seek_state == 3:
				var code := _seek_client.get_response_code()
				if code != 200:
					_seek_failed()
					return
				_seek_state = 4
			while true:
				var chunk := _seek_client.read_response_body_chunk()
				if chunk.is_empty():
					break
		HTTPClient.STATUS_DISCONNECTED, HTTPClient.STATUS_CANT_CONNECT, \
		HTTPClient.STATUS_CANT_RESOLVE, HTTPClient.STATUS_CONNECTION_ERROR, \
		HTTPClient.STATUS_TLS_HANDSHAKE_ERROR:
			if phase == "seeking":
				# Lichess cierra el seek cuando encuentra rival o caduca; si no hay partida, caducó.
				phase = "idle"
				_close_seek()
				_close_stream("event")
				failed.emit("La búsqueda en Lichess caducó sin rival. Inténtalo otra vez.")


func _seek_failed() -> void:
	phase = "idle"
	_close_seek()
	_close_stream("event")
	failed.emit("Lichess no aceptó la búsqueda. Revisa tu conexión e inténtalo otra vez.")
