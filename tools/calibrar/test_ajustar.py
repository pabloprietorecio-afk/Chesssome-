"""Contrastes analíticos y controles de datos del ajuste de calibración.

Ejecutar: python3 -m unittest discover -s tools/calibrar -p 'test_*.py'
"""
import copy
import json
import math
from pathlib import Path
import tempfile
import unittest

import ajustar


def batch(a, b, points, games):
    return {"a": a, "b": str(b), "puntos_a": points, "partidas": games}


class FitTests(unittest.TestCase):
    def test_single_anchor_has_closed_form_estimate_and_variance(self):
        result = ajustar.fit([batch(10, "sf:1320", 20, 80)])
        p = 20.5 / 81  # La única regularización declarada: una tabla virtual.
        expected_rating = 1320 + 400 * math.log10(p / (1 - p))
        expected_variance = 1 / (ajustar.K**2 * 81 * p * (1 - p))
        self.assertAlmostEqual(result["niveles"]["10"]["elo_estimado"], expected_rating, places=5)
        self.assertAlmostEqual(result["covarianza"]["matriz"][0][0], expected_variance, places=5)

    def test_chain_propagates_anchor_uncertainty_but_gap_cancels_it(self):
        # R10 -- R11 -- anclaje; ambos enfrentamientos acaban exactamente 50 %.
        # I=w[[1,-1],[-1,2]], I^-1=(1/w)[[2,1],[1,1]].
        result = ajustar.fit([batch(10, 11, 50, 100), batch(11, "sf:1500", 50, 100)])
        variance = 1 / (ajustar.K**2 * 101 * 0.25)
        cov = result["covarianza"]["matriz"]
        self.assertAlmostEqual(cov[0][0], 2 * variance, places=5)
        self.assertAlmostEqual(cov[1][1], variance, places=5)
        self.assertAlmostEqual(cov[0][1], variance, places=5)
        gap = result["diferencias_adyacentes"][0]
        self.assertAlmostEqual(gap["margen"], 2 * math.sqrt(variance), places=5)
        self.assertFalse(gap["ascenso_resuelto_por_modelo"])

    def test_reversing_batch_order_does_not_add_an_extra_prior(self):
        whole = ajustar.fit([batch(10, 11, 30, 80), batch(11, "sf:1320", 30, 80)])
        split = ajustar.fit([batch(10, 11, 15, 40), batch(11, 10, 25, 40),
                             batch(11, "sf:1320", 30, 80)])
        self.assertEqual(whole["niveles"], split["niveles"])
        self.assertEqual(whole["emparejamientos"], split["emparejamientos"])

    def test_disconnected_levels_are_not_silently_assigned_1500(self):
        with self.assertRaisesRegex(ValueError, "sin conexión"):
            ajustar.fit([batch(10, "sf:1320", 10, 20), batch(0, 1, 10, 20)])

    def test_perfect_score_remains_finite_and_is_not_clamped(self):
        result = ajustar.fit([batch(10, "sf:1320", 100, 100)])
        rating = result["niveles"]["10"]["elo_estimado"]
        self.assertTrue(math.isfinite(rating))
        self.assertAlmostEqual(rating, 1320 + 400 * math.log10(100.5 / 0.5), places=4)

    def test_invalid_nonmonotonic_evidence_is_not_forced_upward(self):
        result = ajustar.fit([batch(10, 11, 75, 100), batch(11, "sf:1320", 50, 100)])
        gap = result["diferencias_adyacentes"][0]
        self.assertLess(gap["intervalo"][1], 0)
        self.assertFalse(gap["ascenso_resuelto_por_modelo"])

    def test_missing_retired_profile_still_reports_the_new_adjacent_gap(self):
        result = ajustar.fit([batch(9, 10, 25, 100), batch(10, "sf:1320", 50, 100)])
        self.assertEqual(result["orden_activo"], [9, 10])
        gap = result["diferencias_adyacentes"][0]
        self.assertEqual((gap["inferior"], gap["superior"]), (9, 10))
        self.assertGreater(gap["diferencia"], 0)

    def test_retired_reference_keeps_its_data_without_becoming_an_active_level(self):
        batches = [batch(9, 1, 25, 100), batch(1, 10, 50, 100), batch(10, "sf:1320", 50, 100)]
        original = ajustar.fit(batches)
        active = ajustar.fit(batches, [9, 10])
        for key in ("niveles", "covarianza", "emparejamientos"):
            self.assertEqual(original[key], active[key])
        self.assertEqual(active["niveles_referencia"], [1])
        gap = active["diferencias_adyacentes"][0]
        self.assertEqual((gap["inferior"], gap["superior"]), (9, 10))
        cov = active["covarianza"]["matriz"]
        order = active["covarianza"]["orden"]
        i, j = order.index(9), order.index(10)
        self.assertAlmostEqual(gap["margen"], 2 * math.sqrt(cov[i][i] + cov[j][j] - 2 * cov[i][j]))
        self.assertIn("Perfiles de referencia retirados", ajustar.render_markdown(active))
        for invalid in ([9, 9], [9, 11], [10, 9], []):
            with self.subTest(invalid=invalid), self.assertRaises(ValueError):
                ajustar.fit(batches, invalid)


class ValidationTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        self.root = Path(self.temp.name)
        self.example = batch(10, "sf:1320", 1.5, 2)
        self.example["resultados"] = [
            {"partida": 0, "puntos_a": 1.0, "fin": "mate"},
            {"partida": 1, "puntos_a": 0.5, "fin": "límite de 160 jugadas"},
        ]

    def write(self, data, name="tanda.json"):
        path = self.root / name
        path.write_text(json.dumps(data), encoding="utf-8")
        return path

    def test_counts_only_real_games_and_flags_censored_draws(self):
        batches, validation = ajustar.read_batches([self.write(self.example)], require_details=True)
        self.assertEqual(validation["partidas"], 2)
        self.assertEqual(validation["partidas_con_final_verificado"], 2)
        self.assertEqual(validation["tablas_por_limite"], 1)
        self.assertEqual(validation["porcentaje_tablas_por_limite"], 50.0)
        self.assertEqual(ajustar.fit(batches)["emparejamientos"][0]["partidas"], 2)

    def test_rejects_bad_totals_counts_scores_and_runtime_failures(self):
        for field, value in [("partidas", 3), ("puntos_a", 1.0), ("puntos_a", float("nan"))]:
            data = copy.deepcopy(self.example)
            data[field] = value
            with self.subTest(field=field, value=value), self.assertRaises(ValueError):
                ajustar.read_batches([self.write(data)])
        for ending in ["jugada no válida", "tiempo de Stockfish", "unknown", ["mate"]]:
            data = copy.deepcopy(self.example)
            data["resultados"][0]["fin"] = ending
            with self.subTest(ending=ending), self.assertRaises(ValueError):
                ajustar.read_batches([self.write(data)])

    def test_rejects_a_checkmate_recorded_as_a_draw(self):
        data = copy.deepcopy(self.example)
        data["resultados"][1]["fin"] = "mate"
        with self.assertRaisesRegex(ValueError, "mate registrado"):
            ajustar.read_batches([self.write(data)])

    def test_explicit_harness_failure_is_rejected_even_with_plausible_totals(self):
        self.example["validas"] = False
        with self.assertRaisesRegex(ValueError, "no declara"):
            ajustar.read_batches([self.write(self.example)])

    def test_rejects_duplicate_batches_and_duplicate_game_numbers(self):
        paths = [self.write(self.example, name) for name in ("one.json", "copy.json")]
        with self.assertRaisesRegex(ValueError, "duplicada"):
            ajustar.read_batches(paths)
        self.example["resultados"][1]["partida"] = 0
        with self.assertRaisesRegex(ValueError, "repetido"):
            ajustar.read_batches([self.write(self.example)])

    def test_legacy_aggregate_is_explicitly_unverified_and_strict_mode_rejects(self):
        path = self.write(batch(10, "sf:1320", 10, 20))
        _, validation = ajustar.read_batches([path])
        self.assertEqual(validation["partidas_sin_detalle"], 20)
        self.assertEqual(validation["partidas_con_final_verificado"], 0)
        with self.assertRaisesRegex(ValueError, "faltan"):
            ajustar.read_batches([path], require_details=True)

    def test_legacy_missing_endings_are_counted_but_not_certified(self):
        del self.example["resultados"][0]["fin"]
        path = self.write(self.example)
        _, validation = ajustar.read_batches([path])
        self.assertEqual(validation["partidas_sin_final_verificado"], 1)
        self.assertEqual(validation["partidas_con_final_verificado"], 1)
        with self.assertRaisesRegex(ValueError, "motivo"):
            ajustar.read_batches([path], require_details=True)

    def test_candidate_requires_opt_in_and_cannot_mix_with_live_same_id(self):
        self.example["pa"] = {"depth": 1, "noise": 90, "random": 0, "think": 1.5,
                              "blunder": 50, "material_guard": 120}
        candidate = self.write(self.example, "candidate.json")
        with self.assertRaisesRegex(ValueError, "candidato experimental"):
            ajustar.read_batches([candidate])
        _, validation = ajustar.read_batches([candidate], allow_candidates=True)
        self.assertTrue(validation["experimental"])
        live = self.write(batch(10, 11, 10, 20), "live.json")
        with self.assertRaisesRegex(ValueError, "configuraciones sin acreditar"):
            ajustar.read_batches([candidate, live], allow_candidates=True)

    def effective(self, data, noise=30, bot="bot-original", stockfish="Stockfish 17.1", seed_base=1):
        data = copy.deepcopy(data)
        data["config_a"] = {"depth": 1, "noise": noise, "random": 0, "think": 1.5,
                            "blunder": 50, "material_guard": 120, "elo": 1306}
        data["procedencia"] = {"bot_sha256": bot, "arnes_sha256": "harness-one", "godot": "4.7.2",
                              "stockfish": stockfish, "max_medias_jugadas": 160,
                              "fecha_utc": "2026-12-09T01:00:00"}
        for i, result in enumerate(data.get("resultados", [])):
            result.update({"semilla_a": seed_base * 1000 + i, "semilla_b": seed_base * 1000 + i + 500,
                           "a_blancas": i % 2 == 0, "apertura": "e2e4 e7e5"})
        return data

    def test_normal_effective_configs_cannot_be_mixed_even_with_provenance_override(self):
        first = self.write(self.effective(self.example), "first.json")
        second = self.write(self.effective(self.example, noise=90, seed_base=2), "second.json")
        with self.assertRaisesRegex(ValueError, "parámetros incompatibles"):
            ajustar.read_batches([first, second], mixed_provenance_reason="Cambió solo la fecha de ejecución")

    def test_config_b_is_validated_and_elo_metadata_does_not_change_gameplay(self):
        first = self.effective(self.example)
        first["b"] = "11"
        first["config_b"] = dict(first["config_a"], depth=2)
        second = self.effective(first, seed_base=2)
        second["config_a"]["elo"] = 1250
        paths = [self.write(first, "first.json"), self.write(second, "second.json")]
        ajustar.read_batches(paths)  # Recalibrar el Elo no modifica la identidad del rival.
        second["config_b"]["noise"] = 0
        with self.assertRaisesRegex(ValueError, "nivel 11"):
            ajustar.read_batches([paths[0], self.write(second, "second.json")])

    def test_new_engine_or_stockfish_versions_need_a_documented_mix_reason(self):
        first = self.write(self.effective(self.example), "first.json")
        for change in ({"bot": "bot-table-only-change"}, {"stockfish": "Stockfish 18"}):
            second = self.write(self.effective(self.example, seed_base=2, **change), "second.json")
            with self.subTest(change=change), self.assertRaisesRegex(ValueError, "Procedencias"):
                ajustar.read_batches([first, second])
            _, validation = ajustar.read_batches([first, second], mixed_provenance_reason="Código de juego revisado; solo cambió una tabla de otros niveles")
            self.assertTrue(validation["campos_procedencia_mixta"])
            self.assertIn("revisado", validation["motivo_mezcla_procedencias"])

    def test_legacy_provenance_gap_is_reported_and_cannot_silently_mix_with_new(self):
        legacy = self.write(self.example, "legacy.json")
        new = self.write(self.effective(self.example, seed_base=2), "new.json")
        _, old_validation = ajustar.read_batches([legacy])
        self.assertEqual(len(old_validation["procedencia_incompleta"]), 1)
        with self.assertRaisesRegex(ValueError, "Procedencias"):
            ajustar.read_batches([legacy, new])
        _, mixed = ajustar.read_batches([legacy, new], mixed_provenance_reason="Parámetros antiguos contrastados con el commit que generó el artefacto")
        self.assertEqual(mixed["niveles_con_configuracion_ausente"], [10])

    def test_relabeling_or_redating_a_seeded_case_does_not_make_new_evidence(self):
        original = self.effective(self.example)
        copy_batch = copy.deepcopy(original)
        copy_batch["etiqueta"] = "a-new-name"
        copy_batch["procedencia"]["fecha_utc"] = "2026-12-10T01:00:00"
        # Incluso cambiar el resultado no permite contar de nuevo el mismo caso.
        copy_batch["resultados"][0]["puntos_a"] = 0
        copy_batch["puntos_a"] = 0.5
        with self.assertRaisesRegex(ValueError, "caso de partida duplicado"):
            ajustar.read_batches([self.write(original, "first.json"), self.write(copy_batch, "copy.json")])

    def test_legacy_payload_duplicate_ignores_labels_dates_and_game_numbers(self):
        original = copy.deepcopy(self.example)
        relabeled = copy.deepcopy(original)
        relabeled["etiqueta"] = "changed"
        relabeled["procedencia"] = {"fecha_utc": "2026-12-10"}
        for result in relabeled["resultados"]:
            result["partida"] += 100
        with self.assertRaisesRegex(ValueError, "tanda duplicada"):
            ajustar.read_batches([self.write(original, "first.json"), self.write(relabeled, "copy.json")])


if __name__ == "__main__":
    unittest.main()
