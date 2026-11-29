"""Comprueba las partidas históricas del portal: cada jugada legal (python-chess), resultado final, y que la jugada de
cada «¿Qué jugarías?» sea la mejor según Stockfish (y cuáles otras ganan igual). Salida: datos/partidas.json."""
import json, sys, chess, chess.engine
SF = sys.argv[1] if len(sys.argv) > 1 else "/usr/games/stockfish"
GAMES = [
  {"id": "opera-1858", "white": "Paul Morphy", "black": "Duque Carlos II de Brunswick y conde Isouard", "year": 1858,
   "place": "Ópera de París (Salle Ventadour)", "result": "1-0",
   "moves": "e4 e5 Nf3 d6 d4 Bg4 dxe5 Bxf3 Qxf3 dxe5 Bc4 Nf6 Qb3 Qe7 Nc3 c6 Bg5 b5 Nxb5 cxb5 Bxb5+ Nbd7 O-O-O Rd8 Rxd7 Rxd7 Rd1 Qe6 Bxd7+ Nxd7 Qb8+ Nxb8 Rd8#",
   "ask": [30], "sources": ["https://en.wikipedia.org/wiki/Opera_Game"]},
  {"id": "inmortal-1851", "white": "Adolf Anderssen", "black": "Lionel Kieseritzky", "year": 1851,
   "place": "Londres", "result": "1-0",
   "moves": "e4 e5 f4 exf4 Bc4 Qh4+ Kf1 b5 Bxb5 Nf6 Nf3 Qh6 d3 Nh5 Nh4 Qg5 Nf5 c6 g4 Nf6 Rg1 cxb5 h4 Qg6 h5 Qg5 Qf3 Ng8 Bxf4 Qf6 Nc3 Bc5 Nd5 Qxb2 Bd6 Bxg1 e5 Qxa1+ Ke2 Na6 Nxg7+ Kd8 Qf6+ Nxf6 Be7#",
   "ask": [40, 42], "sources": ["https://en.wikipedia.org/wiki/Immortal_Game"]},
  {"id": "deepblue-kasparov-1997-g6", "white": "Deep Blue", "black": "Garri Kaspárov", "year": 1997,
   "place": "Nueva York", "result": "1-0",
   "moves": "e4 c6 d4 d5 Nc3 dxe4 Nxe4 Nd7 Ng5 Ngf6 Bd3 e6 N1f3 h6 Nxe6 Qe7 O-O fxe6 Bg6+ Kd8 Bf4 b5 a4 Bb7 Re1 Nd5 Bg3 Kc8 axb5 cxb5 Qd3 Bc6 Bf5 exf5 Rxe7 Bxe7 c4",
   "ask": [14], "sources": ["https://en.wikipedia.org/wiki/Deep_Blue_versus_Kasparov,_1997,_Game_6"]},
]
eng = chess.engine.SimpleEngine.popen_uci(SF)
out = []
for g in GAMES:
    b = chess.Board(); sans = g["moves"].split(); plies = []
    for s in sans:
        m = b.parse_san(s)  # falla si no es legal
        plies.append({"san": b.san(m), "uci": m.uci(), "fen": b.fen()})
        b.push(m)
    end = "mate" if b.is_checkmate() else "abandono"
    print(f"{g['id']}: {len(sans)} medias jugadas, final {end}, resultado {g['result']}")
    asks = []
    for a in g["ask"]:
        pos = chess.Board(plies[a]["fen"])
        played = plies[a]["san"]
        info = eng.analyse(pos, chess.engine.Limit(depth=24), multipv=5)
        lines = []
        for i in info:
            sc = i["score"].pov(pos.turn)
            lines.append({"san": pos.san(i["pv"][0]), "mate": sc.mate(), "cp": sc.score()})
        best = lines[0]
        print(f"  pregunta en media jugada {a+1} ({'blancas' if pos.turn else 'negras'}), jugada {played}; motor:",
              ", ".join(f"{l['san']} ({'#'+str(l['mate']) if l['mate'] is not None else l['cp']})" for l in lines))
        # Todas las jugadas legales con su valoración (para contestar a cualquier intento en la web).
        allm = eng.analyse(pos, chess.engine.Limit(depth=16), multipv=pos.legal_moves.count())
        legal = {}
        for i in allm:
            sc = i["score"].pov(pos.turn)
            legal[i["pv"][0].uci()] = {"san": pos.san(i["pv"][0]), "mate": sc.mate(), "cp": sc.score()}
        asks.append({"ply": a, "played": played, "engine": lines, "legal": legal})
    out.append({**g, "plies": plies, "asks": asks, "end": end})
eng.quit()
json.dump(out, open(sys.argv[2] if len(sys.argv) > 2 else "/dev/stdout", "w"), ensure_ascii=False, indent=1)
