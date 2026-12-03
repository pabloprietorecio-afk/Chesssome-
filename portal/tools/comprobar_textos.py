"""Comprueba lo que AFIRMAN los textos de los temas tácticos (temas_extra.py) contra las posiciones reales.
verificar_problemas.py ya garantiza que cada solución es la mejor jugada; esto otro revisa las frases: respuestas
«únicas», casillas cubiertas, amenazas, balances de material y las líneas de apertura que se citan.
Uso: ACW_PUZZLES=/ruta/demo_puzzles.json python3 portal/tools/comprobar_textos.py [stockfish]
Si se cambia un texto que afirma algo del tablero, se añade aquí su comprobación."""
import json, os, re, sys
import chess, chess.engine

HERE = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, HERE)
import temas_build as TB  # noqa: E402

APP = os.environ.get("ACW_PUZZLES", os.path.join(HERE, "..", "godot", "data", "demo_puzzles.json"))
SF = sys.argv[1] if len(sys.argv) > 1 else "/usr/games/stockfish"
SRC = {p["id"]: p for p in json.load(open(APP, encoding="utf-8"))["puzzles"]}
DATA = {p["id"]: p for p in json.load(open(os.path.join(HERE, "datos", "problemas.json"), encoding="utf-8"))}
ES = {"K": "R", "Q": "D", "R": "T", "B": "A", "N": "C"}
n_ok = 0


def ok(cond, what):
    global n_ok
    assert cond, "FALLA: " + what
    n_ok += 1


def start(pid):
    """Posición en la que le toca al jugador (tras la jugada previa del rival)."""
    b = chess.Board(SRC[pid]["fen"])
    b.push_uci(SRC[pid]["moves"][0])
    return b


def line(pid, n):
    """Posición tras las n primeras jugadas del problema (contando la previa)."""
    b = chess.Board(SRC[pid]["fen"])
    for u in SRC[pid]["moves"][:n]:
        b.push_uci(u)
    return b


def sans(b):
    return [b.san(m) for m in b.legal_moves]


def mates(b):
    out = []
    for m in b.legal_moves:
        c = b.copy()
        c.push(m)
        if c.is_checkmate():
            out.append(b.san(m))
    return out


def threat(b):
    """Mates en 1 que tendría el rival si el bando al que le toca pasara."""
    c = b.copy()
    c.push(chess.Move.null())
    return mates(c)


def att(b, color, sq, xray_king=False):
    """Piezas de `color` que atacan `sq` (con xray_king se quita antes el rey contrario, para sus casillas de huida)."""
    c = b.copy()
    if xray_king:
        c.remove_piece_at(c.king(not color))
    return sorted(chess.square_name(a) for a in c.attackers(color, chess.parse_square(sq)))


def material(b):
    v = {chess.PAWN: 1, chess.KNIGHT: 3, chess.BISHOP: 3, chess.ROOK: 5, chess.QUEEN: 9, chess.KING: 0}
    return tuple(sum(v[p.piece_type] for p in b.piece_map().values() if p.color == col) for col in (chess.WHITE, chess.BLACK))


def local(san, lang):
    s = san.replace("#", "").replace("+", "")
    return re.sub(r"^[KQRBN]", lambda m: ES[m.group(0)], s) if lang == "es" else s


# ---------------------------------------------------------------- comprobaciones generales de todos los problemas
for key in TB.ORDER:
    for pid in TB.theme_puzzles(key):
        p = DATA[pid]
        ok(chess.Board(p["pre"]["fen"]).turn == chess.BLACK, f"{pid}: resuelven las blancas")
        for lang in TB.LANGS:
            tx = TB.PUZZLES[pid][lang]
            ok(len(tx["steps"]) == len(p["steps"]), f"{pid}/{lang}: un texto por paso")
            ok(("blancas" in tx["q"]) if lang == "es" else ("White" in tx["q"]), f"{pid}/{lang}: la pregunta dice quién juega")
            for s, text in zip(p["steps"], tx["steps"]):
                full = local(s["san"], lang)
                short = re.sub(r"^([RDTACKQBN])[a-h1-8](x?[a-h][1-8])", r"\1\2", full)  # sin la letra que deshace la ambigüedad
                ok(text.startswith(full) or text.startswith(short), f"{pid}/{lang}: el texto empieza por la jugada {full}: «{text[:30]}»")
            last = tx["steps"][-1].lower()
            ok(p["end"] != "mate" or "mate" in last, f"{pid}/{lang}: si el problema acaba en mate, el último texto lo dice")

# ---------------------------------------------------------------- afirmaciones concretas, problema a problema
# CY6FM (enfilada): el peón de e6 defendía el caballo; tras e5 solo lo defiende el rey; el rey delante de la torre.
b = chess.Board(SRC["CY6FM"]["fen"])
ok(att(b, chess.BLACK, "d5") == ["d6", "e6"], "CY6FM: antes de e5, al caballo lo defienden rey y peón de e6")
b = start("CY6FM")
ok(att(b, chess.BLACK, "d5") == ["d6"], "CY6FM: tras e5, solo el rey defiende el caballo")
b.push_san("Rxd5+")
for k in ("Ke7", "Kc7", "Ke6", "Kc6"):  # si el rey no captura, Txd8 deja al menos un caballo de ventaja
    c = b.copy(); c.push_san(k); c.push_san("Rxd8")
    if c.piece_at(chess.D8) and any(c.san(m) == "Kxd8" for m in c.legal_moves):
        c.push_san("Kxd8")
    w, bl = material(c)
    ok(w - bl >= 3, f"CY6FM: tras Txd5+ {k}, las blancas quedan con al menos un caballo de más")
b = line("CY6FM", 3)
ok(b.king(chess.BLACK) == chess.D5 and b.piece_at(chess.D8) == chess.Piece(chess.ROOK, chess.BLACK), "CY6FM: rey en d5 y torre en d8, misma columna")
ok(material(line("CY6FM", 6)) == (9, 6) and material(chess.Board(SRC["CY6FM"]["fen"])) == (14, 14), "CY6FM: torre por caballo y torre")
# GbxcH: en jaque al empezar; rey y torre en la fila 8; al final, un alfil de más.
b = start("GbxcH")
ok(b.is_check(), "GbxcH: las blancas empiezan en jaque")
b = line("GbxcH", 3)
ok(b.king(chess.BLACK) == chess.E8 and b.piece_at(chess.H8) == chess.Piece(chess.ROOK, chess.BLACK), "GbxcH: rey en e8 y torre en h8")
b = line("GbxcH", 4)
ok(sorted(sans(b)) == ["Kd7", "Ke7"], "GbxcH: tras Tb8+ el rey solo puede apartarse")
w, bl = material(line("GbxcH", 6))
ok(w - bl == 3 and len(line("GbxcH", 6).pieces(chess.BISHOP, chess.WHITE)) == 1, "GbxcH: un alfil de más al final")
# fIrmt (jaque doble): dos piezas dan jaque; tres piezas negras podrían capturar el caballo; casillas del rey.
b = start("fIrmt"); b.push_san("Nf6#")
ok(len(b.checkers()) == 2 and b.is_checkmate(), "fIrmt: Cf6 es jaque doble y mate")
ok(len(att(b, chess.BLACK, "f6")) == 3, "fIrmt: tres piezas negras atacan f6")
ok(att(b, chess.WHITE, "f7", True) == ["c4"] and att(b, chess.WHITE, "f8", True) == ["h6"] and att(b, chess.WHITE, "g7", True) == ["h6"], "fIrmt: f7 (alfil c4), f8 y g7 (alfil h6)")
ok(b.piece_at(chess.H7).color == chess.BLACK and b.piece_at(chess.H8).color == chess.BLACK, "fIrmt: h7 y h8 ocupadas por piezas negras")
# xoGj9 (zugzwang): tras Re5 solo hay jugadas de rey; d6 y f6 guardadas desde e7; Rf7 -> Rd6; el peón de g6 queda solo.
b = start("xoGj9")
ok(att(b, chess.BLACK, "d6") == ["e7"] and att(b, chess.BLACK, "f6") == ["e7"], "xoGj9: el rey de e7 guarda d6 y f6")
b.push_san("Ke5")
ok(all(b.piece_at(m.from_square).piece_type == chess.KING for m in b.legal_moves) and b.legal_moves.count() == 5, "xoGj9: tras Re5 las negras solo mueven el rey")
with chess.engine.SimpleEngine.popen_uci(SF) as eng:
    for rep, ans in (("Kf7", "Kd6"), ("Kd7", "Kf6")):
        c = b.copy(); c.push_san(rep)
        info = eng.analyse(c, chess.engine.Limit(depth=22), multipv=2)
        ok(c.san(info[0]["pv"][0]) == ans and info[0]["score"].pov(chess.WHITE).score(mate_score=10000) > 400 and info[1]["score"].pov(chess.WHITE).score(mate_score=10000) < 100,
           f"xoGj9: tras {rep} gana {ans} y solo esa")
    # Mate de Legal: con un caballo negro en c6, Cxe5 es un error (…Cxe5 defiende g4 y ataca c4).
    c = chess.Board()
    for s in "e4 e5 Nf3 Nc6 Bc4 d6 Nc3 Bg4 Nxe5".split():
        c.push_san(s)
    info = eng.analyse(c, chess.engine.Limit(depth=20))
    ok(c.san(info["pv"][0]) == "Nxe5" and info["score"].pov(chess.BLACK).score(mate_score=10000) > 200, "Legal: con caballo en c6, Cxe5 pierde ante ...Cxe5")
    c.push_san("Nxe5")
    ok("e5" in att(c, chess.BLACK, "g4") and "e5" in att(c, chess.BLACK, "c4"), "Legal: el caballo de e5 defiende g4 y ataca c4")
b = line("xoGj9", 4)
ok(att(b, chess.BLACK, "g6") == [] and "f6" in att(b, chess.WHITE, "g6"), "xoGj9: el peón de g6 queda atacado y sin defensa")
# yudKv (sacrificio de dama): Rh8 -> Dxf8 mate; tras Txf7, Te8+ solo admite Tf8; mate con casillas cubiertas.
b = start("yudKv"); b.push_san("Qxf7+")
ok(sorted(sans(b)) == ["Kh8", "Rxf7"], "yudKv: tras Dxf7+ solo Rh8 o Txf7")
c = b.copy(); c.push_san("Kh8")
ok("Qxf8#" in mates(c), "yudKv: tras Rh8, Dxf8 es mate")
ok(sans(line("yudKv", 4)) == ["Rf8"], "yudKv: tras Te8+ solo se puede interponer en f8")
b = start("yudKv")
ok(sum(1 for sq in chess.SquareSet(chess.BB_RANK_8) if b.piece_at(sq) and b.piece_at(sq).piece_type == chess.ROOK) == 1, "yudKv: una sola torre en la última fila")
# 52VfV (sacrificio de torre): respuestas únicas y mate apoyado por el alfil de d3.
ok(sans(line("52VfV", 2)) == ["gxh6"], "52VfV: solo gxh6")
ok(sans(line("52VfV", 4)) == ["Qh7"], "52VfV: solo Dh7")
b = line("52VfV", 6)
ok(b.is_checkmate() and "d3" in att(b, chess.WHITE, "h7") and "h7" in att(b, chess.WHITE, "g7", True) and b.piece_at(chess.G8) == chess.Piece(chess.ROOK, chess.BLACK), "52VfV: mate con dama apoyada por el alfil, g7 cubierta, torre propia en g8")
# N2aV7 (jugada intermedia): el alfil ataca la dama; Dxg4? Dxg4+ pierde la dama; balance final.
b = start("N2aV7")
ok(att(b, chess.BLACK, "d1") == ["g4"] and att(b, chess.WHITE, "g5") == ["e4"], "N2aV7: el alfil de g4 ataca la dama; el caballo ataca la dama negra")
c = b.copy(); c.push_san("Qxg4"); c.push_san("Qxg4+")
ok(c.is_check() and not [m for m in c.legal_moves if m.to_square == chess.G4], "N2aV7: tras Dxg4 Dxg4+ no se puede recapturar")
c = b.copy(); c.push_san("Nxg5+")
ok(c.is_check(), "N2aV7: Cxg5 es jaque")
ok(material(chess.Board(SRC["N2aV7"]["fen"])) == (29, 33) and material(line("N2aV7", 4)) == (25, 21), "N2aV7: dama y alfil por caballo (y el peón de g4)")
# En2NL (mate de Legal): orden de jugadas, respuesta única, casillas del mate, y las líneas citadas.
c = chess.Board()
for s in "e4 e5 Nf3 d6 Bc4 Bg4 Nc3 a5 Nxe5".split():
    c.push_san(s)
ok(c.board_fen() == chess.Board(SRC["En2NL"]["fen"]).board_fen(), "En2NL: la posición sale de 1.e4 e5 2.Cf3 d6 3.Ac4 Ag4 4.Cc3 a5 5.Cxe5")
ok(att(c, chess.BLACK, "g4") == [], "En2NL: al alfil de g4 no lo protege ninguna pieza")
d = c.copy(); d.push_san("dxe5"); d.push_san("Qxg4")
ok(material(d)[0] - material(d)[1] == 1, "Legal: 5...dxe5 6.Dxg4 deja a las blancas con un peón de más")
c = chess.Board()
for s in "e4 e5 Nf3 d6 Bc4 Bg4 Nc3 g6 Nxe5 Bxd1 Bxf7+ Ke7 Nd5#".split():
    c.push_san(s)
ok(c.is_checkmate(), "Legal: la línea clásica con 4...g6 termina en mate")
c = chess.Board()
for s in "e4 e5 Nf3 d6 Bc4 Bg4 Nc3 Nf6 Nxe5 Bxd1 Bxf7+ Ke7".split():
    c.push_san(s)
ok(not mates(c), "Legal: con 4...Cf6 ya no hay mate en d5")
ok(sans(line("En2NL", 2)) == ["Ke7"], "En2NL: tras Axf7+ solo Re7")
b = line("En2NL", 4)
ok(b.is_checkmate() and att(b, chess.WHITE, "f6", True) == ["d5"] and att(b, chess.WHITE, "e6", True) == ["f7"] and att(b, chess.WHITE, "e8", True) == ["f7"]
   and att(b, chess.WHITE, "d7", True) == ["e5"] and "e5" in att(b, chess.WHITE, "f7"), "En2NL: casillas del mate")
# stid7 y bEzT0 (mate de Boden).
b = chess.Board(SRC["stid7"]["fen"])
ok(b.piece_at(chess.C6) == chess.Piece(chess.KNIGHT, chess.WHITE) and SRC["stid7"]["moves"][0] == "b7c6", "stid7: el peón de b7 captura en c6")
b = line("stid7", 2)
ok(b.is_checkmate() and att(b, chess.WHITE, "b8", True) == ["h2"] and att(b, chess.WHITE, "c7", True) == ["h2"] and att(b, chess.WHITE, "b7", True) == ["a6"]
   and b.piece_at(chess.D7) == chess.Piece(chess.KNIGHT, chess.BLACK) and b.piece_at(chess.D8) == chess.Piece(chess.ROOK, chess.BLACK), "stid7: casillas del mate de Boden")
b = start("bEzT0")
ok("g5" in att(b, chess.WHITE, "d8") and "g5" in att(b, chess.WHITE, "e7"), "bEzT0: el alfil de g5 vigila d8 y e7")
ok(sans(line("bEzT0", 2)) == ["Bc6"], "bEzT0: tras Ab5+ solo se puede interponer en c6")
b = line("bEzT0", 4)
ok(b.is_checkmate() and len(b.pieces(chess.BISHOP, chess.WHITE)) == 2, "bEzT0: mate con los dos alfiles")
# Mates en 1.
b = line("0PcuK", 2)
ok(b.is_checkmate() and "f1" in att(b, chess.WHITE, "f7") and b.piece_at(chess.E7) == chess.Piece(chess.BISHOP, chess.BLACK)
   and all("f7" in att(b, chess.WHITE, s, True) for s in ("e8", "g8", "g7")), "0PcuK: dama apoyada por la torre; e8, g8 y g7 cubiertas")
ok(chess.Board(SRC["0PcuK"]["fen"]).piece_at(chess.D4) is not None and SRC["0PcuK"]["moves"][0].endswith("d4"), "0PcuK: el caballo captura en d4")
b = line("7gu8O", 2)
ok(b.is_checkmate() and att(b, chess.WHITE, "d7", True) == ["c6"] and b.piece_at(chess.B7).piece_type == chess.PAWN and b.piece_at(chess.C7).piece_type == chess.PAWN, "7gu8O: b7 y c7 propias, d7 vigilada por el peón de c6")
ok(chess.Board(SRC["7gu8O"]["fen"]).piece_at(chess.A4) == chess.Piece(chess.PAWN, chess.WHITE), "7gu8O: la torre captura un peón en a4")
b = line("vdkXI", 2)
ok(b.is_checkmate() and att(b, chess.WHITE, "f5", True) == ["e4", "g4"] and att(b, chess.WHITE, "f6", True) == ["e5", "g5"] and att(b, chess.WHITE, "h6", True) == ["g5"]
   and att(b, chess.WHITE, "f7", True) == ["a7"] and "g4" in att(b, chess.WHITE, "g5") and "g4" in att(b, chess.WHITE, "h5"), "vdkXI: casillas del mate de peón")
ok(start("vdkXI").piece_at(chess.C2) == chess.Piece(chess.PAWN, chess.BLACK), "vdkXI: peón negro en c2, a punto de coronar")
# Mates en 2.
ok(sans(line("pumqP", 2)) == ["Nf8"] and "e8" in att(line("pumqP", 2), chess.WHITE, "g8", True), "pumqP: solo Cf8; g8 vigilada por la dama")
ok(line("pumqP", 4).is_checkmate(), "pumqP: mate")
ok(sans(line("2eW2O", 2)) == ["Kf3"], "2eW2O: solo Rf3")
b = line("2eW2O", 4)
ok(b.is_checkmate() and "g3" in att(b, chess.WHITE, "f4") and all("f4" in att(b, chess.WHITE, s, True) for s in ("e3", "e4", "g4", "f2"))
   and "h2" in att(b, chess.WHITE, "g2", True) and b.piece_at(chess.E2) == chess.Piece(chess.PAWN, chess.BLACK), "2eW2O: casillas del mate")
ok(threat(start("LoNwO")) == ["Qxb2#"], "LoNwO: las negras amenazan Dxb2 mate")
ok(sans(line("LoNwO", 2)) == ["Kc7"], "LoNwO: solo Rc7")
b = line("LoNwO", 4)
ok(b.is_checkmate() and "f7" in att(b, chess.WHITE, "d8") and att(b, chess.WHITE, "d6", True) == ["f7"] and all("d8" in att(b, chess.WHITE, s, True) for s in ("b6", "b8", "c8"))
   and all(b.piece_at(chess.parse_square(s)).color == chess.BLACK for s in ("b7", "c6", "d7")), "LoNwO: casillas del mate")
# Lo que NO se afirma: en yudKv las negras no amenazan mate en 1 (por eso el texto no lo dice).
ok(threat(start("yudKv")) == [], "yudKv: no hay amenaza de mate en 1 de las negras")

print(f"textos comprobados: {n_ok} afirmaciones, todas correctas")
