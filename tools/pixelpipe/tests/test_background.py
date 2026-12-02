import unittest

import numpy as np
from scipy import ndimage as ndi

from pixelpipe.background import BgModel, KeyoutResult, estimate_bg, keyout
from pixelpipe.errors import FundoNaoPlano
from pixelpipe.grid import GridResult, block_lattice
from pixelpipe.snap import snap_to_grid
from tests.support import make_ai_render

CHARCOAL = (33, 32, 38)
COARSE = 11.4667
COAT = (74, 46, 32)
SKIN = (232, 175, 143)
VEST = (30, 30, 36)  # a ~4,1 do charcoal: escuro de verdade, mas acima do limite de ilha


def _flat(h: int, w: int, color=CHARCOAL) -> np.ndarray:
    out = np.empty((h, w, 3), dtype=np.uint8)
    out[:] = color
    return out


def _coarse_grid(n_rows: int, n_cols: int) -> GridResult:
    return GridResult("grossa", "prior", COARSE, COARSE, 0.0, 0.0, 20.0, 20.0, n_cols, n_rows)


def _figure(h: int = 30, w: int = 20) -> np.ndarray:
    """Sprite RGBA: elipse de casaco com a cabeça (terço de cima) em pele; fora dela, alfa 0."""
    yy, xx = np.mgrid[:h, :w]
    inside = ((yy + 0.5 - h / 2) / (h / 2)) ** 2 + ((xx + 0.5 - w / 2) / (w / 2)) ** 2 <= 1.0
    sprite = np.zeros((h, w, 4), dtype=np.uint8)
    sprite[inside] = (*COAT, 255)
    sprite[inside & (yy < h // 3)] = (*SKIN, 255)
    return sprite


class EstimateBgTest(unittest.TestCase):
    def test_estimate_bg_median_of_border(self):
        rng = np.random.default_rng(1)
        img = _flat(200, 300).astype(np.float64) + rng.normal(0, 1.5, (200, 300, 3))
        img[60:140, 100:200] = COAT
        img = np.clip(np.rint(img), 0, 255).astype(np.uint8)
        bg = estimate_bg(img)
        self.assertIsInstance(bg, BgModel)
        for got, want in zip(bg.color, CHARCOAL):
            self.assertLessEqual(abs(got - want), 1)
        self.assertAlmostEqual(bg.sigma, 1.5, delta=0.7)
        self.assertGreater(bg.border_fraction, 0.99)

    def test_estimate_bg_raises_on_gradient(self):
        ramp = np.linspace(0, 24, 300)  # vinheta: 24 níveis entre a borda esquerda e a direita
        img = _flat(200, 300).astype(np.float64) + ramp[None, :, None]
        with self.assertRaises(FundoNaoPlano) as ctx:
            estimate_bg(np.rint(img).astype(np.uint8))
        self.assertEqual(ctx.exception.code, "FUNDO_NAO_PLANO")

    def test_estimate_bg_raises_when_border_is_mostly_off_tolerance(self):
        # Cada canal tem >50% no valor mediano (σ robusto = 0), mas nenhum pixel é a cor mediana.
        img = _flat(200, 300)
        img[:, :100] = (33, 32, 200)
        img[:, 100:200] = (33, 200, 38)
        img[:, 200:] = (200, 32, 38)
        with self.assertRaises(FundoNaoPlano):
            estimate_bg(img)


class KeyoutTest(unittest.TestCase):
    def test_keyout_preserves_dark_interior_pixels(self):
        img = _flat(60, 60)
        img[10:50, 15:45] = COAT
        img[20:40, 22:38] = VEST  # 320 px, fechado: só o flood de borda decide
        result = keyout(img, estimate_bg(img))
        self.assertTrue(result.alpha[10:50, 15:45].all())
        self.assertFalse(result.alpha[:10].any())
        self.assertFalse(result.alpha[50:].any())
        self.assertFalse(result.alpha[:, :15].any())
        self.assertFalse(result.alpha[:, 45:].any())

    def test_keyout_removes_closed_island_over_min_area_and_keeps_small(self):
        img = _flat(40, 40)
        img[5:35, 5:35] = COAT
        img[10:12, 10:17] = CHARCOAL  # 14 blocos de fundo cercados pela figura
        img[25, 25] = CHARCOAL  # 1 bloco
        res = keyout(img, estimate_bg(img), grid=_coarse_grid(40, 40))  # 200 px -> 2 blocos
        self.assertFalse(res.alpha[10:12, 10:17].any())
        self.assertTrue(res.alpha[25, 25])
        self.assertEqual(int(res.alpha.sum()), 30 * 30 - 14)

    def test_keyout_without_grid_counts_island_area_in_pixels(self):
        img = _flat(80, 80)
        img[5:75, 5:75] = COAT
        img[10:20, 10:30] = CHARCOAL  # 200 px: no limite, remove
        img[40:42, 10:17] = CHARCOAL  # 14 px: fica
        res = keyout(img, estimate_bg(img))
        self.assertFalse(res.alpha[10:20, 10:30].any())
        self.assertTrue(res.alpha[40:42, 10:17].all())

    def test_keyout_tolerance_relative_to_measured_bg(self):
        requested, rendered = (255, 0, 255), (252, 3, 255)
        sprite, origin = _figure(), (20, 10)
        img = make_ai_render(sprite, period=(COARSE, COARSE), bg=rendered, origin=origin, jpeg_quality=95)
        full = np.asarray(img)

        bg = estimate_bg(full)
        for got, want in zip(bg.color, rendered):
            self.assertLessEqual(abs(got - want), 2)
        self.assertGreater(
            float(np.sqrt(((np.array(bg.color) - np.array(requested)) ** 2).sum())), 3.0
        )  # a cor-chave é medida, não a pedida

        xs = block_lattice(full.shape[1], COARSE, 0.0)
        ys = block_lattice(full.shape[0], COARSE, 0.0)
        n_rows, n_cols = len(ys[0]), len(xs[0])
        expected = np.zeros((n_rows, n_cols), dtype=bool)
        expected[origin[1] : origin[1] + sprite.shape[0], origin[0] : origin[0] + sprite.shape[1]] = sprite[..., 3] > 0

        grid_res = _coarse_grid(n_rows, n_cols)
        native = snap_to_grid(full, grid_res)
        fringe = keyout(native, bg, grid=grid_res).alpha != expected
        self.assertEqual(int(fringe.sum()), 0)

        # Imagem cheia (sem `grid`): o centro de cada bloco da figura é opaco e o fundo a mais de
        # 1 bloco dela é transparente (o ringing de JPEG ainda alcança o centro dos vizinhos).
        full_alpha = keyout(full, bg).alpha
        cy = ((ys[0] + ys[1]) / 2).astype(int)
        cx = ((xs[0] + xs[1]) / 2).astype(int)
        centers = full_alpha[cy[:, None], cx[None, :]]
        self.assertTrue(centers[expected].all())
        far = ~ndi.binary_dilation(expected, structure=np.ones((3, 3), dtype=bool))
        self.assertFalse(centers[far].any())

    def test_keyout_warns_figura_furada(self):
        def run(n_holes: int):
            img = _flat(100, 100)
            img[20:80, 20:80] = COAT
            for i in range(n_holes):  # buracos de 1 px, longe uns dos outros
                img[24 + 2 * (i % 25) + 0, 24 + 12 * (i // 25) + 5] = CHARCOAL
            return keyout(img, estimate_bg(img))

        holes = run(30)  # ~0,5% dos pixels "tipo fundo" presos
        self.assertEqual([w.code for w in holes.warnings], ["FIGURA_FURADA"])
        self.assertEqual([w.code for w in run(5).warnings], [])  # ~0,08%
        self.assertEqual([w.code for w in run(0).warnings], [])

    def test_alpha_is_bool(self):
        img = _flat(30, 30)
        img[8:22, 8:22] = COAT
        res = keyout(img, estimate_bg(img))
        self.assertIsInstance(res, KeyoutResult)
        self.assertEqual(res.alpha.dtype, np.bool_)
        self.assertEqual(res.alpha.shape, (30, 30))
        self.assertIsInstance(res.warnings, tuple)


if __name__ == "__main__":
    unittest.main()
