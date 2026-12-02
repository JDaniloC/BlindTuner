import unittest
from pathlib import Path

from pixelpipe.audit import audit_paths
from pixelpipe.io_utils import read_json
from tests.support import REPO_ROOT

BASELINE = Path(__file__).resolve().parents[1] / "data" / "baseline_legacy.json"
SPRITES = REPO_ROOT / "godot" / "assets" / "sprites"


class CommittedLegacyBaselineTests(unittest.TestCase):
    def test_legacy_numbers_match_probe(self):
        files = read_json(BASELINE)["files"]
        self.assertEqual(len(files), 70)
        self.assertEqual(sum(1 for v in files.values() if v["semi_alpha"] > 0), 21)
        self.assertEqual(sum(1 for v in files.values() if v["colors"] > 64), 20)
        self.assertEqual(sum(1 for v in files.values() if v["has_outline"]), 0)

    def test_baseline_covers_neither_backups_nor_pipeline_output(self):
        files = read_json(BASELINE)["files"]
        self.assertFalse([k for k in files if "backup" in k.lower() or k.startswith("pipeline/")])

    def test_legacy_sprites_pass_against_committed_baseline(self):
        if not SPRITES.is_dir():
            raise unittest.SkipTest(f"pasta ausente: {SPRITES}")
        paths = sorted(
            p
            for p in SPRITES.rglob("*.png")
            if "backup" not in p.relative_to(SPRITES).as_posix().lower() and "pipeline" not in p.relative_to(SPRITES).parts
        )
        report = audit_paths(paths, baseline=read_json(BASELINE))
        self.assertEqual(report.regressions, [])
        self.assertTrue(report.ok)


if __name__ == "__main__":
    unittest.main()
