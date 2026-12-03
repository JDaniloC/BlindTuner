import os
import unittest

import numpy as np
from PIL import Image

from pixelpipe import grid
from pixelpipe.errors import GradeNaoDetectada, ResolucaoInsuficiente
from pixelpipe.io_utils import load_rgb
from tests.support import BG, COARSE, FINE, corpus_file, make_ai_render, synthetic_sprite


def _fade(sprite: np.ndarray, alpha: float) -> np.ndarray:
    """Aproxima as cores do fundo: bg + alpha * (cor - bg)."""
    out = sprite.copy()
    bg = np.array(BG, dtype=np.float64)
    faded = bg + alpha * (sprite[..., :3].astype(np.float64) - bg)
    out[..., :3] = np.rint(faded).astype(np.uint8)
    return out


def _render(sprite=None, **kwargs) -> np.ndarray:
    sprite = synthetic_sprite() if sprite is None else sprite
    return np.asarray(make_ai_render(sprite, **kwargs))


def _wrap(delta: float, period: float) -> float:
    """Diferença de fase no círculo, em [-period/2, period/2)."""
    return (delta + period / 2) % period - period / 2


class DetectWithPriorTest(unittest.TestCase):
    def test_detects_coarse_grid(self):
        res = grid.detect_grid(_render(period=(COARSE, COARSE), phase=(0.0, 5.5)))
        self.assertEqual(res.cls, "grossa")
        self.assertEqual(res.mode, "prior")
        self.assertLess(abs(res.bx - COARSE), 0.01)
        self.assertLess(abs(res.by - COARSE), 0.01)
        self.assertLess(abs(_wrap(res.phase_y - 5.5, res.by)), 0.6)
        self.assertGreaterEqual(res.z_x, 6)
        self.assertGreaterEqual(res.z_y, 6)

    def test_detects_fine_grid(self):
        res = grid.detect_grid(_render(period=(FINE, FINE), phase=(0.0, 3.0)))
        self.assertEqual(res.cls, "fina")
        self.assertLess(abs(res.bx - FINE), 0.01)
        self.assertLess(abs(_wrap(res.phase_y - 3.0, res.by)), 0.6)

    def test_nonsquare_2816_axes_independent(self):
        res = grid.detect_grid(_render(period=(5.8667, 5.7333), size=(2816, 1536)))
        self.assertEqual(res.cls, "fina")
        self.assertLess(abs(res.bx - 5.8667), 0.01)
        self.assertLess(abs(res.by - 5.7333), 0.01)

    def test_result_counts_blocks_with_at_least_40_percent_visible(self):
        res = grid.detect_grid(_render(period=(COARSE, COARSE), phase=(0.0, 5.5)))
        self.assertEqual((res.n_cols, res.n_rows), (240, 135))

    def test_low_contrast_detected_with_prior(self):
        for alpha in (0.1, 0.04):
            for name, period in (("fina", FINE), ("grossa", COARSE)):
                with self.subTest(alpha=alpha, cls=name):
                    sprite = _fade(synthetic_sprite(), alpha)
                    res = grid.detect_grid(_render(sprite, period=(period, period)))
                    self.assertEqual(res.cls, name)

    def test_warns_when_x_phase_is_off_the_prior(self):
        on_prior = grid.detect_grid(_render(period=(FINE, FINE), phase=(0.0, 3.0)))
        self.assertEqual(on_prior.warnings, ())
        off_prior = grid.detect_grid(_render(period=(FINE, FINE), phase=(2.0, 3.0)))
        self.assertEqual(off_prior.cls, "fina")
        self.assertTrue(off_prior.warnings[0].startswith("FASE_X_FORA_DO_PRIOR"))

    def test_region_restricts_the_analysis_window(self):
        rgb = _render(period=(FINE, FINE), phase=(0.0, 3.0))
        # sprite fino: x em [115, 344], y em [57, 573]
        res = grid.detect_grid(rgb, region=(100, 40, 360, 590))
        self.assertEqual(res.cls, "fina")
        self.assertLess(abs(res.bx - FINE), 0.01)

    def test_raises_on_noise(self):
        rng = np.random.default_rng(0)
        noise = np.clip(rng.normal(128, 30, size=(1536, 2752, 3)), 0, 255).astype(np.uint8)
        with self.assertRaises(GradeNaoDetectada) as ctx:
            grid.detect_grid(noise, source="ruido")
        self.assertLess(ctx.exception.details["z_x"], 6)

    def test_raises_resolucao_insuficiente(self):
        rgb = _render(period=(2.8667, 2.8667), size=(1376, 768))
        with self.assertRaises(ResolucaoInsuficiente):
            grid.detect_grid(rgb)


class FreeSearchTest(unittest.TestCase):
    def test_free_search_never_locks_on_jpeg_block(self):
        rgb = _render(_fade(synthetic_sprite(), 0.1), period=(7.3, 7.3))
        try:
            res = grid.detect_grid(rgb, classes=[])
        except GradeNaoDetectada:
            return
        for jpeg_period in (4.0, 8.0):
            self.assertGreater(abs(res.bx / jpeg_period - 1), 0.02)
            self.assertGreater(abs(res.by / jpeg_period - 1), 0.02)

    def test_free_search_finds_unknown_period_on_isolated_sprite(self):
        res = grid.detect_grid(_render(period=(7.3, 7.3)), classes=[])
        self.assertEqual(res.mode, "free")
        self.assertIsNone(res.cls)
        self.assertLess(abs(res.bx - 7.3), 0.05)
        self.assertLess(abs(res.by - 7.3), 0.05)

    def test_free_search_does_not_accept_pure_noise(self):
        rng = np.random.default_rng(1)
        noise = np.clip(rng.normal(128, 30, size=(768, 1024, 3)), 0, 255).astype(np.uint8)
        with self.assertRaises(GradeNaoDetectada):
            grid.detect_grid(noise, classes=[])

    def test_free_search_accepts_confirmed_square_grid_with_asymmetric_z(self):
        # Sprite pequeno/assimétrico onde min(z) < Z_FREE (10), mas grade quadrada nítida (edge >= 1.35)
        wide = _fade(synthetic_sprite(12, 90, seed=9), 0.12)
        rgb = _render(wide, period=(7.3, 7.3), noise_sigma=2.0)
        res = grid.detect_grid(rgb, classes=[], region=(80, 30, 820, 200))
        self.assertEqual(res.mode, "free")
        self.assertIsNone(res.cls)
        self.assertLess(min(res.z_x, res.z_y), grid.Z_FREE)
        self.assertTrue(res.warnings and res.warnings[0].startswith("Z_BAIXO"))
        self.assertLess(abs(res.bx - 7.3), 0.1)
        self.assertLess(abs(res.by - 7.3), 0.1)

    def test_free_search_rejects_nonsquare_grid_below_z10(self):
        wide = _fade(synthetic_sprite(12, 90, seed=9), 0.12)
        rgb = _render(wide, period=(7.3, 8.2), noise_sigma=2.0)
        with self.assertRaises(GradeNaoDetectada):
            grid.detect_grid(rgb, classes=[], region=(80, 30, 820, 200))


class LocalFallbackTest(unittest.TestCase):
    def test_local_fallback_recovers_object_with_other_period(self):
        # cena global em 5,7333 (retalho pequeno, à esquerda) com um objeto grande em 5,15
        patch = np.asarray(make_ai_render(synthetic_sprite(20, 60, seed=5), period=(FINE, FINE), origin=(10, 10)))
        obj_sprite = synthetic_sprite(80, 90, seed=6)
        obj = np.asarray(make_ai_render(obj_sprite, period=(5.15, 5.15), origin=(150, 20)))
        scene = patch.copy()
        scene[:, 500:] = obj[:, 500:]
        with self.assertRaises(GradeNaoDetectada):
            grid.detect_grid(scene)
        res = grid.detect_grid_local(scene, (750, 90, 1210, 600))
        self.assertEqual(res.mode, "local")
        self.assertIsNone(res.cls)
        self.assertLess(abs(res.bx - 5.15), 0.05)
        self.assertLess(abs(res.by - 5.15), 0.05)

    def test_local_phase_is_in_image_coordinates(self):
        obj = _render(period=(5.15, 5.15), phase=(1.0, 2.0), origin=(150, 20))
        res = grid.detect_grid_local(obj, (750, 90, 1210, 600))
        self.assertLess(abs(_wrap(res.phase_x - 1.0, res.bx)), 0.6)
        self.assertLess(abs(_wrap(res.phase_y - 2.0, res.by)), 0.6)


class LoadClassesTest(unittest.TestCase):
    def test_default_classes(self):
        classes = grid.load_grid_classes()
        self.assertEqual([(c.name, c.cells_x) for c in classes], [("grossa", 240), ("fina", 480)])
        self.assertAlmostEqual(classes[0].period_y, 11.4667)
        self.assertAlmostEqual(classes[1].period_y, 5.7333)

    def test_block_lattice_keeps_blocks_at_least_40_percent_visible(self):
        starts, ends = grid.block_lattice(100.0, 10.0, 4.2)
        # [-5.8, 4.2) tem 42% visivel (entra); o ultimo, [94.2, 104.2), tem 58% (entra)
        self.assertEqual(len(starts), 11)
        self.assertAlmostEqual(float(starts[0]), -5.8)
        self.assertAlmostEqual(float(ends[-1]), 104.2)
        starts, _ = grid.block_lattice(100.0, 10.0, 3.0)  # [-7, 3) so tem 30%
        self.assertAlmostEqual(float(starts[0]), 3.0)


class CorpusGridTest(unittest.TestCase):
    def test_corpus_outliers_raise(self):
        for rel in ("images/01_01_c.jpg", "images/01_01_e.jpg", "reference/blindtuner_style_ref.jpg"):
            with self.subTest(rel=rel):
                rgb = load_rgb(corpus_file(rel))
                with self.assertRaises(GradeNaoDetectada):
                    grid.detect_grid(rgb, source=rel)

    def test_corpus_known_classes(self):
        for rel, cls in (
            ("character_sheets/arthur.jpg", "grossa"),
            ("images/01_01_a.jpg", "fina"),
            ("images/03_03_c.jpg", "fina"),
        ):
            with self.subTest(rel=rel):
                res = grid.detect_grid(load_rgb(corpus_file(rel)), source=rel)
                self.assertEqual(res.cls, cls)
                self.assertEqual(res.mode, "prior")

    def test_corpus_local_fallback_recovers_arthur_in_01_01_e(self):
        rel = "images/01_01_e.jpg"
        rgb = load_rgb(corpus_file(rel))
        arthur = (900, 375, 1080, 856)  # x0, y0, x1, y1 do Arthur nesta imagem
        res = grid.detect_grid_local(rgb, arthur, source=rel)
        self.assertEqual(res.mode, "local")
        self.assertLess(abs(res.bx - 5.15), 0.1)
        with self.assertRaises(GradeNaoDetectada):
            grid.detect_grid(rgb, source=rel)

    @unittest.skipUnless(os.environ.get("PIXELPIPE_SLOW") == "1", "varredura lenta: PIXELPIPE_SLOW=1")
    def test_corpus_sweep(self):
        root = corpus_file("character_sheets/arthur.jpg").parents[1]
        files = sorted(
            p for folder in ("character_sheets", "images", "reference") for p in (root / folder).glob("*.jpg")
        )
        rejected = []
        for path in files:
            try:
                grid.detect_grid(load_rgb(path), source=path.name)
            except GradeNaoDetectada:
                rejected.append(path.name)
        self.assertEqual(len(files), 88)
        self.assertGreaterEqual(len(files) - len(rejected), 85, rejected)
        self.assertEqual(len(rejected), 3, rejected)


if __name__ == "__main__":
    unittest.main()
