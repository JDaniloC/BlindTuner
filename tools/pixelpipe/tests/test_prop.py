import shutil
import tempfile
import unittest
from pathlib import Path

import numpy as np
from PIL import Image

from pixelpipe.errors import CaminhoProibido, ComponentesInesperados, EscalaIndefinida, GradeNaoDetectada
from pixelpipe.grid import detect_grid
from pixelpipe.io_utils import load_rgb, sha256_file
from pixelpipe.outline import add_outline, drop_orphans
from pixelpipe.palette import normalize_outline, quantize_rgb
from pixelpipe.recipes import RECIPES, RunContext
from pixelpipe.recipes.common import auto_scale, ingest_image
from pixelpipe.recipes.prop import footprint_pivot, run
from tests.support import COARSE, FINE, legacy_sprite, make_ai_render, no_grid_render, palette_for

SPRITE = legacy_sprite("reading_desk_56x48")
ROWS, COLS = np.flatnonzero((SPRITE[..., 3] > 0).any(axis=1)), np.flatnonzero((SPRITE[..., 3] > 0).any(axis=0))
SUBJECT = SPRITE[ROWS[0] : ROWS[-1] + 1, COLS[0] : COLS[-1] + 1]  # 38 x 41: o bbox opaco do sprite de 56x48
SUBJECT_H = SUBJECT.shape[0]
PALETTE = palette_for(SPRITE)
OUTLINE_I = PALETTE.colors.index(PALETTE.system["outline_espresso"])
CHARCOAL = (33, 32, 38)
MAGENTA_OFF = (255, 3, 253)  # #FF00FF desviado de +-3
JPEG_PERIODS = [
    ("grossa", (COARSE, COARSE), (2752, 1536)),
    ("fina", (FINE, FINE), (2752, 1536)),
    ("jpg 2816", (5.8667, 5.7333), (2816, 1536)),
]


def _rgba(idx: np.ndarray, alpha: np.ndarray) -> np.ndarray:
    """RGBA recortado na bbox opaca + 1 px de margem transparente."""
    rows, cols = np.flatnonzero(alpha.any(axis=1)), np.flatnonzero(alpha.any(axis=0))
    r0, r1, c0, c1 = rows[0], rows[-1] + 1, cols[0], cols[-1] + 1
    out = np.zeros((r1 - r0 + 2, c1 - c0 + 2, 4), dtype=np.uint8)
    window = alpha[r0:r1, c0:c1]
    out[1:-1, 1:-1, :3][window] = PALETTE.rgb()[idx[r0:r1, c0:c1]][window]
    out[1:-1, 1:-1, 3][window] = 255
    return out


def _expected(subject: np.ndarray = SUBJECT) -> np.ndarray:
    """O sprite como a receita deve devolve-lo a escala 1: paleta fechada, contorno redesenhado, orfaos fora."""
    alpha = subject[..., 3] > 0
    idx = quantize_rgb(normalize_outline(subject[..., :3]), PALETTE)
    idx, alpha = add_outline(idx, alpha, OUTLINE_I)
    idx, alpha = drop_orphans(idx, alpha)
    return _rgba(idx, alpha)


def _similarity(got: np.ndarray, expected: np.ndarray) -> float:
    """Fracao dos pixels opacos (de um ou do outro) que coincidem em alfa e cor."""
    if got.shape != expected.shape:
        return 0.0
    opaque = (got[..., 3] > 0) | (expected[..., 3] > 0)
    same = (got == expected).all(axis=-1)
    return float(same[opaque].mean())


class PropBase(unittest.TestCase):
    def setUp(self):
        self.root = Path(tempfile.mkdtemp())
        self.ctx = RunContext(
            root=self.root,
            palette=PALETTE,
            out_dir=self.root / "godot" / "assets" / "sprites" / "pipeline",
            work_dir=self.root / "art_work" / "lote01",
            corpus=None,
        )

    def tearDown(self):
        shutil.rmtree(self.root, ignore_errors=True)

    def save(self, img: Image.Image, name: str = "desk.png") -> str:
        rel = f"art_in/lote01/raw/{name}"
        (self.root / rel).parent.mkdir(parents=True, exist_ok=True)
        img.save(self.root / rel, compress_level=1)
        return rel

    def item(self, src: str, **over) -> dict:
        item = {"id": "reading_desk", "recipe": "prop", "src": src, "target": {"height_px": SUBJECT_H}, "pivot": "base_center"}
        item.update(over)
        return item

    def render(self, period, size=(2752, 1536), bg=CHARCOAL, **kw) -> Image.Image:
        return make_ai_render(SPRITE, period=period, size=size, bg=bg, **kw)

    def sprite_of(self, result) -> np.ndarray:
        return np.array(Image.open(result.files[0]).convert("RGBA"))


class SubjectComponentTests(PropBase):
    """O sujeito é a maior componente: segundo objeto e corte pela borda são erros tipados; grão solto é ignorado."""

    def canvas(self, rows: int, cols: int) -> np.ndarray:
        return np.zeros((rows, cols, 4), dtype=np.uint8)

    def test_two_objects_in_one_image_are_an_error_and_nothing_is_written(self):
        sprite = self.canvas(48, 130)
        sprite[:, :56], sprite[:, 70:126] = SPRITE, SPRITE
        src = self.save(make_ai_render(sprite, period=(COARSE, COARSE)))
        with self.assertRaises(ComponentesInesperados) as err:
            run(self.item(src), self.ctx)
        self.assertIn("2", str(err.exception))
        self.assertTrue(err.exception.hint)
        self.assertFalse(self.ctx.out_dir.exists())

    def test_stray_speck_below_five_percent_is_ignored_and_scale_is_unaffected(self):
        clean = run(self.item(self.save(self.render((COARSE, COARSE)), "clean.png")), self.ctx).entries["reading_desk"]
        sprite = self.canvas(60, 56)
        sprite[12:60] = SPRITE
        sprite[0:3, 25:28] = (200, 40, 40, 255)  # 9 blocos soltos acima do móvel: com a bbox da união a altura do sujeito cresceria
        src = self.save(make_ai_render(sprite, period=(COARSE, COARSE), origin=(20, 10)), "speck.png")
        result = run(self.item(src, id="speck"), self.ctx)
        entry = result.entries["speck"]
        self.assertEqual(entry["params"]["subject_blocks"], clean["params"]["subject_blocks"])
        self.assertEqual(entry["params"]["scale"], clean["params"]["scale"])
        self.assertEqual(entry["status"], "candidate")
        self.assertEqual((entry["output"]["w"], entry["output"]["h"]), (clean["output"]["w"], clean["output"]["h"]))
        self.assertGreaterEqual(_similarity(self.sprite_of(result), _expected()), 0.95)

    def test_subject_cut_by_the_image_border_is_an_error(self):
        for label, origin in (("esquerda", (-10, 10)), ("topo", (20, -6))):
            with self.subTest(label):
                src = self.save(self.render((COARSE, COARSE), origin=origin), f"cut_{label}.png")
                with self.assertRaises(ComponentesInesperados) as err:
                    run(self.item(src, id=f"cut_{label}"), self.ctx)
                self.assertIn("borda", str(err.exception))
                self.assertFalse(self.ctx.out_dir.exists())

    def test_unclipped_subject_near_border_mapping_to_row_zero_passes(self):
        # Sujeito inteiro a y=5 px (>= EDGE_PX=2), mas que cai em r0=0 após snap_to_grid
        img = make_ai_render(SUBJECT, period=(COARSE, COARSE), origin=(40, 0), phase=(0.0, 5.0))
        src = self.save(img, "near_top.png")
        result = run(self.item(src, id="near_top", target={"height_px": SUBJECT_H}), self.ctx)
        self.assertEqual(result.entries["near_top"]["status"], "candidate")


class RoundTripTests(PropBase):
    def test_recipe_is_registered(self):
        self.assertIs(RECIPES["prop"], run)

    def test_roundtrip_exact_without_noise(self):
        src = self.save(self.render((COARSE, COARSE), jpeg_quality=None, noise_sigma=0))
        result = run(self.item(src), self.ctx)
        self.assertGreaterEqual(_similarity(self.sprite_of(result), _expected()), 0.99)

    def test_roundtrip_with_jpeg_noise_at_least_95_percent(self):
        for label, period, size in JPEG_PERIODS:
            with self.subTest(label):
                src = self.save(self.render(period, size=size), f"desk_{label.replace(' ', '_')}.png")
                result = run(self.item(src, id=f"desk_{label.replace(' ', '_')}"), self.ctx)
                self.assertGreaterEqual(_similarity(self.sprite_of(result), _expected()), 0.95)

    def test_magenta_background_off_by_three(self):
        for label, period, size in JPEG_PERIODS[:2]:
            with self.subTest(label):
                src = self.save(self.render(period, size=size, bg=MAGENTA_OFF), f"magenta_{label}.png")
                result = run(self.item(src, id=f"magenta_{label}"), self.ctx)
                sprite = self.sprite_of(result)
                self.assertGreaterEqual(_similarity(sprite, _expected()), 0.95)
                opaque = sprite[sprite[..., 3] > 0][:, :3]
                self.assertFalse(((opaque[:, 0] > 200) & (opaque[:, 1] < 60) & (opaque[:, 2] > 200)).any(), "sobrou magenta")

    def test_unknown_period_uses_free_search_in_subject_region(self):
        image = self.render((7.3, 7.3), jpeg_quality=95)
        with self.assertRaises(GradeNaoDetectada):  # sem as classes do projeto a imagem inteira nao tem grade
            detect_grid(np.asarray(image))
        src = self.save(image)
        result = run(self.item(src), self.ctx)
        grid = result.entries["reading_desk"]["source"]["grid"]
        self.assertEqual(grid["mode"], "free")
        self.assertIsNone(grid["cls"])
        self.assertAlmostEqual(grid["bx"], 7.3, delta=0.05)
        self.assertAlmostEqual(grid["by"], 7.3, delta=0.05)
        self.assertGreaterEqual(_similarity(self.sprite_of(result), _expected()), 0.95)

    def test_free_grid_without_height_px_or_scale_is_an_error_with_hint(self):
        src = self.save(self.render((7.3, 7.3)))
        item = self.item(src)
        item.pop("target")
        with self.assertRaises(EscalaIndefinida) as err:
            run(item, self.ctx)
        self.assertIn("height_px", err.exception.hint)
        self.assertFalse(self.ctx.out_dir.exists(), "erro antes de gravar nada")

    def test_free_grid_ignores_thin_generator_frame_on_edges(self):
        arr = np.array(self.render((7.3, 7.3)), dtype=np.int16)
        arr[-3:] -= 15
        arr[:-3, -3:] -= 15
        framed = Image.fromarray(np.clip(arr, 0, 255).astype(np.uint8))
        src = self.save(framed, "framed_prop.png")
        result = run(self.item(src, id="framed_prop"), self.ctx)
        entry = result.entries["framed_prop"]
        self.assertEqual(entry["status"], "candidate")
        self.assertEqual(entry["source"]["grid"]["mode"], "free")


class TrappedBackgroundTests(PropBase):
    """`clear_trapped_bg`: o vão fechado (a grade de uma gaiola) com o fundo um pouco fora da
    tolerância do recorte fica vazado, em vez de virar uma cor da paleta."""

    def _vao(self, **opcoes) -> np.ndarray:
        sprite = SPRITE.copy()
        y, x = ROWS[0] + SUBJECT_H // 2, (COLS[0] + COLS[-1]) // 2
        sprite[y - 3 : y + 4, x - 3 : x + 4] = (244, 6, 244, 255)  # quase o fundo: o recorte deixa
        src = self.save(make_ai_render(sprite, period=(COARSE, COARSE), size=(2752, 1536), bg=(255, 0, 255)))
        result = run(self.item(src, **opcoes), self.ctx)
        alpha = self.sprite_of(result)[..., 3]
        cy, cx = y - ROWS[0] + 1, x - COLS[0] + 1
        self.params = result.entries["reading_desk"]["params"]
        return alpha[cy - 1 : cy + 2, cx - 1 : cx + 2]

    def test_without_the_option_the_gap_stays_filled(self):
        self.assertTrue((self._vao() == 255).all())
        self.assertNotIn("clear_trapped_bg", self.params)

    def test_with_the_option_the_gap_is_see_through_and_recorded(self):
        self.assertTrue((self._vao(clear_trapped_bg=True) == 0).all())
        self.assertIs(self.params["clear_trapped_bg"], True)

    def test_a_non_boolean_option_is_refused(self):
        with self.assertRaises(ValueError):
            self._vao(clear_trapped_bg="sim")


class OutputTests(PropBase):
    def setUp(self):
        super().setUp()
        self.src = self.save(self.render((COARSE, COARSE)))

    def test_height_px_scales_output(self):
        result = run(self.item(self.src, target={"height_px": 25}), self.ctx)
        sprite = self.sprite_of(result)
        rows = np.flatnonzero((sprite[..., 3] > 0).any(axis=1))
        self.assertEqual(rows[-1] - rows[0] + 1, 25)  # 38 -> 25 blocos de altura de sujeito
        self.assertEqual(sprite.shape[0], 27)  # + 1 px de margem em cima e embaixo
        self.assertEqual(result.entries["reading_desk"]["params"]["height_px"], 25)

    def test_height_px_also_accepted_at_item_level(self):
        item = self.item(self.src, height_px=30)
        item.pop("target")
        self.assertEqual(self.sprite_of(run(item, self.ctx)).shape[0], 32)

    def test_filename_matches_file_size_and_pivot_base_center(self):
        result = run(self.item(self.src), self.ctx)
        entry = result.entries["reading_desk"]
        sprite = self.sprite_of(result)
        h, w = sprite.shape[:2]
        self.assertEqual(result.files, [self.ctx.out_dir / "furniture" / f"reading_desk_{w}x{h}.png"])
        self.assertEqual(entry["output"], {"path": f"furniture/reading_desk_{w}x{h}.png", "w": w, "h": h, "sha256": sha256_file(result.files[0])})
        self.assertEqual((entry["kind"], entry["status"], entry["recipe"]), ("prop", "candidate", "prop"))
        rows = np.flatnonzero((sprite[..., 3] > 0).any(axis=1))
        self.assertEqual(entry["pivot"], {"anchor": "base_center", "x": w // 2, "y": int(rows[-1])})
        self.assertEqual((rows[0], rows[-1]), (1, h - 2))  # margem de 1 px

    def test_visual_contract_binary_alpha_closed_palette_outline(self):
        sprite = self.sprite_of(run(self.item(self.src), self.ctx))
        self.assertEqual(set(np.unique(sprite[..., 3])), {0, 255})
        palette = {tuple(c) for c in PALETTE.rgb()}
        opaque = sprite[sprite[..., 3] == 255][:, :3]
        self.assertTrue({tuple(c) for c in opaque} <= palette)
        alpha = sprite[..., 3] > 0
        padded = np.pad(alpha, 1)
        edge = alpha & ~(padded[:-2, 1:-1] & padded[2:, 1:-1] & padded[1:-1, :-2] & padded[1:-1, 2:])
        self.assertTrue((sprite[edge][:, :3] == (26, 18, 12)).all())

    def test_deterministic_bytes(self):
        first = run(self.item(self.src), self.ctx)
        other = RunContext(root=self.root, palette=PALETTE, out_dir=self.root / "other" / "pipeline", work_dir=self.ctx.work_dir, corpus=None)
        again = run(self.item(self.src), other)
        self.assertEqual(again.entries, first.entries)
        self.assertEqual(again.files[0].read_bytes(), first.files[0].read_bytes())

    def test_output_escape_and_foreign_file_refused_before_writing(self):
        props = self.root / "godot" / "assets" / "sprites" / "props"
        props.mkdir(parents=True)
        (props / "reading_desk_56x48.png").write_bytes(b"original")
        for bad in ("../props/reading_desk_56x48.png", str(props / "x.png"), "../x.png"):
            with self.assertRaises(CaminhoProibido, msg=bad):
                run(self.item(self.src, output=bad), self.ctx)
        self.assertEqual((props / "reading_desk_56x48.png").read_bytes(), b"original")
        self.assertEqual([p.name for p in props.iterdir()], ["reading_desk_56x48.png"])
        self.assertFalse(self.ctx.out_dir.exists())
        foreign = self.ctx.out_dir / "furniture" / "mine.png"
        foreign.parent.mkdir(parents=True)
        foreign.write_bytes(b"nao e nosso")
        with self.assertRaises(CaminhoProibido):
            run(self.item(self.src, output="furniture/mine.png"), self.ctx)
        self.assertEqual(foreign.read_bytes(), b"nao e nosso")

    def test_footprint_center_pivot_and_footprint_metadata(self):
        result = run(self.item(self.src, pivot="footprint_center", footprint=[2, 1]), self.ctx)
        entry = result.entries["reading_desk"]
        sprite = self.sprite_of(result)
        rows = np.flatnonzero((sprite[..., 3] > 0).any(axis=1))
        self.assertEqual(entry["pivot"]["anchor"], "footprint_center")
        self.assertLess(entry["pivot"]["y"], int(rows[-1]))
        self.assertEqual(entry["footprint"], [2, 1])
        self.assertEqual(entry["params"]["footprint"], [2, 1])

    def test_footprint_pivot_handles_iso_diamond_and_flat_tripod(self):
        # Caixa isometrica 2:1 (canto frontal em (20, 29), esquerdo (4, 21), direito (36, 21))
        box = np.zeros((32, 42), dtype=bool)
        for y in range(6, 30):
            for x in range(4, 37):
                if abs(x - 20) + 2 * abs(y - 21) <= 16 or (y < 21 and 4 <= x <= 36 and abs(x - 20) <= 16):
                    box[y, x] = True
        self.assertEqual(footprint_pivot(box), (20, 21))

        # Tripe de base plana (pes esquerdo e direito na mesma linha inferior y=28)
        tripod = np.zeros((30, 23), dtype=bool)
        tripod[2:28, 10:13] = True
        tripod[28, 2:21] = True
        px, py = footprint_pivot(tripod)
        self.assertEqual(px, 11)
        self.assertLess(py, 28)

    def test_invalid_pivot_or_footprint_raises_value_error(self):
        with self.assertRaises(ValueError):
            run(self.item(self.src, pivot="top_left"), self.ctx)
        for bad in ([0, 1], [1], ["2", 1], [True, 1]):
            with self.assertRaises(ValueError):
                run(self.item(self.src, footprint=bad), self.ctx)


class FallbackTests(PropBase):
    def setUp(self):
        super().setUp()
        self.src = self.save(no_grid_render(), "blob.png")

    def test_none_raises_grade_nao_detectada_and_writes_nothing(self):
        with self.assertRaises(GradeNaoDetectada):
            run(self.item(self.src, target={"height_px": 40}), self.ctx)
        with self.assertRaises(GradeNaoDetectada):
            run(self.item(self.src, target={"height_px": 40}, grid_fallback="none"), self.ctx)
        self.assertFalse(self.ctx.out_dir.exists())

    def test_area_placeholder_fallback_marks_placeholder(self):
        result = run(self.item(self.src, target={"height_px": 40}, grid_fallback="area_placeholder"), self.ctx)
        entry = result.entries["reading_desk"]
        self.assertEqual(entry["status"], "placeholder")
        self.assertEqual(entry["source"]["grid"]["mode"], "area")
        self.assertIn("GRADE_AUSENTE_PLACEHOLDER", [w.code for w in result.warnings])
        sprite = self.sprite_of(result)
        rows = np.flatnonzero((sprite[..., 3] > 0).any(axis=1))
        self.assertEqual(rows[-1] - rows[0] + 1, 40)
        self.assertEqual(set(np.unique(sprite[..., 3])), {0, 255})
        self.assertTrue({tuple(c) for c in sprite[sprite[..., 3] == 255][:, :3]} <= {tuple(c) for c in PALETTE.rgb()})

    def test_area_placeholder_needs_a_target_height(self):
        item = self.item(self.src, grid_fallback="area_placeholder")
        item.pop("target")
        with self.assertRaises(GradeNaoDetectada) as err:
            run(item, self.ctx)
        self.assertIn("height_px", err.exception.hint)

    def test_ingest_area_placeholder_is_implemented_for_any_recipe(self):
        ing = ingest_image(self.root / self.src, {"grid_fallback": "area_placeholder", "height_px": 40})
        self.assertEqual(ing.grid.mode, "area")
        self.assertIn("GRADE_AUSENTE_PLACEHOLDER", [w.code for w in ing.warnings])
        rows = np.flatnonzero(ing.alpha.any(axis=1))
        self.assertEqual(rows[-1] - rows[0] + 1, 40)
        self.assertEqual(ing.rgb.shape[:2], ing.alpha.shape)
        self.assertEqual(load_rgb(self.root / self.src).shape, ing.native.shape)

    def test_local_fallback_finds_the_figure_grid_but_auto_scale_refuses_it(self):
        src = self.root / self.save(self.render((7.3, 7.3)), "seven.png")
        with self.assertRaises(GradeNaoDetectada):  # padrao "none": o ingest sem busca livre nao acha grade
            ingest_image(src, {})
        ing = ingest_image(src, {"grid_fallback": "local"})
        self.assertEqual((ing.grid.mode, ing.grid.cls), ("local", None))
        self.assertAlmostEqual(ing.grid.bx, 7.3, delta=0.05)
        with self.assertRaises(EscalaIndefinida):  # blocos de ~7 px nao sao a grade grossa: nada de 1.0 silencioso
            auto_scale(ing.grid)


if __name__ == "__main__":
    unittest.main()
