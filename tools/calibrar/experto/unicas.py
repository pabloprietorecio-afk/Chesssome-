"""¿Falla Stockfish la única jugada buena? Compara el «Experto» de antes (modo de fuerza limitada, UCI_Elo) con el de
ahora (toda la fuerza, cálculo cortado por nodos). docs/errores-rival.md, 3 dic 2026.

unicas.json: 60 posiciones de partidas del rival de la app en las que una sola jugada es buena (la segunda es 2,5
peones peor o más, confirmado con Stockfish 18 a profundidad 20). «hondo» es la profundidad a la que Stockfish la
encuentra y ya no la suelta: 1 o 2 = «a la vista» (comerse una pieza, retirar la atacada, recapturar); 3 o más =
«de calcular».

Uso: python3 -I unicas.py /ruta/a/stockfish        (hace falta python-chess)
Un hilo y la memoria del motor vacía en cada jugada, como la app; y, como la app, si la jugada cortada ya ve la
partida ganada, se juega la de toda la fuerza (el remate de LocalEngine.gd; aquí, 0,1 s). El modo UCI_Elo tiene
azar: sus cifras bailan un poco de una vez a otra; las de nodos salen casi siempre iguales."""
import json, os, sys, chess, chess.engine

SF = sys.argv[1]
CASES = json.load(open(os.path.join(os.path.dirname(os.path.abspath(__file__)), "unicas.json")))


WON_CP, FEW_MEN, FEW_CP, FINISH_S = 400, 5, 150, 0.1


def run(name, options, limits, remate=False):
    eng = chess.engine.SimpleEngine.popen_uci(SF)
    eng.configure({"Threads": 1, "Hash": 32})
    eng.configure(options)
    easy = deep = bad_easy = bad_deep = 0
    for c in CASES:
        board = chess.Board(c["fen"])
        for lim in limits:
            r = eng.play(board, lim, game=object(), info=chess.engine.INFO_SCORE)
            mv = r.move
            if remate:
                sc = r.info["score"].relative
                cp = (100000 if sc.mate() > 0 else -100000) if sc.is_mate() else sc.score()
                if cp >= WON_CP or (len(board.piece_map()) <= FEW_MEN and cp >= FEW_CP):
                    mv = eng.play(board, chess.engine.Limit(time=FINISH_S), game=object()).move
            ok = mv.uci() == c["best"]
            if c["hondo"] >= 3:
                deep += 1
                bad_deep += not ok
            else:
                easy += 1
                bad_easy += not ok
    eng.quit()
    print("%-36s a la vista falla %3d de %3d (%4.1f %%) · de calcular falla %2d de %2d" % (name, bad_easy, easy, 100.0 * bad_easy / easy, bad_deep, deep), flush=True)


for elo in (2100, 2400, 2700):
    run("antes: UCI_Elo %d" % elo, {"UCI_LimitStrength": True, "UCI_Elo": elo}, [chess.engine.Limit(time=0.2)] * 6)
for nodes in (200, 600, 2000, 6000):
    # El vaivén de la app (del 80 al 125 % de los nodos del escalón), en ocho pasos.
    run("ahora: %d nodos" % nodes, {"UCI_LimitStrength": False}, [chess.engine.Limit(nodes=int(nodes * (0.8 + 0.45 * k / 7))) for k in range(8)], True)
