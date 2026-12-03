import unittest

import numpy as np
from scipy import ndimage as ndi

from pixelpipe.cane import CaneAxis, cane_axis, find_cane, isolate_cane_mask, keep_hand, paint_cane, remove_cane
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


SKIN = (230, 180, 150)
TAUPE = (105, 93, 80)
SHAFT = (228, 230, 235)
BAND = (180, 36, 51)
TAN = (198, 163, 138)
CUFF = (229, 214, 187)


def banded_figure(cuff: bool = False, loop_hole: tuple[int, int, int] | None = None) -> np.ndarray:
    """RGBA 93x42 segurando uma bengala JÁ branca/vermelha, como na folha de 5 vistas do Arthur.

    Punho escuro sob a mão, haste branca, faixa vermelha/bege/vermelha, ponta branca abaixo dos
    sapatos e a alça vermelha pendurada ao lado do punho. Com `cuff`, um punho de camisa claro
    na outra mão, no terço inferior (não é bengala).
    """
    fig = np.zeros((93, 42, 4), dtype=np.uint8)

    def box(r0, r1, c0, c1, color):
        fig[r0:r1, c0:c1] = (*color, 255)

    box(0, 8, 12, 29, (70, 110, 70))  # boina
    box(8, 20, 14, 27, SKIN)
    box(20, 56, 8, 33, BROWN)
    box(52, 62, 33, 40, SKIN)  # braço e mão (linhas 52..61)
    box(56, 86, 11, 19, (40, 50, 80))
    box(56, 86, 22, 30, (40, 50, 80))
    box(86, 91, 9, 19, (100, 60, 40))
    box(86, 91, 21, 31, (100, 60, 40))
    texture = np.random.default_rng(7).integers(-8, 9, size=(93, 42, 1))  # dá borda de bloco para a grade
    fig[..., :3] = np.clip(fig[..., :3].astype(np.int16) + texture, 0, 255).astype(np.uint8)
    box(62, 93, 36, 39, DARK)  # contorno da bengala
    for r0, r1, color in ((62, 69, TAUPE), (69, 84, SHAFT), (84, 86, BAND), (86, 88, TAN), (88, 90, BAND), (90, 92, SHAFT)):
        box(r0, r1, 37, 38, color)
    box(62, 66, 32, 35, DARK)  # alça (laço) vermelha
    box(62, 65, 33, 34, BAND)
    if loop_hole is not None:  # laço fechado que prende um pedaço do fundo, a 2 blocos do vermelho
        box(62, 68, 26, 33, DARK)
        box(63, 66, 31, 32, BAND)
        box(63, 66, 27, 30, loop_hole)
    if cuff:
        box(40, 62, 2, 9, BROWN)
        box(62, 65, 2, 9, CUFF)
    return fig


class FindCaneTests(unittest.TestCase):
    def test_banded_cane_mask_covers_grip_shaft_bands_tip_and_strap(self):
        fig = banded_figure(cuff=True)
        rgb, alpha = fig[..., :3], fig[..., 3] > 0
        mask, axis = find_cane(rgb, alpha)
        self.assertTrue(mask[62:92, 37].all(), np.flatnonzero(~mask[62:92, 37]) + 62)  # punho, haste, faixas e ponta
        self.assertTrue(mask[62:93, 36:39].all())  # com o contorno
        self.assertTrue(mask[62:65, 33].all())  # alça
        self.assertFalse(mask[52:62, 33:40].any())  # a mão fica
        self.assertFalse(mask[:, :31].any())  # punho de camisa claro e corpo ficam
        self.assertFalse((mask & ~alpha).any())
        self.assertAlmostEqual(axis.hand[0], 62, delta=1)  # o eixo vai da mão...
        self.assertAlmostEqual(axis.tip[0], 92, delta=1)  # ...ao chão
        for point in (axis.hand, axis.tip):
            self.assertAlmostEqual(point[1], 37, delta=0.5)  # a alça não entorta o eixo

    def test_background_trapped_by_the_strap_loop_goes_with_the_cane(self):
        fig = banded_figure(loop_hole=(244, 6, 244))
        rgb, alpha = fig[..., :3].copy(), fig[..., 3] > 0
        rgb[~alpha] = (255, 0, 255)
        mask, _ = find_cane(rgb, alpha, bg=(255, 0, 255))
        self.assertTrue(mask[63:66, 27:30].all())  # o furo inteiro, não só a borda dele
        self.assertFalse(find_cane(rgb, alpha)[0][63:66, 27].any())  # sem a cor do fundo, nada muda

    def test_gray_cane_keeps_the_light_neutral_behaviour(self):
        rgb, alpha = _figure()
        mask, axis = find_cane(rgb, alpha)
        np.testing.assert_array_equal(mask, isolate_cane_mask(rgb, alpha))
        self.assertEqual(axis, cane_axis(mask))

    def test_no_cane_has_no_axis(self):
        rgb, alpha = _figure()
        alpha[:, 31:] = False  # sem a bengala
        mask, axis = find_cane(rgb, alpha)
        self.assertFalse(mask.any())
        self.assertIsNone(axis)


class HandTests(unittest.TestCase):
    def test_keep_hand_restores_skin_under_the_outline_only(self):
        palette = Palette("t", 1, "draft", dict(SYSTEM_TOKENS), tuple(SYSTEM_TOKENS.values()) + ("#F0BE9D",), {})
        skin = palette.colors.index("#F0BE9D")
        before_idx = np.full((30, 20), skin, dtype=np.uint8)
        before_alpha = np.zeros((30, 20), dtype=bool)
        before_alpha[:10] = True  # a mão ocupa as linhas 0..9
        idx, _, mask = paint_cane(before_idx, before_alpha, CaneAxis(hand=(5, 10), tip=(25, 10)), palette)
        out, kept = keep_hand(before_idx, before_alpha, idx, mask, palette)
        self.assertTrue((out[5:10, 9] == skin).all() and (out[5:10, 11] == skin).all())  # dedos dos dois lados
        self.assertTrue((out[5:26, 10] != skin).all())  # o miolo segue contínuo
        outline = palette.colors.index(palette.system["outline_espresso"])
        self.assertTrue((out[10:26, 9] == outline).all())  # abaixo da mão, 3 px de bengala
        self.assertFalse(kept[5:10, 9].any())
        self.assertTrue(kept[5:26, 10].all())

    def test_paint_cane_fractional_hand_does_not_start_with_a_red_pixel(self):
        idx, alpha = np.full((50, 40), BG, dtype=np.uint8), np.zeros((50, 40), dtype=bool)
        out, _, _ = paint_cane(idx, alpha, CaneAxis(hand=(10.4, 20), tip=(40, 20)), PALETTE)
        self.assertEqual(out[10, 20], WHITE)  # a posição -0,4 não dá a volta para a faixa vermelha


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
