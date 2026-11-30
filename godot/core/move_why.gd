class_name MoveWhy
extends RefCounted
## Por qué se juega una jugada, con hechos que se comprueban en el tablero: si era la única posible, la mejor o un
## error, y por qué. Nada sale de cifras de un motor: cada frase se deduce de la posición (qué piezas atacan qué
## casillas, qué jugadas son legales, qué pasa tras cada respuesta posible).
##
## Una explicación es una lista de párrafos, uno por idea. Cada párrafo trae sus flechas y la posición en la que hay
## que verlas: {"text", "arrows": [{"from", "to", "tone"}], "fen", "move": [desde, hasta] o []}.
## Tonos de flecha: "good" (la jugada), "bad" (lo que ataca o impide), "info" (casillas o ideas).
##
## `me` es el bando de quien aprende (0 blancas, 1 negras): sus piezas son «tu caballo»; las otras, «el caballo
## rival». Con −1 se dice el color («el caballo negro»).

const NOUN := {1: "peón", 2: "caballo", 3: "alfil", 4: "torre", 5: "dama", 6: "rey"}
const PLURAL := {1: "peones", 2: "caballos", 3: "alfiles", 4: "torres", 5: "damas", 6: "reyes"}
const VALUE := {1: 1, 2: 3, 3: 3, 4: 5, 5: 9, 6: 100}
const KNIGHT_D: Array[Vector2i] = [Vector2i(1, 2), Vector2i(2, 1), Vector2i(2, -1), Vector2i(1, -2), Vector2i(-1, -2), Vector2i(-2, -1), Vector2i(-2, 1), Vector2i(-1, 2)]
const KING_D: Array[Vector2i] = [Vector2i(1, 0), Vector2i(1, 1), Vector2i(0, 1), Vector2i(-1, 1), Vector2i(-1, 0), Vector2i(-1, -1), Vector2i(0, -1), Vector2i(1, -1)]
const DIAG: Array[Vector2i] = [Vector2i(1, 1), Vector2i(-1, 1), Vector2i(-1, -1), Vector2i(1, -1)]
const ORTHO: Array[Vector2i] = [Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0), Vector2i(0, -1)]

## Veredictos.
const ONLY := "only"
const BEST := "best"
const DEFENSE := "defense"
const ERROR := "error"
const PLAIN := "plain"
const LABELS := {"only": "Única jugada posible", "best": "La mejor jugada", "defense": "Su mejor defensa", "error": "Es un error", "plain": "La jugada"}


# ---------------------------------------------------------------- palabras

static func _fem(t: int) -> bool:
	return t == Chess.ROOK or t == Chess.QUEEN


static func _art(t: int) -> String:
	return "la" if _fem(t) else "el"


static func _pron(t: int) -> String:
	# Solo el español mete el pronombre como hueco aparte; las traducciones lo llevan en la frase.
	if Loc.language != "es":
		return ""
	return "la" if _fem(t) else "lo"


## «tu caballo de f4», «la dama rival de e5», «el rey blanco de f1».
static func name_at(pos: Chess, s: int, me: int, with_square: bool = true) -> String:
	var p: int = pos.b[s]
	if p == 0:
		return Chess.sq_name(s)
	var t := Chess.type_of(p)
	var c := Chess.color_of(p)
	var base := ""
	if me < 0:
		var adj := ("blanca" if c == 0 else "negra") if _fem(t) else ("blanco" if c == 0 else "negro")
		base = "%s %s %s" % [_art(t), NOUN[t], adj]
	elif c == me:
		base = "tu %s" % NOUN[t]
	else:
		base = "%s %s rival" % [_art(t), NOUN[t]]
	if Loc.language != "es":
		return Loc.t(base) + (Loc.f(" de %s", Chess.sq_name(s)) if with_square else "")
	return base + (" de " + Chess.sq_name(s) if with_square else "")


static func cap(text: String) -> String:
	return text.substr(0, 1).to_upper() + text.substr(1) if text != "" else text


## «e2», «e2 y g2», «e2, f2 y g2».
static func join(items: Array) -> String:
	var parts: Array = []
	for x in items:
		parts.append(str(x))
	if parts.size() <= 1:
		return "".join(parts)
	return Loc.list_sep().join(parts.slice(0, parts.size() - 1)) + Loc.list_and() + str(parts[parts.size() - 1])


static func squares(list: Array) -> String:
	var names: Array = []
	for s in list:
		names.append(Chess.sq_name(int(s)))
	return join(names)


# ---------------------------------------------------------------- geometría

## Casillas que ataca la pieza de `s` (sin mirar clavadas): las deslizantes, hasta la primera pieza, incluida.
static func attacks_from(pos: Chess, s: int) -> Array:
	var out: Array = []
	var p: int = pos.b[s]
	if p == 0:
		return out
	var t := Chess.type_of(p)
	var c := Chess.color_of(p)
	var f := s & 7
	var r := s >> 3
	if t == Chess.PAWN:
		var nr := r + (1 if c == 0 else -1)
		if nr >= 0 and nr < 8:
			if f > 0:
				out.append(f - 1 + 8 * nr)
			if f < 7:
				out.append(f + 1 + 8 * nr)
		return out
	if t == Chess.KNIGHT or t == Chess.KING:
		for d in (KNIGHT_D if t == Chess.KNIGHT else KING_D):
			var nf: int = f + d.x
			var nr2: int = r + d.y
			if nf >= 0 and nf < 8 and nr2 >= 0 and nr2 < 8:
				out.append(nf + 8 * nr2)
		return out
	var dirs: Array = []
	if t == Chess.BISHOP or t == Chess.QUEEN:
		dirs.append_array(DIAG)
	if t == Chess.ROOK or t == Chess.QUEEN:
		dirs.append_array(ORTHO)
	for d: Vector2i in dirs:
		var nf: int = f + d.x
		var nr3: int = r + d.y
		while nf >= 0 and nf < 8 and nr3 >= 0 and nr3 < 8:
			var q: int = nf + 8 * nr3
			out.append(q)
			if pos.b[q] != 0:
				break
			nf += d.x
			nr3 += d.y
	return out


## Casillas de las piezas del bando `color` que atacan `target`.
static func attackers(pos: Chess, target: int, color: int) -> Array:
	var out: Array = []
	for s in 64:
		var p: int = pos.b[s]
		if p != 0 and Chess.color_of(p) == color and attacks_from(pos, s).has(target):
			out.append(s)
	return out


## ¿Están `a`, `b` y `c` en la misma fila, columna o diagonal, con `b` entre medias o más allá de `a` desde `c`?
static func _same_line(from: int, through: int, to: int) -> bool:
	var d1 := Vector2i((through & 7) - (from & 7), (through >> 3) - (from >> 3))
	var d2 := Vector2i((to & 7) - (from & 7), (to >> 3) - (from >> 3))
	if d1 == Vector2i.ZERO or d2 == Vector2i.ZERO:
		return false
	var u1 := Vector2i(signi(d1.x), signi(d1.y))
	var u2 := Vector2i(signi(d2.x), signi(d2.y))
	if u1 != u2:
		return false
	# Misma dirección y alineadas (fila, columna o diagonal exacta).
	var aligned1 := d1.x == 0 or d1.y == 0 or absi(d1.x) == absi(d1.y)
	var aligned2 := d2.x == 0 or d2.y == 0 or absi(d2.x) == absi(d2.y)
	return aligned1 and aligned2


## «por la fila 1», «por la columna e», «en diagonal» o nada (caballo, peón).
static func line_word(from: int, to: int) -> String:
	var t := Vector2i((to & 7) - (from & 7), (to >> 3) - (from >> 3))
	if t.y == 0:
		return Loc.f(" por la fila %d", ((from >> 3) + 1))
	if t.x == 0:
		return Loc.f(" por la columna %s", "abcdefgh"[from & 7])
	if absi(t.x) == absi(t.y):
		return Loc.t(" en diagonal")
	return ""


static func _line_noun(from: int, to: int) -> String:
	var t := Vector2i((to & 7) - (from & 7), (to >> 3) - (from >> 3))
	if t.y == 0:
		return Loc.f("la fila %d", ((from >> 3) + 1))
	if t.x == 0:
		return Loc.f("la columna %s", "abcdefgh"[from & 7])
	return Loc.t("esa diagonal")


static func _between(a: int, b: int) -> Array:
	var out: Array = []
	var d := Vector2i(signi((b & 7) - (a & 7)), signi((b >> 3) - (a >> 3)))
	var f := (a & 7) + d.x
	var r := (a >> 3) + d.y
	while f + 8 * r != b and f >= 0 and f < 8 and r >= 0 and r < 8:
		out.append(f + 8 * r)
		f += d.x
		r += d.y
	return out


static func _arrow(from: int, to: int, tone: String) -> Dictionary:
	return {"from": from, "to": to, "tone": tone}


static func _par(text: String, arrows: Array, pos: Chess, move: Array = []) -> Dictionary:
	if Loc.language != "es":
		# Huecos que en otro idioma quedan vacíos (pronombres, artículos): sin dobles espacios.
		while text.contains("  "):
			text = text.replace("  ", " ")
		text = text.replace(" .", ".").replace(" ,", ",").strip_edges()
		text = Loc.t(text)
		if Loc.language == "ja":
			text = _ja_punct(text)
	return {"text": text, "arrows": arrows, "fen": pos.fen(), "move": move}


## Puntuación japonesa en las frases compuestas con trozos (que llegan con la del español) y sin espacios junto a
## los caracteres japoneses.
static func _ja_punct(text: String) -> String:
	text = text.replace(" (", "（").replace("(", "（").replace(")", "）").replace(": ", "：").replace(", ", "、")
	text = text.replace(". ", "。")
	if text.ends_with("."):
		text = text.substr(0, text.length() - 1) + "。"
	var re := RegEx.create_from_string(" (?=[\\x{3000}-\\x{9FFF}\\x{FF00}-\\x{FFEF}])|(?<=[\\x{3000}-\\x{9FFF}\\x{FF00}-\\x{FFEF}]) ")
	return re.sub(text, "", true)


static func _san(pos: Chess, m: int) -> String:
	return SanEs.san(pos, m)


# ---------------------------------------------------------------- jaque: por qué solo quedan esas salidas

## Análisis de un jaque en `pos` (le toca al bando en jaque): quién da jaque, qué casillas tiene el rey y quién se
## las quita, si se puede comer o tapar. Devuelve los datos; los párrafos se escriben en escape_paras.
static func check_facts(pos: Chess) -> Dictionary:
	var side := pos.turn
	var k := pos.king_sq(side)
	var checkers := attackers(pos, k, 1 - side)
	var legal := pos.legal_moves()
	var king_ok: Array = []
	var own: Array = []
	var on_line: Array = []
	var covered := {}  # atacante → casillas
	var defended := {}  # casilla con pieza rival defendida → defensores
	var bare := pos.copy()
	bare.b[k] = 0
	for d in KING_D:
		var f: int = (k & 7) + d.x
		var r: int = (k >> 3) + d.y
		if f < 0 or f > 7 or r < 0 or r > 7:
			continue
		var n: int = f + 8 * r
		var occ: int = pos.b[n]
		if occ != 0 and Chess.color_of(occ) == side:
			own.append(n)
			continue
		var ok := false
		for m in legal:
			if Chess.move_from(m) == k and Chess.move_to(m) == n:
				ok = true
		if ok:
			king_ok.append(n)
			continue
		# Por qué no: sigue en la línea de una pieza que da jaque, o la ataca otra pieza.
		var by := attackers(bare, n, 1 - side)
		var lined := false
		for c in checkers:
			var ct := Chess.type_of(pos.b[c])
			if (ct == Chess.ROOK or ct == Chess.BISHOP or ct == Chess.QUEEN) and _same_line(c, k, n) and by.has(c):
				lined = true
		if lined:
			on_line.append(n)
			continue
		if occ != 0:
			defended[n] = by
			continue
		# Mejor nombrar una sola pieza por casilla: la que más casillas quita.
		for a in by:
			if not covered.has(a):
				covered[a] = []
			(covered[a] as Array).append(n)
	# Cada casilla, a un solo atacante (el que más casillas cubre primero).
	var assigned := {}
	var by_attacker := {}
	var order: Array = covered.keys()
	order.sort_custom(func(x: int, y: int) -> bool: return (covered[x] as Array).size() > (covered[y] as Array).size())
	for a: int in order:
		for n: int in covered[a]:
			if assigned.has(n):
				continue
			assigned[n] = a
			if not by_attacker.has(a):
				by_attacker[a] = []
			(by_attacker[a] as Array).append(n)
	var captures: Array = []
	var blocks: Array = []
	if checkers.size() == 1:
		var c: int = checkers[0]
		var between := _between(c, k)
		for m in legal:
			var to := Chess.move_to(m)
			if to == c:
				captures.append(m)
			elif between.has(to) and Chess.move_from(m) != k:
				blocks.append(m)
	return {"king": k, "checkers": checkers, "legal": legal, "king_ok": king_ok, "own": own, "on_line": on_line, "by_attacker": by_attacker, "defended": defended, "captures": captures, "blocks": blocks}


## Párrafos que explican un jaque en `pos`: por qué solo quedan las salidas que quedan. `played` es la jugada que se
## hizo (-1 si se explica un mate). Con `whose` = "su"/"tu" se nombra el rey.
static func escape_paras(pos: Chess, played: int, me: int) -> Array:
	var f := check_facts(pos)
	var out: Array = []
	var k: int = f["king"]
	var checkers: Array = f["checkers"]
	var legal: PackedInt32Array = f["legal"]
	var king := name_at(pos, k, me, false)
	if checkers.is_empty():
		return out
	var c: int = checkers[0]
	if checkers.size() == 1:
		out.append(_par(Loc.f("%s está en jaque: %s lo ataca%s.", [cap(king), name_at(pos, c, me), line_word(c, k)]), [_arrow(c, k, "bad")], pos))
	else:
		var names: Array = []
		var arrows: Array = []
		for x: int in checkers:
			names.append(name_at(pos, x, me))
			arrows.append(_arrow(x, k, "bad"))
		out.append(_par(Loc.f("%s está en jaque doble: %s lo atacan a la vez. Contra dos jaques no vale comer ni tapar: solo puede mover el rey.", [cap(king), join(names)]), arrows, pos))
	# Las casillas del rey.
	var on_line: Array = f["on_line"]
	on_line.sort()
	var king_ok: Array = f["king_ok"]
	var by_attacker: Dictionary = f["by_attacker"]
	var candidates: Array = king_ok.duplicate()
	for a: int in by_attacker:
		candidates.append_array(by_attacker[a])
	var defended: Dictionary = f["defended"]
	candidates.append_array(defended.keys())
	candidates.sort()
	var ct := Chess.type_of(pos.b[c])
	var slider := ct == Chess.ROOK or ct == Chess.BISHOP or ct == Chess.QUEEN
	var text := ""
	var arrows2: Array = []
	for n: int in candidates:
		arrows2.append(_arrow(k, n, "info"))
	if checkers.size() == 1 and slider and not on_line.is_empty():
		text = Loc.f("Mover el rey dentro de %s no sirve: %s %s en la línea de %s.", [_line_noun(c, k), squares(on_line), Loc.t("sigue") if on_line.size() == 1 else Loc.t("siguen"), name_at(pos, c, me, false)])
		if candidates.is_empty():
			text += Loc.t(" Y fuera de ella no tiene ninguna casilla libre.")
		else:
			text += Loc.f(" Fuera de ella, %s %s.", [Loc.t("tiene una casilla:") if candidates.size() == 1 else Loc.t("tiene %s casillas:") % _count_word(candidates.size()), squares(candidates)])
		for n: int in on_line:
			arrows2.append(_arrow(k, n, "bad"))
	elif candidates.is_empty():
		text = Loc.t("El rey no tiene ninguna casilla libre a su alrededor.")
	else:
		text = Loc.f("Para escapar, el rey podría ir a %s.", squares(candidates))
	var own: Array = f["own"]
	own.sort()
	if not own.is_empty() and own.size() <= 3:
		text += Loc.f(" En %s %s sus propias piezas.", [squares(own), Loc.t("está una de") if own.size() == 1 else Loc.t("están")])
	out.append(_par(text, arrows2, pos))
	# Quién quita cada casilla.
	if not by_attacker.is_empty() or not defended.is_empty():
		var phrases: Array = []
		var arrows3: Array = []
		for a: int in by_attacker:
			var list: Array = by_attacker[a]
			list.sort()
			phrases.append(Loc.f("%s controla %s", [name_at(pos, a, me), squares(list)]))
			for n: int in list:
				arrows3.append(_arrow(a, n, "bad"))
		for n: int in defended:
			var defs: Array = defended[n]
			if defs.is_empty():
				continue
			phrases.append(Loc.f("%s no se puede comer porque %s %s defiende", [name_at(pos, n, me), name_at(pos, int(defs[0]), me), _pron(Chess.type_of(pos.b[n]))]))
			arrows3.append(_arrow(int(defs[0]), n, "bad"))
		var lead := Loc.t("Pero ") if not king_ok.is_empty() or candidates.size() > 0 else ""
		var t3 := lead + join(phrases) + "."
		if king_ok.size() == 1 and candidates.size() > 1:
			t3 += Loc.f(" Solo le queda %s.", Chess.sq_name(int(king_ok[0])))
		elif king_ok.is_empty() and candidates.size() > 0:
			t3 += Loc.t(" El rey no puede moverse.")
		out.append(_par(cap(t3), arrows3, pos))
	# Comer o tapar.
	if checkers.size() == 1:
		var captures: Array = f["captures"]
		var blocks: Array = f["blocks"]
		var can_block := slider and not _between(c, k).is_empty()
		var arrows4: Array = []
		var t4 := ""
		if captures.is_empty() and (blocks.is_empty() or not can_block):
			t4 = Loc.f("Nada puede comer %s", name_at(pos, c, me))
			t4 += Loc.t(" ni ponerse en medio.") if can_block else "."
			if ct == Chess.KNIGHT:
				t4 += Loc.t(" Y al jaque de un caballo no se le puede poner nada delante.")
		else:
			var parts: Array = []
			if not captures.is_empty():
				var sans: Array = []
				for m: int in captures:
					sans.append(_san(pos, m))
					arrows4.append(_arrow(Chess.move_from(m), Chess.move_to(m), "info"))
				parts.append(Loc.f("puede comer %s (%s)", [name_at(pos, c, me), join(sans)]))
			if not blocks.is_empty() and can_block:
				var sans2: Array = []
				for m: int in blocks:
					sans2.append(_san(pos, m))
					arrows4.append(_arrow(Chess.move_from(m), Chess.move_to(m), "info"))
				parts.append(Loc.f("puede taparse (%s)", join(sans2)))
			t4 = Loc.t("También ") + join(parts) + "."
		out.append(_par(cap(t4), arrows4, pos))
	# Conclusión.
	if played < 0:
		if legal.is_empty():
			out.append(_par("No le queda ninguna jugada: es jaque mate.", [], pos))
		return out
	var san := _san(pos, played)
	var mv := [Chess.move_from(played), Chess.move_to(played)]
	if legal.size() == 1:
		out.append(_par(Loc.f("Así que %s era la única jugada posible.", san), [_arrow(mv[0], mv[1], "good")], pos, mv))
	else:
		var sans3: Array = []
		for m in legal:
			sans3.append(_san(pos, m))
		out.append(_par(Loc.f("Tenía %s salidas: %s. Eligió %s.", [_count_word(legal.size()), join(sans3), san]), [_arrow(mv[0], mv[1], "good")], pos, mv))
	return out


static func _count_word(n: int) -> String:
	var words := [Loc.t("cero"), Loc.t("una"), Loc.t("dos"), Loc.t("tres"), Loc.t("cuatro"), Loc.t("cinco"), Loc.t("seis"), Loc.t("siete"), Loc.t("ocho")]
	return words[n] if n < words.size() else str(n)


## Frase corta de por qué la respuesta a un jaque es forzada: «e2 y g2 las controla tu caballo de f4».
static func forced_reason(pos: Chess, me: int) -> String:
	var f := check_facts(pos)
	var by_attacker: Dictionary = f["by_attacker"]
	var parts: Array = []
	for a: int in by_attacker:
		var list: Array = by_attacker[a]
		list.sort()
		parts.append(Loc.f("%s %s %s", [squares(list), Loc.t("la controla") if list.size() == 1 else Loc.t("las controla"), name_at(pos, a, me)]))
	if parts.is_empty():
		return ""
	return join(parts)


# ---------------------------------------------------------------- qué consigue una jugada

## Hechos de una jugada: captura, jaque, ataque doble, amenazas, qué le queda al rival. Párrafos en la posición de
## antes (la jugada en verde) y, si conviene, en la de después.
static func move_paras(before: Chess, m: int, me: int) -> Array:
	var out: Array = []
	var from := Chess.move_from(m)
	var to := Chess.move_to(m)
	var side := before.turn
	var opp := 1 - side
	var after := before.after(m)
	var mover_t := Chess.type_of(before.b[from])
	var new_t := Chess.type_of(after.b[to])
	var mv := [from, to]
	var san := _san(before, m)
	var flag := Chess.move_flag(m)
	# 1. Qué hace.
	var does: Array = []
	var taken_sq := to
	if flag == Chess.F_EN_PASSANT:
		taken_sq = to + (-8 if side == 0 else 8)
	var taken: int = before.b[taken_sq]
	if flag == Chess.F_CASTLE_K or flag == Chess.F_CASTLE_Q:
		does.append(Loc.f("%s enroca: el rey se pone a salvo y la torre entra en juego", san))
	elif taken != 0:
		var tt := Chess.type_of(taken)
		var desc := name_at(before, taken_sq, me)
		var defended := after.attacked(to, opp)
		if not defended:
			does.append(Loc.f("%s come %s (no tenía defensa)", [san, desc]))
		elif int(VALUE[tt]) > int(VALUE[mover_t]):
			does.append(Loc.f("%s come %s, que vale más que %s: aunque %s recuperen, sale ganando", [san, desc, _art(mover_t) + " " + str(NOUN[mover_t]), ("se " + _pron(mover_t)) if Loc.language == "es" else ""]))
		else:
			does.append(Loc.f("%s come %s", [san, desc]))
	else:
		does.append(Loc.f("%s lleva %s a %s", [san, name_at(before, from, me, false), Chess.sq_name(to)]))
	if Chess.move_promo(m) > 0:
		does.append(Loc.f("el peón corona: ahora es %s %s", [Loc.t("una") if _fem(new_t) else Loc.t("un"), NOUN[new_t]]))
	var checkers: Array = []
	if after.in_check():
		checkers = attackers(after, after.king_sq(opp), side)
		var direct := checkers.has(to)
		if direct and checkers.size() == 1:
			does.append(Loc.f("da jaque al rey%s", line_word(to, after.king_sq(opp))))
		elif direct:
			does.append(Loc.t("da jaque doble"))
		else:
			does.append(Loc.f("al apartarse, %s da jaque al rey (jaque descubierto)", name_at(after, int(checkers[0]), me)))
	var arrows1: Array = [_arrow(from, to, "good")]
	out.append(_par(join(does) + ".", arrows1, before, mv))
	# 2. Mate.
	if after.is_checkmate():
		var mate := escape_paras(after, -1, me)
		if mate.size() > 1:
			for i in range(1, mate.size()):
				out.append(mate[i])
		else:
			out.append(_par("Es jaque mate.", [], after, mv))
		return out
	# 3. Ataque doble o amenaza con la pieza que llega.
	var targets: Array = []
	for s: int in attacks_from(after, to):
		var p: int = after.b[s]
		if p == 0 or Chess.color_of(p) != opp or Chess.type_of(p) == Chess.KING:
			continue
		var t := Chess.type_of(p)
		if int(VALUE[t]) > int(VALUE[new_t]) or not after.attacked(s, opp):
			targets.append(s)
	targets.sort_custom(func(x: int, y: int) -> bool: return int(VALUE[Chess.type_of(after.b[x])]) > int(VALUE[Chess.type_of(after.b[y])]))
	var replies := after.legal_moves()
	if not checkers.is_empty() and checkers.has(to) and not targets.is_empty():
		var tgt: int = targets[0]
		var arrows: Array = [_arrow(to, after.king_sq(opp), "bad"), _arrow(to, tgt, "bad")]
		var text := Loc.f("Es un ataque doble: %s da jaque y, a la vez, ataca %s.", [name_at(after, to, me, false), name_at(after, tgt, me)])
		if _wins_after_all(after, to, tgt, replies):
			text += Loc.f(" El rival tiene que sacar el rey del jaque y después %s se come %s.", [name_at(after, to, me, false), _art(Chess.type_of(after.b[tgt])) + " " + str(NOUN[Chess.type_of(after.b[tgt])])])
		out.append(_par(text, arrows, after, mv))
	elif checkers.is_empty() and targets.size() >= 2:
		var arrows5: Array = []
		var names: Array = []
		for s: int in targets.slice(0, 2):
			arrows5.append(_arrow(to, s, "bad"))
			names.append(name_at(after, s, me))
		var text2 := Loc.f("Es un ataque doble: %s ataca a la vez %s.", [name_at(after, to, me, false), join(names)])
		if _one_falls(after, to, targets.slice(0, 2), replies):
			text2 += Loc.t(" El rival no puede salvar las dos.")
		out.append(_par(text2, arrows5, after, mv))
	elif checkers.is_empty() and targets.size() == 1:
		var tgt2: int = targets[0]
		out.append(_par(Loc.f("Ahora %s amenaza comer %s.", [name_at(after, to, me, false), name_at(after, tgt2, me)]), [_arrow(to, tgt2, "bad")], after, mv))
		# La pieza amenazada no puede huir si está clavada contra su rey y no le queda ninguna jugada (por la línea
		# de la clavada a veces sí puede moverse: entonces no se dice).
		var stuck := true
		for rm in replies:
			if Chess.move_from(rm) == tgt2:
				stuck = false
				break
		for lt: Dictionary in (line_tactics(after, side) if stuck else []):
			if int(lt["front"]) == tgt2 and str(lt["kind"]) == "pin_king":
				out.append(_par(Loc.f("Y %s no puede huir: si se mueve, su rey quedaría en jaque.", name_at(after, tgt2, me, false)), [_arrow(int(lt["slider"]), tgt2, "bad"), _arrow(tgt2, int(lt["back"]), "info")], after, mv))
				break
	# 3b. Clavada o enfilada nueva: una pieza deslizante propia ataca una rival con otra detrás.
	var tactic := _new_line_tactic(before, after, side)
	if not tactic.is_empty():
		var sl: int = tactic["slider"]
		var fr: int = tactic["front"]
		var bk: int = tactic["back"]
		var arr: Array = [_arrow(sl, fr, "bad"), _arrow(fr, bk, "info")]
		match str(tactic["kind"]):
			"pin_king":
				out.append(_par(Loc.f("%s clava %s contra su rey: no se puede apartar de esa línea.", [cap(name_at(after, sl, me, false)), name_at(after, fr, me)]), arr, after, mv))
			"pin":
				out.append(_par(Loc.f("%s clava %s: si se aparta, %s queda a tiro.", [cap(name_at(after, sl, me, false)), name_at(after, fr, me), name_at(after, bk, me)]), arr, after, mv))
			"skewer_king":
				out.append(_par(Loc.f("Es una enfilada: el rey tiene que apartarse y entonces %s queda a tiro de %s.", [name_at(after, bk, me), name_at(after, sl, me, false)]), arr, after, mv))
			"skewer":
				out.append(_par(Loc.f("Es una enfilada: %s ataca %s y, si se aparta, %s queda a tiro.", [name_at(after, sl, me, false), name_at(after, fr, me), name_at(after, bk, me)]), arr, after, mv))
	# 3c. Sobrecarga: una pieza rival es la única que defiende dos cosas atacadas (una, por la pieza que llega).
	var over := overload(after, side, to)
	if not over.is_empty():
		var d: int = over["defender"]
		var duties: Array = over["duties"]
		out.append(_par(Loc.f("Sobrecarga: %s es la única pieza que defiende %s y %s, y no puede con las dos cosas.", [name_at(after, d, me), name_at(after, int(duties[0]), me), name_at(after, int(duties[1]), me)]), [_arrow(d, int(duties[0]), "info"), _arrow(d, int(duties[1]), "info"), _arrow(to, int(over["hit"]), "bad")], after, mv))
	# 4. Ataque descubierto (sin jaque): una pieza propia que ahora ve una pieza rival valiosa.
	if checkers.is_empty() and mover_t != Chess.KING:
		for s in 64:
			var p: int = after.b[s]
			if p == 0 or Chess.color_of(p) != side or s == to:
				continue
			var t2 := Chess.type_of(p)
			if t2 != Chess.ROOK and t2 != Chess.BISHOP and t2 != Chess.QUEEN:
				continue
			var now := attacks_from(after, s)
			var was := attacks_from(before, s)
			for q: int in now:
				var pq: int = after.b[q]
				if was.has(q) or pq == 0 or Chess.color_of(pq) != opp:
					continue
				var tq := Chess.type_of(pq)
				if tq != Chess.KING and (int(VALUE[tq]) > int(VALUE[t2]) or not after.attacked(q, opp)):
					out.append(_par(Loc.f("Al moverse, deja a %s atacando %s: un ataque descubierto.", [name_at(after, s, me), name_at(after, q, me)]), [_arrow(s, q, "bad")], after, mv))
					break
	# 5. Qué le queda al rival.
	var quiet := out.size() == 1 and taken == 0 and checkers.is_empty() and Chess.move_promo(m) == 0 and flag != Chess.F_CASTLE_K and flag != Chess.F_CASTLE_Q
	if replies.size() == 1:
		var only := replies[0]
		var reason := forced_reason(after, me) if after.in_check() else ""
		var t5 := Loc.f("Al rival solo le queda una jugada: %s", _san(after, only))
		t5 += (" (%s)." % reason) if reason != "" else "."
		out.append(_par(t5, [_arrow(Chess.move_from(only), Chess.move_to(only), "info")], after, mv))
	elif checkers.is_empty():
		var threat := mate_threat(after)
		if threat >= 0:
			var probe := after.copy()
			probe.turn = side
			probe.ep = -1
			out.append(_par(Loc.f("Y amenaza jaque mate con %s.", _san(probe, threat)), [_arrow(Chess.move_from(threat), Chess.move_to(threat), "bad")], after, mv))
	# 6. Jugada de posición (sin táctica): lo que mejora, con hechos del tablero.
	if quiet and out.size() == 1:
		out.append_array(position_paras(before, m, me))
	return out


# ---------------------------------------------------------------- clavadas, enfiladas y sobrecargas

## Clavadas y enfiladas del bando `side` en `pos`: una pieza deslizante suya ataca una pieza rival (front) y, detrás
## en la misma línea, hay otra rival (back). Tipos: "pin_king" (detrás está el rey: no puede apartarse), "pin"
## (detrás hay una que vale más), "skewer_king" (delante está el rey, en jaque: al apartarse, cae la de detrás) y
## "skewer" (delante vale más que detrás, y la de detrás no tiene defensa o vale más que la atacante).
static func line_tactics(pos: Chess, side: int) -> Array:
	var out: Array = []
	var opp := 1 - side
	for s in 64:
		var p: int = pos.b[s]
		if p == 0 or Chess.color_of(p) != side:
			continue
		var t := Chess.type_of(p)
		if t != Chess.ROOK and t != Chess.BISHOP and t != Chess.QUEEN:
			continue
		var dirs: Array = []
		if t == Chess.BISHOP or t == Chess.QUEEN:
			dirs.append_array(DIAG)
		if t == Chess.ROOK or t == Chess.QUEEN:
			dirs.append_array(ORTHO)
		for d: Vector2i in dirs:
			var found: Array = []
			var f: int = (s & 7) + d.x
			var r: int = (s >> 3) + d.y
			while f >= 0 and f < 8 and r >= 0 and r < 8 and found.size() < 2:
				var q: int = f + 8 * r
				if pos.b[q] != 0:
					found.append(q)
				f += d.x
				r += d.y
			if found.size() < 2:
				continue
			var fr: int = found[0]
			var bk: int = found[1]
			if Chess.color_of(pos.b[fr]) != opp or Chess.color_of(pos.b[bk]) != opp:
				continue
			var ft := Chess.type_of(pos.b[fr])
			var bt := Chess.type_of(pos.b[bk])
			var kind := ""
			if bt == Chess.KING:
				kind = "pin_king"
			elif ft == Chess.KING:
				# La de detrás cae si, cuando se aparte el rey, nadie más la defiende (o vale más que la atacante).
				var guards := attackers(pos, bk, opp)
				guards.erase(fr)
				if guards.is_empty() or int(VALUE[bt]) > int(VALUE[t]):
					kind = "skewer_king"
			elif int(VALUE[bt]) > int(VALUE[ft]):
				kind = "pin"
			elif int(VALUE[ft]) > int(VALUE[bt]) and (not pos.attacked(bk, opp) or int(VALUE[bt]) > int(VALUE[t])):
				kind = "skewer"
			if kind != "":
				out.append({"kind": kind, "slider": s, "front": fr, "back": bk})
	return out


## La clavada o enfilada que aparece con la jugada (no estaba antes), la más fuerte. {} si no hay.
static func _new_line_tactic(before: Chess, after: Chess, side: int) -> Dictionary:
	var old := {}
	for lt: Dictionary in line_tactics(before, side):
		old["%s:%d:%d" % [lt["kind"], lt["front"], lt["back"]]] = true
	var rank := {"skewer_king": 0, "pin_king": 1, "pin": 2, "skewer": 3}
	var best := {}
	for lt: Dictionary in line_tactics(after, side):
		if old.has("%s:%d:%d" % [lt["kind"], lt["front"], lt["back"]]):
			continue
		if best.is_empty() or int(rank[lt["kind"]]) < int(rank[best["kind"]]):
			best = lt
	return best


## Sobrecarga en `pos` (le toca al rival de `side`): una pieza rival es la única que defiende dos piezas suyas que
## están atacadas, y una de ellas la ataca la pieza de `hit_from`. {defender, duties: [2 casillas], hit} o {}.
static func overload(pos: Chess, side: int, hit_from: int) -> Dictionary:
	var opp := 1 - side
	var hits := attacks_from(pos, hit_from)
	var duties_of := {}
	for t in 64:
		var p: int = pos.b[t]
		if p == 0 or Chess.color_of(p) != opp or Chess.type_of(p) == Chess.KING:
			continue
		if attackers(pos, t, side).is_empty():
			continue
		var defs := attackers(pos, t, opp)
		if defs.size() != 1:
			continue
		var d: int = defs[0]
		if Chess.type_of(pos.b[d]) == Chess.KING:
			continue
		if not duties_of.has(d):
			duties_of[d] = []
		(duties_of[d] as Array).append(t)
	for d: int in duties_of:
		var duties: Array = duties_of[d]
		if duties.size() < 2:
			continue
		for t: int in duties:
			if hits.has(t):
				var other: int = duties[0] if duties[0] != t else duties[1]
				return {"defender": d, "duties": [t, other], "hit": t}
	return {}


## Desviación en la línea de la solución: tras la jugada `m`, la respuesta del rival aparta a la pieza que era la
## única que vigilaba la casilla de la jugada siguiente, que da mate, come o corona. Párrafo o {}.
static func deflection(before: Chess, m: int, rest: Array, me: int) -> Dictionary:
	if rest.size() < 2:
		return {}
	var after := before.after(m)
	var r := after.find_uci(str(rest[0]))
	if r < 0:
		return {}
	var x := Chess.move_from(r)
	var z := Chess.move_to(r)
	var nxt := after.after(r)
	var n := nxt.find_uci(str(rest[1]))
	if n < 0:
		return {}
	var y := Chess.move_to(n)
	var opp := after.turn
	if y == z or not attacks_from(after, x).has(y) or attackers(after, y, opp) != [x]:
		return {}
	# Si la pieza que acaba de mover ya ataca esa casilla, es un ataque directo (doble), no una desviación.
	if attacks_from(after, Chess.move_to(m)).has(y):
		return {}
	if not attackers(nxt, y, opp).is_empty():
		return {}
	var matters := nxt.after(n).is_checkmate() or (nxt.b[y] != 0 and Chess.color_of(nxt.b[y]) == opp) or Chess.move_promo(n) > 0
	if not matters:
		return {}
	var forced := Chess.move_to(r) == Chess.move_to(m) or after.in_check() or after.legal_moves().size() == 1
	if not forced:
		return {}
	var who := name_at(after, x, me)
	var nsan := _san(nxt, n)
	var text := ""
	if Chess.move_to(r) == Chess.move_to(m):
		text = Loc.f("Es una desviación: al comer en %s, %s deja de vigilar %s, y llega %s.", [Chess.sq_name(z), who, Chess.sq_name(y), nsan])
	else:
		text = Loc.f("Es una desviación: %s tiene que apartarse y deja de vigilar %s; entonces llega %s.", [who, Chess.sq_name(y), nsan])
	return _par(text, [_arrow(x, y, "info"), _arrow(x, z, "bad"), _arrow(Chess.move_from(n), y, "good")], after, [Chess.move_from(m), Chess.move_to(m)])


# ---------------------------------------------------------------- jugadas de posición

## Lo que mejora una jugada tranquila, con hechos del tablero (hasta dos): peón pasado, desarrollo, centro, columna
## abierta, rey activo en el final y movilidad de la pieza.
static func position_paras(before: Chess, m: int, me: int) -> Array:
	var out: Array = []
	var from := Chess.move_from(m)
	var to := Chess.move_to(m)
	var side := before.turn
	var after := before.after(m)
	var t := Chess.type_of(before.b[from])
	var mv := [from, to]
	var home_rank := 0 if side == 0 else 7
	# Peón pasado.
	if t == Chess.PAWN and _passed(after, to, side):
		var left := (7 - (to >> 3)) if side == 0 else (to >> 3)
		var text := Loc.f("El peón de %s es pasado: ningún peón rival puede pararlo.", Chess.sq_name(to))
		text += Loc.t(" Le queda 1 casilla para coronar.") if left == 1 else Loc.f(" Le quedan %d casillas para coronar.", left)
		out.append(_par(text, [_arrow(to, (to & 7) + 8 * (7 if side == 0 else 0), "info")], after, mv))
	# Desarrollo: un caballo o un alfil que sale de su casilla inicial.
	if (t == Chess.KNIGHT or t == Chess.BISHOP) and (from >> 3) == home_rank and (to >> 3) != home_rank and before.full <= 15:
		var still := 0
		for f in [1, 2, 5, 6]:
			var q: int = f + 8 * home_rank
			var pq: int = after.b[q]
			if pq != 0 and Chess.color_of(pq) == side and Chess.type_of(pq) == (Chess.KNIGHT if f == 1 or f == 6 else Chess.BISHOP):
				still += 1
		var text2 := Loc.f("Desarrolla %s: sale de su casilla inicial y entra en juego.", name_at(before, from, me, false))
		if still == 0:
			text2 += Loc.t(" Ya no queda ninguna pieza menor sin desarrollar.")
		elif still == 1:
			text2 += Loc.t(" Queda 1 pieza menor sin desarrollar.")
		else:
			text2 += Loc.f(" Quedan %d piezas menores sin desarrollar.", still)
		out.append(_par(text2, [_arrow(from, to, "good")], after, mv))
	# Centro: un peón que llega a d4, e4, d5 o e5.
	if t == Chess.PAWN and [27, 28, 35, 36].has(to) and out.size() < 2 and not _endgame(after):
		var ctrl: Array = []
		for q: int in attacks_from(after, to):
			if [26, 27, 28, 29, 34, 35, 36, 37].has(q):
				ctrl.append(q)
		if not ctrl.is_empty():
			var arrows: Array = []
			for q: int in ctrl:
				arrows.append(_arrow(to, q, "info"))
			out.append(_par(Loc.f("Gana espacio en el centro: desde %s, el peón controla %s.", [Chess.sq_name(to), squares(ctrl)]), arrows, after, mv))
	# Columna abierta o semiabierta para una torre o la dama.
	if (t == Chess.ROOK or t == Chess.QUEEN) and (from & 7) != (to & 7) and out.size() < 2:
		var file := to & 7
		var mine := 0
		var theirs := 0
		var first := -1
		for rr in 8:
			var q: int = file + 8 * rr
			var pq: int = after.b[q]
			if pq != 0 and Chess.type_of(pq) == Chess.PAWN:
				if Chess.color_of(pq) == side:
					mine += 1
				else:
					theirs += 1
		var step := 8 if side == 0 else -8
		var q2 := to + step
		while q2 >= 0 and q2 < 64:
			if after.b[q2] != 0:
				first = q2
				break
			q2 += step
		var letter := "abcdefgh"[file]
		if mine == 0 and theirs == 0:
			out.append(_par(Loc.f("%s ocupa la columna %s, abierta: sin peones que la tapen.", [cap(name_at(after, to, me, false)), letter]), [_arrow(to, file + 8 * (7 if side == 0 else 0), "info")], after, mv))
		elif mine == 0 and first >= 0 and Chess.color_of(after.b[first]) != side:
			out.append(_par(Loc.f("%s ocupa la columna %s, sin peones propios delante: presiona %s.", [cap(name_at(after, to, me, false)), letter, name_at(after, first, me)]), [_arrow(to, first, "info")], after, mv))
	# El rey en el final: sin damas y con poco material, se acerca al centro.
	if t == Chess.KING and out.size() < 2 and _endgame(after):
		if _center_dist(to) < _center_dist(from):
			out.append(_par("En el final, el rey también ataca y defiende: se acerca al centro.", [_arrow(from, to, "good")], after, mv))
	# Movilidad: la pieza pasa a ver muchas más casillas.
	if t != Chess.PAWN and t != Chess.KING and out.size() < 2:
		var was := _mobility(before, from, side)
		var now := _mobility(after, to, side)
		if now - was >= 3:
			out.append(_par(Loc.f("%s gana movilidad: pasa de %d a %d casillas.", [cap(name_at(after, to, me, false)), was, now]), [_arrow(from, to, "good")], after, mv))
	return out.slice(0, 2)


static func _passed(pos: Chess, s: int, side: int) -> bool:
	var f := s & 7
	var r := s >> 3
	for ff in range(maxi(0, f - 1), mini(7, f + 1) + 1):
		var rr := r + (1 if side == 0 else -1)
		while rr >= 0 and rr < 8:
			var p: int = pos.b[ff + 8 * rr]
			if p != 0 and Chess.type_of(p) == Chess.PAWN and Chess.color_of(p) != side:
				return false
			rr += 1 if side == 0 else -1
	return true


## Final: sin damas y con poco material de piezas (cada bando, como mucho una torre y una pieza menor).
static func _endgame(pos: Chess) -> bool:
	var mat := [0, 0]
	for s in 64:
		var p: int = pos.b[s]
		if p == 0:
			continue
		var t := Chess.type_of(p)
		if t == Chess.QUEEN:
			return false
		if t != Chess.PAWN and t != Chess.KING:
			mat[Chess.color_of(p)] += int(VALUE[t])
	return int(mat[0]) <= 8 and int(mat[1]) <= 8


static func _center_dist(s: int) -> float:
	return absf(float(s & 7) - 3.5) + absf(float(s >> 3) - 3.5)


## Casillas que ve una pieza (sin contar las ocupadas por las suyas).
static func _mobility(pos: Chess, s: int, side: int) -> int:
	var n := 0
	for q: int in attacks_from(pos, s):
		var p: int = pos.b[q]
		if p == 0 or Chess.color_of(p) != side:
			n += 1
	return n


## ¿Tras cualquier respuesta, la pieza de `at` puede comer la de `target`?
static func _wins_after_all(pos: Chess, at: int, target: int, replies: PackedInt32Array) -> bool:
	if replies.is_empty():
		return false
	var piece: int = pos.b[target]
	for r in replies:
		var nxt := pos.after(r)
		if nxt.b[target] != piece or nxt.b[at] != pos.b[at]:
			return false
		var ok := false
		for m in nxt.legal_moves():
			if Chess.move_from(m) == at and Chess.move_to(m) == target:
				ok = true
				break
		if not ok:
			return false
	return true


## ¿Tras cualquier respuesta, la pieza de `at` puede comer alguna de `targets`?
static func _one_falls(pos: Chess, at: int, targets: Array, replies: PackedInt32Array) -> bool:
	if replies.is_empty():
		return false
	for r in replies:
		var nxt := pos.after(r)
		if nxt.b[at] != pos.b[at]:
			return false
		var ok := false
		for m in nxt.legal_moves():
			if Chess.move_from(m) == at and targets.has(Chess.move_to(m)) and nxt.b[Chess.move_to(m)] == pos.b[Chess.move_to(m)]:
				ok = true
				break
		if not ok:
			return false
	return true


## ¿Hay una pieza del bando que mueve en `pos` (no el rey; un caballo o más) que cae haga lo que haga? Devuelve
## [su casilla, la casilla de quien la ataca] o []. Se mira primero la que más vale.
static func _falls(pos: Chess) -> Array:
	var side := pos.turn
	var opp := 1 - side
	var replies := pos.legal_moves()
	if replies.is_empty():
		return []
	var cands: Array = []
	for sq in 64:
		var p: int = pos.b[sq]
		if p == 0 or Chess.color_of(p) != side:
			continue
		var t := Chess.type_of(p)
		if t == Chess.KING or int(VALUE[t]) < 3:
			continue
		for a: int in attackers(pos, sq, opp):
			if int(VALUE[Chess.type_of(pos.b[a])]) < int(VALUE[t]) or not pos.attacked(sq, side):
				cands.append([sq, a])
				break
	cands.sort_custom(func(x: Array, y: Array) -> bool: return int(VALUE[Chess.type_of(pos.b[int(x[0])])]) > int(VALUE[Chess.type_of(pos.b[int(y[0])])]))
	for c: Array in cands:
		if _falls_always(pos, int(c[0]), replies):
			return c
	return []


## ¿La pieza de `target` cae tras cualquiera de las `replies` de su bando? «Cae»: el otro bando puede comérsela con
## una pieza que vale menos, o gratis (sin que se la recuperen), o dar mate. Si con alguna respuesta su bando se
## lleva antes una pieza (un caballo o más), no se afirma nada.
static func _falls_always(pos: Chess, target: int, replies: PackedInt32Array) -> bool:
	var side := pos.turn
	var tv := int(VALUE[Chess.type_of(pos.b[target])])
	for r in replies:
		var hit: int = pos.b[Chess.move_to(r)]
		if hit != 0 and int(VALUE[Chess.type_of(hit)]) >= 3:
			return false
		var nxt := pos.after(r)
		var at := Chess.move_to(r) if Chess.move_from(r) == target else target
		if nxt.b[at] == 0 or Chess.color_of(nxt.b[at]) != side:
			return false
		var ok := false
		for m in nxt.legal_moves():
			var then := nxt.after(m)
			if then.is_checkmate():
				ok = true
				break
			if Chess.move_to(m) != at:
				continue
			if int(VALUE[Chess.type_of(nxt.b[Chess.move_from(m)])]) < tv or not then.attacked(at, side):
				ok = true
				break
		if not ok:
			return false
	return true


## Si el bando que acaba de mover volviera a jugar, ¿daría mate? Devuelve esa jugada (en la posición con el turno
## cambiado) o −1.
static func mate_threat(after: Chess) -> int:
	if after.in_check():
		return -1
	var probe := after.copy()
	probe.turn = 1 - after.turn
	probe.ep = -1
	if probe.in_check():
		return -1
	for m in probe.legal_moves():
		if probe.after(m).is_checkmate():
			return m
	return -1


## Etiqueta corta de lo que consigue una jugada, para resumir una combinación: «jaque mate», «ataque doble al rey y
## la dama», «come la dama», «jaque».
static func short_tag(before: Chess, m: int) -> String:
	var after := before.after(m)
	var opp := 1 - before.turn
	var to := Chess.move_to(m)
	if after.is_checkmate():
		return Loc.t("jaque mate")
	var new_t := Chess.type_of(after.b[to])
	var check := after.in_check()
	var best := -1
	for s: int in attacks_from(after, to):
		var p: int = after.b[s]
		if p == 0 or Chess.color_of(p) != opp or Chess.type_of(p) == Chess.KING:
			continue
		var t := Chess.type_of(p)
		if (int(VALUE[t]) > int(VALUE[new_t]) or not after.attacked(s, opp)) and (best < 0 or int(VALUE[t]) > int(VALUE[Chess.type_of(after.b[best])])):
			best = s
	if check and best >= 0 and attackers(after, after.king_sq(opp), before.turn).has(to):
		return Loc.f("ataque doble al rey y %s", (_art(Chess.type_of(after.b[best])) + " " + str(NOUN[Chess.type_of(after.b[best])])))
	var taken: int = before.b[to]
	if taken != 0 and Chess.type_of(taken) >= Chess.KNIGHT:
		return Loc.f("come %s", (_art(Chess.type_of(taken)) + " " + str(NOUN[Chess.type_of(taken)])))
	if check:
		return Loc.t("jaque")
	if best >= 0:
		return Loc.f("ataca %s", (_art(Chess.type_of(after.b[best])) + " " + str(NOUN[Chess.type_of(after.b[best])])))
	return ""


# ---------------------------------------------------------------- las otras jugadas del rival (con el motor)

## Cuántas de las otras jugadas se explican una a una (las demás, en una frase).
const MAX_ALTS := 3
## Hasta qué mate se dice «hay mate en N»; más lejos no enseña nada.
const MAX_MATE := 5


## ¿El análisis del motor dice que otra jugada aguantaba claramente más que `m`? Entonces `m` no es «su mejor defensa».
static func has_better_defense(before: Chess, m: int) -> bool:
	var entry := DefenseData.lookup(before)
	if entry.is_empty() or str(entry.get("j", "")) != Chess.uci(m):
		return false
	for o: Array in entry.get("o", []):
		if DefenseData.compare(entry.get("v"), o[1]) > 0:
			return true
	return false


## Qué pasaba con las otras jugadas del rival, con el análisis de Stockfish (DefenseData) y comprobando en el tablero
## lo que se afirma. Primero las peores, de la más castigada a la menos: el mate, la pieza que se come, el jaque que
## además ataca una pieza que cae o, si no hay nada tan claro, que queda todavía peor (eso lo dice el motor). Después,
## las que aguantaban más o menos igual. Al final, por qué la jugada hecha, si se puede decir. Cada párrafo enseña en
## el tablero la posición tras esa otra jugada. [] si la posición no está analizada.
## Con `reveal` = false (el problema aún no está resuelto) no se da la jugada siguiente de la solución: ni como lo que
## «seguiría», ni como castigo de otra jugada, ni contando que a la pieza que come se la comen después.
## Antes solo se decía «De todas sus jugadas, es la que más resiste» (Pablo, 17-11: un jugador inexperto no entiende
## por qué el rival entrega la dama).
static func alternatives_paras(before: Chess, m: int, me: int, rest: Array = [], reveal: bool = true) -> Array:
	var entry := DefenseData.lookup(before)
	if entry.is_empty() or str(entry.get("j", "")) != Chess.uci(m):
		return []
	var played: Variant = entry.get("v")
	var others: Array = entry.get("o", [])
	var better: Array = []
	var worse: Array = []
	var same: Array = []
	for o: Array in others:
		var alt := before.find_uci(str(o[0]))
		if alt < 0 or alt == m:
			return []
		var item := {"move": alt, "val": o[1], "pv": o[2]}
		var c := DefenseData.compare(played, o[1])
		if c > 0:
			better.append(item)
		elif c < 0:
			worse.append(item)
		else:
			same.append(item)
	var out: Array = []
	if not better.is_empty():
		# Otra aguantaba más: se dice eso y nada más (la jugada hecha no es «la que menos pierde»).
		better.sort_custom(func(x: Dictionary, y: Dictionary) -> bool: return DefenseData.rank(x["val"]) > DefenseData.rank(y["val"]))
		for item: Dictionary in better.slice(0, MAX_ALTS):
			var p := _alt_para(before, item, 1, me, _hidden(item, rest, reveal))
			if not p.is_empty():
				out.append(p)
		return out
	# La más castigada, primero.
	worse.sort_custom(func(x: Dictionary, y: Dictionary) -> bool: return DefenseData.rank(x["val"]) < DefenseData.rank(y["val"]))
	var left: Array = []
	for item: Dictionary in worse:
		var p := {} if out.size() >= MAX_ALTS else _alt_para(before, item, -1, me, _hidden(item, rest, reveal))
		if p.is_empty():
			left.append(item)
		else:
			out.append(p)
	# Las que aguantaban parecido, juntas las que tienen la misma continuación. Si lo que seguiría es la jugada
	# siguiente de la solución, no se dice: ya se verá (y, mientras se resuelve, sería dar la respuesta).
	var groups := {}
	var order: Array = []
	for item: Dictionary in same:
		var follow := ""
		var pv: Array = item["pv"]
		if reveal and not pv.is_empty() and (rest.is_empty() or str(pv[0]) != str(rest[0])):
			var a := before.after(int(item["move"]))
			var r := a.find_uci(str(pv[0]))
			if r >= 0:
				follow = _san(a, r)
				item["ref"] = r
		if not groups.has(follow):
			groups[follow] = []
			order.append(follow)
		(groups[follow] as Array).append(item)
	for follow: String in order:
		var items: Array = groups[follow]
		if out.size() >= MAX_ALTS:
			left.append_array(items)
			continue
		out.append(_same_para(before, items, follow, DefenseData.mate_of(played) < 0))
	if out.is_empty():
		return []
	if not left.is_empty():
		var arrows: Array = []
		for item: Dictionary in left:
			arrows.append(_arrow(Chess.move_from(int(item["move"])), Chess.move_to(int(item["move"])), "info"))
		out.append(_par("Las demás jugadas tampoco eran mejores.", arrows, before))
	# Por qué la jugada hecha.
	var san := _san(before, m)
	var after := before.after(m)
	var to := Chess.move_to(m)
	var mv := [Chess.move_from(m), to]
	var taken: int = before.b[to]
	var mover_t := Chess.type_of(after.b[to])
	# ¿Come algo que vale menos y a la jugada siguiente se la comen a ella? Entonces la entrega a cambio de algo.
	var sac := false
	if reveal and taken != 0 and not rest.is_empty() and int(VALUE[Chess.type_of(taken)]) < int(VALUE[mover_t]):
		var next := after.find_uci(str(rest[0]))
		sac = next >= 0 and Chess.move_to(next) == to
	var all_worse := same.is_empty() and others.size() == before.legal_moves().size() - 1
	if all_worse:
		if DefenseData.mate_of(played) < 0:
			out.append(_par(Loc.f("Así que %s: es lo que más retrasa el mate.", san), [], after, mv))
		elif sac:
			out.append(_par(Loc.f("Así que %s: al menos se lleva %s a cambio. Es lo que menos pierde.", [san, name_at(before, to, me, false)]), [], after, mv))
		else:
			out.append(_par(Loc.f("Así que %s: de todas sus jugadas, es la que menos pierde.", san), [], after, mv))
	elif sac:
		out.append(_par(Loc.f("Con %s, al menos se lleva %s a cambio de %s.", [san, name_at(before, to, me, false), _art(mover_t) + " " + str(NOUN[mover_t])]), [], after, mv))
	return out


## ¿Hay que callar lo que seguiría a esta otra jugada? Sí, si el problema no está resuelto y es la misma jugada que el
## jugador tiene que encontrar.
static func _hidden(item: Dictionary, rest: Array, reveal: bool) -> bool:
	var pv: Array = item["pv"]
	return not reveal and not rest.is_empty() and not pv.is_empty() and str(pv[0]) == str(rest[0])


## El párrafo de otra jugada del rival: `kind` −1 si era peor, 1 si aguantaba más (las parecidas van juntas, en
## _same_para). Con `hide` no se dice qué seguiría. {} si la continuación del motor no cuadra con el tablero.
static func _alt_para(before: Chess, item: Dictionary, kind: int, me: int, hide: bool = false) -> Dictionary:
	var alt: int = item["move"]
	var pv: Array = item["pv"]
	var val: Variant = item["val"]
	if pv.is_empty():
		return {}
	var a := before.after(alt)  # mueve el que castiga
	if hide:
		# Lo que seguiría es la jugada que el jugador tiene que encontrar: solo se dice cómo queda.
		var only := [Chess.move_from(alt), Chess.move_to(alt)]
		return _par(Loc.f("%s aguantaba más." if kind > 0 else "Si %s, queda todavía peor.", _san(before, alt)), [], a, only)
	var ref := a.find_uci(str(pv[0]))
	if ref < 0:
		return {}
	var alt_san := _san(before, alt)
	var ref_san := _san(a, ref)
	var alt_mv := [Chess.move_from(alt), Chess.move_to(alt)]
	var ref_mv := [Chess.move_from(ref), Chess.move_to(ref)]
	var alt_arrow := _arrow(alt_mv[0], alt_mv[1], "info")
	var ref_arrow := _arrow(ref_mv[0], ref_mv[1], "good")
	if kind > 0:
		return _par(Loc.f("%s aguantaba más: seguiría %s.", [alt_san, ref_san]), [ref_arrow], a, alt_mv)
	var a2 := a.after(ref)
	# Peor: mate. Solo se cuenta si está cerca (un «mate en 16» no enseña nada: mejor lo que se ve en el tablero).
	var n := -DefenseData.mate_of(val)
	if n == 1 and a2.is_checkmate():
		return _par(Loc.f("Si %s, %s es jaque mate.", [alt_san, ref_san]), [alt_arrow], a2, ref_mv)
	if n == 2 or n == 3:
		var line := _mate_line(a, pv, n)
		if not line.is_empty():
			return _par(Loc.f("Si %s, llega el mate: %s.", [alt_san, " ".join(line[0])]), [], line[1], line[2])
	if n >= 2 and n <= MAX_MATE:
		return _par(Loc.f("Si %s, %s y hay mate en %d.", [alt_san, ref_san, n]), [alt_arrow], a2, ref_mv)
	# Peor sin mate (o con el mate lejos): lo que se ve en el tablero.
	var side := a.turn
	var from := Chess.move_from(ref)
	var to := Chess.move_to(ref)
	var hit: int = a.b[to]
	if hit != 0 and int(VALUE[Chess.type_of(hit)]) >= 3:
		var cv := int(VALUE[Chess.type_of(a.b[from])])
		if int(VALUE[Chess.type_of(hit)]) > cv or not a2.attacked(to, 1 - side):
			return _par(Loc.f("Si %s, %s se come %s.", [alt_san, ref_san, name_at(a, to, me)]), [alt_arrow], a2, ref_mv)
	var fall := _falls(a2)
	if not fall.is_empty():
		var tgt: int = fall[0]
		var by: int = fall[1]
		# ¿El ataque es nuevo (lo crea esta jugada, con la pieza que llega o al apartarse) o ya estaba?
		var fresh := not attacks_from(a, from if by == to else by).has(tgt)
		var arrows: Array = [alt_arrow]
		var who := name_at(a2, tgt, me)
		if a2.in_check():
			var k := a2.king_sq(1 - side)
			var checkers := attackers(a2, k, side)
			var word := "jaque doble" if checkers.size() >= 2 else ("jaque" if checkers.has(to) else "jaque descubierto")
			for c: int in checkers:
				arrows.append(_arrow(c, k, "bad"))
			arrows.append(_arrow(by, tgt, "bad"))
			if fresh:
				return _par(Loc.f("Si %s, %s es %s y además ataca %s, que cae sin remedio.", [alt_san, ref_san, word, who]), arrows, a2, ref_mv)
			return _par(Loc.f("Si %s, %s es %s y después cae %s.", [alt_san, ref_san, word, who]), arrows, a2, ref_mv)
		arrows.append(_arrow(by, tgt, "bad"))
		if fresh:
			return _par(Loc.f("Si %s, %s ataca %s, que cae sin remedio.", [alt_san, ref_san, who]), arrows, a2, ref_mv)
		return _par(Loc.f("Si %s, tras %s cae %s.", [alt_san, ref_san, who]), arrows, a2, ref_mv)
	# Nada tan claro en el tablero: lo dice el motor.
	return _par(Loc.f("Si %s, %s y queda todavía peor.", [alt_san, ref_san]), [alt_arrow], a2, ref_mv)


## El párrafo de las jugadas que aguantaban más o menos igual que la hecha (`items`, todas con la misma continuación
## `follow`, "" si no se dice). `mate`: la hecha también acaba en mate, igual de pronto.
static func _same_para(before: Chess, items: Array, follow: String, mate: bool) -> Dictionary:
	var sans: Array = []
	var arrows: Array = []
	for item: Dictionary in items:
		var alt: int = item["move"]
		sans.append(_san(before, alt))
		arrows.append(_arrow(Chess.move_from(alt), Chess.move_to(alt), "info"))
	var one := items.size() == 1
	var text := ""
	if mate:
		text = Loc.f("Con %s el mate llegaba igual.", join(sans)) if follow == "" else Loc.f("Con %s el mate llegaba igual: %s.", [join(sans), follow])
	elif follow == "":
		text = Loc.f("%s aguantaba más o menos igual." if one else "%s aguantaban más o menos igual.", join(sans))
	else:
		text = Loc.f("%s aguantaba más o menos igual: seguiría %s." if one else "%s aguantaban más o menos igual: seguiría %s.", [join(sans), follow])
	if one:
		# Una sola: se enseña en el tablero, con lo que seguiría.
		var alt: int = (items[0] as Dictionary)["move"]
		var a := before.after(alt)
		var shown: Array = []
		if (items[0] as Dictionary).has("ref"):
			var r: int = (items[0] as Dictionary)["ref"]
			shown.append(_arrow(Chess.move_from(r), Chess.move_to(r), "good"))
		return _par(text, shown, a, [Chess.move_from(alt), Chess.move_to(alt)])
	return _par(text, arrows, before)


## La línea de mate del motor, comprobada jugada a jugada: [jugadas escritas, posición final, última jugada], o []
## si no acaba en mate en `n` jugadas del que ataca.
static func _mate_line(a: Chess, pv: Array, n: int) -> Array:
	var need := 2 * n - 1
	if pv.size() < need:
		return []
	var p := a.copy()
	var sans: Array = []
	var last: Array = []
	for i in need:
		var mv := p.find_uci(str(pv[i]))
		if mv < 0:
			return []
		sans.append(_san(p, mv))
		last = [Chess.move_from(mv), Chess.move_to(mv)]
		p.apply(mv)
	if not p.is_checkmate():
		return []
	return [sans, p, last]


# ---------------------------------------------------------------- explicaciones completas

## Explicación de una jugada con su veredicto. `role`: "solution" (jugada de la solución, de quien aprende),
## "reply" (respuesta del rival dentro de la solución), "blunder" (la jugada del rival que abre el problema) o
## "free" (sin contexto). `rest`: las jugadas (UCI) que siguen en la solución, para resumir la combinación.
## `reveal`: si se puede contar lo que sigue en la solución. Mientras el problema no está resuelto va a false: se
## explica la jugada, pero no se da la respuesta (antes, «¿Por qué ha jugado eso el rival?» decía «Pero es un error:
## permite Cxh6+ y, tras Dxh6, Dxh6»: la solución entera).
static func explain(before: Chess, m: int, me: int, role: String, rest: Array = [], reveal: bool = true) -> Dictionary:
	var legal := before.legal_moves()
	var verdict := PLAIN
	var paras: Array = []
	if legal.size() == 1:
		verdict = ONLY
		if before.in_check():
			paras = escape_paras(before, m, me)
		else:
			var san := _san(before, m)
			paras = [_par(Loc.f("No tenía otra jugada legal: %s era la única pieza que podía moverse.", san), [_arrow(Chess.move_from(m), Chess.move_to(m), "good")], before, [Chess.move_from(m), Chess.move_to(m)])]
	elif role == "solution":
		verdict = BEST
		paras = move_paras(before, m, me)
		if reveal:
			var defl := deflection(before, m, rest, me)
			if not defl.is_empty():
				paras.append(defl)
			var plan := _plan(before.after(m), rest, me)
			if plan != "":
				paras.append(_par(plan, [], before.after(m), [Chess.move_from(m), Chess.move_to(m)]))
	elif role == "blunder":
		verdict = ERROR
		paras = move_paras(before, m, me)
		var after := before.after(m)
		var story := _story(after, rest, me)
		if story != "" and reveal:
			paras.append(_par(Loc.f("Pero es un error: permite %s.", story), [], after, [Chess.move_from(m), Chess.move_to(m)]))
		elif story != "":
			paras.append(_par("Pero es un error. ¿Ves por qué?", [], after, [Chess.move_from(m), Chess.move_to(m)]))
	elif role == "reply":
		verdict = DEFENSE
		if before.in_check():
			paras = escape_paras(before, m, me)
		else:
			paras = move_paras(before, m, me)
		# Las otras jugadas, con el análisis del motor si lo hay; si no, por qué no huye su pieza amenazada (también con
		# el análisis del motor) o, a falta de algo mejor, la frase de siempre (comprobada: tools/defensas/analizar.py).
		var alts := alternatives_paras(before, m, me, rest, reveal)
		if not alts.is_empty():
			paras.append_array(alts)
			if has_better_defense(before, m):
				verdict = PLAIN
		else:
			var why_def := defense_paras(before, m, me, rest, reveal)
			if why_def.is_empty():
				paras.append(_par("De todas sus jugadas, es la que más resiste.", [], before.after(m), [Chess.move_from(m), Chess.move_to(m)]))
			else:
				paras.append_array(why_def)
	else:
		if before.in_check():
			paras = escape_paras(before, m, me)
		else:
			paras = move_paras(before, m, me)
	return {"verdict": verdict, "label": Loc.t(LABELS[verdict]), "san": _san(before, m), "paras": paras}


## Resumen de la combinación que sigue: «Tb1+ y, tras Rf2 (su única jugada), Cd3+: ataque doble al rey y la dama».
static func _story(pos: Chess, ucis: Array, me: int) -> String:
	if ucis.is_empty():
		return ""
	var p := pos.copy()
	var parts: Array = []
	for i in ucis.size():
		var m := p.find_uci(str(ucis[i]))
		if m < 0:
			break
		var san := _san(p, m)
		var mine := p.turn == me or me < 0 and i % 2 == 0
		if mine:
			var tag := short_tag(p, m)
			parts.append(san + (" (%s)" % tag if tag != "" else ""))
		else:
			parts.append(Loc.f("y, tras %s%s,", [san, " (su única jugada)" if p.legal_moves().size() == 1 else ""]))
		p.apply(m)
	return " ".join(parts).trim_suffix(",")


## Lo que viene después de una jugada de la solución: «Ahora al rival solo le queda Rf2, y entonces Cd3+ será un
## ataque doble al rey y la dama».
static func _plan(after: Chess, rest: Array, me: int) -> String:
	if rest.size() < 2:
		return ""
	var r := after.find_uci(str(rest[0]))
	if r < 0:
		return ""
	var next_pos := after.after(r)
	var n := next_pos.find_uci(str(rest[1]))
	if n < 0:
		return ""
	var tag := short_tag(next_pos, n)
	var text := Loc.f("La idea: tras %s, llega %s", [_san(after, r), _san(next_pos, n)])
	text += (": %s." % tag) if tag != "" else "."
	return text


## Por qué el rey del bando que mueve no tiene salida (jaque mate) o no tiene jugadas (ahogado), paso a paso y
## con animación: en cada paso, `tries` son las casillas a las que el rey «intenta» ir (y no puede). `kids`: frases
## muy cortas, sin coordenadas. Devuelve [] si la posición no es mate ni ahogado.
static func king_box(pos: Chess, me: int, kids: bool) -> Array:
	if not pos.legal_moves().is_empty():
		return []
	var out: Array = []
	var f := check_facts(pos)
	var k: int = f["king"]
	var checkers: Array = f["checkers"]
	var mate := not checkers.is_empty()
	var ws := not kids
	var king := _who(kids, pos, k, me, false)
	# 1. ¿Está en jaque?
	if mate:
		var c: int = checkers[0]
		var arrows: Array = []
		for x: int in checkers:
			arrows.append(_arrow(x, k, "bad"))
		if kids:
			out.append(_par((Loc.f("¡Jaque! %s ataca a %s.", [cap(_who(kids, pos, c, me, false)), king])).replace(" a el ", " al "), arrows, pos))
		else:
			out.append(_par(Loc.f("%s está en jaque: %s lo ataca%s.", [cap(king), _who(kids, pos, c, me), line_word(c, k)]), arrows, pos))
	else:
		if kids:
			out.append(_par(Loc.f("Mira: %s no está en jaque. Nadie le ataca.", king), [], pos))
		else:
			out.append(_par(Loc.f("%s no está en jaque: ninguna pieza lo ataca ahora mismo.", cap(king)), [], pos))
	# 2. Cada casilla de alrededor: por qué no puede ir.
	var by_attacker: Dictionary = f["by_attacker"]
	for a: int in by_attacker:
		var squares: Array = by_attacker[a]
		var arrows2: Array = []
		var tries: Array = []
		for n: int in squares:
			arrows2.append(_arrow(a, n, "bad"))
			tries.append([k, n])
		var p: Dictionary
		if kids:
			p = _par(Loc.f("Si el rey se escapa por %s, %s le atacaría.", [Loc.t("aquí") if squares.size() == 1 else Loc.t("estas casillas"), _who(kids, pos, a, me, false)]), arrows2, pos)
		else:
			var names: Array = []
			for n: int in squares:
				names.append(Chess.sq_name(n))
			p = _par(Loc.f("Las casillas %s las controla %s.", [join(names), _who(kids, pos, a, me)]) if squares.size() > 1 else Loc.f("La casilla %s la controla %s.", [join(names), _who(kids, pos, a, me)]), arrows2, pos)
		p["tries"] = tries
		out.append(p)
	var on_line: Array = f["on_line"]
	if not on_line.is_empty() and mate:
		var c2: int = checkers[0]
		var arrows3: Array = []
		var tries3: Array = []
		var names3: Array = []
		for n: int in on_line:
			arrows3.append(_arrow(c2, n, "bad"))
			tries3.append([k, n])
			names3.append(Chess.sq_name(n))
		var p3 := _par(Loc.f("Si se aparta por la misma línea, %s le sigue atacando.", _who(kids, pos, c2, me, false)) if kids else Loc.f("En %s seguiría en la línea de %s.", [join(names3), _who(kids, pos, c2, me)]), arrows3, pos)
		p3["tries"] = tries3
		out.append(p3)
	var own: Array = f["own"]
	if not own.is_empty():
		var tries4: Array = []
		var names4: Array = []
		for n: int in own:
			tries4.append([k, n])
			names4.append(Chess.sq_name(n))
		var who := _who(kids, pos, own[0], me, false)
		var kid_own := (Loc.f("Y por ahí no puede pasar: está %s, de su mismo color.", who)) if own.size() == 1 else Loc.t("Y por ahí no puede pasar: están sus propias piezas.")
		var p4 := _par(kid_own if kids else (Loc.f("Las casillas %s están ocupadas por sus propias piezas.", join(names4)) if own.size() > 1 else Loc.f("La casilla %s la ocupa %s.", [join(names4), _who(kids, pos, own[0], me, false)])), [], pos)
		p4["tries"] = tries4
		out.append(p4)
	var defended: Dictionary = f["defended"]
	for n: int in defended:
		var defs: Array = defended[n]
		var arrows5: Array = []
		for d: int in defs:
			arrows5.append(_arrow(d, n, "bad"))
		var p5 := _par((Loc.f("No se puede comer %s: %s lo protege.", [_who(kids, pos, n, me, false), _who(kids, pos, defs[0], me, false)])) if kids else (Loc.f("No puede comer %s: lo defiende %s.", [_who(kids, pos, n, me), _who(kids, pos, defs[0], me)])), arrows5, pos)
		p5["tries"] = [[k, n]]
		out.append(p5)
	# 3. Comer la pieza que da jaque o tapar (en el mate), u otras piezas que muevan (en el ahogado).
	if mate and checkers.size() == 1:
		var c3: int = checkers[0]
		var between := _between(c3, k)
		var t3 := Chess.type_of(pos.b[c3])
		var gap := not between.is_empty() and (t3 == Chess.ROOK or t3 == Chess.BISHOP or t3 == Chess.QUEEN)
		if kids:
			out.append(_par(Loc.f("Y nadie puede comerse %s%s.", [_who(kids, pos, c3, me, false), Loc.t(" ni ponerse en medio") if gap else ""]), [_arrow(c3, k, "bad")], pos))
		else:
			out.append(_par(Loc.f("Ninguna pieza puede comer %s%s.", [_who(kids, pos, c3, me), Loc.t(" ni interponerse") if gap else ""]), [_arrow(c3, k, "bad")], pos))
	elif not mate:
		var others := 0
		for s in 64:
			var q: int = pos.b[s]
			if q != 0 and Chess.color_of(q) == pos.turn and Chess.type_of(q) != Chess.KING:
				others += 1
		if others > 0:
			out.append(_par("Sus otras piezas tampoco se pueden mover." if kids else Loc.t("Y ninguna otra pieza suya tiene jugada."), [], pos))
	# 4. Conclusión.
	if mate:
		out.append(_par("No tiene salida: ¡jaque mate!" if kids else "No hay forma de salir del jaque: jaque mate.", [], pos))
	else:
		out.append(_par("No está en jaque, pero no puede mover nada: es ahogado. ¡Y el ahogado es empate!" if kids else "Sin jaque y sin ninguna jugada legal: ahogado. La partida acaba en tablas.", [], pos))
	return out


## Nombre de una pieza: para niños, «tu torre» o «el rey negro» (sin casilla); si no, como name_at.
static func _who(kids: bool, pos: Chess, s: int, me: int, with_square: bool = true) -> String:
	if not kids:
		return name_at(pos, s, me, with_square)
	var p: int = pos.b[s]
	if p == 0:
		return Chess.sq_name(s)
	var t := Chess.type_of(p)
	var c := Chess.color_of(p)
	if c == me:
		return Loc.t("tu %s" % NOUN[t])
	var adj := ("blanca" if c == 0 else "negra") if _fem(t) else ("blanco" if c == 0 else "negro")
	return Loc.t("%s %s %s" % [_art(t), NOUN[t], adj])


## Por qué el rival no pone a salvo su pieza en peligro: «¿Y por qué no pone a salvo la dama rival? No tiene casilla
## segura: si va a e3, Dxe3 se la come; …». Solo con el análisis de Stockfish guardado con el problema (DefenseData,
## clave «h»: todas las huidas de esa pieza, con su valoración y la continuación del motor) y comprobando en el tablero
## lo que se afirma: el mate en 1, que la captura gana la pieza. Solo se dice «no tiene casilla segura» si TODAS las
## huidas son claramente peores que la jugada hecha; si no, [] (y queda la frase de siempre, también comprobada).
## Antes las respuestas salían de una búsqueda corta del rival de la app, sin comprobar, y fallaban: en el problema
## WHkBk decía que tras Dd4 o Dc5 bastaba Ae5 (Stockfish: no gana nada; lo que gana es Dd2 o De5, con ataque de mate),
## y en otros hablaba de «poner a salvo» un peón o repetía la misma casilla con cada coronación.
## Con `reveal` = false (sin resolver) no se da la jugada siguiente de la solución ni se cuenta que a la pieza que come
## se la comen después.
static func defense_paras(before: Chess, m: int, me: int, rest: Array = [], reveal: bool = true) -> Array:
	var entry := DefenseData.lookup(before)
	if entry.is_empty() or str(entry.get("j", "")) != Chess.uci(m) or not entry.has("h") or not entry.has("t"):
		return []
	var target := Chess.sq_index(str(entry["t"]))
	if target < 0 or before.b[target] == 0 or Chess.color_of(before.b[target]) != before.turn:
		return []
	var played: Variant = entry.get("v")
	var known := {}
	for h: Array in entry["h"]:
		known[str(h[0])] = h
	var tt := Chess.type_of(before.b[target])
	var items: Array = []
	for alt in before.legal_moves():
		if Chess.move_from(alt) != target or alt == m:
			continue
		# Cada huida, analizada y claramente peor; si no, no se puede decir que no tenga casilla segura.
		if not known.has(Chess.uci(alt)):
			return []
		var h: Array = known[Chess.uci(alt)]
		if DefenseData.compare(played, h[1]) >= 0 or (h[2] as Array).is_empty():
			return []
		var a := before.after(alt)
		var reply := a.find_uci(str(h[2][0]))
		if reply < 0:
			return []
		var at := Chess.move_to(alt)
		var sq := Chess.sq_name(at)
		var rsan := _san(a, reply)
		var a2 := a.after(reply)
		var n := -DefenseData.mate_of(h[1])
		var text := ""
		var kind := 3
		var hide := not reveal and not rest.is_empty() and Chess.uci(reply) == str(rest[0])
		if hide:
			# El castigo es la jugada que hay que encontrar: solo se dice cómo queda.
			text = Loc.f("si va a %s, queda todavía peor", sq)
		elif n == 1 and a2.is_checkmate():
			text = Loc.f("si va a %s, %s es jaque mate", [sq, rsan])
			kind = 0
		elif Chess.move_to(reply) == at and _capture_wins(a, reply):
			text = Loc.f("si va a %s, %s se %s come", [sq, rsan, _pron(tt)])
			kind = 1
		elif n >= 2 and n <= MAX_MATE:
			text = Loc.f("si va a %s, %s y hay mate en %d", [sq, rsan, n])
			kind = 2
		elif n > MAX_MATE:
			text = Loc.f("si va a %s, %s y llega el mate", [sq, rsan])
			kind = 2
		else:
			text = Loc.f("si va a %s, %s y queda todavía peor", [sq, rsan])
		items.append({"text": text, "kind": kind, "val": h[1], "alt": alt, "reply": reply, "rsan": rsan, "hide": hide})
	if items.is_empty():
		return []
	# Lo más claro primero: el mate en 1; después, juntas, las casillas donde se la comen sin más («en e3, d2 y b6 se
	# la comen»); y al final las que parecen seguras, una a una, con la jugada que lo castiga (las que más pierden
	# primero). Esas son las que el jugador se pregunta (Pablo, 30-11: «¿por qué no se salva en d4 o c5?»).
	items.sort_custom(func(x: Dictionary, y: Dictionary) -> bool: return int(x["kind"]) < int(y["kind"]) if int(x["kind"]) != int(y["kind"]) else DefenseData.rank(x["val"]) < DefenseData.rank(y["val"]))
	var parts: Array = []
	var arrows: Array = []
	var shown := 0
	var caught: Array = []
	for it: Dictionary in items:
		if int(it["kind"]) == 1 and caught.size() < 4:
			caught.append(it)
	for it: Dictionary in items:
		var k := int(it["kind"])
		if k == 1:
			if not caught.has(it):
				continue
			if caught.size() == 1:
				parts.append(it["text"])
			elif it == caught[0]:
				var sqs: Array = []
				var sans: Array = []
				for c: Dictionary in caught:
					sqs.append(Chess.sq_name(Chess.move_to(int(c["alt"]))))
					sans.append(c["rsan"])
				parts.append(Loc.f("en %s se %s comen (%s)", [join(sqs), _pron(tt), ", ".join(sans)]))
		elif shown >= 3:
			continue
		else:
			parts.append(it["text"])
			shown += 1
		var alt: int = it["alt"]
		arrows.append(_arrow(Chess.move_from(alt), Chess.move_to(alt), "info"))
		if not bool(it["hide"]):
			var reply: int = it["reply"]
			arrows.append(_arrow(Chess.move_from(reply), Chess.move_to(reply), "bad"))
	var told := caught.size() + shown
	var text := Loc.f("¿Y por qué no pone a salvo %s? No tiene casilla segura: %s", [name_at(before, target, me, false), "; ".join(parts)])
	if items.size() > told:
		text += Loc.t(". En las demás casillas, lo mismo")
	var out: Array = [_par(text + ".", arrows, before)]
	# Por qué la jugada hecha: «la que menos pierde» solo si es la mejor del motor; «a cambio» solo si a la pieza que
	# come se la comen a continuación (y eso, resuelto: si no, es la jugada que hay que encontrar).
	var to := Chess.move_to(m)
	var after := before.after(m)
	var taken: int = before.b[to]
	var mover_t := Chess.type_of(after.b[to])
	var best := str(entry.get("b", "")) == Chess.uci(m)
	var sac := false
	if reveal and taken != 0 and not rest.is_empty() and int(VALUE[Chess.type_of(taken)]) < int(VALUE[mover_t]):
		var next := after.find_uci(str(rest[0]))
		sac = next >= 0 and Chess.move_to(next) == to
	var mv := [Chess.move_from(m), to]
	var arrow := [_arrow(mv[0], mv[1], "info")]
	if sac and best:
		out.append(_par(Loc.f("Así que %s: al menos se lleva %s a cambio. Es lo que menos pierde.", [_san(before, m), name_at(before, to, me, false)]), arrow, before, mv))
	elif sac:
		out.append(_par(Loc.f("Con %s, al menos se lleva %s a cambio de %s.", [_san(before, m), name_at(before, to, me, false), _art(mover_t) + " " + str(NOUN[mover_t])]), arrow, before, mv))
	elif best:
		out.append(_par(Loc.f("Así que %s: de todas sus jugadas, es la que menos pierde.", _san(before, m)), arrow, before, mv))
	return out


## ¿Comerse la pieza con `reply` la gana? Vale más que la que come, o no se la pueden recuperar.
static func _capture_wins(a: Chess, reply: int) -> bool:
	var to := Chess.move_to(reply)
	var hit: int = a.b[to]
	if hit == 0:
		return false
	if int(VALUE[Chess.type_of(hit)]) > int(VALUE[Chess.type_of(a.b[Chess.move_from(reply)])]):
		return true
	return not a.after(reply).attacked(to, Chess.color_of(hit))
