import unittest

import numpy as np

from pixelpipe.canvas import FRAME, FRAME_PIVOT, place_in_frame, shoe_pivot


def _body_with_cane():
    """50x30: corpo de 5 a 44 (sapatos nas 3 últimas linhas, cols 8-11 e 17-20) e bengala em x=25."""
    idx = np.full((50, 30), 1, dtype=np.uint8)
    alpha = np.zeros((50, 30), dtype=bool)
    alpha[5:42, 9:20] = True  # tronco e pernas
    alpha[42:45, 8:12] = True  # sapato esquerdo
    alpha[42:45, 17:21] = True  # sapato direito
    cane = np.zeros((50, 30), dtype=bool)
    cane[20:48, 25] = True  # a ponta passa 3 linhas da sola
    alpha |= cane
    idx[cane] = 9
    return idx, alpha, cane


class ShoePivotTests(unittest.TestCase):
    def test_shoe_pivot_ignores_cane_tip(self):
        idx, alpha, cane = _body_with_cane()
        self.assertEqual(shoe_pivot(idx, alpha, cane), ((8 + 20) // 2, 44))

    def test_shoe_pivot_single_shoe_row(self):
        idx = np.zeros((10, 10), dtype=np.uint8)
        alpha = np.zeros((10, 10), dtype=bool)
        alpha[2:8, 3:6] = True
        self.assertEqual(shoe_pivot(idx, alpha, np.zeros_like(alpha)), (4, 7))

    def test_shoe_pivot_needs_a_body(self):
        idx = np.zeros((10, 10), dtype=np.uint8)
        alpha = np.zeros((10, 10), dtype=bool)
        with self.assertRaises(ValueError):
            shoe_pivot(idx, alpha, alpha)
        alpha[3:6, 3] = True  # só bengala
        with self.assertRaises(ValueError):
            shoe_pivot(idx, alpha, alpha.copy())


class PlaceInFrameTests(unittest.TestCase):
    def test_frame_constants(self):
        self.assertEqual(FRAME, (64, 64))
        self.assertEqual(FRAME_PIVOT, (32, 60))

    def test_place_in_frame_puts_pivot_at_32_60(self):
        idx, alpha, cane = _body_with_cane()
        pivot = shoe_pivot(idx, alpha, cane)
        idx[44, 11] = 7  # canto do sapato esquerdo, 3 colunas à esquerda do pivô (x=14)
        out_idx, out_alpha = place_in_frame(idx, alpha, pivot)
        self.assertEqual(out_idx.shape, (64, 64))
        self.assertEqual(out_alpha.shape, (64, 64))
        self.assertEqual(out_alpha.dtype, np.bool_)
        self.assertEqual(out_idx.dtype, np.uint8)
        self.assertTrue(out_alpha[60, 29])
        self.assertEqual(int(out_idx[60, 29]), 7)  # pivô (14, 44) -> (32, 60), deslocamento (+18, +16)
        self.assertEqual(int(out_alpha.sum()), int(alpha.sum()))
        rows, cols = np.nonzero(out_alpha)
        self.assertEqual(int(rows.max()), 63)  # a ponta da bengala, 3 linhas abaixo da sola
        np.testing.assert_array_equal(out_idx[out_alpha], idx[alpha])

    def test_place_in_frame_custom_frame(self):
        idx = np.full((4, 4), 2, dtype=np.uint8)
        alpha = np.ones((4, 4), dtype=bool)
        out_idx, out_alpha = place_in_frame(idx, alpha, (1, 3), frame=(10, 8), frame_pivot=(4, 9))
        self.assertEqual(out_idx.shape, (10, 8))
        self.assertTrue(out_alpha[6:10, 3:7].all())
        self.assertEqual(int(out_alpha.sum()), 16)

    def test_place_in_frame_rejects_oversize(self):
        alpha = np.zeros((70, 20), dtype=bool)
        alpha[:, 5:15] = True
        idx = np.zeros((70, 20), dtype=np.uint8)
        with self.assertRaisesRegex(ValueError, "sprite nao cabe no quadro"):
            place_in_frame(idx, alpha, (10, 65))

    def test_place_in_frame_rejects_overflow_below_and_sideways(self):
        idx = np.zeros((40, 20), dtype=np.uint8)
        alpha = np.zeros((40, 20), dtype=bool)
        alpha[10:36, 5:15] = True
        with self.assertRaisesRegex(ValueError, "sprite nao cabe no quadro"):
            place_in_frame(idx, alpha, (10, 30))  # 5 linhas abaixo do pivô: 60 + 5 > 63
        wide = np.zeros((20, 80), dtype=bool)
        wide[5:15, :] = True
        with self.assertRaisesRegex(ValueError, "sprite nao cabe no quadro"):
            place_in_frame(np.zeros((20, 80), dtype=np.uint8), wide, (40, 10))

    def test_transparent_margins_do_not_count_as_overflow(self):
        idx = np.zeros((100, 100), dtype=np.uint8)
        alpha = np.zeros((100, 100), dtype=bool)
        alpha[40:61, 45:56] = True  # 21x11 opacos, o resto é margem transparente
        out_idx, out_alpha = place_in_frame(idx, alpha, (50, 60))
        self.assertTrue(out_alpha[60, 32])
        self.assertEqual(int(out_alpha.sum()), 21 * 11)

    def test_empty_sprite_is_an_empty_frame(self):
        out_idx, out_alpha = place_in_frame(np.zeros((5, 5), dtype=np.uint8), np.zeros((5, 5), dtype=bool), (2, 4))
        self.assertFalse(out_alpha.any())
        self.assertEqual(out_idx.shape, (64, 64))


if __name__ == "__main__":
    unittest.main()
