import json
import shutil
import tempfile
import unittest
from pathlib import Path

from pixelpipe.prompts import ISO_CLAUSE, build_requests, write_prompt_pack

DATA = Path(__file__).resolve().parent.parent / "data"
PROP_IDS = ("armchair", "dresser", "radio", "mirror", "coat_rack", "wardrobe", "bed_single", "blanket_folded")
CHARACTER_IDS = ("arthur_ne", "arthur_n_brim")


def load(name: str) -> dict:
    return json.loads((DATA / name).read_text(encoding="utf-8"))


class M2RequestsTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.batch = load("requests_lote01_m2.json")
        cls.props = load("props_lote01.json")["props"]
        cls.tmp = Path(tempfile.mkdtemp())
        cls.paths = write_prompt_pack(cls.batch, cls.tmp)

    @classmethod
    def tearDownClass(cls):
        shutil.rmtree(cls.tmp, ignore_errors=True)

    def md(self, request_id: str) -> str:
        return (self.tmp / f"{request_id}.md").read_text(encoding="utf-8")

    def test_requests_load_with_ten_unique_ids(self):
        requests = build_requests(self.batch)
        ids = [r["id"] for r in requests]
        self.assertEqual(self.batch["batch"], "lote01")
        self.assertEqual(len(ids), 10)
        self.assertEqual(len(set(ids)), 10)
        self.assertEqual(set(ids), set(PROP_IDS) | set(CHARACTER_IDS))

    def test_every_prop_request_has_a_height_in_props_file(self):
        requests = {r["id"]: r for r in build_requests(self.batch)}
        for request_id in PROP_IDS:
            with self.subTest(request_id):
                self.assertEqual(requests[request_id]["kind"], "prop")
                self.assertEqual(requests[request_id]["aspect"], "1:1")
                self.assertIn(request_id, self.props)
                height = self.props[request_id]["height_px"]
                self.assertIsInstance(height, int)
                self.assertGreater(height, 0)
        self.assertEqual(set(self.props), set(PROP_IDS))

    def test_character_views_are_16_9_and_reference_arthur_and_style(self):
        requests = {r["id"]: r for r in build_requests(self.batch)}
        self.assertEqual(requests["arthur_ne"]["view"], "ne")
        self.assertEqual(requests["arthur_n_brim"]["view"], "n")
        for request_id in CHARACTER_IDS:
            with self.subTest(request_id):
                self.assertEqual(requests[request_id]["kind"], "character_view")
                self.assertEqual(requests[request_id]["aspect"], "16:9")
                self.assertIn("art_in/lote01/raw/arthur.jpg", requests[request_id]["refs"])
                self.assertIn("art_in/lote01/raw/blindtuner_style_ref.jpg", requests[request_id]["refs"])

    def test_prop_prompts_have_2k_key_color_and_true_2_1_clause(self):
        for request_id in PROP_IDS:
            with self.subTest(request_id):
                text = self.md(request_id)
                self.assertIn("2K", text)
                self.assertIn("#FF00FF", text)
                self.assertIn(ISO_CLAUSE, text)
                self.assertIn("NOT 30° isometric", text)

    def test_character_prompts_keep_the_brim_and_alignment_clauses(self):
        for request_id in CHARACTER_IDS:
            with self.subTest(request_id):
                text = self.md(request_id)
                self.assertIn("2K", text)
                self.assertIn("#FF00FF", text)
                self.assertIn("cap brim on the right edge of the silhouette", text)
                self.assertIn("cap top and soles aligned with the other views", text)
                self.assertNotIn("NOT 30° isometric", text)

    def test_dresser_has_no_radio_and_radio_is_separate(self):
        requests = {r["id"]: r for r in build_requests(self.batch)}
        self.assertIn("without", requests["dresser"]["subject"].lower())
        self.assertIn("radio", requests["dresser"]["subject"].lower())
        self.assertNotIn("without", requests["radio"]["subject"].lower())


if __name__ == "__main__":
    unittest.main()
