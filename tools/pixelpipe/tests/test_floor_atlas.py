import json
import tempfile
import unittest
from pathlib import Path

import numpy as np
from PIL import Image
from scipy import ndimage as ndi

from pixelpipe.color import hex_to_rgb
from pixelpipe.errors import AtlasVazio, CaminhoProibido, EscopoDoManifest
from pixelpipe.floor import (
    LIGHT_TARGETS,
    classify_light,
    dedupe,
    discard_border,
    diamond_mask,
    flatten_light,
    inpaint_overlays,
    is_anomalous,
    normalize_light,
    pack_atlas,
)
from pixelpipe.manifest import merge_entry, new_manifest, save_manifest
from pixelpipe.palette import build_palette
from pixelpipe.recipes import RECIPES, RunContext
from pixelpipe.recipes import floor_atlas
from tests.support import FINE, corpus_file, make_ai_render
from tests.test_floor_lattice import BG, GROOVE, TOP, U, V

LUMA = np.array([0.299, 0.587, 0.114])
CROSS = ndi.generate_binary_structure(2, 1)
MASK = diamond_mask()
WOOD = (125, 84, 52)  # luma ~92,6
AMBER = (255, 200, 110)
DARK_X = (28, 18, 12)
BLUE = (60, 110, 170)
OUTLINE = (0x1A, 0x12, 0x0C)


def _luma(rgb: np.ndarray) -> np.ndarray:
    return rgb.astype(float) @ LUMA


def _wood_tile(seed: int = 0, base=WOOD, grain: int = 5) -> np.ndarray:
    """Ladrilho 64x32 com grão por pixel; fora do losango, zero."""
    rng = np.random.default_rng(seed)
    rgb = np.clip(np.array(base, dtype=int) + rng.integers(-grain, grain + 1, size=(32, 64, 1)), 0, 255).astype(np.uint8)
    rgb[~MASK] = 0
    return rgb


def _border(mask: np.ndarray) -> np.ndarray:
    return mask & ~ndi.binary_erosion(mask, structure=CROSS, border_value=0)


# ---------------------------------------------------------------- unidades de floor.py


class InpaintTests(unittest.TestCase):
    def test_inpaint_removes_marker_and_x_using_only_tile_colors(self):
        base = _wood_tile(1)
        tile = base.copy()
        tile[10:13, 20:25] = AMBER  # marcador ambar ~5x3
        tile[18:22, 40:46] = AMBER  # seta ~6x4
        for d in range(-3, 4):  # x ~7x7 no centro, traco de 2 px
            for x in (32 + d, 32 - d):
                tile[16 + d, x : x + 2] = DARK_X
        out = inpaint_overlays(tile, MASK)

        self.assertEqual(out.shape, tile.shape)
        self.assertEqual(out.dtype, np.uint8)
        base_colors = {tuple(c) for c in base[MASK]}
        self.assertLessEqual({tuple(c) for c in out[MASK]}, base_colors)  # nenhuma cor nova
        self.assertFalse((out[MASK] == np.array(AMBER)).all(axis=1).any())
        self.assertFalse((out[MASK] == np.array(DARK_X)).all(axis=1).any())
        self.assertFalse(out[~MASK].any())
        # so mexe perto do que foi pintado: longe das marcas o ladrilho fica igual
        far = MASK.copy()
        far[6:26, 10:50] = False
        np.testing.assert_array_equal(out[far], tile[far])

    def test_inpaint_leaves_clean_tile_alone(self):
        tile = _wood_tile(2)
        np.testing.assert_array_equal(inpaint_overlays(tile, MASK), tile)


class BorderTests(unittest.TestCase):
    def test_discard_border_replaces_inherited_ring_with_interior_colors(self):
        base = _wood_tile(8)
        tile = base.copy()
        ring = MASK & ~ndi.binary_erosion(MASK, structure=CROSS, iterations=2, border_value=0)
        tile[ring] = BLUE  # contorno/fresta herdados da IA: 2 px de cor estranha em volta do losango
        out = discard_border(tile, MASK)
        interior = ndi.binary_erosion(MASK, structure=CROSS, iterations=2, border_value=0)
        np.testing.assert_array_equal(out[interior], tile[interior])
        self.assertFalse((out[MASK] == np.array(BLUE)).all(axis=1).any())
        self.assertLessEqual({tuple(c) for c in out[ring]}, {tuple(c) for c in base[interior]})
        self.assertFalse(out[~MASK].any())


class LightTests(unittest.TestCase):
    def test_flatten_light_removes_gradient_and_classify_three_classes(self):
        ramp = np.linspace(0.6, 1.4, 64)[None, :, None]  # luz cai da direita para a esquerda
        tile = np.clip(_wood_tile(3).astype(float) * ramp, 0, 255).astype(np.uint8)
        tile[~MASK] = 0

        def slope(rgb):
            yy, xx = np.mgrid[0:32, 0:64]
            a = np.c_[xx[MASK], yy[MASK], np.ones(MASK.sum())]
            return np.linalg.lstsq(a, _luma(rgb)[MASK], rcond=None)[0][:2]

        flat = flatten_light(tile, MASK)
        self.assertGreater(abs(slope(tile)[0]), 0.8)
        self.assertLess(np.abs(slope(flat)).max(), 0.1)
        self.assertAlmostEqual(_luma(flat)[MASK].mean(), _luma(tile)[MASK].mean(), delta=2.0)  # so remove o plano
        self.assertFalse(flat[~MASK].any())

        for luma_rgb, want in (((70, 48, 30), "dark"), ((125, 84, 52), "mid"), ((165, 112, 70), "light")):
            flat_tile = np.zeros((32, 64, 3), dtype=np.uint8)
            flat_tile[MASK] = luma_rgb
            self.assertEqual(classify_light(flat_tile, MASK), want, msg=str(luma_rgb))

    def test_normalize_light_moves_median_luma_to_class_target(self):
        for base in ((70, 48, 30), (125, 84, 52), (165, 112, 70)):
            tile = _wood_tile(4, base=base)
            cls = classify_light(tile, MASK)
            out = normalize_light(tile, MASK)
            self.assertEqual(classify_light(out, MASK), cls)
            self.assertAlmostEqual(float(np.median(_luma(out)[MASK])), LIGHT_TARGETS[cls], delta=1.5)
        self.assertEqual(LIGHT_TARGETS, {"dark": 72, "mid": 92, "light": 112})

    def test_classify_light_rejects_empty_mask(self):
        with self.assertRaises(ValueError):
            classify_light(np.zeros((32, 64, 3), dtype=np.uint8), np.zeros((32, 64), dtype=bool))


class QaTests(unittest.TestCase):
    def test_is_anomalous_rejects_foreign_color_patch(self):
        self.assertFalse(is_anomalous(_wood_tile(5), MASK))
        for w, h, want in ((3, 3, False), (4, 3, True), (6, 5, True)):  # 9 px passa; 12 e 30 px reprovam
            tile = _wood_tile(5)
            tile[14 : 14 + h, 30 : 30 + w] = BLUE
            self.assertEqual(is_anomalous(tile, MASK), want, msg=f"{w}x{h}")

    def test_is_anomalous_ignores_patch_on_the_border_ring(self):
        tile = _wood_tile(5)
        edge = np.argwhere(_border(MASK))[:30]
        tile[edge[:, 0], edge[:, 1]] = BLUE  # o anel de 2 px do losango nao conta (e redesenhado)
        self.assertFalse(is_anomalous(tile, MASK))


class DedupeAndAtlasTests(unittest.TestCase):
    def test_dedupe_mae_threshold_4(self):
        a = _wood_tile(6).astype(int)
        tiles = [
            a.astype(np.uint8),
            (a + 2).astype(np.uint8),  # MAE 2 -> duplicado de 0
            (a + 4).astype(np.uint8),  # MAE 4 exato -> distinto
            (a + 5).astype(np.uint8),  # MAE 1 de #2 -> duplicado de 2
        ]
        self.assertEqual(dedupe(tiles), [0, 2])
        self.assertEqual(dedupe(tiles, mae_min=6.0), [0])
        self.assertEqual(dedupe(tiles, mae_min=0.5), [0, 1, 2, 3])
        self.assertEqual(dedupe([]), [])

    def test_dedupe_compares_only_opaque_pixels_of_rgba(self):
        a = np.zeros((32, 64, 4), dtype=np.uint8)
        a[MASK, :3] = (100, 70, 40)
        a[MASK, 3] = 255
        b = a.copy()
        b[MASK, :3] += 3  # MAE 3 no losango (seria 1,5 sobre os 2048 px)
        self.assertEqual(dedupe([a, b]), [0])
        b[MASK, :3] += 2  # MAE 5
        self.assertEqual(dedupe([a, b]), [0, 1])

    def test_pack_atlas_eight_columns_512x96_for_23_tiles(self):
        tiles = [np.full((32, 64, 3), 10 + k, dtype=np.uint8) for k in range(23)]
        masks = [MASK] * 23
        atlas, index = pack_atlas(tiles, masks)
        self.assertEqual(atlas.shape, (96, 512, 4))
        self.assertEqual(atlas.dtype, np.uint8)
        self.assertEqual(len(index), 23)
        self.assertEqual(index[0], {"col": 0, "row": 0})
        self.assertEqual(index[8], {"col": 0, "row": 1})
        self.assertEqual(index[22], {"col": 6, "row": 2})
        cell = atlas[32:64, 64:128]  # tile 9 = coluna 1, linha 1
        np.testing.assert_array_equal(cell[..., 3] > 0, MASK)
        self.assertEqual(set(np.unique(cell[..., 3])), {0, 255})
        self.assertTrue((cell[MASK][:, :3] == 19).all())
        self.assertFalse(cell[~MASK].any())  # fora do losango: RGBA todo zero
        self.assertFalse(atlas[64:96, 7 * 64 :].any())  # celula 23 (vazia) e transparente

    def test_pack_atlas_rejects_empty_list_with_atlas_vazio(self):
        with self.assertRaises(AtlasVazio):
            pack_atlas([], [])


# ---------------------------------------------------------------- receita (cena sintetica)

LIGHT_TONE, MID_TONE, DARK_TONE = (175, 118, 74), (125, 84, 52), (100, 66, 40)  # luma ~130, ~93, ~73 (a fresta puxa a mediana pra baixo)
CLEAN = [(1, 1), (1, 3), (3, 1)]  # claro, medio, escuro
X_TILE, FURNITURE = (2, 2), (3, 3)
SCENE_TONES = {(1, 1): LIGHT_TONE, (1, 3): MID_TONE, (3, 1): DARK_TONE, X_TILE: (135, 100, 58), FURNITURE: MID_TONE}


def _scene(seed: int = 0, tones=SCENE_TONES) -> np.ndarray:
    """Piso 5x5 nativo (268x480): frestas de 4 px, madeira com veio diagonal por ladrilho, `×` e movel."""
    rng = np.random.default_rng(seed)
    yy, xx = np.mgrid[0:268, 0:480].astype(float)
    inv = np.linalg.inv(np.array([[U[0], V[0]], [U[1], V[1]]]))
    a = inv[0, 0] * (xx - TOP[0]) + inv[0, 1] * (yy - TOP[1])
    b = inv[1, 0] * (xx - TOP[0]) + inv[1, 1] * (yy - TOP[1])
    inside = (a >= 0) & (a < 5) & (b >= 0) & (b < 5)
    row, col = np.clip(a.astype(int), 0, 4), np.clip(b.astype(int), 0, 4)
    colors = np.empty((5, 5, 3), dtype=float)
    colors[:] = MID_TONE
    for key, tone in tones.items():
        colors[key] = tone
    phase = (np.arange(25).reshape(5, 5) * 1.9 + seed)[row, col]
    veio = 1 + 0.18 * np.sin(xx * 0.9 + yy * 0.5 + phase)  # veio forte: ladrilhos de uma classe nao se repetem
    groove = inside & (
        (np.abs(a - np.rint(a)) / np.linalg.norm(inv[0]) < 2.0) | (np.abs(b - np.rint(b)) / np.linalg.norm(inv[1]) < 2.0)
    )
    img = np.empty((268, 480, 3), dtype=np.uint8)
    img[:] = BG
    wood = np.clip(colors[row, col] * veio[..., None] + rng.integers(-4, 5, size=(268, 480, 1)), 0, 255)
    img[inside] = wood[inside].astype(np.uint8)
    img[groove] = GROOVE
    cx, cy = (int(round(TOP[0] + 2.5 * (U[0] + V[0]))), int(round(TOP[1] + 2.5 * (U[1] + V[1]))))
    for d in range(-3, 4):  # x de 7x7, traco de 2 px, no centro do ladrilho (2, 2)
        for x in (cx + d, cx - d):
            img[cy + d, x : x + 2] = DARK_X
    fx = int(round(TOP[0] + 3.5 * (U[0] + V[0])))
    fy = int(round(TOP[1] + 3.5 * (U[1] + V[1])))
    img[fy - 5 : fy + 5, fx - 8 : fx + 8] = BLUE  # movel sobre o ladrilho (3, 3)
    return img


def _render(scene: np.ndarray, seed: int = 0) -> Image.Image:
    sprite = np.dstack([scene, np.full(scene.shape[:2], 255, dtype=np.uint8)])
    return make_ai_render(sprite, period=(FINE, FINE), phase=(0.0, 0.0), size=(2752, 1536), origin=(0, 0), jpeg_quality=None, seed=seed)


def _ctx(root: Path, palette) -> RunContext:
    return RunContext(
        root=root,
        palette=palette,
        out_dir=root / "godot" / "assets" / "sprites" / "pipeline",
        work_dir=root / "art_work" / "lote01",
        corpus=None,
    )


def _write_sources(path: Path, sources: dict) -> Path:
    path.write_text(json.dumps({"sources": sources}), encoding="utf-8")
    return path


def _wood_palette(scene: np.ndarray):
    wood = scene[scene[..., 0].astype(int) > scene[..., 2].astype(int) + 30]  # sem fundo, frestas nem movel
    return build_palette({"floor": [wood]})


class RecipeSyntheticTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls._tmp = tempfile.TemporaryDirectory()
        cls.tmp = Path(cls._tmp.name)
        raw = cls.tmp / "art_in" / "lote01" / "raw"
        raw.mkdir(parents=True)
        scene, other = _scene(), _scene(seed=7, tones={(2, 4): DARK_TONE})
        _render(scene).save(raw / "cena_a.png")
        _render(other, seed=1).save(raw / "cena_b.png")
        cls.sources = _write_sources(
            cls.tmp / "floor_sources.json",
            {
                "cena_a": {"file": "cena_a.png", "camera": "quarto", "clean": [list(t) for t in CLEAN], "inpaint": [list(X_TILE)]},
                "cena_b": {"file": "cena_b.png", "camera": "quarto", "clean": [[2, 4]], "inpaint": []},
                "cena_mov": {"file": "cena_a.png", "camera": "quarto", "clean": [list(FURNITURE)], "inpaint": []},
            },
        )
        cls.palette = _wood_palette(scene)
        cls.ctx = _ctx(cls.tmp, cls.palette)
        cls.item = {"id": "floor_wood", "recipe": "floor_atlas", "sources": ["cena_a", "cena_b"], "sources_file": str(cls.sources)}
        cls.result = floor_atlas.run(cls.item, cls.ctx)
        cls.entry = cls.result.entries["floor_wood"]
        cls.path = cls.ctx.out_dir / "tilemap" / "floor_wood_atlas_64x32.png"

    @classmethod
    def tearDownClass(cls):
        cls._tmp.cleanup()

    def _atlas(self) -> np.ndarray:
        with Image.open(self.path) as img:
            return np.array(img.convert("RGBA"))

    def test_registered_and_only_expected_tiles_enter(self):
        self.assertIs(RECIPES["floor_atlas"], floor_atlas.run)
        origins = sorted((t["origin"]["source"], tuple(t["origin"]["tile"])) for t in self.entry["tiles"])
        # 3 limpos + o com `x` (inpaint) + 1 da outra imagem; o movel (3, 3) nao esta em clean/inpaint
        self.assertEqual(origins, [("cena_a", (1, 1)), ("cena_a", (1, 3)), ("cena_a", (2, 2)), ("cena_a", (3, 1)), ("cena_b", (2, 4))])
        self.assertEqual(self.result.files, [self.path])

    def test_x_tile_has_no_dark_cross_left(self):
        atlas = self._atlas()
        col, row = next((t["col"], t["row"]) for t in self.entry["tiles"] if t["origin"]["tile"] == list(X_TILE))
        cell = atlas[row * 32 : (row + 1) * 32, col * 64 : (col + 1) * 64]
        centre = cell[10:23, 24:41, :3].astype(float) @ LUMA
        self.assertGreater(centre.min(), 40)  # o `x` tinha luma ~20

    def test_every_tile_binary_alpha_1024_palette_and_outline(self):
        atlas = self._atlas()
        colors = {hex_to_rgb(c) for c in self.palette.colors}
        self.assertEqual(atlas.shape[:2], (32, 512))
        self.assertEqual(self.entry["output"]["w"], 512)
        for t in self.entry["tiles"]:
            cell = atlas[t["row"] * 32 : (t["row"] + 1) * 32, t["col"] * 64 : (t["col"] + 1) * 64]
            alpha = cell[..., 3]
            self.assertEqual(set(np.unique(alpha)), {0, 255})
            self.assertEqual(int((alpha == 255).sum()), 1024)
            np.testing.assert_array_equal(alpha == 255, MASK)
            self.assertLessEqual({tuple(c) for c in cell[MASK][:, :3]}, colors)
            self.assertTrue((cell[_border(MASK)][:, :3] == OUTLINE).all())
            inner = ndi.binary_erosion(MASK, structure=CROSS)
            self.assertFalse((cell[inner][:, :3] == OUTLINE).all())  # o miolo nao e so contorno
            self.assertFalse(cell[~MASK].any())

    def test_light_classes_and_manifest_entry(self):
        by_origin = {(t["origin"]["source"], tuple(t["origin"]["tile"])): t["light_class"] for t in self.entry["tiles"]}
        self.assertEqual(by_origin[("cena_a", (1, 1))], "light")
        self.assertEqual(by_origin[("cena_a", (1, 3))], "mid")
        self.assertEqual(by_origin[("cena_a", (3, 1))], "dark")
        self.assertEqual(by_origin[("cena_b", (2, 4))], "dark")
        order = [t["light_class"] for t in self.entry["tiles"]]
        self.assertEqual(order, sorted(order, key=("dark", "mid", "light").index))  # dark, mid, light no atlas
        self.assertEqual([(t["col"], t["row"]) for t in self.entry["tiles"]], [(k, 0) for k in range(5)])
        e = self.entry
        self.assertEqual((e["kind"], e["status"], e["recipe"]), ("floor_atlas", "candidate", "floor_atlas"))
        self.assertEqual(e["output"]["path"], "tilemap/floor_wood_atlas_64x32.png")
        self.assertEqual((e["output"]["tile_w"], e["output"]["tile_h"], e["output"]["cols"]), (64, 32, 8))
        self.assertEqual(e["palette"]["sha256"], self.palette.sha256())
        self.assertEqual([f["path"] for f in e["source"]["files"]], ["art_in/lote01/raw/cena_a.png", "art_in/lote01/raw/cena_b.png"])
        self.assertEqual((e["known_issues"], e["waiver"]), ([], None))

    def test_deterministic_and_does_not_overwrite_foreign_file(self):
        item = dict(self.item, id="floor_det", output="tilemap/floor_det.png")
        first = floor_atlas.run(item, self.ctx)
        target = self.ctx.out_dir / "tilemap" / "floor_det.png"
        before = target.read_bytes()
        manifest = new_manifest(self.palette)
        merge_entry(manifest, "floor_det", first.entries["floor_det"])
        save_manifest(manifest, self.ctx.out_dir / "manifest.json")  # agora o arquivo e "nosso"
        second = floor_atlas.run(item, self.ctx)
        self.assertEqual(target.read_bytes(), before)
        self.assertEqual(second.entries["floor_det"], first.entries["floor_det"])
        foreign = self.ctx.out_dir / "tilemap" / "alheio.png"
        foreign.write_bytes(b"nao e do pipeline")
        with self.assertRaises(CaminhoProibido):
            floor_atlas.run(dict(item, output="tilemap/alheio.png"), self.ctx)
        self.assertEqual(foreign.read_bytes(), b"nao e do pipeline")

    def test_another_id_cannot_overwrite_the_default_atlas_of_a_listed_asset(self):
        manifest_path = self.ctx.out_dir / "manifest.json"
        manifest = new_manifest(self.palette)
        merge_entry(manifest, "floor_wood", self.entry)  # o atlas padrão pertence a floor_wood
        save_manifest(manifest, manifest_path)
        self.addCleanup(manifest_path.unlink)
        before = self.path.read_bytes()
        intruder = {k: v for k, v in self.item.items() if k != "output"} | {"id": "floor_outro"}  # sem `output`: cai no caminho padrão fixo
        with self.assertRaises(CaminhoProibido) as err:
            floor_atlas.run(intruder, self.ctx)
        self.assertIn("floor_wood", str(err.exception))
        self.assertEqual(self.path.read_bytes(), before)
        self.assertEqual(floor_atlas.run(self.item, self.ctx).entries["floor_wood"], self.entry)  # o dono pode refazer

    def test_furniture_tile_listed_as_clean_is_rejected_by_qa(self):
        item = dict(self.item, id="floor_mov", sources=["cena_a", "cena_mov"], output="tilemap/floor_mov.png")
        result = floor_atlas.run(item, self.ctx)
        origins = {(t["origin"]["source"], tuple(t["origin"]["tile"])) for t in result.entries["floor_mov"]["tiles"]}
        self.assertNotIn(("cena_mov", FURNITURE), origins)
        self.assertEqual(len(origins), 4)
        self.assertTrue(any(w.code == "LADRILHO_ANOMALO" for w in result.warnings))

    def test_recipe_raises_atlas_vazio_when_no_usable_tiles(self):
        item = dict(self.item, id="floor_vazio", sources=["cena_mov"], output="tilemap/floor_vazio.png")
        with self.assertRaises(AtlasVazio) as err:
            floor_atlas.run(item, self.ctx)
        self.assertIn("ATLAS_VAZIO", str(err.exception))
        self.assertTrue(err.exception.hint)
        self.assertFalse((self.ctx.out_dir / "tilemap" / "floor_vazio.png").exists())  # nunca grava atlas vazio

    def test_unknown_source_id_raises_escopo_do_manifesto_with_hint(self):
        item = dict(self.item, sources=["cena_a", "fantasma"], output="tilemap/floor_fantasma.png")
        with self.assertRaises(EscopoDoManifest) as err:
            floor_atlas.run(item, self.ctx)
        self.assertIn("fantasma", str(err.exception))
        self.assertTrue(err.exception.hint)

    def test_unsafe_output_path_is_refused_before_writing(self):
        for bad in ("../fora.png", "/abs/fora.png"):
            with self.assertRaises(CaminhoProibido, msg=bad):
                floor_atlas.run(dict(self.item, output=bad), self.ctx)
        self.assertFalse((self.ctx.out_dir.parent / "fora.png").exists())

    def test_raw_dir_override_and_default_lote_dir(self):
        moved = self.tmp / "outras"
        moved.mkdir(exist_ok=True)
        (moved / "cena_a.png").write_bytes((self.tmp / "art_in" / "lote01" / "raw" / "cena_a.png").read_bytes())
        item = dict(self.item, id="floor_raw", sources=["cena_a"], raw_dir=str(moved), output="tilemap/floor_raw.png")
        result = floor_atlas.run(item, self.ctx)
        self.assertEqual(result.entries["floor_raw"]["source"]["files"][0]["path"], "outras/cena_a.png")
        missing = dict(item, raw_dir=str(self.tmp / "nada"), output="tilemap/floor_raw_nada.png")
        with self.assertRaises(FileNotFoundError):
            floor_atlas.run(missing, self.ctx)


# ---------------------------------------------------------------- fontes reais (corpus)


class CorpusFloorTests(unittest.TestCase):
    def test_real_floor_atlas_between_18_and_28_variants_all_three_light_classes(self):
        raw = corpus_file("images/00_00_d.jpg").parent
        for name in ("01_02_c", "00_00_b", "01_01_a"):
            corpus_file(f"images/{name}.jpg")
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            item = {"id": "floor_wood", "recipe": "floor_atlas", "raw_dir": str(raw), "sources": ["00_00_d", "01_02_c", "00_00_b", "01_01_a"]}
            prepared = floor_atlas.prepare(item, _ctx(root, None))
            palette = build_palette({"floor": [t.rgb[t.mask] for t in prepared.tiles]})
            result = floor_atlas.build(item, _ctx(root, palette), prepared)
            entry = result.entries["floor_wood"]
            classes = [t["light_class"] for t in entry["tiles"]]
            self.assertTrue(18 <= len(classes) <= 28, msg=f"{len(classes)} variantes: {classes}")
            self.assertEqual(set(classes), {"dark", "mid", "light"})
            with Image.open(root / "godot" / "assets" / "sprites" / "pipeline" / entry["output"]["path"]) as img:
                self.assertEqual(img.size, (512, 32 * ((len(classes) + 7) // 8)))


if __name__ == "__main__":
    unittest.main()
