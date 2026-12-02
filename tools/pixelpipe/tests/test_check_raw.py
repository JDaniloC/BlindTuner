import shutil
import tempfile
import unittest
from pathlib import Path

import numpy as np
from PIL import Image

from pixelpipe.check_raw import CheckResult, check_raw
from tests.support import COARSE, FINE, corpus_file, legacy_sprite, make_ai_render, no_grid_render

SPRITE = legacy_sprite("reading_desk_56x48")


class CheckRawTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.good_arr = np.array(make_ai_render(SPRITE, period=(COARSE, COARSE)))

    def setUp(self):
        self.tmp = Path(tempfile.mkdtemp())
        self.addCleanup(shutil.rmtree, self.tmp, ignore_errors=True)

    def save(self, img, name="raw.png") -> Path:
        img = img if isinstance(img, Image.Image) else Image.fromarray(np.asarray(img, dtype=np.uint8))
        path = self.tmp / name
        img.save(path, compress_level=1)
        return path

    def assertRegenerar(self, path: Path, *needles: str) -> str:
        result = check_raw(path)
        self.assertIsInstance(result, CheckResult)
        self.assertFalse(result.ok)
        self.assertTrue(result.message.startswith("REGENERAR: "), result.message)
        for needle in needles:
            self.assertIn(needle, result.message)
        return result.message

    def test_check_raw_ok_on_good_sheet(self):
        result = check_raw(self.save(self.good_arr))
        self.assertEqual(result, CheckResult(True, "OK"))

    def test_check_raw_ok_on_real_arthur_sheet(self):
        self.assertEqual(check_raw(corpus_file("character_sheets/arthur.jpg")), CheckResult(True, "OK"))

    def test_check_raw_regenerar_on_1k_mentions_2k(self):
        small = make_ai_render(SPRITE, period=(COARSE, COARSE), size=(1376, 768))
        self.assertRegenerar(self.save(small), "1376x768", "regenerar em 2K")

    def test_check_raw_regenerar_on_gradient_background_mentions_magenta(self):
        ramp = np.linspace(0, 120, self.good_arr.shape[1], dtype=np.float32)[None, :, None]
        shaded = np.clip(self.good_arr.astype(np.float32) + ramp, 0, 255).astype(np.uint8)
        self.assertRegenerar(self.save(shaded), "#FF00FF", "chapado")

    def test_check_raw_regenerar_on_mixed_pixel_scales(self):
        coarse = self.good_arr
        for label, period, origin in (("fina", FINE, (260, 20)), ("8 px", 8.0, (175, 14))):
            with self.subTest(right_side=label):
                other = np.array(make_ai_render(SPRITE, period=(period, period), origin=origin))
                mixed = coarse.copy()
                mixed[:, 1376:] = other[:, 1376:]  # esquerda em blocos de 11,5 px, direita em outra escala
                self.assertRegenerar(self.save(mixed), "uma única escala de pixel")

    def test_check_raw_regenerar_on_small_fine_part_in_coarse_figure(self):
        part = np.array(make_ai_render(SPRITE[:24, :28], period=(FINE, FINE), origin=(260, 60)))
        mixed = self.good_arr.copy()
        mixed[:, 1376:] = part[:, 1376:]
        self.assertRegenerar(self.save(mixed), "uma única escala de pixel")

    def test_check_raw_regenerar_when_no_grid_mentions_uniform_square_blocks(self):
        self.assertRegenerar(self.save(no_grid_render(size=(2752, 1536))), "grade", "blocos de pixel quadrados")

    def test_check_raw_regenerar_when_subject_is_cut_by_the_edge(self):
        cut = make_ai_render(SPRITE, period=(COARSE, COARSE), origin=(-10, 10))
        self.assertRegenerar(self.save(cut), "borda", "15%")

    def test_check_raw_regenerar_on_real_transparency(self):
        rgba = np.dstack([self.good_arr, np.full(self.good_arr.shape[:2], 255, dtype=np.uint8)])
        rgba[:50, :50, 3] = 0
        self.assertRegenerar(self.save(Image.fromarray(rgba, "RGBA")), "transparência", "#FF00FF")

    def test_check_raw_regenerar_on_unreadable_file(self):
        path = self.tmp / "broken.png"
        path.write_bytes(b"isto nao e uma imagem")
        self.assertRegenerar(path, "não abre como imagem")

    def test_check_raw_missing_file_is_not_a_regenerar(self):
        with self.assertRaises(FileNotFoundError):
            check_raw(self.tmp / "nao_existe.png")


if __name__ == "__main__":
    unittest.main()
