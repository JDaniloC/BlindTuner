import unittest

import numpy as np

from pixelpipe import color


class LabTest(unittest.TestCase):
    def test_lab_black_white(self):
        lab = color.srgb_to_lab(np.array([[0, 0, 0], [255, 255, 255]], dtype=np.uint8))
        self.assertAlmostEqual(lab[0, 0], 0.0, delta=0.5)
        self.assertAlmostEqual(lab[1, 0], 100.0, delta=0.5)
        # o eixo cinza tem a* = b* = 0
        self.assertTrue(np.all(np.abs(lab[:, 1:]) < 0.01))

    def test_outline_is_near_black(self):
        self.assertLess(float(color.lightness(np.array(color.hex_to_rgb("#1A120C")))), 10)
        self.assertLess(float(color.lightness(np.array([0, 0, 1]))), 5)

    def test_lightness_is_the_l_channel(self):
        rgb = np.array([[10, 200, 30], [250, 250, 250]], dtype=np.uint8)
        self.assertTrue(np.array_equal(color.lightness(rgb), color.srgb_to_lab(rgb)[..., 0]))

    def test_srgb_lab_roundtrip(self):
        rng = np.random.default_rng(0)
        rgb = rng.integers(0, 256, size=(1000, 3), dtype=np.uint8)
        back = color.lab_to_srgb(color.srgb_to_lab(rgb))
        self.assertEqual(back.dtype, np.uint8)
        self.assertEqual(back.shape, rgb.shape)
        diff = np.abs(back.astype(int) - rgb.astype(int))
        self.assertLessEqual(int(diff.max()), 1)

    def test_shapes_are_preserved(self):
        img = np.zeros((4, 5, 3), dtype=np.uint8)
        self.assertEqual(color.srgb_to_lab(img).shape, (4, 5, 3))
        self.assertEqual(color.srgb_to_lab(np.array([1, 2, 3])).shape, (3,))
        self.assertEqual(color.lab_to_srgb(np.zeros((4, 5, 3))).shape, (4, 5, 3))

    def test_lab_to_srgb_clips_out_of_gamut(self):
        out = color.lab_to_srgb(np.array([[50.0, 127.0, -127.0], [120.0, 0.0, 0.0]]))
        self.assertEqual(out.dtype, np.uint8)
        self.assertTrue(np.array_equal(out[1], [255, 255, 255]))


class DeltaETest(unittest.TestCase):
    def test_delta_e76_zero_for_identical(self):
        lab = color.srgb_to_lab(np.array([[10, 20, 30], [200, 100, 50]], dtype=np.uint8))
        self.assertTrue(np.all(color.delta_e76(lab, lab) == 0))

    def test_delta_e76_is_euclidean_in_lab(self):
        a = np.array([[50.0, 0.0, 0.0]])
        b = np.array([[53.0, 4.0, 0.0]])
        self.assertAlmostEqual(float(color.delta_e76(a, b)[0]), 5.0)

    def test_delta_e76_broadcasts_against_a_single_color(self):
        palette = np.array([[0.0, 0, 0], [10.0, 0, 0], [0.0, 3, 4]])
        d = color.delta_e76(palette, np.array([0.0, 0.0, 0.0]))
        self.assertTrue(np.allclose(d, [0.0, 10.0, 5.0]))

    def test_delta_e2000_matches_sharma_reference_pairs(self):
        # Sharma, Wu, Dalal (2005), tabela de dados de teste.
        cases = [
            ((50.0, 2.6772, -79.7751), (50.0, 0.0, -82.7485), 2.0425),
            ((50.0, 0.0, 0.0), (50.0, -1.0, 2.0), 2.3669),
            ((50.0, 2.49, -0.001), (50.0, -2.49, 0.0009), 7.1792),
            ((50.0, 2.5, 0.0), (50.0, 0.0, -2.5), 4.3065),
            ((50.0, 2.5, 0.0), (73.0, 25.0, -18.0), 27.1492),
            ((50.0, 2.5, 0.0), (61.0, -5.0, 29.0), 22.8977),
            ((50.0, 2.5, 0.0), (56.0, -27.0, -3.0), 31.9030),
            ((50.0, 2.5, 0.0), (58.0, 24.0, 15.0), 19.4535),
        ]
        a = np.array([c[0] for c in cases])
        b = np.array([c[1] for c in cases])
        expected = np.array([c[2] for c in cases])
        self.assertTrue(np.allclose(color.delta_e2000(a, b), expected, atol=1e-4))
        # simétrica
        self.assertTrue(np.allclose(color.delta_e2000(b, a), expected, atol=1e-4))

    def test_delta_e2000_zero_for_identical_including_neutral(self):
        lab = np.array([[50.0, 0.0, 0.0], [20.0, 10.0, -5.0]])
        self.assertTrue(np.all(color.delta_e2000(lab, lab) == 0))


class WcagTest(unittest.TestCase):
    def test_wcag_known_values(self):
        self.assertAlmostEqual(color.wcag_contrast("#F5EFE4", "#A46B47"), 3.84, delta=0.05)
        self.assertAlmostEqual(color.wcag_contrast("#D4D5D6", "#A46B47"), 2.99, delta=0.05)
        self.assertAlmostEqual(color.wcag_contrast("#000000", "#FFFFFF"), 21.0, delta=0.01)

    def test_wcag_is_symmetric_and_accepts_tuples(self):
        a = color.wcag_contrast("#F5EFE4", (164, 107, 71))
        b = color.wcag_contrast((164, 107, 71), "#f5efe4")
        self.assertAlmostEqual(a, b)
        self.assertAlmostEqual(a, color.wcag_contrast("#F5EFE4", "#A46B47"))

    def test_wcag_same_color_is_one(self):
        self.assertAlmostEqual(color.wcag_contrast("#336699", "#336699"), 1.0)


class HexTest(unittest.TestCase):
    def test_hex_roundtrip_uppercase(self):
        self.assertEqual(color.hex_to_rgb("#1a120c"), (26, 18, 12))
        self.assertEqual(color.rgb_to_hex((26, 18, 12)), "#1A120C")
        self.assertEqual(color.rgb_to_hex(color.hex_to_rgb("#00e5ff")), "#00E5FF")
        self.assertEqual(color.rgb_to_hex(np.array([255, 210, 122], dtype=np.uint8)), "#FFD27A")

    def test_hex_to_rgb_returns_python_ints(self):
        rgb = color.hex_to_rgb("#B9414B")
        self.assertEqual(rgb, (185, 65, 75))
        self.assertTrue(all(type(c) is int for c in rgb))

    def test_hex_to_rgb_rejects_malformed(self):
        for bad in ("", "#FFF", "#GGGGGG", "1A120C", "#1A120C00"):
            with self.subTest(bad=bad):
                with self.assertRaises(ValueError):
                    color.hex_to_rgb(bad)

    def test_rgb_to_hex_rejects_out_of_range(self):
        with self.assertRaises(ValueError):
            color.rgb_to_hex((256, 0, 0))
        with self.assertRaises(ValueError):
            color.rgb_to_hex((0, 0))


if __name__ == "__main__":
    unittest.main()
