"""Receita `portrait`: busto de frente -> 98 x 98 px, um bloco por px, cabeça de 64, topo da boina na linha 12."""

import shutil
import tempfile
import unittest
from pathlib import Path

import numpy as np
from PIL import Image

from pixelpipe.audit import audit_png
from pixelpipe.batch import run_batch
from pixelpipe.errors import ComponentesInesperados
from pixelpipe.manifest import load_manifest, validate_manifest
from pixelpipe.recipes import RECIPES, RunContext
from pixelpipe.recipes.portrait import FRAME_BLOCKS, HEAD_BLOCKS, HEAD_TOP_ROW, OUTPUT_PX, run
from tests.support import COARSE, make_ai_render, palette_for

MAGENTA = (255, 0, 255)
BERET, SKIN, GLASS = (110, 88, 70, 255), (214, 160, 128, 255), (40, 40, 70, 255)
MUSTACHE, COAT, DROP = (245, 245, 240, 255), (74, 46, 32, 255), (110, 150, 190, 255)
SPECK = (200, 40, 40, 255)
CRIMSON, FRINGE = (225, 29, 72, 255), (221, 3, 225, 255)  # o resto do fundo cai no carmim da paleta


def make_bust(f: float = 1.0, *, drop_at: tuple[int, int] | None = None) -> np.ndarray:
    """Busto sintético de frente em blocos (RGBA): boina, rosto com óculos e bigode, mandíbula que afina,
    pescoço (a linha mais estreita) e ombros que se abrem até o corte reto. `f` = 1 dá uma cabeça de 55 blocos."""

    def r(v: float) -> int:
        return int(round(v * f))

    height, width = r(76), r(86)
    sp = np.zeros((height, width, 4), dtype=np.uint8)
    cx = width // 2

    def band(r0: int, r1: int, half: int, color) -> None:
        sp[r0:r1, cx - half : cx + half] = color

    band(0, r(26), r(24), BERET)
    band(r(26), r(48), r(22), SKIN)
    jaw = max(1, r(55) - r(48))
    for i, row in enumerate(range(r(48), r(55))):
        band(row, row + 1, r(22) - (r(22) - r(15)) * (i + 1) // jaw, SKIN)
    band(r(55), r(61), r(13), COAT)
    shoulders = r(76) - r(61)
    for i, row in enumerate(range(r(61), r(76))):
        band(row, row + 1, r(15) + (r(43) - r(15)) * (i + 1) // shoulders, COAT)
    band(r(30), r(34), r(18), GLASS)
    band(r(40), r(43), r(8), MUSTACHE)
    # Textura: um bloco em cada cinco fica um tom mais escuro. Sem isso as áreas lisas não dão borda de bloco
    # suficiente e o detector de grade não confirma a classe (a arte de verdade tem detalhe em toda parte).
    rows, cols = np.indices(sp.shape[:2])
    shaded = ((rows * 7 + cols * 13) % 5 == 0) & (sp[..., 3] > 0)
    sp[shaded, :3] = np.clip(sp[shaded, :3].astype(int) - 22, 0, 255).astype(np.uint8)
    if drop_at is not None:
        row, col = drop_at
        sp[row : row + 7, col : col + 6] = DROP  # 6 x 7 blocos do bruto = cerca de 3 x 4 blocos finais, com 1 de miolo dentro do contorno
    return sp


PALETTE = palette_for(np.concatenate([make_bust(drop_at=(14, 70)).reshape(-1, 4), np.array([SPECK, CRIMSON], dtype=np.uint8)]))


def _opaque(rgba: np.ndarray) -> np.ndarray:
    return rgba[..., 3] > 0


class PortraitBase(unittest.TestCase):
    def setUp(self):
        self.root = Path(tempfile.mkdtemp())
        self.ctx = RunContext(
            root=self.root,
            palette=PALETTE,
            out_dir=self.root / "godot" / "assets" / "sprites" / "pipeline",
            work_dir=self.root / "art_work" / "lote04",
            corpus=None,
        )

    def tearDown(self):
        shutil.rmtree(self.root, ignore_errors=True)

    def save(self, sprite: np.ndarray, name: str = "retrato_idle.png", *, origin=(77, 35), size=(2752, 1536)) -> str:
        img = make_ai_render(sprite, period=(COARSE, COARSE), size=size, bg=MAGENTA, origin=origin, jpeg_quality=None, noise_sigma=0)
        rel = f"art_in/lote04/raw/{name}"
        (self.root / rel).parent.mkdir(parents=True, exist_ok=True)
        img.save(self.root / rel, compress_level=1)
        return rel

    def item(self, src: str, **over) -> dict:
        item = {"id": "portrait_idle", "recipe": "portrait", "src": src, "output": "character/portrait_idle.png"}
        item.update(over)
        return item

    def rgba(self, result) -> np.ndarray:
        return np.array(Image.open(result.files[0]).convert("RGBA"))


class ContractTests(PortraitBase):
    def test_recipe_is_registered(self):
        self.assertIs(RECIPES["portrait"], run)

    def test_output_is_98x98_rgba_in_the_palette(self):
        result = run(self.item(self.save(make_bust())), self.ctx)
        rgba = self.rgba(result)
        self.assertEqual(rgba.shape, (OUTPUT_PX, OUTPUT_PX, 4))
        self.assertEqual(OUTPUT_PX, 98)
        self.assertEqual(set(np.unique(rgba[..., 3])), {0, 255}, "alfa só 0 ou 255")
        opaque = rgba[_opaque(rgba)][:, :3]
        colors = {tuple(c) for c in np.unique(opaque, axis=0)}
        self.assertLessEqual(colors, {tuple(c) for c in PALETTE.rgb()}, "só cores da paleta")
        entry = result.entries["portrait_idle"]
        self.assertEqual(entry["kind"], "portrait")
        self.assertEqual((entry["output"]["w"], entry["output"]["h"]), (98, 98))
        self.assertEqual(entry["status"], "candidate")

    def test_the_head_lands_with_the_beret_on_row_12_and_the_chin_on_row_75(self):
        rgba = self.rgba(run(self.item(self.save(make_bust())), self.ctx))
        blocks = _opaque((rgba))
        rows = np.flatnonzero(blocks.any(axis=1))
        self.assertEqual(int(rows[0]), HEAD_TOP_ROW, "topo da boina")
        self.assertEqual(HEAD_TOP_ROW + HEAD_BLOCKS - 1, 75)
        widths = blocks.sum(axis=1)
        neck = 66 + int(np.argmin(widths[66:90]))  # a linha mais estreita depois da mandíbula
        self.assertLessEqual(abs(neck - 75), 2, f"pescoço na linha {neck}")
        self.assertEqual(int(rows[-1]), FRAME_BLOCKS - 1, "o peito é cortado no fim do quadro")

    def test_the_head_axis_is_the_middle_of_the_frame(self):
        blocks = _opaque((self.rgba(run(self.item(self.save(make_bust())), self.ctx))))
        for row in (20, 40, 50):
            cols = np.flatnonzero(blocks[row])
            self.assertLessEqual(abs(int(cols[0]) + int(cols[-1]) + 1 - FRAME_BLOCKS), 1, f"linha {row}: cabeça simétrica em volta do meio")

    def test_the_outline_closes_every_edge_including_the_cut_ones(self):
        rgba = self.rgba(run(self.item(self.save(make_bust())), self.ctx))
        blocks = (rgba)
        opaque = _opaque(blocks)
        outline = (blocks[..., :3] == np.array(PALETTE.rgb()[PALETTE.colors.index(PALETTE.system["outline_espresso"])])).all(axis=-1)
        padded = np.pad(opaque, 1, constant_values=False)
        touches_empty = ~(padded[:-2, 1:-1] & padded[2:, 1:-1] & padded[1:-1, :-2] & padded[1:-1, 2:])
        edge = opaque & touches_empty
        self.assertTrue(outline[edge].all(), "todo bloco de borda (e do corte reto) é contorno #1A120C")

    def test_the_audit_finds_nothing_wrong(self):
        result = run(self.item(self.save(make_bust())), self.ctx)
        findings = audit_png(result.files[0], palette=PALETTE, entry=result.entries["portrait_idle"], kind="static")
        errors = [f for f in findings if f.severity == "error"]
        self.assertEqual(errors, [], [f.message for f in errors])


class PlacementTests(PortraitBase):
    def test_where_the_bust_sits_in_the_image_does_not_change_the_result(self):
        centered = self.rgba(run(self.item(self.save(make_bust(), "a.png", origin=(77, 35))), self.ctx))
        shifted = self.rgba(run(self.item(self.save(make_bust(), "b.png", origin=(61, 28)), id="portrait_b", output="character/portrait_b.png"), self.ctx))
        self.assertTrue((centered == shifted).all(), "mesmo busto, outro lugar na imagem (e outro eixo): quadro idêntico")

    def test_a_smaller_head_is_scaled_up_to_64_blocks(self):
        small = self.rgba(run(self.item(self.save(make_bust(0.8), "small.png", origin=(80, 40))), self.ctx))
        rows = np.flatnonzero(_opaque((small)).any(axis=1))
        self.assertEqual(int(rows[0]), HEAD_TOP_ROW)
        blocks = _opaque((small))
        neck = 66 + int(np.argmin(blocks.sum(axis=1)[66:90]))
        self.assertLessEqual(abs(neck - 75), 2, f"pescoço na linha {neck}: a cabeça virou 64 blocos")

    def test_the_scale_can_be_pinned_and_it_is_recorded(self):
        auto = run(self.item(self.save(make_bust())), self.ctx).entries["portrait_idle"]["params"]
        self.assertFalse(auto["scale_fixed"])
        pinned = run(self.item(self.save(make_bust(), "pin.png"), id="portrait_pin", output="character/portrait_pin.png", scale=auto["scale"]), self.ctx)
        params = pinned.entries["portrait_pin"]["params"]
        self.assertTrue(params["scale_fixed"])
        self.assertEqual(params["scale"], auto["scale"])
        self.assertTrue((self.rgba(pinned) == np.array(Image.open(self.ctx.out_dir / "character/portrait_idle.png").convert("RGBA"))).all())

    def test_a_bad_scale_or_chin_is_an_error_before_anything_is_read(self):
        for over in ({"scale": 0}, {"scale": "x"}, {"scale": 9}, {"chin_y_pct": 0}, {"chin_y_pct": 120}):
            with self.subTest(over):
                with self.assertRaises(ValueError):
                    run(self.item("art_in/lote04/raw/nao_existe.png", **over), self.ctx)
        self.assertFalse(self.ctx.out_dir.exists())

    def test_an_unusual_head_size_raises_a_warning_not_an_error(self):
        result = run(self.item(self.save(make_bust(0.6), "tiny.png", origin=(85, 45))), self.ctx)
        codes = [w.code for w in result.warnings]
        self.assertIn("CABECA_FORA_DA_FAIXA", codes)

    def test_an_off_center_bust_raises_a_warning(self):
        result = run(self.item(self.save(make_bust(), "left.png", origin=(20, 35))), self.ctx)
        self.assertIn("EIXO_FORA_DO_CENTRO", [w.code for w in result.warnings])


def mirrored(sprite: np.ndarray) -> np.ndarray:
    """A metade esquerda espelhada na direita: uma figura exatamente simétrica."""
    out = sprite.copy()
    half = out.shape[1] // 2
    out[:, -half:] = out[:, :half][:, ::-1]
    return out


class SymmetryTests(PortraitBase):
    def test_a_symmetric_bust_stays_symmetric_after_the_reduction(self):
        for f in (1.36, 1.43, 1.5):  # cabeça de uns 75 a 83 blocos: reduz, como a arte de verdade
            with self.subTest(f=f):
                rgba = self.rgba(run(self.item(self.save(mirrored(make_bust(f)), f"s{int(f * 100)}.png", size=(2752, 2752)), id=f"portrait_{int(f * 100)}", output=f"character/portrait_{int(f * 100)}.png"), self.ctx))
                rows, cols = np.nonzero(rgba[..., 3])
                head = rgba[rows.min() : rows.min() + 60, cols.min() : cols.max() + 1]
                self.assertEqual(int((head != head[:, ::-1]).any(axis=-1).sum()), 0)


class PiecesTests(PortraitBase):
    def test_a_drop_next_to_the_head_stays_and_a_far_speck_goes(self):
        sprite = make_bust(drop_at=(14, 70))  # 4 blocos à direita da boina (cols 19..66): ao alcance
        far = np.zeros((sprite.shape[0] + 30, sprite.shape[1] + 30, 4), dtype=np.uint8)
        far[30:, :sprite.shape[1]] = sprite
        far[2:5, sprite.shape[1] + 24 : sprite.shape[1] + 27] = SPECK
        near_only = self.rgba(run(self.item(self.save(make_bust(drop_at=(14, 70)), "near.png")), self.ctx))
        both = self.rgba(run(self.item(self.save(far, "far.png", origin=(77, 5)), id="portrait_far", output="character/portrait_far.png"), self.ctx))
        drop_rgb = np.array(DROP[:3])
        for label, rgba in (("perto", near_only), ("com grão longe", both)):
            self.assertTrue((rgba[_opaque(rgba)][:, :3] == drop_rgb).all(axis=1).any(), f"{label}: a gota ficou")
        speck_rgb = np.array(SPECK[:3])
        self.assertFalse((both[_opaque(both)][:, :3] == speck_rgb).all(axis=1).any(), "o grão longe saiu")

    def test_leftovers_of_the_magenta_background_do_not_become_red_dots(self):
        sprite = make_bust()
        for row in range(28, 46, 2):
            cols = np.flatnonzero(sprite[row, :, 3])
            sprite[row, cols[0]] = sprite[row, cols[-1]] = FRINGE
        sprite[37, sprite.shape[1] // 2] = FRINGE
        rgba = self.rgba(run(self.item(self.save(sprite)), self.ctx))
        red = (rgba[_opaque(rgba)][:, :3] == np.array(CRIMSON[:3])).all(axis=1)
        self.assertEqual(int(red.sum()), 0)

    def test_two_busts_in_one_image_are_an_error_and_nothing_is_written(self):
        sprite = make_bust()
        two = np.zeros((sprite.shape[0], sprite.shape[1] * 2 + 6, 4), dtype=np.uint8)
        two[:, : sprite.shape[1]] = sprite
        two[:, sprite.shape[1] + 6 :] = sprite
        src = self.save(two, "two.png", origin=(34, 35))
        with self.assertRaises(ComponentesInesperados) as err:
            run(self.item(src), self.ctx)
        self.assertTrue(err.exception.hint)
        self.assertFalse(self.ctx.out_dir.exists())

    def test_a_bust_touching_the_image_border_is_an_error(self):
        src = self.save(make_bust(), "cut.png", origin=(77, -8))
        with self.assertRaises(ComponentesInesperados) as err:
            run(self.item(src), self.ctx)
        self.assertIn("borda", str(err.exception))
        self.assertFalse(self.ctx.out_dir.exists())


def haloed(sprite: np.ndarray) -> np.ndarray:
    """O busto com um anel de blocos magenta escurecido em volta, como o brilho que o gerador deixa."""
    padded = np.pad(sprite, ((1, 1), (1, 1), (0, 0)))
    solid = padded[..., 3] > 0
    grown = solid.copy()
    grown[1:] |= solid[:-1]
    grown[:-1] |= solid[1:]
    grown[:, 1:] |= solid[:, :-1]
    grown[:, :-1] |= solid[:, 1:]
    padded[grown & ~solid] = (180, 0, 170, 255)
    return padded


class CleanupOptionTests(PortraitBase):
    def test_peel_halo_gives_the_same_portrait_as_the_bust_without_the_halo(self):
        plain = self.rgba(run(self.item(self.save(make_bust(), "plain.png", origin=(77, 35))), self.ctx))
        src = self.save(haloed(make_bust()), "halo.png", origin=(76, 34))
        kept = self.rgba(run(self.item(src, id="portrait_h", output="character/portrait_h.png"), self.ctx))
        result = run(self.item(src, id="portrait_p", output="character/portrait_p.png", peel_halo=True), self.ctx)
        self.assertFalse((kept == plain).all(), "sem a opção o halo engrossa a silhueta")
        self.assertTrue((self.rgba(result) == plain).all())
        self.assertTrue(result.entries["portrait_p"]["params"]["peel_halo"])

    def test_recolor_swaps_a_material_and_is_recorded_only_when_used(self):
        src = self.save(make_bust())
        plain = run(self.item(src), self.ctx)
        self.assertNotIn("recolor", plain.entries["portrait_idle"]["params"])
        self.assertNotIn("peel_halo", plain.entries["portrait_idle"]["params"])
        swap = {"#D6A080": "#6E96BE"}  # a pele vira a cor da gota, que já está na paleta de teste
        result = run(self.item(src, id="portrait_r", output="character/portrait_r.png", recolor=swap), self.ctx)
        skin, new = np.array(SKIN[:3]), np.array(DROP[:3])
        before, after = self.rgba(plain)[..., :3], self.rgba(result)[..., :3]
        self.assertTrue((before == skin).all(axis=-1).any())
        self.assertFalse((after == skin).all(axis=-1).any())
        self.assertTrue((after == new).all(axis=-1).any())
        params = result.entries["portrait_r"]["params"]
        self.assertEqual((params["recolor"], params["recolor_tol"]), (swap, 14))

    def test_a_bad_cleanup_option_is_an_error_before_anything_is_read(self):
        for over in ({"peel_halo": "sim"}, {"recolor": {"#D6A080": "azul"}}, {"recolor_tol": -2}):
            with self.subTest(over):
                with self.assertRaises(ValueError):
                    run(self.item("art_in/lote04/raw/nao_existe.png", **over), self.ctx)
        self.assertFalse(self.ctx.out_dir.exists())


class BatchTests(PortraitBase):
    def test_a_batch_writes_png_and_manifest_and_they_agree(self):
        src = self.save(make_bust())
        batch = {"batch": "lote04", "palette": "test", "items": [self.item(src)]}
        report = run_batch(batch, self.ctx)
        self.assertTrue(report.ok, report.to_json())
        manifest = load_manifest(self.ctx.out_dir / "manifest.json")
        self.assertEqual(manifest["assets"]["portrait_idle"]["kind"], "portrait")
        self.assertEqual(manifest["assets"]["portrait_idle"]["output"]["path"], "character/portrait_idle.png")
        self.assertEqual(validate_manifest(manifest, self.ctx.out_dir), [])

    def test_two_runs_give_the_same_bytes(self):
        src = self.save(make_bust())
        run(self.item(src), self.ctx)
        first = (self.ctx.out_dir / "character/portrait_idle.png").read_bytes()
        shutil.rmtree(self.ctx.out_dir)
        run(self.item(src), self.ctx)
        self.assertEqual(first, (self.ctx.out_dir / "character/portrait_idle.png").read_bytes())


if __name__ == "__main__":
    unittest.main()
