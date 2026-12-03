"""El remate de «Experto» 1 a 3 (docs/errores-rival.md, 3 dic 2026): ¿gana Stockfish lo que ya tiene ganado?
Cortado por nodos y con la memoria vacía en cada jugada no sabe: con rey y torre contra rey da vueltas hasta las tablas
de las 50 jugadas. Con el remate (LocalEngine.finishes: en cuanto la jugada cortada ya ve la partida ganada, a toda
fuerza y sin vaciar la memoria) da mate. El bando fuerte juega contra la mejor defensa: Stockfish entero, 20 ms.
Uso: python3 -I remate.py /ruta/a/stockfish [nodos…]        (hace falta python-chess)"""
import sys, chess, chess.engine
SF = sys.argv[1]
WON_CP, FEW_MEN, FEW_CP, FINISH_S = 400, 5, 150, 0.1
def cp_of(info):
    sc = info["score"].relative
    return (100000 if sc.mate() > 0 else -100000) if sc.is_mate() else sc.score()
def finishes(board, cp):
    return cp >= WON_CP or (len(board.piece_map()) <= FEW_MEN and cp >= FEW_CP)
def trial(fen, nodes, rule=True, limit=200):
    assert chess.Board(fen).is_valid(), "posición ilegal: " + fen
    strong = chess.engine.SimpleEngine.popen_uci(SF); strong.configure({"Threads": 1, "Hash": 32})
    weak = chess.engine.SimpleEngine.popen_uci(SF); weak.configure({"Threads": 1, "Hash": 32})
    b = chess.Board(fen); side = b.turn; plies = 0; full = 0; finishing = False
    try:
        while not b.is_game_over(claim_draw=False) and plies < limit and not b.is_fifty_moves() and not b.is_repetition(3):
            if b.turn == side:
                mv = None
                if not finishing:
                    r = strong.play(b, chess.engine.Limit(nodes=nodes), game=object(), info=chess.engine.INFO_SCORE)
                    mv = r.move
                    finishing = rule and finishes(b, cp_of(r.info))
                if finishing:
                    r = strong.play(b, chess.engine.Limit(time=FINISH_S), game="remate", info=chess.engine.INFO_SCORE)
                    mv = r.move; full += 1
                    finishing = finishes(b, cp_of(r.info))
            else:
                mv = weak.play(b, chess.engine.Limit(time=0.02), game="w").move
            b.push(mv); plies += 1
    finally:
        strong.quit(); weak.quit()
    if b.is_checkmate():
        return ("MATE en %d" % ((plies + 1) // 2)) if b.turn != side else "PIERDE", full
    return "sin ganar tras %d jugadas" % ((plies + 1) // 2), full
POS = [("T contra rey", "8/8/8/4k3/8/8/1R6/4K3 w - - 0 1"), ("D contra rey", "8/8/8/4k3/8/8/8/1Q2K3 w - - 0 1"),
       ("A+C contra rey", "8/8/8/4k3/8/8/2BN4/4K3 w - - 0 1"), ("2A contra rey", "8/8/8/4k3/8/8/2BB4/4K3 w - - 0 1"),
       ("D contra T", "8/8/8/3k4/3r4/8/1Q6/4K3 w - - 0 1"), ("Lucena", "1K1k4/1P6/8/8/8/8/r7/2R5 w - - 0 1"),
       ("R+P contra R (ganado)", "4k3/8/4K3/4P3/8/8/8/8 w - - 0 1"),
       ("T+C+2P contra rey", "4k3/8/5p2/7p/8/2nr4/5K2/8 b - - 6 81"), ("T+A+P contra P", "4k3/R7/8/1K6/2P5/8/5Bp1/8 w - - 9 81"),
       ("dama de más, medio juego", "r1b1kb1r/pppp1ppp/2n2n2/4p3/2B1P3/5N2/PPPP1PPP/RNBQK2R w KQkq - 0 1"),
       ("torre de más, medio juego", "r1bqkb2/pppp1ppp/2n2n2/4p3/2B1P3/5N2/PPPP1PPP/RNBQK2R w KQq - 0 1"),
       ("pieza de más, medio juego", "r1bqkb1r/pppp1ppp/2n5/4p3/2B1P3/5N2/PPPP1PPP/RNBQK2R w KQkq - 0 1")]
for nodes in [int(a) for a in sys.argv[2:]] or [600, 2000, 6000]:
    for name, fen in POS:
        a, _ = trial(fen, nodes, False)
        r, full = trial(fen, nodes, True)
        print("%5d nodos · %-28s sin remate: %-28s con remate: %s (%d a toda fuerza)" % (nodes, name, a, r, full), flush=True)
