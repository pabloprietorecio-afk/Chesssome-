extends SceneTree

var failures := 0

func check(condition: bool, label: String) -> void:
	if not condition:
		failures += 1
		printerr(label)

func _initialize() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 18
	var state := {"torneos": {}, "titulos": {}}
	var tour := Campeonato.start(state, "escuela", 350, rng)
	check(not Campeonato.is_final(tour), "Cuartos")
	Campeonato.record(state, "escuela", 1.0, rng)
	Campeonato.record(state, "escuela", 1.0, rng)
	check(Campeonato.is_final(tour), "Final")
	check(not Campeonato.needs_premium(tour, true, "escuela"), "Juego completo sin anuncio")
	var rival: String = Campeonato.current_match(tour, "escuela").rival
	tour["intento_pagado"] = true
	Campeonato.record(state, "escuela", 0.0, rng)
	check(Campeonato.can_replay_final(tour), "Repetir tras perder")
	var retry: Dictionary = tour.revancha_final
	check(not retry.has("intento_pagado"), "El anuncio anterior no vale para repetir")
	check(str(Campeonato.current_match(retry, "escuela").rival) == rival, "Mismo rival")
	state.torneos.escuela = retry
	Campeonato.record(state, "escuela", 1.0, rng)
	state.torneos.escuela = retry.revancha_final
	Campeonato.record(state, "escuela", 1.0, rng)
	check(state.titulos.escuela == 1, "Un título aunque se repita la final")
	print("Pruebas de final recompensada: %d fallos" % failures)
	quit(1 if failures else 0)
