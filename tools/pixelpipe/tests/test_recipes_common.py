import tempfile
import unittest
from pathlib import Path

from pixelpipe.errors import Warn
from pixelpipe.grid import GridResult
from pixelpipe.recipes import character_sheet, floor_atlas, prop
from pixelpipe.recipes.common import grid_record, grid_warn, palette_record, relative_to_root
from tests.support import COARSE, legacy_sprite, palette_for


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
