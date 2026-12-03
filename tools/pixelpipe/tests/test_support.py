import os
import tempfile
import unittest
from pathlib import Path
from unittest import mock

import numpy as np
from PIL import Image

from tests import support


def _random_sprite(w: int, h: int, seed: int = 1) -> np.ndarray:
    """Sprite opaco de cores médias variadas (contraste moderado entre vizinhos)."""
    rng = np.random.default_rng(seed)
    sprite = np.zeros((h, w, 4), dtype=np.uint8)
    sprite[..., :3] = rng.integers(100, 156, size=(h, w, 3), dtype=np.uint8)
    sprite[..., 3] = 255
    return sprite


def _checker_sprite(n: int) -> np.ndarray:
    sprite = np.zeros((n, n, 4), dtype=np.uint8)
    for r in range(n):
        for c in range(n):
            sprite[r, c, :3] = 255 if (r + c) % 2 else 0
    sprite[..., 3] = 255
    return sprite


def _runs(line: np.ndarray, skip_value: int) -> list[int]:
    """Comprimentos das corridas de valor constante, ignorando as do valor de fundo."""
    runs, start = [], 0
    for i in range(1, len(line) + 1):
        if i == len(line) or line[i] != line[start]:
            if line[start] != skip_value:
                runs.append(i - start)
            start = i
    return runs


class MakeAiRenderTest(unittest.TestCase):
    def test_render_size_and_block_structure(self):
        sprite = _random_sprite(8, 6)
        period = (11.4667, 11.4667)
        img = support.make_ai_render(sprite, period=period)
        self.assertEqual(img.size, (2752, 1536))
        self.assertEqual(img.mode, "RGB")
        arr = np.asarray(img).astype(int)
        origin = (20, 10)
        for r in range(6):
            for c in range(8):
                cx = int((origin[0] + c + 0.5) * period[0])
                cy = int((origin[1] + r + 0.5) * period[1])
                # média 5x5 no centro: o ruído de 1,5 sigma sozinho já encosta em ±6 num pixel
                center = arr[cy - 2 : cy + 3, cx - 2 : cx + 3].mean(axis=(0, 1))
                diff = np.abs(center - sprite[r, c, :3].astype(int)).max()
                self.assertLessEqual(diff, 6, f"bloco ({r},{c}) fora da tolerância")
        # fora do sprite fica o fundo (com JPEG e ruído, perto de (33, 32, 38))
        self.assertLessEqual(np.abs(arr[5, 5] - np.array([33, 32, 38])).max(), 6)

    def test_render_respects_custom_size(self):
        img = support.make_ai_render(_random_sprite(4, 4), period=(8.0, 8.0), size=(640, 480))
        self.assertEqual(img.size, (640, 480))

    def test_render_phase_and_origin_place_first_block(self):
        sprite = np.zeros((2, 2, 4), dtype=np.uint8)
        sprite[0, 0] = (200, 10, 10, 255)
        img = support.make_ai_render(
            sprite,
            period=(10.0, 10.0),
            phase=(3.0, 4.0),
            size=(400, 300),
            origin=(20, 10),
            jpeg_quality=None,
            noise_sigma=0.0,
        )
        arr = np.asarray(img)
        bg = np.array([33, 32, 38])
        # o primeiro bloco ocupa x em [203, 213) e y em [104, 114)
        self.assertTrue(np.array_equal(arr[105, 203], [200, 10, 10]))
        self.assertTrue(np.array_equal(arr[105, 212], [200, 10, 10]))
        self.assertTrue(np.array_equal(arr[105, 202], bg))
        self.assertTrue(np.array_equal(arr[105, 213], bg))
        self.assertTrue(np.array_equal(arr[104, 205], [200, 10, 10]))
        self.assertTrue(np.array_equal(arr[103, 205], bg))
        # alfa 0 = fundo: o segundo bloco do sprite (transparente) não é pintado
        self.assertTrue(np.array_equal(arr[105, 218], bg))

    def test_render_is_deterministic_for_seed(self):
        sprite = _random_sprite(6, 5)
        kw = dict(period=(5.8667, 5.7333), size=(900, 700))
        a = np.asarray(support.make_ai_render(sprite, seed=7, **kw))
        b = np.asarray(support.make_ai_render(sprite, seed=7, **kw))
        c = np.asarray(support.make_ai_render(sprite, seed=8, **kw))
        self.assertTrue(np.array_equal(a, b))
        self.assertFalse(np.array_equal(a, c))

    def test_render_without_noise_or_jpeg_is_exact(self):
        sprite = _random_sprite(5, 5)
        img = support.make_ai_render(
            sprite, period=(9.0, 9.0), size=(300, 200), jpeg_quality=None, noise_sigma=0.0
        )
        arr = np.asarray(img)
        self.assertTrue(np.array_equal(arr[10 * 9 + 4, 20 * 9 + 4], sprite[0, 0, :3]))
        self.assertTrue(np.array_equal(arr[10 * 9 + 4, 24 * 9 + 4], sprite[0, 4, :3]))

    def test_render_nonsquare_period(self):
        n = 40
        img = support.make_ai_render(
            _checker_sprite(n),
            period=(5.8667, 5.7333),
            jpeg_quality=None,
            noise_sigma=0.0,
        )
        arr = np.asarray(img)[..., 0].astype(int)
        mid_y = int((10 + n / 2) * 5.7333)
        mid_x = int((20 + n / 2) * 5.8667)
        xs = _runs(arr[mid_y], skip_value=33)
        ys = _runs(arr[:, mid_x], skip_value=33)
        self.assertEqual(len(xs), n)
        self.assertEqual(len(ys), n)
        self.assertAlmostEqual(sum(xs), n * 5.8667, delta=1.01)
        self.assertAlmostEqual(sum(ys), n * 5.7333, delta=1.01)
        self.assertGreater(sum(xs) / n, sum(ys) / n)  # blocos mais largos que altos
        self.assertTrue(all(5 <= r <= 6 for r in xs + ys))

    def test_render_rejects_non_rgba_sprite(self):
        with self.assertRaises(ValueError):
            support.make_ai_render(np.zeros((4, 4, 3), dtype=np.uint8), period=(8.0, 8.0))


class LegacySpriteTest(unittest.TestCase):
    def test_legacy_sprite_loads_rgba(self):
        sprite = support.legacy_sprite("iron_gate_48x64")
        self.assertEqual(sprite.dtype, np.uint8)
        self.assertEqual(sprite.shape, (64, 48, 4))

    def test_legacy_sprite_missing_raises(self):
        with self.assertRaises(FileNotFoundError):
            support.legacy_sprite("nao_existe_1x1")


class CorpusFileTest(unittest.TestCase):
    def test_corpus_file_skips_when_missing(self):
        with tempfile.TemporaryDirectory() as empty:
            with mock.patch.dict(os.environ, {"PIXELPIPE_CORPUS": empty}):
                with self.assertRaises(unittest.SkipTest):
                    support.corpus_file("images/01_01_a.jpg")

    def test_corpus_file_skips_when_root_missing(self):
        with tempfile.TemporaryDirectory() as tmp:
            absent = str(Path(tmp) / "nao_existe")
            with mock.patch.dict(os.environ, {"PIXELPIPE_CORPUS": absent}):
                with self.assertRaises(unittest.SkipTest):
                    support.corpus_file("x.jpg")

    def test_corpus_file_returns_existing_path(self):
        with tempfile.TemporaryDirectory() as tmp:
            target = Path(tmp) / "images" / "a.jpg"
            target.parent.mkdir()
            Image.new("RGB", (2, 2)).save(target)
            with mock.patch.dict(os.environ, {"PIXELPIPE_CORPUS": tmp}):
                self.assertEqual(support.corpus_file("images/a.jpg"), target)


if __name__ == "__main__":
    unittest.main()
