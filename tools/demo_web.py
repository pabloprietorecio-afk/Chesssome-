#!/usr/bin/env python3
"""Prepara la demo web (preset «Web Demo», core/edicion.gd) antes de exportarla: deja en godot/data/ solo una parte de
los problemas (los mismos en todos los niveles: unos pocos de cada uno, del más fácil al más difícil) y borra las
explicaciones y notas de los demás, para que la descarga en el navegador sea más pequeña.

Solo se usa en la CI, sobre una copia del repositorio: modifica godot/data/ en su sitio.
Uso: python3 tools/demo_web.py [por_nivel]"""
import json, os, re, sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
DATA = os.path.join(ROOT, "godot", "data")
PER_LEVEL = int(sys.argv[1]) if len(sys.argv) > 1 else 6

# Los niveles de la app (core/assessment.gd, LEVEL_FLOORS), leídos del propio código para no tener dos copias.
src = open(os.path.join(ROOT, "godot", "core", "assessment.gd"), encoding="utf-8").read()
floors = [float(x) for x in re.search(r"const LEVEL_FLOORS := \[([^\]]*)\]", src).group(1).split(",")]


def level_of(r):
    lv = 0
    for i, f in enumerate(floors):
        if r >= f:
            lv = i
    return lv


path = os.path.join(DATA, "demo_puzzles.json")
data = json.load(open(path, encoding="utf-8"))
by_level = {}
for p in data["puzzles"]:
    by_level.setdefault(level_of(float(p["rating"])), []).append(p)
keep = []
for lv in sorted(by_level):
    items = sorted(by_level[lv], key=lambda p: p["rating"])
    if len(items) <= PER_LEVEL:
        keep += items
        continue
    # Repartidos por todo el nivel, no los primeros.
    step = len(items) / PER_LEVEL
    keep += [items[int(i * step + step / 2)] for i in range(PER_LEVEL)]
ids = {p["id"] for p in keep}
data["puzzles"] = [p for p in data["puzzles"] if p["id"] in ids]
data["demo"] = True
json.dump(data, open(path, "w", encoding="utf-8"), ensure_ascii=False)

gone = 0
for sub in ("explain", "notas"):
    d = os.path.join(DATA, sub)
    for f in os.listdir(d):
        if f.endswith(".json") and f[:-5] not in ids:
            os.remove(os.path.join(d, f))
            gone += 1
print(f"Demo web: {len(keep)} problemas en {len(by_level)} niveles ({PER_LEVEL} por nivel como mucho); "
      f"{gone} archivos de explicaciones y notas fuera.")
print({lv: min(len(v), PER_LEVEL) for lv, v in sorted(by_level.items())})
