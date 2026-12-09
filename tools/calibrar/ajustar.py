"""Ajuste logístico de los niveles; escala interna anclada a Stockfish UCI_Elo.

Una tabla virtual por emparejamiento evita estimaciones infinitas. La covarianza
es la inversa de TODA la información del ajuste, incluidos los términos entre
rivales: 1/H_ii no es la varianza cuando también se estima la fuerza del rival.
Los márgenes son aproximaciones locales de ±2 errores típicos, condicionadas al
modelo y a los anclajes; no incluyen el sesgo del motor ni de las aperturas.

Uso: python tools/calibrar/ajustar.py resultados/*.json --exigir-detalle
"""
import argparse
from collections import Counter
import hashlib
import json
import math
from pathlib import Path

NAMES = ["Muy fácil 3", "Fácil 4", "Medio 3", "Difícil 2", "Muy difícil",
         "Muy fácil 1", "Muy fácil 2", "Fácil 1", "Fácil 2", "Fácil 3",
         "Medio 1", "Medio 2", "Difícil 1"]
ORDER = [5, 6, 0, 7, 8, 9, 1, 10, 11, 2, 12, 3, 4]
K = math.log(10.0) / 400.0
SCALE = "Elo de Stockfish UCI_Elo (anclado a CCRL 40/4); no es Elo FIDE ni de Lichess"
ENDS = {"mate", "ahogado", "repetición", "50 jugadas", "sin material"}
INVALID_ENDS = {"jugada no válida", "tiempo de Stockfish"}


def expected(ra, rb):
    z = K * (ra - rb)
    if z >= 0:
        return 1.0 / (1.0 + math.exp(-z))
    ez = math.exp(z)
    return ez / (1.0 + ez)


def _number(value, label):
    if isinstance(value, bool) or not isinstance(value, (int, float)) or not math.isfinite(value):
        raise ValueError(f"{label}: debe ser un número finito")
    return float(value)


def _integer(value, label, minimum=0):
    number = _number(value, label)
    if number != int(number) or number < minimum:
        raise ValueError(f"{label}: debe ser un entero >= {minimum}")
    return int(number)


def _digest(value):
    return hashlib.sha256(json.dumps(value, sort_keys=True, allow_nan=False).encode()).hexdigest()


def _game_config(config, level, label):
    """Compara la configuración efectiva, sin confundir metadatos de Elo con juego."""
    if not isinstance(config, dict):
        raise ValueError(f"{label}: la configuración debe ser un objeto")
    if not config:
        return None
    result = {key: value for key, value in config.items()
              if key not in {"elo", "rd", "elo0", "rd0"}}
    for key in ("depth", "noise", "random", "think"):
        result[key] = _number(result.get(key), f"{label}: {key}")
    for key, default in (("sure", result["depth"]), ("blunder", 0), ("guard", 0), ("material_guard", 0)):
        result[key] = _number(result.get(key, default), f"{label}: {key}")
    group, separator, sub = NAMES[level].rpartition(" ")
    result.setdefault("name", group if separator and sub.isdigit() else NAMES[level])
    result.setdefault("sub", int(sub) if separator and sub.isdigit() else 1)
    return result


def _sample_identity(a, b, result):
    """Identidad de un caso sembrado, independiente del resultado o de la etiqueta."""
    if not all(key in result for key in ("semilla_a", "semilla_b", "a_blancas", "apertura")):
        return None
    sa = _integer(result["semilla_a"], "semilla_a")
    sb = _integer(result["semilla_b"], "semilla_b")
    white, opening = result["a_blancas"], result["apertura"]
    if not isinstance(white, bool) or not isinstance(opening, str):
        raise ValueError("La identidad de una partida necesita color booleano y apertura textual")
    if not b.startswith("sf:") and int(b) < a:
        a, b, sa, sb, white = int(b), str(a), sb, sa, not white
    return a, b, sa, sb, white, " ".join(opening.split())


def _payload_identity(a, b, score, games, results):
    """Detecta copias aunque cambien ruta, etiqueta, fecha o número de partida."""
    reverse = not b.startswith("sf:") and int(b) < a
    if reverse:
        a, b, score = int(b), str(a), games - score
    records = None
    if results is not None:
        records = []
        for result in results:
            record = {key: result[key] for key in ("a_blancas", "apertura", "semilla_a", "semilla_b", "puntos_a", "fin", "fen") if key in result}
            record["puntos_a"] = float(record["puntos_a"])
            if reverse:
                record["puntos_a"] = 1.0 - record["puntos_a"]
                if "a_blancas" in record:
                    record["a_blancas"] = not record["a_blancas"]
                if "semilla_a" in record and "semilla_b" in record:
                    record["semilla_a"], record["semilla_b"] = record["semilla_b"], record["semilla_a"]
            records.append(record)
        records.sort(key=lambda value: json.dumps(value, sort_keys=True))
    return _digest({"a": a, "b": b, "partidas": games, "puntos_a": score, "resultados": records})


def read_batches(paths, require_details=False, allow_candidates=False, mixed_provenance_reason=None):
    """Valida los totales y, cuando existen, TODOS los resultados individuales.

    Los resúmenes históricos sin detalle se admiten con advertencia. Una tanda
    nueva puede exigir detalle completo. Nunca se cuentan fallos como tablas.
    Un candidato solo puede entrar explícitamente, aislado de otros parámetros
    para el mismo ID; los nombres de archivos no bastan para garantizarlo.
    """
    if mixed_provenance_reason is not None and (not isinstance(mixed_provenance_reason, str) or not mixed_provenance_reason.strip()):
        raise ValueError("La mezcla de procedencias necesita una justificación explícita")
    batches, omitted, seen, seen_samples = [], [], set(), set()
    configurations, unknown_configs, candidate_levels = {}, set(), set()
    provenance_groups, provenance_values, provenance_gaps = {}, {}, []
    stats = Counter()
    endings = Counter()
    experimental = False
    for path in paths:
        path = Path(path)
        data = json.loads(path.read_text(encoding="utf-8-sig"))
        if not isinstance(data, dict):
            raise ValueError(f"{path}: se esperaba un objeto JSON")
        if "validas" in data and data["validas"] is not True:
            raise ValueError(f"{path}: el arnés no declara la tanda válida")
        opponent = str(data.get("b", ""))
        if opponent.startswith("sfn:"):
            omitted.append(str(path))
            continue  # Stockfish por nodos no fija un Elo conocido.
        a = _integer(data.get("a"), f"{path}: a")
        if a >= len(NAMES):
            raise ValueError(f"{path}: nivel a desconocido: {a}")
        if opponent.startswith("sf:"):
            try:
                anchor = float(opponent[3:])
            except ValueError as exc:
                raise ValueError(f"{path}: anclaje Stockfish no válido") from exc
            if not math.isfinite(anchor) or anchor <= 0:
                raise ValueError(f"{path}: anclaje Stockfish no válido")
        elif not opponent.isdigit() or int(opponent) >= len(NAMES) or int(opponent) == a:
            raise ValueError(f"{path}: rival b no válido: {opponent}")
        else:
            opponent = str(int(opponent))
        n = _integer(data.get("partidas"), f"{path}: partidas", 1)
        score = _number(data.get("puntos_a"), f"{path}: puntos_a")
        if not 0 <= score <= n or not (score * 2).is_integer():
            raise ValueError(f"{path}: puntuación fuera de rango o no múltiplo de 0,5")
        provenance = data.get("procedencia", {})
        if not isinstance(provenance, dict):
            raise ValueError(f"{path}: procedencia debe ser un objeto")
        stable_provenance = {key: provenance[key] for key in (
            "bot_sha256", "arnes_sha256", "godot", "stockfish", "max_medias_jugadas") if key in provenance}
        required_provenance = ["bot_sha256", "arnes_sha256", "godot", "max_medias_jugadas"]
        if opponent.startswith("sf:"):
            required_provenance.append("stockfish")
        missing = []
        for key in required_provenance:
            value = stable_provenance.get(key)
            if value is None or value == "":
                missing.append(key)
                value = None
            provenance_values.setdefault(key, set()).add(json.dumps(value, sort_keys=True))
        if missing:
            provenance_gaps.append({"archivo": str(path), "campos_ausentes": missing, "partidas": n})
        signature = json.dumps(stable_provenance, sort_keys=True)
        group = provenance_groups.setdefault(signature, {"procedencia": stable_provenance, "tandas": 0, "partidas": 0})
        group["tandas"] += 1
        group["partidas"] += n
        for participant, key, effective_key in [(a, "pa", "config_a"), (opponent, "pb", "config_b")]:
            params = data.get(key)
            if params is not None and not isinstance(params, dict):
                raise ValueError(f"{path}: {key} debe ser un objeto")
            if params:
                experimental = True
                if not allow_candidates:
                    raise ValueError(f"{path}: candidato experimental; usar --permitir-candidatos solo en un ajuste aislado")
            if str(participant).startswith("sf:"):
                continue
            level = int(participant)
            if params:
                candidate_levels.add(level)
            effective = _game_config(data.get(effective_key, params or {}), level, f"{path}: {effective_key}")
            if params and effective_key in data and _game_config(params, level, f"{path}: {key}") != effective:
                raise ValueError(f"{path}: {key} y {effective_key} no describen la misma configuración efectiva")
            if effective is None:
                unknown_configs.add(level)
                continue
            if level in configurations and configurations[level] != effective:
                raise ValueError(f"{path}: parámetros incompatibles mezclados para el nivel {level}")
            configurations[level] = effective
        results = data.get("resultados")
        batch_ends = Counter()
        if results is None:
            if require_details:
                raise ValueError(f"{path}: faltan los resultados individuales")
            stats["partidas_sin_detalle"] += n
            stats["partidas_sin_identidad_reproducible"] += n
        else:
            if not isinstance(results, list) or len(results) != n:
                raise ValueError(f"{path}: número de resultados distinto de partidas")
            points, ids = [], set()
            for index, result in enumerate(results):
                if not isinstance(result, dict):
                    raise ValueError(f"{path}: resultado {index} no válido")
                point = _number(result.get("puntos_a"), f"{path}: resultado {index}")
                if point not in (0.0, 0.5, 1.0):
                    raise ValueError(f"{path}: resultado {index} no vale 0, 0,5 o 1")
                game_id = _integer(result.get("partida", index), f"{path}: partida {index}")
                if game_id in ids:
                    raise ValueError(f"{path}: número de partida repetido: {game_id}")
                ids.add(game_id)
                sample_identity = _sample_identity(a, opponent, result)
                if sample_identity is None:
                    stats["partidas_sin_identidad_reproducible"] += 1
                elif sample_identity in seen_samples:
                    raise ValueError(f"{path}: caso de partida duplicado (semillas, apertura y colores)")
                else:
                    seen_samples.add(sample_identity)
                end = result.get("fin")
                if isinstance(end, str) and end in INVALID_ENDS:
                    raise ValueError(f"{path}: partida {game_id} inválida: {end}")
                capped = isinstance(end, str) and end.startswith("límite de ")
                if end is None:
                    if require_details:
                        raise ValueError(f"{path}: falta motivo de final de partida {game_id}")
                    stats["partidas_sin_final_verificado"] += 1
                elif not isinstance(end, str) or (end not in ENDS and not capped):
                    raise ValueError(f"{path}: motivo de final desconocido: {end!r}")
                else:
                    if end != "mate" and point != 0.5:
                        raise ValueError(f"{path}: final de tablas con puntuación decisiva")
                    if end == "mate" and point == 0.5:
                        raise ValueError(f"{path}: mate registrado como tablas")
                    stats["partidas_con_final_verificado"] += 1
                    batch_ends[end] += 1
                    if capped:
                        stats["tablas_por_limite"] += 1
                points.append(point)
            if not math.isclose(sum(points), score, abs_tol=1e-9, rel_tol=0):
                raise ValueError(f"{path}: puntos_a no coincide con los resultados individuales")
            stats["partidas_con_detalle"] += n
        digest = _payload_identity(a, opponent, score, n, results)
        if digest in seen:
            raise ValueError(f"{path}: tanda duplicada; etiqueta y fecha no crean partidas nuevas")
        seen.add(digest)
        endings.update(batch_ends)
        stats["partidas"] += n
        batches.append({"a": a, "b": opponent, "partidas": n, "puntos_a": score,
                        "finales": dict(batch_ends), "archivo": str(path)})
    if not batches:
        raise ValueError("No hay tandas utilizables para el ajuste")
    mixed = {key: [json.loads(value) for value in sorted(values)]
             for key, values in provenance_values.items() if len(values) > 1}
    incomplete_configs = sorted(unknown_configs & configurations.keys())
    if (mixed or incomplete_configs) and not mixed_provenance_reason:
        raise ValueError("Procedencias o configuraciones sin acreditar mezcladas; revisar los niveles reutilizados y usar "
                         "--permitir-procedencias-mixtas MOTIVO solo si la combinación está justificada. "
                         f"Campos: {', '.join(mixed)}; niveles con configuración ausente: {incomplete_configs}")
    validation = {key: stats[key] for key in (
        "partidas", "partidas_con_detalle", "partidas_sin_detalle",
        "partidas_con_final_verificado", "partidas_sin_final_verificado", "tablas_por_limite",
        "partidas_sin_identidad_reproducible")}
    validation.update({"tandas": len(batches), "finales": dict(sorted(endings.items())),
                       "omitidos_sfn": omitted, "experimental": experimental,
                       "procedencias": list(provenance_groups.values()),
                       "procedencia_incompleta": provenance_gaps,
                       "campos_procedencia_mixta": mixed,
                       "motivo_mezcla_procedencias": mixed_provenance_reason,
                       "configuraciones_efectivas": {str(level): config for level, config in sorted(configurations.items())},
                       "niveles_con_configuracion_ausente": sorted(unknown_configs),
                       "alcance": "Coherencia de cantidades, puntuaciones y motivos de final declarados; no reconstruye la secuencia legal de jugadas.",
                       "porcentaje_tablas_por_limite": round(100 * stats["tablas_por_limite"] / stats["partidas"], 3)})
    if experimental:
        validation["parametros_candidatos"] = {str(level): configurations[level] for level in sorted(candidate_levels) if level in configurations}
    return batches, validation


def inverse(matrix):
    """Gauss-Jordan con pivoteo; las matrices son pequeñas (13 × 13)."""
    n = len(matrix)
    scale = max(abs(v) for row in matrix for v in row)
    augmented = [list(row) + [float(i == j) for j in range(n)] for i, row in enumerate(matrix)]
    for column in range(n):
        pivot = max(range(column, n), key=lambda i: abs(augmented[i][column]))
        if abs(augmented[pivot][column]) <= scale * 1e-12:
            raise ValueError("Información singular: niveles sin un anclaje identificable")
        augmented[column], augmented[pivot] = augmented[pivot], augmented[column]
        divisor = augmented[column][column]
        augmented[column] = [v / divisor for v in augmented[column]]
        for row in range(n):
            if row == column:
                continue
            factor = augmented[row][column]
            augmented[row] = [x - factor * y for x, y in zip(augmented[row], augmented[column])]
    return [row[n:] for row in augmented]


def fit(batches, active_order=None):
    # Una sola tabla virtual por pareja, incluso si se intercambian A y B.
    aggregate = {}
    for batch in batches:
        a, b, score, games = batch["a"], batch["b"], batch["puntos_a"], batch["partidas"]
        if not b.startswith("sf:") and int(b) < a:
            a, b, score = int(b), str(a), games - score
        old_score, old_games = aggregate.get((a, b), (0.0, 0))
        aggregate[(a, b)] = old_score + score, old_games + games
    levels = sorted({a for a, _ in aggregate} | {int(b) for _, b in aggregate if not b.startswith("sf:")})
    index = {level: i for i, level in enumerate(levels)}
    # El catálogo visible puede retirar un perfil sin borrar sus partidas ni su función de referencia.
    # Esta selección solo decide qué vecinos se presentan: no modifica el ajuste ni su covarianza.
    if active_order is None:
        active_order = [level for level in ORDER if level in index]
    if not active_order or len(set(active_order)) != len(active_order) or any(level not in index for level in active_order):
        raise ValueError("El catálogo activo debe contener IDs medidos, sin repetir")
    if active_order != [level for level in ORDER if level in active_order]:
        raise ValueError("El catálogo activo debe respetar el orden de dificultad declarado")
    anchored, neighbors = set(), {level: set() for level in levels}
    for a, b in aggregate:
        if b.startswith("sf:"):
            anchored.add(a)
        else:
            neighbors[a].add(int(b))
            neighbors[int(b)].add(a)
    reached, pending = set(anchored), list(anchored)
    while pending:
        for other in neighbors[pending.pop()] - reached:
            reached.add(other)
            pending.append(other)
    if reached != set(levels):
        raise ValueError("Niveles sin conexión a Stockfish: " + ", ".join(map(str, sorted(set(levels) - reached))))

    def evaluate(ratings):
        gradient = [0.0] * len(levels)
        information = [[0.0] * len(levels) for _ in levels]
        loss = 0.0
        for (a, b), (score, games) in aggregate.items():
            ai = index[a]
            bi = None if b.startswith("sf:") else index[int(b)]
            rb = float(b[3:]) if bi is None else ratings[bi]
            z = K * (ratings[ai] - rb)
            e = expected(ratings[ai], rb)
            n, s = games + 1, score + 0.5
            loss += n * (max(z, 0.0) + math.log1p(math.exp(-abs(z)))) - s * z
            g, h = K * (s - n * e), K * K * n * e * (1 - e)
            gradient[ai] += g
            information[ai][ai] += h
            if bi is not None:
                gradient[bi] -= g
                information[bi][bi] += h
                information[ai][bi] -= h
                information[bi][ai] -= h
        return loss, gradient, information

    ratings = [1500.0] * len(levels)
    for iteration in range(100):
        loss, gradient, information = evaluate(ratings)
        covariance = inverse(information)
        step = [sum(v * g for v, g in zip(row, gradient)) for row in covariance]
        maximum = max(map(abs, step))
        if maximum < 1e-6:
            break
        multiplier = min(1.0, 200.0 / maximum)
        while multiplier > 1e-10:
            trial = [r + multiplier * d for r, d in zip(ratings, step)]
            if evaluate(trial)[0] <= loss + 1e-12:
                ratings = trial
                break
            multiplier *= 0.5
        else:
            raise ValueError("El ajuste no converge: no se pueden publicar estimaciones")
    else:
        raise ValueError("El ajuste no converge en 100 iteraciones")
    covariance = inverse(evaluate(ratings)[2])
    output = {"escala": SCALE, "niveles": {}, "emparejamientos": [],
              "metodo": {"margen": "±2 errores típicos de la inversa de la información completa",
                         "tablas_virtuales_por_pareja": 1, "iteraciones": iteration + 1,
                         "anclajes_tratados_como_exactos": True,
                         "limitaciones": "Aproximación local condicional al modelo; no incluye incertidumbre del anclaje, dependencia de aperturas ni sesgo por límite de jugadas."},
              "covarianza": {"orden": levels, "matriz": covariance},
              "orden_activo": list(active_order),
              "niveles_referencia": [level for level in ORDER if level in index and level not in active_order],
              "diferencias_adyacentes": []}
    for level in levels:
        i = index[level]
        se = math.sqrt(covariance[i][i])
        output["niveles"][str(level)] = {"nombre": NAMES[level], "elo": round(ratings[i]),
                                         "margen": round(2 * se), "elo_estimado": ratings[i],
                                         "error_tipico": se,
                                         "intervalo": [ratings[i] - 2 * se, ratings[i] + 2 * se]}
    for (a, b), (score, games) in sorted(aggregate.items()):
        output["emparejamientos"].append({"a": a, "b": b, "puntos_a": score, "partidas": games})
    for lower, upper in zip(active_order, active_order[1:]):
        i, j = index[lower], index[upper]
        difference = ratings[j] - ratings[i]
        variance = covariance[i][i] + covariance[j][j] - 2 * covariance[i][j]
        margin = 2 * math.sqrt(max(0.0, variance))
        output["diferencias_adyacentes"].append({"inferior": lower, "superior": upper,
            "diferencia": difference, "margen": margin,
            "intervalo": [difference - margin, difference + margin],
            "ascenso_resuelto_por_modelo": difference - margin > 0})
    return output


def render_markdown(output):
    lines = ["# Fuerza medida de los niveles del rival", "", output["escala"] + ".", "",
             "Margen: ±2 errores típicos, usando la covarianza completa entre los niveles.",
             output["metodo"]["limitaciones"], "",
             "| Nivel | Elo | Margen (±) |", "|---|---:|---:|"]
    for level in output.get("orden_activo", ORDER):
        if str(level) in output["niveles"]:
            value = output["niveles"][str(level)]
            lines.append(f"| {value['nombre']} | {value['elo']} | {value['margen']} |")
    if output.get("niveles_referencia"):
        lines += ["", "## Perfiles de referencia retirados del catálogo", "",
                  "Sus partidas conservan su ID y participan en el ajuste; no son escalones ofrecidos ni se atribuyen a su sustituto.", "",
                  "| Perfil histórico | ID | Elo | Margen (±) |", "|---|---:|---:|---:|"]
        for level in output["niveles_referencia"]:
            value = output["niveles"][str(level)]
            lines.append(f"| {value['nombre']} | {level} | {value['elo']} | {value['margen']} |")
    lines += ["", "## Diferencias entre vecinos", "",
              "Los intervalos de diferencias usan también la covarianza; no se deducen del solapamiento de los intervalos individuales.", "",
              "| Inferior → Superior | Diferencia Elo | Margen (±) | Ascenso resuelto por el modelo |",
              "|---|---:|---:|---|"]
    for difference in output["diferencias_adyacentes"]:
        names = f"{NAMES[difference['inferior']]} → {NAMES[difference['superior']]}"
        resolved = "Sí" if difference["ascenso_resuelto_por_modelo"] else "No"
        lines.append(f"| {names} | {difference['diferencia']:.1f} | {difference['margen']:.1f} | {resolved} |")
    if "validacion" in output:
        validation = output["validacion"]
        lines += ["", "## Datos utilizados", "",
                  f"{validation['tandas']} tandas y {validation['partidas']} partidas reales; las tablas virtuales no se incluyen en ese total.",
                  f"{validation['partidas_con_final_verificado']} resultados coherentes con el motivo de final registrado; {validation['partidas_sin_detalle']} partidas sin detalle y {validation['partidas_sin_final_verificado']} con motivo de final sin comprobar.",
                  validation["alcance"],
                  f"{validation['tablas_por_limite']} tablas impuestas por el límite de medias jugadas ({validation['porcentaje_tablas_por_limite']:.2f} %). Son resultados truncados y pueden sesgar la fuerza medida."]
        if validation["experimental"]:
            lines += ["", "**Ajuste experimental de candidatos; no representa los parámetros publicados de la app.**"]
        if validation["procedencia_incompleta"]:
            lines += ["", f"{len(validation['procedencia_incompleta'])} tandas no registran toda la procedencia del motor y del arnés; el detalle está en el JSON."]
        if validation["niveles_con_configuracion_ausente"]:
            lines += ["", "No se registró la configuración efectiva en alguna tanda de los niveles: " +
                      ", ".join(map(str, validation["niveles_con_configuracion_ausente"])) + "."]
        if validation["motivo_mezcla_procedencias"]:
            lines += ["", "Justificación explícita para combinar procedencias: " + validation["motivo_mezcla_procedencias"]]
    lines += ["", "## Emparejamientos", "", "| A | B | Puntos de A | Partidas |", "|---|---|---:|---:|"]
    for pair in output["emparejamientos"]:
        b = pair["b"] if pair["b"].startswith("sf:") else NAMES[int(pair["b"])]
        lines.append(f"| {NAMES[pair['a']]} | {b} | {pair['puntos_a']} | {pair['partidas']} |")
    return "\n".join(lines) + "\n"


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("files", nargs="+")
    parser.add_argument("--salida", default="calibracion.json")
    parser.add_argument("--md", default="calibracion.md")
    parser.add_argument("--niveles-activos", metavar="IDS", help="IDs separados por comas en orden de dificultad; solo cambia el catálogo y sus diferencias, no las partidas ajustadas")
    parser.add_argument("--exigir-detalle", action="store_true", help="Rechaza resúmenes sin resultados o motivos de final")
    parser.add_argument("--permitir-candidatos", action="store_true", help="Ajuste experimental aislado; nunca mezcla parámetros del mismo ID")
    parser.add_argument("--permitir-procedencias-mixtas", metavar="MOTIVO", help="Justificación documentada para reutilizar tandas revisadas; no permite parámetros efectivos distintos para el mismo ID")
    args = parser.parse_args()
    try:
        batches, validation = read_batches(args.files, args.exigir_detalle, args.permitir_candidatos,
                                          args.permitir_procedencias_mixtas)
        active_order = [int(value) for value in args.niveles_activos.split(",")] if args.niveles_activos is not None else None
        output = fit(batches, active_order)
    except (ValueError, KeyError, OSError) as exc:
        parser.exit(2, f"ERROR: {exc}\n")
    output["validacion"] = validation
    markdown = render_markdown(output)
    Path(args.salida).write_text(json.dumps(output, ensure_ascii=False, indent=2, allow_nan=False) + "\n", encoding="utf-8")
    Path(args.md).write_text(markdown, encoding="utf-8")
    print(markdown, end="")


if __name__ == "__main__":
    main()
