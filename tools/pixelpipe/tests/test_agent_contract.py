"""Contrato versionado para o agente do Antigravity (AGENTS.md, skill e regra)."""
import re
import unittest
from pathlib import Path

REPO = Path(__file__).resolve().parents[3]
AGENTS_MD = REPO / "AGENTS.md"
SKILL_DIR = REPO / ".agents" / "skills" / "blindtuner-art-batch"
SKILL_MD = SKILL_DIR / "SKILL.md"
RULE_MD = REPO / ".agents" / "rules" / "art-contract.md"


def read_text(path):
    # core.autocrlf=true pode devolver CRLF no checkout; normaliza para comparar.
    return path.read_bytes().decode("utf-8").replace("\r\n", "\n")


def parse_frontmatter(text):
    """Frontmatter simples `chave: valor` entre dois `---`; listas `[a, b]` viram list."""
    match = re.match(r"\A---\n(.*?)\n---\n", text, re.DOTALL)
    if match is None:
        return None
    data = {}
    for line in match.group(1).split("\n"):
        if not line.strip() or ":" not in line:
            continue
        key, value = line.split(":", 1)
        value = value.strip()
        if value.startswith("[") and value.endswith("]"):
            items = [v.strip().strip("\"'") for v in value[1:-1].split(",")]
            data[key.strip()] = [v for v in items if v]
        else:
            data[key.strip()] = value.strip("\"'")
    return data


class AgentContractTests(unittest.TestCase):
    def test_agents_md_under_2kb_and_points_to_skill(self):
        raw = AGENTS_MD.read_bytes()
        self.assertLess(len(raw), 2048)
        text = raw.decode("utf-8")
        self.assertIn("blindtuner-art-batch", text)
        self.assertIn("nunca grave direto em godot/assets/sprites", text.lower())
        self.assertIn("tools/pixelpipe", text)

    def test_skill_frontmatter(self):
        meta = parse_frontmatter(read_text(SKILL_MD))
        self.assertIsNotNone(meta, "SKILL.md sem frontmatter valido")
        self.assertEqual(meta["name"], "blindtuner-art-batch")
        self.assertLessEqual(len(meta["name"]), 64)
        description = meta["description"]
        self.assertLessEqual(len(description), 1024)
        for trigger in ("gerar sprite", "cenário", "Arthur", "lote de arte", "UI/HUD"):
            self.assertIn(trigger, description)

    def test_rule_frontmatter_is_glob(self):
        text = read_text(RULE_MD)
        meta = parse_frontmatter(text)
        self.assertIsNotNone(meta, "regra sem frontmatter valido (seria descartada)")
        self.assertEqual(meta["trigger"], "glob")
        self.assertIn("godot/assets/sprites/**", meta["globs"])
        self.assertIn("art_in/**", meta["globs"])
        body_lines = [ln for ln in text.split("\n---\n", 1)[1].split("\n") if ln.strip()]
        self.assertTrue(6 <= len(body_lines) <= 14, len(body_lines))

    def test_references_and_scripts_exist(self):
        for name in ("style-contract", "prompt-template", "manifest-schema"):
            self.assertTrue((SKILL_DIR / "references" / f"{name}.md").is_file(), name)
        for name in ("check_raw.cmd", "run_batch.cmd"):
            script = SKILL_DIR / "scripts" / name
            self.assertTrue(script.is_file(), name)
            body = read_text(script)
            self.assertIn("tools\\pixelpipe", body)
            self.assertIn("python -m pixelpipe", body)
            self.assertIn("%*", body)

    def test_no_agents_workflows_dir(self):
        self.assertFalse((REPO / ".agents" / "workflows").exists())

    def test_files_are_utf8_without_bom_and_within_limits(self):
        files = [AGENTS_MD, SKILL_MD, RULE_MD]
        files += sorted((SKILL_DIR / "references").glob("*.md"))
        files += sorted((SKILL_DIR / "scripts").glob("*.cmd"))
        for path in files:
            raw = path.read_bytes()
            self.assertFalse(raw.startswith(b"\xef\xbb\xbf"), f"{path.name} com BOM")
            raw.decode("utf-8")
        self.assertLess(len(read_text(SKILL_MD)), 12000)
        self.assertLess(AGENTS_MD.stat().st_size, 24 * 1024)

    def test_contract_mentions_hard_rules(self):
        skill = read_text(SKILL_MD)
        refs = "\n".join(
            read_text(p) for p in sorted((SKILL_DIR / "references").glob("*.md"))
        )
        everything = skill + "\n" + refs + "\n" + read_text(AGENTS_MD)
        for needle in (
            "2K",
            "#FF00FF",
            "~/.gemini/antigravity/brain/<conversa>/",
            "art_in/<lote>/raw/",
            "check-raw",
            "REGENERAR",
            "blindtuner_video",
            "2:1",
            "26,57",
            "não 30",
            "request-review",
            "python -m pixelpipe .*",
            "waiver",
            "approved",
        ):
            self.assertIn(needle, everything, needle)
        # check-raw vem antes de run no fluxo da skill
        self.assertLess(skill.index("check-raw"), skill.index("`run`"))
        # nunca abrir blindtuner_video como raiz
        self.assertRegex(everything, r"(?i)n[ãa]o abr\w+ `?blindtuner_video`? como raiz")
        # nunca liberar regex larga
        self.assertIn("python .*", everything)
        self.assertRegex(everything, r"(?i)n[ãa]o (amplie|libere)")


if __name__ == "__main__":
    unittest.main()
