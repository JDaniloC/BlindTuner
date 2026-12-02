import copy
import tempfile
import unittest
from pathlib import Path

import numpy as np
from PIL import Image

from pixelpipe.errors import CaminhoProibido
from pixelpipe.manifest import (
    load_manifest,
    merge_entry,
    new_manifest,
    release_blockers,
    safe_output_path,
    save_manifest,
    validate_manifest,
)
from pixelpipe.palette import SYSTEM_TOKENS, Palette

WAIVER = {"text": "aba da boina so existe na vista de frente", "date": "2026-12-02"}


def _palette() -> Palette:
    return Palette("blindtuner_v1", 1, "draft", dict(SYSTEM_TOKENS), tuple(SYSTEM_TOKENS.values()), {})


def _entry(sha: str = "a" * 64, **over) -> dict:
    entry = {
        "id": "arthur_idle",
        "kind": "character_sheet",
        "status": "candidate",
        "output": {"path": "arthur_idle.png", "w": 64, "h": 320, "frame_w": 64, "frame_h": 64, "frames": 1, "rows": 5, "sha256": sha},
        "known_issues": [],
        "waiver": None,
        "rows": [
            {"dir": d, "status": "candidate", "known_issues": [], "waiver": None} for d in ("s", "se", "e", "ne", "n")
        ],
    }
    entry.update(over)
    return entry


class ManifestTests(unittest.TestCase):
    def test_new_manifest_embeds_palette_colors(self):
        m = new_manifest(_palette())
        self.assertEqual(m["version"], 1)
        self.assertEqual(m["assets"], {})
        self.assertEqual(m["palette"]["colors"], list(SYSTEM_TOKENS.values()))
        self.assertEqual(m["palette"]["sha256"], _palette().sha256())

    def test_save_manifest_deterministic_lf_sorted(self):
        m = new_manifest(_palette())
        merge_entry(m, "arthur_idle", _entry())
        with tempfile.TemporaryDirectory() as tmp:
            a, b = Path(tmp) / "a" / "manifest.json", Path(tmp) / "b.json"
            save_manifest(m, a)
            save_manifest(copy.deepcopy(m), b)
            raw = a.read_bytes()
            self.assertEqual(raw, b.read_bytes())
            self.assertNotIn(b"\r", raw)
            self.assertTrue(raw.endswith(b"}\n"))
            text = raw.decode("utf-8")
            self.assertLess(text.index('"assets"'), text.index('"palette"'))
            self.assertLess(text.index('"palette"'), text.index('"version"'))
            self.assertEqual(load_manifest(a), m)

    def test_release_blockers_flag_placeholder_and_known_issues(self):
        m = new_manifest(_palette())
        entry = _entry()
        entry["rows"][3].update(status="placeholder")
        entry["rows"][4].update(known_issues=["aba da boina nao visivel de costas"])
        merge_entry(m, "arthur_idle", entry)
        blockers = release_blockers(m)
        self.assertEqual(len(blockers), 2)
        self.assertTrue(any("[ne]" in b and "placeholder" in b for b in blockers))
        self.assertTrue(any("[n]" in b and "known_issues" in b for b in blockers))

    def test_clean_manifest_has_no_blockers(self):
        m = new_manifest(_palette())
        merge_entry(m, "arthur_idle", _entry())
        self.assertEqual(release_blockers(m), [])

    def test_waiver_clears_blocker(self):
        m = new_manifest(_palette())
        entry = _entry(known_issues=["x"])
        entry["rows"][3].update(status="placeholder", waiver=dict(WAIVER))
        entry["rows"][4].update(known_issues=["y"])
        merge_entry(m, "arthur_idle", entry)
        self.assertEqual(len(release_blockers(m)), 2)  # o asset ainda reprova; a linha n tambem
        m["assets"]["arthur_idle"]["waiver"] = dict(WAIVER)
        self.assertEqual(release_blockers(m), [])
        m["assets"]["arthur_idle"]["waiver"] = {"text": "", "date": "2026-12-02"}  # waiver vazio nao vale
        self.assertTrue(release_blockers(m))

    def test_per_row_status_blocks_asset(self):
        m = new_manifest(_palette())
        entry = _entry(status="approved")
        entry["rows"][1]["status"] = "placeholder"
        merge_entry(m, "arthur_idle", entry)
        self.assertEqual(len(release_blockers(m)), 1)
        self.assertIn("[se]", release_blockers(m)[0])

    def test_placeholder_asset_blocks(self):
        m = new_manifest(_palette())
        merge_entry(m, "prop_x", _entry(status="placeholder", rows=[]))
        self.assertEqual(len(release_blockers(m)), 1)

    def test_merge_entry_resets_approved_when_output_sha_changes(self):
        m = new_manifest(_palette())
        approved = _entry(status="approved", waiver=dict(WAIVER))
        approved["rows"][0]["waiver"] = dict(WAIVER)
        m["assets"]["arthur_idle"] = approved
        merge_entry(m, "arthur_idle", _entry(sha="b" * 64, status="approved", waiver=dict(WAIVER)))
        got = m["assets"]["arthur_idle"]
        self.assertEqual(got["status"], "candidate")
        self.assertIsNone(got["waiver"])
        self.assertEqual(got["output"]["sha256"], "b" * 64)
        self.assertTrue(all(r["waiver"] is None for r in got["rows"]))

    def test_merge_entry_does_not_launder_placeholder_over_approved(self):
        m = new_manifest(_palette())
        approved = _entry(status="approved", waiver=dict(WAIVER))
        m["assets"]["arthur_idle"] = approved
        merge_entry(m, "arthur_idle", _entry(sha="b" * 64, status="placeholder"))
        got = m["assets"]["arthur_idle"]
        self.assertEqual(got["status"], "placeholder")
        self.assertIsNone(got["waiver"])
        self.assertEqual(got["output"]["sha256"], "b" * 64)
        self.assertEqual(len(release_blockers(m)), 1)
        self.assertIn("placeholder", release_blockers(m)[0])

    def test_merge_entry_keeps_approved_when_sha_equal(self):
        m = new_manifest(_palette())
        approved = _entry(status="approved", waiver=dict(WAIVER))
        m["assets"]["arthur_idle"] = copy.deepcopy(approved)
        merge_entry(m, "arthur_idle", _entry(status="candidate"))
        self.assertEqual(m["assets"]["arthur_idle"], approved)

    def test_merge_entry_keeps_owner_waiver_when_sha_equal_and_not_approved(self):
        m = new_manifest(_palette())
        old = _entry(known_issues=["x"], waiver=dict(WAIVER))
        old["rows"][4].update(known_issues=["aba"], waiver=dict(WAIVER))
        m["assets"]["arthur_idle"] = copy.deepcopy(old)
        fresh = _entry(known_issues=["x"])
        fresh["rows"][4].update(known_issues=["aba"])
        merge_entry(m, "arthur_idle", fresh)
        got = m["assets"]["arthur_idle"]
        self.assertEqual(got["waiver"], WAIVER)
        self.assertEqual(got["known_issues"], ["x"])
        self.assertEqual(got["rows"][4]["waiver"], WAIVER)
        self.assertEqual(got["rows"][4]["known_issues"], ["aba"])
        self.assertEqual(release_blockers(m), [])
        merge_entry(m, "arthur_idle", _entry(sha="b" * 64, known_issues=["x"]))  # arte mudou: o waiver era da outra imagem
        self.assertIsNone(m["assets"]["arthur_idle"]["waiver"])
        self.assertTrue(all(r["waiver"] is None for r in m["assets"]["arthur_idle"]["rows"]))

    def test_merge_entry_sha_equal_never_turns_placeholder_into_waived_candidate(self):
        m = new_manifest(_palette())
        m["assets"]["prop_x"] = _entry(status="candidate", waiver=dict(WAIVER), rows=[])
        merge_entry(m, "prop_x", _entry(status="placeholder", rows=[]))
        got = m["assets"]["prop_x"]
        self.assertEqual(got["status"], "placeholder")
        self.assertEqual(got["waiver"], WAIVER)  # o waiver assinado fica; o status vem da receita

    def test_merge_entry_adds_new_and_replaces_non_approved(self):
        m = new_manifest(_palette())
        merge_entry(m, "arthur_idle", _entry())
        merge_entry(m, "arthur_idle", _entry(sha="c" * 64))
        self.assertEqual(m["assets"]["arthur_idle"]["output"]["sha256"], "c" * 64)
        self.assertEqual(m["assets"]["arthur_idle"]["status"], "candidate")

    def test_safe_output_path_refuses_escape_and_foreign_file(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp) / "pipeline"
            root.mkdir()
            (root / "foreign.png").write_bytes(b"x")
            (root / "arthur_idle.png").write_bytes(b"x")
            m = new_manifest(_palette())
            merge_entry(m, "arthur_idle", _entry())
            for bad in ("../x.png", "a/../../x.png", str(Path(tmp) / "x.png"), "/x.png", "C:x.png", "foreign.png", ""):
                with self.assertRaises(CaminhoProibido, msg=bad):
                    safe_output_path(root, bad, m)
            self.assertEqual(safe_output_path(root, "arthur_idle.png", m), (root / "arthur_idle.png").resolve())
            self.assertEqual(safe_output_path(root, "sub/new.png", m), (root / "sub" / "new.png").resolve())
            self.assertFalse((root / "sub").exists())  # so valida: nao cria nada

    def test_safe_output_path_refuses_a_path_listed_under_another_asset_id(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp) / "pipeline"
            (root / "tilemap").mkdir(parents=True)
            m = new_manifest(_palette())
            merge_entry(m, "arthur_idle", _entry())  # dono de arthur_idle.png
            (root / "arthur_idle.png").write_bytes(b"aprovado")
            for spelling in ("arthur_idle.png", "./arthur_idle.png", "tilemap/../arthur_idle.png", "tilemap\\..\\arthur_idle.png"):
                with self.subTest(spelling=spelling):
                    with self.assertRaises(CaminhoProibido) as err:
                        safe_output_path(root, spelling, m, asset_id="outro_id")
                    self.assertIn("arthur_idle", str(err.exception))
                    self.assertTrue(err.exception.hint)
                    self.assertEqual(safe_output_path(root, spelling, m, asset_id="arthur_idle"), (root / "arthur_idle.png").resolve())
            self.assertEqual(safe_output_path(root, "arthur_idle.png", m), (root / "arthur_idle.png").resolve())  # sem id: comportamento antigo
            (root / "arthur_idle.png").unlink()  # o dono é o manifest, não o arquivo: apagar o PNG não libera o caminho
            with self.assertRaises(CaminhoProibido):
                safe_output_path(root, "arthur_idle.png", m, asset_id="outro_id")
            self.assertEqual(safe_output_path(root, "tilemap/livre.png", m, asset_id="outro_id"), (root / "tilemap" / "livre.png").resolve())

    def test_validate_manifest_reports_missing_file_and_size_mismatch(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            m = new_manifest(_palette())
            merge_entry(m, "arthur_idle", _entry())
            problems = validate_manifest(m, root)
            self.assertEqual(len(problems), 1)
            self.assertTrue(problems[0].startswith("ESCOPO_DO_MANIFEST:"))
            self.assertIn("arthur_idle.png", problems[0])
            Image.fromarray(np.zeros((320, 32, 4), dtype=np.uint8), "RGBA").save(root / "arthur_idle.png")
            problems = validate_manifest(m, root)
            self.assertTrue(any("64x320" in p and "32x320" in p for p in problems))
            self.assertTrue(all(p.startswith("ESCOPO_DO_MANIFEST:") for p in problems))
            Image.fromarray(np.zeros((320, 64, 4), dtype=np.uint8), "RGBA").save(root / "arthur_idle.png")
            m["assets"]["arthur_idle"]["output"].pop("sha256")
            self.assertEqual(validate_manifest(m, root), [])
            m["assets"]["arthur_idle"]["output"]["path"] = "../escape.png"
            self.assertEqual(len(validate_manifest(m, root)), 1)


if __name__ == "__main__":
    unittest.main()
