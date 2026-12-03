import contextlib
import io
import json
import os
import shutil
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

import numpy as np
from PIL import Image

from pixelpipe import cli
from pixelpipe.io_utils import read_json
from pixelpipe.palette import load_palette, save_palette
from tests.support import COARSE, legacy_sprite, make_ai_render, no_grid_render, palette_for

PKG_ROOT = Path(__file__).resolve().parents[1]  # tools/pixelpipe
SPRITE = legacy_sprite("reading_desk_56x48")
PALETTE = palette_for(SPRITE)


def run_cli(*argv) -> tuple[int, str, str]:
    out, err = io.StringIO(), io.StringIO()
    with contextlib.redirect_stdout(out), contextlib.redirect_stderr(err):
        code = cli.main([str(a) for a in argv])
    return code, out.getvalue(), err.getvalue()


class CliBase(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.good = make_ai_render(SPRITE, period=(COARSE, COARSE))

    def setUp(self):
        self.root = Path(tempfile.mkdtemp())
        self.addCleanup(shutil.rmtree, self.root, ignore_errors=True)
        (self.root / "godot").mkdir()
        self.palettes = self.root / "palettes"
        self.palettes.mkdir()
        save_palette(PALETTE, self.palettes / "blindtuner_v1.json")

    def save(self, img, name: str) -> str:
        rel = f"art_in/lote01/raw/{name}"
        (self.root / rel).parent.mkdir(parents=True, exist_ok=True)
        img.save(self.root / rel, compress_level=1)
        return rel

    def write_batch(self, *items, palette="blindtuner_v1") -> Path:
        path = self.root / "batch.json"
        path.write_text(json.dumps({"batch": "lote01", "palette": palette, "items": list(items)}), encoding="utf-8")
        return path

    def run_batch_cli(self, batch: Path) -> tuple[int, str, str]:
        return run_cli("run", batch, "--root", self.root, "--palettes-dir", self.palettes)


def prop(item_id: str, src: str, **over) -> dict:
    item = {"id": item_id, "recipe": "prop", "src": src, "target": {"height_px": 38}, "pivot": "base_center", "grid_fallback": "none"}
    item.update(over)
    return item


class HelpTests(unittest.TestCase):
    def test_cli_help_under_cp1252(self):
        env = dict(os.environ, PYTHONIOENCODING="cp1252")
        for args in (["--help"], ["palette", "build", "--help"], ["audit", "--help"]):
            with self.subTest(args=args):
                done = subprocess.run([sys.executable, "-m", "pixelpipe", *args], cwd=PKG_ROOT, env=env, capture_output=True, timeout=120)
                self.assertEqual(done.returncode, 0, done.stderr.decode("utf-8", "replace"))
                self.assertIn(b"pixelpipe", done.stdout)

    def test_main_without_subcommand_is_a_usage_error(self):
        self.assertEqual(run_cli()[0], 2)
        self.assertEqual(run_cli("run")[0], 2)

    def test_find_root_resolves_from_the_package_not_from_cwd(self):
        root = cli.find_root()
        self.assertIsNotNone(root)
        self.assertTrue((root / "godot").is_dir() and (root / "tools" / "pixelpipe").is_dir())
        self.assertIsNone(cli.find_root(Path(tempfile.gettempdir())))


class RunTests(CliBase):
    def test_cli_run_end_to_end_synthetic_batch(self):
        src = self.save(self.good, "desk.png")
        code, out, err = self.run_batch_cli(self.write_batch(prop("desk", src)))
        self.assertEqual(code, 0, out + err)
        self.assertIn("OK desk", out)
        out_dir = self.root / "godot" / "assets" / "sprites" / "pipeline"
        manifest_path = out_dir / "manifest.json"
        self.assertTrue(manifest_path.is_file())
        entry = read_json(manifest_path)["assets"]["desk"]
        self.assertTrue((out_dir / entry["output"]["path"]).is_file())

        code, out, err = run_cli("manifest", "check", manifest_path)
        self.assertEqual(code, 0, out + err)
        self.assertIn("1 asset(s); 0 problema(s)", out)

        sheet = self.root / "sheet.png"
        code, out, err = run_cli("contact-sheet", manifest_path, "--out", sheet)
        self.assertEqual(code, 0, out + err)
        with Image.open(sheet) as img:
            self.assertEqual(img.format, "PNG")

        code, out, err = run_cli("audit", "--manifest", manifest_path, "--palette", self.palettes / "blindtuner_v1.json")
        self.assertEqual(code, 0, out + err)
        self.assertIn("OK", out.splitlines()[-1])

        (out_dir / entry["output"]["path"]).unlink()  # arquivo sumiu: o manifest check acusa
        code, out, _ = run_cli("manifest", "check", manifest_path)
        self.assertEqual(code, 1)
        self.assertIn("ESCOPO_DO_MANIFEST", out)

    def test_cli_exit_1_when_item_fails(self):
        good = self.save(self.good, "desk.png")
        flat = self.save(no_grid_render(), "blob.png")
        code, out, _ = self.run_batch_cli(self.write_batch(prop("blob", flat), prop("desk", good)))
        self.assertEqual(code, 1)
        self.assertIn("ERRO GRADE_NAO_DETECTADA: blob", out)
        self.assertIn("OK desk", out)  # o erro de um item não derruba os demais

    def test_cli_run_exit_2_when_palette_file_is_missing(self):
        src = self.save(self.good, "desk.png")
        code, out, err = self.run_batch_cli(self.write_batch(prop("desk", src), palette="nao_existe"))
        self.assertEqual(code, 2)
        self.assertIn("palette build", err)
        self.assertFalse((self.root / "godot" / "assets").exists())

    def test_cli_run_exit_2_on_invalid_batch_spec(self):
        path = self.root / "batch.json"
        path.write_text(json.dumps({"batch": "lote01", "palette": "blindtuner_v1", "items": [{"id": "x", "recipe": "magia"}]}), encoding="utf-8")
        code, _, err = self.run_batch_cli(path)
        self.assertEqual(code, 2)
        self.assertIn("magia", err)


class ProbeAndCheckRawTests(CliBase):
    def test_cli_probe_reports_grid_table(self):
        good = self.save(self.good, "desk.png")
        flat = self.save(no_grid_render(), "blob.png")
        code, out, _ = run_cli("probe", self.root / good)
        self.assertEqual(code, 0)
        header, row = out.strip().splitlines()
        self.assertTrue(header.startswith("arquivo"))
        for part in ("PNG", "2752x1536", "grossa", "11.4"):
            self.assertIn(part, row)
        code, out, _ = run_cli("probe", self.root / good, self.root / flat)
        self.assertEqual(code, 1)  # a segunda não tem grade
        self.assertIn("ERRO GRADE_NAO_DETECTADA", out)

    def test_check_raw_kind_defaults_to_character_sheet_and_views_is_validated(self):
        good = self.save(self.good, "desk.png")  # um móvel só: serve como adereço, não como folha de 4 vistas
        code, out, _ = run_cli("check-raw", self.root / good)
        self.assertEqual(code, 1)
        self.assertIn("1 figura", out)
        code, out, _ = run_cli("check-raw", "--kind", "character", "--views", "1", self.root / good)
        self.assertEqual((code, out.strip()), (0, "OK"))
        self.assertEqual(run_cli("check-raw", "--kind", "cenario", self.root / good)[0], 2)
        self.assertEqual(run_cli("check-raw", "--views", "0", self.root / good)[0], 2)

    def test_check_raw_prints_message_and_sets_exit_code(self):
        good = self.save(self.good, "desk.png")
        small = self.save(make_ai_render(SPRITE, period=(COARSE, COARSE), size=(1376, 768)), "small.png")
        code, out, _ = run_cli("check-raw", "--kind", "prop", self.root / good)
        self.assertEqual((code, out.strip()), (0, "OK"))
        code, out, _ = run_cli("check-raw", self.root / small)
        self.assertEqual(code, 1)
        self.assertTrue(out.startswith("REGENERAR: "), out)
        code, _, err = run_cli("check-raw", self.root / "nao_existe.png")
        self.assertEqual(code, 2)
        self.assertIn("não encontrado", err)


class PaletteTests(CliBase):
    def test_cli_palette_build_then_freeze(self):
        arthur = self.save(self.good, "arthur.png")
        floor = self.save(make_ai_render(SPRITE, period=(COARSE, COARSE), origin=(30, 12), seed=1), "floor.png")
        out = self.root / "pal" / "p.json"
        code, text, err = run_cli("palette", "build", "--family", f"arthur={self.root / arthur}", "--family", f"floor={self.root / floor}", "--n", "32", "--out", out)
        self.assertEqual(code, 0, text + err)
        built = load_palette(out)
        self.assertEqual(built.status, "draft")
        self.assertEqual(len(built.colors), 32)
        self.assertEqual(built.colors[:8], tuple(PALETTE.colors[:8]))
        self.assertEqual(set(built.derivation["family_pixels"]), {"arthur", "floor"})

        again = self.root / "pal" / "again.json"  # reexecutar gera as mesmas cores
        run_cli("palette", "build", "--family", f"floor={self.root / floor}", "--family", f"arthur={self.root / arthur}", "--n", "32", "--out", again)
        self.assertEqual(load_palette(again).colors, built.colors)

        code, text, err = run_cli("palette", "freeze", out)
        self.assertEqual(code, 0, text + err)
        frozen = load_palette(out)
        self.assertEqual((built.status, frozen.status), ("draft", "frozen"))
        self.assertEqual(frozen.sha256(), built.sha256())  # mesmos slots e cores
        self.assertEqual(frozen.colors, built.colors)
        code, text, _ = run_cli("palette", "freeze", out)  # idempotente
        self.assertEqual(code, 0)
        self.assertIn("já está frozen", text)

    def test_palette_build_refuses_to_overwrite_a_frozen_palette(self):
        arthur = self.save(self.good, "arthur.png")
        out = self.root / "p.json"
        args = ("palette", "build", "--family", f"arthur={self.root / arthur}", "--n", "16", "--out", out)
        self.assertEqual(run_cli(*args)[0], 0)
        self.assertEqual(run_cli("palette", "build", *args[2:])[0], 0)  # draft pode ser refeita
        self.assertEqual(run_cli("palette", "freeze", out)[0], 0)
        before = out.read_bytes()
        code, text, err = run_cli(*args)
        self.assertEqual(code, 2)
        self.assertIn("frozen", err)
        self.assertIn("blindtuner_v2", err)  # a dica: outro nome para a nova paleta
        self.assertEqual(out.read_bytes(), before)
        self.assertEqual(text, "")

    def test_palette_build_default_size_matches_the_frozen_palette(self):
        parsed = cli._parser().parse_args(["palette", "build", "--family", "a=x.png", "--out", "p.json"])
        self.assertEqual(parsed.n, 80)  # blindtuner_v1 foi construída com 80 cores

    def test_palette_build_reports_an_image_without_grid_and_writes_nothing(self):
        flat = self.save(no_grid_render(), "blob.png")
        out = self.root / "p.json"
        code, text, _ = run_cli("palette", "build", "--family", f"arthur={self.root / flat}", "--out", out)
        self.assertEqual(code, 1)
        self.assertIn("GRADE_NAO_DETECTADA", text)
        self.assertFalse(out.exists())

    def test_palette_build_rejects_malformed_family(self):
        self.assertEqual(run_cli("palette", "build", "--family", "sem_igual", "--out", self.root / "p.json")[0], 2)


class AuditTests(CliBase):
    def make_pngs(self) -> Path:
        base = self.root / "sprites"
        for rel, value in (("props/a.png", 10), ("props_backup/b.png", 20), ("pipeline/c.png", 30), ("tilemap/d.png", 40)):
            path = base / rel
            path.parent.mkdir(parents=True, exist_ok=True)
            arr = np.zeros((8, 8, 4), dtype=np.uint8)
            arr[2:6, 2:6] = (value, value, value, 255)
            Image.fromarray(arr, "RGBA").save(path)
        return base

    def test_make_baseline_excludes_by_substring_and_reports_counts(self):
        base = self.make_pngs()
        out = self.root / "baseline.json"
        code, text, err = run_cli("audit", "--make-baseline", base, "--exclude", "backup", "--exclude", "pipeline", "--out", out)
        self.assertEqual(code, 0, err)
        self.assertEqual(sorted(read_json(out)["files"]), ["props/a.png", "tilemap/d.png"])
        self.assertIn("2 arquivos", text)
        self.assertIn("0 com o contorno #1A120C", text)

        code, text, _ = run_cli("audit", base / "props", "--baseline", out)  # sem regressão
        self.assertEqual(code, 0, text)
        code, text, _ = run_cli("audit", base / "pipeline", "--baseline", out)  # arquivo novo
        self.assertEqual(code, 1)
        self.assertIn("fora do baseline", text)

    def test_audit_exclude_skips_folders_when_walking_a_directory(self):
        base = self.make_pngs()
        out = self.root / "baseline.json"
        run_cli("audit", "--make-baseline", base, "--exclude", "backup", "--exclude", "pipeline", "--out", out)
        code, text, _ = run_cli("audit", base, "--baseline", out)  # varrer a pasta toda pega pipeline/ e *_backup/ como novos
        self.assertEqual(code, 1)
        self.assertIn("fora do baseline", text)
        code, text, err = run_cli("audit", base, "--baseline", out, "--exclude", "backup", "--exclude", "pipeline")
        self.assertEqual(code, 0, text + err)
        self.assertIn("2 arquivo(s)", text)

    def test_audit_usage_errors(self):
        self.assertEqual(run_cli("audit")[0], 2)
        self.assertEqual(run_cli("audit", self.root / "nada.png")[0], 2)
        self.assertEqual(run_cli("audit", self.root, "--release")[0], 2)  # --release exige --manifest
        self.assertEqual(run_cli("audit", "--make-baseline", self.root)[0], 2)  # falta --out


class PromptsCliTests(CliBase):
    def test_cli_prompts_accepts_requests_file_and_full_batch_spec(self):
        request = {"id": "wardrobe", "kind": "prop", "subject": "wardrobe", "refs": []}
        for name, data in (("requests.json", {"batch": "lote01", "requests": [request]}), ("batch.json", {"batch": "lote01", "palette": "blindtuner_v1", "items": [], "requests": [request]})):
            with self.subTest(name):
                src = self.root / name
                src.write_text(json.dumps(data), encoding="utf-8")
                out = self.root / "prompts" / name
                code, text, err = run_cli("prompts", src, "--out", out)
                self.assertEqual(code, 0, err)
                self.assertTrue((out / "requests.json").is_file() and (out / "wardrobe.md").is_file())
                self.assertIn("wardrobe.md", text)

    def test_cli_prompts_default_dir_needs_a_batch_name_that_is_one_path_component(self):
        request = {"id": "wardrobe", "kind": "prop", "subject": "wardrobe", "refs": []}
        (self.root / "tools" / "pixelpipe").mkdir(parents=True)
        for name in ("..", "a/b"):
            with self.subTest(name):
                src = self.root / "x.json"
                src.write_text(json.dumps({"batch": name, "requests": [request]}), encoding="utf-8")
                code, _, err = run_cli("prompts", src, "--root", self.root)
                self.assertEqual(code, 2)
                self.assertIn("batch", err)
        self.assertFalse((self.root / "art_in").exists())

    def test_cli_prompts_rejects_file_without_requests(self):
        src = self.root / "x.json"
        src.write_text(json.dumps({"batch": "lote01"}), encoding="utf-8")
        self.assertEqual(run_cli("prompts", src, "--out", self.root / "o")[0], 2)


if __name__ == "__main__":
    unittest.main()
