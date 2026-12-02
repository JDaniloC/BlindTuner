import hashlib
import io
import sys
import tempfile
import unittest
from pathlib import Path

import numpy as np
from PIL import Image, ImageCms

from pixelpipe import io_utils


def _gradient_rgb(w: int = 12, h: int = 8) -> Image.Image:
    xs = np.linspace(0, 255, w, dtype=np.uint8)
    ys = np.linspace(0, 255, h, dtype=np.uint8)
    arr = np.zeros((h, w, 3), dtype=np.uint8)
    arr[..., 0] = xs[None, :]
    arr[..., 1] = ys[:, None]
    arr[..., 2] = 90
    return Image.fromarray(arr, "RGB")


class JsonAndTextTest(unittest.TestCase):
    def setUp(self):
        self._tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self._tmp.cleanup)
        self.tmp = Path(self._tmp.name)

    def test_write_json_is_sorted_lf_utf8_and_deterministic(self):
        obj = {"zeta": 1, "alfa": {"ç": "coração", "b": [1, 2]}, "meio": "ação"}
        a = self.tmp / "a.json"
        b = self.tmp / "b.json"
        io_utils.write_json(a, obj)
        io_utils.write_json(b, obj)
        raw = a.read_bytes()
        self.assertEqual(raw, b.read_bytes())
        self.assertNotIn(b"\r", raw)
        self.assertTrue(raw.endswith(b"\n"))
        self.assertFalse(raw.endswith(b"\n\n"))
        text = raw.decode("utf-8")
        self.assertIn('"ç"', text)
        self.assertNotIn("\\u", text)
        self.assertLess(text.index('"alfa"'), text.index('"meio"'))
        self.assertLess(text.index('"meio"'), text.index('"zeta"'))
        self.assertIn('\n  "alfa": {', text)

    def test_read_json_roundtrip(self):
        obj = {"nome": "Arthur", "linhas": ["s", "se"], "n": 3}
        path = self.tmp / "m.json"
        io_utils.write_json(path, obj)
        self.assertEqual(io_utils.read_json(path), obj)

    def test_write_text_writes_utf8_with_lf_newlines(self):
        path = self.tmp / "t.txt"
        io_utils.write_text(path, "linha 1\nlinha 2 ç\n")
        self.assertEqual(path.read_bytes(), "linha 1\nlinha 2 ç\n".encode("utf-8"))

    def test_write_text_creates_missing_parent_directories(self):
        path = self.tmp / "a" / "b" / "t.txt"
        io_utils.write_text(path, "x")
        self.assertEqual(path.read_text(encoding="utf-8"), "x")

    def test_sha256_file_known_vector(self):
        path = self.tmp / "abc.bin"
        path.write_bytes(b"abc")
        self.assertEqual(
            io_utils.sha256_file(path),
            "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad",
        )

    def test_sha256_file_matches_hashlib_for_multichunk_file(self):
        path = self.tmp / "big.bin"
        data = bytes(range(256)) * 20000  # ~5 MB, mais que um bloco de leitura
        path.write_bytes(data)
        self.assertEqual(io_utils.sha256_file(path), hashlib.sha256(data).hexdigest())

    def test_setup_console_is_safe_without_reconfigure(self):
        old_out, old_err = sys.stdout, sys.stderr
        sys.stdout, sys.stderr = io.StringIO(), io.StringIO()
        try:
            io_utils.setup_console()  # StringIO não tem reconfigure: não pode falhar
        finally:
            sys.stdout, sys.stderr = old_out, old_err


class LoadRgbTest(unittest.TestCase):
    def setUp(self):
        self._tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self._tmp.cleanup)
        self.tmp = Path(self._tmp.name)

    def _load(self, img: Image.Image, name: str, **save_kw) -> np.ndarray:
        path = self.tmp / name
        img.save(path, **save_kw)
        a = io_utils.load_rgb(path)
        b = io_utils.load_rgb(path)
        self.assertTrue(np.array_equal(a, b), "load_rgb deve ser determinístico")
        self.assertEqual(a.dtype, np.uint8)
        self.assertEqual(a.shape, (img.height, img.width, 3))
        return a

    def test_load_rgb_converts_modes(self):
        base = _gradient_rgb()
        self._load(base.convert("P"), "p.png")
        self._load(base.convert("L"), "l.png")
        rgba = base.convert("RGBA")  # alfa 255 em todo pixel
        self._load(rgba, "rgba.png")
        self._load(base.convert("CMYK"), "cmyk.jpg", quality=95)
        gray_jpg = self._load(base.convert("L"), "gray.jpg", quality=95)
        self.assertTrue(np.array_equal(gray_jpg[..., 0], gray_jpg[..., 1]))

    def test_load_rgb_opaque_rgba_equals_rgb(self):
        base = _gradient_rgb()
        out = self._load(base.convert("RGBA"), "rgba.png")
        self.assertTrue(np.array_equal(out, np.asarray(base)))

    def test_load_rgb_ignores_icc_profile(self):
        base = _gradient_rgb()
        icc = ImageCms.ImageCmsProfile(ImageCms.createProfile("sRGB")).tobytes()
        with_icc = self._load(base, "icc.png", icc_profile=icc)
        plain = self._load(base, "plain.png")
        self.assertTrue(np.array_equal(with_icc, plain))

    def test_load_rgb_rejects_translucent_alpha(self):
        arr = np.zeros((6, 6, 4), dtype=np.uint8)
        arr[..., :3] = 100
        arr[..., 3] = 255
        arr[2, 3, 3] = 128
        path = self.tmp / "translucent.png"
        Image.fromarray(arr, "RGBA").save(path)
        with self.assertRaises(ValueError) as ctx:
            io_utils.load_rgb(path)
        self.assertIn("alfa", str(ctx.exception))

    def test_load_rgb_rejects_fully_transparent_pixel(self):
        arr = np.full((4, 4, 4), 255, dtype=np.uint8)
        arr[0, 0, 3] = 0
        path = self.tmp / "hole.png"
        Image.fromarray(arr, "RGBA").save(path)
        with self.assertRaises(ValueError) as ctx:
            io_utils.load_rgb(path)
        self.assertIn("alfa", str(ctx.exception))

    def test_load_rgb_rejects_palette_png_with_transparency(self):
        base = _gradient_rgb().convert("P")
        path = self.tmp / "p_trans.png"
        used_index = int(np.asarray(base)[0, 0])  # índice que existe de fato na imagem
        base.save(path, transparency=used_index)
        with self.assertRaises(ValueError) as ctx:
            io_utils.load_rgb(path)
        self.assertIn("alfa", str(ctx.exception))

    def test_unicode_and_space_filename_roundtrip(self):
        base = _gradient_rgb()
        path = self.tmp / "16x32 Idle-Sheet ç.png"
        base.save(path)
        out = io_utils.load_rgb(path)
        self.assertTrue(np.array_equal(out, np.asarray(base)))
        self.assertEqual(
            io_utils.sha256_file(path), hashlib.sha256(path.read_bytes()).hexdigest()
        )
        text_path = self.tmp / "relatório Idle-Sheet ç.json"
        io_utils.write_json(text_path, {"arquivo": path.name})
        self.assertEqual(io_utils.read_json(text_path), {"arquivo": path.name})


if __name__ == "__main__":
    unittest.main()
