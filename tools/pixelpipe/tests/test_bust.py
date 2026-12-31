"""Receita `bust`: o retrato grande das falas, um bloco do bruto = um px, quadro de 160 x 200."""

import shutil
import tempfile
import unittest
from pathlib import Path

import numpy as np
from PIL import Image

from pixelpipe.audit import audit_paths
from pixelpipe.errors import ComponentesInesperados
from pixelpipe.recipes import RECIPES, RunContext
from pixelpipe.recipes.bust import CANVAS_H, CANVAS_W, run
from tests.support import make_ai_render, palette_for

MAGENTA = (255, 0, 255)
PERIOD = 11.36  # o bloco que o gerador entrega a 1817 x 2272
SIZE = (1817, 2272)
HAIR, SKIN, SWEATER = (58, 40, 30, 255), (232, 172, 134, 255), (112, 24, 48, 255)
EYE, LIPS, TEETH = (64, 44, 34, 255), (190, 96, 80, 255), (240, 236, 224, 255)
SPECK = (30, 120, 60, 255)
LEFT, TOP = 13, 19  # onde o busto começa na grade: o mesmo lugar da arte aprovada


def make_bust(mouth=LIPS, *, width=143, height=CANVAS_H - TOP, speck=True) -> np.ndarray:
    """Busto sintético em blocos (RGBA): cabelo, rosto, olhos, boca e suéter até a base."""
    sp = np.zeros((height, width, 4), dtype=np.uint8)
    rows, cols = np.indices((height, width))
    cx = width // 2

    def ellipse(r0: int, c0: int, ry: int, rx: int) -> np.ndarray:
        return ((rows - r0) / ry) ** 2 + ((cols - c0) / rx) ** 2 <= 1.0

    sp[ellipse(55, cx, 55, 45)] = HAIR
    sp[ellipse(68, cx, 45, 33)] = SKIN
    sp[105:135, cx - 14 : cx + 14] = SKIN
    for row in range(132, height):
        half = min(width // 2 - 1, 30 + (row - 132) * 2)
        sp[row, cx - half : cx + half] = SWEATER
    sp[62:68, cx - 20 : cx - 10] = EYE
    sp[62:68, cx + 10 : cx + 20] = EYE
    sp[92:97, cx - 9 : cx + 9] = mouth
    # textura: sem ela as áreas lisas não dão borda de bloco para o detector de grade
    shaded = ((rows * 7 + cols * 13) % 5 == 0) & (sp[..., 3] > 0)
    sp[shaded, :3] = np.clip(sp[shaded, :3].astype(int) - 22, 0, 255).astype(np.uint8)
    if speck:
        sp[4:7, 2:5] = SPECK  # grão longe do busto
    return sp


PALETTE = palette_for(make_bust())


class BustBase(unittest.TestCase):
    def setUp(self):
        self.root = Path(tempfile.mkdtemp())
        self.ctx = RunContext(
            root=self.root,
            palette=PALETTE,
            out_dir=self.root / "godot" / "assets" / "sprites" / "pipeline",
            work_dir=self.root / "art_work" / "lote22",
            corpus=None,
        )

    def tearDown(self):
        shutil.rmtree(self.root, ignore_errors=True)

    def save(self, sprite: np.ndarray, name: str, *, period=PERIOD, size=SIZE, origin=(LEFT, TOP)) -> str:
        img = make_ai_render(sprite, period=(period, period), size=size, bg=MAGENTA, origin=origin, jpeg_quality=None, noise_sigma=0)
        rel = f"art_in/lote22/raw/{name}.png"
        (self.root / rel).parent.mkdir(parents=True, exist_ok=True)
        img.save(self.root / rel, compress_level=1)
        return rel

    def item(self, src: str, asset_id: str = "helena_calmo", **over) -> dict:
        return {"id": asset_id, "recipe": "bust", "src": src, **over}

    def rgba(self, result) -> np.ndarray:
        return np.array(Image.open(result.files[0]).convert("RGBA"))

    def colors(self, rgba: np.ndarray) -> set:
        return {tuple(c) for c in np.unique(rgba[rgba[..., 3] > 0][:, :3], axis=0)}


class BustTests(BustBase):
    def test_recipe_is_registered(self):
        self.assertIs(RECIPES["bust"], run)

    def test_one_block_becomes_one_pixel_in_a_160x200_canvas(self):
        sprite = make_bust()
        result = run(self.item(self.save(sprite, "calmo")), self.ctx)
        rgba = self.rgba(result)
        self.assertEqual(rgba.shape, (CANVAS_H, CANVAS_W, 4))
        self.assertEqual((CANVAS_W, CANVAS_H), (160, 200))
        self.assertEqual(set(np.unique(rgba[..., 3])), {0, 255}, "alfa só 0 ou 255")
        expected = sprite.copy()
        expected[4:7, 2:5] = 0  # o grão sai
        self.assertTrue(np.array_equal(rgba[TOP:, LEFT : LEFT + sprite.shape[1]], expected), "cada bloco no seu lugar, com a sua cor")
        entry = result.entries["helena_calmo"]
        self.assertEqual(entry["kind"], "bust")
        self.assertEqual(entry["status"], "candidate")
        self.assertEqual(entry["output"]["path"], "character/bust_helena_calmo_160x200.png")

    def test_an_expression_keeps_the_grid_and_the_palette_of_the_neutral_image(self):
        base = self.save(make_bust(), "calmo")
        neutral = self.rgba(run(self.item(base), self.ctx))
        # a edição volta com a boca aberta e uma cor que a neutra não tinha
        variant = self.save(make_bust(mouth=(200, 110, 90, 255)), "rindo")
        other = self.rgba(run(self.item(variant, "helena_rindo", base=base), self.ctx))
        self.assertLessEqual(self.colors(other), self.colors(neutral), "nenhuma cor nova de uma expressão para outra")
        outside_the_mouth = np.ones(neutral.shape[:2], dtype=bool)
        outside_the_mouth[TOP + 92 : TOP + 97] = False
        self.assertTrue(np.array_equal(other[outside_the_mouth], neutral[outside_the_mouth]), "o resto do rosto não treme")

    def test_an_expression_of_another_size_is_refused(self):
        base = self.save(make_bust(), "calmo")
        other = self.save(make_bust(), "rindo", size=(SIZE[0], SIZE[1] - 200))
        with self.assertRaises(ComponentesInesperados):
            run(self.item(other, "helena_rindo", base=base), self.ctx)

    def test_a_figure_that_does_not_fit_the_canvas_asks_for_bigger_pixels(self):
        wide = make_bust(width=180, height=230, speck=False)
        src = self.save(wide, "fina", period=9.085, origin=(10, 20))
        with self.assertRaisesRegex(ComponentesInesperados, "160x200"):
            run(self.item(src), self.ctx)

    def test_a_head_cut_by_the_top_edge_is_refused(self):
        src = self.save(make_bust(height=CANVAS_H, speck=False), "cortada", origin=(LEFT, 0))
        with self.assertRaisesRegex(ComponentesInesperados, "topo"):
            run(self.item(src), self.ctx)

    def test_the_audit_accepts_its_own_palette_but_not_too_many_colors(self):
        result = run(self.item(self.save(make_bust(), "calmo")), self.ctx)
        manifest = {"assets": result.entries}
        report = audit_paths(result.files, palette=palette_for(np.zeros((1, 1, 4), dtype=np.uint8)), manifest=manifest)
        self.assertEqual([f.code for f in report.findings if f.severity == "error"], [], "a paleta é da pessoa, não a do jogo")
        noisy = self.rgba(result)
        solid = noisy[..., 3] > 0
        noisy[solid, 0] = np.arange(solid.sum()) % 97
        noisy[solid, 1] = 40
        noisy[solid, 2] = 40
        Image.fromarray(noisy, "RGBA").save(result.files[0])
        report = audit_paths(result.files, palette=PALETTE, manifest=manifest)
        self.assertIn("PALETA_ABERTA", [f.code for f in report.findings if f.severity == "error"])


if __name__ == "__main__":
    unittest.main()
