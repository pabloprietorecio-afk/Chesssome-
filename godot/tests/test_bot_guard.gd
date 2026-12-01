extends SceneTree
## Medio 1 y Medio 2 (Pablo, 1 dic): su jugada «despistada» no deja una pieza grande a tiro ni se salta una pieza
## que se puede comer gratis. Se fuerza el azar al 100 % para ver solo esas jugadas.
## Uso: godot --headless --path godot -s tests/test_bot_guard.gd

var fallos := 0


func _ok(cond: bool, msg: String) -> void:
	print(("ok   " if cond else "FALLA ") + msg)
	if not cond:
		fallos += 1


func _level(name: String, sub: int) -> int:
	for i in Bot.LEVELS.size():
		if str(Bot.LEVELS[i]["name"]) == name and int(Bot.LEVELS[i].get("sub", 0)) == sub and not (Bot.LEVELS[i] as Dictionary).has("sf_elo"):
			return i
	return -1


func _initialize() -> void:
	for sub in [1, 2]:
		var lvl := _level("Medio", sub)
		_ok(lvl >= 0 and int(Bot.LEVELS[lvl].get("guard", 0)) >= 250, "Medio %d lleva la protección" % sub)
		var bot := Bot.new(lvl, "", 7)
		bot.params = (Bot.LEVELS[lvl] as Dictionary).duplicate()
		bot.params["random"] = 1.0
		# 1) Su dama, atacada por un peón: nunca la deja ahí.
		var hung := 0
		for k in 60:
			var p := Chess.from_fen("4k3/8/8/3q4/4P3/8/8/4K3 b - - 0 1")
			var m := bot.choose(p)
			var a := p.after(m)
			for r in a.legal_moves():
				if a.b[Chess.move_to(r)] != 0 and Chess.type_of(a.b[Chess.move_to(r)]) == Chess.QUEEN:
					hung += 1
					break
		_ok(hung == 0, "Medio %d: la dama atacada no se queda a tiro (%d de 60)" % [sub, hung])
		# 2) Una dama rival que se puede comer gratis: se la come siempre.
		var missed := 0
		for k in 60:
			var p := Chess.from_fen("3rk3/8/8/8/3Q4/8/8/4K3 b - - 0 1")
			if Chess.uci(bot.choose(p)) != "d8d4":
				missed += 1
		_ok(missed == 0, "Medio %d: no se le escapa la dama gratis (%d de 60)" % [sub, missed])
		# 3) Sin nada en juego, el azar sigue eligiendo jugadas distintas (no se vuelve perfecto).
		var seen := {}
		for k in 40:
			seen[bot.choose(Chess.from_fen(Board3D.START_FEN))] = true
		_ok(seen.size() >= 5, "Medio %d: en la salida sigue variando (%d jugadas distintas)" % [sub, seen.size()])
	# Los niveles fáciles no cambian: pueden seguir despistándose.
	var easy := _level("Fácil", 3)
	_ok(int(Bot.LEVELS[easy].get("guard", 0)) == 0, "Fácil 3 sigue sin protección")
	print("TODO OK" if fallos == 0 else "HAY FALLOS: %d" % fallos)
	quit(1 if fallos > 0 else 0)
