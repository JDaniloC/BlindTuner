"""Receita `cena`: a ilustração cheia de uma cena animada, um bloco do bruto = um px, 180 x 320."""

import dataclasses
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


WIDE_PERIOD = 1530 / 320  # o bloco que o gerador entrega em 16:9 (2720 x 1530)


def make_wide(center: np.ndarray, *, columns=570) -> np.ndarray:
    """A cena vista mais larga: o miolo no meio e, dos lados, quadradinhos de 2 px nas cores da cena.

    A textura miúda é o que faz um erro de alinhamento de poucas colunas aparecer nos testes."""
    cores = np.array([WALL, DESK, COAT, LIPS], dtype=np.uint8)
    sorteio = np.random.default_rng(7).integers(0, len(cores), size=(160, columns // 2 + 1))
    sp = cores[sorteio].repeat(2, axis=0).repeat(2, axis=1)[:320, :columns].copy()
    margin = (columns - 180) // 2
    sp[:, margin : margin + 180] = center
    return sp


class WideTests(SceneBase):
    def save_wide(self, sprite: np.ndarray, name: str, *, zoom=1.0, shift=(0.0, 0.0), size=(2720, 1530)) -> str:
        """A imagem alargada como o gerador a devolve, com o miolo um pouco fora do lugar se pedido."""
        period = WIDE_PERIOD * zoom
        phase = ((size[0] - sprite.shape[1] * period) / 2 + shift[0], (size[1] - 320 * period) / 2 + shift[1])
        img = make_ai_render(sprite, period=(period, period), phase=phase, size=size, origin=(0, 0),
                             jpeg_quality=None, noise_sigma=0)
        rel = f"art_in/lote25/raw/{name}.png"
        (self.root / rel).parent.mkdir(parents=True, exist_ok=True)
        img.save(self.root / rel, compress_level=1)
        return rel

    def assert_sides(self, wide_rgba: np.ndarray, expected: np.ndarray, at_least=0.97):
        # a cor dos lados vem da paleta do miolo: compara-se onde cada bloco caiu, não o tom exato
        for sl in (slice(0, 195), slice(375, 570)):
            diff = np.abs(wide_rgba[:, sl, :3].astype(int) - expected[:, sl, :3].astype(int)).max(axis=2)
            self.assertGreaterEqual((diff <= 40).mean(), at_least)

    def test_the_center_stays_identical_and_the_sides_come_from_the_wide_image(self):
        center = make_scene()
        narrow = self.rgba(run(self.item(self.save(center, "cena")), self.ctx))
        self.ctx = dataclasses.replace(self.ctx, out_dir=self.root / "outro" / "pipeline")
        wide = make_wide(center)
        result = run(self.item(self.save(center, "cena"), lados=self.save_wide(wide, "larga")), self.ctx)
        rgba = self.rgba(result)
        self.assertEqual(rgba.shape, (320, 570, 4))
        self.assertTrue(np.array_equal(rgba[:, 195:375], narrow), "o miolo é o mesmo de antes, px a px")
        self.assert_sides(rgba, wide)
        self.assertTrue((rgba[..., 3] == 255).all())
        entry = result.entries["luz_desce"]
        self.assertEqual(entry["output"]["path"], "scene/luz_desce_570x320.png")
        self.assertEqual((entry["output"]["w"], entry["output"]["h"]), (570, 320))
        self.assertEqual(len(entry["source"]["files"]), 2, "o manifesto guarda as duas imagens")

    def save_sky_sides(self, center: np.ndarray) -> tuple[str, np.ndarray]:
        """Uma imagem larga com um azul nos lados que o miolo não tem."""
        wide = make_wide(center)
        sky = np.array((90, 140, 220, 255), dtype=np.uint8)
        for sl in (slice(0, 195), slice(375, 570)):
            wide[:, sl][wide[:, sl, 0] < 200] = sky
        return self.save_wide(wide, "ceu"), wide

    def test_the_sides_can_keep_colors_the_center_does_not_have(self):
        center = make_scene()
        narrow = self.rgba(run(self.item(self.save(center, "cena"), colors=56), self.ctx))
        self.ctx = dataclasses.replace(self.ctx, out_dir=self.root / "outro" / "pipeline")
        lados, wide = self.save_sky_sides(center)
        src = self.save(center, "cena")
        presos = self.rgba(run(self.item(src, "presos", lados=lados), self.ctx))
        result = run(self.item(src, lados=lados, cores_dos_lados=8), self.ctx)
        rgba = self.rgba(result)
        self.assert_sides(rgba, wide)
        sky = (wide[:, :195, 2] == 220)
        erro = lambda a: np.abs(a[:, :195, :3].astype(int)[sky] - (90, 140, 220)).max(axis=1).mean()  # noqa: E731
        self.assertGreater(erro(presos), 40, "só com as cores do miolo, o azul vira outra coisa")
        self.assertLess(erro(rgba), 8)
        self.assertTrue(np.array_equal(rgba[:, 195:375], narrow), "o miolo não muda")
        self.assertLessEqual(len(np.unique(rgba.reshape(-1, 4), axis=0)), 64)
        self.assertEqual(result.entries["luz_desce"]["params"]["cores_dos_lados"], 8)

    def test_a_scene_with_colors_to_spare_still_stops_at_the_limit(self):
        rows, cols = np.indices((320, 180))
        center = make_scene()
        center[..., 0] = (40 + (rows // 8) * 5 + (cols % 3) * 2).astype(np.uint8)  # mais tons do que a paleta leva
        center[..., 1] = (60 + (cols // 8) * 7).astype(np.uint8)
        wide = make_wide(center)
        rows, cols = np.indices((320, 570))
        lados = np.ones((320, 570), dtype=bool)
        lados[:, 195:375] = False
        wide[lados, 2] = (20 + (rows * 3 + cols) % 220)[lados].astype(np.uint8)
        src = self.save(center, "cena")
        rgba = self.rgba(run(self.item(src, lados=self.save_wide(wide, "cores"), cores_dos_lados=8), self.ctx))
        cores = lambda a: len(np.unique(a.reshape(-1, 4), axis=0))  # noqa: E731
        self.assertEqual(cores(rgba[:, 195:375]), 56)
        self.assertLessEqual(cores(rgba), 64)

    def test_the_colors_of_center_and_sides_fit_in_the_limit_of_a_scene(self):
        src = self.save(make_scene(), "cena")
        lados = self.save_wide(make_wide(make_scene()), "larga")
        with self.assertRaisesRegex(ValueError, "cores_dos_lados"):
            run(self.item(src, lados=lados, colors=64, cores_dos_lados=8), self.ctx)  # passa de 64
        entrada = run(self.item(src, lados=lados, cores_dos_lados=8), self.ctx).entries["luz_desce"]
        self.assertEqual(entrada["params"]["colors"], 56, "sem pedir, o miolo cede as cores")
        with self.assertRaisesRegex(ValueError, "cores_dos_lados"):
            run(self.item(src, colors=56, cores_dos_lados=8), self.ctx)  # sem imagem larga

    def test_a_center_slightly_moved_and_resized_is_found(self):
        center = make_scene()
        wide = make_wide(center)
        lados = self.save_wide(wide, "torta", zoom=0.99, shift=(11.0, -7.0))
        rgba = self.rgba(run(self.item(self.save(center, "cena"), lados=lados), self.ctx))
        self.assertEqual(rgba.shape, (320, 570, 4))
        self.assert_sides(rgba, wide, at_least=0.93)

    def test_a_wide_image_that_repainted_the_center_is_refused(self):
        other = make_scene(wall=DESK)
        other[40:200, 20:160] = LIPS
        lados = self.save_wide(make_wide(other), "outra")
        with self.assertRaisesRegex(ComponentesInesperados, "miolo"):
            run(self.item(self.save(make_scene(), "cena"), lados=lados), self.ctx)

    def test_a_wide_image_too_narrow_for_the_scene_is_refused(self):
        """4:3 no lugar de 16:9: faltaria desenho dos lados, e a borda sairia esticada em faixas."""
        base = self.save(make_scene(), "cena")
        lados = self.save_wide(make_wide(make_scene(), columns=420), "estreita", size=(2040, 1530))
        with self.assertRaisesRegex(ComponentesInesperados, "16:9"):
            run(self.item(base, lados=lados), self.ctx)
        self.assertIn("16:9", check_raw(self.root / lados, kind="scene", base=self.root / base).message)

    def test_magenta_left_on_the_sides_is_refused(self):
        wide = make_wide(make_scene())
        wide[:, :150] = (255, 0, 255, 255)
        lados = self.save_wide(wide, "magenta")
        with self.assertRaisesRegex(ComponentesInesperados, "magenta"):
            run(self.item(self.save(make_scene(), "cena"), lados=lados), self.ctx)

    def test_the_talking_variant_gets_the_very_same_sides(self):
        base = self.save(make_scene(), "seria")
        lados = self.save_wide(make_wide(make_scene()), "larga")
        neutral = self.rgba(run(self.item(base, lados=lados), self.ctx))
        edit = self.save(make_scene(mouth=OPEN), "falando")
        item = self.item(edit, "luz_desce_falando", base=base, region=list(MOUTH), lados=lados)
        talking = self.rgba(run(item, self.ctx))
        x, y, w, h = MOUTH
        outside = np.ones(neutral.shape[:2], dtype=bool)
        outside[y : y + h, 195 + x : 195 + x + w] = False
        self.assertTrue(np.array_equal(talking[outside], neutral[outside]), "fora da boca, nada treme")
        self.assertFalse(np.array_equal(talking[~outside], neutral[~outside]))

    def test_the_width_may_be_asked_and_must_leave_equal_sides(self):
        base = self.save(make_scene(), "cena")
        lados = self.save_wide(make_wide(make_scene(), columns=570), "larga")
        rgba = self.rgba(run(self.item(base, lados=lados, largura=320), self.ctx))
        self.assertEqual(rgba.shape, (320, 320, 4))
        with self.assertRaisesRegex(ValueError, "largura"):
            run(self.item(base, "outra", lados=lados, largura=321), self.ctx)

    def test_check_raw_compares_the_wide_image_with_the_approved_one(self):
        base = self.root / self.save(make_scene(), "cena")
        good = self.root / self.save_wide(make_wide(make_scene()), "larga")
        self.assertEqual(check_raw(good, kind="scene", base=base).message, "OK")
        other = make_scene(wall=DESK)
        other[40:200, 20:160] = LIPS
        bad = self.root / self.save_wide(make_wide(other), "outra")
        result = check_raw(bad, kind="scene", base=base)
        self.assertFalse(result.ok)
        self.assertIn("miolo", result.message)


if __name__ == "__main__":
    unittest.main()
