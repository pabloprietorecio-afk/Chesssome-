class_name Bot
extends RefCounted
## Rival de las partidas de práctica: búsqueda alfa-beta propia sobre las reglas de core/chess.gd.
##
## No es un motor fuerte (GDScript): sirve para principiantes y jugadores de club
## flojos. La evaluación es propia y sencilla: material, casillas centrales, avance de peones, desarrollo y
## refugio del rey; nada copiado de otros motores. La fuerza de cada nivel no está medida contra jugadores reales.
##
## Niveles (LEVELS): profundidad de la búsqueda, ruido en la evaluación (para que se equivoque como una persona)
## y probabilidad de jugar al azar. Con `variant == "peones"` se juegan las partidas sin reyes del curso (la
## guerra de peones, también con caballos): gana quien corona primero, quien captura todo o quien deja al otro
## sin jugadas.
##
## Cómo se equivoca cada nivel (3 dic 2026; antes solo había ruido y azar, y un «Medio» regalaba peones y piezas en
## una jugada; docs/errores-rival.md):
##   - La «mirada corta» es lo que ve un jugador atento: su jugada, la mejor respuesta y las capturas que siguen.
##     Lo que una jugada deja peor que la mejor con esa mirada es lo que regala «a la vista»: una pieza a tiro, una
##     pieza atacada que no se retira, algo gratis que no se come.
##   - `blunder` (centipeones) es lo máximo que una jugada normal puede regalar a la vista; `guard`, lo máximo en un
##     despiste (la jugada al azar). Sin ellos no hay límite. Desde «Medio» no se regala nada a la vista: sus errores
##     son de los que no se ven en una jugada (un plan peor, una combinación que no calcula).
##   - El ruido solo desordena las jugadas que pasan ese filtro.
##   - Cada nivel acaba siempre su profundidad (`sure`, por defecto `depth`): un móvil lento tarda más, pero no juega
##     peor. Antes cortaba el reloj y el mismo nivel jugaba distinto en cada aparato.

const VALUE := [0, 100, 310, 330, 500, 900, 0]
const MATE := 100000
## War Chess: valor de un blindaje aún sin usar (centipeones). Una pieza blindada no suma nada por estarlo: lo que
## vale el blindaje (que un ataque no la capture) ya lo ve la búsqueda. Con un premio fijo por blindar, el rival se
## pasaba la partida blindando piezas.
const ARMOR_OPTION := 6
const INF_SCORE := 1000000

## name (el grupo: los cinco niveles de siempre), sub (escalón dentro del grupo, del más fácil al más difícil),
## depth, noise (centipeones), random (probabilidad de una jugada al azar), think (segundos que piensa: es el tope
## para profundizar más allá de `sure` y para repartir el reloj), blunder y guard (lo que puede regalar a la vista
## una jugada normal y un despiste; ver arriba), sure (profundidad que se acaba siempre; por defecto, depth);
## elo y rd: medida del 9 dic 2026, 408 partidas, 20 emparejamientos y 50 tandas en GitHub; 13 perfiles medidos,
## 12 ofrecidos (Fácil 4 queda como referencia histórica). Datos: tools/calibrar/pruebas/auditoria-9dic-final;
## protocolo y procedencias: docs/calibracion-rival.md. Stockfish 17.1 con UCI_Elo 1320, 1600 y 2000, reloj de
## 60 s + 0,6 s, y partidas entre niveles. No es Elo de personas ni se enseña en la app. rd es el error típico de
## la covarianza completa, redondeado a una décima; el margen publicado es ±2 errores típicos. No incluye toda
## la incertidumbre de aperturas, anclaje ni tablas por el límite de 160 medias jugadas. Por debajo de 1320 la
## escala se propaga entre niveles y es mucho menos precisa. Los niveles superiores con tope de tiempo pueden
## variar según el dispositivo. Un nivel sin «elo» no cuenta para el nivel de juego (core/game_log.gd).
## «elo0» y «rd0» son la fuerza medida que tenía ese índice antes del 3 dic: con ella cuentan las partidas guardadas
## hasta entonces, que no llevan la fuerza del rival de su día (core/game_log.gd). Así, volver a medir no mueve el
## nivel de juego ya ganado.
##
## Los índices no se reordenan nunca: van guardados en el historial («bot:2»), en las partidas del curso y en las
## tandas de calibración. Los cinco primeros son los niveles de siempre (15-16 nov 2026); los escalones nuevos
## (17 nov, decisión de Pablo: 13 en total, Medio 1 hacia 1200) van detrás. El orden para el jugador lo dan
## «name» y «sub» (GROUPS, group_levels).
const LEVELS := [
	{"name": "Muy fácil", "sub": 3, "depth": 1, "noise": 200, "random": 0.35, "think": 0.6, "elo": 250.0, "rd": 173.4, "elo0": 447.0, "rd0": 40.5},
	{"name": "Fácil", "sub": 4, "depth": 2, "noise": 60, "random": 0.06, "guard": 350, "think": 1.0, "elo": 1233.0, "rd": 54.2, "elo0": 1164.0, "rd0": 38.5},
	# «Medio 3» (3 dic): calcula tres jugadas (ve su propia combinación de dos; la del rival, no). Hasta el 3 dic era
	# profundidad 4 con ruido 12, que ahora es «Difícil 1».
	{"name": "Medio", "sub": 3, "depth": 3, "noise": 20, "random": 0.0, "blunder": 50, "think": 1.5, "elo": 1635.0, "rd": 55.5, "elo0": 1626.0, "rd0": 39.0},
	# Los dos más altos profundizan lo que les da su tiempo (3 y 5 s), pero nunca menos que «Difícil 1» (4).
	{"name": "Difícil", "sub": 2, "depth": 6, "sure": 4, "noise": 0, "random": 0.0, "blunder": 50, "think": 3.0, "elo": 1925.0, "rd": 67.9, "elo0": 1828.0, "rd0": 37.5},
	{"name": "Muy difícil", "sub": 1, "depth": 12, "sure": 4, "noise": 0, "random": 0.0, "blunder": 50, "think": 5.0, "elo": 1962.0, "rd": 76.5, "elo0": 1920.0, "rd0": 45.5},
	# Escalones nuevos (17 nov), ajustados en tres rondas de calibración: tools/calibrar/pruebas/ronda1-17nov.json
	# (Difícil 1 con profundidad 5 salía más fuerte que Difícil 2), ronda2-17nov.json (Medio 1 con profundidad 3 y
	# poco ruido, casi como Medio 2) y la ronda 3, la definitiva (Medio 1 ≈ 1200, lo que pidió Pablo).
	{"name": "Muy fácil", "sub": 1, "depth": 1, "noise": 300, "random": 0.57, "think": 0.6, "elo": 35.0, "rd": 201.7, "elo0": 132.0, "rd0": 51.0},
	{"name": "Muy fácil", "sub": 2, "depth": 1, "noise": 250, "random": 0.47, "think": 0.6, "elo": 150.0, "rd": 187.9, "elo0": 276.0, "rd0": 40.0},
	{"name": "Fácil", "sub": 1, "depth": 1, "noise": 130, "random": 0.22, "think": 0.8, "elo": 538.0, "rd": 145.2, "elo0": 672.0, "rd0": 44.5},
	{"name": "Fácil", "sub": 2, "depth": 2, "noise": 100, "random": 0.18, "think": 1.0, "elo": 801.0, "rd": 113.6, "elo0": 867.0, "rd0": 48.0},
	# Fácil 3 mantiene su profundidad. Ruido y frecuencia de despiste ajustados
	# frente a Medio 1 con Stockfish 19 (docs/calibracion-transicion.md).
	# Los despistes de «Fácil 3» y «Fácil 4» ya no regalan cualquier cosa: como mucho una torre y una pieza menor.
	{"name": "Fácil", "sub": 3, "depth": 2, "noise": 55, "random": 0.035, "guard": 550, "think": 1.0, "elo": 1042.0, "rd": 73.2, "elo0": 1009.0, "rd0": 41.0},
	# «Medio» (3 dic, Pablo: «son errores demasiado básicos para un nivel intermedio»; antes, 1 dic: «que Medio 1 no
	# se deje comer piezas grandes ni deje de comer piezas por error»): ninguna jugada regala a la vista más de medio
	# peón (`blunder`) y ya no hay jugadas al azar. Lo que hace a un escalón más fácil que el siguiente es que calcula
	# menos: Medio 1 ordena con profundidad 1, Medio 2 con 2 y Medio 3 con 3. El filtro táctico común ya mira
	# dos medias jugadas y capturas; por eso las dos primeras profundidades solas no separaban bien los niveles.
	# El 9 dic se eligen ruido 60 y 0 entre candidatas protegidas, sin relajar blunder/material_guard ni añadir azar.
	# Fácil 4 y Medio 1 empataron en validaciones independientes; solo Medio 1 se ofrece en el catálogo actual.
	{"name": "Medio", "sub": 1, "depth": 1, "noise": 60, "random": 0.0, "blunder": 50, "material_guard": 120, "think": 1.5, "elo": 1252.0, "rd": 48.9, "elo0": 1229.0, "rd0": 36.5},
	{"name": "Medio", "sub": 2, "depth": 2, "noise": 0, "random": 0.0, "blunder": 50, "material_guard": 120, "think": 1.5, "elo": 1417.0, "rd": 50.7, "elo0": 1442.0, "rd0": 45.5},
	# «Difícil 1» (3 dic): el «Medio 3» de antes (profundidad 4 con un poco de ruido), para que no haya un salto
	# demasiado grande entre Medio 3 y Difícil 2. Antes era profundidad 4 sin ruido.
	{"name": "Difícil", "sub": 1, "depth": 4, "noise": 12, "random": 0.0, "blunder": 50, "think": 2.0, "elo": 1809.0, "rd": 66.8, "elo0": 1733.0, "rd0": 42.0},
	# «Experto» (22 nov, decisión de Pablo): juega Stockfish 19 dentro del móvil (android_motor/). Desde el 3 dic
	# («Rehazlo como propones») los escalones 1 a 3 ya no usan su modo de fuerza limitada (UCI_Elo), que elige adrede
	# jugadas peores, también las evidentes (con UCI_Elo 2100 fallaba del 12 al 15 % de las jugadas únicas a la
	# vista): juegan a toda fuerza con el cálculo cortado en «sf_nodes» posiciones por jugada (con un vaivén del 80 al
	# 125 %, un solo hilo y la memoria del motor vacía). No regalan nada; se equivocan por no ver lo bastante lejos, y
	# juegan igual en un móvil lento que en uno rápido. Con la partida ya ganada rematan a toda fuerza
	# (LocalEngine.play_cut): cortado, Stockfish no sabe dar mate ni con torre y rey.
	# Medido el 3 dic con Stockfish 18 (docs/errores-rival.md): 600 nodos le hacen 10 de 10 a «Muy difícil» (200 no
	# le ganaban) y salen en 2478–2561 contra el modo UCI_Elo; 2.000, en 2748–2823; 6.000, en 2979–3067. De ahí su
	# «elo» (2500, 2800, 3000; «rd» 100, porque en el móvil juega Stockfish 19 y la medida es con el 18), que cuenta
	# para el nivel de juego del jugador. «sf_elo» (2200, 2500, 2800) ya no es su fuerza: es solo la etiqueta con la
	# que Campeonato.level_for reparte a los rivales del hotel entre los tres escalones, y no se ha tocado para no
	# cambiar ese reparto. Nada de esto es Elo FIDE. El último, sin límite (piensa «think» segundos), no tiene «elo»
	# y no cuenta para el nivel de juego. Sin Stockfish (escritorio, pruebas) juegan como «Muy difícil», pero la app
	# no los ofrece (demo.gd, _level_groups).
	{"name": "Experto", "sub": 1, "depth": 12, "sure": 4, "noise": 0, "random": 0.0, "blunder": 50, "think": 1.5, "sf_nodes": 600, "sf_elo": 2200, "elo": 2500.0, "rd": 100.0},
	{"name": "Experto", "sub": 2, "depth": 12, "sure": 4, "noise": 0, "random": 0.0, "blunder": 50, "think": 1.5, "sf_nodes": 2000, "sf_elo": 2500, "elo": 2800.0, "rd": 100.0},
	{"name": "Experto", "sub": 3, "depth": 12, "sure": 4, "noise": 0, "random": 0.0, "blunder": 50, "think": 2.0, "sf_nodes": 6000, "sf_elo": 2800, "elo": 3000.0, "rd": 100.0},
	{"name": "Experto", "sub": 4, "depth": 12, "sure": 4, "noise": 0, "random": 0.0, "blunder": 50, "think": 2.0, "sf_elo": 0},
]
## Los cinco primeros grupos tienen respaldo local. Experto requiere Stockfish.
const GROUPS := ["Muy fácil", "Fácil", "Medio", "Difícil", "Muy difícil", "Experto"]
## Grupos disponibles incluso sin Stockfish.
const APP_GROUPS := 5
## Alias para NUEVAS elecciones: Fácil 4 se unifica con Medio 1. El índice 1 sigue en LEVELS, con su nombre,
## parámetros y ratings históricos, para leer partidas guardadas y ejecutar los ejercicios que lo referencian.
## El constructor y GameLog no aplican estos alias: decide el flujo que crea la partida.
const LEGACY_LEVEL_ALIASES := {1: 10}


## Nivel vigente para una nueva elección; -1 si el índice no existe. No usar para reinterpretar el historial.
static func canonical_level(lvl: int) -> int:
	if lvl < 0 or lvl >= LEVELS.size():
		return -1
	return int(LEGACY_LEVEL_ALIASES.get(lvl, lvl))


## Los índices retirados se conservan, pero no se ofrecen como rivales nuevos ni por aproximación de Elo.
static func is_active_level(lvl: int) -> bool:
	return lvl >= 0 and lvl < LEVELS.size() and not LEGACY_LEVEL_ALIASES.has(lvl)


## Muy fácil y Fácil conservan el motor propio incluso con Stockfish instalado.
## El antiguo Fácil 4 se mantiene en partidas guardadas. Las nuevas ya usan Medio 1.
## Desde Medio se prefiere Stockfish en ajedrez clásico, con respaldo local.
static func uses_stockfish(lvl: int) -> bool:
	return lvl >= 0 and lvl < LEVELS.size() and group_of(lvl) >= 2


## Solo Experto usa los límites históricos por nodos o la fuerza máxima.
static func is_expert(lvl: int) -> bool:
	return lvl >= 0 and lvl < LEVELS.size() and (LEVELS[lvl] as Dictionary).has("sf_elo")


## Etiqueta de Stockfish del nivel (0 = sin límite), con la que se reparten los rivales del campeonato del hotel.
## Desde el 3 dic ya no es el UCI_Elo con el que juega (ver sf_nodes) ni su fuerza medida (eso es «elo»).
static func sf_elo(lvl: int) -> int:
	return int((LEVELS[clampi(lvl, 0, LEVELS.size() - 1)] as Dictionary).get("sf_elo", 0))


## Posiciones (nodos) que Stockfish puede calcular por jugada en el nivel (0 = sin límite: lo que dé su tiempo).
static func sf_nodes(lvl: int) -> int:
	return int((LEVELS[clampi(lvl, 0, LEVELS.size() - 1)] as Dictionary).get("sf_nodes", 0))


## La primera jugada de «Experto» (3 dic): con el cálculo cortado, Stockfish abriría casi siempre igual (1.e4). En la
## salida y ante las cuatro primeras jugadas más habituales se elige al azar entre las de siempre, con su peso. Todas
## quedan a menos de 0,2 peones de la mejor para Stockfish 18 a profundidad 20. Clave: las piezas y el turno.
const SF_FIRST := {
	"rnbqkbnr/pppppppp/8/8/8/8/PPPPPPPP/RNBQKBNR w": [["e2e4", 4], ["d2d4", 4], ["c2c4", 1], ["g1f3", 1]],
	"rnbqkbnr/pppppppp/8/8/4P3/8/PPPP1PPP/RNBQKBNR b": [["e7e5", 4], ["c7c5", 3], ["e7e6", 2], ["c7c6", 1]],
	"rnbqkbnr/pppppppp/8/8/3P4/8/PPP1PPPP/RNBQKBNR b": [["d7d5", 1], ["g8f6", 1]],
	"rnbqkbnr/pppppppp/8/8/2P5/8/PP1PPPPP/RNBQKBNR b": [["e7e5", 2], ["g8f6", 2], ["c7c5", 1]],
	"rnbqkbnr/pppppppp/8/8/8/5N2/PPPPPPPP/RNBQKB1R b": [["d7d5", 1], ["g8f6", 1]],
}


## Jugada (UCI) con la que «Experto» abre en `pos`, o "" si ya no toca (entonces decide Stockfish).
static func sf_first_move(pos: Chess, rng: RandomNumberGenerator) -> String:
	var options: Array = SF_FIRST.get(" ".join(pos.fen().split(" ").slice(0, 2)), [])
	var total := 0
	for o: Array in options:
		total += int(o[1])
	if total <= 0:
		return ""
	var pick := rng.randi() % total
	for o: Array in options:
		pick -= int(o[1])
		if pick < 0:
			return str(o[0])
	return ""


## Repertorio clásico de aperturas, por secuencias UCI legales, sin depender de un servidor.
## La coincidencia es por posición completa (tablero, turno, enroque y al paso), no por el número de jugada.
## No se fuerza una línea cuando el humano se desvía. Las alternativas se sortean con el RNG del rival.
const OPENING_LINES := [
	"e2e4 e7e5 g1f3 b8c6 f1c4 f8c5 c2c3 g8f6 d2d3 d7d6",
	"e2e4 e7e5 g1f3 b8c6 f1b5 a7a6 b5a4 g8f6 e1g1 f8e7",
	"e2e4 e7e5 g1f3 b8c6 d2d4 e5d4 f3d4 g8f6",
	"e2e4 c7c5 g1f3 d7d6 d2d4 c5d4 f3d4 g8f6 b1c3 a7a6",
	"e2e4 c7c5 g1f3 b8c6 d2d4 c5d4 f3d4 g8f6",
	"e2e4 e7e6 d2d4 d7d5 b1c3 g8f6 e4e5 f6d7",
	"e2e4 c7c6 d2d4 d7d5 b1c3 d5e4 c3e4 c8f5",
	"d2d4 d7d5 c2c4 e7e6 b1c3 g8f6 g1f3 f8e7",
	"d2d4 d7d5 c2c4 c7c6 g1f3 g8f6 b1c3 d5c4",
	"d2d4 g8f6 c2c4 g7g6 b1c3 f8g7 e2e4 d7d6 g1f3 e8g8",
	"c2c4 e7e5 b1c3 g8f6 g2g3 d7d5 c4d5 f6d5 f1g2",
	"c2c4 g8f6 b1c3 e7e5 g1f3 b8c6",
	"g1f3 d7d5 d2d4 g8f6 c2c4 e7e6",
	"g1f3 g8f6 g2g3 d7d5 f1g2 g7g6 e1g1 f8g7",
]
const OPENING_START := "rnbqkbnr/pppppppp/8/8/8/8/PPPPPPPP/RNBQKBNR w KQkq - 0 1"


static func opening_candidates(pos: Chess) -> Array:
	var result: Array = []
	var ply := (pos.full - 1) * 2 + pos.turn
	if ply < 0 or ply >= 10:
		return result
	var target := pos.fen_core()
	for sequence: String in OPENING_LINES:
		var moves := sequence.split(" ", false)
		if ply >= moves.size():
			continue
		var replay := Chess.from_fen(OPENING_START)
		var valid := true
		for i in range(ply):
			var m := replay.find_uci(moves[i])
			if m < 0:
				valid = false
				break
			replay.apply(m)
		if not valid or replay.fen_core() != target or replay.ep != pos.ep:
			continue
		var next := pos.find_uci(moves[ply])
		if next >= 0 and not result.has(next):
			result.append(next)
	return result


## Preferencias leves al salir del repertorio: no perseguir el centro con el mismo caballo
## mientras quedan piezas menores en casa. Las capturas, jaques y retiradas bajo ataque
## conservan su valor táctico. No cambia la evaluación del tutor ni las variantes.
func _opening_preference(pos: Chess, m: int) -> int:
	if pos.full > 12 or pos.in_check():
		return 0
	var men := 0
	for p in pos.b:
		if p != 0:
			men += 1
	if men < 24:
		return 0
	var origin := Chess.move_from(m)
	var dest := Chess.move_to(m)
	var piece := pos.b[origin] & 7
	var flag := Chess.move_flag(m)
	if flag == Chess.F_CASTLE_K or flag == Chess.F_CASTLE_Q:
		return 24
	if pos.b[dest] != 0 or flag == Chess.F_EN_PASSANT or pos.after(m).in_check():
		return 0
	var home := 0 if pos.turn == 0 else 7
	var base := home * 8
	var color_bit := 0 if pos.turn == 0 else Chess.BLACK_BIT
	var undeveloped := 0
	for file in [1, 2, 5, 6]:
		var expected := Chess.KNIGHT if file == 1 or file == 6 else Chess.BISHOP
		if pos.b[base + file] == (expected | color_bit):
			undeveloped += 1
	if piece == Chess.KNIGHT or piece == Chess.BISHOP:
		if origin >> 3 == home:
			return 18
		if undeveloped > 0 and not pos.attacked(origin, 1 - pos.turn):
			return -22
	if piece == Chess.PAWN and (origin & 7) in [3, 4] and origin >> 3 == (1 if pos.turn == 0 else 6):
		return 16
	return 0


## Catálogo histórico del grupo, incluidos los índices retirados, en su orden original.
static func legacy_group_levels(group: int) -> Array:
	var out: Array = []
	for i in LEVELS.size():
		if str(LEVELS[i]["name"]) == str(GROUPS[clampi(group, 0, GROUPS.size() - 1)]):
			out.append(i)
	out.sort_custom(func(a: int, b: int) -> bool: return int(LEVELS[a]["sub"]) < int(LEVELS[b]["sub"]))
	return out


## Índices activos de un grupo, del escalón más fácil al más difícil: los que ve el jugador al elegir rival.
static func group_levels(group: int) -> Array:
	var out: Array = []
	for lvl: int in legacy_group_levels(group):
		if is_active_level(lvl):
			out.append(lvl)
	return out


## Sustitutos vigentes de un rango histórico, sin duplicados. Para el reparto del campeonato: el rango Fácil
## conserva su extremo superior, sustituyendo el antiguo Fácil 4 por Medio 1: [7, 8, 9, 10].
static func canonical_group_levels(group: int) -> Array:
	var out: Array = []
	for legacy: int in legacy_group_levels(group):
		var lvl := canonical_level(legacy)
		if lvl >= 0 and not out.has(lvl):
			out.append(lvl)
	return out


## Grupo histórico de un nivel (0–4 propios, 5 Experto). Retirar un índice no cambia su grupo guardado.
static func group_of(lvl: int) -> int:
	return maxi(0, GROUPS.find(str(LEVELS[clampi(lvl, 0, LEVELS.size() - 1)]["name"])))


## Puesto del nivel en la escalera, del más fácil (0) al más difícil: los grupos en orden y, dentro, los escalones.
## Para comparar niveles sin depender de su Elo, que cambia cada vez que se vuelven a medir.
## Un índice retirado ocupa el puesto de su sustituto vigente.
static func rank(lvl: int) -> int:
	var canonical := canonical_level(lvl)
	if canonical < 0:
		return -1
	var n := 0
	for g in GROUPS.size():
		for lv: int in group_levels(g):
			if lv == canonical:
				return n
			n += 1
	return -1


## Nombre histórico en el idioma del jugador: «Medio 2»; el grupo solo si no tiene escalones («Muy difícil»).
## Para titular una partida nueva, aplicar antes canonical_level cuando corresponda al flujo.
static func level_name(lvl: int) -> String:
	var cfg: Dictionary = LEVELS[clampi(lvl, 0, LEVELS.size() - 1)]
	var group := Loc.t(str(cfg["name"]))
	if legacy_group_levels(group_of(lvl)).size() <= 1:
		return group
	return "%s %d" % [group, int(cfg["sub"])]


## Nivel con el Elo medido más cercano a `rating` (el rival de la espera online, docs/espera-bot.md). Sin
## rating (0 o menos): el primer escalón de «Fácil».
static func closest_level(rating: float) -> int:
	if rating <= 0.0:
		return group_levels(1)[0]
	var best := 0
	var gap := INF
	for i in LEVELS.size():
		if not is_active_level(i) or not LEVELS[i].has("elo") or LEVELS[i].has("sf_elo"):
			continue
		var d := absf(float(LEVELS[i]["elo"]) - rating)
		if d < gap:
			gap = d
			best = i
	return best


## Elo medido (redondeado a la decena) o -1 si aún no se ha medido.
static func level_elo(lvl: int) -> int:
	var cfg: Dictionary = LEVELS[clampi(lvl, 0, LEVELS.size() - 1)]
	if not cfg.has("elo"):
		return -1
	return int(roundf(float(cfg["elo"]) / 10.0) * 10.0)


var level := 0
## Solo para la calibración (tests/calibrar.gd): parámetros de prueba en vez de los de LEVELS[level].
var params := {}
var variant := ""
## Tope de tiempo para pensar (segundos; 0 = el del nivel): lo pone el reloj de la partida.
var time_cap := 0.0
## Con reloj: lo que le queda al rival (segundos; 0 = sin reloj). Para acabar su profundidad no gasta nunca más de
## la cuarta parte: sin esto, un móvil lento podría hacerle perder por tiempo.
var clock_left := 0.0
## Sin ruido ni jugadas al azar: para las pistas, que deben ser la mejor jugada que encuentra, no un error humano.
var exact := false
var rng := RandomNumberGenerator.new()
var nodes := 0
## Lo que pasó en la última decisión (pruebas, auditoría y diagnóstico): profundidad acabada, si fue un despiste,
## cuántas jugadas pasaron el filtro de la mirada corta, si se cortó por tiempo, si fue un sacrificio que la
## búsqueda entera prefiere, nodos y milisegundos.
var last := {}
## Tabla de transposiciones (clave → [profundidad, valor, tipo, jugada]), jugadas «asesinas» por altura y
## historial de cortes: hacen que la búsqueda llegue más lejos en el mismo tiempo.
var _tt := {}
var _killers := {}
var _history := {}
const TT_EXACT := 0
const TT_LOWER := 1
const TT_UPPER := 2
const TT_MAX := 200000
var _deadline := 0
## Navegador (demo web, sin hilos: mientras piensa, la pantalla no responde): la profundidad que se acaba siempre
## es esta y con un tope más corto, REACH_MS. 0: la del nivel (`sure`), con SURE_MS.
var reach_depth := 0
const REACH_MS := 4000
## Tope de seguridad para acabar la profundidad del nivel (un móvil muy lento o muy cargado). Con el reloj
## apurado (menos tiempo que el `think` del nivel) no se espera: manda el reloj, como a una persona.
const SURE_MS := 8000
## Un sacrificio (una jugada que a la vista regala material) se juega solo si la búsqueda entera lo ve mejor que
## cualquier jugada tranquila por este margen: una combinación que el nivel sí calcula.
const SACRIFICE := 80
var _stopped := false
## Ruido fijo por jugada de la raíz (se sortea una vez por decisión): un error humano, no temblor.
var _noise := {}


func _init(lvl: int = 0, var_name: String = "", seed_value: int = -1) -> void:
	level = clampi(lvl, 0, LEVELS.size() - 1)
	variant = var_name
	if seed_value >= 0:
		rng.seed = seed_value
	else:
		rng.randomize()


## Copia de las posiciones anteriores que aún pueden repetirse, sin compartir
## el historial mutable con el hilo de cálculo. No se guarda en la tabla de búsqueda.
var seen := {}


static func repetition_key(pos: Chess) -> String:
	# La casilla al paso solo cambia las jugadas si hay una captura legal.
	if pos.ep >= 0:
		for m in pos.legal_moves():
			if Chess.move_flag(m) == Chess.F_EN_PASSANT:
				return pos.fen_core() + " " + Chess.sq_name(pos.ep)
	return pos.fen_core() + " -"


static func counts(history: Array, half: int) -> Dictionary:
	var result := {}
	for i in range(maxi(0, history.size() - half - 1), history.size()):
		var key := repetition_key(Chess.from_fen(str(history[i])))
		result[key] = int(result.get(key, 0)) + 1
	return result


## Jugada elegida (formato de Chess) o -1 si no hay ninguna.
func choose(pos: Chess) -> int:
	var moves := legal(pos)
	last = {}
	if moves.is_empty():
		return -1
	var cfg: Dictionary = LEVELS[level] if params.is_empty() else params
	nodes = 0
	_stopped = false
	_killers = {}
	_history = {}
	var think := float(cfg["think"])
	# Con el reloj apurado manda el reloj: se juega lo que dé tiempo a calcular.
	var rushed := time_cap > 0.0 and time_cap < think
	if time_cap > 0.0:
		think = minf(think, time_cap)
	var start := Time.get_ticks_msec()
	var soft := start + int(think * 1000.0)
	var max_depth := int(cfg["depth"])
	var sure := clampi(int(cfg.get("sure", max_depth)), 1, max_depth)
	var sure_until := soft
	if reach_depth > 0:
		sure = reach_depth
		sure_until = maxi(soft, start + REACH_MS)
	elif not rushed and not exact:
		# (Las pistas, `exact`, van en el hilo de la pantalla: esas no se alargan.)
		var room := SURE_MS
		if clock_left > 0.0:
			room = mini(room, int(clock_left * 250.0))
		sure_until = maxi(soft, start + room)
	_deadline = sure_until
	_noise = {}
	var noise := 0 if exact else int(cfg["noise"])
	for m in moves:
		_noise[m] = rng.randi_range(-noise, noise)
	# Un mate en una (o coronar, en la guerra de peones) no se escapa nunca, tampoco al nivel más fácil: si no,
	# el rival parece tonto adrede.
	for m in moves:
		var c := pos.after(m)
		if variant == "peones":
			if peones_result(c, m) == pos.turn:
				last = {"depth": 1, "mate": true}
				return m
		elif c.is_checkmate():
			last = {"depth": 1, "mate": true}
			return m
	# Los mates inmediatos ya han tenido preferencia. Evaluar las tablas en
	# la raíz evita que el ruido, el libro o el filtro material las enmascaren.
	var draws := []
	var repeated := []
	if variant == "" and not (pos is WarChess) and (seen.size() > 1 or pos.half >= 99):
		for m in moves:
			var child := pos.after(m)
			var visits := int(seen.get(repetition_key(child), 0))
			if visits >= 2 or child.half >= 100:
				draws.append(m)
				_noise[m] = 0
			elif visits == 1:
				repeated.append(m)
		if not repeated.is_empty() and evaluate(pos) > 150:
			for m in repeated:
				_noise[m] = mini(0, int(_noise[m])) - 45
	# Libro breve en los niveles de iniciación; repertorio completo desde Medio.
	# Solo partidas clásicas, nunca pistas ni posiciones de variantes.
	if not exact and not is_expert(level) and variant != "peones" and not (pos is WarChess):
		var group := group_of(level)
		var book_turns := 1 if group == 0 else (3 if group == 1 else 5)
		if pos.full <= book_turns and draws.is_empty() and repeated.is_empty():
			var opening := opening_candidates(pos)
			if not opening.is_empty():
				var pick := int(opening[rng.randi_range(0, opening.size() - 1)])
				last = {"opening": true, "depth": 0, "moves": moves.size(), "nodes": 0, "ms": Time.get_ticks_msec() - start}
				return pick
		if group >= 1 and draws.is_empty():
			for m in moves:
				_noise[m] = int(_noise[m]) + _opening_preference(pos, m)
	# ¿Jugada normal o despiste? Cada una con su límite de lo que puede regalar a la vista (0 = sin límite).
	var lapse := draws.is_empty() and not exact and rng.randf() < float(cfg["random"])
	var limit := 0 if exact else int(cfg.get("guard" if lapse else "blunder", 0))
	var tt_move := int((_tt.get(_key(pos), [0, 0, 0, -1]) as Array)[3])
	if lapse:
		# El despiste: una cualquiera de las que pasan su filtro (todas, si el nivel no lo lleva).
		var slip := _lapse_move(pos, moves, limit, tt_move)
		last = {"depth": 2 if limit > 0 else 0, "lapse": true, "moves": moves.size(), "nodes": nodes, "ms": Time.get_ticks_msec() - start}
		return slip
	var safe: Array = Array(moves)
	if limit > 0 and moves.size() > 1:
		safe = _safe_moves(pos, moves, limit, tt_move)
	# Medio 1 y 2 no deben confiar en una compensación posicional para entregar una pieza.
	# No afecta a las pistas, a las variantes ni a los sacrificios calculados de niveles superiores.
	var material_limit := int(cfg.get("material_guard", 0))
	if not exact and not _stopped and material_limit > 0 and variant != "peones" and not (pos is WarChess):
		safe = _material_safe_moves(pos, safe, material_limit)
	for m in draws:
		if not safe.has(m):
			safe.append(m)
	var cand := _order(pos, PackedInt32Array(safe), tt_move)
	var best: int = cand[0]
	var done := 0
	# Cota superior del valor (sin ruido) de la mejor candidata, para medir los sacrificios.
	var roof := -INF_SCORE
	for depth in range(1, max_depth + 1):
		_deadline = sure_until if depth <= sure else soft
		if depth > sure and Time.get_ticks_msec() >= soft:
			break
		var alpha := -INF_SCORE
		var found := -1
		var scores := {}
		var top := -INF_SCORE
		for m in cand:
			# A esta jugada solo le hace falta su valor exacto si, con su ruido, puede superar a la mejor: la ventana
			# se rebaja justo en su ruido (antes, en el doble del ruido máximo: casi sin podas y muchos más nodos).
			var floor_score := alpha - int(_noise[m]) - 1 if found >= 0 else -INF_SCORE
			var value := 0 if draws.has(m) else -_search(pos.after(m), depth - 1, -INF_SCORE, -floor_score, 1)
			if _stopped:
				break
			top = maxi(top, value)
			var score := value + int(_noise[m])
			scores[m] = score
			if score > alpha or found < 0:
				alpha = score
				found = m
		if _stopped:
			# Ni la primera vuelta entera (no debería pasar): lo mejor visto hasta ahora.
			if done == 0 and found >= 0:
				best = found
			break
		best = found
		done = depth
		roof = top
		# La siguiente vuelta, de la que mejor quedó a la que peor: la ventana se cierra antes.
		cand.sort_custom(func(x: int, y: int) -> bool: return int(scores[x]) > int(scores[y]))
	# Las jugadas que a la vista regalan algo solo valen si la búsqueda entera ve una combinación: mejor que
	# cualquier candidata por un margen claro.
	var sacrifice := false
	if not _stopped and limit > 0 and done >= 3 and safe.size() < moves.size() and absi(roof) < MATE / 2:
		_deadline = sure_until
		var bar := roof + SACRIFICE
		for m in _order(pos, moves, -1):
			if safe.has(m):
				continue
			var value := -_search(pos.after(m), done - 1, -INF_SCORE, -(bar - 1), 1)
			if _stopped:
				break
			if value >= bar:
				best = m
				bar = value + 1
				sacrifice = true
	last = {"depth": done, "lapse": false, "safe": safe.size(), "moves": moves.size(), "cut": _stopped, "sacrifice": sacrifice, "nodes": nodes,
		"ms": Time.get_ticks_msec() - start}
	return best


## El despiste: una jugada al azar entre las que no regalan a la vista más de `limit` (con 0, entre todas). En vez
## de valorar todas las jugadas con una ventana tan ancha (carísimo: casi sin podas), se busca la mejor de la mirada
## corta con la poda normal y se van probando jugadas en orden al azar hasta dar con una que pase: sale lo mismo
## (cualquiera de las que pasan, con la misma probabilidad) con la décima parte de nodos.
func _lapse_move(pos: Chess, moves: PackedInt32Array, limit: int, first: int = -1) -> int:
	var pool: Array = Array(moves)
	# Barajar (Fisher-Yates) con el azar del rival, para que la misma semilla dé la misma partida.
	for i in range(pool.size() - 1, 0, -1):
		var j := rng.randi() % (i + 1)
		var t: int = pool[i]
		pool[i] = pool[j]
		pool[j] = t
	if limit <= 0 or pool.size() <= 1:
		return int(pool[0])
	var top := -INF_SCORE
	for m in _order(pos, moves, first):
		var value := -_search(pos.after(m), 1, -INF_SCORE, -top, 1)
		if _stopped:
			return _emergency_move(pos, moves)
		top = maxi(top, value)
	for m: int in pool:
		# ¿Queda dentro del margen? Basta una ventana mínima alrededor del listón.
		var value := -_search(pos.after(m), 1, -INF_SCORE, -(top - limit - 1), 1)
		if _stopped:
			return _emergency_move(pos, moves)
		if value >= top - limit:
			return m
	return _emergency_move(pos, moves)


## Las jugadas que no regalan a la vista más de `limit` centipeones frente a la mejor. La mirada corta: la jugada,
## la mejor respuesta y las capturas que siguen (y los jaques, que se siguen hasta el final). Así no se deja una
## pieza a tiro, no se queda sin retirar una pieza atacada, no se escapa algo que se podía comer gratis y no se
## permite un mate en una.
func _safe_moves(pos: Chess, moves: PackedInt32Array, limit: int, first: int = -1) -> Array:
	var values := {}
	var top := -INF_SCORE
	for m in _order(pos, moves, first):
		# Exacto solo si puede entrar en el margen; si no, basta saber que queda por debajo.
		var floor_score := top - limit - 1 if top > -INF_SCORE else -INF_SCORE
		var value := -_search(pos.after(m), 1, -INF_SCORE, -floor_score, 1)
		if _stopped:
			# Nunca volver a habilitar jugadas sin comprobar por un corte de tiempo.
			return [_emergency_move(pos, moves)]
		values[m] = value
		top = maxi(top, value)
	var out: Array = []
	for m in moves:
		if int(values[m]) >= top - limit:
			out.append(m)
	return out


## Ganancia material inmediata, independiente de la evaluación posicional.
static func _capture_gain(pos: Chess, m: int) -> int:
	var gain: int = VALUE[pos.b[Chess.move_to(m)] & 7]
	if Chess.move_flag(m) == Chess.F_EN_PASSANT:
		gain = VALUE[Chess.PAWN]
	var promo := Chess.move_promo(m)
	if promo > 0:
		gain += VALUE[promo] - VALUE[Chess.PAWN]
	return gain


## Balance conservador: nuestra jugada, la captura rival más dañina y nuestra mejor
## recaptura legal en esa casilla. No cuenta promesas posicionales ni capturas ilegales.
## No pretende ser una búsqueda completa de intercambios (SEE).
static func _immediate_material(pos: Chess, m: int) -> int:
	var child := pos.after(m)
	var worst := 0
	for reply in child.legal_moves():
		var gain := _capture_gain(child, reply)
		if gain <= 0:
			continue
		var after_reply := child.after(reply)
		var recapture := 0
		for response in after_reply.legal_moves():
			if Chess.move_to(response) == Chess.move_to(reply):
				recapture = maxi(recapture, _capture_gain(after_reply, response))
		worst = maxi(worst, gain - recapture)
	return _capture_gain(pos, m) - worst


## Mantener las candidatas tácticamente admisibles sin regalar una pieza por un peón.
## Si todas pierden material, conservar la mejor defensa, nunca devolver una lista vacía.
func _material_safe_moves(pos: Chess, candidates: Array, limit: int) -> Array:
	var values := {}
	var best := -INF_SCORE
	for m: int in candidates:
		var value := _immediate_material(pos, m)
		values[m] = value
		best = maxi(best, value)
	var floor_score := mini(-limit, best)
	var out: Array = []
	for m: int in candidates:
		if int(values[m]) >= floor_score:
			out.append(m)
	return out


## Último recurso del filtro si el reloj corta la búsqueda. Examina TODAS las candidatas legales
## y la captura inmediata más costosa del rival, sin depender de la búsqueda interrumpida.
## Es deliberadamente conservador: puede rechazar un cambio bueno, pero no elige al azar.
func _emergency_move(pos: Chess, moves: PackedInt32Array) -> int:
	var best: int = moves[0]
	var top := -INF_SCORE
	for m in moves:
		var child := pos.after(m)
		var replies := legal(child)
		var score := -evaluate(child)
		if replies.is_empty():
			score = MATE - 1 if variant == "peones" or child.in_check() else 0
		else:
			var loss := 0
			for reply in replies:
				var flag := Chess.move_flag(reply)
				var gain := 0
				if flag != WarChess.F_ARMOR and flag != WarChess.F_BREAK:
					gain = VALUE[child.b[Chess.move_to(reply)] & 7]
					if flag == Chess.F_EN_PASSANT:
						gain = VALUE[Chess.PAWN]
					var promo := Chess.move_promo(reply)
					if promo > 0:
						gain += VALUE[promo] - VALUE[Chess.PAWN]
				loss = maxi(loss, gain)
			score -= loss
		if score > top:
			top = score
			best = m
	return best


## Para el detalle de una partida: la mejor jugada (sin ruido) y el valor de la jugada hecha, a la misma
## profundidad. Valores en centipeones para el bando que mueve (±MATE cerca del mate). Con `played` = −1 solo se
## busca la mejor. Profundidad creciente hasta `max_depth` o hasta agotar `seconds`.
func analyse(pos: Chess, played: int, max_depth: int, seconds: float) -> Dictionary:
	exact = true
	var moves := pos.legal_moves()
	if moves.is_empty():
		return {}
	nodes = 0
	_stopped = false
	_killers = {}
	_history = {}
	_deadline = Time.get_ticks_msec() + int(seconds * 1000.0)
	var out := {"best": moves[0], "best_score": 0, "played_score": 0, "depth": 0}
	var ordered := _order(pos, moves, -1)
	for depth in range(1, max_depth + 1):
		var alpha := -INF_SCORE
		var found := -1
		for m in ordered:
			var score := -_search(pos.after(m), depth - 1, -INF_SCORE, -alpha, 1)
			if _stopped:
				break
			if score > alpha or found < 0:
				alpha = score
				found = m
		if _stopped:
			break
		var ps := alpha
		if played >= 0 and played != found:
			ps = -_search(pos.after(played), depth - 1, -INF_SCORE, INF_SCORE, 1)
			if _stopped:
				break
		out = {"best": found, "best_score": alpha, "played_score": ps, "depth": depth}
		ordered.erase(found)
		ordered.insert(0, found)
	return out


## Jugadas legales en la variante.
func legal(pos: Chess) -> PackedInt32Array:
	if variant != "peones":
		return pos.legal_moves()
	# Sin reyes no hay jaques: todas las jugadas valen, y un peón solo corona en dama (gana igual).
	var out := PackedInt32Array()
	for m in pos.pseudo_moves():
		var promo := Chess.move_promo(m)
		if promo == 0 or promo == Chess.QUEEN:
			out.append(m)
	return out


## Partidas sin reyes: quién gana con la jugada `m`, que dejó la posición `after` (0 blancas, 1 negras, −1 nadie
## todavía). Gana quien corona, quien deja al rival sin piezas o quien lo deja sin jugadas.
static func peones_result(after: Chess, m: int) -> int:
	var mover := 1 - after.turn
	if Chess.move_promo(m) != 0:
		return mover
	var left := 0
	for p in after.b:
		if p != 0 and Chess.color_of(p) == after.turn:
			left += 1
	if left == 0 or after.pseudo_moves().is_empty():
		return mover
	return -1


func _search(pos: Chess, depth: int, alpha: int, beta: int, ply: int) -> int:
	nodes += 1
	if (nodes & 255) == 0 and Time.get_ticks_msec() > _deadline:
		_stopped = true
	if _stopped:
		return 0
	var me := pos.turn
	var in_check := variant != "peones" and pos.in_check()
	# Extensión por jaque: una posición con el rey atacado no se corta aquí (si no, los mates se ven tarde).
	if in_check and ply < 24:
		depth += 1
	if depth <= 0:
		return _quiesce(pos, alpha, beta, ply, 6)
	# Tabla de transposiciones: misma posición por otro camino, mismo resultado (y su mejor jugada primero).
	var key := _key(pos)
	var hit: Array = _tt.get(key, [])
	var tt_move := -1
	if not hit.is_empty():
		tt_move = int(hit[3])
		if int(hit[0]) >= depth and ply > 0:
			var v := int(hit[1])
			match int(hit[2]):
				TT_EXACT:
					return v
				TT_LOWER:
					if v >= beta:
						return v
				TT_UPPER:
					if v <= alpha:
						return v
	var start_alpha := alpha
	var moves := legal(pos) if variant == "peones" else pos.pseudo_moves()
	var best := -INF_SCORE
	var best_move := -1
	var any := false
	for m in _order(pos, moves, tt_move, ply):
		var c := pos.after(m)
		# Las jugadas se comprueban al hacerlas (más barato que pedir antes la lista de legales).
		if variant != "peones" and c.attacked(c.king_sq(me), 1 - me):
			continue
		any = true
		var score := 0
		if variant == "peones" and peones_result(c, m) == me:
			score = MATE - ply
		else:
			score = -_search(c, depth - 1, -beta, -alpha, ply + 1)
		if _stopped:
			return 0
		if score > best:
			best = score
			best_move = m
		if score > alpha:
			alpha = score
		if alpha >= beta:
			# Jugada tranquila que corta: se recuerda para probarla pronto en posiciones hermanas.
			if _quiet(pos, m):
				var k: Array = _killers.get(ply, [])
				if not k.has(m):
					k.push_front(m)
					_killers[ply] = k.slice(0, 2)
				_history[m] = int(_history.get(m, 0)) + depth * depth
			break
	if not any:
		if variant == "peones":
			return -MATE + ply
		return -MATE + ply if in_check else 0
	var flag := TT_EXACT
	if best <= start_alpha:
		flag = TT_UPPER
	elif best >= beta:
		flag = TT_LOWER
	if _tt.size() > TT_MAX:
		_tt.clear()
	_tt[key] = [depth, best, flag, best_move]
	return best


## Solo capturas (y coronaciones), para no cortar la cuenta a mitad de un cambio de piezas. Con el rey en jaque,
## todas las jugadas que lo salvan (y si no hay ninguna, es mate): si no, un mate al final de la búsqueda no se ve.
func _quiesce(pos: Chess, alpha: int, beta: int, ply: int, left: int) -> int:
	nodes += 1
	if (nodes & 255) == 0 and Time.get_ticks_msec() > _deadline:
		_stopped = true
	if _stopped:
		return 0
	var me := pos.turn
	if variant != "peones" and left > 0 and pos.in_check():
		var any := false
		var best := -INF_SCORE
		for m in _order(pos, pos.pseudo_moves(), -1, ply):
			var c := pos.after(m)
			if c.attacked(c.king_sq(me), 1 - me):
				continue
			any = true
			var score := -_quiesce(c, -beta, -alpha, ply + 1, left - 1)
			if _stopped:
				return 0
			if score > best:
				best = score
			if score > alpha:
				alpha = score
			if alpha >= beta:
				break
		return best if any else -MATE + ply
	var stand := evaluate(pos)
	if stand >= beta or left <= 0:
		return stand
	if stand > alpha:
		alpha = stand
	var caps := PackedInt32Array()
	for m in pos.pseudo_moves():
		var fl := Chess.move_flag(m)
		if fl == WarChess.F_ARMOR or fl == WarChess.F_BREAK:
			continue
		if pos.b[Chess.move_to(m)] != 0 or Chess.move_promo(m) == Chess.QUEEN or fl == Chess.F_EN_PASSANT:
			caps.append(m)
	for m in _order(pos, caps, -1, ply):
		var c := pos.after(m)
		if variant != "peones" and c.attacked(c.king_sq(me), 1 - me):
			continue
		if variant == "peones" and peones_result(c, m) == me:
			return MATE - ply
		var score := -_quiesce(c, -beta, -alpha, ply + 1, left - 1)
		if _stopped:
			return 0
		if score >= beta:
			return score
		if score > alpha:
			alpha = score
	return alpha


## Clave de la posición para la tabla de transposiciones (casillas, turno, enroques y al paso). Son dos resúmenes
## de 32 bits distintos (el tablero al derecho y al revés) juntos en uno de 64: con uno solo, de vez en cuando dos
## posiciones distintas coincidían y la búsqueda usaba el valor de otra (medido el 3 dic: una vez en 60 jugadas de
## «Muy difícil»).
func _key(pos: Chess) -> int:
	var rev := pos.b.duplicate()
	rev.reverse()
	if pos is WarChess:
		var w := pos as WarChess
		return (hash([pos.b, pos.turn, pos.castle, pos.ep, w.armored, w.spent, w.cracked, w.armored_last]) << 32) \
				| hash([rev, w.armored_last, w.cracked, w.spent, w.armored])
	return (hash([pos.b, pos.turn, pos.castle, pos.ep]) << 32) | hash(rev)


## Jugada tranquila: ni captura, ni golpe a un blindaje (blindarse sí lo es).
static func _quiet(pos: Chess, m: int) -> bool:
	var fl := Chess.move_flag(m)
	if fl == WarChess.F_ARMOR:
		return true
	return fl != WarChess.F_BREAK and pos.b[Chess.move_to(m)] == 0


## Orden de prueba: la de la tabla, capturas (la pieza más valiosa con la atacante más barata), coronaciones,
## las dos jugadas que cortaron en esta profundidad y, entre el resto, las que más han cortado.
func _order(pos: Chess, moves: PackedInt32Array, first: int = -1, ply: int = 0) -> Array:
	var scored: Array = []
	var killers: Array = _killers.get(ply, [])
	for m in moves:
		var victim := pos.b[Chess.move_to(m)]
		var fl := Chess.move_flag(m)
		var k := 0
		if m == first:
			k = 1000000
		elif fl == WarChess.F_BREAK:
			# Romper un blindaje: después de las capturas (no gana material por sí solo).
			k = 85000 + VALUE[victim & 7] / 10
		elif fl == WarChess.F_ARMOR:
			k = mini(int(_history.get(m, 0)), 70000)
		elif victim != 0:
			k = 100000 + VALUE[victim & 7] * 10 - VALUE[pos.b[Chess.move_from(m)] & 7] / 10
		elif Chess.move_promo(m) == Chess.QUEEN:
			k = 90000
		elif killers.has(m):
			k = 80000 - killers.find(m)
		else:
			k = mini(int(_history.get(m, 0)), 70000)
		scored.append([k, m])
	scored.sort_custom(func(x: Array, y: Array) -> bool: return x[0] > y[0])
	var out: Array = []
	for e: Array in scored:
		out.append(e[1])
	return out


## Evaluación desde el bando que mueve (centipeones): material, casillas, estructura de peones (doblados, aislados,
## pasados), torres en columnas abiertas, pareja de alfiles, desarrollo y refugio del rey. Todo propio y sencillo.
func evaluate(pos: Chess) -> int:
	var score := [0, 0]
	var material := 0
	var pawns := [PackedInt32Array(), PackedInt32Array()]
	pawns[0].resize(8)
	pawns[1].resize(8)
	# Fila más adelantada y más atrasada de los peones de cada bando por columna (para los pasados).
	var front := [PackedInt32Array([-1, -1, -1, -1, -1, -1, -1, -1]), PackedInt32Array([8, 8, 8, 8, 8, 8, 8, 8])]
	var bishops := [0, 0]
	for s in 64:
		var p := pos.b[s]
		if p == 0:
			continue
		var t := p & 7
		var c := Chess.color_of(p)
		if t != Chess.KING and t != Chess.PAWN:
			material += VALUE[t]
		if t == Chess.PAWN:
			var f := s & 7
			var r := s >> 3
			pawns[c][f] += 1
			if c == 0:
				front[0][f] = maxi(front[0][f], r)
			else:
				front[1][f] = mini(front[1][f], r)
		elif t == Chess.BISHOP:
			bishops[c] += 1
	# 0 = apertura y medio juego con mucho material; 1 = final.
	var endgame := clampf(1.0 - float(material - 1300) / 3000.0, 0.0, 1.0)
	for s in 64:
		var p := pos.b[s]
		if p == 0:
			continue
		var c := Chess.color_of(p)
		var t := p & 7
		var f := s & 7
		var r := s >> 3
		var rel := r if c == 0 else 7 - r
		# Distancia al centro: 0 en d4/e4/d5/e5, 6 en las esquinas.
		var center := absi(2 * f - 7) / 2 + absi(2 * r - 7) / 2
		var v: int = VALUE[t]
		match t:
			Chess.PAWN:
				v += rel * rel * (3 if variant == "peones" else 1) * (1 + int(endgame * 2.0))
				if f >= 2 and f <= 5:
					v += rel * 3
				if pawns[c][f] > 1:
					v -= 12
				var left_mates: int = pawns[c][f - 1] if f > 0 else 0
				var right_mates: int = pawns[c][f + 1] if f < 7 else 0
				if left_mates + right_mates == 0:
					v -= 12
				# Pasado: ningún peón rival delante en su columna ni en las de al lado.
				var passed := true
				for df in [-1, 0, 1]:
					var ff: int = f + df
					if ff < 0 or ff > 7:
						continue
					if c == 0 and front[1][ff] < 8 and front[1][ff] > r:
						passed = false
					if c == 1 and front[0][ff] >= 0 and front[0][ff] < r:
						passed = false
				if passed:
					v += int((10 + rel * rel * 4) * (0.5 + endgame))
			Chess.KNIGHT:
				v += 24 - 8 * center
			Chess.BISHOP:
				v += 12 - 4 * center
			Chess.ROOK:
				v += 12 if rel == 6 else 0
				if pawns[c][f] == 0:
					v += 18 if pawns[1 - c][f] == 0 else 9
			Chess.QUEEN:
				v += 6 - 2 * center
				# La dama que sale demasiado pronto suele perder tiempo.
				if endgame < 0.3 and rel > 1:
					v -= 10
			Chess.KING:
				if endgame < 0.6:
					# En el medio juego, el rey resguardado en su primera fila, en un lado y con peones delante.
					v += (20 if rel == 0 and (f <= 2 or f >= 6) else 0) - rel * 18
					var shelter := 0
					for df in [-1, 0, 1]:
						var ff: int = f + df
						if ff < 0 or ff > 7:
							continue
						var ahead: int = s + (8 if c == 0 else -8) + df
						if ahead >= 0 and ahead < 64 and pos.b[ahead] == (Chess.PAWN | (0 if c == 0 else 8)):
							shelter += 1
					v += int(shelter * 12 * (1.0 - endgame))
				else:
					v += int((20 - 6 * center) * endgame)
		# Piezas menores sin desarrollar al principio.
		if (t == Chess.KNIGHT or t == Chess.BISHOP) and rel == 0 and endgame < 0.4:
			v -= 15
		score[c] += v
	for c in 2:
		if bishops[c] >= 2:
			score[c] += 30
	if pos is WarChess:
		# War Chess: un blindaje sin usar es una opción que aún queda (gastarlo sin motivo cuesta un poco).
		var w := pos as WarChess
		for s in 64:
			var p := pos.b[s]
			if p != 0 and (p & 7) != Chess.KING and w.spent[s] == 0:
				score[Chess.color_of(p)] += ARMOR_OPTION
	return score[pos.turn] - score[1 - pos.turn]
