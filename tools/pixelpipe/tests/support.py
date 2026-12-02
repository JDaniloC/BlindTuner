"""Suporte de teste: renders sintéticos "tipo IA" e acesso opcional ao corpus real."""

import io
import os
import unittest
from pathlib import Path

import numpy as np
from PIL import Image

REPO_ROOT = Path(__file__).resolve().parents[3]
DEFAULT_CORPUS = "C:/Users/danil/Documents/code/blindtuner_video/assets"


BG = (33, 32, 38)  # carvão do fundo dos renders sintéticos
COARSE = 11.4667  # período da grade grossa (px)
FINE = 5.7333  # período da grade fina (px)


def synthetic_sprite(w: int = 40, h: int = 90, seed: int = 3) -> np.ndarray:
    """Sprite RGBA: paleta de 10 cores variadas sorteadas por bloco, ~10% transparente."""
    rng = np.random.default_rng(seed)
    palette = rng.integers(0, 256, size=(10, 3), dtype=np.uint8)
    sprite = np.zeros((h, w, 4), dtype=np.uint8)
    sprite[..., :3] = palette[rng.integers(0, len(palette), size=(h, w))]
    sprite[..., 3] = np.where(rng.random((h, w)) > 0.1, 255, 0)
    return sprite


def _block_index(n_pixels: int, period: float, phase: float, origin: int) -> np.ndarray:
    """Índice do bloco do sprite sob cada pixel (negativo ou além do sprite = fora).

    Convenção contínua: o pixel k cobre [k, k+1) e é decidido pelo seu centro k + 0.5;
    as bordas dos blocos ficam em `phase + (origin + i) * period`.
    """
    centers = np.arange(n_pixels, dtype=np.float64) + 0.5
    return np.floor((centers - phase) / period).astype(np.int64) - origin


def make_ai_render(
    sprite: np.ndarray,
    *,
    period: tuple[float, float],
    phase: tuple[float, float] = (0.0, 0.0),
    size: tuple[int, int] = (2752, 1536),
    bg: tuple[int, int, int] = (33, 32, 38),
    origin: tuple[int, int] = (20, 10),
    jpeg_quality: int | None = 95,
    noise_sigma: float = 1.5,
    seed: int = 0,
) -> Image.Image:
    """Simula um "pixel art" de IA: cada pixel do `sprite` vira um bloco de `period` px.

    `sprite` é RGBA (h, w, 4); alfa 0 = fundo `bg`. O bloco (linha r, coluna c) começa
    em `phase + (origin + (c, r)) * period` (x, y); `size` é (largura, altura) em px.
    Depois entram ruído gaussiano (`noise_sigma`, por canal, determinístico em `seed`)
    e, se `jpeg_quality` não for None, uma ida e volta JPEG 4:2:0. Sem reamostragem:
    cada pixel de saída lê seu bloco por mapeamento inverso.
    """
    sprite = np.asarray(sprite)
    if sprite.ndim != 3 or sprite.shape[2] != 4:
        raise ValueError(f"sprite deve ser RGBA (h, w, 4); recebido {sprite.shape}")
    width, height = size
    sprite_h, sprite_w = sprite.shape[:2]

    cols = _block_index(width, period[0], phase[0], origin[0])
    rows = _block_index(height, period[1], phase[1], origin[1])
    xs = np.flatnonzero((cols >= 0) & (cols < sprite_w))
    ys = np.flatnonzero((rows >= 0) & (rows < sprite_h))

    canvas = np.empty((height, width, 3), dtype=np.float32)
    canvas[:] = bg
    if xs.size and ys.size:
        block = sprite[rows[ys][:, None], cols[xs][None, :]]
        painted = block[..., 3] > 0
        region = canvas[ys[0] : ys[-1] + 1, xs[0] : xs[-1] + 1]
        region[painted] = block[..., :3][painted]

    if noise_sigma > 0:
        rng = np.random.default_rng(seed)
        canvas += rng.standard_normal(canvas.shape, dtype=np.float32) * np.float32(noise_sigma)
    np.rint(canvas, out=canvas)
    np.clip(canvas, 0, 255, out=canvas)
    img = Image.fromarray(canvas.astype(np.uint8), "RGB")

    if jpeg_quality is not None:
        buf = io.BytesIO()
        img.save(buf, format="JPEG", quality=jpeg_quality, subsampling="4:2:0")
        buf.seek(0)
        with Image.open(buf) as jpg:
            img = jpg.convert("RGB")
    return img


def legacy_sprite(name: str) -> np.ndarray:
    """RGBA (h, w, 4) uint8 de `godot/assets/sprites/props/<name>.png` (só leitura)."""
    path = REPO_ROOT / "godot" / "assets" / "sprites" / "props" / f"{name}.png"
    with Image.open(path) as img:
        return np.array(img.convert("RGBA"), dtype=np.uint8)


def corpus_file(rel: str) -> Path:
    """Arquivo do corpus real (`PIXELPIPE_CORPUS`); pula o teste se ele não existir."""
    root = Path(os.environ.get("PIXELPIPE_CORPUS", DEFAULT_CORPUS))
    path = root / rel
    if not path.is_file():
        raise unittest.SkipTest(f"corpus ausente: {path}")
    return path


def palette_for(sprite: np.ndarray):
    """Paleta de teste: os 8 slots de sistema + as cores opacas do `sprite` (sem k-means: reproduz as cores exatas)."""
    from pixelpipe.color import rgb_to_hex
    from pixelpipe.palette import SYSTEM_TOKENS, Palette

    system = dict(SYSTEM_TOKENS)
    colors = list(system.values())
    for rgb in np.unique(sprite[sprite[..., 3] > 0][:, :3], axis=0):
        hex_color = rgb_to_hex(rgb)
        if hex_color not in colors:
            colors.append(hex_color)
    return Palette("test_props", 1, "draft", system, tuple(colors), {})


def no_grid_render(size: tuple[int, int] = (1100, 800), bg: tuple[int, int, int] = (255, 0, 255)) -> Image.Image:
    """Elipse lisa com gradiente suave sobre fundo chapado: tem sujeito e fundo plano, mas nenhuma grade de blocos."""
    width, height = size
    yy, xx = np.mgrid[0:height, 0:width].astype(np.float64)
    inside = ((xx - width * 0.5) / (width * 0.28)) ** 2 + ((yy - height * 0.55) / (height * 0.36)) ** 2 < 1.0
    img = np.empty((height, width, 3), dtype=np.float64)
    img[:] = bg
    t = xx / width
    img[inside] = np.stack([90 + 120 * t, 60 + 50 * (yy / height), 40 + 30 * t], axis=-1)[inside]
    return Image.fromarray(np.clip(np.rint(img), 0, 255).astype(np.uint8), "RGB")
