import dataclasses
import json
import platform
import shutil
import tempfile
import unittest
from pathlib import Path

import numpy as np
import PIL
import scipy

import pixelpipe
from pixelpipe.batch import BatchReport, ItemReport, load_batch, run_batch
from pixelpipe.io_utils import sha256_file
from pixelpipe.manifest import load_manifest, release_blockers
from pixelpipe.recipes import RunContext
from tests.support import COARSE, legacy_sprite, make_ai_render, no_grid_render, palette_for

SPRITE = legacy_sprite("reading_desk_56x48")
PALETTE = palette_for(SPRITE)
WAIVER = {"text": "aceito pelo dono: mesa de leitura provisoria", "date": "2026-12-02"}


def _prop(item_id: str, src: str, **over) -> dict:
    item = {"id": item_id, "recipe": "prop", "src": src, "target": {"height_px": 38}, "pivot": "base_center", "grid_fallback": "none"}
    item.update(over)
    return item


class BatchBase(unittest.TestCase):
    def setUp(self):
        self.root = Path(tempfile.mkdtemp())
        self.ctx = self.context(self.root)
        self.good = self.save(make_ai_render(SPRITE, period=(COARSE, COARSE)), "desk.png")
        self.flat = self.save(no_grid_render(), "blob.png")

    def tearDown(self):
        shutil.rmtree(self.root, ignore_errors=True)

    def context(self, root: Path) -> RunContext:
        return RunContext(
            root=root,
            palette=PALETTE,
            out_dir=root / "godot" / "assets" / "sprites" / "pipeline",
            work_dir=root / "art_work" / "lote01",
            corpus=None,
        )

    def save(self, img, name: str, root: Path | None = None) -> str:
        rel = f"art_in/lote01/raw/{name}"
        target = (root or self.root) / rel
        target.parent.mkdir(parents=True, exist_ok=True)
        img.save(target, compress_level=1)
        return rel

    def batch(self, *items) -> dict:
        return {"batch": "lote01", "palette": "blindtuner_v1", "items": list(items)}

    def manifest(self) -> dict:
        return load_manifest(self.ctx.out_dir / "manifest.json")


class RunBatchTests(BatchBase):
    def test_errors_isolated_per_item(self):
        batch = self.batch(
            _prop("broken", self.flat),
            _prop("desk", self.good),
            {"id": "no_src", "recipe": "prop", "target": {"height_px": 38}},
        )
        report = run_batch(batch, self.ctx)
        self.assertIsInstance(report, BatchReport)
        self.assertIsInstance(report.items["desk"], ItemReport)
        self.assertEqual(report.items["broken"].status, "error")
        self.assertEqual(report.items["broken"].code, "GRADE_NAO_DETECTADA")
        self.assertIn("GRADE_NAO_DETECTADA", report.items["broken"].message)
        self.assertEqual(report.items["broken"].files, [])
        self.assertEqual(report.items["no_src"].status, "error")  # erro nao tipado tambem nao derruba os outros
        self.assertEqual(report.items["no_src"].code, "ITEM_INVALIDO")
        ok = report.items["desk"]
        self.assertEqual((ok.status, ok.code), ("ok", None))
        self.assertEqual(len(ok.files), 1)
        self.assertTrue((self.ctx.out_dir / ok.files[0]).is_file())
        self.assertFalse(report.ok)
        self.assertEqual(list(self.manifest()["assets"]), ["desk"])  # so o item bom entra no manifest
        self.assertEqual(list(report.to_json()["items"]), ["broken", "desk", "no_src"])
        json.dumps(report.to_json())

    def test_all_items_ok_report(self):
        report = run_batch(self.batch(_prop("desk", self.good)), self.ctx)
        self.assertTrue(report.ok)
        self.assertTrue(report.to_json()["ok"])
        self.assertEqual(report.to_json()["items"]["desk"]["status"], "ok")

    def test_placeholder_item_is_ok_but_warns_and_blocks_release(self):
        report = run_batch(self.batch(_prop("blob", self.flat, grid_fallback="area_placeholder", target={"height_px": 40})), self.ctx)
        item = report.items["blob"]
        self.assertEqual(item.status, "ok")
        self.assertTrue(any(w.startswith("GRADE_AUSENTE_PLACEHOLDER") for w in item.warnings), item.warnings)
        self.assertEqual(self.manifest()["assets"]["blob"]["status"], "placeholder")
        self.assertTrue(release_blockers(self.manifest()))

    def test_byte_deterministic(self):
        batch = self.batch(_prop("desk", self.good), _prop("blob", self.flat, grid_fallback="area_placeholder", target={"height_px": 40}))
        run_batch(batch, self.ctx)
        snapshot = {p.relative_to(self.ctx.out_dir): p.read_bytes() for p in sorted(self.ctx.out_dir.rglob("*")) if p.is_file()}
        self.assertIn(Path("manifest.json"), snapshot)
        run_batch(batch, self.ctx)  # reexecutar sobre o proprio resultado nao muda nada
        again = {p.relative_to(self.ctx.out_dir): p.read_bytes() for p in sorted(self.ctx.out_dir.rglob("*")) if p.is_file()}
        self.assertEqual(again, snapshot)
        other = Path(tempfile.mkdtemp())
        try:  # e uma raiz limpa, outra execucao, da os mesmos bytes
            self.save(make_ai_render(SPRITE, period=(COARSE, COARSE)), "desk.png", other)
            self.save(no_grid_render(), "blob.png", other)
            ctx = self.context(other)
            run_batch(batch, ctx)
            third = {p.relative_to(ctx.out_dir): p.read_bytes() for p in sorted(ctx.out_dir.rglob("*")) if p.is_file()}
            self.assertEqual(third, snapshot)
        finally:
            shutil.rmtree(other, ignore_errors=True)

    def test_refuses_output_outside_pipeline_dir(self):
        props = self.root / "godot" / "assets" / "sprites" / "props"
        props.mkdir(parents=True)
        (props / "reading_desk_56x48.png").write_bytes(b"original")
        batch = self.batch(
            _prop("up", self.good, output="../props/reading_desk_56x48.png"),
            _prop("absolute", self.good, output=str(props / "x.png")),
            _prop("fine", self.good),
        )
        report = run_batch(batch, self.ctx)
        for item_id in ("up", "absolute"):
            self.assertEqual(report.items[item_id].status, "error")
            self.assertEqual(report.items[item_id].code, "CAMINHO_PROIBIDO")
        self.assertEqual(report.items["fine"].status, "ok")
        self.assertEqual((props / "reading_desk_56x48.png").read_bytes(), b"original")
        self.assertEqual([p.name for p in props.iterdir()], ["reading_desk_56x48.png"])
        self.assertEqual(list(self.manifest()["assets"]), ["fine"])
        written = {p for p in self.root.rglob("*") if p.is_file()} - {self.root / self.good, self.root / self.flat}
        self.assertTrue(all(self.ctx.out_dir in p.parents or p == props / "reading_desk_56x48.png" for p in written), written)

    def test_nothing_is_written_when_every_item_fails(self):
        report = run_batch(self.batch(_prop("broken", self.flat)), self.ctx)
        self.assertFalse(report.ok)
        self.assertFalse(self.ctx.out_dir.exists())

    def test_two_items_cannot_claim_the_same_output(self):
        batch = self.batch(_prop("a", self.good, output="furniture/same.png"), _prop("b", self.good, output="furniture/same.png"))
        report = run_batch(batch, self.ctx)
        self.assertEqual(report.items["a"].status, "ok")
        self.assertEqual((report.items["b"].status, report.items["b"].code), ("error", "CAMINHO_PROIBIDO"))
        self.assertEqual(list(self.manifest()["assets"]), ["a"])

    def test_equivalent_spellings_of_the_same_output_collide_within_a_batch(self):
        for n, (label, first, second) in enumerate(
            (
                ("./", "furniture/x.png", "./furniture/x.png"),
                ("barra invertida", "furniture/y.png", "furniture\\y.png"),
                ("..", "furniture/z.png", "furniture/sub/../z.png"),
            )
        ):
            with self.subTest(label):
                report = run_batch(self.batch(_prop(f"first{n}", self.good, output=first), _prop(f"second{n}", self.good, output=second)), self.ctx)
                self.assertEqual(report.items[f"first{n}"].status, "ok")
                self.assertEqual((report.items[f"second{n}"].status, report.items[f"second{n}"].code), ("error", "CAMINHO_PROIBIDO"))
        self.assertEqual(sorted(self.manifest()["assets"]), ["first0", "first1", "first2"])

    def test_another_asset_id_cannot_overwrite_an_approved_output_in_a_later_batch(self):
        run_batch(self.batch(_prop("desk", self.good, output="furniture/shared.png")), self.ctx)
        shared = self.ctx.out_dir / "furniture" / "shared.png"
        manifest = self.manifest()
        manifest["assets"]["desk"].update(status="approved", waiver=dict(WAIVER))
        (self.ctx.out_dir / "manifest.json").write_text(json.dumps(manifest), encoding="utf-8")
        before = shared.read_bytes()
        other = self.save(make_ai_render(SPRITE, period=(COARSE, COARSE), seed=4), "desk2.png")
        report = run_batch(self.batch(_prop("intruder", other, output="furniture/shared.png", target={"height_px": 20})), self.ctx)
        self.assertEqual((report.items["intruder"].status, report.items["intruder"].code), ("error", "CAMINHO_PROIBIDO"))
        self.assertEqual(shared.read_bytes(), before)  # nada foi escrito
        self.assertEqual(sorted(self.manifest()["assets"]), ["desk"])
        self.assertEqual(self.manifest()["assets"]["desk"]["status"], "approved")
        again = run_batch(self.batch(_prop("desk", self.good, output="furniture/shared.png")), self.ctx)  # o mesmo id pode refazer
        self.assertTrue(again.ok)

    def test_rerun_changed_art_resets_approved(self):
        item = _prop("desk", self.good, output="furniture/desk.png")
        run_batch(self.batch(item), self.ctx)
        manifest = self.manifest()
        manifest["assets"]["desk"].update(status="approved", waiver=dict(WAIVER))
        (self.ctx.out_dir / "manifest.json").write_text(json.dumps(manifest), encoding="utf-8")

        run_batch(self.batch(item), self.ctx)  # mesma arte: a aprovacao fica
        kept = self.manifest()["assets"]["desk"]
        self.assertEqual((kept["status"], kept["waiver"]), ("approved", WAIVER))

        smaller = _prop("desk", self.good, output="furniture/desk.png", target={"height_px": 30})  # arte mudou
        report = run_batch(self.batch(smaller), self.ctx)
        self.assertTrue(report.ok)
        changed = self.manifest()["assets"]["desk"]
        self.assertEqual(changed["status"], "candidate")
        self.assertIsNone(changed["waiver"])

    def test_rerun_same_art_keeps_owner_waiver_on_candidate(self):
        item = _prop("blob", self.flat, grid_fallback="area_placeholder", target={"height_px": 40}, output="furniture/blob.png")
        run_batch(self.batch(item), self.ctx)
        manifest = self.manifest()
        manifest["assets"]["blob"]["waiver"] = dict(WAIVER)
        (self.ctx.out_dir / "manifest.json").write_text(json.dumps(manifest), encoding="utf-8")
        self.assertEqual(release_blockers(self.manifest()), [])
        run_batch(self.batch(item), self.ctx)
        kept = self.manifest()["assets"]["blob"]
        self.assertEqual(kept["waiver"], WAIVER)
        self.assertEqual(kept["status"], "placeholder")
        self.assertEqual(release_blockers(self.manifest()), [])

    def test_manifest_keeps_assets_from_previous_runs(self):
        run_batch(self.batch(_prop("desk", self.good)), self.ctx)
        other = self.save(make_ai_render(SPRITE, period=(COARSE, COARSE), seed=4), "desk2.png")
        run_batch(self.batch(_prop("desk2", other)), self.ctx)
        manifest = self.manifest()
        self.assertEqual(sorted(manifest["assets"]), ["desk", "desk2"])
        self.assertEqual(manifest["palette"]["sha256"], PALETTE.sha256())

    def test_rerun_with_new_palette_refreshes_manifest_palette(self):
        run_batch(self.batch(_prop("desk", self.good)), self.ctx)
        self.assertEqual(self.manifest()["palette"]["status"], PALETTE.status)
        frozen = dataclasses.replace(PALETTE, status="frozen", colors=(*PALETTE.colors, "#123456"), derivation={})
        ctx = dataclasses.replace(self.ctx, palette=frozen)
        run_batch(self.batch(_prop("desk", self.good)), ctx)
        palette = self.manifest()["palette"]
        self.assertEqual((palette["status"], palette["sha256"]), ("frozen", frozen.sha256()))
        self.assertEqual(palette["colors"], list(frozen.colors))

    def test_entry_records_sources_hash_params_and_tool_versions(self):
        run_batch(self.batch(_prop("desk", self.good)), self.ctx)
        entry = self.manifest()["assets"]["desk"]
        self.assertEqual(entry["source"]["files"], [{"path": self.good, "sha256": sha256_file(self.root / self.good)}])
        self.assertEqual(entry["palette"]["sha256"], PALETTE.sha256())
        self.assertEqual(entry["params"]["height_px"], 38)
        self.assertEqual(entry["params"]["grid_fallback"], "none")
        self.assertEqual(
            entry["tools"],
            {
                "python": platform.python_version(),
                "pillow": PIL.__version__,
                "numpy": np.__version__,
                "scipy": scipy.__version__,
                "pixelpipe": pixelpipe.__version__,
            },
        )
        self.assertEqual(entry["output"]["sha256"], sha256_file(self.ctx.out_dir / entry["output"]["path"]))


class LoadBatchTests(unittest.TestCase):
    def write(self, tmp: str, data) -> Path:
        path = Path(tmp) / "batch.json"
        path.write_text(json.dumps(data), encoding="utf-8")
        return path

    def valid(self) -> dict:
        return {
            "batch": "lote01",
            "palette": "blindtuner_v1",
            "items": [
                {"id": "arthur", "recipe": "character_sheet", "src": "art_in/lote01/raw/arthur.jpg", "grid_fallback": "local"},
                {"id": "floor_wood", "recipe": "floor_atlas"},
                {"id": "armchair_cozy", "recipe": "prop", "src": "x.jpg", "target": {"height_px": 64}},
            ],
        }

    def test_load_valid_batch(self):
        with tempfile.TemporaryDirectory() as tmp:
            data = self.valid()
            self.assertEqual(load_batch(self.write(tmp, data)), data)

    def test_load_batch_rejects_unknown_recipe_and_duplicate_id(self):
        with tempfile.TemporaryDirectory() as tmp:
            bad = self.valid()
            bad["items"][1]["recipe"] = "sprite_magic"
            with self.assertRaises(ValueError) as err:
                load_batch(self.write(tmp, bad))
            self.assertIn("sprite_magic", str(err.exception))
            self.assertIn("floor_wood", str(err.exception))
            dup = self.valid()
            dup["items"][2]["id"] = "arthur"
            with self.assertRaises(ValueError) as err:
                load_batch(self.write(tmp, dup))
            self.assertIn("arthur", str(err.exception))
            self.assertIn("duplicado", str(err.exception))

    def test_load_batch_rejects_batch_names_that_are_not_a_single_path_component(self):
        with tempfile.TemporaryDirectory() as tmp:
            for name in ("..", "a/b", "a\\b", ".", "lote 01", "/abs", "-x"):
                with self.subTest(name):
                    data = self.valid()
                    data["batch"] = name
                    with self.assertRaises(ValueError) as err:
                        load_batch(self.write(tmp, data))
                    self.assertIn("'batch'", str(err.exception))
            self.assertEqual(load_batch(self.write(tmp, self.valid()))["batch"], "lote01")

    def test_load_batch_rejects_unhashable_recipe_with_a_clear_message(self):
        with tempfile.TemporaryDirectory() as tmp:
            for value in (["prop"], {"a": 1}, 7, None):
                with self.subTest(value=value):
                    data = self.valid()
                    data["items"][2]["recipe"] = value
                    with self.assertRaises(ValueError) as err:
                        load_batch(self.write(tmp, data))
                    self.assertIn("receita", str(err.exception))
                    self.assertIn("armchair_cozy", str(err.exception))

    def test_load_batch_rejects_bad_structure_fallback_and_ids(self):
        with tempfile.TemporaryDirectory() as tmp:
            for label, mutate in {
                "sem batch": lambda d: d.pop("batch"),
                "sem palette": lambda d: d.pop("palette"),
                "items vazio": lambda d: d.update(items=[]),
                "items nao lista": lambda d: d.update(items={"a": 1}),
                "fallback invalido": lambda d: d["items"][0].update(grid_fallback="sempre"),
                "id vazio": lambda d: d["items"][0].update(id=""),
                "id com barra": lambda d: d["items"][0].update(id="../x"),
                "id ausente": lambda d: d["items"][0].pop("id"),
                "item nao objeto": lambda d: d["items"].append("arthur"),
            }.items():
                with self.subTest(label):
                    data = self.valid()
                    mutate(data)
                    with self.assertRaises(ValueError):
                        load_batch(self.write(tmp, data))
            broken = Path(tmp) / "broken.json"
            broken.write_text("{nao e json", encoding="utf-8")
            with self.assertRaises(ValueError):
                load_batch(broken)


if __name__ == "__main__":
    unittest.main()
