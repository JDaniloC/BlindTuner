import shutil
import tempfile
import unittest
from pathlib import Path

import numpy as np
from PIL import Image

from pixelpipe.background import estimate_bg, keyout
from pixelpipe.check_raw import EDGE_MIN_PIXELS, EDGE_PX, CheckResult, check_raw
from tests.support import COARSE, FINE, corpus_file, legacy_sprite, make_ai_render, no_grid_render
from tests.test_bust import LEFT, MAGENTA, PERIOD, SIZE, TOP, make_bust
from tests.test_character_sheet import _sheet_image

SPRITE = legacy_sprite("reading_desk_56x48")
PROP = {"kind": "prop"}  # as imagens sintéticas com um único móvel são o caso `--kind prop`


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

    def assertRegenerar(self, path: Path, *needles: str, **kwargs) -> str:
        result = check_raw(path, **kwargs)
        self.assertIsInstance(result, CheckResult)
        self.assertFalse(result.ok)
        self.assertTrue(result.message.startswith("REGENERAR: "), result.message)
        for needle in needles:
            self.assertIn(needle, result.message)
        return result.message

    def test_check_raw_ok_on_good_sheet(self):
        result = check_raw(self.save(self.good_arr), **PROP)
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
                self.assertRegenerar(self.save(mixed), "uma única escala de pixel", views=2)

    def test_check_raw_regenerar_on_small_fine_part_in_coarse_figure(self):
        part = np.array(make_ai_render(SPRITE[:24, :28], period=(FINE, FINE), origin=(260, 60)))
        mixed = self.good_arr.copy()
        mixed[:, 1376:] = part[:, 1376:]
        self.assertRegenerar(self.save(mixed), "uma única escala de pixel", views=2)

    def test_check_raw_regenerar_when_no_grid_mentions_uniform_square_blocks(self):
        self.assertRegenerar(self.save(no_grid_render(size=(2752, 1536))), "grade", "blocos de pixel quadrados", views=1)

    def test_check_raw_regenerar_when_subject_is_cut_by_the_edge(self):
        cut = make_ai_render(SPRITE, period=(COARSE, COARSE), origin=(-10, 10))
        self.assertRegenerar(self.save(cut), "borda", "15%", **PROP)

    # --- tipo de imagem (--kind) e componentes -------------------------------------------

    def test_check_raw_default_kind_is_character_sheet_with_four_views(self):
        sheet = self.save(_sheet_image())
        self.assertEqual(check_raw(sheet), CheckResult(True, "OK"))
        self.assertEqual(check_raw(sheet, kind="character", views=4), CheckResult(True, "OK"))
        self.assertRegenerar(sheet, "4 figuras", "3", views=3)  # pediu 3 vistas e há 4: avisa as duas contagens
        self.assertRegenerar(sheet, "1 figura", **PROP)

    def test_check_raw_character_sheet_with_a_missing_view_is_regenerar(self):
        arr = np.array(_sheet_image())
        arr[:, 1500:] = arr[0, 0]  # apaga a 3a e a 4a vista (fundo chapado)
        self.assertRegenerar(self.save(arr), "2 figuras", "4 vistas")

    def _framed(self, arr: np.ndarray) -> np.ndarray:
        """Escurece uma moldura de 3 px na borda de baixo e na direita (defeito do gerador)."""
        out = np.array(arr).astype(np.int16)
        out[-3:] -= 15
        out[:-3, -3:] -= 15
        return np.clip(out, 0, 255).astype(np.uint8)

    def test_check_raw_ignores_thin_generator_frame_on_the_edges(self):
        framed = self._framed(_sheet_image())
        self.assertTrue(keyout(framed, estimate_bg(framed)).alpha[-1].all(), "a moldura sintética precisa sobreviver ao keyout")
        self.assertEqual(check_raw(self.save(framed)), CheckResult(True, "OK"))

    def test_check_raw_cut_figure_is_still_regenerar_with_the_frame(self):
        cut = make_ai_render(SPRITE, period=(COARSE, COARSE), origin=(-10, 10))
        self.assertRegenerar(self.save(self._framed(cut)), "borda", "15%", **PROP)

    def _sheet_with_blob(self, side: int) -> np.ndarray:
        """Folha de 4 vistas mais um quadrado cinza `side`x`side` px solto no fundo, longe das figuras e da borda."""
        arr = np.array(_sheet_image())
        region = arr[1300 : 1300 + side, 1200 : 1200 + side]
        self.assertLess(int(np.abs(region.astype(int) - arr[0, 0].astype(int)).max()), 24)  # a área escolhida é só fundo (com ruído)
        arr[1300 : 1300 + side, 1200 : 1200 + side] = (128, 128, 128)
        return arr

    def test_check_raw_character_counts_a_blob_the_recipe_would_count(self):
        # 50x50 = 2500 px >= MIN_AREA_PX (2000), mas < 5% da maior figura: a receita `character_sheet`
        # conta 5 figuras e recusa; o check-raw tem que avisar antes, nunca ser mais permissivo que ela
        message = self.assertRegenerar(self.save(self._sheet_with_blob(50)), "5 figuras", "4 figuras")
        self.assertIn("4 vistas", message)

    def test_check_raw_character_ignores_a_blob_below_the_recipe_min_area(self):
        self.assertEqual(check_raw(self.save(self._sheet_with_blob(40))), CheckResult(True, "OK"))  # 1600 px < 2000

    def test_check_raw_off_class_grid_is_regenerar_unless_kind_is_prop(self):
        off_class = self.save(make_ai_render(SPRITE, period=(9.1, 9.1), origin=(40, 30)))
        for kind in ("character", "floor"):
            with self.subTest(kind=kind):
                message = self.assertRegenerar(off_class, "fora das classes conhecidas", "240 ou 480 colunas", "--kind prop", "uniformes e quadrados", kind=kind, views=1)
                self.assertIn("blocos de pixel uniformes e quadrados", message)
        self.assertEqual(check_raw(off_class, kind="prop"), CheckResult(True, "OK"))

    def test_check_raw_prop_with_two_subjects_is_regenerar(self):
        two = np.zeros((48, 130, 4), dtype=np.uint8)
        two[:, :56], two[:, 70:126] = SPRITE, SPRITE
        path = self.save(make_ai_render(two, period=(COARSE, COARSE), origin=(20, 10)))
        self.assertRegenerar(path, "2 figuras", "único sujeito", **PROP)

    def test_check_raw_prop_ignores_specks_below_five_percent_of_the_subject(self):
        arr = self.good_arr.copy()
        arr[1400:1412, 2500:2512] = (250, 250, 20)  # 12x12 px de sujeira solta
        self.assertEqual(check_raw(self.save(arr), **PROP), CheckResult(True, "OK"))

    def test_check_raw_tiny_blob_is_not_a_subject(self):
        arr = np.empty((1536, 2752, 3), dtype=np.uint8)
        arr[:] = (255, 0, 255)
        arr[760:768, 1370:1378] = (40, 160, 60)  # um bloco de 8x8 px: dava para passar como sujeito
        for kind in ("character", "prop"):
            with self.subTest(kind=kind):
                self.assertRegenerar(self.save(arr), "pequeno demais", kind=kind, views=1)

    def test_check_raw_small_subject_below_two_percent_of_the_frame_is_regenerar(self):
        small = make_ai_render(SPRITE[:20, :24], period=(COARSE, COARSE), origin=(100, 50))
        self.assertRegenerar(self.save(small), "pequeno demais", **PROP)

    def test_check_raw_figure_clipped_by_one_pixel_is_regenerar_even_with_few_contact_pixels(self):
        sprite = np.zeros((84, 60, 4), dtype=np.uint8)
        sprite[4:] = (120, 80, 50, 255)  # corpo
        sprite[:4, 29] = (230, 180, 150, 255)  # antena de 1 bloco (~6 px) de largura no topo
        clipped = make_ai_render(sprite, period=(FINE, FINE), phase=(0.0, 1.0), origin=(200, 0))  # o topo cai na linha 1 da imagem
        arr = np.array(clipped)
        contact = int(keyout(arr, estimate_bg(arr)).alpha[:EDGE_PX].sum())
        self.assertGreater(contact, 0)
        self.assertLess(contact, EDGE_MIN_PIXELS)  # abaixo da tolerância antiga de 20 px: antes passava
        self.assertRegenerar(self.save(clipped), "borda", "15%", **PROP)

    def test_check_raw_floor_kind_skips_component_checks(self):
        two = np.zeros((48, 130, 4), dtype=np.uint8)
        two[:, :56], two[:, 70:126] = SPRITE, SPRITE
        path = self.save(make_ai_render(two, period=(COARSE, COARSE), origin=(20, 10)))
        self.assertEqual(check_raw(path, kind="floor"), CheckResult(True, "OK"))

    def test_check_raw_rejects_unknown_kind_and_views(self):
        path = self.save(self.good_arr)
        with self.assertRaises(ValueError):
            check_raw(path, kind="cenario")
        with self.assertRaises(ValueError):
            check_raw(path, views=0)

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


class BustCheckTests(unittest.TestCase):
    """`--kind bust`: o retrato encosta na base de propósito; a cabeça não pode encostar no topo."""

    def setUp(self):
        self.tmp = Path(tempfile.mkdtemp())
        self.addCleanup(shutil.rmtree, self.tmp, ignore_errors=True)

    def save(self, sprite, *, period=PERIOD, origin=(LEFT, TOP)) -> Path:
        path = self.tmp / "busto.png"
        make_ai_render(sprite, period=(period, period), size=SIZE, bg=MAGENTA, origin=origin, jpeg_quality=None, noise_sigma=0).save(path, compress_level=1)
        return path

    def test_a_bust_cut_by_the_bottom_edge_is_ok(self):
        self.assertEqual(check_raw(self.save(make_bust(speck=False)), kind="bust"), CheckResult(True, "OK"))

    def test_a_head_cut_by_the_top_edge_asks_again(self):
        result = check_raw(self.save(make_bust(height=200, speck=False), origin=(LEFT, 0)), kind="bust")
        self.assertFalse(result.ok)
        self.assertIn("topo", result.message)

    def test_shoulders_cut_by_the_sides_ask_again(self):
        # lado a lado na conversa, um ombro cortado aparece como um risco reto no meio da tela
        result = check_raw(self.save(make_bust(width=160, speck=False), origin=(2, TOP)), kind="bust")
        self.assertFalse(result.ok)
        self.assertIn("laterais", result.message)

    def test_pixels_too_small_for_the_canvas_ask_again(self):
        result = check_raw(self.save(make_bust(width=180, height=230, speck=False), period=9.085, origin=(10, 20)), kind="bust")
        self.assertFalse(result.ok)
        self.assertIn("160x200", result.message)


if __name__ == "__main__":
    unittest.main()
