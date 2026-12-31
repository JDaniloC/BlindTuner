"""Receita `cena`: a ilustração cheia de uma cena animada, um bloco do bruto = um px, 180 x 320."""

import shutil
import tempfile
import unittest
from pathlib import Path

import numpy as np
from PIL import Image

from pixelpipe.audit import audit_paths
from pixelpipe.check_raw import check_raw
from pixelpipe.errors import ComponentesInesperados
from pixelpipe.recipes import RECIPES, RunContext
from pixelpipe.recipes.cena import run
from tests.support import make_ai_render, palette_for

PERIOD = 8.5  # o bloco que o gerador entrega a 1530 x 2720
SIZE = (1530, 2720)
WALL, DESK, COAT = (150, 170, 140, 255), (170, 120, 80, 255), (230, 232, 236, 255)
LIPS, OPEN = (190, 96, 80, 255), (70, 24, 30, 255)
MOUTH = (78, 132, 24, 8)  # x, y, largura, altura em px de arte


def make_scene(mouth=LIPS, *, width=180, height=320, wall=WALL) -> np.ndarray:
    """Cena sintética opaca: parede, mesa, jaleco e a boca, com textura para a grade aparecer."""
    sp = np.zeros((height, width, 4), dtype=np.uint8)
    sp[:] = wall
    rows, cols = np.indices((height, width))
    sp[height * 3 // 4 :] = DESK
    sp[height // 2 : height * 3 // 4, width // 4 : width * 3 // 4] = COAT
    x, y, w, h = MOUTH
    sp[y : y + h, x : x + w] = mouth
    shaded = (rows * 7 + cols * 13) % 5 == 0
    sp[shaded, :3] = np.clip(sp[shaded, :3].astype(int) - 24, 0, 255).astype(np.uint8)
    return sp


PALETTE = palette_for(make_scene())


class SceneBase(unittest.TestCase):
    def setUp(self):
        self.root = Path(tempfile.mkdtemp())
        self.ctx = RunContext(
            root=self.root,
            palette=PALETTE,
            out_dir=self.root / "godot" / "assets" / "sprites" / "pipeline",
            work_dir=self.root / "art_work" / "lote20",
            corpus=None,
        )

    def tearDown(self):
        shutil.rmtree(self.root, ignore_errors=True)

    def save(self, sprite: np.ndarray, name: str, *, period=PERIOD, size=SIZE) -> str:
        img = make_ai_render(sprite, period=(period, period), size=size, origin=(0, 0), jpeg_quality=None, noise_sigma=0)
        rel = f"art_in/lote20/raw/{name}.png"
        (self.root / rel).parent.mkdir(parents=True, exist_ok=True)
        img.save(self.root / rel, compress_level=1)
        return rel

    def item(self, src: str, asset_id: str = "luz_desce", **over) -> dict:
        return {"id": asset_id, "recipe": "cena", "src": src, **over}

    def rgba(self, result) -> np.ndarray:
        return np.array(Image.open(result.files[0]).convert("RGBA"))


class SceneTests(SceneBase):
    def test_recipe_is_registered(self):
        self.assertIs(RECIPES["cena"], run)

    def test_one_block_becomes_one_pixel_and_the_picture_is_opaque(self):
        sprite = make_scene()
        result = run(self.item(self.save(sprite, "cena")), self.ctx)
        rgba = self.rgba(result)
        self.assertEqual(rgba.shape, (320, 180, 4))
        self.assertTrue(np.array_equal(rgba, sprite), "cada bloco no seu lugar, com a sua cor, sem recorte de fundo")
        entry = result.entries["luz_desce"]
        self.assertEqual(entry["kind"], "scene")
        self.assertEqual(entry["status"], "candidate")
        self.assertEqual(entry["output"]["path"], "scene/luz_desce_180x320.png")

    def test_a_variant_takes_only_the_region_from_the_edit(self):
        base = self.save(make_scene(), "seria")
        neutral = self.rgba(run(self.item(base), self.ctx))
        # o gerador repinta também o que não foi pedido; a parede vem de outra cor da paleta, para a colagem da
        # edição inteira não passar despercebida
        edit = self.save(make_scene(mouth=OPEN, wall=DESK), "falando")
        item = self.item(edit, "luz_desce_falando", base=base, region=list(MOUTH))
        talking = self.rgba(run(item, self.ctx))
        x, y, w, h = MOUTH
        outside = np.ones(neutral.shape[:2], dtype=bool)
        outside[y : y + h, x : x + w] = False
        self.assertTrue(np.array_equal(talking[outside], neutral[outside]), "fora da boca, nada treme")
        self.assertFalse(np.array_equal(talking[y : y + h, x : x + w], neutral[y : y + h, x : x + w]))
        colors = lambda a: {tuple(c) for c in a.reshape(-1, 4)}  # noqa: E731
        self.assertLessEqual(colors(talking), colors(neutral), "a variação usa a paleta da base")

    def test_a_base_without_a_region_is_refused(self):
        base = self.save(make_scene(), "seria")
        with self.assertRaisesRegex(ValueError, "region"):
            run(self.item(self.save(make_scene(mouth=OPEN), "falando"), base=base), self.ctx)

    def test_a_region_without_a_base_is_refused(self):
        with self.assertRaisesRegex(ValueError, "base"):
            run(self.item(self.save(make_scene(), "seria"), region=list(MOUTH)), self.ctx)

    def test_a_region_outside_the_picture_is_refused(self):
        base = self.save(make_scene(), "seria")
        with self.assertRaisesRegex(ValueError, "region"):
            run(self.item(self.save(make_scene(mouth=OPEN), "falando"), base=base, region=[170, 310, 20, 20]), self.ctx)

    def test_another_art_resolution_is_refused(self):
        src = self.save(make_scene(width=153, height=272), "grossa", period=10.0)
        with self.assertRaisesRegex(ComponentesInesperados, "180x320"):
            run(self.item(src), self.ctx)

    def test_check_raw_accepts_the_scene_and_refuses_another_resolution(self):
        good = self.root / self.save(make_scene(), "cena")
        self.assertEqual(check_raw(good, kind="scene").message, "OK")
        coarse = self.root / self.save(make_scene(width=153, height=272), "grossa", period=10.0)
        result = check_raw(coarse, kind="scene")
        self.assertFalse(result.ok)
        self.assertIn("180x320", result.message)

    def test_check_raw_refuses_a_magenta_background_in_a_scene(self):
        src = self.root / self.save(make_scene(wall=(255, 0, 255, 255)), "magenta")
        result = check_raw(src, kind="scene")
        self.assertFalse(result.ok)
        self.assertIn("sem fundo magenta", result.message)

    def test_check_raw_asks_an_opaque_scene_when_it_comes_with_transparency(self):
        src = self.root / "art_in/lote20/raw/furada.png"
        src.parent.mkdir(parents=True, exist_ok=True)
        picture = Image.new("RGBA", (1530, 2720), (150, 170, 140, 255))
        picture.paste((0, 0, 0, 0), (0, 0, 400, 400))
        picture.save(src)
        result = check_raw(src, kind="scene")
        self.assertFalse(result.ok)
        self.assertIn("sem fundo magenta", result.message)

    def test_the_audit_accepts_the_scene_but_not_holes_or_too_many_colors(self):
        result = run(self.item(self.save(make_scene(), "cena")), self.ctx)
        manifest = {"assets": result.entries}
        other = palette_for(np.zeros((1, 1, 4), dtype=np.uint8))
        report = audit_paths(result.files, palette=other, manifest=manifest)
        self.assertEqual([f.code for f in report.findings if f.severity != "info"], [], "a paleta é da cena")
        holed = self.rgba(result)
        holed[0, 0, 3] = 0
        Image.fromarray(holed, "RGBA").save(result.files[0])
        report = audit_paths(result.files, palette=other, manifest=manifest)
        self.assertIn("CENA_COM_FURO", [f.code for f in report.findings if f.severity == "error"])
        noisy = self.rgba(result)
        noisy[..., 3] = 255
        noisy[..., 0] = np.arange(noisy[..., 0].size).reshape(noisy.shape[:2]) % 97
        Image.fromarray(noisy, "RGBA").save(result.files[0])
        report = audit_paths(result.files, palette=other, manifest=manifest)
        self.assertIn("PALETA_ABERTA", [f.code for f in report.findings if f.severity == "error"])


if __name__ == "__main__":
    unittest.main()
