#!/usr/bin/env python3
"""Juez externo de la auditoría del rival (godot/tests/auditar_rival.gd): Stockfish a toda fuerza mide lo que pierde
de verdad cada jugada auditada y lo cruza con la «pérdida a la vista».

Un «error básico» es una jugada que regala material a la vista (lo ve cualquiera en una jugada) y que además es mala
de verdad: Stockfish confirma que pierde. Así no cuentan los sacrificios buenos ni los peones envenenados que un
nivel fuerte hace bien en no comerse.

Uso: python3 tools/calibrar/errores_sf.py --stockfish /ruta/stockfish [--profundidad 12] audit-*.json
Escribe una tabla por nivel y, con --detalle N, los N peores errores básicos de cada uno (posición y jugada).
Necesita python-chess (pip install chess).
"""
import argparse
import json

import chess
import chess.engine

# Centipeones. A la vista (árbitro de la app): un peón, una pieza. De verdad (Stockfish): lo mismo.
VISTA_PEON, VISTA_PIEZA = 80, 180
REAL_PEON, REAL_PIEZA = 80, 180
TOPE = 1000  # un mate o una dama: todo cuenta igual de «gordo»


def cp(score, turn):
    return max(-TOPE, min(TOPE, score.pov(turn).score(mate_score=100000)))


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--stockfish", required=True)
    ap.add_argument("--profundidad", type=int, default=12)
    ap.add_argument("--detalle", type=int, default=0)
    ap.add_argument("--salida", default="")
    ap.add_argument("ficheros", nargs="+")
    args = ap.parse_args()
    eng = chess.engine.SimpleEngine.popen_uci(args.stockfish)
    eng.configure({"Threads": 1, "Hash": 64})
    lim = chess.engine.Limit(depth=args.profundidad)
    tabla = []
    for path in args.ficheros:
        data = json.load(open(path))
        filas = data["filas"]
        n = basico_peon = basico_pieza = real_peon = real_pieza = 0
        suma = 0
        peores = []
        for r in filas:
            b = chess.Board(r["fen"])
            mv = chess.Move.from_uci(r["uci"])
            info = eng.analyse(b, lim)
            mejor = cp(info["score"], b.turn)
            if abs(mejor) >= TOPE:
                continue  # ya ganado o perdido del todo: ahí los centipeones no dicen nada
            if info["pv"][0] == mv:
                perdida = 0
            else:
                jug = eng.analyse(b, lim, root_moves=[mv])
                perdida = max(0, mejor - cp(jug["score"], b.turn))
            r["real"] = perdida
            n += 1
            suma += perdida
            vista = int(r["vista"])
            if perdida >= REAL_PEON:
                real_peon += 1
            if perdida >= REAL_PIEZA:
                real_pieza += 1
            if vista >= VISTA_PEON and perdida >= REAL_PEON:
                basico_peon += 1
            if vista >= VISTA_PIEZA and perdida >= REAL_PIEZA:
                basico_pieza += 1
                peores.append((perdida, vista, r["fen"], b.san(mv), b.san(info["pv"][0])))
        tabla.append({"nombre": data.get("nombre", str(data.get("nivel"))), "nivel": data.get("nivel"), "jugadas": n,
                      "basico_peon": basico_peon, "basico_pieza": basico_pieza, "real_peon": real_peon,
                      "real_pieza": real_pieza, "media_real": suma / max(1, n)})
        t = tabla[-1]
        print("%-14s %4d jugadas · errores básicos: peón o más %3d (%4.1f %%), pieza o más %3d (%4.1f %%) · pérdida real: "
              "≥ peón %4.1f %%, ≥ pieza %4.1f %%, media %3.0f cp" % (
                  t["nombre"], n, basico_peon, 100 * basico_peon / max(1, n), basico_pieza, 100 * basico_pieza / max(1, n),
                  100 * real_peon / max(1, n), 100 * real_pieza / max(1, n), t["media_real"]), flush=True)
        for p in sorted(peores, reverse=True)[:args.detalle]:
            print("      pierde %4d (a la vista %4d): %s  jugó %s, mejor %s" % p)
    eng.quit()
    if args.salida:
        json.dump(tabla, open(args.salida, "w"), indent=1, ensure_ascii=False)


if __name__ == "__main__":
    main()
