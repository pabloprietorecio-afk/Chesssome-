class_name Premove
extends RefCounted
## Jugada preparada (premove): elegir la próxima jugada mientras piensa el rival, para que se juegue sola
## en cuanto llegue el turno si sigue siendo legal (petición de Pablo, 21-12: con poco tiempo hay que poder
## mover rápido). Aquí solo va la lógica pura; el tablero y la pantalla ponen los toques y el aviso.
##
## Los destinos que se ofrecen son geométricos: a dónde podría ir la pieza si el camino se despeja o si
## aparece una captura (como en Lichess). Por eso una torre puede preparar un destino tras una pieza que
## quizá se mueva, y un peón puede preparar una captura en una casilla aún vacía. Al llegar el turno se
## comprueba la jugada exacta contra las legales de verdad: si ya no vale (pieza capturada, jaque que no
## se atiende, destino ocupado por una pieza propia…), se cancela y nunca se juega otra cosa.

## Color de cada pieza, el mismo en el nombre bajo el tablero, en la silueta al tocarla y en el resaltado
## de su casilla (petición de Pablo, 21-12). El peón va en negro casi tinta; la silueta lleva además un
## halo claro para que se lea sobre casillas claras y oscuras.
const COLORS := {
	Chess.PAWN: Color("20242e"),
	Chess.KNIGHT: Color("1f9a52"),
	Chess.BISHOP: Color("2563eb"),
	Chess.ROOK: Color("8a5a2b"),
	Chess.QUEEN: Color("e5484d"),
	Chess.KING: Color("7c3aed"),
}
## Nombre de cada pieza tal como se dice en la app (clave de traducción; «dama», como en el resto).
const NOUNS := ["", "peón", "caballo", "alfil", "torre", "dama", "rey"]


static func color_of(piece_type: int) -> Color:
	return COLORS.get(piece_type, Color("707f9e"))


static func noun_of(piece_type: int) -> String:
	return NOUNS[piece_type] if piece_type >= 1 and piece_type <= 6 else ""


## Jugadas que se pueden preparar desde `from` para el bando `color`, en el formato de Chess (con las
## cuatro promociones si el peón llega a la última fila). Vacío si ahí no hay una pieza de ese bando.
static func moves(chess: Chess, from: int, color: int) -> PackedInt32Array:
	var out := PackedInt32Array()
	if from < 0 or from > 63:
		return out
	var piece := chess.b[from]
	if piece == 0 or Chess.color_of(piece) != color:
		return out
	var type := Chess.type_of(piece)
	var f := from & 7
	var r := from >> 3
	var dests: Array[int] = []
	match type:
		Chess.PAWN:
			var dir := 1 if color == 0 else -1
			var start := 1 if color == 0 else 6
			_add(chess, dests, f, r + dir, color)
			if r == start:
				_add(chess, dests, f, r + 2 * dir, color)
			_add(chess, dests, f - 1, r + dir, color)
			_add(chess, dests, f + 1, r + dir, color)
		Chess.KNIGHT:
			for d in [Vector2i(1, 2), Vector2i(2, 1), Vector2i(2, -1), Vector2i(1, -2),
					Vector2i(-1, -2), Vector2i(-2, -1), Vector2i(-2, 1), Vector2i(-1, 2)]:
				_add(chess, dests, f + d.x, r + d.y, color)
		Chess.KING:
			for df in [-1, 0, 1]:
				for dr in [-1, 0, 1]:
					if df != 0 or dr != 0:
						_add(chess, dests, f + df, r + dr, color)
			# Enroque: dos casillas desde la de salida. Si al llegar el turno ya no se puede, se cancela.
			var home := 4 if color == 0 else 60
			if from == home:
				_add(chess, dests, f + 2, r, color)
				_add(chess, dests, f - 2, r, color)
		_:
			var dirs: Array[Vector2i] = []
			if type == Chess.BISHOP or type == Chess.QUEEN:
				dirs.append_array([Vector2i(1, 1), Vector2i(-1, 1), Vector2i(-1, -1), Vector2i(1, -1)])
			if type == Chess.ROOK or type == Chess.QUEEN:
				dirs.append_array([Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0), Vector2i(0, -1)])
			for d in dirs:
				var nf := f + d.x
				var nr := r + d.y
				while nf >= 0 and nf < 8 and nr >= 0 and nr < 8:
					# Sin parar en las piezas: el camino puede despejarse con la jugada del rival.
					_add(chess, dests, nf, nr, color)
					nf += d.x
					nr += d.y
	for to in dests:
		if type == Chess.PAWN and ((to >> 3) == 7 or (to >> 3) == 0):
			for promo in [Chess.QUEEN, Chess.ROOK, Chess.BISHOP, Chess.KNIGHT]:
				out.append(from | (to << 6) | (promo << 12))
		else:
			out.append(from | (to << 6))
	return out


## Casillas destino que se pueden preparar desde `from` (sin repetir por las promociones).
static func destinations(chess: Chess, from: int, color: int) -> PackedInt32Array:
	var out := PackedInt32Array()
	for m in moves(chess, from, color):
		var to := Chess.move_to(m)
		if not out.has(to):
			out.append(to)
	return out


## La jugada preparada, ya en el turno del jugador: la legal exacta o −1 si dejó de serlo.
static func resolve(chess: Chess, uci: String) -> int:
	if uci == "" or chess.turn < 0:
		return -1
	return chess.find_uci(uci)


static func _add(chess: Chess, dests: Array[int], f: int, r: int, color: int) -> void:
	if f < 0 or f > 7 or r < 0 or r > 7:
		return
	var to := f + 8 * r
	var q := chess.b[to]
	# Ni sobre una pieza propia (tocarla es cambiar de pieza) ni capturar al rey rival, que nunca es legal.
	if q != 0 and (Chess.color_of(q) == color or Chess.type_of(q) == Chess.KING):
		return
	if not dests.has(to):
		dests.append(to)
