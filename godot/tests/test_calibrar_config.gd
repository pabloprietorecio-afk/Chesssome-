extends SceneTree
## El arnés de calibración conserva las protecciones cuando se cambia un solo parámetro.
## Uso: godot --headless --path godot -s tests/test_calibrar_config.gd

const Harness = preload("res://tests/calibrar.gd")
var failures := 0
var checks := 0


func _init() -> void:
	var before: Dictionary = (Bot.LEVELS[10] as Dictionary).duplicate(true)
	var result: Dictionary = Harness.candidate_config(10, '{"noise":90}', "--pa")
	_ok(not result.has("error"), "un cambio parcial válido se acepta")
	var config: Dictionary = result.get("config", {})
	_ok(int(config.get("noise", -1)) == 90, "el ruido solicitado se aplica")
	_ok(int(config.get("blunder", -1)) == 50 and int(config.get("material_guard", -1)) == 120,
		"cambiar solo el ruido conserva ambas protecciones tácticas")
	_ok(config.get("depth") == before.get("depth") and config.get("random") == before.get("random"),
		"los demás parámetros del nivel se conservan")
	_ok(Bot.LEVELS[10] == before, "preparar un candidato no modifica el nivel original")
	var duel: Dictionary = Harness.settings({"a": "10", "b": "11", "pa": '{"noise":90}', "pb": '{"noise":0}',
		"semilla": "71", "apertura-offset": "6"})
	_ok(not duel.has("error"), "dos candidatos y un bloque de aperturas se aceptan")
	var b: Dictionary = duel.get("config_b", {})
	_ok(int(b.get("noise", -1)) == 0 and int(b.get("depth", -1)) == 2 and int(b.get("material_guard", -1)) == 120,
		"B aplica sus cambios conservando su propia configuración")
	_ok(int(duel.get("semilla", -1)) == 71 and int(duel.get("apertura_offset", -1)) == 6,
		"la semilla y el desplazamiento de aperturas quedan registrados")
	for raw: String in ["no es JSON", "[]", "null", '{"noise":null}', '{"noise":true}', '{"depth":1.5}',
		'{"random":2}', '{"think":0}', '{"blunder":-1}', '{"depth":0}', '{"depth":2,"sure":3}', '{"ruido":90}', '{"elo":1200}']:
		_ok(Harness.candidate_config(10, raw, "--pa").has("error"), "se rechaza la configuración inválida: %s" % raw)
	for level in [-1, 13, 99]:
		_ok(Harness.candidate_config(level, "{}", "--pa").has("error"), "se rechaza el índice que no es de Bot: %d" % level)
	for args: Dictionary in [{"a": "oops"}, {"b": "sf:no"}, {"b": "sfn:0"}, {"b": "12x"},
		{"partidas": "0"}, {"semilla": "-1"}, {"apertura-offset": "-1"}, {"salida": ""},
		{"b": "sf:1320", "pb": '{"noise":0}'}]:
		_ok(Harness.settings(args).has("error"), "se rechazan argumentos inválidos: %s" % str(args))
	for args: PackedStringArray in [PackedStringArray(["--pa"]), PackedStringArray(["--noise", "90"]),
		PackedStringArray(["--a", "10", "--a", "11"]), PackedStringArray(["--a", "--b", "11"])]:
		_ok(Harness.parse_args(args).has("error"), "la línea de órdenes inválida no se ignora: %s" % str(args))
	_ok(not Harness.parse_args(PackedStringArray(["--a", "10", "--pa", '{"noise":90}'])).has("error"),
		"la línea de órdenes válida se acepta")
	var hybrid: Dictionary = Harness.settings({"a": "10", "b": "10", "hibrido": '{"mean_loss":140}'})
	_ok(not hybrid.has("error") and float(hybrid["hibrido"]["mean_loss"]) == 140.0
			and int(hybrid["hibrido"]["nodes"]) == int(HybridRival.params_for(10)["nodes"]),
			"el híbrido acepta un cambio parcial conservando el resto de parámetros")
	for args: Dictionary in [{"a": "9", "b": "9", "hibrido": "{}"}, {"a": "10", "b": "sf:1320", "hibrido": "{}"},
			{"a": "10", "b": "10", "hibrido": '{"ruido":90}'}, {"a": "10", "b": "10", "hibrido": '{"nodes":10}'}]:
		_ok(Harness.settings(args).has("error"), "se rechaza un híbrido inválido: %s" % str(args))
	print("Configuración de calibración: %d comprobaciones, %d fallos" % [checks, failures])
	print("TODO OK" if failures == 0 else "HAY FALLOS")
	quit(0 if failures == 0 else 1)


func _ok(ok: bool, description: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		print("FALLO: " + description)
