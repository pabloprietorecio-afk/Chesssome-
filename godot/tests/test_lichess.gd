extends SceneTree
## Prueba de la parte pura del cliente de Lichess (core/lichess.gd): PKCE, URL de autorización,
## vuelta OAuth, stream NDJSON, cuerpo del seek, estado de partida y relojes. Sin red ni cuentas:
## la partida real se prueba con la cuenta del jugador.
## Uso: godot --headless --path godot -s tests/test_lichess.gd

var fallos := 0
var hechos := 0


class ProfileMock extends Lichess:
	var response := {"code": 200, "body": '{"username":"Pablo","perfs":{"rapid":{"rating":1700}}}'}
	var calls := 0
	var change_account := false
	var last_url := ""
	var change_game := false

	func _http(_method: HTTPClient.Method, _url: String, _auth: String, _content_type: String, _body: String) -> Dictionary:
		calls += 1
		last_url = _url
		if change_game:
			leave()
		if change_account:
			username = "Otro"
			_token = "otro"
			_clear_profile_cache()
		return response


func _init() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	var verifier := Lichess.make_verifier(rng)
	_ok(verifier.length() == 64, "verificador PKCE de 64 caracteres")
	# Vector de la RFC 7636 (apéndice B).
	_ok(Lichess.pkce_challenge("dBjftJeZ4CVP-mB92K27uhbUJU1p1r_wW1gFWFOEjXk")
		== "E9Melhoa2OwvFrEMTJguCHaoeK1t8URWbuGJSstw-cM", "reto PKCE S256 (RFC 7636)")
	var url := Lichess.auth_url("http://localhost:8765/callback", "reto", "estado1")
	_ok(url.begins_with("https://lichess.org/oauth?response_type=code"), "URL de autorización")
	_ok(url.contains("scope=board%3Aplay") and url.contains("code_challenge_method=S256")
		and url.contains("state=estado1"), "URL con permiso board:play, PKCE y estado")
	# Lichess rotula la autorización con el origen de la vuelta, no con el client_id
	# (móvil real 22/12/2026): client_id es el dominio y la vuelta com.achessway://.
	_ok(Lichess.CLIENT_ID == "achessway.com" and url.contains("client_id=achessway.com"),
		"client_id de dominio: achessway.com")

	# Vuelta OAuth: petición HTTP del navegador y URL pegada a mano.
	var p := Lichess.parse_query("GET /callback?code=abc123&state=estado1 HTTP/1.1")
	_ok(str(p.get("code", "")) == "abc123" and str(p.get("state", "")) == "estado1", "código de la vuelta local")
	_ok(Lichess.parse_query("sin interrogación").is_empty(), "sin parámetros")
	_ok(str(Lichess.parse_query("http://localhost:8765/callback?error=access_denied").get("error", ""))
		== "access_denied", "autorización denegada")
	# Vuelta Android por el esquema propio de la app (la de localhost no completaba en móvil real).
	var app_uri := Lichess.ANDROID_REDIRECT + "?code=xyz789&state=estado1"
	_ok(Lichess.is_app_callback(app_uri), "vuelta por esquema propio reconocida")
	_ok(Lichess.is_app_callback(Lichess.ANDROID_REDIRECT_LEGACY + "?code=viejo&state=estado1")
		and Lichess.is_app_callback(Lichess.ANDROID_REDIRECT_EXOTIC + "?code=viejo&state=estado1"),
		"vueltas por los esquemas antiguos aceptadas por compatibilidad")
	_ok(not Lichess.is_app_callback("com.achessway://otra?code=x")
		and not Lichess.is_app_callback("achessway://otra?code=x")
		and not Lichess.is_app_callback("com.pabloprieto.chessome://otra?code=x")
		and not Lichess.is_app_callback("https://lichess.org/oauth?code=x"),
		"enlaces ajenos no son la vuelta OAuth")
	var ap := Lichess.parse_query(app_uri)
	_ok(str(ap.get("code", "")) == "xyz789" and str(ap.get("state", "")) == "estado1",
		"código y estado de la vuelta por esquema propio")
	var url_app := Lichess.auth_url(Lichess.ANDROID_REDIRECT, "reto", "estado1")
	_ok(Lichess.ANDROID_REDIRECT == "com.achessway://lichess-callback"
		and url_app.contains("redirect_uri=com.achessway%3A%2F%2Flichess-callback")
		and not url_app.contains("pabloprieto"),
		"URL de autorización con vuelta com.achessway:// (dominio invertido), sin el nombre personal")
	# Página de vuelta local: código grande, botón copiar y sin dar la cuenta por conectada.
	var page := Lichess.callback_page("abc<123")
	_ok(page.contains("abc&lt;123") and page.contains("Copiar el código")
		and page.contains("navigator.clipboard"), "página de vuelta enseña el código escapado")
	_ok(not page.contains("está conectada"), "página de vuelta no da la cuenta por conectada")
	# Regresión 0.1.555: en Android con complemento se elige el esquema propio SIN pasar por
	# has_method (no enumera @UsedByGodot y en el móvil caía a localhost).
	_ok(Lichess.use_app_redirect("Android", true), "Android con complemento: vuelta por esquema propio")
	_ok(not Lichess.use_app_redirect("Android", false)
		and not Lichess.use_app_redirect("Linux", true),
		"sin complemento o fuera de Android: vuelta local")

	# NDJSON en trozos, con líneas vacías de keep-alive.
	var a := Lichess.ndjson_push("", "{\"type\":\"gameStart\",\"game\":{\"id\":\"x1\"}}\n\n{\"type\":\"gameSta")
	_ok((a["lines"] as Array).size() == 1, "NDJSON: primer objeto, resto en el buffer")
	var b := Lichess.ndjson_push(str(a["buffer"]), "te\",\"moves\":\"e2e4\"}\n")
	_ok((b["lines"] as Array).size() == 1 and str(b["lines"][0]["moves"]) == "e2e4", "NDJSON: objeto partido en dos trozos")
	_ok(str(b["buffer"]) == "", "NDJSON: buffer vacío al final")

	# Seek: solo rápidas en adelante.
	_ok(Lichess.seek_body(10, 0, true) == "rated=true&time=10&increment=0&color=random&variant=standard",
		"seek 10+0 con puntos")
	_ok(Lichess.seek_body(5, 3, false).contains("time=10&increment=3"), "seek por debajo de rápidas se corrige a 10")
	_ok(Lichess.seek_body(10, 5, false).begins_with("rated=false"), "seek amistoso 10+5")

	# Perfil externo: solamente puntuaciones oficiales, por modalidad, sin sustituir ausencias.
	var official := Lichess.parse_profile_ratings({"perfs": {
		"bullet": {"rating": 1542, "prov": true}, "blitz": {"rating": 1690},
		"rapid": {"rating": 1811, "prov": false}, "classical": {"rating": 1900},
		"correspondence": {"rating": 2001}, "ultraBullet": {"rating": 1324},
		"puzzle": {"rating": 2222}, "atomic": {"rating": 2100}}})
	_ok(official.size() == 6 and official.bullet == {"r": 1542, "provisional": true}, "perfil Lichess: seis ritmos, conserva el provisional")
	_ok(official.blitz.r == 1690 and official.rapid.r == 1811 and not official.rapid.provisional, "perfil Lichess: no mezcla modalidades")
	_ok(not official.has("puzzle") and not official.has("atomic"), "perfil Lichess: no mezcla táctica ni variantes")
	_ok(Lichess.parse_profile_ratings({"perfs": {"bullet": {"rating": 0}, "rapid": {"rating": "1500"}, "blitz": {"rating": 1500.5}}}).is_empty(), "perfil Lichess: rechaza puntuaciones inválidas")
	_ok(Lichess.parse_profile_ratings({"perfs": {"rapid": {"rating": 1450}}}).size() == 1, "perfil Lichess: no inventa los ritmos ausentes")
	_ok(Lichess.parse_profile_ratings(null).is_empty() and Lichess.parse_profile_ratings({"perfs": []}).is_empty(), "perfil Lichess: respuesta ausente o inválida")

	# gameFull: yo con negras, rival con su rating, reloj 10+5.
	var full := {
		"type": "gameFull", "id": "g1", "rated": true, "speed": "rapid",
		"clock": {"initial": 600000, "increment": 5000},
		"white": {"id": "rivalx", "name": "RivalX", "rating": 1712, "provisional": true},
		"black": {"id": "pablo", "name": "Pablo", "rating": 1600},
		"state": {"type": "gameState", "moves": "e2e4", "wtime": 598000, "btime": 600000,
			"winc": 5000, "binc": 5000, "status": "started"},
	}
	var st := Lichess.parse_state(full, "Pablo")
	_ok(int(st["my_color"]) == 1 and str(st["rival"]) == "RivalX" and int(st["rival_rating"]) == 1712,
		"gameFull: mi color y el rival")
	_ok(int(st["my_rating"]) == 1600 and bool(st["rival_provisional"]) and not bool(st["my_provisional"]), "gameFull: ambos ratings y provisional")
	var white_view := Lichess.parse_state(full, "RivalX")
	_ok(int(white_view["my_rating"]) == 1712 and int(white_view["rival_rating"]) == 1600, "gameFull: ambos ratings jugando con blancas")
	_ok(st["clock"] == [10, 5] and bool(st["rated"]), "gameFull: reloj y con puntos")
	_ok(st["moves"] == ["e2e4"] and st["left"] == [598000.0, 600000.0], "gameFull: jugadas y relojes")
	_ok(not Lichess.is_over(str(st["status"])), "partida en curso")

	# gameState: oferta de tablas de blancas y fin por rendición de negras.
	var gs := {"type": "gameState", "moves": "e2e4 e7e5 g1f3", "wtime": 590000, "btime": 595000,
		"status": "started", "wdraw": true}
	var st2 := Lichess.parse_state(gs, "Pablo")
	_ok((st2["moves"] as Array).size() == 3 and st2["draw"] == [true, false], "gameState: jugadas y oferta de tablas")
	var end := {"type": "gameState", "moves": "e2e4 e7e5", "wtime": 590000, "btime": 595000,
		"status": "resign", "winner": "white"}
	var st3 := Lichess.parse_state(end, "Pablo")
	_ok(Lichess.is_over(str(st3["status"])) and int(st3["winner"]) == 0, "fin por rendición: ganan blancas")
	var draw := {"type": "gameState", "moves": "", "wtime": 600000, "btime": 600000, "status": "draw"}
	_ok(int(Lichess.parse_state(draw, "Pablo")["winner"]) == -1, "tablas sin ganador")
	_ok(Lichess.is_over("aborted") and Lichess.is_over("outoftime") and not Lichess.is_over("created"),
		"estados de fin")

	# Export específico de la partida: el delta real de los dos colores no tiene por
	# qué ser simétrico. No sustituirlo por el rating del perfil ni por el de inicio.
	var exported := {"id": "g1", "rated": true, "status": "resign", "players": {
		"white": {"rating": 1326, "ratingDiff": -8}, "black": {"rating": 1336, "ratingDiff": 9}}}
	var receipt := Lichess.parse_result_rating(exported, "g1", 1)
	_ok(receipt.mine == {"before": 1336, "after": 1345, "delta": 9} and receipt.rival == {"before": 1326, "after": 1318, "delta": -8}, "resultado oficial negras: ambas variaciones independientes")
	receipt = Lichess.parse_result_rating(exported, "g1", 0)
	_ok(receipt.mine.delta == -8 and receipt.rival.delta == 9, "resultado oficial blancas: derrota")
	exported.status = "draw"
	exported.players.white.ratingDiff = 0
	_ok(Lichess.parse_result_rating(exported, "g1", 0).mine.delta == 0, "tablas: cero real no es dato ausente")
	exported.players.black.erase("ratingDiff")
	_ok(not Lichess.parse_result_rating(exported, "g1", 0).has("rival"), "no inventar delta ausente")
	_ok(Lichess.parse_result_rating(exported, "otra", 0).is_empty(), "rechazar recibo de otra partida")
	exported.players.black.ratingDiff = "9"
	_ok(not Lichess.parse_result_rating(exported, "g1", 0).has("rival"), "rechazar variación no numérica")
	exported.rated = false
	_ok(Lichess.parse_result_rating(exported, "g1", 0).is_empty(), "amistosa no muestra variación")
	exported.rated = true
	exported.status = "aborted"
	_ok(Lichess.parse_result_rating(exported, "g1", 0).is_empty(), "anulada sin puntos")
	exported.status = "started"
	_ok(Lichess.parse_result_rating(exported, "g1", 0).is_empty(), "no leer variación antes del fin")

	# El mismo estado outoftime puede ser victoria, derrota o tablas. El export
	# oficial es quien los distingue; un winner ausente en el stream no basta.
	_ok(Lichess.stream_result_outcome("outoftime", -1).is_empty(), "reloj sin ganador en stream: no presumir tablas")
	_ok(Lichess.parse_result_outcome({"id": "otra", "status": "outoftime", "winner": "black"}, "g1").is_empty(), "resultado de otra partida rechazado")
	_ok(Lichess.parse_result_outcome({"id": "g1", "status": "resign"}, "g1").is_empty(), "rendición sin ganador no significa tablas")
	_ok(Lichess.parse_result_outcome({"id": "g1", "status": "outoftime", "winner": "?"}, "g1").is_empty(), "ganador inválido no significa tablas")
	for scenario in [
		{"label": "victoria por tiempo rival", "status": "outoftime", "winner": "black", "mine": 8, "rival": -7, "expected": 1},
		{"label": "victoria por abandono rival", "status": "resign", "winner": "black", "mine": 9, "rival": -8, "expected": 1},
		{"label": "derrota por tiempo propio", "status": "outoftime", "winner": "white", "mine": -8, "rival": 7, "expected": 0},
		{"label": "tablas por tiempo sin mate posible", "status": "outoftime", "mine": 1, "rival": 0, "expected": -1},
	]:
		await _check_official_outcome(scenario)
	await _check_official_outcome({"label": "reloj con stream contradictorio", "status": "timeout", "winner": "black", "stream_winner": "white", "mine": 8, "rival": -7, "expected": 1})
	await _check_official_outcome({"label": "amistosa con abandono", "status": "resign", "winner": "black", "mine": 0, "rival": 0, "expected": 1, "rated": false})
	var missing := ProfileMock.new()
	missing.game_id = "missing"
	missing.my_color = 1
	missing.phase = "playing"
	missing.response = {"code": 429, "body": ""}
	var missing_events := []
	missing.ended.connect(func(reason: String, winner: int) -> void: missing_events.append([reason, winner]))
	missing._on_game({"type": "gameState", "status": "outoftime", "wtime": 0, "btime": 3000})
	_ok(missing_events == [["pending", -2], ["unavailable", -2]] and missing.result_rating.is_empty(), "error API: ni tablas ni ELO inventados")
	missing.free()

	# Relojes: tras e4 le toca a negras y su reloj baja; terminado, no baja ninguno.
	_ok(Lichess.clock_left([598000.0, 600000.0], 1, 1000, 11000, false) == [598000.0, 590000.0],
		"reloj de negras corriendo")
	_ok(Lichess.clock_left([598000.0, 600000.0], 1, 1000, 11000, true) == [598000.0, 600000.0],
		"reloj parado al terminar")
	_ok(Lichess.clock_left([5000.0, 600000.0], 2, 0, 9000, false) == [0.0, 600000.0],
		"reloj a cero sin bajar de cero")

	var client := ProfileMock.new()
	_ok((await client.profile_ratings()).is_empty() and client.calls == 0, "perfil: no consulta sin cuenta vinculada")
	client.username = "Pablo"
	client._token = "prueba"
	_ok((await client.profile_ratings()).rapid.r == 1700 and client.calls == 1, "perfil: lee puntuación de la cuenta autenticada")
	_ok((await client.profile_ratings()).rapid.r == 1700 and client.calls == 1, "perfil: evita peticiones repetidas al navegar")
	client._clear_profile_cache()
	client.change_account = true
	_ok((await client.profile_ratings()).is_empty(), "perfil: descarta respuesta si cambia la cuenta durante la consulta")
	client.change_account = false
	client.username = "Pablo"
	client._token = "prueba"
	client.response = {"code": 429, "body": ""}
	_ok((await client.profile_ratings()).is_empty(), "perfil: tolera límite de consultas")
	var count := client.calls
	_ok((await client.profile_ratings()).is_empty() and client.calls == count, "perfil: respeta pausa de un minuto tras 429")
	# Consulta y publicación de un recibo oficial al recibir el fin del stream.
	client.game_id = "g1"
	client.phase = "playing"
	client.my_color = 1
	client.rated = true
	client.response = {"code": 200, "body": JSON.stringify({"id": "g1", "status": "resign", "rated": true, "winner": "black",
		"players": {"white": {"rating": 1326, "ratingDiff": -8}, "black": {"rating": 1336, "ratingDiff": 9}}})}
	var notifications := []
	client.result_rating_changed.connect(func(id: String) -> void: notifications.append(id))
	client._on_game({"type": "gameState", "status": "resign", "winner": "black"})
	_ok(client.last_url.contains("/game/export/g1?") and client.result_rating_state == "rated" and client.result_rating.mine.delta == 9, "fin del stream: consulta la partida exacta y publica el recibo")
	_ok(notifications == ["g1"], "avisa a la interfaz cuando hay recibo")
	client.leave()
	client.game_id = "g2"
	client.phase = "ended"
	client.response = {"code": 429, "body": ""}
	count = client.calls
	await client._fetch_result_rating("g2", client._gen)
	_ok(client.result_rating_state == "unavailable" and client.result_rating.is_empty() and client.calls == count + 1, "límite API: sin estimación ni reintento inmediato")
	client.game_id = "g3"
	client.phase = "ended"
	client.change_game = true
	await client._fetch_result_rating("g3", client._gen)
	_ok(client.result_rating.is_empty() and client.result_rating_state == "pending", "descarta el resultado cuando se sale de la partida durante la consulta")
	client.free()

	print("test_lichess: %d comprobaciones, %d fallos" % [hechos, fallos])
	if fallos == 0:
		print("TODO OK")
	quit(1 if fallos > 0 else 0)


func _check_official_outcome(scenario: Dictionary) -> void:
	var probe := ProfileMock.new()
	probe.game_id = "g1"
	probe.my_color = 1
	probe.phase = "playing"
	probe.rated = bool(scenario.get("rated", true))
	var exported_game := {"id": "g1", "status": scenario.status, "rated": probe.rated,
		"players": {"white": {"rating": 1353, "ratingDiff": scenario.rival}, "black": {"rating": 1348, "ratingDiff": scenario.mine}}}
	if scenario.has("winner"):
		exported_game["winner"] = scenario.winner
	probe.response = {"code": 200, "body": JSON.stringify(exported_game)}
	var events := []
	probe.ended.connect(func(reason: String, winner: int) -> void: events.append([reason, winner]))
	var stream := {"type": "gameState", "status": scenario.status, "wtime": 0, "btime": 3000}
	if scenario.has("stream_winner"):
		stream["winner"] = scenario.stream_winner
	probe._on_game(stream)
	_ok(events == [["pending", -2], [scenario.status, scenario.expected]], scenario.label + ": resultado oficial sin tablas prematuras")
	if probe.rated:
		_ok(probe.result_rating_state == "rated" and probe.result_rating.get("mine", {}).get("delta") == scenario.mine and probe.result_rating.get("rival", {}).get("delta") == scenario.rival, scenario.label + ": variaciones oficiales exactas")
	else:
		_ok(probe.result_rating_state == "unrated" and probe.result_rating.is_empty(), scenario.label + ": sin ELO")
	_ok(probe.calls == 1 and probe.last_url.contains("/game/export/g1?"), scenario.label + ": una consulta exacta")
	probe.free()


func _ok(cond: bool, what: String) -> void:
	hechos += 1
	if not cond:
		fallos += 1
		printerr("FALLO: " + what)
