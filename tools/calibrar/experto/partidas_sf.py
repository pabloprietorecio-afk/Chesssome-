"""Partidas entre dos configuraciones de Stockfish, para medir «Experto» (docs/errores-rival.md, 3 dic 2026).
Uso: python3 -I partidas_sf.py /ruta/a/stockfish <partidas> <A> <B> [<B>…]      (hace falta python-chess)
Configuración: «n:<nodos>» (toda la fuerza, cálculo cortado por nodos: así juegan «Experto» 1 a 3), «e:<elo>»
(modo de fuerza limitada: UCI_LimitStrength + UCI_Elo, 40 ms por jugada; elige en una profundidad fija, así que el
tiempo casi no cuenta), «t:<ms>» (toda la fuerza, por tiempo). Un hilo. 20 aperturas, colores alternos; más de 120
jugadas = tablas. Escribe los puntos de A contra cada B y la diferencia de Elo que les corresponde."""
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
    if kind == "n":
        return eng, chess.engine.Limit(nodes=int(val))
    return eng, chess.engine.Limit(time=int(val) / 1000.0)
# Como en la app: antes de cada jugada cortada por nodos se vacía la memoria del motor (ucinewgame), para que no
# aproveche lo que dejó calculado el tutor ni la jugada anterior.
FRESH = {"n"}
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
        while not board.is_game_over(claim_draw=True) and board.ply() < 240:
            a_turn = (board.turn == chess.WHITE) == a_white
            eng, lim = (ea, la) if a_turn else (eb, lb)
            kind = (A if a_turn else B).split(":")[0]
            board.push(eng.play(board, lim, game=object() if kind in FRESH else (B, g)).move)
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
