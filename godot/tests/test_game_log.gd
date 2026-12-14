extends SceneTree
## Historial de partidas y estadísticas (core/game_log.gd) y el filtro de nombres para jugar online.
## Uso: godot --headless --path godot -s tests/test_game_log.gd

var fallos := 0
var hechos := 0


func _init() -> void:
	var log := {"partidas": [], "rivales": {}}
	var t := 1794700000
	for def: Array in [["u1", "Ana", 1, 0], ["bot:2", "Ordenador · Medio", -1, 1], ["u1", "Ana", 1, 1], ["u2", "Luis", 0, 0], ["u1", "Ana", 1, 0]]:
		t += 60
		GameLog.add(log, {"fecha": t, "tipo": "ordenador" if str(def[0]).begins_with("bot:") else "online", "rival_id": def[0], "rival_nombre": def[1], "color": def[3], "resultado": def[2], "motivo": "", "inicio": "", "jugadas": ["e2e4"]}, {"nivel": 4, "icono": "piece_rook"} if def[0] == "u1" else {})
	var st := GameLog.stats(log)
	_ok(int(st["total"]) == 5 and int(st["ganadas"]) == 3 and int(st["tablas"]) == 1 and int(st["perdidas"]) == 1, "recuento")
	_ok(int(st["online"]) == 4 and int(st["ordenador"]) == 1, "online y ordenador")
	_ok(st["blancas"] == [2, 1, 0] and st["negras"] == [1, 0, 1], "por color")
	_ok(int(st["racha"]) == 1 and int(st["mejor_racha"]) == 1, "rachas")
	var ana: Dictionary = log["rivales"]["u1"]
	_ok(int(ana["partidas"]) == 3 and int(ana["ganadas"]) == 3 and int(ana["nivel"]) == 4, "rival que se repite")
	var order := GameLog.rivals_by_date(log)
	_ok(str(order[0][0]) == "u1", "rivales por fecha")
	_ok(str((log["partidas"][0] as Dictionary)["rival_nombre"]) == "Ana", "la última partida, primero")
	# Guardar y leer
	GameLog.save_log(log, "user://_test_log.json")
	var back := GameLog.load_log("user://_test_log.json")
	_ok((back["partidas"] as Array).size() == 5, "se guarda y se lee")
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://_test_log.json"))
	# Cómo terminó y filtros
	_ok(GameLog.reason({"motivo": "Se te ha acabado el tiempo.", "resultado": -1}) == "tiempo", "por tiempo")
	_ok(GameLog.reason({"motivo": "Tu rival ha abandonado la partida: ¡has ganado!", "resultado": 1}) == "abandono", "abandono")
	_ok(GameLog.reason({"motivo": "Te has rendido.", "resultado": -1}) == "rendicion", "rendición")
	_ok(GameLog.reason({"motivo": "No queda material para dar mate: tablas.", "resultado": 0}) == "tablas", "tablas (no mate)")
	_ok(GameLog.reason({"motivo": "Jaque mate: gana el rival.", "resultado": -1}) == "mate", "mate")
	var flog := {"partidas": [{"resultado": -1, "motivo": "Se te ha acabado el tiempo."}, {"resultado": 1, "motivo": "¡Jaque mate! Has ganado."}, {"resultado": -1, "motivo": "Jaque mate: gana el rival."}], "rivales": {}}
	_ok(GameLog.filtered(flog, "perdidas", "") == [0, 2], "solo perdidas")
	_ok(GameLog.filtered(flog, "perdidas", "tiempo") == [0], "perdidas por tiempo")
	_ok(GameLog.filtered(flog, "", "mate") == [1, 2], "todas por mate")
	# Nivel de juego: solo cuentan los niveles con fuerza medida.
	var levels := [{"name": "A"}, {"name": "B", "elo": 1400.0, "rd": 40.0}]
	var glog := {"partidas": [], "rivales": {}}
	_ok(int(GameLog.game_rating(glog, levels)["n"]) == 0, "sin partidas, sin nivel de juego")
	for k in 6:
		GameLog.add(glog, {"fecha": 1000 + k, "tipo": "ordenador", "rival_id": "bot:1", "rival_nombre": "B", "color": 0, "resultado": 1, "motivo": "", "inicio": "", "jugadas": ["e2e4"]}, {})
	GameLog.add(glog, {"fecha": 2000, "tipo": "ordenador", "rival_id": "bot:0", "rival_nombre": "A", "color": 0, "resultado": -1, "motivo": "", "inicio": "", "jugadas": ["e2e4"]}, {})
	var gr := GameLog.game_rating(glog, levels)
	_ok(int(gr["n"]) == 6 and bool(gr["provisional"]), "cuentan 6 partidas (el nivel sin medir no)")
	_ok(float(gr["r"]) > 1500.0, "ganar siempre a un 1400 sube el nivel de juego")
	GameLog.add(glog, {"fecha": 3000, "tipo": "online", "rival_id": "u9", "rival_nombre": "Eva", "color": 1, "resultado": 0, "motivo": "", "inicio": "", "jugadas": ["e2e4"], "rival_juego": {"r": 1700, "rd": 90, "n": 12}}, {})
	GameLog.add(glog, {"fecha": 3100, "tipo": "online", "rival_id": "u8", "rival_nombre": "Leo", "color": 1, "resultado": 1, "motivo": "", "inicio": "", "jugadas": ["e2e4"]}, {})
	_ok(int(GameLog.game_rating(glog, levels)["n"]) == 8, "online cuenta con y sin nivel publicado")
	_online_provisional()
	# Volver a medir (o cambiar) un nivel no mueve lo ya jugado: las partidas de antes cuentan por la fuerza medida de
	# entonces («elo0») y las nuevas llevan guardada la del día («rival_elo»).
	var old_game := {"fecha": 10, "tipo": "ordenador", "rival_id": "bot:1", "rival_nombre": "B", "color": 0, "resultado": 1, "motivo": "", "inicio": "", "jugadas": ["e2e4"]}
	var then_log := {"partidas": [old_game.duplicate()], "rivales": {}}
	var before := float(GameLog.game_rating(then_log, [{"name": "A"}, {"name": "B", "elo": 1200.0, "rd": 40.0}])["r"])
	var remeasured := [{"name": "A"}, {"name": "B", "elo": 1400.0, "rd": 50.0, "elo0": 1200.0, "rd0": 40.0}]
	_ok(is_equal_approx(float(GameLog.game_rating(then_log, remeasured)["r"]), before), "una partida de antes cuenta por la fuerza que tenía el nivel entonces")
	var new_game := old_game.duplicate()
	new_game["rival_elo"] = 1400.0
	new_game["rival_rd"] = 50.0
	var now_log := {"partidas": [new_game], "rivales": {}}
	var want := float(GameLog.game_rating(then_log, [{"name": "A"}, {"name": "B", "elo": 1400.0, "rd": 50.0}])["r"])
	_ok(is_equal_approx(float(GameLog.game_rating(now_log, [{"name": "A"}, {"name": "B", "elo": 1999.0, "rd": 99.0}])["r"]), want) and want > before,
		"una partida nueva cuenta por la fuerza guardada con ella, aunque el nivel cambie después")
	_history_survives_recalibration()
	# Nombres
	_ok(GameLog.name_problem("Penélope") == "", "Penélope vale")
	_ok(GameLog.name_problem("Pablo_88") == "", "con números y guion bajo")
	_ok(GameLog.name_problem("p") != "", "muy corto")
	_ok(GameLog.name_problem("puta madre") != "", "palabra malsonante")
	_ok(GameLog.name_problem("<script>") != "", "caracteres raros")
	print("%d comprobaciones, %d fallos" % [hechos, fallos])
	if fallos == 0:
		print("TODO OK")
	quit(1 if fallos > 0 else 0)


func _online_provisional() -> void:
	var g := {"tipo": "online", "rival_id": "u1", "resultado": 1, "motivo": "abandono", "jugadas": ["e2e4", "e7e5"], "rival_juego": {}}
	var log := {"partidas": [g]}
	var original := log.duplicate(true)
	var win := GameLog.game_rating(log)
	_ok(GameLog.rated_online(g) and win.n == 1 and win.r > 1500 and win.provisional, "victoria por abandono contra un debutante")
	_ok(GameLog.game_rating(log) == win and log == original, "recalcular no duplica ni modifica la partida")
	_ok(GameLog.game_rating(JSON.parse_string(JSON.stringify(log))) == win, "se recupera al cargar el historial")
	g.rival_juego = {"r": 1500, "rd": 350, "n": 0}
	g.motivo = "mate"
	_ok(GameLog.game_rating(log) == win, "mismo resultado por mate y con nivel inicial explícito")
	g.rival_juego = {"r": 2000, "rd": 80}
	_ok(GameLog.game_rating(log).r > win.r, "respeta la fuerza conocida")
	g.rival_juego = {"r": 2000}
	_ok(GameLog.game_rating(log) == win, "perfil incompleto")
	g.resultado = -1
	_ok(GameLog.game_rating(log).r < 1500, "derrota provisional")
	g.resultado = 0
	_ok(GameLog.game_rating(log).n == 1 and GameLog.game_rating(log).r == 1500, "tablas provisionales")
	g.ayudas = true
	_ok(not GameLog.rated_online(g) and GameLog.game_rating(log).n == 0, "las ayudas siguen excluidas")
	g.ayudas = false
	g.jugadas = []
	_ok(not GameLog.rated_online(g) and GameLog.game_rating(log).n == 0, "no puntúa una sala sin jugadas")


func _history_survives_recalibration() -> void:
	# Datos históricos congelados, por ID persistido (NO por el orden visible de dificultad):
	# [Elo/RD anteriores al 3 dic, Elo/RD que las partidas guardaban desde el 3 dic].
	# No derivarlos de Bot.LEVELS: esta prueba debe detectar un ID reordenado o un elo0/rd0 sobrescrito.
	var historical := [
		[447.0, 40.5, 382.0, 40.5], # 0: Muy fácil 3
		[1164.0, 38.5, 1193.0, 31.0], # 1: Fácil 4
		[1626.0, 39.0, 1552.0, 33.0], # 2: Medio 3 (el Medio original)
		[1828.0, 37.5, 1786.0, 41.0], # 3: Difícil 2
		[1920.0, 45.5, 1892.0, 45.5], # 4: Muy difícil
		[132.0, 51.0, 106.0, 50.5], # 5: Muy fácil 1
		[276.0, 40.0, 265.0, 39.0], # 6: Muy fácil 2
		[672.0, 44.5, 653.0, 40.0], # 7: Fácil 1
		[867.0, 48.0, 889.0, 42.0], # 8: Fácil 2
		[1009.0, 41.0, 1073.0, 47.0], # 9: Fácil 3
		[1229.0, 36.5, 1306.0, 33.0], # 10: Medio 1
		[1442.0, 45.5, 1360.0, 31.5], # 11: Medio 2
		[1733.0, 42.0, 1725.0, 39.0], # 12: Difícil 1
	]
	var legacy_levels: Array = []
	var snapshot_levels: Array = []
	var recalibrated: Array = Bot.LEVELS.duplicate(true)
	for lv in historical.size():
		var data: Array = historical[lv]
		legacy_levels.append({"elo": data[0], "rd": data[1]})
		snapshot_levels.append({"elo": data[2], "rd": data[3]})
		# Una medición futura deliberadamente muy distinta: ningún registro antiguo debe depender de ella.
		recalibrated[lv]["elo"] = 2100.0 + float(lv) * 31.0
		recalibrated[lv]["rd"] = 100.0 + float(lv)
	var mixed := {"partidas": [], "rivales": {}}
	for lv in historical.size():
		var older := {"partidas": [], "rivales": {}}
		for outcome: int in [-1, 0, 1]:
			older["partidas"].push_front({"rival_id": "bot:%d" % lv, "resultado": outcome})
		var saved: Dictionary = older.duplicate(true)
		for game: Dictionary in saved["partidas"]:
			game["rival_elo"] = historical[lv][2]
			game["rival_rd"] = historical[lv][3]
		var expected_old := GameLog.game_rating(older, legacy_levels)
		var expected_saved := GameLog.game_rating(older, snapshot_levels)
		_ok(int(expected_old["n"]) == 3 and GameLog.game_rating(older) == expected_old,
			"bot:%d: las partidas sin instantánea conservan su Elo y RD históricos" % lv)
		_ok(GameLog.game_rating(older, recalibrated) == expected_old,
			"bot:%d: recalibrar no cambia el rating ganado antes de las instantáneas" % lv)
		_ok(int(expected_saved["n"]) == 3 and GameLog.game_rating(saved) == expected_saved,
			"bot:%d: las partidas con instantánea conservan la fuerza de su día" % lv)
		_ok(GameLog.game_rating(saved, recalibrated) == expected_saved,
			"bot:%d: recalibrar no cambia el rating de las partidas con instantánea" % lv)
		mixed["partidas"].append_array(saved["partidas"])
		mixed["partidas"].append_array(older["partidas"])
	var unchanged: Dictionary = mixed.duplicate(true)
	var expected_mixed := GameLog.game_rating(mixed, legacy_levels)
	_ok(int(expected_mixed["n"]) == 78 and not bool(expected_mixed["provisional"])
		and GameLog.game_rating(mixed) == expected_mixed and GameLog.game_rating(mixed, recalibrated) == expected_mixed,
		"historial mixto de los 13 IDs: se conservan rating, desviación, recuento y estado provisional")
	_ok(mixed == unchanged, "calcular el rating no reescribe los IDs ni las instantáneas del historial")


func _ok(cond: bool, nombre: String) -> void:
	hechos += 1
	if not cond:
		fallos += 1
		print("FALLO: " + nombre)
