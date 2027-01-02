extends SceneTree
## Prueba de la parte pura del cliente online (core/online.gd): identificadores, colores, latido, fecha HTTP,
## lector de eventos SSE, copia local de los datos y jugadas. La red se prueba aparte, contra Firebase.
## Uso: godot --headless --path godot -s tests/test_online.gd

var fallos := 0
var hechos := 0


class SeedProbe extends Online:
	var calls: Array[String] = []
	var requested_levels: Array[String] = []
	var linked := true
	var legacy := false
	var unavailable := false
	var established := false

	func _rating_request(body: Dictionary) -> Dictionary:
		requested_levels.append(str(body.get("experience", "")))
		if body.op == "seed_lichess":
			calls.append("seed")
			if body.get("lichessToken") != "fixture-token" or unavailable:
				return {"state": "unavailable"}
			established = true
			return {"state": "seeded", "profiles": {"general": {"r": 1358, "n": 0, "provisional": true, "seedable": false},
				"bullet": {"r": 1200, "n": 0, "provisional": true, "seedable": false}}}
		calls.append("profile:" + str(body.pool))
		if legacy:
			return {"r": 1500, "n": 0, "provisional": true}
		if established and body.pool == "general":
			return {"r": 1358, "n": 0, "provisional": true, "seedable": false}
		return {"r": 1500, "n": 0, "provisional": true, "seedable": true}


class AbandonProbe extends Online:
	var now := 1000000.0
	var status := 200
	var writes := 0

	func _server_now() -> float:
		return now

	func request(_method: HTTPClient.Method, _path: String, _body: Variant = null, _query: String = "") -> Dictionary:
		writes += 1
		return {"status": status}

	func _rating_flush() -> void:
		pass


func _test_abandon_claim() -> void:
	var probe := AbandonProbe.new()
	probe.phase = "playing"
	probe.my_color = 1
	probe.uid = "me"
	probe.rival_uid = "rival"
	probe.game_id = "fixture"
	probe.ranked = true
	probe._sse_tree = {"listo": 1000000}
	probe.now += 239000.0
	_ok(probe.abandon_wait_ms(0, true) == 1000.0, "una sola pregunta: cuenta atrás hasta el límite real")
	_ok(not await probe.claim_abandon(0, true) and probe.writes == 0, "no reclama antes del límite")
	probe.now += 1000.0
	_ok(probe.abandon_wait_ms(0, true) == 0.0, "se habilita automáticamente al vencer el plazo")
	_ok(probe.abandon_wait_ms(1, true) < 0.0, "no puede reclamar contra su propio color")
	probe.status = 503
	_ok(not await probe.claim_abandon(0, true) and probe.phase == "playing", "fallo de red no finaliza la partida")
	probe.status = 200
	_ok(await probe.claim_abandon(0, true) and probe.writes == 2, "reintenta la misma reclamación sin volver a preguntar")
	probe.base_ms = 300000.0
	probe._clock = {"side": 0, "since": 1000000.0, "left": [300000.0, 300000.0], "presses": 0}
	probe.now = 1080000.0
	_ok(probe.abandon_wait_ms(0, true) == 25000.0, "con reloj respeta umbral de inactividad")
	probe._sse_tree["sigo"] = {"rival": 1070000.0}
	_ok(probe.abandon_wait_ms(0, true) == 95000.0, "respuesta del rival reinicia plazo con reloj")
	probe.ranked = false
	probe.status = 403
	_ok(not await probe.claim_abandon(0, true) and probe.phase == "playing", "no puntúa abandono amistoso rechazado por Firebase")
	probe.status = 200
	_ok(await probe.claim_abandon(0, true) and probe.phase == "ended", "abandono amistoso solo tras confirmación")
	probe.free()


func _test_seed_client() -> void:
	var probe := SeedProbe.new()
	probe.uid = "local"
	probe.rating_experience = func() -> String: return "casual"
	probe.rating_lichess_token = func() -> String: return "fixture-token" if probe.linked else ""
	var result := await probe.rating_profile("general")
	_ok(result.r == 1358 and result.n == 0 and result.provisional, "ELO inicial leído del servidor, provisional")
	_ok(probe.requested_levels == ["casual", "casual"], "nivel elegido enviado tanto al perfil como a la importación Lichess")
	_ok(probe.rating_profiles.general.r == 1358, "se actualiza el perfil visible antes de entrar a jugar")
	result = await probe.rating_profile("bullet")
	_ok(result.r == 1200 and probe.calls.count("seed") == 1, "importación agrupada y cacheada por modalidad")
	probe.rating_seed_account_changed()
	result = await probe.rating_profile("general")
	_ok(result.r == 1358 and probe.calls.count("seed") == 1, "no reimporta una modalidad ya fijada")
	probe.legacy = true
	result = await probe.rating_profile("blitz")
	_ok(result.r == 1500 and probe.calls.count("seed") == 1, "compatibilidad con Worker antiguo: jamás envía el token")
	probe.legacy = false
	probe.linked = false
	result = await probe.rating_profile("blitz")
	_ok(result.r == 1500 and probe.calls.count("seed") == 1, "sin cuenta vinculada conserva el punto de partida")
	probe.linked = true
	probe.unavailable = true
	probe.rating_seed_account_changed()
	result = await probe.rating_profile("blitz")
	_ok(result.r == 1500 and result.seedable and probe.calls.count("seed") == 2, "fallo externo no inventa ELO ni marca la bolsa como importada")
	await probe.rating_profile("blitz")
	_ok(probe.calls.count("seed") == 2, "no insiste inmediatamente si Lichess falla")
	probe.rating_lichess_token = Callable()
	probe.rating_experience = Callable()
	_ok(probe._rating_initial_experience() == "rules", "nivel sin elección: principiante")
	probe.free()


func _init() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var id := Online.new_game_id(1794715205, rng)
	_ok(id.begins_with("20261115-040005-") and id.length() == 22, "id con hora al segundo (%s)" % id)
	_ok(Online.new_game_id(1794715205, rng) < Online.new_game_id(1794715206, rng), "los ids ordenan cronológicamente")
	_ok(Online.color_of(1000, "creador") == 0 and Online.color_of(1000, "rival") == 1, "par: creador blancas")
	_ok(Online.color_of(1001, "creador") == 1 and Online.color_of(1001, "rival") == 0, "impar: creador negras")
	_ok(Online.is_fresh(100000.0, 110000.0), "latido reciente")
	_ok(not Online.is_fresh(100000, 200000.0), "latido viejo")
	_ok(not Online.is_fresh(null, 1.0), "sin latido")
	_ok(Online.parse_http_date("Sun, 15 Nov 2026 04:00:00 GMT") == 1794715200000.0, "fecha HTTP")
	_ok(Online.parse_http_date("basura") < 0.0, "fecha HTTP rota")

	var rooms := {"private": {"creador": "host", "ritmo": "5+3", "latido": 100000, "privada": true}, "public": {"creador": "host", "ritmo": "5+3", "latido": 100000}, "other": {"creador": "other", "ritmo": "5+3", "latido": 100000, "privada": true}, "stale": {"creador": "host", "ritmo": "5+3", "latido": 1, "privada": true}, "rhythm": {"creador": "host", "ritmo": "3+0", "latido": 100000, "privada": true}}
	_ok(Online.spaces_of(rooms, "guest", 110000.0, {}) == {"5+3": ["public"]}, "revancha: no aparece en búsqueda pública")
	_ok(Online.rematch_candidates(rooms, "host", "5+3", 110000.0) == ["private"], "revancha: solo anfitrión, ritmo y latido correctos")
	var rematch_doc := {"creador": "host", "ritmo": "5+3", "soloRival": "guest", "revanchaDe": id}
	_ok(Online.rematch_matches(rematch_doc, "guest", "host", id, "5+3"), "revancha: ambos jugadores y partida anterior correctos")
	_ok(not Online.rematch_matches(rematch_doc, "stranger", "host", id, "5+3"), "revancha: rechaza tercero")
	_ok(not Online.rematch_matches(rematch_doc, "guest", "host", "previous-other", "5+3"), "revancha: rechaza partida anterior distinta")
	rematch_doc["rival"] = "guest"
	_ok(not Online.rematch_matches(rematch_doc, "guest", "host", id, "5+3"), "revancha: no reutiliza sala ocupada")

	# SSE en trozos
	var a := Online.sse_push("", "event: put\ndata: {\"path\":\"/\",\"da")
	_ok((a["events"] as Array).is_empty(), "SSE: trozo incompleto")
	var b := Online.sse_push(str(a["buffer"]), "ta\":{\"a\":1}}\n\nevent: keep-alive\ndata: null\n\nevent: patch\r\ndata: {\"path\":\"/x\",\"data\":{\"b\":2}}\r\n\r\n")
	var evs: Array = b["events"]
	_ok(evs.size() == 3 and str(evs[0]["event"]) == "put" and str(evs[1]["event"]) == "keep-alive" and str(evs[2]["event"]) == "patch", "SSE: tres eventos")
	_ok(int((evs[0]["data"] as Dictionary)["data"]["a"]) == 1, "SSE: datos del put")

	# Copia local
	var t: Variant = null
	t = Online.apply_event(t, {"event": "put", "data": {"path": "/", "data": {"creador": "a"}}})
	t = Online.apply_event(t, {"event": "patch", "data": {"path": "/", "data": {"rival": "b", "unidoEn": 7}}})
	t = Online.apply_event(t, {"event": "put", "data": {"path": "/jugadas/0", "data": "e2e4"}})
	t = Online.apply_event(t, {"event": "put", "data": {"path": "/jugadas/1", "data": "e7e5"}})
	var d: Dictionary = t
	_ok(str(d["creador"]) == "a" and str(d["rival"]) == "b" and int(d["unidoEn"]) == 7, "put y patch")
	_ok(Online.moves_of(t) == ["e2e4", "e7e5"], "jugadas en orden")
	t = Online.apply_event(t, {"event": "put", "data": {"path": "/jugadas/1", "data": null}})
	_ok(Online.moves_of(t) == ["e2e4"], "borrar una jugada")
	_ok(Online.moves_of({"jugadas": ["e2e4", "e7e5"]}) == ["e2e4", "e7e5"], "jugadas como array")
	_ok(Online.moves_of({"jugadas": {"0": "e2e4", "2": "g1f3"}}) == ["e2e4"], "sin huecos")
	t = Online.apply_event(t, {"event": "put", "data": {"path": "/", "data": null}})
	_ok(t == null, "put nulo en la raíz vacía todo")

	# Quién juega con qué
	var doc := {"creador": "a", "rival": "b", "unidoEn": 1001}
	_ok(Online.color_for(doc, "a") == 1 and Online.color_for(doc, "b") == 0, "color de cada jugador")
	_ok(Online.color_for(doc, "x") == -1, "un tercero no juega")
	_ok(Online.color_for({"creador": "a"}, "a") == -1, "sin rival no hay color")

	# Espacios (ritmos)
	for r in ["0+0", "5+3", "10+5", "15+10", "20+0", "30+0", "1+0", "180+60", "7+2"]:
		_ok(Online.rhythm_ok(r), "ritmo válido " + r)
	for r in ["", "5", "0+3", "181+0", "5+61", "05+3", "-1+0", "5+3+1", "a+b", "5 +3"]:
		_ok(not Online.rhythm_ok(r), "ritmo no válido «%s»" % r)
	_ok(Online.rhythm_parts("15+10") == [15, 10] and Online.rhythm_parts("basura") == [0, 0], "partes del ritmo")
	_ok(Online.SPACES.all(func(r: String) -> bool: return Online.rhythm_ok(r)), "los espacios fijos son válidos")
	# War Chess: los mismos ritmos con una «w» delante, en espacios aparte.
	for r in ["w0+0", "w5+3", "w180+60"]:
		_ok(Online.rhythm_ok(r) and Online.is_war(r), "espacio de War Chess " + r)
	for r in ["ww5+3", "W5+3", "x5+3", "w", "w0+3", "5+3w"]:
		_ok(not Online.rhythm_ok(r), "espacio no válido «%s»" % r)
	_ok(Online.rhythm_parts("w15+10") == [15, 10] and Online.rhythm_label("w20+0") == Online.rhythm_label("20+0"), "un espacio de War Chess tiene el reloj de su ritmo")
	_ok(Online.space_of("5+3", true) == "w5+3" and Online.space_of("w5+3", false) == "5+3" and Online.space_of("w5+3", true) == "w5+3", "espacio de un ritmo en cada modalidad")
	_ok(not Online.is_war("5+3") and Online.space_label("5+3") == "5+3" and Online.space_label("w5+3") == "War Chess · 5+3", "nombre del espacio")

	# Reloj por las pulsaciones (5+3: 300 000 ms y 3 000 por jugada); el rival entra en t = 1 000 000
	var base := 300000.0
	var inc := 3000.0
	var c0 := Online.clock_state({"unidoEn": 1000000}, base, inc)
	_ok(c0["left"] == [base, base] and int(c0["side"]) == 0 and float(c0["since"]) == 1000000.0 and int(c0["presses"]) == 0, "reloj al empezar: corre el de blancas")
	var c1 := Online.clock_state({"unidoEn": 1000000, "pulsos": {"0": 1010000, "1": 1030000}}, base, inc)
	_ok(c1["left"] == [base - 10000.0 + inc, base - 20000.0 + inc] and int(c1["side"]) == 0 and float(c1["since"]) == 1030000.0 and int(c1["flag"]) == -1, "dos pulsaciones: cada uno gasta lo suyo y suma el incremento")
	var c2 := Online.clock_state({"unidoEn": 1000000, "pulsos": [1010000, 1030000, 1040000]}, base, inc)
	_ok(int(c2["side"]) == 1 and int(c2["presses"]) == 3, "pulsaciones como array")
	var c3 := Online.clock_state({"unidoEn": 0, "pulsos": {"0": 310000}}, base, inc)
	_ok(int(c3["flag"]) == 0, "pulsar después de agotar el tiempo: pierde por tiempo")
	var c4 := Online.clock_state({"unidoEn": 0, "pulsos": {"0": 10000, "2": 20000}}, base, inc)
	_ok(int(c4["presses"]) == 1, "pulsaciones sin huecos")

	# Pulsación perdida (21/12/2026): reintentos con espera creciente y detección de no confirmada
	_ok(Online.write_backoff_s(0) == 0.5 and Online.write_backoff_s(1) == 1.0 and Online.write_backoff_s(2) == 2.0, "espera creciente entre reintentos")
	_ok(Online.write_backoff_s(10) == 8.0 and Online.WRITE_TRIES >= 5, "espera con tope y reintentos de sobra")
	_ok(Online.press_unconfirmed(1, 1) and Online.press_unconfirmed(1, 0), "pulsación que no consta en el servidor")
	_ok(not Online.press_unconfirmed(1, 2) and not Online.press_unconfirmed(-1, 0), "pulsación confirmada o ninguna pendiente")

	# Abandono sin reloj (21/12/2026): 4 minutos sin mover, aviso en el último minuto, mover reinicia
	var ab0 := Online.untimed_abandon_state({"listo": 1000000}, 1000000.0 + 239000.0)
	_ok(int(ab0["side"]) == 0 and bool(ab0["warn"]) and not bool(ab0["claimable"]), "primera jugada: a los 3:59 avisa pero aún no se puede reclamar")
	var ab1 := Online.untimed_abandon_state({"listo": 1000000}, 1000000.0 + 240000.0)
	_ok(bool(ab1["claimable"]) and int(ab1["side"]) == 0, "primera jugada: a los 4:00 negras pueden reclamar")
	var ab2 := Online.untimed_abandon_state({"listo": 1000000, "jugadas": {"0": "e2e4"}, "pulsos": {"0": 1100000}}, 1100000.0 + 180000.0)
	_ok(int(ab2["side"]) == 1 and bool(ab2["warn"]) and not bool(ab2["claimable"]), "tras e4 le toca a negras: aviso a los 3 minutos de su turno")
	var ab3 := Online.untimed_abandon_state({"listo": 1000000, "jugadas": {"0": "e2e4", "1": "e7e5"}, "pulsos": {"0": 1100000, "1": 1400000}}, 1400000.0 + 1000.0)
	_ok(int(ab3["side"]) == 0 and not bool(ab3["warn"]) and not bool(ab3["claimable"]) and float(ab3["left_ms"]) > 230000.0, "mover reinicia la cuenta")
	var ab4 := Online.untimed_abandon_state({"listo": 1000000, "jugadas": {"0": "e2e4"}}, 9999999.0)
	_ok(not bool(ab4["known"]) and not bool(ab4["claimable"]), "jugada de app antigua sin marca: no se reclama hasta sellarla")
	var ab5 := Online.untimed_abandon_state({"jugadas": ["e2e4", "e7e5"], "pulsos": [1100000, 1200000]}, 1200000.0 + 240000.0)
	_ok(bool(ab5["claimable"]) and int(ab5["side"]) == 0, "marcas como array también valen")

	# Quién espera en cada espacio
	var rows := {
		"20261116-100000-aaaaaa": {"creador": "u1", "latido": 990000, "ritmo": "5+3"},
		"20261116-100001-bbbbbb": {"creador": "u2", "latido": 995000, "ritmo": "5+3"},
		"20261116-100002-cccccc": {"creador": "u3", "latido": 995000, "ritmo": "7+2"},
		"20261116-100003-dddddd": {"creador": "yo", "latido": 995000, "ritmo": "5+3"},
		"20261116-100004-eeeeee": {"creador": "u4", "latido": 900000, "ritmo": "5+3"},
		"20261116-100005-ffffff": {"creador": "malo", "latido": 995000, "ritmo": "0+0"},
		"20261116-100006-gggggg": {"creador": "u5", "latido": 995000, "ritmo": "0+0", "no": {"yo": true}},
		"20261116-100007-hhhhhh": {"creador": "u6", "latido": 995000, "ritmo": "99999+0"},
		"20261116-100008-iiiiii": {"creador": "u7", "latido": 995000},
		"20261116-100009-jjjjjj": {"creador": "u8", "latido": 995000, "ritmo": "w5+3"},
	}
	var sp := Online.spaces_of(rows, "yo", 1000000.0, {"malo": "Malo"})
	_ok(sp.get("5+3", []) == ["20261116-100000-aaaaaa", "20261116-100001-bbbbbb"], "5+3: dos esperando, la más antigua primero")
	_ok(sp.get("7+2", []) == ["20261116-100002-cccccc"], "espacio personalizado")
	_ok(not sp.has("0+0"), "sin las de bloqueados ni las de quien me ha bloqueado")
	_ok(sp.get("w5+3", []) == ["20261116-100009-jjjjjj"], "las de War Chess, en su propio espacio (no en 5+3)")
	_ok(sp.size() == 3, "sin la mía, las viejas ni las de ritmo raro (%s)" % str(sp))
	_ok(Online.spaces_of(null, "yo", 0.0, {}).is_empty(), "sin partidas en espera")
	# «¿Sigues ahí?»: el límite depende del ritmo
	_ok(Online.idle_limit_ms(0.0) == 180000.0, "sin reloj: 3 minutos")
	_ok(Online.idle_limit_ms(300000.0) == 60000.0 and Online.idle_limit_ms(600000.0) == 120000.0, "5+3 → 1 min, 10+5 → 2 min")
	_ok(Online.idle_limit_ms(1800000.0) == 300000.0 and Online.idle_limit_ms(10800000.0) == 300000.0, "30 min o más → 5 min")
	_ok(Online.idle_limit_ms(60000.0) == 60000.0, "1 minuto → al menos 1 min")
	var o: Online = Online.new()
	o.phase = "playing"
	o.uid = "a"
	o.rival_uid = "b"
	o.my_color = 0
	o.base_ms = 0.0
	o._applied = 1
	o._track_turn()
	_ok(o.on_move() == 1 and o.idle_ms(0) == 0.0, "sin reloj, tras mi jugada le toca al rival")
	o._turn_at = Time.get_ticks_msec() - 200000
	_ok(o.idle_ms(1) >= 200000.0, "lleva más de 3 minutos sin jugar")
	o._check_extras({"creador": "a", "rival": "b", "sigo": {"b": 123456}})
	_ok(o.idle_ms(1) < 1000.0, "«Sigo aquí» del rival: vuelve a contar desde cero")
	var got := []
	o.ended.connect(func(reason: String, winner: int) -> void: got.append([reason, winner]))
	o._check_fin({"fin": {"tipo": "abandono", "pierde": 1, "de": "a", "t": 1}})
	_ok(got == [["ausencia", 0]] and o.phase == "ended", "fin por abandono: gana el que lo reclama")
	o.free()
	# Bloqueados al abrir: por rutas («no/<uid>»), que es lo que dejan las reglas; los 50 últimos.
	var bl := {}
	for i in 60:
		bl["u%d" % i] = "Jugador %d" % i
	var row := Online.blocked_row(bl)
	_ok(row.size() == 50 and row.has("no/u59") and not row.has("no/u9") and row["no/u10"] == true, "bloqueados: 50 últimos, como rutas no/<uid>")
	_ok(not row.has("no") and Online.blocked_row({}).is_empty(), "nunca la lista entera «no» (daba 401)")
	for pair: Array in [["1+0", "bullet"], ["2+1", "bullet"], ["3+0", "blitz"], ["5+3", "blitz"], ["8+0", "general"], ["10+5", "general"], ["30+0", "general"], ["0+0", "general"], ["w5+3", ""]]:
		_ok(Online.rating_pool(pair[0]) == pair[1], "bolsa ELO " + str(pair[0]))
	var chat := Online.new()
	chat.phase = "playing"
	chat.game_id = "fixture"
	chat.uid = "a"
	chat.rival_uid = "b"
	var chat_now := chat._server_now()
	for chat_doc: Variant in [null, [], {}, {"listo": "invalid"}, {"listo": 0}, {"listo": chat_now - 86401000}, {"listo": chat_now, "fin": {}}]:
		chat._sse_tree = chat_doc
		_ok(not chat.chat_allowed() and not chat.chat_ready(), "chat: cerrado sin partida activa y vigente: " + str(chat_doc))
	chat._sse_tree = {"listo":chat_now, "chatConsent":{"a":true}}
	_ok(chat.chat_allowed() and not chat.chat_ready(), "chat: espera el consentimiento del rival")
	chat._sse_tree["chatConsent"]["b"] = true
	_ok(chat.chat_ready(), "chat: disponible con ambos consentimientos")
	chat._sse_tree = null
	_ok(not chat.chat_ready(), "chat: se deshabilita al perder el documento SSE")
	chat._sse_tree = {"listo":chat_now, "chatConsent":{"a":true,"b":true}}
	chat.blocked["b"] = "rival"
	_ok(not chat.chat_allowed(), "chat: el bloqueo impide el acceso")
	chat.free()
	_ok(OnlineChat.clean_text("  Hola  ") == "Hola", "chat: texto simple")
	_ok(OnlineChat.clean_text("¡IDIOTA!") == "" and OnlineChat.clean_text("eres imbécil") == "", "chat: filtro ofensivo")
	_ok(OnlineChat.clean_text("Computadora") == "Computadora", "chat: sin falsos positivos por subcadena")
	_ok(OnlineChat.clean_text("https://example.com") == "" and OnlineChat.clean_text("123456789") == "", "chat: enlaces y números personales no permitidos")
	var voice := AudioStreamWAV.new()
	voice.mix_rate = 16000
	voice.format = AudioStreamWAV.FORMAT_16_BITS
	var pcm := PackedByteArray()
	pcm.resize(16000 * 2)
	for j in 16000:
		pcm.encode_s16(j * 2, int(sin(j / 20.0) * 10000))
	voice.data = pcm
	var encoded := OnlineChat.encode_voice(voice)
	var decoded := OnlineChat.decode_voice(encoded)
	_ok(decoded != null and decoded.mix_rate == 8000 and decoded.data.size() == 16000, "chat: voz PCM se comprime en formato acotado y reproducible")
	_ok(OnlineChat.decode_voice("AAAA") == null and OnlineChat.decode_voice("A".repeat(128004)) == null, "chat: audio vacío/grande rechazado")
	_ok(OnlineChat.read_rows({"m00":{"kind":"text","body":"hola","t":2},"m60":{"kind":"text","body":"fuera","t":2}}, false).size() == 1, "chat: límite de mensajes")
	await _test_abandon_claim()
	await _test_seed_client()
	print("%d comprobaciones, %d fallos" % [hechos, fallos])
	if fallos == 0:
		print("TODO OK")
	quit(1 if fallos > 0 else 0)


func _ok(cond: bool, nombre: String) -> void:
	hechos += 1
	if not cond:
		fallos += 1
		print("FALLO: " + nombre)
