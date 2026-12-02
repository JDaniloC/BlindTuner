import unittest

import numpy as np
from scipy import ndimage as ndi

from pixelpipe.cane import CaneAxis, cane_axis, isolate_cane_mask, paint_cane, remove_cane
from pixelpipe.color import hex_to_rgb, wcag_contrast
from pixelpipe.palette import SYSTEM_TOKENS, Palette

PALETTE = Palette("t", 1, "draft", dict(SYSTEM_TOKENS), tuple(SYSTEM_TOKENS.values()) + ("#8B5A3C",), {})
OUTLINE = PALETTE.colors.index("#1A120C")
WHITE = PALETTE.colors.index("#F5EFE4")
RED = PALETTE.colors.index("#B9414B")
BG = 5  # índice de fundo que não coincide com nenhuma cor da bengala

BROWN = (120, 80, 50)
DARK = (26, 18, 12)
GREY = (200, 203, 205)
BERET = (230, 230, 225)


def _figure():
    """40x90: corpo marrom, boina clara no topo e bengala cinza (miolo) com contorno escuro na direita."""
    rgb = np.zeros((90, 40, 3), dtype=np.uint8)
    alpha = np.zeros((90, 40), dtype=bool)
    alpha[5:86, 10:31] = True
    rgb[5:86, 10:31] = BROWN
    rgb[5:9, 14:27] = BERET
    alpha[62:89, 33:36] = True
    rgb[62:89, 33] = DARK
    rgb[62:89, 34] = GREY
    rgb[62:89, 35] = DARK
    return rgb, alpha


def _light_neutral(rgb):
    lum = rgb.astype(float) @ np.array([0.299, 0.587, 0.114])
    sat = (rgb.max(-1).astype(float) - rgb.min(-1)) / np.maximum(rgb.max(-1), 1)
    return (lum > 120) & (sat < 0.25)


class IsolateAndAxisTests(unittest.TestCase):
    def test_isolate_cane_mask_only_light_neutral_lower_third(self):
        rgb, alpha = _figure()
        mask = isolate_cane_mask(rgb, alpha)
        self.assertEqual(mask.dtype, np.bool_)
        self.assertTrue(mask[62:89, 34].all())  # miolo da bengala
        self.assertTrue(mask[62:89, 33].all() and mask[62:89, 35].all())  # +1 bloco de dilatação
        self.assertFalse(mask[5:9, 14:27].any())  # boina clara no topo fica de fora
        self.assertFalse(mask[:, :31].any())  # o corpo não entra
        self.assertFalse((mask & ~alpha).any())

    def test_isolate_cane_mask_empty_figure(self):
        rgb = np.zeros((10, 10, 3), dtype=np.uint8)
        self.assertFalse(isolate_cane_mask(rgb, np.zeros((10, 10), dtype=bool)).any())

    def test_cane_axis_endpoints(self):
        mask = np.zeros((70, 30), dtype=bool)
        mask[20:61, 10:15] = True  # barra vertical de 5 de largura
        axis = cane_axis(mask)
        self.assertIsInstance(axis, CaneAxis)
        np.testing.assert_allclose(axis.hand, (20, 12), atol=1)
        np.testing.assert_allclose(axis.tip, (60, 12), atol=1)

    def test_cane_axis_slanted_and_main_component_only(self):
        mask = np.zeros((80, 60), dtype=bool)
        t = np.linspace(0, 1, 200)
        mask[np.rint(10 + 40 * t).astype(int), np.rint(10 + 30 * t).astype(int)] = True
        mask[75, 55] = True  # ruído isolado longe da bengala
        axis = cane_axis(mask)
        np.testing.assert_allclose(axis.hand, (10, 10), atol=1)
        np.testing.assert_allclose(axis.tip, (50, 40), atol=1)

    def test_cane_axis_rejects_empty_mask(self):
        with self.assertRaises(ValueError):
            cane_axis(np.zeros((5, 5), dtype=bool))


class RemoveCaneTests(unittest.TestCase):
    def test_remove_cane_leaves_no_light_neutral_pixels(self):
        rgb, alpha = _figure()
        mask = isolate_cane_mask(rgb, alpha)
        out = remove_cane(rgb, alpha, mask)
        self.assertEqual(out.dtype, np.uint8)
        self.assertFalse((_light_neutral(out) & mask).any())
        np.testing.assert_array_equal(out[~mask], rgb[~mask])  # o resto fica intacto
        body_colors = {tuple(c) for c in rgb[alpha & ~mask]}
        self.assertTrue({tuple(c) for c in out[mask]} <= body_colors)  # só cores vizinhas, nada novo
        self.assertEqual(tuple(rgb[70, 34]), GREY)  # entrada intacta

    def test_remove_cane_does_not_copy_light_neutral_neighbours(self):
        rgb = np.zeros((9, 9, 3), dtype=np.uint8)
        alpha = np.ones((9, 9), dtype=bool)
        rgb[:] = BROWN
        rgb[4, :4] = BERET  # vizinho claro e neutro, mais perto que o marrom
        mask = np.zeros((9, 9), dtype=bool)
        mask[4, 4] = True
        rgb[4, 4] = GREY
        out = remove_cane(rgb, alpha, mask)
        self.assertEqual(tuple(out[4, 4]), BROWN)

    def test_remove_cane_empty_mask_is_a_copy(self):
        rgb, alpha = _figure()
        out = remove_cane(rgb, alpha, np.zeros_like(alpha))
        np.testing.assert_array_equal(out, rgb)
        self.assertIsNot(out, rgb)


class PaintCaneTests(unittest.TestCase):
    def _blank(self, h=60, w=40):
        return np.full((h, w), BG, dtype=np.uint8), np.zeros((h, w), dtype=bool)

    def test_paint_cane_returns_mask_of_painted_pixels(self):
        idx, alpha = self._blank()
        alpha[:, :5] = True  # algo já opaco que a bengala não pode confundir
        out_idx, out_alpha, mask = paint_cane(idx, alpha, CaneAxis((8.0, 20.0), (50.0, 20.0)), PALETTE)
        self.assertEqual(mask.dtype, np.bool_)
        self.assertEqual(out_alpha.dtype, np.bool_)
        self.assertEqual(mask.shape, idx.shape)
        np.testing.assert_array_equal(mask, (out_idx != idx) | (out_alpha & ~alpha))
        np.testing.assert_array_equal(out_alpha, alpha | mask)
        self.assertTrue(mask.any())
        self.assertTrue((idx == BG).all() and not alpha[:, 5:].any())  # entrada intacta

    def test_paint_cane_three_wide_and_connected(self):
        idx, alpha = self._blank(60, 40)
        out_idx, _, mask = paint_cane(idx, alpha, CaneAxis((10.0, 20.0), (40.0, 20.0)), PALETTE)
        _, count = ndi.label(mask)  # 4-conexo
        self.assertEqual(count, 1)
        for row in range(12, 39):
            cols = np.flatnonzero(mask[row])
            self.assertEqual(cols.tolist(), [19, 20, 21], f"linha {row}")
            self.assertEqual(int(out_idx[row, 19]), OUTLINE)
            self.assertEqual(int(out_idx[row, 21]), OUTLINE)
            self.assertIn(int(out_idx[row, 20]), (WHITE, RED))

    def test_paint_cane_slanted_is_connected(self):
        idx, alpha = self._blank(60, 40)
        _, _, mask = paint_cane(idx, alpha, CaneAxis((5.0, 5.0), (45.0, 30.0)), PALETTE)
        self.assertEqual(ndi.label(mask)[1], 1)

    def test_paint_cane_core_white_with_red_bands(self):
        idx, alpha = self._blank(80, 40)
        out_idx, _, _ = paint_cane(idx, alpha, CaneAxis((5.0, 20.0), (75.0, 20.0)), PALETTE)
        core = out_idx[:, 20]
        core = core[(core == WHITE) | (core == RED)]
        self.assertGreaterEqual(float((core == WHITE).mean()), 0.5)
        column = out_idx[:, 20]
        red_rows = np.flatnonzero(column == RED)
        self.assertGreater(len(red_rows), 0)
        starts = red_rows[np.r_[True, np.diff(red_rows) > 1]]
        self.assertGreaterEqual(len(starts), 3)
        for gap in np.diff(starts):
            self.assertAlmostEqual(float(gap), 6.0, delta=1)

    def test_paint_cane_band_period_is_configurable(self):
        idx, alpha = self._blank(80, 40)
        out_idx, _, _ = paint_cane(idx, alpha, CaneAxis((5.0, 20.0), (75.0, 20.0)), PALETTE, band_period=9)
        red_rows = np.flatnonzero(out_idx[:, 20] == RED)
        starts = red_rows[np.r_[True, np.diff(red_rows) > 1]]
        self.assertTrue(all(abs(int(g) - 9) <= 1 for g in np.diff(starts)))

    def test_paint_cane_clips_to_the_array(self):
        idx, alpha = self._blank(30, 20)
        out_idx, out_alpha, mask = paint_cane(idx, alpha, CaneAxis((10.0, 10.0), (45.0, 10.0)), PALETTE)
        self.assertEqual(out_idx.shape, (30, 20))
        self.assertTrue(mask[29, 9:12].all())
        self.assertFalse(mask[:9].any())

    def test_cane_white_contrast_vs_lit_floor(self):
        self.assertGreaterEqual(wcag_contrast("#F5EFE4", "#A46B47"), 3.0)

    def test_core_colors_come_from_the_palette_tokens(self):
        idx, alpha = self._blank()
        out_idx, _, mask = paint_cane(idx, alpha, CaneAxis((8.0, 20.0), (50.0, 20.0)), PALETTE)
        used = {PALETTE.colors[i] for i in np.unique(out_idx[mask])}
        self.assertEqual(used, {"#1A120C", "#F5EFE4", "#B9414B"})
        self.assertEqual(hex_to_rgb(PALETTE.colors[WHITE]), (245, 239, 228))


if __name__ == "__main__":
    unittest.main()
