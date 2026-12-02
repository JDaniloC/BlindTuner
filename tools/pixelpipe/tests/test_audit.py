import copy
import tempfile
import unittest
from pathlib import Path

import numpy as np
from PIL import Image

from pixelpipe import audit
from pixelpipe.audit import Finding, audit_paths, audit_png, make_baseline
from pixelpipe.color import hex_to_rgb, wcag_contrast
from pixelpipe.floor import diamond_mask
from pixelpipe.manifest import new_manifest
from tests.support import REPO_ROOT, palette_for

OUTLINE = (0x1A, 0x12, 0x0C)
LIT = hex_to_rgb("#A46B47")
CANE_WHITE = hex_to_rgb("#F5EFE4")
CANE_GRAY = hex_to_rgb("#D4D5D6")


def save(path: Path, rgba: np.ndarray) -> Path:
    path.parent.mkdir(parents=True, exist_ok=True)
    Image.fromarray(np.asarray(rgba, dtype=np.uint8), "RGBA").save(path)
    return path


def outlined(h: int = 14, w: int = 14, body=(120, 80, 60), pad: int = 2) -> np.ndarray:
    """RGBA com um retângulo de corpo (duas cores, sem pixels órfãos) e contorno 1 px `#1A120C`."""
    img = np.zeros((h, w, 4), dtype=np.uint8)
    img[pad : h - pad, pad : w - pad] = (*OUTLINE, 255)
    inner = img[pad + 1 : h - pad - 1, pad + 1 : w - pad - 1]
    inner[:] = (*body, 255)
    inner[:, :2] = (*(np.array(body) // 2 + 30), 255)  # faixa contigua: sem pixel orfao
    return img


def codes(findings, *, severity=None):
    return {f.code for f in findings if severity is None or f.severity == severity}


def character_sheet(core, coat=(50, 40, 60)) -> np.ndarray:
    """Folha 64x64 (1 linha): corpo de casaco `coat` com contorno e bengala de 3 px (contorno, `core`, contorno) na parte baixa."""
    img = np.zeros((64, 64, 4), dtype=np.uint8)
    img[8:60, 20:40] = (*OUTLINE, 255)
    img[9:59, 21:39] = (*coat, 255)
    img[8:20, 20:40] = (*OUTLINE, 255)
    img[9:19, 21:39] = (200, 150, 120, 255)  # cabeca: pele, nao e "claro e neutro"
    img[44:61, 46] = (*OUTLINE, 255)
    img[44:61, 47] = (*core, 255)
    img[44:61, 48] = (*OUTLINE, 255)
    return img


class AlphaHaloTests(unittest.TestCase):
    def setUp(self):
        self._tmp = tempfile.TemporaryDirectory()
        self.dir = Path(self._tmp.name)
        self.addCleanup(self._tmp.cleanup)

    def test_clean_outlined_sprite_has_no_findings(self):
        path = save(self.dir / "clean_14x14.png", outlined())
        self.assertEqual(audit_png(path), [])

    def test_flags_semitransparent(self):
        sprite = outlined()
        sprite[6, 6, 3] = 128
        path = save(self.dir / "semi_14x14.png", sprite)
        findings = audit_png(path)
        self.assertIn("ALFA_NAO_BINARIO", codes(findings, severity="error"))
        self.assertTrue(all(isinstance(f, Finding) and f.path.endswith("semi_14x14.png") for f in findings))

    def test_flags_bright_halo_next_to_transparency(self):
        sprite = np.zeros((16, 16, 4), dtype=np.uint8)
        sprite[2:14, 2:14] = (240, 240, 240, 255)  # anel claro de 1 px por fora
        sprite[3:13, 3:13] = (*OUTLINE, 255)
        sprite[4:12, 4:12] = (60, 40, 30, 255)
        path = save(self.dir / "halo_16x16.png", sprite)
        self.assertIn("HALO", codes(audit_png(path), severity="error"))

    def test_palette_closure_only_when_palette_given(self):
        sprite = outlined()
        palette = palette_for(sprite)
        sprite[6, 6] = (1, 2, 3, 255)  # fora da paleta
        path = save(self.dir / "open_14x14.png", sprite)
        self.assertNotIn("PALETA_ABERTA", codes(audit_png(path)))
        self.assertIn("PALETA_ABERTA", codes(audit_png(path, palette=palette), severity="error"))
        closed = save(self.dir / "closed_14x14.png", outlined())
        self.assertNotIn("PALETA_ABERTA", codes(audit_png(closed, palette=palette)))

    def test_outline_fraction_below_threshold_warns(self):
        sprite = outlined()
        sprite[2, 2:12] = (120, 80, 60, 255)  # borda de cima sem contorno: 10 de 48 pixels de borda
        sprite[11, 2:12] = (120, 80, 60, 255)
        path = save(self.dir / "weak_14x14.png", sprite)
        self.assertIn("SEM_CONTORNO", codes(audit_png(path), severity="warn"))
        self.assertGreaterEqual(audit.OUTLINE_MIN_FRACTION, 0.9)

    def test_orphans_above_limit_warn(self):
        rng = np.random.default_rng(1)
        sprite = np.zeros((20, 20, 4), dtype=np.uint8)
        sprite[...] = (*OUTLINE, 255)
        sprite[..., :3] = rng.integers(0, 256, size=(20, 20, 3))  # ruido: quase todo pixel sem vizinho da mesma cor
        path = save(self.dir / "noise_20x20.png", sprite)
        self.assertIn("ORFAOS", codes(audit_png(path), severity="warn"))
        self.assertEqual(audit.ORPHANS_MAX_PER_100PX, 3.0)

    def test_orphans_only_checked_for_characters_and_props_not_tiles(self):
        rng = np.random.default_rng(1)
        mask = diamond_mask()
        noisy = np.zeros((32, 64, 4), dtype=np.uint8)
        noisy[mask] = (*OUTLINE, 255)
        noisy[..., :3][mask] = rng.integers(0, 256, size=(int(mask.sum()), 3))  # veio de madeira: quase todo pixel sem vizinho igual
        path = save(self.dir / "grain_64x32.png", noisy)
        self.assertNotIn("ORFAOS", codes(audit_png(path, kind="tile")))
        for kind in ("static", "strip", "character"):
            self.assertIn("ORFAOS", codes(audit_png(path, kind=kind), severity="warn"), kind)

    def test_orphans_via_manifest_kind(self):
        rng = np.random.default_rng(1)
        noisy = np.zeros((32, 64, 4), dtype=np.uint8)
        noisy[diamond_mask()] = (*OUTLINE, 255)
        noisy[..., :3][diamond_mask()] = rng.integers(0, 256, size=(int(diamond_mask().sum()), 3))
        floor = save(self.dir / "floor_64x32.png", noisy)
        prop = save(self.dir / "prop_64x32.png", noisy)
        manifest = {
            "assets": {
                "floor": {"kind": "floor_atlas", "output": {"path": "floor_64x32.png", "w": 64, "h": 32}},
                "prop": {"kind": "prop", "output": {"path": "prop_64x32.png", "w": 64, "h": 32}},
            }
        }
        by_path = {}
        report = audit_paths([floor, prop], manifest=manifest)
        for f in report.findings:
            by_path.setdefault(Path(f.path).name, set()).add(f.code)
        self.assertNotIn("ORFAOS", by_path["floor_64x32.png"])
        self.assertIn("ORFAOS", by_path["prop_64x32.png"])


class GeometryAndNameTests(unittest.TestCase):
    def setUp(self):
        self._tmp = tempfile.TemporaryDirectory()
        self.dir = Path(self._tmp.name)
        self.addCleanup(self._tmp.cleanup)

    @staticmethod
    def tile(mask=None) -> np.ndarray:
        from scipy import ndimage as ndi

        mask = diamond_mask() if mask is None else mask
        img = np.zeros((32, 64, 4), dtype=np.uint8)
        img[mask] = (107, 74, 50, 255)
        img[::3, ::2][mask[::3, ::2]] = (125, 90, 60, 255)
        rim = mask & ~ndi.binary_erosion(mask, structure=ndi.generate_binary_structure(2, 1))
        img[rim] = (*OUTLINE, 255)
        return img

    def test_tile_geometry_requires_exact_diamond_1024(self):
        good = save(self.dir / "floor_64x32.png", self.tile())
        self.assertEqual(int(diamond_mask().sum()), 1024)
        self.assertNotIn("GEOMETRIA_LADRILHO", codes(audit_png(good, kind="tile")))

        mask = diamond_mask().copy()
        mask[16, 1] = False  # 1023 px
        short = save(self.dir / "short_64x32.png", self.tile(mask))
        self.assertIn("GEOMETRIA_LADRILHO", codes(audit_png(short, kind="tile"), severity="error"))

        shifted = save(self.dir / "shift_64x32.png", self.tile(np.roll(diamond_mask(), 1, axis=0)))
        self.assertIn("GEOMETRIA_LADRILHO", codes(audit_png(shifted, kind="tile")))

        wrong_size = save(self.dir / "big_32x32.png", np.zeros((32, 32, 4), dtype=np.uint8))
        self.assertIn("GEOMETRIA_LADRILHO", codes(audit_png(wrong_size, kind="tile")))

    def test_tile_atlas_checks_every_cell_and_allows_empty_cells(self):
        atlas = np.zeros((64, 192, 4), dtype=np.uint8)
        atlas[:32, :64] = self.tile()
        atlas[:32, 64:128] = self.tile()
        atlas[32:, :64] = self.tile()  # sobram 3 celulas vazias
        path = save(self.dir / "atlas_64x32.png", atlas)
        self.assertNotIn("GEOMETRIA_LADRILHO", codes(audit_png(path, kind="tile")))
        atlas[:32, 64:128][16, 1] = 0
        bad = save(self.dir / "atlas_bad_64x32.png", atlas)
        self.assertIn("GEOMETRIA_LADRILHO", codes(audit_png(bad, kind="tile")))

    def test_name_vs_size_static_and_strip(self):
        ok = save(self.dir / "chair_14x14.png", outlined())
        self.assertNotIn("NOME_TAMANHO", codes(audit_png(ok)))
        wrong = save(self.dir / "chair_16x16.png", outlined())
        self.assertIn("NOME_TAMANHO", codes(audit_png(wrong), severity="error"))

        strip = np.concatenate([outlined(32, 16)] * 6, axis=1)  # 96x32
        path = save(self.dir / "walk_16x32.png", strip)
        entry = {"output": {"path": "walk_16x32.png", "w": 96, "h": 32, "frame_w": 16, "frame_h": 32, "frames": 6}}
        self.assertNotIn("NOME_TAMANHO", codes(audit_png(path, kind="strip", entry=entry)))
        self.assertNotIn("NOME_TAMANHO", codes(audit_png(path, kind="strip")))
        bad_entry = copy.deepcopy(entry)
        bad_entry["output"]["frames"] = 5
        self.assertIn("NOME_TAMANHO", codes(audit_png(path, kind="strip", entry=bad_entry), severity="error"))
        bad_name = save(self.dir / "walk_20x32.png", strip)
        self.assertIn("NOME_TAMANHO", codes(audit_png(bad_name, kind="strip")))

    def test_filename_with_space_and_accent(self):
        strip = np.concatenate([outlined(32, 16)] * 4, axis=1)  # 64x32
        path = save(self.dir / "16x32 Idle-Sheet ação.png", strip)
        findings = audit_png(path, kind="strip")
        self.assertNotIn("NOME_TAMANHO", codes(findings))
        report = audit_paths([path])
        self.assertTrue(all(f.path.endswith("16x32 Idle-Sheet ação.png") for f in report.findings))
        baseline = make_baseline([path], self.dir)
        self.assertIn("16x32 Idle-Sheet ação.png", baseline["files"])
        self.assertTrue(audit_paths([path], baseline=baseline).ok)


class LegibilityTests(unittest.TestCase):
    def setUp(self):
        self._tmp = tempfile.TemporaryDirectory()
        self.dir = Path(self._tmp.name)
        self.addCleanup(self._tmp.cleanup)

    def test_legibility_cane_white_core_passes_and_gray_fails(self):
        self.assertAlmostEqual(wcag_contrast("#D4D5D6", "#A46B47"), 2.99, places=1)
        self.assertGreaterEqual(wcag_contrast("#F5EFE4", "#A46B47"), 3.0)
        white = save(self.dir / "arthur_idle_64x64.png", character_sheet(CANE_WHITE))
        findings = audit_png(white, kind="character")
        self.assertEqual([f for f in findings if f.code.startswith("LEGIBILIDADE") and f.severity != "info"], [])
        gray = save(self.dir / "arthur_gray_64x64.png", character_sheet(CANE_GRAY))
        self.assertIn("LEGIBILIDADE_BENGALA", codes(audit_png(gray, kind="character"), severity="error"))

    def test_legibility_coat_needs_lightness_gap_to_lit_floor(self):
        close = save(self.dir / "arthur_close_64x64.png", character_sheet(CANE_WHITE, coat=(160, 105, 70)))
        self.assertIn("LEGIBILIDADE_CASACO", codes(audit_png(close, kind="character"), severity="error"))
        far = save(self.dir / "arthur_far_64x64.png", character_sheet(CANE_WHITE, coat=(50, 40, 60)))
        self.assertNotIn("LEGIBILIDADE_CASACO", codes(audit_png(far, kind="character")))

    def test_legibility_only_applies_to_character_kind(self):
        gray = save(self.dir / "prop_64x64.png", character_sheet(CANE_GRAY))
        self.assertNotIn("LEGIBILIDADE_BENGALA", codes(audit_png(gray, kind="static")))


class ReleaseAndBaselineTests(unittest.TestCase):
    def setUp(self):
        self._tmp = tempfile.TemporaryDirectory()
        self.dir = Path(self._tmp.name)
        self.addCleanup(self._tmp.cleanup)
        self.sprite = outlined()
        self.palette = palette_for(self.sprite)
        self.png = save(self.dir / "pipeline" / "props" / "chair_14x14.png", self.sprite)

    def manifest(self, **entry_fields) -> dict:
        m = new_manifest(self.palette)
        m["assets"]["chair"] = {
            "id": "chair",
            "kind": "prop",
            "status": "candidate",
            "output": {"path": "props/chair_14x14.png", "w": 14, "h": 14},
            "known_issues": [],
            "waiver": None,
            **entry_fields,
        }
        return m

    def test_release_mode_fails_on_placeholder_and_known_issues(self):
        clean = audit_paths([self.png], palette=self.palette, manifest=self.manifest(), release=True)
        self.assertTrue(clean.ok)
        self.assertNotIn("STATUS_RELEASE", codes(clean.findings))

        placeholder = audit_paths([self.png], manifest=self.manifest(status="placeholder"), release=True)
        self.assertFalse(placeholder.ok)
        self.assertIn("STATUS_RELEASE", codes(placeholder.findings, severity="error"))

        issues = audit_paths([self.png], manifest=self.manifest(known_issues=["aba ausente"]), release=True)
        self.assertFalse(issues.ok)

        not_release = audit_paths([self.png], manifest=self.manifest(status="placeholder"))
        self.assertTrue(not_release.ok)

        waiver = {"text": "aceito pelo dono", "date": "2026-12-02"}
        waived = audit_paths([self.png], manifest=self.manifest(known_issues=["aba ausente"], waiver=waiver), release=True)
        self.assertTrue(waived.ok)

    def test_release_mode_checks_character_rows(self):
        rows = [{"dir": "ne", "status": "placeholder", "known_issues": [], "waiver": None}]
        report = audit_paths([self.png], manifest=self.manifest(rows=rows), release=True)
        self.assertFalse(report.ok)
        self.assertTrue(any("ne" in f.message for f in report.findings if f.code == "STATUS_RELEASE"))

    def test_manifest_entry_drives_size_check(self):
        report = audit_paths([self.png], manifest=self.manifest(output={"path": "props/chair_14x14.png", "w": 20, "h": 20}))
        self.assertIn("NOME_TAMANHO", codes(report.findings))

    def test_make_baseline_counts(self):
        sprite = outlined()
        sprite[6, 6, 3] = 100
        sprite[7, 7, 3] = 200
        path = save(self.dir / "sprites" / "dir" / "a.png", sprite)
        baseline = make_baseline([path], self.dir / "sprites")
        entry = baseline["files"]["dir/a.png"]
        self.assertEqual(entry["semi_alpha"], 2)
        self.assertEqual(entry["colors"], 3)  # contorno, corpo e faixa escura (alfa parcial nao cria cor)
        self.assertIs(entry["has_outline"], True)

    def test_baseline_ignores_known_but_fails_regression_and_new_file(self):
        root = self.dir / "sprites"
        legacy = outlined()
        legacy[6, 6, 3] = 100  # dado conhecido: 1 pixel semi-transparente
        a = save(root / "a.png", legacy)
        b = save(root / "b.png", outlined())
        baseline = make_baseline([a, b], root)

        same = audit_paths([a, b], baseline=baseline)
        self.assertTrue(same.ok)
        self.assertEqual(same.regressions, [])
        self.assertIn("ALFA_NAO_BINARIO", codes(same.findings))  # o achado continua listado, so nao reprova

        worse = legacy.copy()
        worse[7, 7, 3] = 100
        save(a, worse)
        regressed = audit_paths([a, b], baseline=baseline)
        self.assertFalse(regressed.ok)
        self.assertEqual(len(regressed.regressions), 1)
        self.assertIn("a.png", regressed.regressions[0])

        save(a, legacy)
        more_colors = outlined()
        more_colors[5, 5] = (9, 9, 9, 255)
        save(b, more_colors)
        self.assertFalse(audit_paths([a, b], baseline=baseline).ok)

        save(b, outlined())
        new = save(root / "c.png", outlined())
        report = audit_paths([a, b, new], baseline=baseline)
        self.assertFalse(report.ok)
        self.assertIn("c.png", report.regressions[0])


class LegacyBaselineIntegrationTest(unittest.TestCase):
    def test_baseline_of_legacy_sprites(self):
        root = REPO_ROOT / "godot" / "assets" / "sprites"
        if not root.is_dir():
            raise unittest.SkipTest(f"pasta ausente: {root}")
        # fora: copias de seguranca (`character_backup_original/` e `character/16x32_elderly_backup/`, esta
        # ignorada pelo git, entao um clone limpo so tem 70) e a saida do proprio pipeline
        paths = sorted(
            p
            for p in root.rglob("*.png")
            if "backup" not in p.relative_to(root).as_posix() and "pipeline" not in p.relative_to(root).parts
        )
        files = make_baseline(paths, root)["files"]
        self.assertEqual(len(files), 70)
        self.assertEqual(sum(1 for v in files.values() if v["semi_alpha"] > 0), 21)
        self.assertEqual(sum(1 for v in files.values() if v["colors"] > 64), 20)
        self.assertEqual(sum(1 for v in files.values() if v["has_outline"]), 0)


if __name__ == "__main__":
    unittest.main()
