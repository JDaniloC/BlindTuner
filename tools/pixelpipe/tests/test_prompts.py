import json
import shutil
import tempfile
import unittest
from pathlib import Path

from pixelpipe.prompts import build_requests, write_prompt_pack

PROP = {"id": "armchair_cozy", "kind": "prop", "subject": "cozy armchair with a patchwork blanket", "refs": ["art_in/lote01/raw/style_ref.jpg"]}
NE = {"id": "arthur_ne", "kind": "character_view", "subject": "Arthur, elderly man with a flat cap and a coat", "view": "ne", "refs": ["art_in/lote01/raw/arthur.jpg"]}
N = {"id": "arthur_n_brim", "kind": "character_view", "subject": "Arthur, elderly man with a flat cap and a coat", "view": "n", "refs": ["art_in/lote01/raw/arthur.jpg"]}
BATCH = {"batch": "lote01", "requests": [PROP, NE, N]}
ISO = "true 2:1 isometric (26.57°), NOT 30° isometric"


class PromptPackTests(unittest.TestCase):
    def setUp(self):
        self.tmp = Path(tempfile.mkdtemp())
        self.addCleanup(shutil.rmtree, self.tmp, ignore_errors=True)
        self.paths = write_prompt_pack(BATCH, self.tmp)

    def md(self, request_id: str) -> str:
        return (self.tmp / f"{request_id}.md").read_text(encoding="utf-8")

    def test_pack_writes_requests_json_and_one_md_per_request(self):
        self.assertEqual([p.name for p in self.paths], ["requests.json", "armchair_cozy.md", "arthur_ne.md", "arthur_n_brim.md"])
        self.assertTrue(all(p.is_file() for p in self.paths))

    def test_prompt_pack_has_required_clauses_for_prop(self):
        text = self.md("armchair_cozy")
        for clause in (
            "2K",
            "#FF00FF",
            "uniform square pixel blocks",
            "no antialiasing",
            "1-block near-black outline",
            "single subject, centered",
            "at least 15%",
            "no shadow",
            "no floor",
            "no text, no UI",
            "neutral and uniform",
            "attached reference",
            ISO,
            "cozy armchair with a patchwork blanket",
            "art_in/lote01/raw/style_ref.jpg",
            "python -m pixelpipe check-raw",
            "REGENERAR",
        ):
            self.assertIn(clause, text)

    def test_check_raw_command_carries_the_flags_each_kind_needs(self):
        # o padrão do check-raw é --kind character --views 4: sem flags, toda imagem boa
        # de vista única ou de adereço seria recusada com "esperado 4 figuras"
        self.assertIn("check-raw --kind prop ../../", self.md("armchair_cozy"))
        for request_id in ("arthur_ne", "arthur_n_brim"):
            with self.subTest(request_id):
                self.assertIn("check-raw --views 1 ../../", self.md(request_id))

    def test_character_views_do_not_get_the_furniture_isometric_clause(self):
        self.assertNotIn("NOT 30° isometric", self.md("arthur_ne"))

    def test_ne_prompt_requires_brim_and_same_grid(self):
        for request_id in ("arthur_ne", "arthur_n_brim"):
            with self.subTest(request_id):
                text = self.md(request_id)
                self.assertIn("cap brim on the right edge of the silhouette", text)
                self.assertIn("same grid", text)
                self.assertIn("cap top and soles aligned with the other views", text)
                self.assertIn("1-block near-black outline", text)
                self.assertIn("#FF00FF", text)
                self.assertIn("2K", text)
        self.assertIn("three-quarter back view", self.md("arthur_ne"))
        self.assertIn("back view (facing directly away", self.md("arthur_n_brim"))

    def test_requests_json_schema(self):
        data = json.loads((self.tmp / "requests.json").read_text(encoding="utf-8"))
        self.assertEqual(data["batch"], "lote01")
        self.assertEqual([r["id"] for r in data["requests"]], ["armchair_cozy", "arthur_ne", "arthur_n_brim"])
        for request in data["requests"]:
            self.assertEqual(
                set(request), {"id", "kind", "subject", "view", "aspect", "size", "key_color", "refs", "output"}
            )
            self.assertEqual((request["size"], request["key_color"]), ("2K", "#FF00FF"))
            self.assertEqual(request["output"], f"art_in/lote01/raw/{request['id']}.png")
            self.assertIsInstance(request["refs"], list)
        self.assertEqual(data["requests"][0]["aspect"], "1:1")
        self.assertEqual(data["requests"][1]["aspect"], "16:9")

    def test_pack_is_deterministic_and_utf8_lf(self):
        first = {p.name: p.read_bytes() for p in self.paths}
        second = {p.name: p.read_bytes() for p in write_prompt_pack(BATCH, self.tmp)}
        self.assertEqual(first, second)
        self.assertNotIn(b"\r", b"".join(first.values()))
        self.assertIn("°".encode("utf-8"), first["armchair_cozy.md"])


class BuildRequestsValidationTests(unittest.TestCase):
    def check(self, requests, message_part: str, batch="lote01"):
        with self.assertRaises(ValueError) as ctx:
            build_requests({"batch": batch, "requests": requests})
        self.assertIn(message_part, str(ctx.exception))

    def test_rejects_bad_requests_listing_every_problem(self):
        with self.assertRaises(ValueError) as ctx:
            build_requests({"batch": "lote01", "requests": [{"id": "../x", "kind": "prop", "subject": "a"}, {"id": "ok", "kind": "tapete", "subject": "a"}, {"id": "ok2", "kind": "prop"}]})
        text = str(ctx.exception)
        for part in ("'id'", "'kind'", "'subject'"):
            self.assertIn(part, text)

    def test_rejects_duplicate_id_bad_aspect_and_missing_batch(self):
        self.check([PROP, dict(PROP)], "id duplicado")
        self.check([{**PROP, "aspect": "5:7"}], "'aspect'")
        self.check([PROP], "'batch'", batch="")
        with self.assertRaises(ValueError):
            build_requests({"batch": "lote01", "requests": []})

    def test_prop_defaults_view_and_aspect(self):
        (request,) = build_requests({"batch": "lote01", "requests": [{"id": "p", "kind": "prop", "subject": "floor mirror"}]})
        self.assertEqual((request["aspect"], request["refs"]), ("1:1", []))
        self.assertIn("isometric", request["view"])


if __name__ == "__main__":
    unittest.main()
