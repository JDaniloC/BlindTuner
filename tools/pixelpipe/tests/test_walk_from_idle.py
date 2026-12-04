"""Receita `walk_from_idle`: caminhada de 4 quadros derivada da folha idle versionada (sem imagem bruta)."""

import json
import tempfile
import unittest
from pathlib import Path

import numpy as np
from PIL import Image
from scipy import ndimage as ndi

from pixelpipe.audit import audit_paths
from pixelpipe.palette import load_palette
from pixelpipe.recipes import RECIPES, RunContext, walk_from_idle
from tests.support import REPO_ROOT

PKG = Path(walk_from_idle.__file__).resolve().parents[1]
PIPELINE = REPO_ROOT / "godot" / "assets" / "sprites" / "pipeline"
IDLE = PIPELINE / "character" / "arthur_idle_64x320.png"
SHEET = PIPELINE / "character" / "arthur_walk_64x64.png"
RIG = REPO_ROOT / "tools" / "pixelpipe" / "data" / "walk_rig_arthur.json"
BATCH = REPO_ROOT / "tools" / "pixelpipe" / "data" / "batch_walk.json"
DIRS = ["s", "se", "e", "ne", "n"]
OUTLINE = (0x1A, 0x12, 0x0C)
CANE = [(0xF5, 0xEF, 0xE4), (0xB9, 0x41, 0x4B)]
ITEM = {"id": "arthur_walk", "recipe": "walk_from_idle"}


def _rgba(path: Path) -> np.ndarray:
    with Image.open(path) as img:
        return np.array(img.convert("RGBA"))


def _cell(sheet: np.ndarray, row: int, col: int) -> np.ndarray:
    return sheet[row * 64 : (row + 1) * 64, col * 64 : (col + 1) * 64]


def _colors(rgba: np.ndarray) -> set:
    return {tuple(c) for c in rgba[rgba[..., 3] > 0][:, :3].tolist()}


def _is(rgba: np.ndarray, rgb) -> np.ndarray:
    return (rgba[..., 3] > 0) & (rgba[..., :3] == rgb).all(axis=-1)


def _feet_bottom(frame: np.ndarray) -> int:
    """Linha opaca mais baixa fora da bengala (cores dela e o contorno colado nelas)."""
    cane = _is(frame, CANE[0]) | _is(frame, CANE[1])
    cane = ndi.binary_dilation(cane, structure=np.ones((3, 3), bool))
    return int(np.flatnonzero(((frame[..., 3] > 0) & ~cane).any(axis=1))[-1])


def _bare_edge(frame: np.ndarray) -> int:
    """Pixels de borda (vizinhos 4 de transparente) que não são o contorno."""
    solid = frame[..., 3] > 0
    padded = np.pad(solid, 1)
    inner = padded[:-2, 1:-1] & padded[2:, 1:-1] & padded[1:-1, :-2] & padded[1:-1, 2:]
    return int((solid & ~inner & ~_is(frame, OUTLINE)).sum())


def _holes(frame: np.ndarray) -> int:
    solid = frame[..., 3] > 0
    return int((ndi.binary_fill_holes(solid) & ~solid).sum())


class WalkFromIdleTest(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.tmp = tempfile.TemporaryDirectory()
        cls.addClassCleanup(cls.tmp.cleanup)
        cls.palette = load_palette(PKG / "palettes" / "blindtuner_v1.json")
        cls.result = cls._run(Path(cls.tmp.name) / "a")
        cls.sheet = _rgba(cls.result.files[0])
        cls.idle = _rgba(IDLE)
        cls.rig = json.loads(RIG.read_text(encoding="utf-8"))

    @classmethod
    def _run(cls, out_dir: Path):
        ctx = RunContext(root=REPO_ROOT, palette=cls.palette, out_dir=out_dir, work_dir=out_dir / "work", corpus=None)
        return walk_from_idle.run(dict(ITEM), ctx)

    def test_registered(self):
        self.assertIs(RECIPES["walk_from_idle"], walk_from_idle.run)

    def test_shape_and_manifest_entry(self):
        self.assertEqual(self.sheet.shape, (320, 256, 4))
        self.assertEqual(self.result.files[0].name, "arthur_walk_64x64.png")
        entry = self.result.entries["arthur_walk"]
        self.assertEqual((entry["kind"], entry["status"], entry["recipe"]), ("strip", "candidate", "walk_from_idle"))
        out = entry["output"]
        self.assertEqual(out["path"], "character/arthur_walk_64x64.png")
        self.assertEqual((out["w"], out["h"], out["frame_w"], out["frame_h"], out["frames"], out["rows"]), (256, 320, 64, 64, 4, 5))
        self.assertEqual([r["dir"] for r in entry["rows"]], DIRS)
        self.assertEqual(entry["pivot"], {"x": 32, "y": 60})
        self.assertIsNone(entry["waiver"])

    def test_binary_alpha_and_only_source_colours(self):
        self.assertTrue(set(np.unique(self.sheet[..., 3]).tolist()) <= {0, 255})
        for row, d in enumerate(DIRS):
            source = _colors(_cell(self.idle, row, 0))
            for col in range(4):
                self.assertEqual(_colors(_cell(self.sheet, row, col)) - source, set(), f"{d}[{col}]")

    def test_deterministic(self):
        again = self._run(Path(self.tmp.name) / "b")
        self.assertEqual(again.files[0].read_bytes(), self.result.files[0].read_bytes())

    def test_committed_sheet_matches_the_recipe(self):
        # a folha versionada sai do item do lote (que troca linhas por poses geradas)
        item = next(i for i in json.loads(BATCH.read_text(encoding="utf-8"))["items"] if i["recipe"] == "walk_from_idle")
        out_dir = Path(self.tmp.name) / "batch"
        ctx = RunContext(root=REPO_ROOT, palette=self.palette, out_dir=out_dir, work_dir=out_dir / "work", corpus=None)
        np.testing.assert_array_equal(_rgba(SHEET), _rgba(walk_from_idle.run(item, ctx).files[0]))

    def test_pose_rows_alternate_two_poses_aligned_by_the_head(self):
        # poses sintéticas: o próprio idle de lado deslocado 2 px, e outro 1 px para o lado oposto
        idle = _cell(self.idle, 2, 0)
        poses = np.concatenate([np.roll(idle, 2, axis=1), np.roll(idle, -1, axis=1)])
        root = Path(self.tmp.name) / "poses_root"
        root.mkdir()
        Image.fromarray(poses, "RGBA").save(root / "poses.png")
        Image.fromarray(self.idle, "RGBA").save(root / "idle.png")
        (root / "rig.json").write_text(RIG.read_text(encoding="utf-8"), encoding="utf-8")
        item = {"id": "arthur_walk", "recipe": "walk_from_idle", "src": "idle.png", "rig": "rig.json", "poses": {"e": "poses.png"}}
        out_dir = root / "out"
        ctx = RunContext(root=root, palette=self.palette, out_dir=out_dir, work_dir=out_dir / "work", corpus=None)
        result = walk_from_idle.run(item, ctx)
        sheet = _rgba(result.files[0])
        for col in range(4):
            np.testing.assert_array_equal(_cell(sheet, 2, col), idle, f"e[{col}]: cabeça não alinhada")
        for row in (0, 1, 3, 4):
            for col in range(4):
                np.testing.assert_array_equal(_cell(sheet, row, col), _cell(self.sheet, row, col), f"linha {row} mudou")
        self.assertEqual(result.entries["arthur_walk"]["params"]["poses"], {"e": "poses.png"})
        self.assertIn("poses.png", [f["path"] for f in result.entries["arthur_walk"]["source"]["files"]])

    def test_frames_differ_from_each_other_and_from_idle(self):
        for row, d in enumerate(DIRS):
            frames = [_cell(self.sheet, row, col) for col in range(4)]
            for col, frame in enumerate(frames):
                self.assertFalse(np.array_equal(frame, _cell(self.idle, row, 0)), f"{d}[{col}] igual ao idle")
                for other in range(col + 1, 4):
                    self.assertFalse(np.array_equal(frame, frames[other]), f"{d}: quadros {col} e {other} iguais")

    def test_feet_touch_ground_line_in_contact_frames(self):
        for row, d in enumerate(DIRS):
            for col in (0, 2):
                self.assertIn(_feet_bottom(_cell(self.sheet, row, col)), (59, 60, 61), f"{d}[{col}]")

    def test_outline_stays_clean(self):
        for row, d in enumerate(DIRS):
            limit = _bare_edge(_cell(self.idle, row, 0))
            for col in range(4):
                self.assertLessEqual(_bare_edge(_cell(self.sheet, row, col)), limit, f"{d}[{col}]")

    def test_no_holes_where_parts_moved(self):
        # sem a bengala: o vão entre ela e o casaco é legítimo
        for row, d in enumerate(DIRS):
            for col in range(4):
                frame = walk_from_idle.walk_frame(_cell(self.idle, row, 0), self.rig, d, col, with_cane=False)
                self.assertEqual(_holes(frame), 0, f"{d}[{col}]")

    def test_head_is_the_idle_head_only_translated(self):
        for row, d in enumerate(DIRS):
            head = _cell(self.idle, row, 0)[:36]
            for col, pose in enumerate(self.rig["directions"][d]["frames"]):
                dx, dy = pose["body"]
                moved = np.roll(_cell(self.sheet, row, col), (-dy, -dx), axis=(0, 1))[:36]
                np.testing.assert_array_equal(moved[1:], head[1:], f"{d}[{col}]")

    def test_contacts_and_passings_mirror_each_other(self):
        for d in DIRS:
            spec = self.rig["directions"][d]
            a, b = spec["legs"]
            poses = spec["frames"]
            self.assertEqual(len(poses), 4)
            for first, second in ((0, 2), (1, 3)):
                self.assertEqual(poses[first][a], poses[second][b], f"{d}: {first}/{second}")
                self.assertEqual(poses[first][b], poses[second][a], f"{d}: {first}/{second}")
            self.assertEqual([p["body"][1] for p in poses], [0, -1, 0, -1], d)

    def test_audit_has_no_errors(self):
        manifest = {"assets": self.result.entries}
        report = audit_paths([self.result.files[0]], palette=self.palette, manifest=manifest)
        self.assertEqual([f for f in report.findings if f.severity == "error"], [])


if __name__ == "__main__":
    unittest.main()
