import tempfile
import unittest
from pathlib import Path

import numpy as np

from pixelpipe.errors import Warn
from pixelpipe.grid import GridResult
from pixelpipe.recipes import character_sheet, floor_atlas, prop
from pixelpipe.recipes.common import cleanup_options, grid_record, grid_warn, palette_record, peel_halo, recolor_rgb, relative_to_root
from tests.support import COARSE, legacy_sprite, palette_for

HALO = (180, 0, 170)  # o brilho que o gerador deixa em volta da silhueta: entre o magenta e o contorno


class CleanupTests(unittest.TestCase):
    def _framed(self):
        """Quadrado 6x6 de contorno escuro, com um anel de halo em volta e um bloco magenta preso no miolo."""
        rgb = np.full((12, 12, 3), (255, 0, 255), dtype=np.uint8)
        alpha = np.zeros((12, 12), dtype=bool)
        rgb[2:10, 2:10], alpha[2:10, 2:10] = HALO, True
        rgb[3:9, 3:9] = (26, 18, 12)
        rgb[5, 5] = HALO
        return rgb, alpha

    def test_peel_halo_removes_only_the_tinted_blocks_that_touch_the_background(self):
        rgb, alpha = self._framed()
        out = peel_halo(rgb, alpha)
        expected = np.zeros((12, 12), dtype=bool)
        expected[3:9, 3:9] = True
        self.assertTrue((out == expected).all(), "o anel saiu e o bloco preso dentro do contorno ficou")
        self.assertTrue(alpha[2, 2], "a máscara de entrada não é alterada")

    def test_peel_halo_leaves_wine_and_pink_art_colours_alone(self):
        rgb = np.full((6, 6, 3), (255, 0, 255), dtype=np.uint8)
        alpha = np.zeros((6, 6), dtype=bool)
        alpha[1:5, 1:5] = True
        for colour in ((105, 23, 46), (66, 8, 32), (210, 141, 119), (110, 150, 189)):
            with self.subTest(colour=colour):
                rgb[1:5, 1:5] = colour
                self.assertTrue((peel_halo(rgb, alpha) == alpha).all())

    def test_recolor_moves_every_block_near_a_source_to_its_target(self):
        rgb = np.array([[(236, 153, 106), (240, 150, 110), (200, 110, 80), (105, 23, 46)]], dtype=np.uint8)
        out = recolor_rgb(rgb, {"#EB996A": "#F0BE9D", "#69172E": "#722D23"}, 14)
        self.assertEqual([tuple(int(v) for v in c) for c in out[0]], [(240, 190, 157), (240, 190, 157), (200, 110, 80), (114, 45, 35)])
        self.assertEqual(tuple(int(v) for v in rgb[0, 0]), (236, 153, 106), "a entrada não é alterada")

    def test_recolor_picks_the_nearest_source_when_two_are_within_reach(self):
        rgb = np.array([[(108, 100, 100)]], dtype=np.uint8)
        out = recolor_rgb(rgb, {"#646464": "#000000", "#6E6464": "#FFFFFF"}, 20)
        self.assertEqual(tuple(int(v) for v in out[0, 0]), (255, 255, 255))

    def test_cleanup_options_reads_and_validates_the_item(self):
        self.assertEqual(cleanup_options({}), (False, {}, 14))
        item = {"peel_halo": True, "recolor": {"#EB996A": "#F0BE9D"}, "recolor_tol": 9}
        self.assertEqual(cleanup_options(item), (True, {"#EB996A": "#F0BE9D"}, 9))
        for bad in ({"peel_halo": 1}, {"recolor": ["#EB996A"]}, {"recolor": {"EB996A": "#F0BE9D"}},
                    {"recolor": {"#EB996A": "pele"}}, {"recolor_tol": -1}, {"recolor_tol": 2.5}, {"recolor_tol": True}):
            with self.subTest(bad=bad):
                with self.assertRaises(ValueError):
                    cleanup_options(bad)


class RecipeHelpersTests(unittest.TestCase):
    def test_grid_record_rounds_like_the_manifest_blocks(self):
        grid = GridResult("grossa", "prior", 11.466712, 11.466788, 0.0, 0.0, 20.04, 19.96, 240, 134)
        self.assertEqual(
            grid_record(grid),
            {"cls": "grossa", "mode": "prior", "bx": 11.4667, "by": 11.4668, "z_x": 20.0, "z_y": 20.0},
        )
        self.assertTrue(all(isinstance(v, float) for k, v in grid_record(grid).items() if k not in ("cls", "mode")))
        free = GridResult(None, "free", COARSE, COARSE, 0.0, 0.0, 12.0, 12.0, 10, 10)
        self.assertEqual((grid_record(free)["cls"], grid_record(free)["mode"]), (None, "free"))

    def test_palette_record_has_name_version_and_sha(self):
        pal = palette_for(legacy_sprite("reading_desk_56x48"))
        self.assertEqual(palette_record(pal), {"name": pal.name, "version": pal.version, "sha256": pal.sha256()})

    def test_relative_to_root_is_posix_inside_and_unchanged_outside(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp) / "repo"
            (root / "art_in").mkdir(parents=True)
            self.assertEqual(relative_to_root(root / "art_in" / "x.png", root), "art_in/x.png")
            outside = Path(tmp) / "fora" / "y.png"
            self.assertEqual(relative_to_root(outside, root), outside.as_posix())

    def test_grid_warn_splits_code_and_message(self):
        self.assertEqual(grid_warn("Z_BAIXO: z baixo na imagem"), Warn("Z_BAIXO", "z baixo na imagem"))

    def test_recipes_share_the_helpers_instead_of_copies(self):
        for module in (prop, character_sheet, floor_atlas):
            with self.subTest(module=module.__name__):
                self.assertFalse(hasattr(module, "_relative"))
        self.assertFalse(hasattr(floor_atlas, "_warn"))


if __name__ == "__main__":
    unittest.main()
