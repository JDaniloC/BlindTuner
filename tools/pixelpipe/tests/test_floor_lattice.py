import unittest

import numpy as np
from PIL import Image

from pixelpipe.floor import Lattice, diamond_mask, fit_lattice, sample_tile
from pixelpipe.grid import detect_grid
from pixelpipe.io_utils import load_rgb
from pixelpipe.snap import snap_to_grid
from tests.support import REPO_ROOT, corpus_file

TOP = (239.4, 59.3)
U = (32.25, 18.2)  # passo do ladrilho 64,5 x 36,4
V = (-32.25, 18.2)
BG = (34, 33, 41)
GROOVE = (25, 16, 10)
TONES = [(150, 100, 62), (125, 84, 52), (100, 66, 40)]
LABELED = {(3, 3): (190, 140, 95)}  # cor própria, fora dos 3 tons
LEGACY_TILE = REPO_ROOT / "godot" / "assets" / "sprites" / "tilemap" / "floor_wood_oak_b.png"


def _scene(seed: int = 0, labeled=LABELED) -> np.ndarray:
    """Piso sintético 5x5 em coordenadas nativas (268x480): frestas escuras de 4 px, madeira em 3 tons."""
    rng = np.random.default_rng(seed)
    yy, xx = np.mgrid[0:268, 0:480].astype(float)
    inv = np.linalg.inv(np.array([[U[0], V[0]], [U[1], V[1]]]))
    a = inv[0, 0] * (xx - TOP[0]) + inv[0, 1] * (yy - TOP[1])
    b = inv[1, 0] * (xx - TOP[0]) + inv[1, 1] * (yy - TOP[1])
    inside = (a >= 0) & (a < 5) & (b >= 0) & (b < 5)
    row, col = np.clip(a.astype(int), 0, 4), np.clip(b.astype(int), 0, 4)  # a anda ao longo de u (linha), b ao longo de v
    tone = rng.integers(0, 3, size=(5, 5))
    colors = np.array(TONES, dtype=np.uint8)[tone]
    for (r, c), color in labeled.items():
        colors[r, c] = color
    groove = inside & (
        (np.abs(a - np.rint(a)) / np.linalg.norm(inv[0]) < 2.0) | (np.abs(b - np.rint(b)) / np.linalg.norm(inv[1]) < 2.0)
    )
    img = np.empty((268, 480, 3), dtype=np.uint8)
    img[:] = BG
    img[inside] = colors[row, col][inside]
    img[groove] = GROOVE
    grain = rng.integers(-6, 7, size=(268, 480, 1))
    img[inside & ~groove] = np.clip(img[inside & ~groove].astype(int) + grain[inside & ~groove], 0, 255)
    return img


def _native_corpus(name: str) -> np.ndarray:
    path = corpus_file(f"images/{name}.jpg")
    rgb = load_rgb(path)
    return snap_to_grid(rgb, detect_grid(rgb, source=path.name))


class LatticeTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.scene = _scene()
        cls.lat = fit_lattice(cls.scene)

    def test_fit_lattice_recovers_known_geometry(self):
        lat = self.lat
        self.assertEqual(lat.n, 5)
        self.assertLess(abs(lat.top[0] - TOP[0]), 1.0)
        self.assertLess(abs(lat.top[1] - TOP[1]), 1.0)
        for got, want in ((lat.u, U), (lat.v, V)):
            self.assertLess(abs(got[0] - want[0]), 0.3)
            self.assertLess(abs(got[1] - want[1]), 0.3)

    def test_diamond_mask_matches_legacy_tile_alpha(self):
        with Image.open(LEGACY_TILE) as img:
            alpha = np.array(img.convert("RGBA"))[..., 3]
        mask = diamond_mask()
        self.assertEqual(mask.shape, (32, 64))
        self.assertEqual(int(mask.sum()), 1024)
        # o PNG legado tem 4 pixels a mais, soltos fora do losango perfeito (2 em cada ponta de uma diagonal)
        extra = np.argwhere((alpha > 0) & ~mask)
        self.assertEqual(extra.tolist(), [[7, 14], [7, 15], [24, 48], [24, 49]])
        self.assertTrue(((alpha > 0) | ~mask).all())  # e nenhum pixel do losango falta nele

    def test_sample_tile_shape_and_mask(self):
        rgb, mask = sample_tile(self.scene, self.lat, 2, 2)
        self.assertEqual(rgb.shape, (32, 64, 3))
        self.assertEqual(rgb.dtype, np.uint8)
        self.assertEqual(int(mask.sum()), 1024)
        np.testing.assert_array_equal(mask, diamond_mask())
        self.assertFalse(rgb[~mask].any())

    def test_sample_tile_outside_image_loses_mask(self):
        _, mask = sample_tile(self.scene, self.lat, 40, 40)
        self.assertEqual(int(mask.sum()), 0)

    def test_sample_tile_matches_labeled_tile_colors(self):
        rgb, mask = sample_tile(self.scene, self.lat, 3, 3)
        dominant = np.median(rgb[mask], axis=0)
        self.assertLessEqual(np.abs(dominant - np.array(LABELED[(3, 3)])).max(), 4)

    def test_lattice_reusable_for_same_camera(self):
        blue = (60, 110, 170)
        other = _scene(seed=7, labeled={(3, 3): blue})  # outros tons e grão, mesma câmera e fase
        a, _ = sample_tile(self.scene, self.lat, 3, 3)
        b, mask = sample_tile(other, self.lat, 3, 3)  # sem refitar
        self.assertGreater(np.abs(a.astype(int) - b.astype(int))[mask].mean(), 10)
        self.assertLessEqual(np.abs(np.median(b[mask], axis=0) - np.array(blue)).max(), 4)

    def test_lattice_center_is_tile_midpoint(self):
        lat = Lattice(top=(100.0, 10.0), u=(30.0, 15.0), v=(-30.0, 15.0), n=5)
        self.assertEqual(lat.center(0, 0), (100.0, 25.0))
        self.assertEqual(lat.center(1, 2), (100.0 + 1.5 * 30 - 2.5 * 30, 10.0 + 4 * 15.0))

    def test_fit_lattice_without_grooves_raises(self):
        flat = np.full((268, 480, 3), BG, dtype=np.uint8)
        flat[40:230, 60:420] = (120, 80, 50)
        with self.assertRaises(Exception) as err:
            fit_lattice(flat)
        self.assertIn("GRADE_NAO_DETECTADA", str(err.exception))


class CorpusLatticeTests(unittest.TestCase):
    def test_corpus_lattice_01_01_a(self):
        lat = fit_lattice(_native_corpus("01_01_a"))
        slope = lat.u[1] / lat.u[0]
        self.assertAlmostEqual(slope, 0.574, delta=0.01)
        self.assertAlmostEqual(lat.u[0] - lat.v[0], 64.5, delta=0.5)
        self.assertAlmostEqual(lat.u[1] + lat.v[1], 36.4, delta=0.6)


if __name__ == "__main__":
    unittest.main()
