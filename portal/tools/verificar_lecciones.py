"""Tableros de las páginas de reglas y de los mates famosos (posiciones de ejemplo, no de partidas reales).

Aquí se define cada tablero y se comprueba con python-chess y Stockfish lo que la página va a decir de él:
que la jugada pedida es legal y es la buena, que el mate es mate, que el ahogado es ahogado, que el enroque o la
captura al paso se pueden (o no) por la razón que explica el texto… El resultado va a datos/lecciones.json y los
textos están en lecciones.py.

Tipos de tablero:
  explorer  una pieza y las casillas a las que puede ir (sola en el tablero, se pasea; o en una posición fija)
  diagram   una posición para mirar
  stepper   una secuencia de jugadas que se recorre con «Siguiente»
  drill     un ejercicio: hay que encontrar la jugada (como los problemas, pero la posición es de ejemplo)

Uso: python3 portal/tools/verificar_lecciones.py [stockfish] [salida.json]"""
import json, os, sys
import chess, chess.engine

SF = sys.argv[1] if len(sys.argv) > 1 else "/usr/games/stockfish"
HERE = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = sys.argv[2] if len(sys.argv) > 2 else os.path.join(HERE, "datos", "lecciones.json")
eng = chess.engine.SimpleEngine.popen_uci(SF)
eng.configure({"Threads": os.cpu_count() or 1, "Hash": 256})
boards, facts = [], {}


def after_line(sans, fen=chess.STARTING_FEN):
    b = chess.Board(fen)
    for s in sans.split():
        b.push_san(s)
    return b


def evals(b, depth=16):
    """Valoración de todas las jugadas legales, desde el punto de vista de quien mueve."""
    out = {}
    for x in eng.analyse(b, chess.engine.Limit(depth=depth), multipv=b.legal_moves.count()):
        m = x["pv"][0]
        sc = x["score"].pov(b.turn)
        c = b.copy()
        c.push(m)
        d = {"san": b.san(m), "mate": sc.mate(), "cp": sc.score()}
        if c.is_stalemate():
            d["stale"] = True
        out[m.uci()] = d
    assert len(out) == b.legal_moves.count()
    return out


def push(b, uci):
    m = chess.Move.from_uci(uci)
    assert m in b.legal_moves, (b.fen(), uci, "no es legal")
    san = b.san(m)
    b.push(m)
    return san


# ------------------------------------------------------------------ exploradores (cómo se mueve cada pieza)
def lone(bid, piece):
    """Una pieza blanca sola: a qué casillas llega desde cada casilla del tablero."""
    moves = {}
    for sq in chess.SQUARES:
        b = chess.Board(None)
        b.set_piece_at(sq, chess.Piece(piece, chess.WHITE))
        moves[chess.square_name(sq)] = "".join(chess.square_name(t) for t in sorted(b.attacks(sq)))
    boards.append({"id": bid, "kind": "explorer", "lone": True, "piece": chess.piece_symbol(piece), "start": "d4", "moves": moves})
    n = lambda s: len(moves[s]) // 2
    facts[bid] = {"d4": n("d4"), "a1": n("a1"), "min": min(len(v) // 2 for v in moves.values()), "max": max(len(v) // 2 for v in moves.values())}


def fixed(bid, fen, sel, expect, flip=False):
    """Una pieza en una posición fija: sus jugadas legales (con la posición que deja cada una)."""
    b = chess.Board(fen)
    moves = {}
    for m in b.legal_moves:
        if chess.square_name(m.from_square) != sel:
            continue
        if m.promotion and m.promotion != chess.QUEEN:
            continue
        c = b.copy()
        c.push(m)
        moves[chess.square_name(m.to_square)] = {"uci": m.uci(), "san": b.san(m), "after": c.fen()}
    assert sorted(moves) == sorted(expect), (bid, sorted(moves), "no son las casillas esperadas")
    boards.append({"id": bid, "kind": "explorer", "lone": False, "fen": fen, "sel": sel, "flip": flip, "moves": moves})


def diagram(bid, fen, flip=False, check=None):
    b = chess.Board(fen)
    if check:
        assert check(b), (bid, "la posición no es lo que dice el texto")
    boards.append({"id": bid, "kind": "diagram", "fen": fen, "flip": flip})
    return b


def stepper(bid, sans, fen=chess.STARTING_FEN, flip=False, end=None):
    b = chess.Board(fen)
    plies = []
    for s in sans.split():
        m = b.parse_san(s)
        n = f"{b.fullmove_number}." if b.turn == chess.WHITE else f"{b.fullmove_number}…"
        ep = b.is_en_passant(m)
        san = b.san(m)
        b.push(m)
        plies.append({"uci": m.uci(), "san": san, "n": n, "after": b.fen(), **({"ep": True} if ep else {})})
    if end == "mate":
        assert b.is_checkmate(), (bid, "no acaba en mate")
    boards.append({"id": bid, "kind": "stepper", "start": fen, "flip": flip, "plies": plies, "end": end})
    return b


def drill(bid, fen, steps, pre=None, flip=False, end=None, unique_mate=True):
    """steps: lista de dicts con
         uci    jugada principal (None: el ejercicio es solo comprobar que algo NO se puede)
         also   {uci: clave de texto}   otras jugadas que también valen
         notes  {uci: clave de texto}   jugadas legales que no valen, con su explicación
         traps  {"e1g1": clave}         intentos ilegales, con su explicación
         reply  uci de la respuesta del rival (o None)
       pre: uci de la jugada del rival que se ve antes de empezar (fen es la posición ANTES de esa jugada)."""
    b = chess.Board(fen)
    d = {"id": bid, "kind": "drill", "flip": flip, "pre": None}
    if pre:
        d["pre"] = {"fen": b.fen(), "uci": pre, "san": push(b, pre)}
    d["start"] = b.fen()
    d["solver"] = "w" if b.turn == chess.WHITE else "b"
    assert flip == (b.turn == chess.BLACK), (bid, "el tablero se gira cuando resuelven las negras")
    out = []
    for i, st in enumerate(steps):
        legal = evals(b)
        s = {"fen": b.fen(), "uci": st.get("uci"), "san": None, "after": None, "legal": legal, "also": {}, "notes": dict(st.get("notes", {})),
             "traps": dict(st.get("traps", {})), "reply": None}
        for u in s["notes"]:
            assert u in legal, (bid, u, "la nota es de una jugada que no es legal")
        for t in s["traps"]:
            assert not [u for u in legal if u.startswith(t)], (bid, t, "el intento «ilegal» resulta que es legal")
        for u, key in st.get("also", {}).items():
            c = b.copy()
            san = push(c, u)
            s["also"][u] = {"san": san, "after": c.fen(), "key": key}
        if st.get("uci"):
            main = st["uci"]
            best = max(legal.values(), key=lambda v: (v["mate"] is not None and v["mate"] > 0, -(v["mate"] or 0) if (v["mate"] or 0) > 0 else 0, v["cp"] if v["cp"] is not None else -10**6))
            mv = legal[main]
            if mv["mate"] is not None and mv["mate"] > 0:
                assert mv["mate"] == best["mate"], (bid, i, "hay un mate más rápido que el de la solución", best)
                same = [u for u, v in legal.items() if u != main and v["mate"] == mv["mate"] and u not in s["also"]]
                if unique_mate:
                    assert not same, (bid, i, "otra jugada da el mismo mate", [legal[u]["san"] for u in same])
            s["san"] = push(b, main)
            s["after"] = b.fen()
            if st.get("reply"):
                r = st["reply"]
                forced = b.legal_moves.count() == 1
                san = push(b, r)
                s["reply"] = {"uci": r, "san": san, "after": b.fen(), "forced": forced}
        out.append(s)
    d["steps"] = out
    d["final_fen"] = b.fen()
    d["end"] = "mate" if b.is_checkmate() else "ahogado" if b.is_stalemate() else "sigue"
    if end:
        assert d["end"] == end, (bid, d["end"], "no acaba como dice el texto")
    boards.append(d)
    return d


def show(d):
    for i, s in enumerate(d["steps"]):
        top = sorted(s["legal"].values(), key=lambda v: (-(1000 - v["mate"]) if (v["mate"] or 0) > 0 else 0, -(v["cp"] if v["cp"] is not None else (-10**5 if (v["mate"] or 0) < 0 else 10**5))))
        print(f"  {d['id']} paso {i + 1}: {s['san']} | " + ", ".join(f"{v['san']} {('M' + str(v['mate'])) if v['mate'] is not None else v['cp']}{' AHOGADO' if v.get('stale') else ''}" for v in top[:7]), flush=True)


# ================================================================== cómo se mueven las piezas
lone("mov-torre", chess.ROOK)
lone("mov-alfil", chess.BISHOP)
lone("mov-dama", chess.QUEEN)
lone("mov-caballo", chess.KNIGHT)
lone("mov-rey", chess.KING)
assert facts["mov-torre"] == {"d4": 14, "a1": 14, "min": 14, "max": 14}
assert facts["mov-alfil"] == {"d4": 13, "a1": 7, "min": 7, "max": 13}
assert facts["mov-dama"] == {"d4": 27, "a1": 21, "min": 21, "max": 27}
assert facts["mov-caballo"] == {"d4": 8, "a1": 2, "min": 2, "max": 8}
assert facts["mov-rey"] == {"d4": 8, "a1": 3, "min": 3, "max": 8}
fixed("mov-caballo-salto", chess.STARTING_FEN, "b1", ["a3", "c3"])
fixed("mov-peon-1", "8/8/8/8/8/8/4P3/8 w - - 0 1", "e2", ["e3", "e4"])
fixed("mov-peon-2", "8/8/8/3npr2/4P3/8/8/8 w - - 0 1", "e4", ["d5", "f5"])   # de frente está bloqueado: solo captura en diagonal
fixed("mov-peon-3", "8/4P3/8/8/8/8/8/8 w - - 0 1", "e7", ["e8"])
b = chess.Board("8/4P3/8/8/8/8/8/8 w - - 0 1")
assert sorted(m.promotion for m in b.legal_moves) == [chess.KNIGHT, chess.BISHOP, chess.ROOK, chess.QUEEN]
# En la posición inicial solo pueden mover los peones y los caballos: 20 jugadas.
b = chess.Board()
assert b.legal_moves.count() == 20 and {b.piece_type_at(m.from_square) for m in b.legal_moves} == {chess.PAWN, chess.KNIGHT}

# ================================================================== enroque
ENR = after_line("e4 e5 Nf3 Nc6 Bc4 Bc5 d3 d6 Nc3 Nf6 Be3 Be6 Qd2 Qd7")
fixed("enr-1", ENR.fen(), "e1", ["c1", "d1", "e2", "f1", "g1"])
c = ENR.copy(); c.push_san("O-O")
assert c.piece_at(chess.G1).piece_type == chess.KING and c.piece_at(chess.F1).piece_type == chess.ROOK
c = ENR.copy(); c.push_san("O-O-O")
assert c.piece_at(chess.C1).piece_type == chess.KING and c.piece_at(chess.D1).piece_type == chess.ROOK
# El enroque largo se puede aunque b1 estuviera atacada (el rey no pasa por b1): se comprueba en una posición aparte.
b = chess.Board("r3k2r/8/8/8/8/8/6b1/R3K2R w KQkq - 0 1")   # alfil negro en g2: ataca f1 y h1
assert b.is_attacked_by(chess.BLACK, chess.H1) and b.is_attacked_by(chess.BLACK, chess.F1)
assert chess.Move.from_uci("e1g1") not in b.legal_moves and chess.Move.from_uci("e1c1") in b.legal_moves
b = chess.Board("r3k2r/8/8/8/8/8/7b/R3K2R w KQkq - 0 1")    # alfil negro en h2: ataca b8... y g1
assert b.is_attacked_by(chess.BLACK, chess.G1) and chess.Move.from_uci("e1g1") not in b.legal_moves
b = chess.Board("r3k2r/8/8/8/8/8/8/R3K2R w KQkq - 0 1")
b.set_piece_at(chess.E4, chess.Piece(chess.BISHOP, chess.BLACK))                                     # ataca b1 y h1: no impide nada
assert b.is_attacked_by(chess.BLACK, chess.B1) and b.is_attacked_by(chess.BLACK, chess.H1)
assert chess.Move.from_uci("e1c1") in b.legal_moves and chess.Move.from_uci("e1g1") in b.legal_moves
facts["enroque"] = "torre atacada o b1 atacada no impiden enrocar; f1/g1 (corto) o d1/c1 (largo) atacadas, sí"

E2 = "r2q1rk1/p1p2ppp/bpn2n2/8/8/2N1BN2/PPPQ1PPP/R3K2R w KQ - 0 12"
b = chess.Board(E2)
assert b.is_valid() and not b.is_check() and b.has_kingside_castling_rights(chess.WHITE)
assert b.is_attacked_by(chess.BLACK, chess.F1) and [chess.square_name(s) for s in b.attackers(chess.BLACK, chess.F1)] == ["a6"]
assert not b.is_attacked_by(chess.BLACK, chess.D1) and not b.is_attacked_by(chess.BLACK, chess.C1)
show(drill("enr-2", E2, [{"uci": "e1c1", "traps": {"e1g1": "corto"}}]))

E3 = after_line("e4 e5 Nf3 Nc6 Bc4 Bc5 c3 Nf6 d4 exd4 cxd4")
d = drill("enr-3", E3.fen(), [{"uci": "c1d2", "also": {"b1c3": "tapa", "b1d2": "tapa"}, "notes": {"e1f1": "rey", "e1e2": "rey"},
                               "traps": {"e1g1": "jaque"}}], pre="c5b4")
show(d)
b = chess.Board(d["start"])
assert b.is_check() and sorted(b.san(m) for m in b.legal_moves) == sorted(["Bd2", "Nc3", "Nbd2", "Nfd2", "Qd2", "Kf1", "Ke2"])
for u in ("c1d2", "b1c3", "b1d2"):
    c = b.copy(); c.push_uci(u)
    assert c.has_kingside_castling_rights(chess.WHITE) and c.has_queenside_castling_rights(chess.WHITE)
for u in ("e1f1", "e1e2"):
    c = b.copy(); c.push_uci(u)
    assert not c.has_castling_rights(chess.WHITE)

# ================================================================== captura al paso
A1 = after_line("e4 a6 e5")
b = stepper("alp-1", "d5 exd6", A1.fen())
assert boards[-1]["plies"][1].get("ep") and b.piece_at(chess.D5) is None and b.piece_at(chess.D6).symbol() == "P"
A2 = after_line("d4 Nf6 d5")
d = drill("alp-2", A2.fen(), [{"uci": "d5e6"}], pre="e7e5")
show(d)
b = chess.Board(d["start"]); m = chess.Move.from_uci("d5e6")
assert b.is_en_passant(m) and b.ep_square == chess.E6
c = b.copy(); c.push(m)
assert c.piece_at(chess.E5) is None and c.piece_at(chess.E6).symbol() == "P"
# Si no se captura en el acto, se pierde el derecho.
c = b.copy(); c.push_san("Nf3"); c.push_san("a6")
assert chess.Move.from_uci("d5e6") not in c.legal_moves
A3 = after_line("d4 e6 d5")
d = drill("alp-3", A3.fen(), [{"uci": None, "traps": {"d5e6": "una"}}], pre="e6e5")
b = chess.Board(d["start"])
assert b.piece_at(chess.E5).symbol() == "p" and b.piece_at(chess.D5).symbol() == "P" and not b.has_legal_en_passant()

# ================================================================== ahogado
diagram("aho-1", "7k/5Q2/6K1/8/8/8/8/8 b - - 0 1", check=lambda b: b.is_stalemate() and not b.is_check() and b.legal_moves.count() == 0)
d = drill("aho-2", "7k/8/6K1/8/8/8/5Q2/8 w - - 0 1", [{"uci": "f2f8"}], end="mate")
show(d)
st = d["steps"][0]["legal"]
assert sorted(v["san"] for v in st.values() if v.get("stale")) == ["Qa2", "Qf7"]
assert [v["san"] for v in st.values() if v["mate"] == 1] == ["Qf8#"]
c = chess.Board("7k/8/6K1/8/8/8/5Q2/8 w - - 0 1"); c.push_san("Qf7")
assert c.fen().split()[0] == "7k/5Q2/6K1/8/8/8/8/8"                      # el diagrama aho-1 es justo lo que deja Df7
d = drill("aho-3", "2r4k/1Q6/8/8/8/8/2q5/K7 w - - 0 1", [{"uci": "b7g7", "reply": "h8g7"}], end="ahogado")
show(d)
st = d["steps"][0]
assert st["reply"]["forced"], "la captura del rey no es la única jugada"
assert st["legal"]["b7g7"]["cp"] == 0 and all((v["mate"] is not None and v["mate"] < 0) or (v["cp"] is not None and v["cp"] <= -300) for u, v in st["legal"].items() if u != "b7g7")
assert st["legal"]["b7h7"]["mate"] is not None and st["legal"]["b7h7"]["mate"] < 0      # Dh7+ no vale: la captura la dama negra
b = chess.Board("2r4k/1Q6/8/8/8/8/2q5/K7 w - - 0 1")
assert not [m for m in b.legal_moves if b.piece_type_at(m.from_square) == chess.KING], "el rey blanco sí tiene jugadas"

# ================================================================== mate del pastor
stepper("pastor-1", "e4 e5 Bc4 Nc6 Qh5 Nf6 Qxf7#", end="mate")
P3 = after_line("e4 e5 Bc4 Nc6 Qh5")
show(drill("pastor-2", P3.fen(), [{"uci": "h5f7"}], pre="g8f6", end="mate"))
P2 = after_line("e4 e5 Bc4 Nc6")
d = drill("pastor-3", P2.fen(), [
    {"uci": "g7g6", "also": {"d8e7": "de7", "d8f6": "df6", "g8h6": "ch6"}, "notes": {"g8f6": "cf6"}, "reply": "h5f3"},
    {"uci": "g8f6", "also": {"d8e7": "de7", "d8f6": "df6", "f7f5": "f5", "g8h6": "ch6"}},
], pre="d1h5", flip=True)
show(d)
for i, s in enumerate(d["steps"]):
    for u in [s["uci"], *s["also"]]:
        v = s["legal"][u]
        assert v["mate"] is None and v["cp"] >= -40, ("pastor-3", i, u, v, "esa defensa no aguanta")
    for u, v in s["legal"].items():
        if u != s["uci"] and u not in s["also"]:
            assert (v["mate"] is not None and v["mate"] < 0) or v["cp"] <= -50, ("pastor-3", i, v, "hay otra defensa buena que el ejercicio rechazaría")
assert d["steps"][0]["legal"]["g8f6"]["mate"] == -1
facts["pastor"] = {"tras_g6_Df3_Cf6_cp_negras": d["steps"][1]["legal"]["g8f6"]["cp"]}
# La otra versión, con la dama en f3: 1.e4 e5 2.Df3 Cc6 3.Ac4 y, si las negras se descuidan, 4.Dxf7#.
b = after_line("e4 e5 Qf3 Nc6 Bc4 d6 Qxf7#")
assert b.is_checkmate()

# ================================================================== mate del loco
stepper("loco-1", "f3 e5 g4 Qh4#", end="mate")
L2 = after_line("f3 e5")
show(drill("loco-2", L2.fen(), [{"uci": "d8h4"}], pre="g2g4", flip=True, end="mate"))
L3 = after_line("e4 f6 d4")
show(drill("loco-3", L3.fen(), [{"uci": "d1h5"}], pre="g7g5", end="mate"))


def count_mates(plies):
    """Cuántas secuencias de `plies` medias jugadas desde la posición inicial acaban en mate."""
    found = []

    def rec(b, left, path):
        if left == 0:
            if b.is_checkmate():
                found.append(" ".join(path))
            return
        for m in list(b.legal_moves):
            san = b.san(m)
            b.push(m)
            if left > 1 and b.is_game_over():
                b.pop()
                continue
            rec(b, left - 1, path + [san])
            b.pop()
    rec(chess.Board(), plies, [])
    return found


assert count_mates(1) == [] and count_mates(2) == [] and count_mates(3) == [], "hay un mate más rápido que el del loco"
four = count_mates(4)
print("  mates en 4 medias jugadas:", len(four), four, flush=True)
assert len(four) == 8 and all(x.endswith("Qh4#") for x in four)
assert {x.split()[0] for x in four} == {"f3", "f4", "g4"} and all("g4" in x.split() for x in four)
facts["loco"] = {"mates_en_2_jugadas": len(four), "lista": four}

# ================================================================== mate de la coz
C1 = "r1r4k/pp4pp/8/q5N1/2Q5/8/PP4PP/7K w - - 0 1"
b = chess.Board(C1)
assert b.is_valid() and not b.is_check()
info = eng.analyse(b, chess.engine.Limit(depth=22))
assert info["score"].pov(chess.WHITE).mate() == 4 and info["pv"][0].uci() == "g5f7", ("coz-1", info["score"], info["pv"][:2])
end = stepper("coz-1", "Nf7+ Kg8 Nh6+ Kh8 Qg8+ Rxg8 Nf7#", C1, end="mate")
k = end.king(chess.BLACK)
assert all(end.piece_at(s) and end.piece_at(s).color == chess.BLACK for s in chess.SQUARES if chess.square_distance(s, k) == 1), "el rey no está rodeado solo por sus piezas"
c = chess.Board(C1); c.push_san("Nf7+"); c.push_san("Kg8"); c.push_san("Nh6+")
assert len(c.checkers()) == 2, "no es jaque doble"
assert sorted(c.san(m) for m in c.legal_moves) == ["Kf8", "Kh8"]
c.push_san("Kf8"); c.push_san("Qf7#")
assert c.is_checkmate()
show(drill("coz-2", "3q1r1k/pp4pp/7N/8/2Q5/8/PP4PP/6K1 w - - 0 1", [{"uci": "c4g8", "reply": "f8g8"}, {"uci": "h6f7"}], end="mate"))
assert boards[-1]["steps"][0]["reply"]["forced"]
C3 = chess.Board(C1).transform(chess.flip_horizontal).fen()
d = drill("coz-3", C3, [{"uci": "b5c7", "reply": "a8b8"}, {"uci": "c7a6", "reply": "b8a8"}, {"uci": "f4b8", "reply": "f8b8"}, {"uci": "a6c7"}], end="mate")
show(d)
assert d["steps"][0]["reply"]["forced"] and d["steps"][2]["reply"]["forced"]

# ================================================================== lo que dicen los textos de los tableros
att = lambda b, color, sq: sorted(chess.square_name(x) for x in b.attackers(color, chess.parse_square(sq)))
b = after_line("e4 e5 Bc4 Nc6")
assert att(b, chess.BLACK, "e5") == ["c6"] and att(b, chess.BLACK, "f7") == ["e8"]              # el caballo defiende e5; f7 solo lo defiende el rey
assert att(chess.Board(), chess.BLACK, "f7") == ["e8"] and att(chess.Board(), chess.WHITE, "f2") == ["e1"]
b = after_line("e4 e5 Bc4 Nc6 Qh5")
assert "h5" in att(b, chess.WHITE, "f7") and "c4" in att(b, chess.WHITE, "f7")                  # dama y alfil contra f7
c = b.copy(); c.push_san("g6")
assert "g6" in att(c, chess.BLACK, "h5") and "h5" not in att(c, chess.WHITE, "f7")              # g6 tapa la diagonal y ataca a la dama
c.push_san("Qf3")
assert "f3" in att(c, chess.WHITE, "f7")
c.push_san("Nf6")
assert "f3" not in att(c, chess.WHITE, "f7")                                                    # Cf6 tapa la columna f
for mv in ("Qe7", "Qf6", "Nh6"):
    c = b.copy(); c.push_san(mv)
    assert len(att(c, chess.BLACK, "f7")) == 2 or "h5" not in att(c, chess.WHITE, "f7"), mv     # defienden f7
c = b.copy(); c.push_san("Qe7")
assert "e7" in att(c, chess.BLACK, "e5")
b = after_line("e4 e5 Bc4 Nc6 Qh5 Nf6 Qxf7#")
assert att(b, chess.WHITE, "f7") == ["c4"]                                                      # el alfil protege a la dama
b = chess.Board("7k/5Q2/6K1/8/8/8/8/8 b - - 0 1")
assert all(b.is_attacked_by(chess.WHITE, chess.parse_square(x)) for x in ("g8", "g7", "h7")) and len(b.piece_map()) == 3
b = chess.Board("7k/8/6K1/8/8/8/5Q2/8 w - - 0 1")
assert "g6" in att(b, chess.WHITE, "g7") and "g6" in att(b, chess.WHITE, "h7")                  # tu rey le quita g7 y h7
b = chess.Board("3q1r1k/pp4pp/7N/8/2Q5/8/PP4PP/6K1 w - - 0 1")
assert "h6" in att(b, chess.WHITE, "g8") and "c4" in att(b, chess.WHITE, "g8")                  # caballo y dama miran a g8
b = chess.Board(C1)
vals = {chess.PAWN: 1, chess.KNIGHT: 3, chess.BISHOP: 3, chess.ROOK: 5, chess.QUEEN: 9, chess.KING: 0}
mat = lambda col: sum(vals[p.piece_type] for p in b.piece_map().values() if p.color == col)
assert mat(chess.BLACK) > mat(chess.WHITE)                                                      # «las negras tienen más material»
b = chess.Board("2r4k/1Q6/8/8/8/8/2q5/K7 w - - 0 1")
assert mat(chess.BLACK) - mat(chess.WHITE) == 5                                                 # «con una torre de menos»
b = chess.Board()                                                                               # piezas entre rey y torre: 2 y 3
assert len([s for s in (chess.F1, chess.G1) if b.piece_at(s)]) == 2 and len([s for s in (chess.B1, chess.C1, chess.D1) if b.piece_at(s)]) == 3
# El caballo cambia de color de casilla en cada salto; el alfil, nunca.
for sq in chess.SQUARES:
    light = lambda x: (chess.square_file(x) + chess.square_rank(x)) % 2
    bn = chess.Board(None); bn.set_piece_at(sq, chess.Piece(chess.KNIGHT, chess.WHITE))
    assert all(light(t) != light(sq) for t in bn.attacks(sq))
    bb = chess.Board(None); bb.set_piece_at(sq, chess.Piece(chess.BISHOP, chess.WHITE))
    assert all(light(t) == light(sq) for t in bb.attacks(sq))
print("  textos de los tableros: comprobados", flush=True)

eng.quit()
json.dump({"boards": boards, "facts": facts}, open(OUT, "w"), ensure_ascii=False, indent=1)
print("OK:", len(boards), "tableros →", OUT)
