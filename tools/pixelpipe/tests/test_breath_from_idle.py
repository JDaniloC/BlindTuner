"""Receita `breath_from_idle`: respiração derivada da folha idle versionada (pés fixos, corpo desce)."""

import tempfile
import unittest
from pathlib import Path

import numpy as np
from PIL import Image

from pixelpipe.audit import audit_paths
from pixelpipe.io_utils import read_json
from pixelpipe.palette import load_palette
from pixelpipe.recipes import RECIPES, RunContext, breath_from_idle
from tests.support import REPO_ROOT

PKG = Path(breath_from_idle.__file__).resolve().parents[1]
PIPELINE = REPO_ROOT / "godot" / "assets" / "sprites" / "pipeline"
IDLE = PIPELINE / "character" / "arthur_idle_64x320.png"
SHEET = PIPELINE / "character" / "arthur_breath_64x64.png"
BATCH = REPO_ROOT / "tools" / "pixelpipe" / "data" / "batch_walk.json"
DIRS = ["s", "se", "e", "ne", "n"]


def _rgba(path: Path) -> np.ndarray:
    with Image.open(path) as img:
        return np.array(img.convert("RGBA"))


def _cell(sheet: np.ndarray, row: int, col: int) -> np.ndarray:
    return sheet[row * 64 : (row + 1) * 64, col * 64 : (col + 1) * 64]


class BreathFromIdleTest(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.tmp = tempfile.TemporaryDirectory()
        cls.addClassCleanup(cls.tmp.cleanup)
        cls.palette = load_palette(PKG / "palettes" / "blindtuner_v1.json")
        cls.item = next(i for i in read_json(BATCH)["items"] if i["recipe"] == "breath_from_idle")
        out = Path(cls.tmp.name)
        ctx = RunContext(root=REPO_ROOT, palette=cls.palette, out_dir=out, work_dir=out / "work", corpus=None)
        cls.result = breath_from_idle.run(dict(cls.item), ctx)
        cls.sheet = _rgba(cls.result.files[0])
        cls.idle = _rgba(IDLE)

    def test_registered(self):
        self.assertIs(RECIPES["breath_from_idle"], breath_from_idle.run)

    def test_shape_and_manifest_entry(self):
        self.assertEqual(self.sheet.shape, (320, 192, 4))
        entry = self.result.entries[self.item["id"]]
        self.assertEqual((entry["kind"], entry["status"], entry["recipe"]), ("strip", "candidate", "breath_from_idle"))
        out = entry["output"]
        self.assertEqual(out["path"], "character/arthur_breath_64x64.png")
        self.assertEqual((out["frame_w"], out["frame_h"], out["frames"], out["rows"]), (64, 64, 3, 5))
        self.assertEqual([r["dir"] for r in entry["rows"]], DIRS)
        self.assertIsNone(entry["waiver"])

    def test_upper_body_goes_down_and_feet_stay(self):
        cuts = self.result.entries[self.item["id"]]["params"]["cut_rows"]
        for row, d in enumerate(DIRS):
            idle, cut = _cell(self.idle, row, 0), cuts[d]
            np.testing.assert_array_equal(_cell(self.sheet, row, 0), idle, f"{d}: coluna 0 é o idle")
            for dy in (1, 2):
                frame = _cell(self.sheet, row, dy)
                np.testing.assert_array_equal(frame[cut:], idle[cut:], f"{d} +{dy}: pés mexeram")
                np.testing.assert_array_equal(frame[dy:cut], idle[: cut - dy], f"{d} +{dy}: corpo")
                self.assertEqual(int(frame[:dy, :, 3].sum()), 0, f"{d} +{dy}: sobra no topo")

    def test_committed_sheet_matches_the_recipe(self):
        np.testing.assert_array_equal(_rgba(SHEET), self.sheet)

    def test_audit_has_no_errors(self):
        report = audit_paths([self.result.files[0]], palette=self.palette, manifest={"assets": self.result.entries})
        self.assertEqual([f for f in report.findings if f.severity == "error"], [])


if __name__ == "__main__":
    unittest.main()
