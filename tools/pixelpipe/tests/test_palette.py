import dataclasses
import re
import tempfile
import unittest
from pathlib import Path

import numpy as np

from pixelpipe.color import delta_e76, hex_to_rgb, srgb_to_lab
from pixelpipe.palette import (
    SYSTEM_TOKENS,
    Palette,
    apply_palette,
    build_palette,
    freeze_palette,
    load_palette,
    normalize_outline,
    quantize_rgb,
    save_palette,
)

N_SYSTEM = len(SYSTEM_TOKENS)


def _cloud(rng, lo, hi, n) -> np.ndarray:
    return rng.integers(lo, hi, size=(n, 3)).astype(np.uint8)


def _families(seed: int = 0) -> dict:
    rng = np.random.default_rng(seed)
    return {
        "pele": [_cloud(rng, (180, 120, 90), (240, 190, 160), 3000)],
        "casaco": [_cloud(rng, (40, 20, 10), (110, 70, 50), 3000)],
        "piso": [_cloud(rng, (120, 90, 60), (170, 120, 80), 2000), _cloud(rng, (60, 40, 30), (90, 60, 45), 2000)],
        "cenario": [_cloud(rng, (20, 60, 90), (90, 140, 200), 3000)],
    }


def _bluish(colors) -> int:
    """Quantas cores livres têm mais azul que vermelho."""
    return sum(1 for c in colors[N_SYSTEM:] if hex_to_rgb(c)[2] > hex_to_rgb(c)[0])


class BuildPaletteTest(unittest.TestCase):
    def test_build_is_deterministic(self):
        a = build_palette(_families())
        b = build_palette(_families())
        self.assertEqual(a.colors, b.colors)
        self.assertEqual(a.sha256(), b.sha256())

    def test_system_slots_exact_and_count(self):
        p = build_palette(_families())
        self.assertEqual(len(p.colors), 64)
        self.assertEqual(p.colors[:N_SYSTEM], tuple(SYSTEM_TOKENS.values()))
        self.assertEqual(p.system, SYSTEM_TOKENS)
        self.assertEqual(len(set(p.colors)), 64)
        self.assertTrue(all(re.fullmatch(r"#[0-9A-F]{6}", c) for c in p.colors))
        self.assertEqual((p.name, p.version, p.status), ("blindtuner_v1", 1, "draft"))
        self.assertEqual(p.rgb().shape, (64, 3))
        self.assertEqual(p.rgb().dtype, np.uint8)
        self.assertEqual(tuple(p.rgb()[0]), hex_to_rgb(SYSTEM_TOKENS["outline_espresso"]))

    def test_free_colors_sorted_by_lab(self):
        free = build_palette(_families()).rgb()[N_SYSTEM:]
        lab = np.round(srgb_to_lab(free), 6)
        order = np.lexsort((lab[:, 2], lab[:, 1], lab[:, 0]))
        np.testing.assert_array_equal(order, np.arange(len(free)))

    def test_equal_family_weight(self):
        rng = np.random.default_rng(7)
        red = _cloud(rng, (150, 0, 0), (250, 60, 60), 50_000)
        blue = _cloud(rng, (0, 0, 150), (60, 60, 250), 500)  # 100x menos pixels
        p = build_palette({"A": [red], "B": [blue]})
        self.assertGreaterEqual(_bluish(p.colors), 8)
        heavy = build_palette({"A": [red], "B": [blue]}, weights={"B": 9.0})
        self.assertGreater(_bluish(heavy.colors), _bluish(p.colors))

    def test_no_transparency_entry(self):
        p = build_palette(_families())
        self.assertNotIn("#FF00FF", p.colors)
        self.assertEqual(len(p.colors), 64)  # nenhuma entrada extra de transparência

    def test_cane_red_distinct(self):
        lab = {k: srgb_to_lab(np.array(hex_to_rgb(v))) for k, v in SYSTEM_TOKENS.items()}
        self.assertGreaterEqual(float(delta_e76(lab["cane_red"], lab["danger_blocked"])), 10.0)
        self.assertNotEqual(SYSTEM_TOKENS["cane_red"], "#FFFFFF")
        self.assertGreaterEqual(float(delta_e76(lab["cane_red"], srgb_to_lab(np.array([255, 255, 255])))), 10.0)
        self.assertEqual(list(SYSTEM_TOKENS)[-1], "cane_red")

    def test_fewer_unique_colors_than_slots_shrinks_without_duplicates(self):
        few = np.array(
            [(200, 100, 80), (60, 120, 200), (90, 90, 90), (30, 160, 60), (220, 200, 40),
             (130, 60, 150), (10, 70, 70), (170, 170, 120), (250, 150, 180), (70, 40, 20)],
            dtype=np.uint8,
        )
        p = build_palette({"unica": [np.repeat(few, 50, axis=0)]}, n=64)
        self.assertLessEqual(len(p.colors), N_SYSTEM + 10)
        self.assertEqual(len(set(p.colors)), len(p.colors))
        self.assertEqual(p.colors[:N_SYSTEM], tuple(SYSTEM_TOKENS.values()))
        self.assertIn("note", p.derivation)

    def test_samples_equal_to_system_colors_do_not_duplicate_slots(self):
        espresso = np.tile(np.array(hex_to_rgb(SYSTEM_TOKENS["outline_espresso"]), dtype=np.uint8), (500, 1))
        p = build_palette({**_families(), "contorno": [espresso]})
        self.assertEqual(len(set(p.colors)), len(p.colors))


class NormalizeOutlineTest(unittest.TestCase):
    def test_normalize_outline(self):
        rgb = np.array([[[0, 0, 1], [40, 30, 25]]], dtype=np.uint8)
        out = normalize_outline(rgb)
        self.assertEqual(tuple(out[0, 0]), (0x1A, 0x12, 0x0C))
        self.assertEqual(tuple(out[0, 1]), (40, 30, 25))
        self.assertEqual(tuple(rgb[0, 0]), (0, 0, 1))  # entrada intacta
        self.assertEqual(out.dtype, np.uint8)


class QuantizeTest(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.palette = build_palette(_families())

    def test_quantize_closed_and_flat_stays_flat(self):
        flat = np.full((20, 20, 3), (100, 100, 100), dtype=np.uint8)
        idx = quantize_rgb(flat, self.palette)
        self.assertEqual(idx.dtype, np.uint8)
        self.assertEqual(idx.shape, (20, 20))
        self.assertEqual(len(np.unique(idx)), 1)

        rng = np.random.default_rng(2)
        noisy = rng.integers(0, 256, size=(30, 30, 3)).astype(np.uint8)
        out = apply_palette(quantize_rgb(noisy, self.palette), self.palette)
        self.assertEqual(out.shape, (30, 30, 3))
        allowed = {tuple(c) for c in self.palette.rgb()}
        self.assertTrue({tuple(c) for c in out.reshape(-1, 3)} <= allowed)

    def test_quantize_is_nearest_in_lab_without_dithering(self):
        rng = np.random.default_rng(3)
        img = rng.integers(0, 256, size=(200, 200, 3)).astype(np.uint8)  # ~40 mil cores: vários blocos
        idx = quantize_rgb(img, self.palette)
        pal_lab = srgb_to_lab(self.palette.rgb())
        flat = img.reshape(-1, 3)
        for k in rng.choice(len(flat), size=300, replace=False):
            expected = int(delta_e76(srgb_to_lab(flat[k]), pal_lab).argmin())
            self.assertEqual(int(idx.reshape(-1)[k]), expected)
        # sem dithering: a mesma cor de entrada sempre dá o mesmo índice
        twice = quantize_rgb(np.concatenate([img, img[::-1, ::-1]], axis=1), self.palette)
        np.testing.assert_array_equal(twice[:, :200], idx)
        np.testing.assert_array_equal(twice[:, 200:], idx[::-1, ::-1])

    def test_quantize_keeps_exact_palette_colors(self):
        rgb = self.palette.rgb()[None, :, :]
        np.testing.assert_array_equal(quantize_rgb(rgb, self.palette)[0], np.arange(64))


class PaletteFileTest(unittest.TestCase):
    def test_roundtrip_and_sha_stable(self):
        p = build_palette(_families())
        with tempfile.TemporaryDirectory() as tmp:
            path = Path(tmp) / "sub" / "blindtuner_v1.json"
            save_palette(p, path)
            raw = path.read_bytes()
            self.assertTrue(raw.endswith(b"\n"))
            self.assertNotIn(b"\r", raw)
            loaded = load_palette(path)
            save_palette(loaded, path)
            self.assertEqual(path.read_bytes(), raw)  # regravar não muda um byte
        self.assertEqual(loaded, p)
        self.assertEqual(loaded.sha256(), p.sha256())
        self.assertRegex(p.sha256(), r"^[0-9a-f]{64}$")
        changed = dataclasses.replace(p, colors=p.colors[:-1] + ("#010203",))
        self.assertNotEqual(changed.sha256(), p.sha256())

    def test_freeze_palette(self):
        p = build_palette(_families())
        frozen = freeze_palette(p)
        self.assertEqual((p.status, frozen.status), ("draft", "frozen"))
        self.assertEqual(frozen.colors, p.colors)
        self.assertEqual(frozen.sha256(), p.sha256())
        with self.assertRaises(dataclasses.FrozenInstanceError):
            frozen.status = "draft"
        self.assertIsInstance(frozen, Palette)


if __name__ == "__main__":
    unittest.main()
