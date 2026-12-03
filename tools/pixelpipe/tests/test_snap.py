import unittest

import numpy as np

from pixelpipe import grid
from pixelpipe.grid import GridResult, block_lattice
from pixelpipe.io_utils import load_rgb
from pixelpipe.snap import snap_to_grid
from tests.support import BG, COARSE, FINE, corpus_file, make_ai_render, synthetic_sprite


def _manual_grid(cls, bx, by, phase_x, phase_y, n_cols, n_rows) -> GridResult:
    return GridResult(cls, "prior", bx, by, phase_x, phase_y, 20.0, 20.0, n_cols, n_rows)


def _match_fraction(img, res, sprite, *, period, phase, origin, tol) -> float:
    """Fração dos blocos do sprite que o snap reproduz (cada canal a até `tol`)."""
    out = snap_to_grid(np.asarray(img), res)
    height, width = np.asarray(img).shape[:2]
    sprite_h, sprite_w = sprite.shape[:2]

    def locate(length, b, ph, true_period, true_phase, true_origin, count):
        starts, ends = block_lattice(length, b, ph)
        centers = (starts + ends) / 2
        truth = true_phase + (true_origin + np.arange(count) + 0.5) * true_period
        return np.abs(centers[:, None] - truth[None, :]).argmin(axis=0)

    cols = locate(width, res.bx, res.phase_x, period[0], phase[0], origin[0], sprite_w)
    rows = locate(height, res.by, res.phase_y, period[1], phase[1], origin[1], sprite_h)
    got = out[rows][:, cols].astype(np.int16)
    expected = np.where(sprite[..., 3:4] > 0, sprite[..., :3], np.array(BG, dtype=np.uint8)).astype(np.int16)
    return float((np.abs(got - expected).max(axis=-1) <= tol).mean())


class SnapRecoveryTest(unittest.TestCase):
    def test_snap_recovers_sprite_without_noise(self):
        sprite = synthetic_sprite()
        kwargs = dict(period=(FINE, FINE), phase=(0.0, 0.0), origin=(20, 10))
        img = make_ai_render(sprite, jpeg_quality=None, noise_sigma=0.0, **kwargs)
        res = grid.detect_grid(np.asarray(img))
        self.assertGreaterEqual(_match_fraction(img, res, sprite, tol=0, **kwargs), 0.99)

    def test_snap_recovers_sprite_with_jpeg_and_noise(self):
        sprite = synthetic_sprite()
        for name, period in (("fina", FINE), ("grossa", COARSE)):
            with self.subTest(cls=name):
                kwargs = dict(period=(period, period), phase=(0.0, 0.0), origin=(20, 10))
                img = make_ai_render(sprite, jpeg_quality=95, noise_sigma=1.5, **kwargs)
                res = grid.detect_grid(np.asarray(img))
                self.assertEqual(res.cls, name)
                self.assertGreaterEqual(_match_fraction(img, res, sprite, tol=10, **kwargs), 0.95)

    def test_snap_nonsquare_blocks(self):
        sprite = synthetic_sprite()
        kwargs = dict(period=(5.8667, 5.7333), phase=(0.0, 0.0), origin=(20, 10))
        img = make_ai_render(sprite, size=(2816, 1536), **kwargs)
        res = grid.detect_grid(np.asarray(img))
        self.assertGreaterEqual(_match_fraction(img, res, sprite, tol=10, **kwargs), 0.95)


class SnapShapeTest(unittest.TestCase):
    def test_snap_output_shapes(self):
        for cls, period, phase_y, shape in (
            ("grossa", COARSE, 5.5, (135, 240, 3)),
            ("fina", FINE, 0.0, (268, 480, 3)),
        ):
            with self.subTest(cls=cls):
                res = _manual_grid(cls, 2752 / 240 if cls == "grossa" else 2752 / 480, period, 0.0, phase_y, shape[1], shape[0])
                out = snap_to_grid(np.zeros((1536, 2752, 3), dtype=np.uint8), res)
                self.assertEqual(out.shape, shape)
                self.assertEqual(out.dtype, np.uint8)

    def test_snap_keeps_edge_blocks_with_at_least_40_percent_visible(self):
        rgb = np.zeros((100, 100, 3), dtype=np.uint8)
        res = _manual_grid("fina", 10.0, 10.0, 6.0, 6.0, 11, 11)
        # [-4, 6) tem 60% visível, ..., [96, 106) tem 40% => 11 blocos por eixo
        self.assertEqual(snap_to_grid(rgb, res).shape, (11, 11, 3))
        res = _manual_grid("fina", 10.0, 10.0, 3.5, 6.0, 10, 11)
        self.assertEqual(snap_to_grid(rgb, res).shape[1], 10)  # [-6.5, 3.5) 35% cai fora

    def test_snap_samples_core_not_edges(self):
        rng = np.random.default_rng(0)
        colors = rng.integers(0, 256, size=(10, 10, 3), dtype=np.uint8)
        rgb = np.repeat(np.repeat(colors, 10, axis=0), 10, axis=1)
        ring = rgb.copy()
        for k in range(0, 100, 10):  # anel de 1 px de outra cor em cada borda de bloco
            for edge in (k, k + 9):
                ring[edge, :] = (255, 0, 255)
                ring[:, edge] = (255, 0, 255)
        res = _manual_grid("fina", 10.0, 10.0, 0.0, 0.0, 10, 10)
        np.testing.assert_array_equal(snap_to_grid(ring, res), colors)

    def test_snap_uses_density_mode_not_the_mean(self):
        rgb = np.full((20, 20, 3), 200, dtype=np.uint8)
        rgb[8:12, 8:12] = (0, 0, 0)  # minoria no centro do bloco
        res = _manual_grid("fina", 20.0, 20.0, 0.0, 0.0, 1, 1)
        out = snap_to_grid(rgb, res)
        self.assertEqual(out.shape, (1, 1, 3))
        # K=4 amostras no miolo [5, 15): posições 6, 8, 11, 13 -> 4 de 16 escuras
        np.testing.assert_array_equal(out[0, 0], (200, 200, 200))


class CorpusSnapTest(unittest.TestCase):
    def test_corpus_arthur_snap_reduces_colors(self):
        rgb = load_rgb(corpus_file("character_sheets/arthur.jpg"))
        res = grid.detect_grid(rgb, source="arthur.jpg")
        out = snap_to_grid(rgb, res)
        self.assertEqual(out.shape[1], 240)
        packed = out.reshape(-1, 3).astype(np.uint32)
        unique = np.unique((packed[:, 0] << 16) | (packed[:, 1] << 8) | packed[:, 2])
        self.assertLess(len(unique), 3000)


if __name__ == "__main__":
    unittest.main()
