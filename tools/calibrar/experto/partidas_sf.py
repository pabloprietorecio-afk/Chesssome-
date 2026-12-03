"""Partidas entre dos configuraciones de Stockfish, para medir «Experto» (docs/errores-rival.md, 3 dic 2026).
Uso: python3 -I partidas_sf.py /ruta/a/stockfish <partidas> <A> <B> [<B>…]      (hace falta python-chess)
Configuración: «n:<nodos>» (como «Experto» 1 a 3: toda la fuerza con el cálculo cortado por nodos y la memoria vacía
en cada jugada; con la partida ya ganada, remata a toda fuerza, 0,1 s por jugada, sin vaciar la memoria: las mismas
reglas que LocalEngine.finishes), «c:<nodos>» (lo mismo sin remate, para comparar), «e:<elo>» (modo de fuerza
limitada: UCI_LimitStrength + UCI_Elo, 40 ms por jugada; elige en una profundidad fija, así que el tiempo casi no
cuenta), «t:<ms>» (toda la fuerza, por tiempo). Un hilo. 20 aperturas, colores alternos; más de 120 jugadas =
tablas. Escribe los puntos de A contra cada B y la diferencia de Elo que les corresponde."""
import sys, math, chess, chess.engine
SF, GAMES, A = sys.argv[1], int(sys.argv[2]), sys.argv[3]
OPENINGS = ["", "e2e4 e7e5 g1f3 b8c6 f1c4 f8c5", "e2e4 c7c5 g1f3 d7d6 d2d4 c5d4 f3d4 g8f6", "e2e4 e7e6 d2d4 d7d5",
            "e2e4 c7c6 d2d4 d7d5", "d2d4 d7d5 c2c4 e7e6 b1c3 g8f6", "d2d4 g8f6 c2c4 g7g6 b1c3 f8g7", "c2c4 e7e5 b1c3 g8f6",
            "e2e4 d7d5 e4d5 d8d5 b1c3 d5a5", "e2e4 e7e5 g1f3 b8c6 f1b5 a7a6", "g1f3 d7d5 g2g3 g8f6 f1g2", "e2e4 g7g6 d2d4 f8g7",
            "d2d4 d7d5 c2c4 c7c6 g1f3 g8f6", "e2e4 e7e5 g1f3 g8f6", "d2d4 g8f6 c2c4 e7e6 g1f3 b7b6", "e2e4 c7c5 b1c3 b8c6",
            "c2c4 g8f6 b1c3 e7e5 g1f3 b8c6", "d2d4 d7d5 g1f3 g8f6 c1f4", "e2e4 e7e5 b1c3 g8f6", "e2e4 d7d6 d2d4 g8f6 b1c3 g7g6"]
def make(cfg):
    eng = chess.engine.SimpleEngine.popen_uci(SF)
    eng.configure({"Threads": 1, "Hash": 16})
    kind, val = cfg.split(":")
    if kind == "e":
        eng.configure({"UCI_LimitStrength": True, "UCI_Elo": int(val)})
        return eng, chess.engine.Limit(time=0.04)
    if kind in ("n", "c"):
        return eng, chess.engine.Limit(nodes=int(val))
    return eng, chess.engine.Limit(time=int(val) / 1000.0)
# Como en la app: antes de cada jugada cortada por nodos se vacía la memoria del motor (ucinewgame), para que no
# aproveche lo que dejó calculado el tutor ni la jugada anterior.
FRESH = {"n", "c"}
# El remate (LocalEngine.gd): con esta ventaja en centipeones, o con FEW_CP en un final de FEW_MEN piezas o menos.
WON_CP, FEW_MEN, FEW_CP, FINISH_S = 400, 5, 150, 0.1


def cp_of(info):
    sc = info["score"].relative
    return (100000 if sc.mate() > 0 else -100000) if sc.is_mate() else sc.score()


def finishes(board, cp):
    return cp >= WON_CP or (len(board.piece_map()) <= FEW_MEN and cp >= FEW_CP)


def move_of(eng, lim, kind, board, state, key):
    """Una jugada. `state` guarda si este bando está rematando en esta partida."""
    if kind != "n":
        return eng.play(board, lim, game=object() if kind in FRESH else key).move
    mv = None
    if not state.get("fin"):
        r = eng.play(board, lim, game=object(), info=chess.engine.INFO_SCORE)
        mv = r.move
        state["fin"] = finishes(board, cp_of(r.info))
    if state.get("fin"):
        r = eng.play(board, chess.engine.Limit(time=FINISH_S), game=("remate",) + key, info=chess.engine.INFO_SCORE)
        mv = r.move
        state["fin"] = finishes(board, cp_of(r.info))
    return mv
ea, la = make(A)
for B in sys.argv[4:]:
    eb, lb = make(B)
    score = 0.0
    w = d = l = 0
    for g in range(GAMES):
        board = chess.Board()
        for u in OPENINGS[(g // 2) % len(OPENINGS)].split():
            board.push_uci(u)
        a_white = g % 2 == 0
        sa, sb = {}, {}
        while not board.is_game_over(claim_draw=True) and board.ply() < 240:
            a_turn = (board.turn == chess.WHITE) == a_white
            eng, lim = (ea, la) if a_turn else (eb, lb)
            kind = (A if a_turn else B).split(":")[0]
            board.push(move_of(eng, lim, kind, board, sa if a_turn else sb, (B, g)))
        res = board.result(claim_draw=True)
        if res == "1/2-1/2" or res == "*":
            score += 0.5; d += 1
        elif (res == "1-0") == a_white:
            score += 1.0; w += 1
        else:
            l += 1
    eb.quit()
    p = min(max(score / GAMES, 0.5 / GAMES), 1 - 0.5 / GAMES)
    print("%-8s contra %-8s %5.1f de %3d  (+%d =%d -%d)  diferencia de Elo %+5.0f" % (A, B, score, GAMES, w, d, l, -400 * math.log10(1 / p - 1)), flush=True)
ea.quit()
