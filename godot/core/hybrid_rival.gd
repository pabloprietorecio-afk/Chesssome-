class_name HybridRival
extends RefCounted
## Prototipo híbrido Stockfish + rival interno desde «Medio 1» (12 dic 2026, rama mejora-de-muse).
## Diseño y pendientes: docs/prototipo-hibrido.md. NO calibrado: los parámetros de abajo son iniciales y
## razonables, no medidos; la fuerza real de cada nivel hay que volver a medirla con tools/calibrar antes de
## darlos por buenos (docs/calibracion-rival.md).
##
## Por qué no UCI_Elo: su suelo es 1320 (Medio 1 mide 1252) y a 2100 ya fallaba el 12–15 % de las jugadas
## únicas evidentes (docs/errores-rival.md). Aquí Stockfish juega a toda fuerza con búsqueda corta por nodos y
## devuelve varias candidatas (MultiPV); la debilidad la pone la elección entre candidatas, con reglas propias:
## pérdida de evaluación controlada por nivel, filtros anti-regalo del rival interno, anti-repetición con el
## historial de la partida y remate a toda fuerza cuando la partida ya está ganada.
##
## Sin Stockfish (web, APK sin complemento, fallo del motor) no se usa: demo.gd cae al rival interno, que
## conserva su perfil de siempre y ahora también recibe el historial (Bot.seen_positions).

## Parámetros por índice de Bot.LEVELS (Medio 1 = 10, Medio 2 = 11, Medio 3 = 2, Difícil 1 = 12,
## Difícil 2 = 3, Muy difícil = 4). «Experto» no está: ya juega Stockfish cortado por nodos.
##   nodes: nodos de Stockfish por jugada (con MultiPV; un solo hilo, como el rival cortado de Experto).
##   multipv: candidatas que se le piden.
##   mean_loss / max_loss: pérdida de evaluación (cp frente a la mejor candidata) que se sortea por jugada,
##     con distribución exponencial truncada en max_loss. Es el mando principal de fuerza del híbrido.
##   second_repeat: penalización (cp sumados a la pérdida) por repetir posición por segunda vez yendo ganando.
const PARAMS := {
	10: {"nodes": 12000, "multipv": 10, "mean_loss": 160.0, "max_loss": 260, "second_repeat": 150},
	11: {"nodes": 20000, "multipv": 10, "mean_loss": 85.0, "max_loss": 180, "second_repeat": 150},
	2: {"nodes": 30000, "multipv": 8, "mean_loss": 80.0, "max_loss": 160, "second_repeat": 120},
	12: {"nodes": 50000, "multipv": 8, "mean_loss": 70.0, "max_loss": 140, "second_repeat": 120},
	3: {"nodes": 80000, "multipv": 6, "mean_loss": 65.0, "max_loss": 130, "second_repeat": 100},
	4: {"nodes": 120000, "multipv": 6, "mean_loss": 100.0, "max_loss": 170, "second_repeat": 100},
}
## Por debajo de esta valoración (cp, bando que mueve) se va perdiendo claramente: repetir por tercera vez
## salva las tablas y se permite. El mismo umbral usa el rival interno (bot.gd).
const LOSING_CP := -150

## Diagnóstico de la última elección (calibración: pérdida real frente a la sorteada y si remataba).
var last_pick := {}


## ¿Este nivel lo juega el híbrido si hay Stockfish? Medio en adelante, sin «Experto» (ya es Stockfish).
static func applies(lvl: int) -> bool:
	return PARAMS.has(lvl) and Bot.group_of(lvl) >= 2 and not Bot.uses_stockfish(lvl)


static func params_for(lvl: int) -> Dictionary:
	return (PARAMS.get(lvl, {}) as Dictionary).duplicate()


## Valoración comparable de una candidata: mate a favor vale casi MATE_CP (antes cuanto más corto), mate en
## contra lo contrario; sin mate, sus centipeones. Sin dato (cp ausente) vale 0: no debería pasar con MultiPV.
static func candidate_cp(cand: Dictionary) -> int:
	var mate := int(cand.get("mate", 0))
	if mate > 0:
		return LocalEngine.MATE_CP - mate * 1000
	if mate < 0:
		return -LocalEngine.MATE_CP - mate * 1000
	return int(cand.get("cp", 0))


## Elección pura y testeable entre candidatas de Stockfish ([{"move": UCI, "cp": int, "mate": int}, …],
## valores desde el bando que mueve). `seen` cuenta las posiciones ya vistas en la partida (clave de
## Chess.position_key). Devuelve {"move": UCI o "", "loss": pérdida de la elegida, "target": pérdida sorteada,
## "best_cp": valoración de la mejor, "finishing": si la posición ya está ganada y toca rematar}.
static func pick(candidates: Array, pos: Chess, seen: Dictionary, params: Dictionary, rng: RandomNumberGenerator) -> Dictionary:
	var legal: Array = []
	for cand: Dictionary in candidates:
		var m := pos.find_uci(str(cand.get("move", "")))
		if m >= 0:
			legal.append({"move": str(cand["move"]), "int": m, "cp": candidate_cp(cand), "mate": int(cand.get("mate", 0))})
	if legal.is_empty():
		return {"move": "", "loss": 0, "target": 0, "best_cp": 0, "finishing": false}
	legal.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a["cp"]) > int(b["cp"]))
	var best_cp := int(legal[0]["cp"])
	var finishing := LocalEngine.finishes(pos.fen(), best_cp)
	# Mate en una: nunca se escapa, como en el rival interno.
	for cand: Dictionary in legal:
		if int(cand["mate"]) == 1 or pos.after(int(cand["int"])).is_checkmate():
			return {"move": str(cand["move"]), "loss": best_cp - int(cand["cp"]), "target": 0,
					"best_cp": best_cp, "finishing": true}
	var max_loss := int(params.get("max_loss", 0))
	var mean_loss := float(params.get("mean_loss", 0.0))
	var material_guard := int(params.get("material_guard", 0))
	# Pérdida sorteada: exponencial truncada. Casi siempre errores pequeños, de vez en cuando uno mayor,
	# nunca por encima de max_loss. Con mean_loss 0 se juega la mejor.
	var target := 0
	if mean_loss > 0.0 and max_loss > 0:
		var u := clampf(rng.randf(), 0.0, 0.999999)
		var trunc := 1.0 - exp(-float(max_loss) / mean_loss)
		target = int(roundf(-mean_loss * log(1.0 - u * trunc)))
	# Con la partida ganada no se sortea debilidad: se remata (choose() pide además la jugada a toda fuerza).
	if finishing:
		target = 0
	var pool: Array = []
	for cand: Dictionary in legal:
		var m := int(cand["int"])
		var child := pos.after(m)
		var seen_count := int(seen.get(child.position_key(), 0))
		var loss := best_cp - int(cand["cp"])
		# Tercera repetición (o 50 jugadas) yendo ganando o igualado: fuera, si queda otra candidata.
		# Perdiendo claramente se permite: las tablas salvan.
		if best_cp > LOSING_CP and (seen_count >= 2 or child.half >= 100):
			continue
		var effective := loss
		if seen_count == 1 and best_cp > 0:
			effective += int(params.get("second_repeat", 120))
		# Cerca de las 50 jugadas sin progreso yendo ganando: empujar, no dar vueltas.
		if child.half >= 90 and best_cp > 0:
			effective += 150
		pool.append({"move": str(cand["move"]), "loss": loss, "effective": effective,
				"material": Bot.immediate_material(pos, m)})
	if pool.is_empty():
		# Todas repetían por tercera vez (o Stockfish solo dio esas): la mejor, que es lo que hay.
		return {"move": str(legal[0]["move"]), "loss": 0, "target": target,
				"best_cp": best_cp, "finishing": finishing}
	# Filtros anti-regalo: pérdida máxima del nivel y balance material inmediato (Medio 1 y 2). Si ninguna
	# candidata pasa, se relaja el filtro material y luego el de pérdida: nunca quedarse sin jugada.
	var filtered := pool.filter(func(c: Dictionary) -> bool:
		return int(c["loss"]) <= max_loss and (material_guard <= 0 or int(c["material"]) >= -material_guard))
	if filtered.is_empty():
		filtered = pool.filter(func(c: Dictionary) -> bool: return int(c["loss"]) <= max_loss)
	if filtered.is_empty():
		filtered = pool
	var chosen: Dictionary = filtered[0]
	var chosen_cost := INF
	for cand: Dictionary in filtered:
		# Cerca de la pérdida sorteada, con un poco de ruido para no jugar siempre la misma en la misma posición.
		var cost := absf(float(int(cand["effective"]) - target)) + rng.randf_range(0.0, 12.0)
		if cost < chosen_cost:
			chosen_cost = cost
			chosen = cand
	return {"move": str(chosen["move"]), "loss": int(chosen["loss"]), "target": target,
			"best_cp": best_cp, "finishing": finishing}


## Jugada híbrida (UCI) o "" si Stockfish no contesta con candidatas válidas (demo.gd cae al rival interno).
## `bot` aporta el nivel, sus filtros (blunder/material_guard) y el azar; `seen` es el conteo de posiciones
## de la partida; `millis` es el tope de tiempo de la jugada (el del nivel o el del reloj).
func choose(engine: LocalEngine, bot: Bot, pos: Chess, seen: Dictionary, millis: int,
		override: Dictionary = {}) -> String:
	last_pick = {}
	# Libro de aperturas interno en las primeras jugadas, como el rival de la app: variado y sin gastar motor.
	if pos.full <= 5:
		var opening := Bot.opening_candidates(pos)
		if not opening.is_empty():
			last_pick = {"move": Chess.uci(int(opening[bot.rng.randi_range(0, opening.size() - 1)])),
					"loss": 0, "target": 0, "best_cp": 0, "finishing": false, "opening": true}
			return str(last_pick["move"])
	var params := params_for(bot.level)
	# Solo para la calibración (tests/calibrar.gd --hibrido): probar parámetros sin tocar PARAMS.
	for key: String in override:
		params[key] = override[key]
	var cfg: Dictionary = Bot.LEVELS[bot.level]
	params["material_guard"] = int(cfg.get("material_guard", 0))
	var candidates: Array = await engine.play_multi(pos.fen(), maxi(100, millis),
			int(params["nodes"]), int(params["multipv"]))
	if candidates.is_empty():
		return ""
	var picked := pick(candidates, pos, seen, params, bot.rng)
	last_pick = picked
	var move := str(picked["move"])
	if move == "":
		return ""
	if bool(picked["finishing"]):
		# Remate a toda fuerza, como «Experto» (LocalEngine.play_cut): la búsqueda corta no sabe ganar lo
		# ganado. Si la jugada de remate repitiera por tercera vez, vale la elegida entre candidatas, que ya
		# viene filtrada por el historial.
		var sure := await engine.play(pos.fen(), mini(LocalEngine.FINISH_MS, maxi(100, millis)), 0)
		var m := pos.find_uci(sure)
		if m >= 0 and int(seen.get(pos.after(m).position_key(), 0)) < 2:
			return sure
	return move
