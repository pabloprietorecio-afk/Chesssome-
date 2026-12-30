class_name Online
extends Node
## Partida online con Firebase Realtime Database (REST + escucha en directo SSE), sin complementos.
##   espera/<id>     {creador, latido, ritmo, no/<uid>}      partidas que esperan rival, por espacio (ritmo)
##   partidas/<id>   {creador, ritmo, rival, unidoEn, listo, jugadas/<n>, pulsos/<n>, fin, perfiles, gestos}
##   denuncias/<id>  {de, contra, nombre, partida, motivo, t}  solo se escriben (se leen en la consola)
## Espacios: cada partida tiene un ritmo «minutos+segundos por jugada» («0+0», sin reloj). Entrar en un espacio =
## unirse a la partida más antigua y viva de ese ritmo (lo decide la base de datos, atómicamente) o abrir una y
## esperar. Si dos abren a la vez, el de la partida más reciente se une a la más antigua.
## Reloj: cada pulsación (pulsos/<n>, tras la jugada n) lleva la hora del servidor; con ellas los dos calculan lo
## mismo. Quien se pasa de tiempo pierde: lo apunta cualquiera de los dos en «fin» (el primero que llega vale).
## «no/<uid>»: jugadores que el creador ha bloqueado (no se unen a su partida).
## «listo»: quien esperaba ha visto entrar al rival (puede que tuviera la app minimizada y vuelva al tocar el aviso).
## Hasta entonces no empieza la partida ni corre el reloj; si no vuelve en JOIN_WAIT_MS, el que entró se va y sigue
## buscando.
## La web (src/online) usaba «abiertas»: ya no se empareja con la app.
## Colores: 0 blancas, 1 negras (como en Chess).

signal started(color: int)
## Me he unido a una partida, pero quien esperaba aún no ha vuelto a la app (rival: su perfil, si ha llegado).
signal matched
signal ready_offer
## Quien esperaba no volvió a tiempo: sigo buscando en el mismo espacio.
signal retry
signal move_received(uci: String)
## Cambió el reloj de la partida (una pulsación nueva).
signal clock_changed
## Mi pulsación no llegó al servidor tras los reintentos: hay que volver a pulsar.
signal press_failed
signal ended(reason: String, winner: int)
signal failed(message: String)
## Lo que enseña el rival (nivel, icono, foto en base64), cuando llega.
signal rival_profile(profile: Dictionary)
## Un gesto del chat (mine: si lo mandé yo).
signal gesture(mine: bool, kind: String)
signal _auth_done
signal rating_changed
signal _rating_seed_finished

const API_KEY := "AIzaSyDCBUYJqrn1Q6AKB9rA5eSBzIUw3dpTWe4"
const DB_HOST := "a-chess-way-default-rtdb.europe-west1.firebasedatabase.app"
const SAVE_PATH := "user://chessome_online.cfg"
const MARGIN := 300.0
const HEARTBEAT := 10.0
const SCAN := 3.0
const FRESH_MS := 30000.0
## Tras el final se deja un rato la partida (para los gestos de «buena partida»); después se borra.
const CLEANUP := 30.0
## «¿Sigues ahí?» (Pablo, 16 nov): a quien le toca y no juega se le pregunta pasado idle_limit_ms (relativo al
## ritmo); tiene IDLE_ANSWER_MS para contestar y, con IDLE_GRACE_MS más de margen por la red, su rival puede dar la
## partida por ganada. Así nadie espera hasta que se acabe un reloj de 30 minutos (o para siempre, sin reloj).
const IDLE_ANSWER_MS := 30000.0
const IDLE_GRACE_MS := 15000.0
const IDLE_UNTIMED_MS := 180000.0
## Sin reloj (0+0, Pablo 21/12/2026): quien lleva UNTIMED_ABANDON_MS sin mover pierde por abandono si su rival lo
## reclama, conteste o no a «¿Sigues ahí?» (antes contestar reiniciaba la cuenta y la partida podía no acabar
## nunca). Se avisa en ambas pantallas durante el último minuto. La cuenta sale de marcas del servidor: «listo»
## para la primera jugada y pulsos/<n> (la hora del servidor de cada jugada, también sin reloj) para las demás;
## si la jugada del rival vino de una app antigua sin marca, quien la recibe la sella al verla (_stamp_untimed).
const UNTIMED_ABANDON_MS := 240000.0
const UNTIMED_WARN_MS := 60000.0
const MONTHS := {"Jan": 1, "Feb": 2, "Mar": 3, "Apr": 4, "May": 5, "Jun": 6, "Jul": 7, "Aug": 8, "Sep": 9, "Oct": 10, "Nov": 11, "Dec": 12}

## Gestos del chat: solo estos, sin texto libre.
## «tiempo» («¡Tu tiempo!»): para meter prisa al rival cuando le toca; tiene su propio botón, no va en la fila.
## «pregunta» («¿Sigues ahí?», 22 nov): la app del rival contesta sola con «Sigo aquí» (sigo/<uid>); si no contesta,
## es que ha cerrado la app o no tiene conexión (lo cuenta demo.gd).
const GESTURES := ["saludo", "aplauso", "genial", "arriba", "abajo", "buena", "tiempo", "pregunta"]
const GESTURE_TEXT := {"saludo": "¡Hola!", "aplauso": "¡Bravo!", "genial": "¡Genial!", "arriba": "Bien", "abajo": "Vaya", "buena": "Buena partida", "tiempo": "¡Tu tiempo!", "pregunta": "¿Sigues ahí?"}
## Espacios fijos (ritmos); además, cada uno puede abrir el suyo (personalizado).
const SPACES := ["0+0", "5+3", "10+5", "15+10", "20+0", "30+0"]
## Ritmo válido (igual que en las reglas de la base de datos): «0+0» o de 1 a 180 minutos y de 0 a 60 segundos.
## Con una «w» delante, el espacio es de War Chess («w5+3»): son espacios aparte, así que nunca se juntan una partida
## clásica y una de War Chess (y las versiones de la app sin War Chess no los ven: su expresión no admite la «w»).
const RHYTHM_RE := "^w?(0\\+0|([1-9]|[1-9][0-9]|1[0-7][0-9]|180)\\+([0-9]|[1-5][0-9]|60))$"
## Al rival que no pulsa a tiempo se le da por perdido este margen después (su pulsación puede venir de camino).
const FLAG_GRACE_MS := 3000.0
## Reintentos de escritura de jugada/pulsación: una pulsación perdida dejaba a los dos clientes en desacuerdo
## sobre a quién le toca (21/12/2026). Espera creciente entre intentos; el PUT/PATCH es idempotente por ruta.
const WRITE_TRIES := 8
## Lo que se espera a que vuelva quien esperaba con la app minimizada.
const JOIN_WAIT_MS := 60000.0
const READY_MS := 30000.0
## Motivos de denuncia (como en las reglas).
const REPORT_REASONS := ["nombre", "trampas", "abandono", "conducta", "otro"]

## idle, searching, waiting, playing, ended
var phase := "idle"
## Lo que se enseña al rival: {"nivel": −1…10, "icono": "piece_…", "foto": base64 (solo si se quiere)}.
var my_profile := {"nivel": -1}
## Nivel de juego propio ({r, rd, n}; vacío si no hay). Va aparte del perfil: si las reglas de Firebase todavía no
## lo admiten, falla solo esa escritura y el perfil (nombre, nivel, icono) llega igual.
var my_game_rating := {}
const RATING_URL := "https://achessway-profesor.pablo-prieto-recio.workers.dev/rating"
const RATING_PATH := "user://chessome_rating_pending.json"
var rating_opt_in := true
var rating_enabled := false
var ranked := false
var rating_pair := {}
var rating_profiles := {}
# Solo devuelve el token de una cuenta Lichess vinculada; no se guarda en Online.
var rating_lichess_token: Callable
# Declaración del nivel en la bienvenida, solo para inicializar una vez en el servidor.
var rating_experience: Callable

var _rating_seed_busy := false
var _rating_seed_retry_at := 0
var _rating_seed_uid := ""
var _rating_seed_profiles := {}
var _rating_seed_generation := 0
var rating_receipts := {}
var _rating_pending := {}
var _rating_busy := false
var _rating_tick := 0.0

var rival := {}
## Identificador anónimo del rival (el mismo en cada partida desde su móvil): sirve para reconocerlo después.
var rival_uid := ""
var _rival_json := ""
var _seen_gestures := {}
var _last_gesture := 0
var uid := ""
var game_id := ""
var my_color := -1
## Ritmo del espacio elegido y, en la partida, el reloj (ms) que sale de él.
var rhythm := "0+0"
var base_ms := 0.0
var inc_ms := 0.0
## Jugadores bloqueados (uid → nombre); los pone la app. No me uno a sus partidas ni ellos a las mías.
var blocked := {}
var _clock := {}
var _my_press := {"n": -1, "at": 0.0}
## Jugada propia aún sin confirmar por el servidor (para reenviarla al pulsar si el PATCH se perdió).
var _pending_play := {}
## Jugadas del rival sin reloj ya selladas por mí con la hora del servidor (apps antiguas sin marca).
var _stamp_sent := {}
var _press_sending := false
var _press_watch_t := 0.0
var _ended_sent := false
var _offset_fine := false
## Partidas de las que me fui porque quien esperaba no volvió (no me vuelvo a unir a ellas).
var _skip := {}
var _doc_seen := false
var _listo_sent := false
# Persiste al reabrir el mismo ritmo; se limpia al cancelar o iniciar una búsqueda nueva.
var parked := false
var _ready_writing := false
var _ready_offered := false
var _retrying := false
## Complemento de Android EsperaOnline (solo en el APK compilado con Gradle): mientras espero, un servicio en primer
## plano mantiene viva la partida en espera y avisa si entra alguien con la app minimizada.
var _bg: Object = null
var _bg_on := false

var _id_token := ""
var _refresh_token := ""
var _expires_at := 0.0
var _auth_busy := false
var _offset_ms := 0.0
var _rng := RandomNumberGenerator.new()
var _role := ""
var _seen := false
var _applied := 0
## Turno: cuándo empezó (reloj local, ms) el turno de quien mueve ahora y su clave (para ver cuándo cambia).
var _turn_key := ""
var _turn_at := 0
## «Sigo aquí» de cada jugador: lo último que se leyó de la base de datos y cuándo se vio cambiar (reloj local).
var _sigo := {}
## Última señal de vida del rival (ms de este reloj): su «Sigo aquí», un gesto o una jugada.
var rival_alive_at := 0
var _sigo_at := {}
var _lobby_cleaned := false
var _hb_t := 0.0
var _scan_t := 0.0
var _hb_busy := false
var _scan_busy := false
var _gen := 0

var _sse: HTTPClient
var _sse_state := 0 # 0 parado, 1 conectando, 2 pidiendo, 3 recibiendo, 5 preparando
var _sse_path := ""
var _sse_buf := ""
var _sse_wait := 0.0
var _sse_token := ""
var _sse_tree: Variant = null


func _ready() -> void:
	_rng.randomize()
	if Engine.has_singleton("EsperaOnline"):
		_bg = Engine.get_singleton("EsperaOnline")
	if FileAccess.file_exists(RATING_PATH):
		var pending: Variant = JSON.parse_string(FileAccess.get_file_as_string(RATING_PATH))
		if pending is Dictionary:
			_rating_pending = pending
	var cfg := ConfigFile.new()
	if cfg.load(SAVE_PATH) == OK:
		_refresh_token = str(cfg.get_value("sesion", "refresco", ""))


# ---------------------------------------------------------------- funciones puras (con prueba)

## Identificador de partida: hora UTC con segundos + 6 caracteres al azar. Ordena cronológicamente por clave.
static func new_game_id(unix_s: int, rng: RandomNumberGenerator) -> String:
	var t := Time.get_datetime_dict_from_unix_time(unix_s)
	var chars := "0123456789abcdefghijklmnopqrstuvwxyz"
	var tail := ""
	for i in 6:
		tail += chars[rng.randi_range(0, 35)]
	return "%04d%02d%02d-%02d%02d%02d-%s" % [int(t["year"]), int(t["month"]), int(t["day"]), int(t["hour"]), int(t["minute"]), int(t["second"]), tail]


## Color por la paridad de la hora del servidor al unirse el rival: par, el creador juega con blancas.
static func color_of(unido_en: int, role: String) -> int:
	var creator_white := unido_en % 2 == 0
	return 0 if (role == "creador") == creator_white else 1


static func is_fresh(latido: Variant, server_now_ms: float, max_age_ms: float = FRESH_MS) -> bool:
	if not (latido is float or latido is int):
		return false
	return absf(server_now_ms - float(latido)) <= max_age_ms


## Cabecera Date de HTTP («Sun, 15 Nov 2026 04:00:00 GMT») en milisegundos Unix; −1 si no se entiende.
static func parse_http_date(s: String) -> float:
	var parts := s.strip_edges().split(" ", false)
	if parts.size() < 5:
		return -1.0
	var mon := int(MONTHS.get(str(parts[2]), 0))
	var hms := str(parts[4]).split(":")
	if mon == 0 or hms.size() != 3:
		return -1.0
	var unix := Time.get_unix_time_from_datetime_dict({"year": int(parts[3]), "month": mon, "day": int(parts[1]), "hour": int(hms[0]), "minute": int(hms[1]), "second": int(hms[2])})
	return float(unix) * 1000.0


## Lector de eventos SSE: devuelve {buffer: lo que falta por completar, events: [{event, data}]}.
static func sse_push(buffer: String, text: String) -> Dictionary:
	var buf := (buffer + text).replace("\r\n", "\n")
	var events: Array = []
	var i := buf.find("\n\n")
	while i >= 0:
		var block := buf.substr(0, i)
		buf = buf.substr(i + 2)
		var ev := ""
		var data := ""
		for line: String in block.split("\n"):
			if line.begins_with("event:"):
				ev = line.substr(6).strip_edges()
			elif line.begins_with("data:"):
				data += line.substr(5).strip_edges()
		if ev != "":
			var parsed: Variant = null
			if data != "":
				parsed = JSON.parse_string(data)
			events.append({"event": ev, "data": parsed})
		i = buf.find("\n\n")
	return {"buffer": buf, "events": events}


static func _set_path(base: Variant, parts: Array, value: Variant) -> Variant:
	if parts.is_empty():
		return value
	var d: Dictionary = {}
	if base is Dictionary:
		d = (base as Dictionary).duplicate()
	elif base is Array:
		var arr: Array = base
		for k in arr.size():
			if arr[k] != null:
				d[str(k)] = arr[k]
	var key := str(parts[0])
	var child: Variant = _set_path(d.get(key), parts.slice(1), value)
	if child == null:
		d.erase(key)
	else:
		d[key] = child
	if d.is_empty():
		return null
	return d


## Copia local de lo que se escucha: aplica un evento put o patch.
static func apply_event(root: Variant, ev: Dictionary) -> Variant:
	var kind := str(ev.get("event", ""))
	if kind != "put" and kind != "patch":
		return root
	var payload: Variant = ev.get("data")
	if not (payload is Dictionary):
		return root
	var p: Dictionary = payload
	var parts: Array = []
	for s in str(p.get("path", "/")).split("/", false):
		parts.append(str(s))
	if kind == "put":
		return _set_path(root, parts, p.get("data"))
	var r: Variant = root
	var changes: Variant = p.get("data")
	if changes is Dictionary:
		var cd: Dictionary = changes
		for k in cd.keys():
			var sub := parts.duplicate()
			for s2 in str(k).split("/", false):
				sub.append(str(s2))
			r = _set_path(r, sub, cd[k])
	return r


## Jugadas (UCI) en orden y sin huecos.
static func moves_of(doc: Variant) -> Array:
	var out: Array = []
	if not (doc is Dictionary):
		return out
	var j: Variant = (doc as Dictionary).get("jugadas")
	var n := 0
	while true:
		var m: Variant = null
		if j is Dictionary:
			m = (j as Dictionary).get(str(n))
		elif j is Array and n < (j as Array).size():
			m = (j as Array)[n]
		if not (m is String):
			break
		out.append(m)
		n += 1
	return out


## Nombre de un ritmo para leer: «Sin reloj», «5+3», «20 min».
static func rhythm_label(r: String) -> String:
	var p := rhythm_parts(r)
	if int(p[0]) == 0:
		return Loc.t("Sin reloj")
	if int(p[1]) == 0:
		return Loc.f("%d min", int(p[0]))
	return "%d+%d" % [int(p[0]), int(p[1])]


## Si el ritmo es válido («5+3»; «0+0» = sin reloj).
static func rhythm_ok(r: String) -> bool:
	var re := RegEx.new()
	re.compile(RHYTHM_RE)
	return re.search(r) != null


## [minutos, segundos por jugada] del ritmo («0+0» → [0, 0]; «w5+3» → [5, 3]).
## Segundos de espera antes de ofrecer el bot (docs/espera-bot.md): 15 si no hay nadie más esperando en ningún
## espacio; 15 más por cada jugador que espera en otro espacio (hay gente: merece la pena esperar), hasta 2 minutos.
const BOT_OFFER_MIN_S := 15
const BOT_OFFER_MAX_S := 120


static func bot_offer_s(waiting_elsewhere: int) -> int:
	return clampi(BOT_OFFER_MIN_S * (1 + maxi(0, waiting_elsewhere)), BOT_OFFER_MIN_S, BOT_OFFER_MAX_S)


static func rhythm_parts(r: String) -> Array:
	if not rhythm_ok(r):
		return [0, 0]
	var p := r.trim_prefix("w").split("+")
	return [int(p[0]), int(p[1])]


## Si el espacio es de War Chess («w5+3»).
static func is_war(space: String) -> bool:
	return space.begins_with("w")


## El espacio de un ritmo en una modalidad: («5+3», true) → «w5+3».
static func space_of(r: String, war: bool) -> String:
	r = r.trim_prefix("w")
	return "w" + r if war else r


## Nombre del espacio para los avisos y la espera: «5+3» o «War Chess · 5+3».
static func space_label(space: String) -> String:
	return ("War Chess · " if is_war(space) else "") + rhythm_label(space)


## Reloj que sale de las pulsaciones (horas del servidor, ms): {left: [blancas, negras] al terminar la última
## pulsación, side: a quién le corre, since: desde qué hora, presses: cuántas, flag: quién se pasó de tiempo al
## pulsar (−1, nadie)}. Las blancas empiezan a contar cuando empieza la partida («listo»).
static func clock_state(doc: Variant, base: float, inc: float) -> Dictionary:
	var left := [base, base]
	var since := 0.0
	var n := 0
	var flag := -1
	if doc is Dictionary:
		var d: Dictionary = doc
		since = float(d.get("listo", d.get("unidoEn", 0)))
		var p: Variant = d.get("pulsos")
		while true:
			var t: Variant = null
			if p is Dictionary:
				t = (p as Dictionary).get(str(n))
			elif p is Array and n < (p as Array).size():
				t = (p as Array)[n]
			if not (t is float or t is int):
				break
			var side := n % 2
			left[side] = float(left[side]) - (float(t) - since)
			if float(left[side]) < 0.0 and flag < 0:
				flag = side
			left[side] = float(left[side]) + inc
			since = float(t)
			n += 1
	return {"left": left, "side": n % 2, "since": since, "presses": n, "flag": flag}


## Abandono sin reloj: {side: a quién le toca, moves, since: hora del servidor en que empezó su turno (listo o la
## marca de la última jugada), left_ms: lo que le queda antes de poder perder por abandono, known: si hay marca
## del servidor, warn: último minuto, claimable: ya se puede reclamar}. Sin marca (jugada de una app antigua aún
## sin sellar) no se puede reclamar: known = false.
static func untimed_abandon_state(doc: Variant, server_now_ms: float) -> Dictionary:
	var moves := moves_of(doc).size()
	var side := moves % 2
	var since := -1.0
	if doc is Dictionary:
		var d: Dictionary = doc
		if moves == 0:
			var listo: Variant = d.get("listo")
			if listo is float or listo is int:
				since = float(listo)
		else:
			var p: Variant = d.get("pulsos")
			var t: Variant = null
			if p is Dictionary:
				t = (p as Dictionary).get(str(moves - 1))
			elif p is Array and moves - 1 < (p as Array).size():
				t = (p as Array)[moves - 1]
			if t is float or t is int:
				since = float(t)
	if since < 0.0:
		return {"side": side, "moves": moves, "since": since, "left_ms": -1.0, "known": false, "warn": false, "claimable": false}
	var left := UNTIMED_ABANDON_MS - (server_now_ms - since)
	return {"side": side, "moves": moves, "since": since, "left_ms": left, "known": true,
		"warn": left > 0.0 and left <= UNTIMED_WARN_MS, "claimable": left <= 0.0}


## Partidas en espera por espacio: {ritmo: [ids, el más antiguo primero]}; sin las mías, las viejas, las de
## jugadores bloqueados y las de quien me ha bloqueado.
static func spaces_of(rows: Variant, my_uid: String, server_now_ms: float, blocked_uids: Dictionary) -> Dictionary:
	var out := {}
	if not (rows is Dictionary):
		return out
	for k in (rows as Dictionary).keys():
		var row: Variant = (rows as Dictionary)[k]
		if not (row is Dictionary):
			continue
		var rd: Dictionary = row
		var who := str(rd.get("creador", ""))
		var r := str(rd.get("ritmo", ""))
		if who == "" or who == my_uid or blocked_uids.has(who) or not rhythm_ok(r):
			continue
		if rd.get("no") is Dictionary and (rd["no"] as Dictionary).has(my_uid):
			continue
		if not is_fresh(rd.get("latido"), server_now_ms):
			continue
		if not out.has(r):
			out[r] = []
		(out[r] as Array).append(str(k))
	for r in out.keys():
		(out[r] as Array).sort()
	return out


## Color de quien juega (0/1) si ya empezó la partida y participa; −1 si no.
static func color_for(doc: Variant, my_uid: String) -> int:
	if not (doc is Dictionary):
		return -1
	var d: Dictionary = doc
	if not (d.has("creador") and d.has("rival") and d.has("unidoEn")):
		return -1
	var stamp := int(d["unidoEn"])
	if str(d["creador"]) == my_uid:
		return color_of(stamp, "creador")
	if str(d["rival"]) == my_uid:
		return color_of(stamp, "rival")
	return -1


# ---------------------------------------------------------------- sesión anónima y peticiones

func _http(method: HTTPClient.Method, url: String, headers: PackedStringArray, body: String) -> Dictionary:
	var req := HTTPRequest.new()
	req.timeout = 15.0
	add_child(req)
	var err := req.request(url, headers, method, body)
	if err != OK:
		req.queue_free()
		return {"code": 0, "body": "", "headers": PackedStringArray()}
	var r: Array = await req.request_completed
	req.queue_free()
	return {"code": int(r[1]), "body": (r[3] as PackedByteArray).get_string_from_utf8(), "headers": r[2]}


func _note_date(headers: PackedStringArray) -> float:
	for h in headers:
		if str(h).to_lower().begins_with("date:"):
			var ms := parse_http_date(str(h).substr(5))
			if ms > 0.0:
				# La cabecera va en segundos enteros: la diferencia real está entre «coarse» y un segundo más. Si
				# ya hay una medida fina (de una hora del servidor escrita por mí) y cuadra, se queda.
				var coarse := ms - Time.get_unix_time_from_system() * 1000.0
				if not (_offset_fine and _offset_ms >= coarse - 600.0 and _offset_ms <= coarse + 1600.0):
					_offset_ms = coarse + 500.0
					_offset_fine = false
				return _server_now()
	return _server_now()


## Medida fina de la hora del servidor: una hora del servidor (ms) escrita por mí, entre el envío y la respuesta.
func _calibrate(server_ms: Variant, sent_ms: float, recv_ms: float) -> void:
	if not (server_ms is float or server_ms is int) or recv_ms - sent_ms > 4000.0:
		return
	_offset_ms = float(server_ms) - (sent_ms + recv_ms) * 0.5
	_offset_fine = true


func _server_now() -> float:
	return Time.get_unix_time_from_system() * 1000.0 + _offset_ms


func _ensure_session() -> bool:
	if _id_token != "" and _expires_at - Time.get_unix_time_from_system() > MARGIN:
		return true
	if _auth_busy:
		await _auth_done
		return _id_token != ""
	_auth_busy = true
	var ok: bool = await _open_session()
	_auth_busy = false
	_auth_done.emit()
	return ok


func _open_session() -> bool:
	if _refresh_token != "":
		var r := await _http(HTTPClient.METHOD_POST, "https://securetoken.googleapis.com/v1/token?key=" + API_KEY, PackedStringArray(["Content-Type: application/x-www-form-urlencoded"]), "grant_type=refresh_token&refresh_token=" + _refresh_token.uri_encode())
		if int(r["code"]) == 200:
			var j: Variant = JSON.parse_string(str(r["body"]))
			if j is Dictionary:
				var d: Dictionary = j
				_take_session(str(d.get("id_token", "")), str(d.get("refresh_token", _refresh_token)), str(d.get("user_id", "")), float(str(d.get("expires_in", "3600"))))
				return _id_token != ""
	var r2 := await _http(HTTPClient.METHOD_POST, "https://identitytoolkit.googleapis.com/v1/accounts:signUp?key=" + API_KEY, PackedStringArray(["Content-Type: application/json"]), JSON.stringify({"returnSecureToken": true}))
	if int(r2["code"]) != 200:
		return false
	var j2: Variant = JSON.parse_string(str(r2["body"]))
	if not (j2 is Dictionary):
		return false
	var d2: Dictionary = j2
	_take_session(str(d2.get("idToken", "")), str(d2.get("refreshToken", "")), str(d2.get("localId", "")), float(str(d2.get("expiresIn", "3600"))))
	return _id_token != ""


func _take_session(id_token: String, refresh_token: String, user: String, expires_in: float) -> void:
	_id_token = id_token
	_refresh_token = refresh_token
	uid = user
	_expires_at = Time.get_unix_time_from_system() + expires_in
	var cfg := ConfigFile.new()
	cfg.set_value("sesion", "refresco", refresh_token)
	cfg.save(SAVE_PATH)


## Petición a la base de datos: {status, json, now (hora del servidor en ms)}.
func request(method: HTTPClient.Method, path: String, body: Variant = null, query: String = "") -> Dictionary:
	if not await _ensure_session():
		return {"status": 0, "json": null, "now": _server_now()}
	var q := query + ("&" if query != "" else "") + "auth=" + _id_token
	var data := "" if body == null else JSON.stringify(body)
	var sent := Time.get_unix_time_from_system() * 1000.0
	var r := await _http(method, "https://%s/%s.json?%s" % [DB_HOST, path, q], PackedStringArray(), data)
	var recv := Time.get_unix_time_from_system() * 1000.0
	var parsed: Variant = null
	if str(r["body"]) != "":
		parsed = JSON.parse_string(str(r["body"]))
	var now := _note_date(r["headers"])
	return {"status": int(r["code"]), "json": parsed, "now": now, "sent": sent, "recv": recv}


## Tres bolsas: Bala (<3 min), Blitz (<8 min), General (el resto, incluido sin reloj).
static func rating_pool(space: String) -> String:
	if is_war(space) or not rhythm_ok(space):
		return ""
	var p := rhythm_parts(space)
	var seconds := int(p[0]) * 60 + int(p[1]) * 40
	return "general" if seconds == 0 or seconds >= 480 else ("bullet" if seconds < 180 else "blitz")


func _rating_request(body: Dictionary) -> Dictionary:
	if not await _ensure_session():
		return {}
	body["token"] = _id_token
	var r := await _http(HTTPClient.METHOD_POST, RATING_URL, PackedStringArray(["Content-Type: application/json"]), JSON.stringify(body))
	var data: Variant = JSON.parse_string(str(r["body"])) if int(r["code"]) == 200 else null
	return data if data is Dictionary else {}


func _rating_initial_experience() -> String:
	var value := str(rating_experience.call()) if rating_experience.is_valid() else "rules"
	return value if value in ["never", "rules", "casual", "regular"] else "rules"


func rating_seed_account_changed() -> void:
	_rating_seed_generation += 1
	_rating_seed_retry_at = 0
	_rating_seed_profiles = {}


## Se importan todas las bolsas elegibles con una petición autenticada, como máximo
## una vez por minuto si faltan datos. Las consultas simultáneas comparten el resultado.
func _seed_lichess_rating() -> Dictionary:
	if not rating_lichess_token.is_valid():
		return {}
	var current_uid := uid
	while _rating_seed_busy:
		await _rating_seed_finished
	if uid != current_uid:
		return {}
	if _rating_seed_uid == uid and Time.get_ticks_msec() < _rating_seed_retry_at:
		return _rating_seed_profiles
	var token := str(rating_lichess_token.call())
	if token == "":
		return {}
	var generation := _rating_seed_generation
	_rating_seed_busy = true
	var result := await _rating_request({"op": "seed_lichess", "lichessToken": token, "experience": _rating_initial_experience()})
	_rating_seed_busy = false
	if current_uid == uid and generation == _rating_seed_generation:
		_rating_seed_uid = uid
		_rating_seed_retry_at = Time.get_ticks_msec() + 60000
		var profiles: Variant = result.get("profiles", {})
		_rating_seed_profiles = profiles if profiles is Dictionary else {}
		_rating_seed_finished.emit()
		return _rating_seed_profiles
	_rating_seed_finished.emit()
	return {}


func rating_profile(pool: String) -> Dictionary:
	var data := await _rating_request({"op": "profile", "pool": pool, "experience": _rating_initial_experience()})
	# Un servidor antiguo no ofrece seedable; sigue funcionando sin enviar el token.
	if data.get("seedable", false) == true:
		var imported := await _seed_lichess_rating()
		var seeded: Variant = imported.get(pool)
		if seeded is Dictionary and seeded.has("r") and seeded.get("seedable", true) == false:
			data = seeded
	if data.has("r") and data.has("n"):
		rating_profiles[pool] = data
	return data


func _rating_save() -> void:
	var f := FileAccess.open(RATING_PATH, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(_rating_pending))


func _rating_track(id: String, resign: int = -1) -> void:
	if id == "":
		return
	var item: Dictionary = _rating_pending.get(id, {})
	if resign >= 0:
		item["resign"] = resign
	_rating_pending[id] = item
	_rating_save()


func _rating_players(id: String) -> void:
	var data := await _rating_request({"op": "players", "id": id})
	if game_id == id and ranked and data.get("state") == "rated":
		rating_pair = data
		rating_changed.emit()


## Persiste las partidas pendientes antes de intentar liquidarlas; volver a abrir la app o reintentar
## nunca vuelve a sumar el resultado. Una rendición pendiente se envía al recuperar conexión.
func _rating_flush() -> void:
	if _rating_busy:
		return
	_rating_busy = true
	for key: Variant in _rating_pending.keys():
		var id := str(key)
		var item: Dictionary = _rating_pending[id]
		if id == game_id and phase == "playing" and not item.has("claim") and (not (_sse_tree is Dictionary) or not _sse_tree.has("claims")):
			continue
		if item.has("resign") and await _ensure_session():
			await request(HTTPClient.METHOD_PUT, "partidas/%s/fin" % id, {"tipo": "rendicion", "pierde": int(item["resign"]), "de": uid, "t": {".sv": "timestamp"}})
		var data := await _rating_request({"op": "settle", "id": id})
		var state := str(data.get("state", ""))
		if state in ["rated", "unrated", "invalid"]:
			rating_receipts[id] = data
			_rating_pending.erase(id)
			_rating_save()
			if state == "rated":
				rating_profiles.erase(str(data.get("pool", "")))
			if game_id == id and phase == "playing":
				var reason := str(data.get("reason", ""))
				if reason.begins_with("time:") or reason.begins_with("abandon:"):
					_end_with(int(reason.get_slice(":", 1)), "tiempo" if reason.begins_with("time:") else "ausencia")
			rating_changed.emit()
	_rating_busy = false


# ---------------------------------------------------------------- emparejamiento

## Partidas en espera de cada espacio: {ok, status, spaces: {ritmo: [ids]}} (ver spaces_of).
func lobby() -> Dictionary:
	if not await _ensure_session():
		return {"ok": false, "status": 0, "spaces": {}}
	var r := await request(HTTPClient.METHOD_GET, "espera", null, "orderBy=%22%24key%22&limitToLast=100")
	if int(r["status"]) != 200:
		return {"ok": false, "status": int(r["status"]), "spaces": {}}
	var spaces := spaces_of(r["json"], uid, float(r["now"]), blocked)
	# Misma huella temporal que el aviso de Firebase. No guardar el UID del rival.
	var players := {}
	var bucket := "rival-%d:" % floori(float(r["now"]) / 300000.0)
	for ids: Array in spaces.values():
		for id: String in ids:
			players[id] = (bucket + str(r["json"][id]["creador"])).sha256_text().left(24)
	return {"ok": true, "status": 200, "spaces": spaces, "players": players}


## Busca rival en el espacio `space` (ritmo): se une a una partida que espera o abre la suya. Las señales avisan
## del resto.
func start(space: String = "0+0", target: String = "") -> void:
	if _retrying or (phase != "idle" and phase != "ended"):
		return
	parked = false
	_skip = {}
	await _search(space, target)


func _search(space: String, target: String = "") -> void:
	_reset()
	rhythm = space if rhythm_ok(space) else "0+0"
	var parts := rhythm_parts(rhythm)
	base_ms = float(parts[0]) * 60000.0
	inc_ms = float(parts[1]) * 1000.0
	phase = "searching"
	var gen := _gen
	var session := await _ensure_session()
	if gen != _gen:
		return
	if not session:
		_fail("No se pudo conectar. Revisa tu conexión a Internet.")
		return
	rating_enabled = false
	if rating_opt_in and rating_pool(rhythm) != "":
		var available := await rating_profile(rating_pool(rhythm))
		if gen != _gen:
			return
		rating_enabled = available.has("r")
	var c := await _candidates("")
	if gen != _gen:
		return
	if not bool(c["ok"]):
		_fail(Loc.f("No se pudo leer la lista de partidas (código %d).", int(c["status"])))
		return
	var ids: Array = c["ids"]
	if target != "":
		if target in ids and await _try_join(target):
			return
		if gen == _gen:
			_fail(Loc.t("Esta partida ya no está disponible."))
		return
	for id in ids:
		if await _try_join(str(id)):
			return
		if gen != _gen:
			return
	await _open()


func _reset() -> void:
	_gen += 1
	ranked = false
	rating_pair = {}
	rival = {}
	rival_uid = ""
	_rival_json = ""
	_seen_gestures = {}
	game_id = ""
	my_color = -1
	_clock = {}
	_my_press = {"n": -1, "at": 0.0}
	_pending_play = {}
	_stamp_sent = {}
	_ended_sent = false
	_doc_seen = false
	_listo_sent = false
	_ready_offered = false
	_ready_writing = false
	_role = ""
	_seen = false
	_applied = 0
	_turn_key = ""
	_turn_at = 0
	_sigo = {}
	rival_alive_at = 0
	_sigo_at = {}
	_lobby_cleaned = false
	_hb_t = 0.0
	_scan_t = 0.0
	_stop_stream()


func _fail(message: String) -> void:
	_gen += 1
	_stop_stream()
	phase = "idle"
	failed.emit(message)


## Partidas que esperan en mi espacio, de otros jugadores y vivas, la más antigua primero (con `before`, solo las
## anteriores).
func _candidates(before: String) -> Dictionary:
	var l := await lobby()
	if not bool(l["ok"]):
		return {"ok": false, "status": int(l["status"]), "ids": []}
	var ids: Array = []
	for idv in (l["spaces"] as Dictionary).get(rhythm, []):
		var id := str(idv)
		if (before == "" or id < before) and not _skip.has(id):
			ids.append(id)
	return {"ok": true, "status": 200, "ids": ids}


func _try_join(id: String) -> bool:
	var gen := _gen
	var mine := game_id
	var reply := await request(HTTPClient.METHOD_GET, "partidas/" + id)
	if gen != _gen or (phase == "waiting" and _ready_offered):
		return false
	var fields := {"rival": uid, "unidoEn": {".sv": "timestamp"}}
	if int(reply["status"]) == 200 and reply["json"] is Dictionary:
		if reply["json"].get("confirmacion") == true:
			fields["confirmarRival"] = true
		if rating_enabled and reply["json"].get("ratedHost") == true:
			fields["ratedGuest"] = true
	var r := await request(HTTPClient.METHOD_PATCH, "partidas/" + id, fields)
	if int(r["status"]) != 200:
		return false
	if gen != _gen or (phase == "waiting" and (_ready_offered or _listo_sent or parked)) or phase == "playing":
		_fire(HTTPClient.METHOD_DELETE, "partidas/" + id)
		return false
	if r["json"] is Dictionary:
		_calibrate((r["json"] as Dictionary).get("unidoEn"), float(r["sent"]), float(r["recv"]))
	_reset()
	game_id = id
	_role = "rival"
	phase = "joining"
	_listen("partidas/" + id)
	if mine != "":
		_fire(HTTPClient.METHOD_DELETE, "espera/" + mine)
		_fire(HTTPClient.METHOD_DELETE, "partidas/" + mine)
	_send_profile(id)
	matched.emit()
	return true


## El perfil propio, dentro de la partida (se borra con ella). Si no se puede escribir, la partida sigue igual.
func _send_profile(id: String) -> void:
	await request(HTTPClient.METHOD_PUT, "partidas/%s/perfiles/%s" % [id, uid], my_profile)
	if not my_game_rating.is_empty():
		await request(HTTPClient.METHOD_PUT, "partidas/%s/perfiles/%s/juego" % [id, uid], my_game_rating)


## Gesto del chat. Uno cada segundo y medio como mucho.
func send_gesture(kind: String) -> bool:
	if (phase != "playing" and phase != "ended") or game_id == "" or not GESTURES.has(kind):
		return false
	var now := Time.get_ticks_msec()
	if now - _last_gesture < 1500:
		return false
	_last_gesture = now
	var r := await request(HTTPClient.METHOD_POST, "partidas/%s/gestos" % game_id, {"de": uid, "g": kind, "t": {".sv": "timestamp"}})
	return int(r["status"]) == 200


## Comprobación de presencia independiente del límite de los gestos de chat (Tu tiempo + pregunta).
const PRESENCE_SILENT_MS := 20000
const PRESENCE_REPEAT_MS := 30000


static func presence_delay_ms(base: float) -> int:
	# Bala necesita una comprobación antes de que se agote el reloj.
	return 10000 if base > 0.0 and base <= 120000.0 else 30000


func send_presence_probe() -> String:
	if phase != "playing" or game_id == "":
		return ""
	var id := game_id
	var gen := _gen
	var r := await request(HTTPClient.METHOD_POST, "partidas/%s/gestos" % id, {"de": uid, "g": "pregunta", "t": {".sv": "timestamp"}})
	if gen != _gen or id != game_id or phase != "playing" or int(r["status"]) != 200 or not r["json"] is Dictionary:
		return ""
	return str(r["json"].get("name", ""))


## Evalúa datos frescos del servidor, no el silencio de la conexión SSE de este móvil.
static func presence_state(doc: Variant, probe: String, me: String, other: String, now: float, base: float, inc: float) -> String:
	if not doc is Dictionary or probe == "" or other == "" or doc.has("fin"):
		return "unknown"
	var gestures: Variant = doc.get("gestos", {})
	if not gestures is Dictionary:
		return "unknown"
	var q: Variant = gestures.get(probe)
	if not q is Dictionary or q.get("de") != me or q.get("g") != "pregunta":
		return "unknown"
	var sent := float(q.get("t", 0))
	if sent <= 0.0:
		return "unknown"
	var c := clock_state(doc, base, inc)
	var moves := moves_of(doc).size()
	if float(c["since"]) > sent:
		return "alive"  # hubo una jugada/pulsación después de preguntar
	if moves != int(c["presses"]):
		return "unknown"  # una jugada sin pulsar/sellar no prueba ausencia
	var seen: Variant = doc.get("sigo", {})
	if seen is Dictionary and float(seen.get(other, 0)) >= sent:
		return "alive"
	for g: Variant in gestures.values():
		if g is Dictionary and g.get("de") == other and float(g.get("t", 0)) >= sent:
			return "alive"
	if now - sent < PRESENCE_SILENT_MS:
		return "waiting"
	var color := color_for(doc, me)
	if color < 0 or int(c["side"]) == color:
		return "absent" if color >= 0 else "unknown"  # solo se reclama si le toca al rival
	if base > 0.0 and (int(c["flag"]) >= 0 or now - float(c["since"]) >= float(c["left"][int(c["side"])])):
		return "unknown"  # el reloj tiene prioridad
	return "gone"


func check_presence(probe: String) -> String:
	var id := game_id
	var gen := _gen
	var r := await request(HTTPClient.METHOD_GET, "partidas/" + id)
	if gen != _gen or phase != "playing" or id != game_id or int(r["status"]) != 200:
		return "unknown"
	return presence_state(r["json"], probe, uid, rival_uid, float(r.get("now", _server_now())), base_ms, inc_ms)


## Chat con consentimiento bilateral. Nunca forma parte del stream de audio o jugadas.
func chat_allowed() -> bool:
	# El stream puede no haber entregado la partida aún (o reiniciarse al reconectar).
	# No habilitar el chat hasta conocer un inicio válido, igual que las reglas de Firebase.
	if phase != "playing" or game_id == "" or rival_uid == "" or blocked.has(rival_uid) or not _sse_tree is Dictionary:
		return false
	var started: Variant = _sse_tree.get("listo")
	if not (started is int or started is float) or float(started) <= 0 or _sse_tree.has("fin"):
		return false
	return _server_now() < float(started) + 86400000


func chat_consents() -> Dictionary:
	var consent: Variant = _sse_tree.get("chatConsent", {}) if _sse_tree is Dictionary else {}
	return consent if consent is Dictionary else {}


func chat_ready() -> bool:
	var consent := chat_consents()
	return chat_allowed() and bool(consent.get(uid, false)) and bool(consent.get(rival_uid, false))


func chat_consent(enabled: bool) -> bool:
	if not chat_allowed():
		return false
	var id := game_id
	var gen := _gen
	if enabled:
		var started: Variant = _sse_tree.get("listo") if _sse_tree is Dictionary else null
		if not (started is int or started is float):
			return false
		var expiry := await request(HTTPClient.METHOD_PUT, "chatExpiry/" + id, started)
		if gen != _gen or id != game_id or int(expiry["status"]) != 200:
			return false
	var r := await request(HTTPClient.METHOD_PUT, "partidas/%s/chatConsent/%s" % [id, uid], enabled)
	return gen == _gen and id == game_id and int(r["status"]) == 200


func chat_read(who: String, start: int) -> Dictionary:
	if not chat_ready() or who not in [uid, rival_uid] or start >= OnlineChat.MAX_MESSAGES:
		return {"ok": false, "rows": []}
	var id := game_id
	var gen := _gen
	var query := "orderBy=%22%24key%22&startAt=%22m%02d%22" % maxi(start, 0)
	var r := await request(HTTPClient.METHOD_GET, "chatPartidas/%s/%s" % [id, who], null, query)
	if gen != _gen or id != game_id or int(r["status"]) != 200:
		return {"ok": false, "rows": []}
	return {"ok": true, "rows": OnlineChat.read_rows(r["json"], who == uid)}


func chat_send(slot: int, kind: String, body: String) -> bool:
	if not chat_ready() or slot < 0 or slot >= OnlineChat.MAX_MESSAGES:
		return false
	if kind == "text":
		body = OnlineChat.clean_text(body)
	elif kind != "voice" or OnlineChat.decode_voice(body) == null:
		return false
	if body.is_empty():
		return false
	var id := game_id
	var gen := _gen
	var r := await request(HTTPClient.METHOD_PUT, "chatPartidas/%s/%s/m%02d" % [id, uid, slot], {"kind":kind, "body":body, "t":{".sv":"timestamp"}})
	return gen == _gen and id == game_id and int(r["status"]) == 200


## Denuncia de un mensaje concreto. Firebase comprueba que la evidencia es idéntica al original.
func chat_report(msg: Dictionary) -> bool:
	if not chat_allowed() or bool(msg.get("mine", true)):
		return false
	var id := game_id
	var slot := "m%02d" % int(msg["slot"])
	var key := id + "_" + uid + "_" + slot
	var r := await request(HTTPClient.METHOD_PUT, "chatReports/" + key, {"game":id,"de":uid,"against":rival_uid,"slot":slot,"kind":msg["kind"],"body":msg["body"],"messageTime":msg["t"],"t":{".sv":"timestamp"}})
	return int(r["status"]) == 200


## Bloqueados para la fila de `espera`: {"no/<uid>": true, …}, los 50 últimos.
static func blocked_row(list: Dictionary) -> Dictionary:
	var out := {}
	var keys: Array = list.keys()
	for k in keys.slice(maxi(0, keys.size() - 50)):
		out["no/" + str(k)] = true
	return out


func _announce_wait(id: String, gen: int) -> void:
	await get_tree().create_timer(3.0).timeout
	if gen != _gen or phase != "waiting" or game_id != id:
		return
	await _http(HTTPClient.METHOD_POST, "https://achessway-profesor.pablo-prieto-recio.workers.dev/rival", PackedStringArray(["Content-Type: application/json"]), JSON.stringify({"id": id, "token": _id_token}))


func _open() -> void:
	var gen := _gen
	var id := new_game_id(int(_server_now() / 1000.0), _rng)
	var fields := {"creador": uid, "ritmo": rhythm, "confirmacion": true}
	if rating_enabled:
		fields["ratedHost"] = true
	var a := await request(HTTPClient.METHOD_PATCH, "partidas/" + id, fields)
	if gen == _gen and fields.has("ratedHost") and int(a["status"]) in [401, 403]:
		fields.erase("ratedHost")
		a = await request(HTTPClient.METHOD_PATCH, "partidas/" + id, fields)
	# Durante el despliegue, las reglas anteriores solo permiten la sala clásica.
	if gen == _gen and int(a["status"]) in [401, 403]:
		a = await request(HTTPClient.METHOD_PATCH, "partidas/" + id, {"creador": uid, "ritmo": rhythm})
	if gen != _gen:
		if int(a["status"]) == 200:
			_fire(HTTPClient.METHOD_DELETE, "partidas/" + id)
		return
	if int(a["status"]) != 200:
		_fail(Loc.f("No se pudo abrir la partida (código %d/%d).", [int(a["status"]), 0]))
		return
	var row := {"creador": uid, "latido": {".sv": "timestamp"}, "ritmo": rhythm}
	# Los que he bloqueado no se unen a mi partida (los 50 últimos). Van como rutas («no/<uid>»): las reglas solo
	# dejan escribir cada uno por separado; la lista entera de golpe («no»: {…}) daba 401 («código 200/401», 16 nov).
	row.merge(blocked_row(blocked))
	var b := await request(HTTPClient.METHOD_PATCH, "espera/" + id, row)
	if int(b["status"]) == 200 and b["json"] is Dictionary:
		_calibrate((b["json"] as Dictionary).get("latido"), float(b["sent"]), float(b["recv"]))
	if gen != _gen:
		_fire(HTTPClient.METHOD_DELETE, "espera/" + id)
		_fire(HTTPClient.METHOD_DELETE, "partidas/" + id)
		return
	if int(b["status"]) != 200:
		_fire(HTTPClient.METHOD_DELETE, "partidas/" + id)
		_fail(Loc.f("No se pudo abrir la partida (código %d/%d).", [int(a["status"]), int(b["status"])]))
		return
	game_id = id
	_role = "creador"
	phase = "waiting"
	_announce_wait(id, gen)
	_listen("partidas/" + id)
	_send_profile(id)


func _process(delta: float) -> void:
	if not _rating_pending.is_empty():
		_rating_tick += delta
		if _rating_tick >= (5.0 if ranked and phase in ["playing", "ended"] else 60.0) and not _rating_busy:
			_rating_tick = 0.0
			_rating_flush()
	if _bg != null and (phase == "waiting") != _bg_on:
		_bg_on = phase == "waiting"
		if _bg_on:
			_bg_start()
		else:
			_bg.call("stop")
	if phase == "joining" and _sse_tree is Dictionary:
		# Quien esperaba no vuelve: me voy y sigo buscando en el mismo espacio.
		var since := float((_sse_tree as Dictionary).get("unidoEn", 0))
		if since > 0.0 and _server_now() - since > JOIN_WAIT_MS:
			_give_up_join()
	if _ready_offered and not _listo_sent and ready_seconds() < -5 and phase in ["waiting", "joining"]:
		_retry_ready()
	if phase == "waiting" and not _lobby_cleaned:
		_hb_t += delta
		_scan_t += delta
		if _hb_t >= HEARTBEAT and not _hb_busy:
			_hb_t = 0.0
			_heartbeat()
		if _scan_t >= SCAN and not _scan_busy and not parked:
			_scan_t = 0.0
			_scan_older()
	if phase == "playing" and not _press_sending and press_unconfirmed(int(_my_press["n"]), int(_clock.get("presses", 0))):
		_press_watch_t += delta
		if _press_watch_t >= 4.0:
			_press_watch_t = 0.0
			_resend_press()
	else:
		_press_watch_t = 0.0
	_sse_tick(delta)


## Servicio de espera (Android): la sesión, la partida y los textos de sus avisos, en el idioma de la app.
func _bg_start() -> void:
	if _bg == null or game_id == "":
		return
	OS.request_permission("android.permission.POST_NOTIFICATIONS")
	_bg.call("start", {
		"host": DB_HOST, "game": game_id, "token": _id_token, "refresh": _refresh_token, "apiKey": API_KEY,
		"expiresAt": int(_expires_at),
		"title": Loc.f("Esperando rival · %s", space_label(rhythm)),
		"text": Loc.t("Te avisamos cuando entre alguien. Puedes salir de la app."),
		"foundTitle": Loc.t("¡Rival encontrado!"),
		"foundText": Loc.t("Abre la app para ver la invitación."),
		# Con el nombre del rival (si tiene): el servicio cambia {nombre} por el suyo.
		"foundNamed": Loc.f("{nombre} quiere jugar %s contigo. Abre la app para ver la invitación.", space_label(rhythm)),
		"playLabel": Loc.t("Jugar ahora"),
		"backLabel": Loc.t("Volver"),
		"stopLabel": Loc.t("Dejar de esperar"),
		"channelWait": Loc.t("Esperando rival"),
		"channelFound": Loc.t("Rival encontrado"),
	})


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_RESUMED and _bg != null and str(_bg.call("state")) == "cancelled":
		# Se tocó «Dejar de esperar» en el aviso: el servicio ya borró la partida en espera.
		_bg.call("clearState")
		_bg_on = false
		_gen += 1
		_stop_stream()
		phase = "idle"
		game_id = ""
		failed.emit(Loc.t("Has dejado de esperar desde el aviso."))


func _heartbeat() -> void:
	_hb_busy = true
	var r := await request(HTTPClient.METHOD_PATCH, "espera/" + game_id, {"latido": {".sv": "timestamp"}})
	if int(r["status"]) == 200 and r["json"] is Dictionary:
		_calibrate((r["json"] as Dictionary).get("latido"), float(r["sent"]), float(r["recv"]))
	_hb_busy = false


## Si mientras espero otro jugador abrió una partida anterior a la mía, me uno a ella (así no esperamos los dos).
func can_park() -> bool:
	return phase == "waiting" and not _ready_offered and not _lobby_cleaned and not _scan_busy


func _scan_older() -> void:
	_scan_busy = true
	var gen := _gen
	var c := await _candidates(game_id)
	if bool(c["ok"]):
		for id: String in c["ids"]:
			if gen != _gen or phase != "waiting" or parked or _lobby_cleaned:
				break
			if await _try_join(id):
				break
	_scan_busy = false


func _give_up_join() -> void:
	_retry_ready()


func _retry_ready() -> void:
	if _retrying or phase not in ["waiting", "joining"]:
		return
	_retrying = true
	var id := game_id
	var owner := _role == "creador"
	_skip[id] = true
	_reset()
	phase = "searching"
	var gen := _gen
	if owner:
		await request(HTTPClient.METHOD_DELETE, "espera/" + id)
	await request(HTTPClient.METHOD_DELETE, "partidas/" + id)
	_retrying = false
	if gen == _gen:
		retry.emit()
		await _search(rhythm)


# ---------------------------------------------------------------- partida en directo

func _on_tree() -> void:
	var doc: Variant = _sse_tree
	if doc == null:
		# La partida desapareció: si estaba en juego y no había terminado, el rival se fue.
		if _seen and phase == "playing":
			# Si me tocaba y llevaba sin contestar más de lo que el rival tiene que esperar, lo más probable es que la
			# diera por ganada (y la borrase) mientras yo no estaba; si no, se fue él.
			var gone := on_move() == my_color and idle_ms(my_color) > (UNTIMED_ABANDON_MS if base_ms <= 0.0 else idle_limit_ms(base_ms) + IDLE_ANSWER_MS)
			phase = "ended"
			if gone:
				ended.emit("ausencia", 1 - my_color)
			else:
				ended.emit("abandoned", my_color)
			_stop_stream()
		elif _doc_seen and phase == "waiting":
			_retry_ready()
		elif _doc_seen and phase == "joining":
			_give_up_join()
		return
	_doc_seen = true
	var color := color_for(doc, uid)
	if color < 0:
		return
	_seen = true
	my_color = color
	if _role == "creador" and not _lobby_cleaned:
		_lobby_cleaned = true
		_fire(HTTPClient.METHOD_DELETE, "espera/" + game_id)
	_check_extras(doc)
	if not (doc as Dictionary).has("listo"):
		# Ha entrado el rival: si soy quien esperaba, aviso de que estoy (empieza la partida); si entré yo, espero.
		var mutual: bool = doc.get("confirmarRival", false) == true
		if mutual or (_role == "creador" and parked):
			if not _ready_offered:
				_ready_offered = true
				ready_offer.emit()
			var rival_ok := bool(doc.get("confirmados", {}).get(str(doc.get("rival", "")), false))
			if _role == "creador" and mutual and not _listo_sent and ready_seconds() > -5 and ready_accepted() and rival_ok:
				_listo_sent = true
				_send_listo()
		elif _role == "creador" and not _listo_sent:
			_listo_sent = true
			_send_listo()
		return
	if phase == "searching" or phase == "waiting" or phase == "joining":
		phase = "playing"
		ranked = bool(doc.get("ratedHost", false)) and bool(doc.get("ratedGuest", false))
		if ranked:
			_rating_track(game_id)
			_rating_players(game_id)
		parked = false
		_ready_offered = false
		_applied = 0
		started.emit(color)
	if phase != "playing":
		return
	_check_fin(doc)
	if ranked and doc.has("claims"):
		_rating_tick = 5.0
	if phase != "playing":
		return
	var moves := moves_of(doc)
	while _applied < moves.size():
		var i := _applied
		_applied += 1
		# Las jugadas pares son de blancas, las impares de negras; las propias ya se hicieron en el tablero.
		if i % 2 != my_color:
			rival_alive_at = Time.get_ticks_msec()
			move_received.emit(str(moves[i]))
		if phase != "playing":
			return
	if base_ms > 0.0:
		_check_clock(doc)
	else:
		_stamp_untimed(doc)
	_track_turn()


func has_ready_offer() -> bool:
	return _ready_offered


func ready_starting() -> bool:
	return _listo_sent


func ready_seconds() -> int:
	if not _ready_offered or not (_sse_tree is Dictionary):
		return 0
	return ceili((float(_sse_tree.get("unidoEn", 0)) + READY_MS - _server_now()) / 1000.0)


func ready_accepted() -> bool:
	return _sse_tree is Dictionary and bool(_sse_tree.get("confirmados", {}).get(uid, false))


func ready_writing() -> bool:
	return _ready_writing


func accept_ready() -> void:
	if not _ready_offered or ready_seconds() <= 0 or _ready_writing or ready_accepted():
		return
	if not bool(_sse_tree.get("confirmarRival", false)):
		# Un rival con app anterior ya aceptó al entrar explícitamente en la sala.
		if _role == "creador" and not _listo_sent:
			_listo_sent = true
			_send_listo()
		return
	_ready_writing = true
	var gen := _gen
	await request(HTTPClient.METHOD_PUT, "partidas/%s/confirmados/%s" % [game_id, uid], true)
	if gen == _gen:
		_ready_writing = false


func decline_ready() -> void:
	if _ready_offered and not ready_accepted() and not _ready_writing and not _listo_sent:
		_retry_ready()


func _send_listo() -> void:
	var id := game_id
	var r := await request(HTTPClient.METHOD_PUT, "partidas/%s/listo" % id, {".sv": "timestamp"})
	if int(r["status"]) == 200:
		_calibrate(r["json"], float(r["sent"]), float(r["recv"]))
	elif id == game_id and phase == "waiting":
		if _ready_offered:
			_listo_sent = false
		else:
			_retry_ready()


## Reloj: pulsaciones nuevas y quién se ha pasado de tiempo (al pulsar tarde, o apuntado en «fin»).
func _check_clock(doc: Variant) -> void:
	var c := clock_state(doc, base_ms, inc_ms)
	var changed := _clock.is_empty() or int(c["presses"]) != int(_clock.get("presses", -1))
	_clock = c
	if int(_my_press["n"]) >= 0 and int(c["presses"]) > int(_my_press["n"]):
		_my_press = {"n": -1, "at": 0.0}
	if changed:
		clock_changed.emit()
	var loser := int(c["flag"])
	if loser == 0 or loser == 1:
		_end_on_time(loser)


## Lo que diga «fin»: derrota por tiempo o por abandono («ausencia»), la apuntase quien la apuntase.
func _check_fin(doc: Variant) -> void:
	var fin: Variant = (doc as Dictionary).get("fin")
	if not fin is Dictionary:
		return
	var loser := int((fin as Dictionary).get("pierde", -1))
	if loser != 0 and loser != 1:
		return
	match str((fin as Dictionary).get("tipo", "")):
		"tiempo":
			_end_on_time(loser)
		"abandono":
			_end_with(loser, "ausencia")
		"rendicion":
			_end_with(loser, "rendicion")


func _end_on_time(loser: int) -> void:
	_end_with(loser, "tiempo")


func _end_with(loser: int, reason: String) -> void:
	if _ended_sent or phase != "playing":
		return
	_ended_sent = true
	phase = "ended"
	ended.emit(reason, 1 - loser)
	if ranked:
		_rating_flush()
		return
	if not is_inside_tree():
		return
	var id := game_id
	var gen := _gen
	await get_tree().create_timer(CLEANUP).timeout
	if gen == _gen:
		_stop_stream()
		await request(HTTPClient.METHOD_DELETE, "partidas/" + id)


## Espera antes del reintento nº `attempt` (0-based) de una escritura: 0,5 s, 1 s, 2 s… hasta 8 s.
static func write_backoff_s(attempt: int) -> float:
	return minf(8.0, 0.5 * pow(2.0, float(maxi(0, attempt))))


## ¿Sigue sin verse en el servidor mi pulsación nº `n`? (presses = pulsaciones que constan)
static func press_unconfirmed(n: int, presses: int) -> bool:
	return n >= 0 and presses <= n


## Cuánto puede estar sin jugar quien mueve antes de «¿Sigues ahí?»: la quinta parte del tiempo de cada uno, entre
## 1 y 5 minutos (5+3 → 1 min, 10+5 → 2, 15+10 → 3, 20 → 4, 30 → 5); sin reloj, 3 minutos.
static func idle_limit_ms(base: float) -> float:
	if base <= 0.0:
		return IDLE_UNTIMED_MS
	return clampf(base * 0.2, 60000.0, 300000.0)


## A quién le toca (0 blancas, 1 negras). Con reloj, a quien le corre el reloj (si he jugado y no he pulsado, sigo
## siendo yo); sin reloj, por el número de jugadas.
func on_move() -> int:
	if base_ms > 0.0 and not _clock.is_empty():
		return int(clock_now()["side"])
	return _applied % 2


## Apunta cuándo empieza cada turno (con el reloj de este móvil).
func _track_turn() -> void:
	var key := "%d/%d" % [on_move(), int(_clock.get("presses", 0)) if base_ms > 0.0 else _applied]
	if key != _turn_key:
		_turn_key = key
		_turn_at = Time.get_ticks_msec()


## Cuánto lleva sin jugar ni decir «Sigo aquí» quien mueve (0 si no le toca a `side`).
func idle_ms(side: int) -> float:
	if phase != "playing" or side < 0 or on_move() != side or _turn_key == "":
		return 0.0
	var who := uid if side == my_color else rival_uid
	var since := maxi(_turn_at, int(_sigo_at.get(who, _turn_at)))
	return float(Time.get_ticks_msec() - since)


## «Sigo aquí»: se apunta con la hora del servidor; el rival lo ve y vuelve a esperar.
func still_here() -> void:
	if phase != "playing" or game_id == "":
		return
	_sigo_at[uid] = Time.get_ticks_msec()
	await request(HTTPClient.METHOD_PUT, "partidas/%s/sigo/%s" % [game_id, uid], {".sv": "timestamp"})


## Estado del abandono sin reloj en esta partida (ver untimed_abandon_state); vacío con reloj.
func untimed_abandon() -> Dictionary:
	if base_ms > 0.0 or phase != "playing":
		return {}
	return untimed_abandon_state(_sse_tree, _server_now())


## Sin reloj: si la última jugada es del rival y no trae marca del servidor (app antigua), la sello al verla con
## pulsos/<n> = hora del servidor. La cuenta de abandono de mi turno empieza entonces, igual en los dos móviles.
func _stamp_untimed(doc: Variant) -> void:
	var moves := moves_of(doc).size()
	if moves == 0 or (moves - 1) % 2 == my_color or _stamp_sent.has(moves - 1):
		return
	if bool(untimed_abandon_state(doc, _server_now())["known"]):
		return
	_stamp_sent[moves - 1] = true
	var r := await request(HTTPClient.METHOD_PUT, "partidas/%s/pulsos/%d" % [game_id, moves - 1], {".sv": "timestamp"})
	if int(r["status"]) == 200:
		_calibrate(r["json"], float(r["sent"]), float(r["recv"]))


## Una pulsación conserva la reclamación hasta que Firebase confirma la escritura o
## el servicio de ELO da un resultado; no se confunde una escritura con una victoria.
var _abandon_busy := false


func abandonment_busy() -> bool:
	return _abandon_busy


static func abandonment_state(doc: Variant, probe: String, me: String, other: String, loser: int, now: float, base: float, inc: float) -> String:
	if not doc is Dictionary or doc.has("fin") or color_for(doc, me) != 1 - loser:
		return "invalid"
	if probe != "":
		return presence_state(doc, probe, me, other, now, base, inc)
	if base <= 0.0:
		var st := untimed_abandon_state(doc, now)
		return "gone" if bool(st["claimable"]) and int(st["side"]) == loser else "invalid"
	var c := clock_state(doc, base, inc)
	var seen: Variant = doc.get("sigo", {})
	var last := maxf(float(c["since"]), float(seen.get(other, 0)) if seen is Dictionary else 0.0)
	return "gone" if int(c["side"]) == loser and now - last >= idle_limit_ms(base) + IDLE_ANSWER_MS + IDLE_GRACE_MS else "invalid"


func claim_abandon(loser: int, probe: String = "") -> String:
	if _abandon_busy:
		return "busy"
	if phase != "playing" or loser != 1 - my_color:
		return "invalid"
	_abandon_busy = true
	var result := await _claim_abandon_once(loser, probe, game_id, _gen)
	_abandon_busy = false
	return result


func _claim_abandon_once(loser: int, probe: String, id: String, gen: int) -> String:
	var path := "partidas/%s/claims/%s" % [id, uid] if ranked else "partidas/%s/fin" % id
	var written := false
	var attempted := false
	var original_stamp := -1.0
	for attempt in 3:
		if gen != _gen or id != game_id or phase != "playing":
			return "ended"
		var read := await request(HTTPClient.METHOD_GET, "partidas/" + id)
		if gen != _gen or id != game_id or phase != "playing":
			return "ended"
		if int(read["status"]) == 200 and read["json"] is Dictionary:
			var doc: Dictionary = read["json"]
			var claims: Variant = doc.get("claims", {})
			var existing: Variant = claims.get(uid) if ranked and claims is Dictionary else doc.get("fin")
			var stamp := float(existing.get("t", 0)) if existing is Dictionary else 0.0
			# Si se perdió la respuesta del PUT, la escritura puede haber llegado.
			if attempted and existing is Dictionary and stamp > original_stamp and existing.get("tipo") == "abandono" and int(existing.get("pierde", -1)) == loser and existing.get("de") == uid:
				written = true
				break
			if doc.has("fin"):
				_check_fin(doc)
				return "ended" if phase != "playing" else "invalid"
			var check := abandonment_state(doc, probe, uid, rival_uid, loser, float(read.get("now", _server_now())), base_ms, inc_ms)
			if check == "alive" or check == "invalid" or check == "absent":
				return "invalid"
			if check == "gone":
				if not attempted:
					original_stamp = stamp
				attempted = true
				var r := await request(HTTPClient.METHOD_PUT, path, {"tipo": "abandono", "pierde": loser, "de": uid, "t": {".sv": "timestamp"}})
				if gen != _gen or id != game_id or phase != "playing":
					return "ended"
				if int(r["status"]) == 200:
					written = true
					break
		if attempt < 2 and is_inside_tree():
			await get_tree().create_timer(write_backoff_s(attempt)).timeout
	if not written:
		return "retry"
	if not ranked:
		_end_with(loser, "ausencia")
		return "confirmed"
	# Persistir incluso si se cierra la app o hay otra liquidación en curso.
	_rating_track(id)
	_rating_pending[id]["claim"] = true
	_rating_save()
	for attempt in 3:
		if gen != _gen or id != game_id or phase != "playing":
			return "ended"
		await _rating_flush()
		if gen != _gen or id != game_id or phase != "playing":
			return "ended"
		if rating_receipts.has(id):
			return "invalid" # el servidor no ha confirmado la victoria
		if attempt < 2 and is_inside_tree():
			await get_tree().create_timer(1.0 + attempt).timeout
	# El intento se conserva y el bucle de ELO reintenta cada 5 s.
	return "pending"


## Reloj ahora mismo (ms): {left: [blancas, negras], side: a quién le corre}. Si mi pulsación va de camino, mi reloj
## ya está parado.
func clock_now() -> Dictionary:
	if _clock.is_empty():
		return {"left": [base_ms, base_ms], "side": 0}
	var left: Array = (_clock["left"] as Array).duplicate()
	var side := int(_clock["side"])
	var since := float(_clock["since"])
	if int(_my_press["n"]) == int(_clock["presses"]) and side == my_color:
		var at := float(_my_press["at"])
		left[side] = float(left[side]) - maxf(0.0, at - since) + inc_ms
		side = 1 - side
		since = at
	left[side] = float(left[side]) - maxf(0.0, _server_now() - since)
	return {"left": left, "side": side}


## Si ya puedo mover: es mi turno en el tablero y, con reloj, el rival ha pulsado tras su jugada.
func my_turn_open() -> bool:
	if base_ms <= 0.0 or _clock.is_empty():
		return true
	return int(_clock["presses"]) >= _applied


## Perfil del rival y gestos nuevos (también con la partida terminada: «buena partida»).
func _check_extras(doc: Variant) -> void:
	var d: Dictionary = doc
	var other := str(d.get("rival", "")) if str(d.get("creador", "")) == uid else str(d.get("creador", ""))
	rival_uid = other
	var perfiles: Variant = d.get("perfiles")
	if perfiles is Dictionary and (perfiles as Dictionary).get(other) is Dictionary:
		var p: Dictionary = (perfiles as Dictionary)[other]
		var text := JSON.stringify(p)
		if text != _rival_json:
			_rival_json = text
			rival = p
			rival_profile.emit(p)
	var sigo: Variant = d.get("sigo")
	if sigo is Dictionary:
		for k: Variant in (sigo as Dictionary).keys():
			var v: Variant = (sigo as Dictionary)[k]
			if _sigo.get(str(k)) != v:
				_sigo[str(k)] = v
				_sigo_at[str(k)] = Time.get_ticks_msec()
				if str(k) == other:
					rival_alive_at = Time.get_ticks_msec()
	var gestos: Variant = d.get("gestos")
	if gestos is Dictionary:
		var keys: Array = (gestos as Dictionary).keys()
		keys.sort()
		for k in keys:
			if _seen_gestures.has(str(k)):
				continue
			_seen_gestures[str(k)] = true
			var g: Variant = (gestos as Dictionary)[k]
			if g is Dictionary and GESTURES.has(str((g as Dictionary).get("g", ""))):
				if str((g as Dictionary).get("de", "")) != uid:
					rival_alive_at = Time.get_ticks_msec()
				gesture.emit(str((g as Dictionary).get("de", "")) == uid, str((g as Dictionary)["g"]))


func _fire(method: HTTPClient.Method, path: String) -> void:
	await request(method, path)


## Escritura con reintentos y espera creciente hasta que el servidor la confirma (200).
func _write_retry(method: HTTPClient.Method, path: String, body: Variant) -> Dictionary:
	var r := {"status": 0}
	for attempt in WRITE_TRIES:
		r = await request(method, path, body)
		if int(r["status"]) == 200 or phase != "playing":
			return r
		if attempt + 1 < WRITE_TRIES and is_inside_tree():
			await get_tree().create_timer(write_backoff_s(attempt)).timeout
	return r


## Reenvía mi pulsación si el servidor aún no la muestra (vigilante de _process).
func _resend_press() -> void:
	if _press_sending or phase != "playing":
		return
	var n := int(_my_press["n"])
	if not press_unconfirmed(n, int(_clock.get("presses", 0))):
		return
	_press_sending = true
	var r: Dictionary
	if not _pending_play.is_empty() and int(_pending_play.get("n", -1)) == n:
		r = await _write_retry(HTTPClient.METHOD_PATCH, "partidas/" + game_id, {"jugadas/%d" % n: str(_pending_play["uci"]), "pulsos/%d" % n: {".sv": "timestamp"}})
	else:
		r = await _write_retry(HTTPClient.METHOD_PUT, "partidas/%s/pulsos/%d" % [game_id, n], {".sv": "timestamp"})
	_press_sending = false
	if int(r["status"]) == 200:
		_pending_play = {}
		if r["json"] is Dictionary:
			_calibrate((r["json"] as Dictionary).get("pulsos/%d" % n, r["json"]), float(r["sent"]), float(r["recv"]))
	elif int(_my_press["n"]) == n and phase == "playing":
		# Sin confirmación tras los reintentos: no darla por buena; que el jugador vuelva a pulsar.
		_my_press = {"n": -1, "at": 0.0}
		press_failed.emit()
		clock_changed.emit()


## Jugada propia (UCI). Con reloj y `press`, pulsa el reloj a la vez (pulsado automático). Devuelve true si se
## escribió. Reintenta hasta que el servidor confirma; si no, queda pendiente y se avisa (press_failed).
func play(uci: String, press: bool = false) -> bool:
	if phase != "playing":
		return false
	var n := _applied
	_applied = maxi(_applied, n + 1)
	_track_turn()
	var r: Dictionary
	if press and base_ms > 0.0:
		_my_press = {"n": n, "at": _server_now()}
		_pending_play = {"n": n, "uci": uci}
		_press_sending = true
		r = await _write_retry(HTTPClient.METHOD_PATCH, "partidas/" + game_id, {"jugadas/%d" % n: uci, "pulsos/%d" % n: {".sv": "timestamp"}})
		_press_sending = false
		if int(r["status"]) == 200:
			_pending_play = {}
			if r["json"] is Dictionary:
				_calibrate((r["json"] as Dictionary).get("pulsos/%d" % n), float(r["sent"]), float(r["recv"]))
		elif phase == "playing":
			_my_press = {"n": -1, "at": 0.0}
			press_failed.emit()
			clock_changed.emit()
	elif base_ms <= 0.0:
		# Sin reloj, la jugada lleva también su marca del servidor: de ella sale la cuenta de abandono (4 min).
		r = await _write_retry(HTTPClient.METHOD_PATCH, "partidas/" + game_id, {"jugadas/%d" % n: uci, "pulsos/%d" % n: {".sv": "timestamp"}})
		if int(r["status"]) == 200 and r["json"] is Dictionary:
			_calibrate((r["json"] as Dictionary).get("pulsos/%d" % n), float(r["sent"]), float(r["recv"]))
	else:
		r = await _write_retry(HTTPClient.METHOD_PUT, "partidas/%s/jugadas/%d" % [game_id, n], uci)
	return int(r["status"]) == 200


## Pulso mi reloj tras mi última jugada (pulsado a mano). Si la jugada automática quedó sin confirmar,
## se reenvía junto con la pulsación.
func press() -> bool:
	if phase != "playing" or base_ms <= 0.0 or _applied == 0 or (_applied - 1) % 2 != my_color:
		return false
	var n := _applied - 1
	_my_press = {"n": n, "at": _server_now()}
	_track_turn()
	_press_sending = true
	var r: Dictionary
	if not _pending_play.is_empty() and int(_pending_play.get("n", -1)) == n:
		r = await _write_retry(HTTPClient.METHOD_PATCH, "partidas/" + game_id, {"jugadas/%d" % n: str(_pending_play["uci"]), "pulsos/%d" % n: {".sv": "timestamp"}})
	else:
		r = await _write_retry(HTTPClient.METHOD_PUT, "partidas/%s/pulsos/%d" % [game_id, n], {".sv": "timestamp"})
	_press_sending = false
	if int(r["status"]) == 200:
		_pending_play = {}
		if r["json"] is Dictionary:
			_calibrate((r["json"] as Dictionary).get("pulsos/%d" % n, r["json"]), float(r["sent"]), float(r["recv"]))
	elif int(_my_press["n"]) == n and phase == "playing":
		_my_press = {"n": -1, "at": 0.0}
		press_failed.emit()
		clock_changed.emit()
	return int(r["status"]) == 200


## Se le acabó el tiempo a `loser` (lo veo yo): se apunta en la partida; vale el primero que llega.
func claim_time(loser: int) -> void:
	if _abandon_busy:
		return
	if phase != "playing" or base_ms <= 0.0:
		return
	var path := "partidas/%s/claims/%s" % [game_id, uid] if ranked else "partidas/%s/fin" % game_id
	await request(HTTPClient.METHOD_PUT, path, {"tipo": "tiempo", "pierde": loser, "de": uid, "t": {".sv": "timestamp"}})
	if ranked:
		if _rating_pending.has(game_id):
			_rating_pending[game_id]["claim"] = true
		_rating_flush()
	else:
		_end_on_time(loser)


## Denuncia a un jugador (motivo de REPORT_REASONS). Devuelve true si se envió.
func report(against: String, rival_name: String, reason: String, game: String) -> bool:
	if against == "" or not REPORT_REASONS.has(reason) or not await _ensure_session():
		return false
	var r := await request(HTTPClient.METHOD_POST, "denuncias", {"de": uid, "contra": against.left(128), "nombre": rival_name.left(16), "partida": game.left(40), "motivo": reason, "t": {".sv": "timestamp"}})
	return int(r["status"]) == 200


## La partida terminó en el tablero: se deja un momento para que el rival reciba la última jugada y se borra.
func finish() -> void:
	if phase != "playing":
		return
	phase = "ended"
	if ranked:
		_rating_flush()
		return
	var id := game_id
	var gen := _gen
	await get_tree().create_timer(CLEANUP).timeout
	if gen == _gen:
		_stop_stream()
	await request(HTTPClient.METHOD_DELETE, "partidas/" + id)


## Rendirse o salir: la partida se borra y el rival se entera.
func leave() -> void:
	parked = false
	_ready_offered = false
	if phase == "idle":
		return
	var id := game_id
	var role := _role
	var was := phase
	var was_ranked := ranked
	if was_ranked and was == "playing":
		_rating_track(id, my_color)
	_gen += 1
	_stop_stream()
	phase = "idle"
	game_id = ""
	if was_ranked and was in ["playing", "ended"]:
		_rating_flush()
		return
	if id != "" and (was in ["waiting", "joining", "playing", "ended"]):
		if role == "creador":
			await request(HTTPClient.METHOD_DELETE, "espera/" + id)
		await request(HTTPClient.METHOD_DELETE, "partidas/" + id)


# ---------------------------------------------------------------- escucha SSE (HTTPClient)

func _listen(path: String) -> void:
	_sse_path = path
	_sse_buf = ""
	_sse_tree = null
	_sse_wait = 0.0
	_sse_state = 0


func _stop_stream() -> void:
	_sse_path = ""
	_sse_state = 0
	_sse_tree = null
	if _sse != null:
		_sse.close()
		_sse = null


func _sse_fail() -> void:
	if _sse != null:
		_sse.close()
		_sse = null
	_sse_state = 0
	_sse_wait = 1.5


func _sse_begin() -> void:
	_sse_state = 5
	var gen := _gen
	var ok: bool = await _ensure_session()
	if gen != _gen or _sse_path == "":
		return
	if not ok:
		_sse_fail()
		return
	_sse_token = _id_token
	_sse_buf = ""
	_sse = HTTPClient.new()
	if _sse.connect_to_host("https://" + DB_HOST) != OK:
		_sse_fail()
		return
	_sse_state = 1


func _sse_tick(delta: float) -> void:
	if _sse_path == "":
		return
	if _sse_state == 0:
		_sse_wait -= delta
		if _sse_wait <= 0.0:
			_sse_begin()
		return
	if _sse_state == 5 or _sse == null:
		return
	_sse.poll()
	var st := _sse.get_status()
	match st:
		HTTPClient.STATUS_CONNECTED:
			if _sse_state == 1:
				var err := _sse.request(HTTPClient.METHOD_GET, "/%s.json?auth=%s" % [_sse_path, _sse_token], PackedStringArray(["Accept: text/event-stream"]))
				if err != OK:
					_sse_fail()
				else:
					_sse_state = 2
			else:
				_sse_fail()
		HTTPClient.STATUS_BODY:
			if _sse_state == 2:
				if _sse.get_response_code() != 200:
					_sse_fail()
					return
				_sse_state = 3
			# El token se renueva antes de caducar: se reconecta con el nuevo.
			if _expires_at - Time.get_unix_time_from_system() < MARGIN - 10.0:
				_sse_fail()
				_sse_wait = 0.0
				return
			var guard := 0
			while guard < 20:
				guard += 1
				var chunk := _sse.read_response_body_chunk()
				if chunk.is_empty():
					break
				var res := sse_push(_sse_buf, chunk.get_string_from_utf8())
				_sse_buf = str(res["buffer"])
				var evs: Array = res["events"]
				for evv in evs:
					var ev: Dictionary = evv
					var kind := str(ev["event"])
					if kind == "put" or kind == "patch":
						_sse_tree = apply_event(_sse_tree, ev)
						_on_tree()
						if _sse_path == "":
							return
					elif kind == "auth_revoked" or kind == "cancel":
						_sse_fail()
						_sse_wait = 0.0
						return
		HTTPClient.STATUS_DISCONNECTED, HTTPClient.STATUS_CANT_CONNECT, HTTPClient.STATUS_CANT_RESOLVE, HTTPClient.STATUS_CONNECTION_ERROR, HTTPClient.STATUS_TLS_HANDSHAKE_ERROR:
			_sse_fail()
