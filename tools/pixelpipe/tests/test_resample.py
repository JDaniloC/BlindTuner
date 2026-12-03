import unittest

import numpy as np
from scipy import ndimage as ndi

from pixelpipe.outline import add_outline
from pixelpipe.resample import block_mode_resample

OUTLINE = 0
FILL = 3


def _rect(h: int, w: int) -> tuple[np.ndarray, np.ndarray]:
    """Retângulo opaco `h x w`: contorno de 1 px (índice 0) e miolo `FILL`."""
    idx = np.full((h, w), FILL, dtype=np.uint8)
    idx[0, :] = idx[-1, :] = OUTLINE
    idx[:, 0] = idx[:, -1] = OUTLINE
    return idx, np.ones((h, w), dtype=bool)


class BlockModeResampleTests(unittest.TestCase):
    def test_scale_one_is_identity(self):
        rng = np.random.default_rng(1)
        idx = rng.integers(0, 10, size=(23, 31), dtype=np.uint8)
        alpha = rng.random((23, 31)) > 0.3
        out_idx, out_alpha = block_mode_resample(idx, alpha, 1.0, outline_idx=OUTLINE)
        self.assertEqual(out_idx.shape, idx.shape)
        np.testing.assert_array_equal(out_alpha, alpha)
        np.testing.assert_array_equal(out_idx[alpha], idx[alpha])

    def test_two_thirds_shape_and_no_new_colors(self):
        rng = np.random.default_rng(2)
        for h, w in [(60, 45), (61, 47), (90, 40)]:
            with self.subTest(h=h, w=w):
                idx = rng.integers(0, 10, size=(h, w), dtype=np.uint8)
                alpha = rng.random((h, w)) > 0.2
                out_idx, out_alpha = block_mode_resample(idx, alpha, 2 / 3, outline_idx=OUTLINE)
                self.assertEqual(out_idx.shape, (round(h * 2 / 3), round(w * 2 / 3)))
                self.assertEqual(out_alpha.shape, out_idx.shape)
                self.assertTrue(set(np.unique(out_idx[out_alpha])) <= set(np.unique(idx[alpha])))

    def test_alpha_by_coverage(self):
        # Escala 0,2: cada célula de saída cobre 5x5 = 25 px; 10 px = 40%, 15 px = 60%.
        idx = np.full((5, 10), FILL, dtype=np.uint8)
        alpha = np.zeros((5, 10), dtype=bool)
        alpha[:2, :5] = True
        alpha[:3, 5:] = True
        out_idx, out_alpha = block_mode_resample(idx, alpha, 0.2, outline_idx=OUTLINE)
        self.assertEqual(out_alpha.shape, (1, 2))
        self.assertEqual(out_alpha.tolist(), [[False, True]])
        self.assertEqual(int(out_idx[0, 1]), FILL)

    def test_cover_threshold_is_configurable(self):
        idx = np.full((5, 5), FILL, dtype=np.uint8)
        alpha = np.zeros((5, 5), dtype=bool)
        alpha[:2] = True  # 40% de cobertura
        _, strict = block_mode_resample(idx, alpha, 0.2, outline_idx=OUTLINE)
        _, thin = block_mode_resample(idx, alpha, 0.2, outline_idx=OUTLINE, cover_threshold=0.3)
        self.assertFalse(strict[0, 0])
        self.assertTrue(thin[0, 0])

    def test_transparent_pixels_do_not_vote(self):
        # O índice sob alfa=0 é lixo (aqui o de contorno) e não pode vencer a moda.
        idx = np.full((3, 3), OUTLINE, dtype=np.uint8)
        alpha = np.zeros((3, 3), dtype=bool)
        idx[:2, :] = FILL
        alpha[:2, :] = True  # 6 de 9 px opacos
        out_idx, out_alpha = block_mode_resample(idx, alpha, 1 / 3, outline_idx=OUTLINE)
        self.assertTrue(out_alpha[0, 0])
        self.assertEqual(int(out_idx[0, 0]), FILL)

    def test_outline_priority_beats_plain_mode(self):
        # Célula 3x3: contorno 4 px (44%) contra miolo 5 px (56%): o contorno tem prioridade.
        idx = np.full((3, 3), FILL, dtype=np.uint8)
        idx[:, 0] = OUTLINE
        idx[0, 1] = OUTLINE
        alpha = np.ones((3, 3), dtype=bool)
        out_idx, _ = block_mode_resample(idx, alpha, 1 / 3, outline_idx=OUTLINE)
        self.assertEqual(int(out_idx[0, 0]), OUTLINE)
        # Sem prioridade (1,0) vale a moda pura.
        plain, _ = block_mode_resample(idx, alpha, 1 / 3, outline_idx=OUTLINE, outline_priority=1.0)
        self.assertEqual(int(plain[0, 0]), FILL)
        # Contorno de 2 px (22%) contra 7 px: não alcança 0,55 do miolo.
        sparse = np.full((3, 3), FILL, dtype=np.uint8)
        sparse[0, :2] = OUTLINE
        out_sparse, _ = block_mode_resample(sparse, alpha, 1 / 3, outline_idx=OUTLINE)
        self.assertEqual(int(out_sparse[0, 0]), FILL)

    def test_outline_closed_after_resample_and_add_outline(self):
        for h, w in [(60, 30), (61, 31), (62, 29)]:
            with self.subTest(h=h, w=w):
                idx, alpha = _rect(h, w)
                out_idx, out_alpha = block_mode_resample(idx, alpha, 2 / 3, outline_idx=OUTLINE)
                # O reamostrador sozinho não pode deixar contorno solto dentro da peça.
                inner = ndi.binary_erosion(out_alpha, border_value=0)
                self.assertFalse((out_idx[inner] == OUTLINE).any())
                out_idx, out_alpha = add_outline(out_idx, out_alpha, OUTLINE)
                ring = out_alpha & (out_idx == OUTLINE)
                labels, count = ndi.label(ring)  # estrutura padrão: 4-conexa
                self.assertEqual(count, 1)
                # Fechado: o contorno cerca o miolo, que não alcança o vazio.
                self.assertTrue((ndi.binary_fill_holes(ring) & ~ring).any())
                self.assertEqual(int(ring.sum()), int((out_alpha & ~ndi.binary_erosion(out_alpha, border_value=0)).sum()))

    def test_invalid_arguments(self):
        idx, alpha = _rect(6, 6)
        with self.assertRaises(ValueError):
            block_mode_resample(idx, alpha, 0.0, outline_idx=OUTLINE)
        with self.assertRaises(ValueError):
            block_mode_resample(idx, alpha, 0.05, outline_idx=OUTLINE)  # saída vazia
        with self.assertRaises(ValueError):
            block_mode_resample(idx, alpha[:, :-1], 0.5, outline_idx=OUTLINE)


if __name__ == "__main__":
    unittest.main()
