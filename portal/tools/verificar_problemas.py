"""Comprueba los problemas del portal. Salen de la muestra de la app (godot/data/demo_puzzles.json), que viene de la
base pública de Lichess (CC0). Para cada paso del jugador: que la jugada de la solución sea legal y la mejor según
Stockfish, y la valoración de todas las jugadas legales (para contestar a cualquier intento en la web).
Uso: python3 portal/tools/verificar_problemas.py [stockfish] [salida.json]"""
import json, os, sys, chess, chess.engine

SF = sys.argv[1] if len(sys.argv) > 1 else "/usr/games/stockfish"
HERE = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
APP = os.environ.get("ACW_PUZZLES", os.path.join(HERE, "..", "godot", "data", "demo_puzzles.json"))
IDS = ["b7Hv2", "Zj9jV", "4dmtJ", "n2e8Q", "Eo8cN", "Tkp4W"]  # ataque doble, atracción, clavada, descubierta, pasillo, desviación (juegan las blancas)

src = {p["id"]: p for p in json.load(open(APP, encoding="utf-8"))["puzzles"]}
eng = chess.engine.SimpleEngine.popen_uci(SF)
out = []
for pid in IDS:
    p = src[pid]
    b = chess.Board(p["fen"])
    ucis = p["moves"]
    first = chess.Move.from_uci(ucis[0])
    assert first in b.legal_moves
    pre = {"fen": b.fen(), "uci": ucis[0], "san": b.san(first)}
    b.push(first)
    start = b.fen()
    steps = []
    for i in range(1, len(ucis), 2):
        m = chess.Move.from_uci(ucis[i])
        assert m in b.legal_moves, (pid, ucis[i])
        top = eng.analyse(b, chess.engine.Limit(depth=24), multipv=3)
        best = top[0]["pv"][0]
        allm = eng.analyse(b, chess.engine.Limit(depth=16), multipv=b.legal_moves.count())
        legal = {}
        for x in allm:
            sc = x["score"].pov(b.turn)
            legal[x["pv"][0].uci()] = {"san": b.san(x["pv"][0]), "mate": sc.mate(), "cp": sc.score()}
        top_txt = ", ".join(f"{b.san(x['pv'][0])} ({x['score'].pov(b.turn)})" for x in top)
        print(f"{pid} paso {i // 2 + 1}: solución {b.san(m)}; motor: {top_txt}")
        assert best == m or legal[m.uci()]["mate"] is not None and legal[m.uci()]["mate"] == legal[best.uci()]["mate"], "la solución no es la mejor"
        # Jugadas que dan mate igual de rápido también valen (como en Lichess, en la última jugada).
        mate_n = legal[m.uci()]["mate"]
        also = [u for u, v in legal.items() if u != m.uci() and mate_n is not None and v["mate"] == mate_n]
        reply = None
        san = b.san(m)
        fen = b.fen()
        b.push(m)
        if i + 1 < len(ucis):
            r = chess.Move.from_uci(ucis[i + 1])
            assert r in b.legal_moves
            reply = {"uci": r.uci(), "san": b.san(r), "forced": b.legal_moves.count() == 1}
            b.push(r)
        steps.append({"fen": fen, "uci": m.uci(), "san": san, "also": also, "legal": legal, "reply": reply})
    end = "mate" if b.is_checkmate() else "ventaja"
    print(f"  final: {end}; FEN final {b.fen()}")
    out.append({"id": pid, "theme": p["theme"], "key": p["key"], "rating": p["rating"], "game": p["game"],
                "pre": pre, "start": start, "steps": steps, "final_fen": b.fen(), "end": end})
eng.quit()
json.dump(out, open(sys.argv[2] if len(sys.argv) > 2 else os.path.join(HERE, "datos", "problemas.json"), "w"),
          ensure_ascii=False, indent=1)
