extends SceneTree
## Compras (22 nov; dos productos desde el 2 dic): el Tutor IA (suscripción) y las recargas, verificados por el servidor
## (simulado); el juego completo (compra única), solo con Google Play (simulado); la ventana de compras con las dos
## opciones; el rival «Experto» con el juego completo; y lo reembolsado deja de valer.
## Uso: godot --headless --path godot -s tests/test_premium.gd

var fallos := 0
var hechos := 0


class FakePlay extends Object:
	var calls: Array = []
	func conectar() -> void: calls.append("conectar")
	func productos(a: String, b: String) -> void:
		calls.append("productos")
		calls.append("productos:%s|%s" % [a, b])
	func consultar() -> void: calls.append("consultar")
	func comprar(id: String, cuenta: String) -> void: calls.append("comprar:%s:%d" % [id, cuenta.length()])
	func reconocer(t: String) -> void: calls.append("reconocer:" + t)
	func consumir(t: String) -> void: calls.append("consumir:" + t)


func _initialize() -> void:
	var demo: Control = (load("res://demo/demo.tscn") as PackedScene).instantiate()
	demo.use_settings = false
	root.add_child(demo)
	await _frames(4)
	demo.gesture_hint = false
	Premium._loaded = true
	Premium.purchased = false
	Premium.full_owned = false
	Premium.test_on = false
	Premium.server = {}
	var play := FakePlay.new()
	demo.pagos.fake = play
	var server_calls: Array = []
	demo.coach.fake_premium = func(path: String, body: Dictionary) -> Dictionary:
		await process_frame
		server_calls.append(path)
		if path == "/premium/alta":
			return {"premium": true, "quedan": 300, "extra": 0, "gratis": 40, "caduca": int(Time.get_unix_time_from_system() * 1000.0) + 86400000, "mes": 300}
		if path == "/premium/recarga":
			return {"premium": true, "quedan": 300, "extra": 100, "gratis": 40, "caduca": int(Time.get_unix_time_from_system() * 1000.0) + 86400000, "mes": 300}
		return {"premium": false, "quedan": 0, "extra": 0, "gratis": 40, "caduca": 0, "mes": 300}

	# Precios de Google Play.
	demo.pagos._on_connected(true)
	demo.pagos._on_products('[{"id":"tutor_mensual","precio":"2,99 €"},{"id":"juego_completo","precio":"3,99 €"},{"id":"explicaciones_100","precio":"1,99 €"}]')
	_ok(play.calls.has("productos:tutor_mensual,premium_mensual|explicaciones_100,juego_completo") and play.calls.has("consultar") and demo.pagos.prices["tutor_mensual"] == "2,99 €", "al conectar: los cuatro productos, precios y compras pendientes")

	# Acceso visible y accionable en ambos diseños, sin buscarlo en ajustes.
	for screen in [Vector2(1080, 1920), Vector2(1080, 2400)]:
		for style in ["lista", "rejilla"]:
			demo.size = screen
			demo.home_style = style
			demo._open_home()
			await _frames(8)
			var action: Button = demo.progress.find_child("HomePremiumAction", true, false)
			_ok(action != null and demo.progress.get_global_rect().grow(1.0).encloses(action.get_global_rect()) and _has_text(action, "Premium · Quitar anuncios"), "acceso Premium fijo %s %s" % [str(screen), style])
			if action != null:
				action.pressed.emit()
				await _frames(3)
				_ok(_has_text(demo.confirm_node, "Sin anuncios automáticos con Juego completo o Tutor IA. Los anuncios para recompensas son opcionales.") and _order(demo.confirm_node, "Juego completo · 3,99 €", "Tutor IA · 2,99 €/mes"), "explica el beneficio y ambas compras")
				demo._close_confirm()
	demo._open_options()
	await _frames(3)
	_ok(demo.overlay.find_child("OptionsPremiumAction", true, false) != null, "atajo Premium al inicio de las opciones")
	demo._close_options()
	# La ventana (sin explicaciones): las dos opciones, primero el Tutor IA.
	demo._open_premium_offer("premium")
	await _frames(2)
	_ok(_has_text(demo.confirm_node, "Tutor IA · 2,99 €/mes") and _has_text(demo.confirm_node, "Juego completo · 3,99 €") and _has_text(demo.confirm_node, "Restaurar compras"), "ventana con las dos opciones y los precios de Google Play")
	_ok(_order(demo.confirm_node, "Tutor IA · 2,99 €/mes", "Juego completo · 3,99 €"), "sin explicaciones: el Tutor IA sale primero")
	demo._buy("tutor_mensual")
	_ok(play.calls.has("comprar:tutor_mensual:32"), "comprar: abre Google Play con la cuenta anónima")

	# Google Play confirma la compra: el servidor la verifica; después se reconoce.
	await demo.pagos._on_purchases('[{"productos":["tutor_mensual"],"token":"tok-sub","pagada":true,"reconocida":false}]')
	await _frames(2)
	_ok(server_calls.has("/premium/alta") and Premium.tutor() and not Premium.full_game() and play.calls.has("reconocer:tok-sub"), "Tutor IA: el servidor lo verifica, se reconoce y no trae el juego completo")
	_ok(Premium.no_auto_ads(), "la suscripción elimina la publicidad automática")
	var premium_button: Button = demo.progress.find_child("HomePremiumAction", true, false)
	_ok(premium_button != null and _has_text(premium_button, "Premium · Sin anuncios automáticos"), "la etiqueta cambia al comprar sin reiniciar")

	# Recarga: el servidor la apunta y se consume.
	demo._close_confirm()
	await demo.pagos._on_purchases('[{"productos":["explicaciones_100"],"token":"tok-pack","pagada":true,"reconocida":false}]')
	await _frames(2)
	_ok(server_calls.has("/premium/recarga") and int(Premium.server.get("extra", 0)) == 100 and play.calls.has("consumir:tok-pack"), "recarga: el servidor la apunta (100 más) y se consume")

	# Compra pendiente (sin pagar): no se manda al servidor.
	server_calls.clear()
	await demo.pagos._on_purchases('[{"productos":["premium_mensual"],"token":"tok-x","pagada":false,"reconocida":false}]')
	_ok(server_calls.is_empty(), "una compra pendiente de pago no se da por buena")

	# Sin cupo en una pregunta (402): ventana de recarga.
	demo._close_confirm()
	demo.ask_state = "wait"
	demo._on_tutor_answer(demo.run_id, demo._ask_gen, {"_error": 402, "_motivo": "cupo"})
	await _frames(2)
	_ok(demo.confirm_node == demo._premium_offer_node and _has_text(demo.confirm_node, "Has usado las explicaciones de este mes.") and _has_text(demo.confirm_node, "100 explicaciones más · 1,99 €"), "sin cupo: ofrece una recarga")

	# «Experto», con el juego completo: la ventana empieza por él.
	demo._close_confirm()
	Premium.set_status({"premium": false, "tutor": false, "quedan": 0, "extra": 0, "gratis": 0, "caduca": 0, "mes": 200})
	demo._pick_sublevel(Bot.APP_GROUPS)
	await _frames(2)
	_ok(demo._premium_offer_reason == "experto" and demo.confirm_node == demo._premium_offer_node, "«Experto» sin el juego completo: ventana de compras")
	_ok(_order(demo.confirm_node, "Juego completo · 3,99 €", "Tutor IA · 2,99 €/mes"), "«Experto»: el juego completo sale primero")
	demo._close_confirm()

	# El juego completo: lo da Google Play, sin servidor; se reconoce y queda guardado.
	server_calls.clear()
	await demo.pagos._on_purchases('[{"productos":["juego_completo"],"token":"tok-full","pagada":true,"reconocida":false}]')
	await _frames(2)
	_ok(Premium.full_game() and Premium.full_owned and server_calls.is_empty() and play.calls.has("reconocer:tok-full"), "juego completo: sin servidor, se reconoce y vale")
	_ok(not Premium.tutor(), "el juego completo no trae el Tutor IA")
	demo._close_confirm()
	demo._pick_sublevel(Bot.APP_GROUPS)
	await _frames(2)
	_ok(demo.confirm_node != demo._premium_offer_node or demo._premium_offer_reason != "experto" or not is_instance_valid(demo.confirm_node), "con el juego completo, «Experto» no pide nada")
	demo._close_confirm()
	# Sin pagar (pendiente): no vale.
	Premium.set_full(false)
	await demo.pagos._on_purchases('[{"productos":["juego_completo"],"token":"tok-full2","pagada":false,"reconocida":false}]')
	_ok(not Premium.full_owned, "juego completo pendiente de pago: no vale")
	# Restaurar: vuelve; y si Google ya no lo tiene (reembolso), se quita. Una consulta incompleta no quita nada.
	await demo.pagos._on_purchases('[{"productos":["juego_completo"],"token":"tok-full","pagada":true,"reconocida":true}]')
	demo.pagos._on_inventory('[{"productos":["juego_completo"],"token":"tok-full","pagada":true,"reconocida":true}]')
	_ok(Premium.full_owned, "restaurar: el juego completo vuelve")
	demo.pagos._on_purchases('[]')
	_ok(Premium.full_owned, "una lista de compras sin inventario completo no lo quita")
	demo.pagos._on_inventory('[]')
	_ok(not Premium.full_owned and not Premium.full_game(), "reembolsado: deja de valer")

	# Premium antiguo: el servidor da tutor y juego completo mientras dure.
	var later := int(Time.get_unix_time_from_system() * 1000.0) + 86400000
	Premium.set_status({"premium": true, "tutor": true, "juego": true, "quedan": 300, "extra": 0, "gratis": 40, "caduca": later, "mes": 300})
	_ok(Premium.tutor() and Premium.full_game(), "Premium antiguo: tutor y juego completo")
	Premium.set_status({"premium": false, "tutor": false, "juego": true, "quedan": 0, "extra": 0, "gratis": 40, "caduca": 0, "mes": 300})
	_ok(not Premium.full_game(), "Premium antiguo caducado: sin juego completo")

	print("%d comprobaciones, %d fallos" % [hechos, fallos])
	print("TODO OK" if fallos == 0 else "FALLOS: %d de %d" % [fallos, hechos])
	quit(1 if fallos > 0 else 0)


func _has_text(node: Node, text: String) -> bool:
	if node == null:
		return false
	if (node is Label and (node as Label).text.contains(Loc.t(text))) or (node is Button and str(node.get_meta("label", "")).contains(text)):
		return true
	var meta: Variant = node.get_meta("label_node") if node.has_meta("label_node") else null
	if meta is Label and (meta as Label).text.contains(text):
		return true
	for c in node.get_children():
		if _has_text(c, text):
			return true
	return false


## Si el texto `a` sale antes que `b` en la ventana.
func _order(node: Node, a: String, b: String) -> bool:
	var seen: Array = []
	_collect(node, seen)
	var ia := -1
	var ib := -1
	for i in seen.size():
		if ia < 0 and str(seen[i]).contains(a):
			ia = i
		if ib < 0 and str(seen[i]).contains(b):
			ib = i
	return ia >= 0 and ib >= 0 and ia < ib


func _collect(node: Node, out: Array) -> void:
	if node is Label:
		out.append((node as Label).text)
	elif node is Button:
		out.append(str(node.get_meta("label", "")))
	for c in node.get_children():
		_collect(c, out)


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _ok(cond: bool, what: String) -> void:
	hechos += 1
	if not cond:
		fallos += 1
		print("FALLO: " + what)
