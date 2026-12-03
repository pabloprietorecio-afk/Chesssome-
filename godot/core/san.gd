class_name SanEs
extends RefCounted
## Notación algebraica con las letras del idioma de la app (en español: C caballo, A alfil, T torre, D dama, R rey;
## ver Loc.LETTERS), como la de las explicaciones.

const LETTER := ["", "", "C", "A", "T", "D", "R"]


## La jugada `m` (legal en `pos`) escrita: «Cf3», «exd5», «O-O», «e8=D+», «Dh7#». En War Chess, «[Cf3]» (blindarse)
## y «Ax[f7]» (romper el blindaje de f7).
static func san(pos: Chess, m: int) -> String:
	var from := Chess.move_from(m)
	var to := Chess.move_to(m)
	var flag := Chess.move_flag(m)
	var t := Chess.type_of(pos.b[from])
	var out := ""
	if flag == WarChess.F_ARMOR or flag == WarChess.F_BREAK:
		# War Chess: blindarse «[Cf3]» (entre corchetes, como un escudo); romper un blindaje «Ax[f7]».
		var who := Loc.piece_letter(t) if t != Chess.PAWN else ""
		if flag == WarChess.F_ARMOR:
			out = "[" + who + Chess.sq_name(to) + "]"
		else:
			out = (who if t != Chess.PAWN else Chess.sq_name(from).substr(0, 1)) + "x[" + Chess.sq_name(to) + "]"
	elif flag == Chess.F_CASTLE_K:
		out = "O-O"
	elif flag == Chess.F_CASTLE_Q:
		out = "O-O-O"
	else:
		var capture := pos.b[to] != 0 or flag == Chess.F_EN_PASSANT
		if t == Chess.PAWN:
			if capture:
				out = Chess.sq_name(from).substr(0, 1) + "x"
			out += Chess.sq_name(to)
			if Chess.move_promo(m) != 0:
				out += "=" + Loc.piece_letter(Chess.move_promo(m))
		else:
			out = Loc.piece_letter(t)
			# Otra pieza igual que también puede ir a esa casilla: se dice de cuál se trata.
			var same_file := false
			var same_rank := false
			var other := false
			for o in pos.legal_moves():
				var of := Chess.move_from(o)
				if of != from and Chess.move_to(o) == to and Chess.type_of(pos.b[of]) == t:
					other = true
					same_file = same_file or (of & 7) == (from & 7)
					same_rank = same_rank or (of >> 3) == (from >> 3)
			if other:
				if not same_file:
					out += Chess.sq_name(from).substr(0, 1)
				elif not same_rank:
					out += Chess.sq_name(from).substr(1, 1)
				else:
					out += Chess.sq_name(from)
			if capture:
				out += "x"
			out += Chess.sq_name(to)
	var after := pos.after(m)
	if after.in_check():
		out += "#" if after.legal_moves().is_empty() else "+"
	return out


## Una línea de jugadas (UCI) desde `fen`, escrita con sus números: «34… Ac5 35. Cd3 Axd4+». Se corta en la
## primera jugada que no sea legal.
static func line_text(fen: String, ucis: Array) -> String:
	var pos := Chess.from_fen(fen)
	var fields := fen.split(" ", false)
	var number := int(fields[5]) if fields.size() > 5 else 1
	var parts: Array[String] = []
	for i in ucis.size():
		var m := pos.find_uci(str(ucis[i]))
		if m < 0:
			break
		if pos.turn == 0:
			parts.append("%d. %s" % [number, san(pos, m)])
		else:
			parts.append(("%d… %s" % [number, san(pos, m)]) if i == 0 else san(pos, m))
			number += 1
		pos.apply(m)
	return " ".join(parts)
