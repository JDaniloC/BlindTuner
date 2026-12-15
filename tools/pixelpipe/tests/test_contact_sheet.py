import tempfile
import unittest
from pathlib import Path

import numpy as np
from PIL import Image
from scipy import ndimage as ndi

from pixelpipe import contact_sheet
from pixelpipe.contact_sheet import iso_tile_center, render_contact_sheet, render_floor_review_sheet, render_iso_mock
from pixelpipe.floor import Lattice, diamond_mask
from pixelpipe.manifest import new_manifest
from tests.support import palette_for

VOID = (0x1B, 0x18, 0x21)
LIT = (0xA4, 0x6B, 0x47)
OUTLINE = (0x1A, 0x12, 0x0C)
TILE_A = (120, 84, 52)
TILE_B = (90, 70, 60)
PROP_COLORS = [(200, 40, 40), (40, 200, 60), (30, 60, 220), (250, 250, 10)]


def prop_sprite() -> np.ndarray:
    """6x5 RGBA com o canto (0,0) opaco e unico, algumas lacunas transparentes."""
    sprite = np.zeros((5, 6, 4), dtype=np.uint8)
    rng = np.random.default_rng(4)
    sprite[..., :3] = np.array(PROP_COLORS[1:], dtype=np.uint8)[rng.integers(0, 3, size=(5, 6))]
    sprite[..., 3] = 255
    sprite[1, 2:4, 3] = 0
    sprite[3, 0, 3] = 0
    sprite[0, 0] = (*PROP_COLORS[0], 255)
    return sprite


def tile(body) -> np.ndarray:
    mask = diamond_mask()
    img = np.zeros((32, 64, 4), dtype=np.uint8)
    img[mask] = (*body, 255)
    rim = mask & ~ndi.binary_erosion(mask, structure=ndi.generate_binary_structure(2, 1))
    img[rim] = (*OUTLINE, 255)
    return img


def character_rgba() -> np.ndarray:
    sheet = np.zeros((320, 64, 4), dtype=np.uint8)
    for k in range(5):
        sheet[k * 64 + 30 : k * 64 + 61, 28:36] = (10 + 40 * k, 200, 90, 255)
    return sheet


def save(path: Path, rgba) -> Path:
    path.parent.mkdir(parents=True, exist_ok=True)
    Image.fromarray(np.asarray(rgba, dtype=np.uint8), "RGBA").save(path)
    return path


def entry(asset_id, kind, rel, rgba, **extra) -> dict:
    height, width = rgba.shape[:2]
    return {
        "id": asset_id,
        "kind": kind,
        "status": "candidate",
        "output": {"path": rel, "w": width, "h": height, **extra.pop("output", {})},
        "known_issues": [],
        "waiver": None,
        **extra,
    }


def find_block(sheet: np.ndarray, block: np.ndarray) -> bool:
    """Procura `block` (h, w, 3) em `sheet`, partindo dos pixels que casam com o canto (0, 0)."""
    h, w = block.shape[:2]
    hits = np.argwhere((sheet == block[0, 0]).all(axis=-1))
    for y, x in hits:
        if y + h <= sheet.shape[0] and x + w <= sheet.shape[1] and np.array_equal(sheet[y : y + h, x : x + w], block):
            return True
    return False


class ContactSheetTests(unittest.TestCase):
    def setUp(self):
        self._tmp = tempfile.TemporaryDirectory()
        self.dir = Path(self._tmp.name)
        self.addCleanup(self._tmp.cleanup)
        self.root = self.dir / "pipeline"
        self.sprite = prop_sprite()
        self.palette = palette_for(self.sprite)

    def manifest(self, *, prop=True, atlas=True, arthur=True) -> dict:
        m = new_manifest(self.palette)
        if prop:
            save(self.root / "furniture/crate_6x5.png", self.sprite)
            m["assets"]["crate"] = entry("crate", "prop", "furniture/crate_6x5.png", self.sprite, pivot={"anchor": "base_center", "x": 3, "y": 4})
        if atlas:
            img = np.concatenate([tile(TILE_A), tile(TILE_B)], axis=1)
            save(self.root / "floor/atlas_64x32.png", img)
            m["assets"]["floor"] = entry(
                "floor", "floor_atlas", "floor/atlas_64x32.png", img,
                output={"tile_w": 64, "tile_h": 32, "cols": 2},
                tiles=[{"col": 0, "row": 0, "light_class": "mid"}, {"col": 1, "row": 0, "light_class": "mid"}],
            )
        if arthur:
            sheet = character_rgba()
            save(self.root / "character/arthur_idle_64x320.png", sheet)
            dirs = ["s", "se", "e", "ne", "n"]
            m["assets"]["arthur"] = entry(
                "arthur", "character_sheet", "character/arthur_idle_64x320.png", sheet,
                output={"frame_w": 64, "frame_h": 64, "frames": 1, "rows": 5},
                pivot={"x": 32, "y": 60},
                flip_for={"sw": "se", "w": "e", "nw": "ne"},
                rows=[{"dir": d, "status": "candidate", "known_issues": [], "waiver": None} for d in dirs],
            )
        return m

    def render(self, name="sheet.png", **kwargs) -> Path:
        return render_contact_sheet(self.manifest(**kwargs), self.root, self.dir / name, palette=self.palette)

    @staticmethod
    def pixels(path: Path) -> np.ndarray:
        with Image.open(path) as img:
            return np.array(img.convert("RGB"), dtype=np.uint8)

    def test_sheet_is_deterministic_png(self):
        first = self.render("one.png")
        second = self.render("two.png")
        self.assertEqual(first, self.dir / "one.png")
        data = first.read_bytes()
        self.assertEqual(data[:8], b"\x89PNG\r\n\x1a\n")
        self.assertEqual(data, second.read_bytes())
        with Image.open(first) as img:
            self.assertEqual(img.mode, "RGB")
            self.assertGreater(img.width, 100)
            self.assertGreater(img.height, 100)

    def test_4x_region_is_exact_nearest_of_sprite(self):
        sheet = self.pixels(self.render())
        alpha = np.kron(self.sprite[..., 3:] > 0, np.ones((4, 4, 1), dtype=bool))
        rgb = np.kron(self.sprite[..., :3], np.ones((4, 4, 1), dtype=np.uint8))
        for name, background in (("void", VOID), ("piso aceso", LIT)):
            expected = np.where(alpha, rgb, np.array(background, dtype=np.uint8))
            self.assertTrue(find_block(sheet, expected), f"4x sobre {name} nao encontrado")
        one_x = np.where(self.sprite[..., 3:] > 0, self.sprite[..., :3], np.array(VOID, dtype=np.uint8))
        self.assertTrue(find_block(sheet, one_x), "1x sobre void nao encontrado")

    def test_grayscale_rendition_has_no_color(self):
        with_prop = self.pixels(self.render(atlas=False, arthur=False))
        luma = np.rint(self.sprite[..., :3].astype(float) @ np.array([0.299, 0.587, 0.114])).astype(np.uint8)
        gray = np.where((self.sprite[..., 3] > 0)[..., None], luma[..., None].repeat(3, axis=-1), np.array(VOID, dtype=np.uint8))
        expected = np.kron(gray, np.ones((4, 4, 1), dtype=np.uint8))
        self.assertTrue(find_block(with_prop, expected))

    def test_swatch_contains_every_palette_color(self):
        sheet = self.pixels(self.render("bare.png", prop=False, atlas=False, arthur=False))
        flat = sheet.reshape(-1, 3)
        for color in self.palette.rgb():
            count = int((flat == color).all(axis=1).sum())
            self.assertGreaterEqual(count, contact_sheet.SWATCH**2, f"cor {tuple(color)} sem amostra inteira")

    def test_iso_mock_has_void_background_and_floor_tiles(self):
        mock = render_iso_mock(self.manifest(prop=False, arthur=False), self.root, palette=self.palette)
        self.assertEqual(mock.dtype, np.uint8)
        self.assertEqual(mock.shape[2], 3)
        for corner in (mock[0, 0], mock[0, -1], mock[-1, 0], mock[-1, -1]):
            self.assertEqual(tuple(corner), VOID)
        cx, cy = iso_tile_center(3, 3)
        self.assertIn(tuple(mock[cy, cx]), {TILE_A, TILE_B})
        flat = mock.reshape(-1, 3)
        for body in (TILE_A, TILE_B):
            self.assertGreater(int((flat == body).all(axis=1).sum()), 400)
        self.assertGreater(int((flat == OUTLINE).all(axis=1).sum()), 100)
        self.assertEqual(tuple(mock[0, mock.shape[1] // 2]), VOID)  # nada acima do ladrilho (0,0)

    def test_iso_mock_places_props_and_arthur_views(self):
        mock = render_iso_mock(self.manifest(), self.root, palette=self.palette)
        flat = mock.reshape(-1, 3)
        for color in PROP_COLORS:
            self.assertTrue((flat == color).all(axis=1).any(), f"prop sem a cor {color}")
        for k in range(5):
            self.assertTrue((flat == (10 + 40 * k, 200, 90)).all(axis=1).any(), f"Arthur sem a vista {k}")
        again = render_iso_mock(self.manifest(), self.root, palette=self.palette)
        np.testing.assert_array_equal(mock, again)

    def test_missing_files_and_empty_manifest_do_not_crash(self):
        m = self.manifest(prop=False, atlas=False, arthur=False)
        m["assets"]["ghost"] = entry("ghost", "prop", "furniture/ghost_6x5.png", self.sprite)
        out = render_contact_sheet(m, self.root, self.dir / "ghost.png", palette=self.palette)
        self.assertTrue(out.is_file())
        mock = render_iso_mock(m, self.root, palette=self.palette)  # sem atlas: losangos de piso aceso
        self.assertTrue((mock.reshape(-1, 3) == LIT).all(axis=1).any())

    def test_iso_mock_multitile_footprint_and_floor_clipped_shadows(self):
        m = self.manifest(prop=False, arthur=True)
        bed = np.zeros((20, 40, 4), dtype=np.uint8)
        bed[2:18, 2:38] = (*PROP_COLORS[0], 255)
        save(self.root / "furniture/bed_single_40x20.png", bed)
        m["assets"]["bed_single"] = entry(
            "bed_single",
            "prop",
            "furniture/bed_single_40x20.png",
            bed,
            footprint=[2, 1],
            pivot={"anchor": "footprint_center", "x": 20, "y": 12},
        )
        mock = render_iso_mock(m, self.root, palette=self.palette)
        for corner in (mock[0, 0], mock[0, -1], mock[-1, 0], mock[-1, -1]):
            self.assertEqual(tuple(corner), VOID)
        self.assertTrue((mock.reshape(-1, 3) == PROP_COLORS[0]).all(axis=1).any())
        # Centro entre (5, 0) e (5, 1) recebe o pivô (20, 12) do sprite
        cx0, cy0 = iso_tile_center(5, 0)
        cx1, cy1 = iso_tile_center(5, 1)
        cx, cy = (cx0 + cx1) // 2, (cy0 + cy1) // 2
        self.assertEqual(tuple(mock[cy, cx]), PROP_COLORS[0])
        again = render_iso_mock(m, self.root, palette=self.palette)
        np.testing.assert_array_equal(mock, again)


class FloorReviewSheetTests(unittest.TestCase):
    def setUp(self):
        self._tmp = tempfile.TemporaryDirectory()
        self.dir = Path(self._tmp.name)
        self.addCleanup(self._tmp.cleanup)
        rng = np.random.default_rng(7)
        self.native = rng.integers(0, 256, size=(140, 200, 3), dtype=np.uint8)
        self.lat = Lattice(top=(100.0, 8.0), u=(32.0, 16.0), v=(-32.0, 16.0), n=3)

    def test_floor_review_sheet_not_blank(self):
        out = render_floor_review_sheet(self.native, self.lat, "quarto_a", self.dir / "review.png")
        self.assertEqual(out, self.dir / "review.png")
        with Image.open(out) as img:
            pixels = np.array(img.convert("RGB"))
        self.assertGreater(len(np.unique(pixels.reshape(-1, 3), axis=0)), 50)
        self.assertGreater(float(pixels.std()), 10.0)
        self.assertGreater(pixels.shape[0], 3 * 32 * 3)  # ao menos as 3 linhas de ladrilhos a 3x

    def test_floor_review_sheet_is_deterministic_and_labels_tiles(self):
        a = render_floor_review_sheet(self.native, self.lat, "quarto_a", self.dir / "a.png")
        b = render_floor_review_sheet(self.native, self.lat, "quarto_a", self.dir / "b.png")
        self.assertEqual(a.read_bytes(), b.read_bytes())
        other = render_floor_review_sheet(self.native, self.lat, "quarto_b", self.dir / "c.png")
        self.assertNotEqual(a.read_bytes(), other.read_bytes())  # o id da fonte aparece no titulo


if __name__ == "__main__":
    unittest.main()
