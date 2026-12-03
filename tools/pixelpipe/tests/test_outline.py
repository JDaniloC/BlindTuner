import unittest

import numpy as np
from scipy import ndimage as ndi

from pixelpipe.outline import add_outline, defringe, drop_orphans
from pixelpipe.resample import block_mode_resample

OUTLINE = 0
OUTLINE_RGB = (26, 18, 12)
BROWN = (96, 64, 40)
BRIGHT = (235, 230, 220)


class AddOutlineTests(unittest.TestCase):
    def test_add_outline_one_pixel_inside_silhouette(self):
        idx = np.full((12, 14), 5, dtype=np.uint8)
        alpha = np.zeros((12, 14), dtype=bool)
        alpha[2:10, 3:12] = True
        alpha[5, 12] = True  # saliência de 1 px
        out_idx, out_alpha = add_outline(idx, alpha, OUTLINE)
        np.testing.assert_array_equal(out_alpha, alpha)
        edge = alpha & ~ndi.binary_erosion(alpha, border_value=0)
        self.assertTrue((out_idx[edge] == OUTLINE).all())
        interior = alpha & ~edge
        self.assertTrue((out_idx[interior] == 5).all())
        self.assertEqual(int(out_idx[~alpha].max()), 5)  # fora da silhueta nada muda
        self.assertEqual(int(idx[3, 4]), 5)  # entrada intacta

    def test_silhouette_touching_array_border_gets_outline(self):
        idx = np.full((4, 4), 5, dtype=np.uint8)
        alpha = np.ones((4, 4), dtype=bool)
        out_idx, _ = add_outline(idx, alpha, OUTLINE)
        self.assertTrue((out_idx[0] == OUTLINE).all() and (out_idx[:, -1] == OUTLINE).all())
        self.assertTrue((out_idx[1:3, 1:3] == 5).all())


class DefringeTests(unittest.TestCase):
    def _sprite(self):
        rgb = np.zeros((9, 9, 3), dtype=np.uint8)
        alpha = np.zeros((9, 9), dtype=bool)
        alpha[1:8, 1:8] = True
        rgb[alpha] = BROWN
        return rgb, alpha

    def test_defringe_darkens_bright_edge_pixels(self):
        rgb, alpha = self._sprite()
        rgb[1, 4] = BRIGHT  # borda, toca o transparente
        rgb[4, 4] = BRIGHT  # miolo: não toca, é detalhe legítimo
        rgb[1, 1] = BRIGHT  # quina: toca só na diagonal e nas bordas
        out = defringe(rgb, alpha, OUTLINE_RGB)
        self.assertEqual(tuple(out[1, 4]), BROWN)
        self.assertEqual(tuple(out[1, 1]), BROWN)
        self.assertEqual(tuple(out[4, 4]), BRIGHT)
        self.assertEqual(tuple(rgb[1, 4]), BRIGHT)  # entrada intacta
        self.assertEqual(out.dtype, np.uint8)

    def test_defringe_falls_back_to_outline_without_dark_neighbour(self):
        rgb = np.zeros((5, 5, 3), dtype=np.uint8)
        alpha = np.zeros((5, 5), dtype=bool)
        alpha[2, 2] = True
        rgb[2, 2] = BRIGHT
        out = defringe(rgb, alpha, OUTLINE_RGB)
        self.assertEqual(tuple(out[2, 2]), OUTLINE_RGB)

    def test_defringe_keeps_dark_and_transparent_pixels(self):
        rgb, alpha = self._sprite()
        out = defringe(rgb, alpha, OUTLINE_RGB)
        np.testing.assert_array_equal(out, rgb)


class DropOrphansTests(unittest.TestCase):
    def test_drop_orphans_removes_isolated_pixel(self):
        idx = np.full((11, 11), 5, dtype=np.uint8)
        alpha = np.zeros((11, 11), dtype=bool)
        alpha[1:8, 1:8] = True
        idx[4, 4] = 7  # cor sem vizinho igual: assume a maioria
        alpha[10, 10] = True  # componente de 1 px: some
        out_idx, out_alpha = drop_orphans(idx, alpha)
        self.assertEqual(int(out_idx[4, 4]), 5)
        self.assertFalse(out_alpha[10, 10])
        self.assertTrue(out_alpha[1:8, 1:8].all())
        self.assertEqual(int(out_alpha.sum()), 49)
        self.assertEqual(int(idx[4, 4]), 7)  # entrada intacta

    def test_pixels_with_a_same_color_neighbour_are_kept(self):
        idx = np.full((6, 6), 5, dtype=np.uint8)
        idx[2, 2:4] = 7  # par de 2 px, vizinhos entre si
        idx[4, 1] = idx[5, 2] = 9  # par só na diagonal: vizinhos-8
        alpha = np.ones((6, 6), dtype=bool)
        out_idx, out_alpha = drop_orphans(idx, alpha)
        np.testing.assert_array_equal(out_idx, idx)
        np.testing.assert_array_equal(out_alpha, alpha)

    def test_majority_ignores_transparent_neighbours(self):
        idx = np.full((5, 5), 5, dtype=np.uint8)
        alpha = np.zeros((5, 5), dtype=bool)
        alpha[1:4, 1:3] = True
        idx[2, 2] = 8  # só há vizinhos opacos à esquerda
        out_idx, _ = drop_orphans(idx, alpha)
        self.assertEqual(int(out_idx[2, 2]), 5)

    def test_empty_alpha_is_a_noop(self):
        idx = np.full((3, 3), 5, dtype=np.uint8)
        alpha = np.zeros((3, 3), dtype=bool)
        out_idx, out_alpha = drop_orphans(idx, alpha)
        np.testing.assert_array_equal(out_idx, idx)
        self.assertFalse(out_alpha.any())


class ChainTests(unittest.TestCase):
    def test_alpha_never_semitransparent(self):
        rng = np.random.default_rng(4)
        idx = rng.integers(0, 6, size=(70, 40), dtype=np.uint8)
        alpha = ndi.binary_dilation(rng.random((70, 40)) > 0.85, iterations=2)
        lut = rng.integers(0, 256, size=(6, 3), dtype=np.uint8)
        out_idx, out_alpha = block_mode_resample(idx, alpha, 2 / 3, outline_idx=OUTLINE)
        out_rgb = defringe(lut[out_idx], out_alpha, OUTLINE_RGB)
        self.assertEqual(out_rgb.shape, out_idx.shape + (3,))
        out_idx, out_alpha = drop_orphans(out_idx, out_alpha)
        out_idx, out_alpha = add_outline(out_idx, out_alpha, OUTLINE)
        self.assertEqual(out_alpha.dtype, np.bool_)
        self.assertEqual(out_idx.dtype, np.uint8)
        self.assertTrue(set(np.unique(out_alpha)) <= {False, True})


if __name__ == "__main__":
    unittest.main()
