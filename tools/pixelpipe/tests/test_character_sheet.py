import shutil
import tempfile
import unittest
from collections import Counter
from pathlib import Path
from unittest import mock

import numpy as np
from PIL import Image
from scipy import ndimage as ndi

from pixelpipe.background import estimate_bg, keyout
from pixelpipe.color import hex_to_rgb
from pixelpipe.errors import CaminhoProibido, ComponentesInesperados, EscalaIndefinida, GradeNaoDetectada
from pixelpipe.grid import GridResult, detect_grid
from pixelpipe.io_utils import load_rgb
from pixelpipe.manifest import merge_entry, new_manifest, release_blockers
from pixelpipe.palette import SYSTEM_TOKENS, Palette, build_palette
from pixelpipe.recipes import RECIPES, RunContext
from pixelpipe.recipes.character_sheet import cap_issues, _render_view, run
from pixelpipe.recipes.common import auto_scale, ingest_image
from pixelpipe.segment import split_views
from pixelpipe.snap import snap_to_grid
from tests.support import COARSE, corpus_file, make_ai_render
from tests.test_cane import banded_figure

GRID = GridResult("grossa", "prior", COARSE, COARSE, 0.0, 0.0, 20.0, 20.0, 240, 134)
OUTLINE = (26, 18, 12)
FLOOR = "#A46B47"
DIRS = ["s", "se", "e", "ne", "n"]


def _luminance(rgb) -> float:
    lin = [(c / 255) / 12.92 if c / 255 <= 0.04045 else (((c / 255) + 0.055) / 1.055) ** 2.4 for c in rgb]
    return 0.2126 * lin[0] + 0.7152 * lin[1] + 0.0722 * lin[2]


def _contrast(a, b) -> float:
    hi, lo = sorted((_luminance(a), _luminance(b)), reverse=True)
    return (hi + 0.05) / (lo + 0.05)


def _figure(i: int) -> np.ndarray:
    """Figura de 42x91 blocos (boina, rosto, casaco, pernas, sapatos, bengala cinza ao lado)."""
    fig = np.zeros((91, 42, 4), dtype=np.uint8)
    shift = i % 2

    def box(r0, r1, c0, c1, color):
        fig[r0:r1, c0:c1] = (*color, 255)

    box(0, 8, 12, 29, (70, 110, 70))
    box(8, 20, 14, 27, (230, 180, 150))
    box(20, 56, 8, 33, (120, 80, 50))
    box(52, 62, 33, 39, (230, 180, 150))  # braco e mao ligam a bengala ao corpo
    box(56, 86, 11 + shift, 19 + shift, (40, 50, 80))
    box(56, 86, 22 + shift, 30 + shift, (40, 50, 80))
    box(86, 91, 9 + shift, 19 + shift, (100, 60, 40))
    box(86, 91, 21 + shift, 31 + shift, (100, 60, 40))
    texture = np.random.default_rng(10 + i).integers(-8, 9, size=(91, 42, 1))
    fig[..., :3] = np.clip(fig[..., :3].astype(np.int16) + texture, 0, 255).astype(np.uint8)
    cane = np.zeros((91, 42), dtype=bool)
    cane[62:91, 36:39] = True
    fig[cane] = (*OUTLINE, 255)
    fig[62:91, 37] = (170, 170, 170, 255)
    return fig


def _sheet_image() -> Image.Image:
    sprite = np.zeros((91, 200, 4), dtype=np.uint8)
    for i in range(4):
        sprite[:, 4 + 50 * i : 46 + 50 * i] = _figure(i)
    return make_ai_render(sprite, period=(COARSE, COARSE), seed=1)


def _no_grid_sheet() -> Image.Image:
    """Folha de 4 figuras lisas (elipses com gradiente suave) sobre magenta chapado: tem sujeito e fundo plano, mas nenhuma grade."""
    width, height = 2752, 1536
    yy, xx = np.mgrid[0:height, 0:width].astype(np.float64)
    img = np.empty((height, width, 3), dtype=np.float64)
    img[:] = (255, 0, 255)
    for k, cx in enumerate((420, 1050, 1700, 2330)):
        inside = ((xx - cx) / 130) ** 2 + ((yy - 768) / 380) ** 2 < 1.0
        t = (xx - cx) / 260 + 0.5
        img[inside] = np.stack([90 + 120 * t, 60 + 50 * (yy / height), 40 + 30 * t + 5 * k], axis=-1)[inside]
    return Image.fromarray(np.clip(np.rint(img), 0, 255).astype(np.uint8), "RGB")


def _palette_from(path: Path):
    rgb = load_rgb(path)
    grid = detect_grid(rgb)
    snapped = snap_to_grid(rgb, grid)
    fg = snapped[keyout(snapped, estimate_bg(rgb), grid=grid).alpha]
    return build_palette({"arthur": [fg]})


def _item(src: str, **over) -> dict:
    item = {"id": "arthur", "recipe": "character_sheet", "src": src, "views": ["s", "se", "e", "n"], "grid_fallback": "none"}
    item.update(over)
    return item


def _ctx(root: Path, palette) -> RunContext:
    return RunContext(
        root=root,
        palette=palette,
        out_dir=root / "godot" / "assets" / "sprites" / "pipeline",
        work_dir=root / "art_work" / "lote01",
        corpus=None,
    )


def _rect_alpha(shape, rects) -> np.ndarray:
    alpha = np.zeros(shape, dtype=bool)
    for r0, r1, c0, c1 in rects:
        alpha[r0:r1, c0:c1] = True
    return alpha


class SegmentTests(unittest.TestCase):
    def test_segment_four_views_left_to_right(self):
        alpha = _rect_alpha((100, 220), [(5, 95, 150, 190), (5, 95, 10, 50), (5, 90, 100, 130), (5, 80, 55, 95)])
        alpha[50:52, 200:202] = True  # grao solto: abaixo da area minima, ignorado
        views = split_views(alpha, expected=4, min_area_blocks=16, grid=GRID)
        self.assertEqual([v.bbox for v in views], [(10, 5, 50, 95), (55, 5, 95, 80), (100, 5, 130, 90), (150, 5, 190, 95)])
        self.assertEqual([int(v.mask.sum()) for v in views], [40 * 90, 40 * 75, 30 * 85, 40 * 90])
        self.assertEqual(views[0].mask.shape, (90, 40))

    def test_segment_raises_on_three_figures_and_on_clipped_figure(self):
        three = _rect_alpha((100, 220), [(5, 95, 10, 50), (5, 95, 60, 100), (5, 95, 110, 150)])
        with self.assertRaises(ComponentesInesperados) as err:
            split_views(three, expected=4, min_area_blocks=16, grid=GRID)
        self.assertIn("3", str(err.exception))
        others = [(5, 95, 60, 100), (5, 95, 110, 150), (5, 95, 155, 175)]
        for rect in [(5, 95, 0, 40), (5, 100, 10, 50), (0, 95, 10, 50), (5, 95, 180, 220)]:  # esq, base, topo, dir
            clipped = _rect_alpha((100, 220), [rect] + others)
            with self.assertRaises(ComponentesInesperados, msg=str(rect)):
                split_views(clipped, expected=4, min_area_blocks=16, grid=GRID)
        whole = _rect_alpha((100, 220), [(5, 95, 10, 50)] + others)
        self.assertEqual(len(split_views(whole, expected=4, min_area_blocks=16, grid=GRID)), 4)


class CommonTests(unittest.TestCase):
    def test_auto_scale_by_grid_class(self):
        self.assertAlmostEqual(auto_scale(GRID), 2 / 3)
        fine = GridResult("fina", "prior", 5.7, 5.7, 0.0, 0.0, 20.0, 20.0, 480, 268)
        self.assertEqual(auto_scale(fine), 1.0)

    def test_auto_scale_refuses_grid_without_class(self):
        local = GridResult(None, "local", 8.0, 8.0, 0.0, 0.0, 20.0, 20.0, 100, 100)  # blocos de ~8 px nao sao a grade grossa
        with self.assertRaises(EscalaIndefinida) as err:
            auto_scale(local)
        self.assertIn("height_px", err.exception.hint)

    def test_ingest_grid_fallback_modes(self):
        with tempfile.TemporaryDirectory() as tmp:
            flat = Path(tmp) / "flat.png"
            noise = np.random.default_rng(0).integers(0, 3, size=(600, 600, 1)) + np.array([33, 32, 38])
            Image.fromarray(noise.astype(np.uint8), "RGB").save(flat)
            with self.assertRaises(GradeNaoDetectada):
                ingest_image(flat, {})
            for item in ({"grid_fallback": "area_placeholder"}, {"grid_fallback": "area_placeholder", "height_px": 40}, {"grid_fallback": "local"}):
                with self.assertRaises(GradeNaoDetectada, msg=str(item)):  # so fundo: nao ha sujeito para reduzir nem grade propria
                    ingest_image(flat, item)
            with self.assertRaises(ValueError):
                ingest_image(flat, {"grid_fallback": "bogus"})


class CharacterSheetTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.tmp = Path(tempfile.mkdtemp())
        raw = cls.tmp / "art_in" / "lote01" / "raw"
        raw.mkdir(parents=True)
        _sheet_image().save(raw / "arthur.png")
        cls.src = "art_in/lote01/raw/arthur.png"
        cls.palette = _palette_from(raw / "arthur.png")
        cls.ctx = _ctx(cls.tmp, cls.palette)
        cls.result = run(_item(cls.src), cls.ctx)
        cls.entry = cls.result.entries["arthur"]
        cls.png = cls.result.files[0]
        cls.sheet = np.array(Image.open(cls.png))

    @classmethod
    def tearDownClass(cls):
        shutil.rmtree(cls.tmp, ignore_errors=True)

    def frame(self, i):
        return self.sheet[64 * i : 64 * (i + 1)]

    def test_recipe_is_registered(self):
        self.assertIs(RECIPES["character_sheet"], run)

    def test_sheet_is_64x320_rows_s_se_e_ne_n(self):
        self.assertEqual(self.sheet.shape, (320, 64, 4))
        self.assertEqual([r["dir"] for r in self.entry["rows"]], DIRS)
        out = self.entry["output"]
        self.assertEqual((out["w"], out["h"], out["frame_w"], out["frame_h"], out["frames"], out["rows"]), (64, 320, 64, 64, 1, 5))
        self.assertEqual(out["path"], "character/arthur_idle_64x320.png")
        self.assertTrue(self.png.is_file())
        self.assertEqual(self.entry["kind"], "character_sheet")
        self.assertEqual(self.entry["status"], "candidate")
        for i in range(5):
            self.assertTrue((self.frame(i)[..., 3] > 0).any(), DIRS[i])

    def test_ne_row_equals_n_and_is_placeholder_and_n_has_known_issue(self):
        np.testing.assert_array_equal(self.frame(3), self.frame(4))
        rows = {r["dir"]: r for r in self.entry["rows"]}
        self.assertEqual(rows["ne"]["status"], "placeholder")
        for d in ("s", "se", "e", "n"):
            self.assertEqual(rows[d]["status"], "candidate")
        self.assertTrue(any("boina" in t for t in rows["n"]["known_issues"]))
        for d in ("s", "se", "e", "ne"):
            self.assertEqual(rows[d]["known_issues"], [])

    def test_the_cap_brim_issue_is_only_arthurs(self):
        self.assertTrue(cap_issues("arthur_agacha", "n"))
        self.assertEqual(cap_issues("helena", "n"), [])
        self.assertEqual(cap_issues("arthur", "s"), [])

    def test_flip_for_in_entry(self):
        self.assertEqual(self.entry["flip_for"], {"sw": "se", "w": "e", "nw": "ne"})
        self.assertEqual(self.entry["output"]["rows"], 5)  # sw/w/nw nao sao gravadas
        self.assertEqual(len(self.entry["rows"]), 5)

    def test_pivot_variation_at_most_one_pixel_between_views(self):
        self.assertEqual(self.entry["pivot"], {"x": 32, "y": 60})
        mids = []
        for i in range(4):
            alpha = self.frame(i)[..., 3] > 0
            self.assertTrue(alpha[60].any(), f"sola na linha 60 da vista {i}")
            cols = np.flatnonzero(alpha[58:61, :41].any(axis=0))  # so os pes (a bengala fica a direita)
            mids.append((cols[0] + cols[-1]) / 2)
        self.assertLessEqual(max(mids) - min(mids), 1.0, mids)

    def test_output_palette_closed_binary_alpha_and_outline(self):
        colors = {hex_to_rgb(c) for c in self.palette.colors}
        outline = hex_to_rgb(self.palette.system["outline_espresso"])
        alpha = self.sheet[..., 3]
        self.assertEqual(set(np.unique(alpha)), {0, 255})
        opaque = alpha > 0
        for rgb in {tuple(int(v) for v in px) for px in self.sheet[opaque][:, :3]}:
            self.assertIn(rgb, colors)
        padded = np.pad(opaque, 1)
        edge = opaque & ~(padded[:-2, 1:-1] & padded[2:, 1:-1] & padded[1:-1, :-2] & padded[1:-1, 2:])
        edge_colors = {tuple(int(v) for v in px) for px in self.sheet[edge][:, :3]}
        self.assertEqual(edge_colors, {outline})

    def test_body_height_between_59_and_63(self):
        heights = [r["body_height_px"] for r in self.entry["rows"]]
        self.assertEqual(len(heights), 5)
        for h in heights:
            self.assertTrue(59 <= h <= 63, heights)

    def test_cane_three_wide_white_core_contrast_at_least_3(self):
        pal = self.palette
        white = hex_to_rgb(pal.system["hud_cardstock"])
        outline = hex_to_rgb(pal.system["outline_espresso"])
        for i in range(4):
            frame = self.frame(i)
            ys, xs = np.nonzero((frame[..., :3] == white).all(axis=-1) & (frame[..., 3] > 0))
            low = ys >= 40
            self.assertTrue(low.any(), DIRS[i])
            col = Counter(xs[low].tolist()).most_common(1)[0][0]
            row = int(ys[low & (xs == col)][0])
            self.assertEqual(tuple(frame[row, col - 1, :3]), outline)
            self.assertEqual(tuple(frame[row, col + 1, :3]), outline)
            self.assertEqual((frame[row, col - 2, 3], frame[row, col + 2, 3]), (0, 0))
            self.assertEqual(frame[row, col - 1, 3], 255)
        self.assertGreaterEqual(_contrast(white, hex_to_rgb(FLOOR)), 3.0)

    def test_entry_has_palette_source_and_params(self):
        self.assertEqual(self.entry["palette"]["sha256"], self.palette.sha256())
        self.assertEqual(self.entry["source"]["files"][0]["path"], self.src)
        self.assertEqual(len(self.entry["source"]["files"][0]["sha256"]), 64)
        self.assertEqual(self.entry["source"]["grid"]["cls"], "grossa")
        self.assertAlmostEqual(self.entry["params"]["scale"], 2 / 3)

    def test_deterministic_bytes(self):
        other = Path(tempfile.mkdtemp())
        try:
            ctx = RunContext(root=self.tmp, palette=self.palette, out_dir=other / "pipeline", work_dir=other / "w", corpus=None)
            again = run(_item(self.src), ctx)
            self.assertEqual(again.files[0].read_bytes(), self.png.read_bytes())
            self.assertEqual(again.entries, self.result.entries)
        finally:
            shutil.rmtree(other, ignore_errors=True)

    def test_foreign_file_at_output_path_is_refused_and_untouched(self):
        other = Path(tempfile.mkdtemp())
        try:
            ctx = RunContext(root=self.tmp, palette=self.palette, out_dir=other / "pipeline", work_dir=other / "w", corpus=None)
            target = other / "pipeline" / "character" / "arthur_idle_64x320.png"
            target.parent.mkdir(parents=True)
            target.write_bytes(b"nao e nosso")
            with self.assertRaises(CaminhoProibido):
                run(_item(self.src), ctx)
            self.assertEqual(target.read_bytes(), b"nao e nosso")
        finally:
            shutil.rmtree(other, ignore_errors=True)

    def test_area_placeholder_run_marks_entry_and_every_row_placeholder_and_blocks_release(self):
        root = Path(tempfile.mkdtemp())
        self.addCleanup(shutil.rmtree, root, ignore_errors=True)
        (root / "art_in" / "lote01" / "raw").mkdir(parents=True)
        _no_grid_sheet().save(root / "art_in" / "lote01" / "raw" / "flat.png")
        src, ctx = "art_in/lote01/raw/flat.png", _ctx(root, self.palette)

        with self.assertRaises(GradeNaoDetectada):  # padrão "none": sem grade a receita para e não grava nada
            run(_item(src), ctx)
        self.assertFalse(ctx.out_dir.exists())

        result = run(_item(src, grid_fallback="area_placeholder", height_px=60, scale=1.0), ctx)  # `scale` explícito: a grade por área não tem classe
        entry = result.entries["arthur"]
        self.assertEqual(entry["status"], "placeholder")
        self.assertEqual(entry["source"]["grid"]["mode"], "area")
        self.assertEqual(entry["params"]["grid_fallback"], "area_placeholder")
        self.assertEqual([r["status"] for r in entry["rows"]], ["placeholder"] * 5)  # inclusive as vistas que existem
        self.assertIn("GRADE_AUSENTE_PLACEHOLDER", [w.code for w in result.warnings])
        manifest = new_manifest(self.palette)
        merge_entry(manifest, "arthur", entry)
        blockers = release_blockers(manifest)
        self.assertTrue(any(b.startswith("arthur: status placeholder") for b in blockers), blockers)
        self.assertTrue(any(b.startswith("arthur[s]: status placeholder") for b in blockers), blockers)

    def test_wrong_number_of_views_raises(self):
        with self.assertRaises(ComponentesInesperados):
            run(_item(self.src, views=["s", "se", "e", "ne", "n"]), self.ctx)  # 5 vistas pedidas, 4 figuras


class FlipViewsTests(unittest.TestCase):
    """`flip_views` espelha o recorte antes da bengala e do pivô (vista 3/4 gerada virada para o lado errado)."""

    @classmethod
    def setUpClass(cls):
        cls.tmp = Path(tempfile.mkdtemp())
        raw = cls.tmp / "art_in" / "lote01" / "raw"
        raw.mkdir(parents=True)
        _sheet_image().save(raw / "arthur.png")
        cls.palette = _palette_from(raw / "arthur.png")

    @classmethod
    def tearDownClass(cls):
        shutil.rmtree(cls.tmp, ignore_errors=True)

    def _run(self, **over):
        out = Path(tempfile.mkdtemp())
        self.addCleanup(shutil.rmtree, out, ignore_errors=True)
        ctx = RunContext(root=self.tmp, palette=self.palette, out_dir=out / "pipeline", work_dir=out / "w", corpus=None)
        result = run(_item("art_in/lote01/raw/arthur.png", **over), ctx)
        return result.entries["arthur"], np.array(Image.open(result.files[0]))

    @staticmethod
    def _cane_side(frame, white) -> str:
        """Lado do pivô (coluna 32) em que está o miolo branco da bengala."""
        xs = np.nonzero((frame[40:, :, :3] == white).all(axis=-1) & (frame[40:, :, 3] > 0))[1]
        return "direita" if np.median(xs) > 32 else "esquerda"

    def test_flip_views_mirrors_only_the_named_view_and_is_recorded(self):
        plain_entry, plain = self._run()
        entry, flipped = self._run(flip_views=["se"])
        white = hex_to_rgb(self.palette.system["hud_cardstock"])
        self.assertEqual(self._cane_side(plain[64:128], white), "direita")
        self.assertEqual(self._cane_side(flipped[64:128], white), "esquerda")
        for i in (0, 2, 3, 4):
            np.testing.assert_array_equal(flipped[64 * i : 64 * (i + 1)], plain[64 * i : 64 * (i + 1)], DIRS[i])
        self.assertTrue(flipped[64 + 60, :, 3].any())  # o pivô continua na sola
        self.assertEqual(entry["params"]["flip_views"], ["se"])
        self.assertEqual(plain_entry["params"]["flip_views"], [])

    def test_dark_line_left_by_the_upscaler_at_the_edge_is_not_a_view(self):
        """O check-raw já ignora a moldura fina; a receita precisa contar as figuras igual."""

        def framed(src, item):
            ing = ingest_image(src, item)
            # pedaços da moldura que sobrevivem ao snap na última fileira (incompleta) de blocos
            ing.alpha[-1, 10:44] = True
            ing.alpha[-1, 130:164] = True
            return ing

        _, plain = self._run()
        with mock.patch("pixelpipe.recipes.character_sheet.ingest_image", framed):
            _, with_frame = self._run()
        np.testing.assert_array_equal(with_frame, plain)

    def test_flip_views_unknown_name_or_wrong_type_raises_with_a_hint(self):
        for bad in (["sw"], ["se", "x"], "se"):
            with self.subTest(flip_views=bad):
                with self.assertRaises(ValueError) as err:
                    self._run(flip_views=bad)
                self.assertIn("flip_views", str(err.exception))
                self.assertIn("s, se, e, n", str(err.exception))  # dica: os nomes válidos


class UnusedViewTests(unittest.TestCase):
    """Vista que nenhuma linha usa não derruba o item por não caber no quadro."""

    def test_view_outside_rows_does_not_need_to_fit(self):
        tmp = Path(tempfile.mkdtemp())
        self.addCleanup(shutil.rmtree, tmp, ignore_errors=True)
        raw = tmp / "art_in" / "lote01" / "raw"
        raw.mkdir(parents=True)
        sprite = np.zeros((91, 200, 4), dtype=np.uint8)
        sprite[:, 4:46] = _figure(0)
        sprite[:, 100:142] = _figure(1)
        sprite[30:36, 62:108] = (120, 80, 50, 255)  # braços abertos: a 2ª figura passa dos 64 px
        sprite[30:36, 133:190] = (120, 80, 50, 255)
        make_ai_render(sprite, period=(COARSE, COARSE), seed=1).save(raw / "arthur.png")
        ctx = _ctx(tmp, _palette_from(raw / "arthur.png"))
        item = _item("art_in/lote01/raw/arthur.png", views=["a", "b"], fill_missing={})

        with self.assertRaisesRegex(ValueError, "nao cabe no quadro"):
            run({**item, "rows": ["a", "b"]}, ctx)
        result = run({**item, "rows": ["a"]}, ctx)

        sheet = np.array(Image.open(result.files[0]))
        self.assertEqual(sheet.shape[:2], (64, 64))
        self.assertTrue(sheet[..., 3].any())
        self.assertEqual([r["dir"] for r in result.entries["arthur"]["rows"]], ["a"])


class BandedCaneSheetTests(unittest.TestCase):
    """Folha cuja bengala já vem branca/vermelha: sai uma só bengala contínua, sem restos da original."""

    def _run(self, figure: np.ndarray):
        """Receita sobre uma folha de 4 cópias de `figure`: (folha RGBA, avisos, paleta)."""
        sprite = np.zeros((93, 200, 4), dtype=np.uint8)
        for i in range(4):
            sprite[:, 4 + 50 * i : 46 + 50 * i] = figure
        root = Path(tempfile.mkdtemp())
        self.addCleanup(shutil.rmtree, root, ignore_errors=True)
        raw = root / "art_in" / "lote01" / "raw"
        raw.mkdir(parents=True)
        make_ai_render(sprite, period=(COARSE, COARSE), seed=1).save(raw / "arthur.png")
        palette = _palette_from(raw / "arthur.png")
        result = run(_item("art_in/lote01/raw/arthur.png"), _ctx(root, palette))
        return np.array(Image.open(result.files[0])), [w.code for w in result.warnings], palette

    def test_background_hole_inside_the_strap_loop_does_not_become_a_sprite_colour(self):
        fig = banded_figure(loop_hole=(244, 6, 244))  # quase o fundo: o recorte deixa o furo dentro da figura
        rgb, alpha = fig[..., :3].copy(), fig[..., 3] > 0
        bg = (255, 0, 255)
        rgb[~alpha] = bg
        brown = Palette("t", 1, "draft", dict(SYSTEM_TOKENS), tuple(SYSTEM_TOKENS.values()) + ("#785032", "#E6B496"), {})
        idx, out_alpha, _, _ = _render_view(rgb, alpha, brown, 1.0, bg)
        reserved = out_alpha & (idx == brown.colors.index(brown.system["danger_blocked"]))
        self.assertEqual(int(reserved.sum()), 0, "o fundo preso no laço virou danger_blocked")

    def test_every_view_has_one_continuous_cane_from_hand_to_ground(self):
        sheet, codes, palette = self._run(banded_figure())
        self.assertNotIn("BENGALA_AUSENTE", codes)

        white = hex_to_rgb(palette.system["hud_cardstock"])
        red = hex_to_rgb(palette.system["cane_red"])
        for i, name in enumerate(DIRS):
            frame = sheet[64 * i : 64 * (i + 1)]
            rgb, opaque = frame[..., :3].astype(float), frame[..., 3] > 0
            peak = np.maximum(rgb.max(axis=-1), 1)
            lum = rgb @ np.array([0.299, 0.587, 0.114])
            light = (lum > 120) & ((peak - rgb.min(axis=-1)) / peak < 0.25)
            reddish = (rgb[..., 0] > 60) & (rgb[..., 1] < 0.45 * rgb[..., 0]) & (rgb[..., 2] < 0.45 * rgb[..., 0])
            marks = opaque & (light | reddish)
            marks[:34] = False  # metade de baixo do quadro: ali só a bengala tem claro ou vermelho
            labels, count = ndi.label(marks, structure=np.ones((3, 3)))
            self.assertEqual(count, 1, f"{name}: bengala partida ou com restos")
            ys = np.nonzero(marks)[0]
            self.assertLessEqual(int(ys.min()), 43, f"{name}: não chega à mão")
            self.assertGreaterEqual(int(ys.max()), 59, f"{name}: não chega ao chão")
            painted = {tuple(int(v) for v in px) for px in frame[marks][:, :3]}
            self.assertEqual(painted, {white, red}, name)
            self.assertEqual(np.bincount(ys - ys.min()).max(), 1, f"{name}: miolo de bengala vertical tem 1 px")


class NoCaneTests(unittest.TestCase):
    """`cane: "none"`: personagem sem bengala. Nada é procurado nem pintado, e o resto do fundo não vira cor."""

    def test_it_neither_looks_for_a_cane_nor_keeps_magenta_leftovers(self):
        fig = banded_figure()
        fig[20:22, 18:22] = (221, 3, 225, 255)  # magenta preso dentro da figura
        sprite = np.zeros((93, 200, 4), dtype=np.uint8)
        for i in range(4):
            sprite[:, 4 + 50 * i : 46 + 50 * i] = fig
        root = Path(tempfile.mkdtemp())
        self.addCleanup(shutil.rmtree, root, ignore_errors=True)
        raw = root / "art_in" / "lote01" / "raw"
        raw.mkdir(parents=True)
        make_ai_render(sprite, period=(COARSE, COARSE), seed=1).save(raw / "arthur.png")
        base = _palette_from(raw / "arthur.png")
        palette = Palette("t", 1, "draft", dict(SYSTEM_TOKENS), tuple(dict.fromkeys(tuple(base.colors) + (SYSTEM_TOKENS["danger_blocked"],))), {})

        with mock.patch("pixelpipe.recipes.character_sheet.find_cane", side_effect=AssertionError("procurou bengala")):
            result = run(_item("art_in/lote01/raw/arthur.png", cane="none", scale=0.5), _ctx(root, palette))

        self.assertNotIn("BENGALA_AUSENTE", [w.code for w in result.warnings])
        self.assertEqual(result.entries["arthur"]["params"]["cane"], "none")
        sheet = np.array(Image.open(result.files[0]).convert("RGBA"))
        red = (sheet[sheet[..., 3] > 0][:, :3] == np.array(hex_to_rgb(palette.system["danger_blocked"]))).all(axis=1)
        self.assertEqual(int(red.sum()), 0)

    def test_an_unknown_cane_value_is_an_error(self):
        with self.assertRaisesRegex(ValueError, "cane"):
            run(_item("art_in/lote01/raw/nao_existe.png", cane="sim"), _ctx(Path(tempfile.gettempdir()), Palette("t", 1, "draft", dict(SYSTEM_TOKENS), tuple(SYSTEM_TOKENS.values()), {})))


class ClearTrappedBackgroundTests(unittest.TestCase):
    """`clear_trapped_bg`: a fresta entre as pernas com o fundo um pouco fora da tolerância do recorte
    fica vazada, em vez de virar um ponto vermelho no sprite."""

    BG = (255, 0, 255)
    SLIT = (slice(56, 86), slice(19, 22))  # entre as duas pernas de `banded_figure`

    def _render(self, **options):
        fig = banded_figure()
        fig[self.SLIT] = (244, 6, 244, 255)  # quase o fundo: o recorte deixa dentro da figura
        rgb, alpha = fig[..., :3].copy(), fig[..., 3] > 0
        rgb[~alpha] = self.BG
        pal = Palette("t", 1, "draft", dict(SYSTEM_TOKENS), tuple(SYSTEM_TOKENS.values()) + ("#785032", "#E6B496"), {})
        idx, out_alpha, _, _ = _render_view(rgb, alpha, pal, 1.0, self.BG, **options)
        return out_alpha, out_alpha & (idx == pal.colors.index(pal.system["danger_blocked"]))

    def test_by_default_the_slit_is_kept_as_it_always_was(self):
        _, stray = self._render()
        self.assertGreater(int(stray.sum()), 0, "sem a opção, a fresta continua como sempre saiu")

    def test_with_the_option_the_slit_is_see_through_and_nothing_turns_red(self):
        out_alpha, stray = self._render(clear_trapped_bg=True)
        self.assertEqual(int(stray.sum()), 0, "o fundo preso virou danger_blocked")
        pad = 2  # margem em blocos que `_render_view` põe em volta da vista
        self.assertFalse(out_alpha[pad + 70, pad + 20], "o meio da fresta tem de ficar vazado")
        self.assertTrue(out_alpha[pad + 70, pad + 15], "a perna continua lá")

    def test_the_item_option_reaches_the_sheet_and_is_recorded_only_when_on(self):
        sprite = np.zeros((93, 200, 4), dtype=np.uint8)
        for i in range(4):
            sprite[:, 4 + 50 * i : 46 + 50 * i] = banded_figure()
        root = Path(tempfile.mkdtemp())
        self.addCleanup(shutil.rmtree, root, ignore_errors=True)
        raw = root / "art_in" / "lote01" / "raw"
        raw.mkdir(parents=True)
        make_ai_render(sprite, period=(COARSE, COARSE), seed=1).save(raw / "arthur.png")
        ctx = _ctx(root, _palette_from(raw / "arthur.png"))
        src = "art_in/lote01/raw/arthur.png"

        self.assertNotIn("clear_trapped_bg", run(_item(src), ctx).entries["arthur"]["params"])
        cleared = run(_item(src, clear_trapped_bg=True, output="character/fresta_64x320.png"), ctx)
        self.assertIs(cleared.entries["arthur"]["params"]["clear_trapped_bg"], True)

    def test_a_value_that_is_not_a_boolean_is_an_error(self):
        pal = Palette("t", 1, "draft", dict(SYSTEM_TOKENS), tuple(SYSTEM_TOKENS.values()), {})
        with self.assertRaisesRegex(ValueError, "clear_trapped_bg"):
            run(_item("art_in/lote01/raw/nao_existe.png", clear_trapped_bg="sim"), _ctx(Path(tempfile.gettempdir()), pal))


class CleanupOptionTests(unittest.TestCase):
    """`peel_halo` e `recolor` na folha de vistas: o brilho em volta da figura sai e um material muda de cor."""

    SKIN, NEW = (230, 180, 150), (110, 150, 190)

    def setUp(self):
        self.root = Path(tempfile.mkdtemp())
        self.addCleanup(shutil.rmtree, self.root, ignore_errors=True)
        (self.root / "art_in" / "lote01" / "raw").mkdir(parents=True)
        self.palette = Palette("t", 1, "draft", dict(SYSTEM_TOKENS), tuple(SYSTEM_TOKENS.values()) + ("#785032", "#E6B496", "#6E96BE"), {})

    def _sheet(self, name: str, *, halo: bool, **over):
        figure = np.zeros((93, 42, 4), dtype=np.uint8)
        figure[1:92, 8:34] = (120, 80, 50, 255)
        figure[1:30, 12:30] = (*self.SKIN, 255)
        texture = np.random.default_rng(3).integers(-8, 9, size=(93, 42, 1))
        figure[..., :3] = np.clip(figure[..., :3].astype(np.int16) + texture, 0, 255).astype(np.uint8)
        if halo:
            solid = figure[..., 3] > 0
            grown = ndi.binary_dilation(solid)
            figure[grown & ~solid] = (180, 0, 170, 255)
        sprite = np.zeros((93, 200, 4), dtype=np.uint8)
        for i in range(4):
            sprite[:, 4 + 50 * i : 46 + 50 * i] = figure
        make_ai_render(sprite, period=(COARSE, COARSE), bg=(255, 0, 255), jpeg_quality=None, noise_sigma=0).save(self.root / "art_in" / "lote01" / "raw" / name)
        item = _item(f"art_in/lote01/raw/{name}", cane="none", scale=0.5, output=f"character/{name[:-4]}_64x320.png", **over)
        result = run(item, _ctx(self.root, self.palette))
        return result.entries["arthur"]["params"], np.array(Image.open(result.files[0]).convert("RGBA"))

    def test_peel_halo_gives_the_same_sheet_as_the_figure_without_the_halo(self):
        _, plain = self._sheet("limpa.png", halo=False)
        _, kept = self._sheet("halo.png", halo=True)
        params, peeled = self._sheet("casca.png", halo=True, peel_halo=True)
        self.assertFalse((kept == plain).all(), "sem a opção o halo engrossa a figura")
        self.assertTrue((peeled == plain).all())
        self.assertTrue(params["peel_halo"])

    def test_recolor_swaps_a_material_and_is_recorded_only_when_used(self):
        swap = {"#E6B496": "#6E96BE"}
        plain_params, plain = self._sheet("a.png", halo=False)
        params, sheet = self._sheet("b.png", halo=False, recolor=swap)
        self.assertNotIn("recolor", plain_params)
        self.assertNotIn("peel_halo", plain_params)
        self.assertEqual((params["recolor"], params["recolor_tol"]), (swap, 14))
        self.assertTrue((plain[..., :3] == np.array(self.SKIN)).all(axis=-1).any())
        self.assertFalse((sheet[..., :3] == np.array(self.SKIN)).all(axis=-1).any())
        self.assertTrue((sheet[..., :3] == np.array(self.NEW)).all(axis=-1).any())

    def test_a_bad_cleanup_option_is_an_error_before_anything_is_read(self):
        with self.assertRaisesRegex(ValueError, "recolor"):
            run(_item("art_in/lote01/raw/nao_existe.png", recolor={"pele": "#6E96BE"}), _ctx(self.root, self.palette))


class NudgeTests(unittest.TestCase):
    """`nudge`: acerto de registro por vista, em px inteiros. O pivô sai dos sapatos, e numa pose de
    pés escalonados isso joga o corpo para o lado em relação ao idle."""

    def setUp(self):
        sprite = np.zeros((93, 200, 4), dtype=np.uint8)
        for i in range(4):
            sprite[:, 4 + 50 * i : 46 + 50 * i] = banded_figure()
        self.root = Path(tempfile.mkdtemp())
        self.addCleanup(shutil.rmtree, self.root, ignore_errors=True)
        raw = self.root / "art_in" / "lote01" / "raw"
        raw.mkdir(parents=True)
        make_ai_render(sprite, period=(COARSE, COARSE), seed=1).save(raw / "arthur.png")
        self.ctx = _ctx(self.root, _palette_from(raw / "arthur.png"))
        self.src = "art_in/lote01/raw/arthur.png"

    def _sheet(self, output, **over):
        result = run(_item(self.src, output=output, scale=0.5, **over), self.ctx)  # folga no quadro para mover
        return np.array(Image.open(result.files[0])), result.entries["arthur"]["params"]

    def test_it_moves_only_the_named_view_by_whole_pixels_and_is_recorded(self):
        plain, plain_params = self._sheet("character/parado_64x320.png")
        moved, params = self._sheet("character/acertado_64x320.png", nudge={"se": [3, -2]})

        self.assertNotIn("nudge", plain_params)
        self.assertEqual(params["nudge"], {"se": [3, -2]})
        se = slice(64, 128)  # a 2ª linha da folha
        np.testing.assert_array_equal(moved[se][:-2, 3:], plain[se][2:, :-3])
        self.assertFalse(moved[se][-2:, :, 3].any() or moved[se][:, :3, 3].any(), "o que entra pela borda é vazio")
        np.testing.assert_array_equal(moved[:64], plain[:64])
        np.testing.assert_array_equal(moved[128:], plain[128:])

    def test_an_unknown_view_or_a_bad_value_is_an_error(self):
        for bad in ({"x": [1, 0]}, {"s": [1]}, {"s": [0.5, 0]}, {"s": [True, 0]}, [1, 0]):
            with self.subTest(nudge=bad), self.assertRaisesRegex(ValueError, "nudge"):
                run(_item(self.src, nudge=bad), self.ctx)


class SymmetryTests(unittest.TestCase):
    """`symmetric`: nas vistas citadas a redução é centrada no eixo da cabeça."""

    def test_a_symmetric_figure_stays_symmetric(self):
        fig = banded_figure()
        fig[..., :] = 0
        base = _figure(0)
        half = base.shape[1] // 2
        base[:, -half:] = base[:, :half][:, ::-1]
        sprite = np.zeros((93, 200, 4), dtype=np.uint8)
        for i in range(4):
            sprite[: base.shape[0], 4 + 50 * i : 4 + 50 * i + base.shape[1]] = base
        root = Path(tempfile.mkdtemp())
        self.addCleanup(shutil.rmtree, root, ignore_errors=True)
        raw = root / "art_in" / "lote01" / "raw"
        raw.mkdir(parents=True)
        make_ai_render(sprite, period=(COARSE, COARSE), jpeg_quality=None, noise_sigma=0).save(raw / "arthur.png")
        # só as cores da figura: a paleta tirada do JPEG ruidoso partiria cada área em vários tons
        cores = tuple("#%02x%02x%02x" % tuple(int(v) for v in c) for c in np.unique(base[base[..., 3] > 0][:, :3], axis=0))
        palette = Palette("t", 1, "draft", dict(SYSTEM_TOKENS), tuple(dict.fromkeys(tuple(SYSTEM_TOKENS.values()) + cores)), {})
        names = list(_item("x").get("views", ["s", "se", "e", "n"]))
        for scale in (0.5, 0.57, 0.63):
            with self.subTest(scale=scale):
                item = _item("art_in/lote01/raw/arthur.png", cane="none", scale=scale, symmetric=names, output=f"character/s{int(scale * 100)}.png")
                shutil.rmtree(root / "godot", ignore_errors=True)
                result = run(item, _ctx(root, palette))
                self.assertEqual(result.entries["arthur"]["params"]["symmetric"], names)
                frame = np.array(Image.open(result.files[0]).convert("RGBA"))[:64, :64]
                rows, cols = np.nonzero(frame[..., 3])
                crop = frame[rows.min() : rows.max() + 1, cols.min() : cols.max() + 1]
                self.assertEqual(int((crop != crop[:, ::-1]).any(axis=-1).sum()), 0)

    def test_an_unknown_view_name_is_an_error(self):
        palette = Palette("t", 1, "draft", dict(SYSTEM_TOKENS), tuple(SYSTEM_TOKENS.values()), {})
        with self.assertRaisesRegex(ValueError, "symmetric"):
            run(_item("art_in/lote01/raw/nao_existe.png", symmetric=["sw"]), _ctx(Path(tempfile.gettempdir()), palette))


class RealArthurTests(unittest.TestCase):
    def test_real_arthur_sheet(self):
        src = corpus_file("character_sheets/arthur.jpg")
        palette = _palette_from(src)
        tmp = Path(tempfile.mkdtemp())
        try:
            result = run(_item(str(src)), _ctx(tmp, palette))
            entry = result.entries["arthur"]
            sheet = np.array(Image.open(result.files[0]))
            self.assertEqual(sheet.shape, (320, 64, 4))
            heights = [r["body_height_px"] for r in entry["rows"]]
            for h in heights:
                self.assertTrue(59 <= h <= 63, heights)
            self.assertNotIn("GRADE_NAO_DETECTADA", [w.code for w in result.warnings])
        finally:
            shutil.rmtree(tmp, ignore_errors=True)


if __name__ == "__main__":
    unittest.main()
