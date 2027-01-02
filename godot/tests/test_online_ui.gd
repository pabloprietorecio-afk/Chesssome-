extends SceneTree
## La partida online en la demo, sin red: pantalla de búsqueda, empezar con negras, jugada del rival que llega,
## jugada propia, abandono del rival. (La red se prueba aparte, contra Firebase.)
## Uso: godot --headless --path godot -s tests/test_online_ui.gd

var fallos := 0
var hechos := 0


class AlertBridge extends Object:
	var status := ""
	var config := ""
	var here := ""
	var taps := 0

	func rivalAlerts(data: String) -> void:
		config = data
		status = "pending" if data != "" else ""

	func rivalDiagnostics() -> String:
		return "FCM|1700000000|1700000000"

	func rivalStatus() -> String:
		return status

	var playing := false

	func rivalPlaying(value: bool) -> void:
		playing = value

	func rivalHere(id: String, rhythm: String, _player: String) -> bool:
		here = id + "|" + rhythm
		return true

	func rivalTap() -> String:
		taps += 1
		return ""


func _test_alerts(demo: Control) -> void:
	# La simulación sí enumera sus métodos, a diferencia del puente Java.
	var source := FileAccess.get_file_as_string("res://demo/demo.gd")
	_ok(not source.is_empty() and not source.contains('has_method("rival'), "no usar introspección para @UsedByGodot")
	if Engine.has_singleton("EsperaOnline"):
		return
	var bridge := AlertBridge.new()
	Engine.register_singleton("EsperaOnline", bridge)
	var previous := [demo.online.uid, demo.online._id_token, demo.online._expires_at]
	demo.online.uid = "local"
	demo.online._id_token = "prueba"
	demo.online._expires_at = Time.get_unix_time_from_system() + 3600
	_ok(demo._configure_alerts(true, {}) == "" and bridge.config != "", "se pide la suscripción al activar")
	_ok(int(JSON.parse_string(bridge.config).gap) == -1, "modo inteligente predeterminado")
	demo._notify_waiting({"20+0": ["partida"]})
	_ok(bridge.here == "", "no avisar mientras se activa")
	for pair in [["pending", "Activando…"], ["ok", "Avisos activos"], ["denied", "Sin permiso"], ["error", "Reintentar"]]:
		bridge.status = pair[0]
		var tile: Button = demo._alert_tile()
		_ok(_first_label(tile) == Loc.t(pair[1]) and tile.find_child("AlertStatus", true, false) != null, "insignia y texto: " + pair[1])
		tile.free()
	bridge.status = "ok"
	demo._notify_waiting({"20+0": ["partida"]})
	_ok(bridge.here == "partida|20+0", "se anuncia el rival de 20 minutos")
	bridge.here = ""
	demo._notify_waiting({"20+0": ["partida"]})
	_ok(bridge.here == "", "no repetir la misma sala en cada sondeo")
	demo._open_alerts()
	_ok(_find_button(demo.progress, "Inteligente") != null, "selector inteligente en la pantalla de avisos")
	var diagnostics := false
	for label in demo.progress.find_children("*", "Label", true, false):
		if label.text.contains("Firebase"):
			diagnostics = true
	_ok(diagnostics, "mostrar origen de la última notificación")
	demo.alert_tick = 0
	demo.alert_check = Time.get_ticks_msec() + 20000
	demo._alert_tick()
	_ok(bridge.taps == 1, "se consulta el toque en la notificación")
	var old := [demo.mode, demo.game_state]
	demo.mode = "game"
	demo.game_state = "play"
	demo._alert_tick()
	_ok(bridge.playing, "silenciar durante la partida")
	demo.mode = old[0]
	demo.game_state = old[1]
	demo._alert_tick()
	_ok(not bridge.playing, "reanudar tras la partida")
	demo._configure_alerts(true, {"gap": 15})
	_ok(int(JSON.parse_string(bridge.config).gap) == 15, "intervalo fijo opcional")
	demo._configure_alerts(true, {"gap": -1})
	demo._configure_alerts(false, {})
	_ok(bridge.config == "" and not demo._alerts_enabled(), "se cancela la suscripción")
	demo.online.uid = previous[0]
	demo.online._id_token = previous[1]
	demo.online._expires_at = previous[2]
	Engine.unregister_singleton("EsperaOnline")
	bridge.free()


class LobbyDouble extends Online:
	var calls: Array[String] = []

	func request(_method: HTTPClient.Method, path: String, _body: Variant = null, _query: String = "") -> Dictionary:
		calls.append(path)
		return {"status": 200, "json": true, "sent": 0.0, "recv": 0.0}


func _test_parked_search() -> void:
	var probe := LobbyDouble.new()
	probe.uid = "a"
	probe._role = "creador"
	probe.phase = "waiting"
	probe.game_id = "fixture"
	probe.parked = true
	var events: Array[String] = []
	probe.ready_offer.connect(func() -> void: events.append("offer"))
	probe.started.connect(func(_color: int) -> void: events.append("started"))
	var paired := {"creador": "a", "rival": "b", "unidoEn": probe._server_now(),
		"confirmarRival": true}
	probe._sse_tree = paired
	probe._on_tree()
	probe._on_tree()
	_ok(events == ["offer"] and not probe.calls.has("partidas/fixture/listo"), "aviso único sin arrancar el reloj")
	await probe.accept_ready()
	_ok(probe.calls.has("partidas/fixture/confirmados/a"), "se registra solo la confirmación propia")
	paired["confirmados"] = {"a": true}
	probe._on_tree()
	_ok(not probe.calls.has("partidas/fixture/listo") and events == ["offer"], "aceptar uno solo no inicia")
	paired["confirmados"]["b"] = true
	probe._on_tree()
	_ok(probe.calls.has("partidas/fixture/listo") and events == ["offer"], "dos confirmaciones piden inicio al servidor")
	paired["listo"] = probe._server_now()
	probe._on_tree()
	_ok(events == ["offer", "started"] and not probe.parked, "el reloj solo se activa al leer el inicio compartido")
	probe.free()


func _test_parked_ui(demo: Control) -> void:
	demo.online.set_process(false)
	demo.online.phase = "waiting"
	demo.online.game_id = "fixture"
	demo.online_space = "10+5"
	demo.online_busy = true
	demo._open_online()
	await _frames(1)
	_ok(demo._wait_park_button.visible and not demo._wait_park_button.disabled, "volver al menú disponible al abrir la sala")
	_ok(_find_button(demo.progress, "Cancelar búsqueda") != null, "cancelar separado de volver al menú")
	_ok(UiIcons.texture("wait_menu") != null and UiIcons.texture("wait_ready") != null and UiIcons.texture("wait_cancel") != null, "tres iconos de espera importados")
	demo._wait_park_button.pressed.emit()
	await _frames(2)
	_ok(demo.progress_kind == "home" and demo.online.parked and demo.online.game_id == "fixture", "volver conserva sala y ritmo")
	_ok(_find_button(demo.progress, "Buscando rival") != null, "tarjeta de búsqueda en el menú")
	demo._open_course()
	await _frames(2)
	var tutorial_screen: Control = demo.progress
	var tutorial_mode: String = demo.mode
	demo.online._sse_tree = {"unidoEn": demo.online._server_now(), "confirmarRival": true}
	demo.online._ready_offered = true
	demo.online.ready_offer.emit()
	await _frames(2)
	_ok(demo.progress == tutorial_screen and demo.mode == tutorial_mode, "el aviso no sustituye la pantalla del curso")
	_ok(demo._ready_play.visible and not demo._ready_play.disabled and demo._ready_timer.text.contains("30"), "aviso con cuenta atrás y Jugar ahora")
	_ok(demo._waiting_ad_blocked(), "la confirmación de rival bloquea el banner de espera")
	demo.online._ready_offered = false
	demo.online.parked = false
	demo.online.phase = "idle"
	demo.online.game_id = ""
	demo.online._sse_tree = null
	demo.online_busy = false
	demo._sync_online_offer()
	demo.online.set_process(true)
	demo._open_home()


## Medición real de los contenedores de Godot (no una estimación por número de textos).
func _test_compact_lobby(demo: Control) -> void:
	var old_size: Vector2 = demo.size
	var old_pos: Vector2 = demo.position
	var old_lang := Loc.language
	var old_name: String = demo.online_name
	var old_spaces: Dictionary = demo.online_spaces
	var old_spaces_ok: bool = demo.online_spaces_ok
	var old_blocked: Dictionary = demo.online_blocked
	var old_avatar: String = demo.avatar
	var old_texture: Texture2D = demo._avatar_tex
	var old_alert: Dictionary = demo.rival_alert.duplicate()
	var old_polling: bool = demo._lobby_polling
	var old_war: bool = demo.online_war
	demo.online_name = "Oso"
	demo.online_spaces = {"5+3": 2}
	demo.online_spaces_ok = true
	demo.online_blocked = {"fake": "Rival"}
	demo.avatar = "foto"
	demo._avatar_tex = ImageTexture.create_from_image(Image.create(8, 8, false, Image.FORMAT_RGBA8))
	demo.rival_alert.on = true
	demo.rival_alert.until = 0
	var bridge: AlertBridge = null
	if not Engine.has_singleton("EsperaOnline"):
		bridge = AlertBridge.new()
		bridge.status = "ok"
		Engine.register_singleton("EsperaOnline", bridge)
	demo._lobby_polling = true # No se consulta Firebase en esta prueba de interfaz.
	var old_token: String = demo.lichess._token
	var old_lichess_name: String = demo.lichess.username
	for linked in [false, true]:
		demo.lichess._token = "test-token" if linked else ""
		demo.lichess.username = "JugadorPrueba" if linked else ""
		for screen in [Vector2(1080, 1920), Vector2(1080, 2400)]:
			demo.size = screen
			for lang in Loc.LANGUAGES:
				Loc.apply(lang)
				for war in [false, true]:
					demo.online_war = war
					demo._open_online()
					if linked:
						demo._apply_linked_ratings(demo.progress.find_child("LobbyLichessRatings", true, false), {"bullet": {"r": 1805, "provisional": true}, "rapid": {"r": 1922, "provisional": false}})
					await _frames(8)
					var scroll: ScrollContainer = demo.progress_scroll
					var bar := scroll.get_v_scroll_bar()
					var viewport := scroll.get_global_rect()
					var visible_all := bar.max_value <= bar.page + 1.0
					var overview := demo.progress.find_child("EloOverview", true, false) as Control
					visible_all = visible_all and viewport.grow(1.0).encloses(overview.get_global_rect())
					for button in demo.progress.find_children("*", "Button", true, false):
						if button == _find_button(demo.progress, Loc.t("Volver")):
							continue
						visible_all = visible_all and viewport.grow(1.0).encloses(button.get_global_rect())
						for label in button.find_children("*", "Label", true, false):
							visible_all = visible_all and button.get_global_rect().grow(1.0).encloses(label.get_global_rect())
					_ok(visible_all, "sala compacta sin scroll ni recortes: %s %s war=%s linked=%s (%.0f/%.0f)" % [str(screen), lang, str(war), str(linked), bar.max_value, bar.page])
	# Composición aireada de la propuesta, sin accesos adicionales de perfil.
	demo.online_blocked = {}
	demo.avatar = ""
	demo.online_spaces = {}
	demo.size = Vector2(1080, 2400)
	for lang in Loc.LANGUAGES:
		Loc.apply(lang)
		demo._open_online()
		demo._apply_linked_ratings(demo.progress.find_child("LobbyLichessRatings", true, false), {"bullet": {"r": 1500}, "rapid": {"r": 1350, "provisional": false}})
		await _frames(8)
		var bar: VScrollBar = demo.progress_scroll.get_v_scroll_bar()
		_ok(bar.max_value <= bar.page + 1.0, "sala naranja alta completa: " + lang)
	demo.online_blocked = {"fake": "Rival"}
	demo.avatar = "foto"
	demo.online_spaces = {"5+3": 2}
	demo.online.rating_profiles = {"bullet": {"r": 1401, "provisional": false}}
	demo._open_online()
	await _frames(8)
	var overview := demo.progress.find_child("EloOverview", true, false) as Control
	var external := overview.find_child("LobbyLichessRatings", true, false) as VBoxContainer
	demo._apply_linked_ratings(external, {"bullet": {"r": 1805, "provisional": true}, "rapid": {"r": 1922, "provisional": false}})
	_ok(overview.find_child("ACW_bullet", true, false).text == "1401" and overview.find_child("Lichess_bullet", true, false).text == "1805?" and overview.find_child("Lichess_rapid", true, false).text == "1922", "sala: ambas escalas visibles e independientes")
	_ok(overview.find_child("Lichess_blitz", true, false).text == "—", "sala: no inventa ELO externo ausente")
	var table := overview.find_child("LobbyRatingPanel", true, false) as PanelContainer
	_ok(table != null and (table.get_theme_stylebox("panel") as StyleBoxFlat).corner_radius_top_left > 0, "sala: panel común de las dos clasificaciones")
	for prefix in ["ACW_", "Lichess_"]:
		for key in (["bullet", "blitz", "general"] if prefix == "ACW_" else ["bullet", "blitz", "rapid"]):
			var value := overview.find_child(prefix + key, true, false) as Label
			_ok(value != null and value.get_theme_font_size("font_size") <= 42, "sala: puntuación compacta " + prefix + key)
	var own_value := overview.find_child("ACW_bullet", true, false) as Label
	var external_value := overview.find_child("Lichess_bullet", true, false) as Label
	_ok(own_value.get_theme_color("font_color") == demo._lobby_color("accent") and external_value.get_theme_color("font_color") == demo._lobby_color("blue"), "sala: naranja propio y azul de Lichess")
	demo._apply_linked_ratings(external, {})
	_ok(external.get_node("ExternalRatingStatus").visible and external.get_node("ExternalRatingStatus").text == Loc.t("ELO no disponible"), "sala: informa cuándo falla la consulta")
	demo.lichess._token = ""
	demo.lichess.username = ""
	demo._lichess_account_changed()
	_ok(demo.progress.find_child("LobbyLichessRatings", true, false) == null and _find_button(demo.progress, Loc.t("Conectar Lichess")) != null, "sala: tras desvincular no muestra datos anteriores y permite conectar")
	demo.lichess._token = old_token
	demo.lichess.username = old_lichess_name
	demo.online.rating_profiles.clear()

	Loc.apply("es")
	demo.online_war = true
	demo._open_online()
	await _frames(8)
	_ok(_find_button(demo.progress, "Mis partidas") != null and _find_button(demo.progress, "Buscar en Lichess") != null and _find_button(demo.progress, "Cambiar mi nombre") != null, "todos los accesos principales siguen visibles")
	_ok(_find_button(demo.progress, "Jugadores bloqueados: 1") != null, "bloqueados a la vista")
	var rules := _find_button(demo.progress, "Normas de las partidas online")
	_ok(rules != null, "normas a la vista")
	if rules != null:
		rules.pressed.emit()
		await _frames(3)
		_ok(demo.progress_kind == "online_rules" and _has_text(demo.progress, "War Chess:"), "las reglas completas de War Chess siguen accesibles")
		demo._leave_progress()
		_ok(demo.progress_kind == "online", "volver de las normas regresa al lobby")
	demo.size = old_size
	demo.position = old_pos
	Loc.apply(old_lang)
	demo.online_name = old_name
	demo.online_spaces = old_spaces
	demo.online_spaces_ok = old_spaces_ok
	demo.online_blocked = old_blocked
	demo.avatar = old_avatar
	demo._avatar_tex = old_texture
	demo.rival_alert = old_alert
	if bridge != null:
		Engine.unregister_singleton("EsperaOnline")
		bridge.free()
	demo._lobby_polling = old_polling
	demo.online_war = old_war
	demo._close_online()


## Partidas simuladas, con los mismos contenedores de una partida real: no conexiones a Lichess.
func _test_live_game_elo(demo: Control) -> void:
	var old_size: Vector2 = demo.size
	var old_pos: Vector2 = demo.position
	var old_lang := Loc.language
	var old_name: String = demo.online_name
	var old_rival: Dictionary = demo.online_rival
	var old_pair: Dictionary = demo.online.rating_pair
	var old_lichess := [demo.lichess.username, demo.lichess.rival_name, demo.lichess.my_rating, demo.lichess.rival_rating, demo.lichess.my_provisional, demo.lichess.rival_provisional, demo.lichess.clock, demo.lichess.rated]
	Loc.apply("es")
	demo.lichess.username = "JugadorPropio"
	demo.lichess.rival_name = "satrancada"
	demo.lichess.my_rating = 1338
	demo.lichess.rival_rating = 1358
	demo.lichess.my_provisional = false
	demo.lichess.rival_provisional = true
	demo.lichess.clock = [10, 0]
	demo.lichess.rated = true
	for screen in [Vector2(1080, 1920), Vector2(1080, 2400)]:
		demo.size = screen
		for color in [0, 1]:
			demo._lichess_started(color)
			await _frames(20)
			var source: Label = demo.card_body.find_child("GameEloSource", true, false)
			var clock: ChessClock = demo.chess_clock
			_ok(source != null and source.text == "ELO Lichess", "partida del servicio externo: origen del ELO explícito")
			_ok(clock.labels == ["JugadorPropio", "satrancada"] and clock.ratings == ["1338", "1358?"], "ambos nombres y ELO integrados, sin invertir al cambiar de color")
			clock._setup_camera()
			var name_fs := clock._front_font_size(clock.labels[0], clock.label_font, 0.072, 0.52, 0.482, 0.73, 0.98)
			var elo_fs := clock._front_font_size("ELO " + clock.ratings[0], clock.label_font, 0.09, 0.73, 0.47, 0.94, 0.95)
			var front_w := (clock._p(clock._front3(1.0, 1.0)) - clock._p(clock._front3(0.0, 1.0))).length()
			_ok(name_fs >= 30 and elo_fs >= 30 and front_w >= 650.0, "nombre y ELO de tamaño legible dentro del reloj: %s color=%d (%d/%d, ancho %.0f)" % [str(screen), color, name_fs, elo_fs, front_w])
			_ok(demo.card_scroll.get_global_rect().grow(1.0).encloses(clock.get_global_rect()), "reloj entero y visible")
			var bar: VScrollBar = demo.card_scroll.get_v_scroll_bar()
			_ok(bar.max_value <= bar.page + 1.0, "partida Lichess sin scroll: %s" % str(screen))

	# Los nombres se ajustan conservando los caracteres reales y el provisional; no se traduce un alias.
	demo.lichess.username = "WWWWWWWWWWWWWWWWWWWW"
	demo.lichess.rival_name = "Sin reloj"
	demo.lichess.my_rating = 0
	demo._lichess_started(1)
	await _frames(20)
	var clock: ChessClock = demo.chess_clock
	clock._setup_camera()
	var long_fs := clock._front_font_size(clock.labels[0], clock.label_font, 0.072, 0.52, 0.482, 0.73, 0.98)
	var short_fs := clock._front_font_size("Oso", clock.label_font, 0.072, 0.52, 0.482, 0.73, 0.98)
	_ok(clock.labels[0] == demo.lichess.username and long_fs < short_fs, "el alias largo ajusta su tamaño")
	_ok(clock.labels[1] == "Sin reloj" and clock.ratings[0] == "—", "nombre sin alterar, rating ausente no inventado")

	# Mismo HUD con el rating de A Chess Way, nunca mezclado con Lichess.
	demo.game["lichess"] = false
	demo.game["ranked"] = true
	demo.online_name = "Oso"
	demo.online_rival = {"nombre": "Otro"}
	demo.online.rating_pair = {"mine": {"r": 1499, "provisional": true}, "rival": {"r": 1625, "provisional": false}}
	demo._refresh(false)
	await _frames(12)
	var source: Label = demo.card_body.find_child("GameEloSource", true, false)
	clock = demo.chess_clock
	_ok(source.text == "ELO online" and clock.labels == ["Oso", "Otro"], "reloj propio: nombres de A Chess Way")
	_ok(clock.ratings == ["1499?", "1625"], "reloj propio: ELO de la pareja del servidor")
	demo.online.rating_pair["rival"]["r"] = 1626
	demo._online_rating_changed()
	await _frames(8)
	_ok(demo.chess_clock.ratings[1] == "1626", "el reloj se actualiza al recibir el rating del servidor")

	# Resultado Lichess: distinto del ELO propio, con el dato de cada bando.
	demo.game["lichess"] = true
	demo.game["ranked"] = false
	demo.game["lichess_id"] = "test-lichess"
	demo.game["lichess_rated"] = true
	demo.lichess.game_id = "test-lichess"
	demo.lichess.result_rating_state = "pending"
	var result_card: Control = demo._game_score_row()
	_ok(_has_text(result_card, "ELO pendiente de confirmación") and result_card.find_child("RatingDelta", true, false) == null, "resultado pendiente sin delta inventado")
	result_card.free()
	demo.lichess.result_rating = {"mine": {"before": 1336, "after": 1345, "delta": 9}, "rival": {"before": 1326, "after": 1318, "delta": -8}}
	demo.lichess.result_rating_state = "rated"
	result_card = demo._game_score_row()
	_ok(_has_text(result_card, "ELO Lichess") and _has_text(result_card, "ELO de A Chess Way sin cambios"), "resultado: ambas clasificaciones inequívocas")
	_ok(_has_text(result_card.get_node("LichessMine"), "1336") and _has_text(result_card.get_node("LichessMine"), "1345") and _has_text(result_card.get_node("LichessMine"), "+9"), "resultado: mi ELO anterior, nuevo y ganancia")
	_ok(_has_text(result_card.get_node("LichessRival"), "1326") and _has_text(result_card.get_node("LichessRival"), "1318") and _has_text(result_card.get_node("LichessRival"), "-8"), "resultado: rival anterior, nuevo y pérdida real")
	result_card.free()
	# Un final sin ganador no se guarda ni se presenta como tablas.
	demo.lichess.result_rating_state = "pending"
	demo.lichess.result_rating = {}
	demo._lichess_ended("pending", -2)
	await _frames(3)
	_ok(demo.game_state == "over" and _has_text(demo.card_body, "Resultado pendiente de confirmación"), "resultado: el tablero se detiene sin anunciar tablas")
	_ok(not is_instance_valid(demo._game_elo_popup) and not demo._can_show_game_elo(), "resultado: sin popup de tablas ni ELO prematuros")
	demo._lichess_ended("unavailable", -2)
	_ok(_has_text(demo.card_body, "Resultado sin confirmar"), "resultado: un fallo de consulta no se transforma en tablas")
	# Se comprueban los textos de los cuatro resultados oficiales en la UI.
	demo.game_color = 1
	for scenario in [
		["outoftime", 1, 1, "Al rival se le ha acabado el tiempo: ¡has ganado!"],
		["resign", 1, 1, "Tu rival se ha rendido: ¡has ganado!"],
		["outoftime", 0, -1, "Se te ha acabado el tiempo."],
		["outoftime", -1, 0, "Se acabó el tiempo, pero no queda material para dar mate: tablas."],
	]:
		demo._lichess_ended(scenario[0], scenario[1])
		_ok(demo.game_won == scenario[2] and demo.game_result == scenario[3], "resultado: " + scenario[3])
	demo._close_game_elo_popup()
	demo._game_elo_seen_serial = -1
	# La ventana se abre una vez, se actualiza sin parpadear y puede volver a abrirse.
	demo.game_state = "over"
	demo.game_won = 1
	demo.lichess.result_rating_state = "pending"
	demo.lichess.result_rating = {}
	demo._refresh(false)
	await _frames(12)
	var overlay: Control = demo._game_elo_popup
	_ok(is_instance_valid(overlay) and _has_text(overlay, "ELO pendiente de confirmación"), "resultado: ventana flotante automática mientras se espera el recibo")
	demo.lichess.result_rating = {"mine": {"before": 1336, "after": 1345, "delta": 9}, "rival": {"before": 1326, "after": 1318, "delta": -8}}
	demo.lichess.result_rating_state = "rated"
	demo._lichess_result_rating_changed("test-lichess")
	await _frames(8)
	_ok(demo._game_elo_popup == overlay and _has_text(overlay, "+9") and _has_text(overlay, "-8"), "resultado: el recibo actualiza la misma ventana")
	for screen in [Vector2(1080, 1920), Vector2(1080, 2400)]:
		demo.size = screen
		demo._refresh(false)
		await _frames(12)
		var rendered: PanelContainer = overlay.find_child("EloGlass", true, false)
		var glass := rendered.get_theme_stylebox("panel") as StyleBoxFlat
		_ok(glass.bg_color.a < 1.0 and glass.bg_color.a > 0.70 and glass.corner_radius_top_left > 0 and demo.get_global_rect().grow(1.0).encloses(rendered.get_global_rect()), "resultado flotante translúcido e íntegro " + str(screen))
		var all := true
		for label in rendered.find_children("*", "Label", true, false):
			all = all and rendered.get_global_rect().grow(1.0).encloses(label.get_global_rect())
		_ok(all, "resultado: todas las cifras legibles dentro de la ventana " + str(screen))
	_ok(demo.card_body.find_child("LichessResult", true, false) == null, "resultado no vuelve a colocar el bloque en la tarjeta blanca")
	overlay.find_child("DismissGameElo", true, false).pressed.emit()
	await _frames(3)
	demo._refresh(false)
	_ok(not is_instance_valid(demo._game_elo_popup), "resultado: cerrar no vuelve a abrir la ventana automáticamente")
	demo.card_body.find_child("OpenGameElo", true, false).pressed.emit()
	await _frames(3)
	_ok(is_instance_valid(demo._game_elo_popup) and _has_text(demo._game_elo_popup, "+9"), "resultado: se puede reabrir el recibo cuando se quiera")
	demo._close_game_elo_popup()
	await _frames(3)
	# Comprobar la variante oscura con una derrota y una variación cero del rival.
	var old_dark: bool = demo.dark
	demo.dark = true
	demo.game_won = -1
	demo.lichess.result_rating = {"mine": {"before": 1345, "after": 1336, "delta": -9}, "rival": {"before": 1318, "after": 1318, "delta": 0}}
	demo._open_game_elo_popup()
	await _frames(8)
	var loss_overlay: Control = demo._game_elo_popup
	_ok(_has_text(loss_overlay, "Has perdido") and _has_text(loss_overlay, "-9") and _has_text(loss_overlay, "0"), "ventana oscura: derrota, signo de pérdida y cero confirmado")
	var dark_glass := (loss_overlay.find_child("EloGlass", true, false) as PanelContainer).get_theme_stylebox("panel") as StyleBoxFlat
	_ok(dark_glass.bg_color.a < 1.0 and dark_glass.bg_color.r < 0.4, "ventana oscura: superficie azulada y translúcida")
	demo._close_game_elo_popup()
	demo.dark = old_dark
	await _frames(3)
	# La puntuación propia utiliza la misma ventana con su propia fuente.
	demo.game["lichess"] = false
	demo.game["ranked"] = true
	demo.game["rating_id"] = "popup-ranked"
	demo.online.rating_receipts["popup-ranked"] = {"state": "rated", "before": 1500, "after": 1514}
	demo.game_won = 1
	demo._open_game_elo_popup()
	await _frames(8)
	_ok(_has_text(demo._game_elo_popup, "ELO · A Chess Way") and _has_text(demo._game_elo_popup, "+14") and not _has_text(demo._game_elo_popup, "ELO Lichess"), "ventana propia: recibo del servidor y no el ELO externo")
	demo._close_game_elo_popup()
	demo.game["ranked"] = false
	demo.game["lichess"] = true
	await _frames(3)
	demo.game["lichess_id"] = "otra"
	result_card = demo._game_score_row()
	_ok(result_card.find_child("RatingDelta", true, false) == null, "no arrastrar variaciones de otra partida")
	result_card.free()
	demo._leave_game()
	demo.size = old_size
	demo.position = old_pos
	demo.online_name = old_name
	demo.online_rival = old_rival
	demo.online.rating_pair = old_pair
	demo.lichess.username = old_lichess[0]
	demo.lichess.rival_name = old_lichess[1]
	demo.lichess.my_rating = old_lichess[2]
	demo.lichess.rival_rating = old_lichess[3]
	demo.lichess.my_provisional = old_lichess[4]
	demo.lichess.rival_provisional = old_lichess[5]
	demo.lichess.clock = old_lichess[6]
	demo.lichess.rated = old_lichess[7]
	Loc.apply(old_lang)


func _test_chat_ui(demo: Control) -> void:
	var original: Online = demo.online
	var mock := LobbyDouble.new()
	demo.online = mock
	mock.phase = "playing"
	mock.game_id = "chat_fixture"
	mock.uid = "a"
	mock.rival_uid = "b"
	var previous: bool = demo.kids
	demo.kids = false
	# Antes de llegar el primer evento SSE, pulsar el chat no debe causar un error.
	mock._sse_tree = null
	demo._open_online_chat()
	_ok(not demo._chat_is_open(), "chat: no abre antes de recibir la partida")
	demo._chat_tick()
	mock._sse_tree = {"listo": mock._server_now(), "chatConsent":{"a":true,"b":true}}
	demo._open_online_chat()
	_ok(demo._chat_is_open() and is_instance_valid(demo._chat_input) and is_instance_valid(demo._chat_mic), "adulto: chat separado con texto y micrófono")
	demo._chat_rows = [{"kind":"text","mine":false,"body":"Hola","slot":0,"t":1}]
	demo._chat_draw()
	_ok(demo._chat_list.get_child_count() == 2 and (demo._chat_list.get_child(0) as Label).text.ends_with("Hola"), "chat: el mensaje se muestra sin interpretar")
	var row: HBoxContainer = demo._rival_tools()
	_ok(row.get_child_count() == 5, "adulto: gestos y chat son botones separados")
	row.free()
	demo._close_confirm()
	demo.kids = true
	demo._open_online_chat()
	_ok(not demo._chat_is_open(), "Kids: no abre chat libre")
	row = demo._rival_tools()
	_ok(row.get_child_count() == 4, "Kids conserva gestos y Tu tiempo")
	row.free()
	demo.kids = previous
	demo._chat_reset()
	demo.online = original
	mock.free()


func _initialize() -> void:
	var demo: Control = (load("res://demo/demo.tscn") as PackedScene).instantiate()
	demo.use_settings = false
	# La sala se alimenta con datos simulados en todo este test; un sondeo real
	# puede reemplazarlos de forma asíncrona (p. ej. el ritmo 7+2).
	demo._lobby_polling = true
	root.add_child(demo)
	await _frames(5)
	# La cuenta es simulada: se comprueba la presentación sin conectar a Lichess.
	var saved_lichess := [demo.lichess._token, demo.lichess.username]
	demo.lichess._token = ""
	demo.lichess.username = ""
	demo.online.rating_profiles = {"bullet": {"r": 1401, "provisional": false}, "blitz": {"r": 1552, "provisional": true}, "general": {"r": 1603, "provisional": false}}
	demo._open_my_games()
	var ratings: VBoxContainer = demo.progress.find_child("PlayerRatings", true, false)
	_ok(ratings != null and ratings.find_child("ACW_bullet", true, false).text == "1401" and ratings.find_child("ACW_blitz", true, false).text == "1552?", "perfil: ELO propio por modalidad y provisional")
	_ok(ratings.find_child("Lichess_bullet", true, false) == null, "perfil: sin ELO externo cuando no hay cuenta vinculada")
	demo.lichess._token = "test-token"
	demo.lichess.username = "JugadorPrueba"
	demo._lichess_account_changed()
	var external: VBoxContainer = ratings.find_child("ExternalRatingStatus", true, false).get_parent()
	demo._apply_linked_ratings(external, {"bullet": {"r": 1805, "provisional": true}, "rapid": {"r": 1922, "provisional": false}})
	_ok(ratings.find_child("Lichess_bullet", true, false).text == "1805?" and ratings.find_child("Lichess_rapid", true, false).text == "1922", "perfil: muestra ELO oficial por ritmo junto al ELO propio")
	_ok(ratings.find_child("ACW_bullet", true, false).text == "1401" and ratings.find_child("Lichess_blitz", true, false).text == "—", "perfil: el ELO externo no altera el propio ni rellena datos ausentes")
	demo._apply_linked_ratings(external, {})
	_ok(ratings.find_child("ExternalRatingStatus", true, false).text == Loc.t("ELO no disponible"), "perfil: comunica fallo de la consulta externa")
	demo.lichess._token = ""
	demo.lichess.username = ""
	demo._lichess_account_changed()
	_ok(ratings.find_child("Lichess_bullet", true, false) == null, "perfil: al desvincular desaparece el ELO externo")
	demo.lichess._token = saved_lichess[0]
	demo.lichess.username = saved_lichess[1]
	demo.online.rating_profiles.clear()
	demo._close_progress()
	_test_alerts(demo)
	await _test_parked_search()
	await _test_parked_ui(demo)
	await _test_compact_lobby(demo)
	await _test_live_game_elo(demo)
	_test_chat_ui(demo)
	demo._open_online_home()
	await _frames(3)
	_ok(demo.progress_kind == "online", "la pantalla «Partida online» se abre")
	demo.online_busy = true
	demo._open_online()
	await _frames(3)
	_ok(demo.progress_kind == "online", "la pantalla de búsqueda se abre")
	# Entra un rival y nos tocan las negras: mueve primero él.
	demo.game_log = {"partidas": [], "rivales": {}}
	demo.online_rival = {"nombre": "Prueba", "juego": {"r": 1500, "rd": 80, "n": 20}}
	demo.sound_on = true
	demo._online_started(1)
	await _frames(3)
	_ok(demo.mode == "game" and bool(demo.game.get("online", false)), "empieza la partida online")
	_ok(demo.game_state == "think" and not demo.view.interactive, "con negras, espera al rival")
	# Sin red: una sola pregunta muestra la espera real y habilita el mismo botón.
	var ab_old: Array = [demo.online.phase, demo.online.ranked, demo.online.my_color, demo.online.base_ms, demo.online._sse_tree, demo.online.rival_alive_at]
	demo.online.phase = "playing"
	demo.online.ranked = true
	demo.online.my_color = 1
	demo.online.base_ms = 0.0
	demo.online._sse_tree = {"listo": demo.online._server_now() - 230000.0}
	demo.online.rival_alive_at = 0
	demo._ping_at = Time.get_ticks_msec() - demo.PING_SILENT_MS - 1
	demo._ping_told = false
	demo._ping_tick()
	_ok(is_instance_valid(demo._abandon_button) and demo._abandon_button.disabled, "abandono: no ofrece un botón que el servidor rechazaría")
	demo.online._sse_tree["listo"] = demo.online._server_now() - 241000.0
	demo._update_abandon_button()
	_ok(is_instance_valid(demo._abandon_button) and not demo._abandon_button.disabled, "abandono: se habilita sin volver a preguntar")
	demo.online.rival_alive_at = maxi(1, Time.get_ticks_msec())
	demo._ping_tick()
	_ok(not is_instance_valid(demo._abandon_button) and demo._ping_at == -1, "abandono: respuesta tardía cancela la reclamación")
	demo._close_thinking()
	demo._close_idle_offer()
	demo.online.phase = ab_old[0]
	demo.online.ranked = ab_old[1]
	demo.online.my_color = ab_old[2]
	demo.online.base_ms = ab_old[3]
	demo.online._sse_tree = ab_old[4]
	demo.online.rival_alive_at = ab_old[5]
	demo.game_clocked = true
	demo.online.base_ms = 300000.0
	demo.online._clock = {"presses": 0}
	demo.view.tapped.emit("locked")
	_ok(not is_instance_valid(demo._rival_clock_notice), "sin aviso mientras el rival piensa")
	demo.online._applied = 1
	demo._online_move("e2e4")
	_ok(not demo.view.interactive and not is_instance_valid(demo._rival_clock_notice), "espera sin aviso hasta intentar jugar")
	demo.view.tapped.emit("locked")
	var notice: PanelContainer = demo._rival_clock_notice
	_ok(is_instance_valid(notice) and not demo.view.interactive, "avisa sin permitir mover antes de la pulsación")
	demo.view.tapped.emit("locked")
	_ok(demo._rival_clock_notice == notice, "los toques repetidos no apilan avisos")
	demo.online._clock = {"presses": 1, "left": [300000.0, 300000.0], "since": demo.online._server_now(), "side": 1}
	demo._online_clock_changed()
	await _frames(3)
	_ok(not is_instance_valid(notice), "al cambiar el turno desaparece el aviso")
	demo.game_clocked = false
	demo.online._clock = {}
	demo.online.base_ms = 0.0
	demo.online._applied = 0
	_ok(demo.game_state == "play" and demo.view.interactive, "llega la jugada del rival y nos toca")
	_ok(str(demo.view.board.chess.fen()).begins_with("rnbqkbnr/pppppppp/8/8/4P3/8/PPPP1PPP/RNBQKBNR b"), "el tablero muestra e4")
	demo._online_move("a7a5")
	await _frames(2)
	_ok(demo.game_state == "play" and demo.game_moves.size() == 1, "una jugada ilegal del rival se ignora")
	# Jugada propia (sin red: Online.play devuelve false sin sesión, la partida sigue en local).
	demo.view.show_move("e7e5")
	demo._game_move("e7e5")
	await _frames(3)
	_ok(demo.game_state == "think" and not demo.view.interactive, "tras mover, espera al rival")
	demo._online_ended("abandoned", 1)
	await _frames(3)
	_ok(demo.game_state == "over" and demo.game_won == 1, "si el rival abandona, ganamos")
	_ok(demo._game_rated and demo._rating_before == 1500 and demo._rating_after > 1500, "victoria online: sube la puntuación")
	_ok(demo.sfx_player.stream == load("res://sounds/ui/online_win.ogg"), "melodía de victoria")
	await create_timer(1.3).timeout
	var result: Node = demo.card_body.find_child("GameScore", true, false)
	_ok(result != null and result.get_node("RatingValue").text == str(demo._rating_after), "el contador llega a la puntuación del historial")
	_ok(result != null and _first_label(result.get_node("RatingDelta")).begins_with("+"), "ganancia con signo positivo")
	demo.sfx_player.stop()
	demo._refresh()
	_ok(not demo.sfx_player.playing and demo.game_log.partidas.size() == 1, "redibujar no repite ni sonido ni registro")
	demo._leave_game()
	await _frames(3)

	# War Chess online (Pablo, 17-11): modalidad en la lista de espacios; sus espacios llevan una «w» delante.
	demo.online_busy = false
	demo.online_name = "Prueba"
	demo.online_war = false
	demo._open_online()
	await _frames(3)
	var btn := _find_button(demo.progress, "Avísame")
	_ok(btn != null and btn.get_index() % 2 == 1, "Avísame está en la columna derecha")
	if btn != null:
		btn.pressed.emit()
		await _frames(3)
		_ok(demo.progress_kind == "online_alerts", "abre los filtros de aviso")
		demo._alert_hour(-1, "start")
		_ok(demo.alert_edit.start == 23 and not demo.rival_alert.on, "editar y volver no activa avisos")
		demo._open_online()
		await _frames(3)
	var local := preload("res://core/local_actions.gd")
	for q in ["Avísame", "Avísame cuando haya un rival", "Pon el tablero de mármol", "Empieza una partida en Medio 2", "Activa el sonido", "Muéstrame mis estadísticas", "Juega e4", "No me avises más"]:
		_ok(local.parse(q, {"legal":["e4=e2e4"]}).size() == 1, "orden local: " + q)
	_ok(local.parse("activa el sonido y pon el tema oscuro", {}).size() == 2, "orden múltiple sin IA")
	_ok(local.parse("activa el sonido y recomienda un plan", {}).is_empty(), "sin ejecución parcial")
	_ok(local.parse("juega e4", {}).is_empty(), "no inventa jugadas")
	var before: int = demo.coach.calls
	demo._open_assistant()
	demo.ask_text = "activa el sonido"
	demo._send_to_assistant()
	_ok(demo.sound_on and demo.coach.calls == before, "sin llamada remota")
	var modes := _buttons_named(demo.progress, ["Clásica", "War Chess"])
	_ok(modes.size() == 2, "«Clásica» y «War Chess» en «Partida online»")
	_ok(_space_labels(demo.progress).has("5+3") and not _space_labels(demo.progress).has("w5+3"), "en Clásica, los espacios de siempre")
	modes[1].emit_signal("pressed")
	await _frames(3)
	_ok(demo.online_war, "War Chess elegido")
	var wl := _space_labels(demo.progress)
	_ok(wl.has("w5+3") and wl.has("w0+0") and not wl.has("5+3"), "en War Chess, sus espacios (%s)" % str(wl))
	demo.online_spaces = {"w7+2": 1, "9+0": 1}
	demo._open_online()
	await _frames(3)
	wl = _space_labels(demo.progress)
	_ok(wl.has("w7+2") and not wl.has("9+0"), "los personalizados, solo los de su modalidad")
	demo.online_spaces = {}
	demo.online_busy = true
	demo.online_space = "w5+3"
	demo._open_online()
	await _frames(2)
	_ok(_has_text(demo.progress, "War Chess · 5+3"), "buscando rival: «Espacio War Chess · 5+3»")
	demo.online.rhythm = "w0+0"
	demo.online.base_ms = 0.0
	demo.online.inc_ms = 0.0
	demo._online_started(1)
	await _frames(3)
	_ok(demo.mode == "game" and str(demo.game.get("variant", "")) == "war" and demo.view.board.chess is WarChess, "empieza una partida online de War Chess")
	_ok(str(demo.game.get("title", "")) == "War Chess online", "titulada «War Chess online»")
	demo._online_move("g1g1")
	await _frames(3)
	_ok(demo.game_moves.size() == 1 and (demo.view.board.chess as WarChess).spent[Chess.sq_index("g1")] == 1, "llega un blindaje del rival (g1g1) y se aplica")
	_ok(str(demo.game_note).contains("blindado"), "con su nota: %s" % demo.game_note)
	_ok(demo.game_state == "play" and demo.view.interactive, "y me toca")
	demo.view.board.select(Chess.sq_index("g8"))
	demo.view._sync_armor_button()
	_ok(demo.view._armor_button.visible, "puedo blindar en la partida online")
	demo._online_ended("abandoned", 1)
	await _frames(3)
	_ok(demo.game_state == "over", "la partida de War Chess online termina")
	_ok(not demo._game_rated and demo.card_body.find_child("RatingDelta", true, false) == null, "War Chess no muestra puntos ficticios")
	demo._leave_game()
	demo.online_busy = false
	demo.online_war = false
	await _frames(3)

	# Partida con reloj (5+3), sin red: lo que diría la base de datos se pone a mano.
	var on: Online = demo.online
	on.rhythm = "5+3"
	on.base_ms = 300000.0
	on.inc_ms = 3000.0
	on.phase = "playing"
	on.my_color = 1
	on._applied = 0
	var t0: float = on._server_now() - 5000.0
	on._clock = Online.clock_state({"unidoEn": t0}, 300000.0, 3000.0)
	demo.press_clock = true
	demo._online_started(1)
	await _frames(3)
	_ok(demo.game_clocked and demo.game_state == "think", "con reloj y negras, espera al rival")
	_ok(absf(float(demo.game_clock[0]) - 295000.0) < 2000.0 and absf(float(demo.game_clock[1]) - 300000.0) < 1.0, "corre el reloj de blancas desde que entró el rival (%s)" % str(demo.game_clock))
	on._applied = 1
	demo._online_move("e2e4")
	await _frames(2)
	_ok(demo.game_state == "think" and not demo.view.interactive, "se ve su jugada, pero hasta que pulse su reloj no me toca")
	on._clock = Online.clock_state({"unidoEn": t0, "pulsos": {"0": t0 + 4000.0}}, 300000.0, 3000.0)
	demo._online_clock_changed()
	await _frames(2)
	_ok(demo.game_state == "play" and demo.view.interactive, "pulsa su reloj y me toca")
	demo.view.show_move("e7e5")
	demo._game_move("e7e5")
	await _frames(2)
	_ok(demo.game_state == "press", "con pulsado a mano, tras mover toca pulsar el reloj")
	demo.online_rival = {"nombre": "Prueba", "juego": {"r": 1500, "rd": 80, "n": 20}}
	on.phase = "ended" # que no intente escribir en la red
	on._clock = Online.clock_state({"unidoEn": t0 - 400000.0, "pulsos": {"0": t0 - 399000.0}}, 300000.0, 3000.0)
	await _frames(3)
	_ok(demo.game_state == "over" and demo.game_won == -1, "si se me acaba el tiempo, pierdo (%s, %d)" % [demo.game_state, demo.game_won])
	_ok(demo._game_rated and demo._rating_after < demo._rating_before, "derrota por tiempo: baja la puntuación")
	_ok(demo.sfx_player.stream == load("res://sounds/ui/online_loss.ogg"), "melodía de derrota")
	_ok(demo._rating_after == roundi(GameLog.game_rating(demo.game_log).r), "el nivel final coincide con Mis partidas")
	demo._leave_game()
	await _frames(2)

	demo.online.rhythm = "0+0"
	demo.online.base_ms = 0.0
	demo._online_started(1)
	demo._online_move("e2e4")
	demo.game_state = "over"
	demo.game_won = 0
	demo.game_result = "Tablas"
	demo._refresh()
	_ok(demo.sfx_player.stream == load("res://sounds/ui/online_draw.ogg"), "melodía neutra de tablas")
	demo._leave_game()
	await _frames(2)

	demo.sfx_player.stop()
	demo.sound_on = false
	demo.online_rival = {"nombre": "Sin nivel"}
	demo._online_started(1)
	demo._online_move("e2e4")
	demo._game_resign()
	_ok(demo._game_rated and demo._rating_after < demo._rating_before and demo.card_body.find_child("RatingDelta", true, false) != null, "rendirse ante un debutante descuenta puntos")
	_ok(not demo.sfx_player.playing, "la derrota respeta el silencio")
	demo.sound_on = true
	demo._leave_game()
	await _frames(2)

	demo.online_rival = {"nombre": "Debutante"}
	demo._online_started(1)
	demo._online_move("e2e4")
	demo.view.show_move("e7e5")
	demo._game_move("e7e5")
	await _frames(3)
	demo._online_ended("abandoned", 1)
	await _frames(3)
	_ok(demo._game_rated and demo._rating_after > demo._rating_before, "el abandono de un rival sin nivel suma puntos")
	_ok(demo.card_body.find_child("RatingDelta", true, false) != null and demo._rating_after == roundi(GameLog.game_rating(demo.game_log).r), "la tarjeta muestra el cambio del historial")
	demo._leave_game()
	await _frames(2)

	# Espacios: el rival que espera en 5+3 se ve en verde; el personalizado aparece en la lista.
	demo.online_name = "Prueba"
	demo.online_spaces = {"5+3": 2, "7+2": 1}
	demo.online_spaces_ok = true
	demo._open_online()
	await _frames(3)
	var labels: Array = []
	for b: Node in demo.progress.find_children("*", "Button", true, false):
		if b.has_meta("label"):
			labels.append(str(b.get_meta("label")))
	_ok(labels.has("5+3") and labels.has("7+2") and labels.has("0+0") and labels.has("otro"), "los espacios en la lista (%s)" % str(labels))
	_ok(demo._rhythm_kind("5+3")[0] == "Blitz" and demo._rhythm_kind("10+5")[0] == "Rápida" and demo._rhythm_kind("30+0")[0] == "Clásica", "tipo de partida por su duración")
	_ok(demo.progress.find_child("EloOverview", true, false) != null, "ELO destacado en el acceso online")
	demo._render_rating({"r": 1658, "n": 10, "provisional": false, "rank": 4, "history": [{"at": 1, "r": 1500}, {"at": 2, "r": 1658}], "top": [{"name": "Pablo", "r": 1658, "rank": 4}]}, true)
	await _frames(2)
	_ok(_has_text(demo.progress, "1658") and _has_text(demo.progress, "Pablo"), "clasificación con datos de servidor")
	demo.game = {"online": true, "ranked": true, "rating_id": "test-ranked"}
	demo.online.rating_receipts["test-ranked"] = {"state": "rated", "before": 1658, "after": 1676}
	var score: Control = demo._game_score_row()
	_ok(score.find_child("RatingDelta", true, false) != null and _has_text(score, "+18") and _has_text(score, "ELO · A Chess Way"), "tarjeta ELO aplica el recibo del servidor propio")
	_ok(score.find_child("ACWMine", true, false) != null and not _has_text(score, "ELO Lichess"), "resultado propio: píldora violeta y ninguna cifra externa")
	score.free()
	demo._close_online()
	await _frames(2)
	print("%d comprobaciones, %d fallos" % [hechos, fallos])
	if fallos == 0:
		print("TODO OK")
	quit(1 if fallos > 0 else 0)


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _ok(cond: bool, nombre: String) -> void:
	hechos += 1
	if not cond:
		fallos += 1
		print("FALLO: " + nombre)


func _buttons_named(n: Node, labels: Array) -> Array:
	var out: Array = []
	for l: String in labels:
		var b := _find_button(n, Loc.t(l))
		if b != null:
			out.append(b)
	return out


func _find_button(n: Node, text: String) -> Button:
	if n is Button and _first_label(n) == text:
		return n
	for c in n.get_children():
		var b := _find_button(c, text)
		if b != null:
			return b
	return null


func _first_label(n: Node) -> String:
	if n is Label:
		return (n as Label).text
	for c in n.get_children():
		var t := _first_label(c)
		if t != "":
			return t
	return ""


## Espacios a la vista (meta «label» de cada tesela).
func _space_labels(n: Node) -> Array:
	var out: Array = []
	if n is Button and n.has_meta("label"):
		out.append(str(n.get_meta("label")))
	for c in n.get_children():
		out.append_array(_space_labels(c))
	return out


func _has_text(n: Node, text: String) -> bool:
	if n is Label and (n as Label).text.contains(text):
		return true
	for c in n.get_children():
		if _has_text(c, text):
			return true
	return false
