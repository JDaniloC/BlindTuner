"""Checagens sobre os sprites que o jogo usa (os PNGs versionados do pipeline)."""

import unittest

import numpy as np
from PIL import Image

from tests.support import REPO_ROOT

CHARACTER = REPO_ROOT / "godot" / "assets" / "sprites" / "pipeline" / "character"
# vermelho em que a quantização transforma o magenta do fundo preso na figura
FUNDO_PRESO = (0xE1, 0x1D, 0x48)


class SpritesVersionadosTest(unittest.TestCase):
    def test_no_character_sheet_keeps_background_trapped_in_the_figure(self):
        sujos = {}
        for path in sorted(CHARACTER.glob("*.png")):
            with Image.open(path) as img:
                a = np.array(img.convert("RGBA"))
            n = int(((a[..., 3] > 0) & (a[..., :3] == FUNDO_PRESO).all(axis=-1)).sum())
            if n:
                sujos[path.name] = n
        self.assertEqual(sujos, {})


if __name__ == "__main__":
    unittest.main()
