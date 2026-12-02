"""Paleta compartilhada: slots de sistema fixos + cores livres (k-means em Lab) e quantização.

A paleta nunca tem índice de transparência: a transparência vive só no alfa. Quantizar é
vizinho mais próximo em Lab (ΔE76), sem dithering.
"""

import hashlib
import json
from dataclasses import dataclass
from pathlib import Path

import numpy as np
from scipy.cluster.vq import vq

from pixelpipe.color import hex_to_rgb, lab_to_srgb, lightness, rgb_to_hex, srgb_to_lab
from pixelpipe.io_utils import read_json, write_json

# Os 8 slots de sistema, na ordem do índice (0-7) em toda paleta `blindtuner_v1`.
SYSTEM_TOKENS: dict[str, str] = {
    "outline_espresso": "#1A120C",
    "background_void": "#1B1821",
    "hud_cardstock": "#F5EFE4",
    "hud_staff_line": "#D8CFC0",
    "accent_tactile_cyan": "#00E5FF",
    "accent_acoustic_amber": "#FFD27A",
    "danger_blocked": "#E11D48",
    "cane_red": "#B9414B",
}

OUTLINE_RGB = np.array(hex_to_rgb(SYSTEM_TOKENS["outline_espresso"]), dtype=np.uint8)
OUTLINE_LSTAR = 5.0  # abaixo disso o pixel é contorno e vira `outline_espresso`
MAX_FAMILY_PIXELS = 100_000  # sobreamostragem determinística (seed fixa) de famílias enormes
MAX_ITER = 100
CONVERGENCE_DE = 0.01  # para quando nenhum centroide anda mais que isso (abaixo do arredondamento a 8 bits)


@dataclass(frozen=True)
class Palette:
    name: str
    version: int
    status: str  # "draft" | "frozen"
    system: dict[str, str]
    colors: tuple[str, ...]  # `#RRGGBB`; os slots de sistema vêm primeiro
    derivation: dict

    def sha256(self) -> str:
        """Identidade do conteúdo (nome, versão, slots e cores); `status` e `derivation` ficam de fora."""
        payload = {"name": self.name, "version": self.version, "system": self.system, "colors": list(self.colors)}
        text = json.dumps(payload, sort_keys=True, separators=(",", ":"), ensure_ascii=True)
        return hashlib.sha256(text.encode("utf-8")).hexdigest()

    def rgb(self) -> np.ndarray:
        """(N, 3) uint8, na ordem de `colors`."""
        return np.array([hex_to_rgb(c) for c in self.colors], dtype=np.uint8).reshape(-1, 3)


def save_palette(p: Palette, path) -> None:
    write_json(
        Path(path),
        {
            "name": p.name,
            "version": p.version,
            "status": p.status,
            "system": p.system,
            "colors": list(p.colors),
            "derivation": p.derivation,
        },
    )


def load_palette(path) -> Palette:
    data = read_json(Path(path))
    colors = tuple(data["colors"])
    for c in colors:
        hex_to_rgb(c)  # valida o formato
    return Palette(
        name=data["name"],
        version=int(data["version"]),
        status=data["status"],
        system=dict(data["system"]),
        colors=colors,
        derivation=dict(data["derivation"]),
    )


def freeze_palette(p: Palette) -> Palette:
    return Palette(p.name, p.version, "frozen", p.system, p.colors, p.derivation)


def normalize_outline(rgb: np.ndarray) -> np.ndarray:
    """Cópia de `rgb` (..., 3) uint8 com todo pixel de `L* < 5` trocado por `#1A120C`."""
    out = np.array(rgb, dtype=np.uint8)
    out[lightness(out) < OUTLINE_LSTAR] = OUTLINE_RGB
    return out


def _unique_colors(rgb: np.ndarray) -> tuple[np.ndarray, np.ndarray, np.ndarray]:
    """(cores únicas (U, 3) uint8, inverso (N,), contagens (U,)) de pixels `rgb` (N, 3) uint8."""
    if rgb.dtype != np.uint8:
        raise ValueError(f"rgb deve ser uint8; recebido {rgb.dtype}")
    flat = rgb.reshape(-1, 3).astype(np.uint32)
    key = (flat[:, 0] << 16) | (flat[:, 1] << 8) | flat[:, 2]
    uniq, inverse, counts = np.unique(key, return_inverse=True, return_counts=True)
    colors = np.stack([(uniq >> 16) & 255, (uniq >> 8) & 255, uniq & 255], axis=-1).astype(np.uint8)
    return colors, inverse.reshape(-1), counts


def _nearest(x: np.ndarray, centers: np.ndarray) -> tuple[np.ndarray, np.ndarray]:
    """Índice do centro mais próximo (euclidiana, 1º índice no empate) e distância² mínima."""
    idx, dist = vq(np.ascontiguousarray(x, dtype=np.float64), np.ascontiguousarray(centers, dtype=np.float64))
    return idx.astype(np.intp), dist * dist


def _kmeans_free(
    x: np.ndarray, w: np.ndarray, fixed: np.ndarray, k_free: int, rng: np.random.Generator
) -> tuple[np.ndarray, float]:
    """k-means ponderado em Lab com centroides `fixed` imóveis; devolve (livres, SSE ponderado)."""
    d2 = np.full(len(x), np.inf)
    for c in fixed:
        d2 = np.minimum(d2, ((x - c) ** 2).sum(axis=1))
    free = []
    for _ in range(k_free):  # kmeans++: sorteio ∝ peso * distância² ao centroide mais próximo
        p = w * np.where(np.isinf(d2), 1.0, d2)
        total = p.sum()
        if total <= 0.0:
            break
        pick = x[rng.choice(len(x), p=p / total)]
        free.append(pick)
        d2 = np.minimum(d2, ((x - pick) ** 2).sum(axis=1))

    s = len(fixed)
    centers = np.vstack([fixed, np.array(free).reshape(-1, 3)])
    for _ in range(MAX_ITER):
        assign, d2min = _nearest(x, centers)
        mass = np.bincount(assign, weights=w, minlength=len(centers))
        moved = centers.copy()
        for ch in range(3):
            total = np.bincount(assign, weights=w * x[:, ch], minlength=len(centers))
            ok = mass > 0
            ok[:s] = False
            moved[ok, ch] = total[ok] / mass[ok]
        for j in np.flatnonzero(mass[s:] <= 0) + s:  # vazio: recomeça no ponto pior ajustado
            worst = int((w * d2min).argmax())
            moved[j] = x[worst]
            d2min[worst] = 0.0
        done = np.allclose(moved, centers, atol=CONVERGENCE_DE)
        centers = moved
        if done:
            break
    _, d2min = _nearest(x, centers)
    return centers[s:], float((w * d2min).sum())


def _collect_samples(families: dict, weights: dict | None, seed: int):
    """Cores únicas (U, 3) uint8 com peso total (U,) em que cada família pesa igual (ou `weights`)."""
    weights = weights or {}
    subsample = np.random.default_rng(seed)
    all_colors, all_weights, used_weights, pixel_counts = [], [], {}, {}
    for name, arrays in families.items():
        parts = [np.asarray(a).reshape(-1, 3) for a in arrays]
        if not parts or sum(len(a) for a in parts) == 0:
            continue
        pixels = np.concatenate(parts)
        pixel_counts[name] = len(pixels)
        if len(pixels) > MAX_FAMILY_PIXELS:
            pixels = pixels[subsample.choice(len(pixels), size=MAX_FAMILY_PIXELS, replace=False)]
        weight = float(weights.get(name, 1.0))
        if weight < 0:
            raise ValueError(f"peso negativo na família {name!r}: {weight}")
        colors, _, counts = _unique_colors(normalize_outline(pixels))
        all_colors.append(colors)
        all_weights.append(weight * counts / counts.sum())
        used_weights[name] = weight

    if not all_colors or sum(used_weights.values()) <= 0:
        raise ValueError("build_palette: nenhuma amostra com peso positivo nas famílias")
    merged, inverse, _ = _unique_colors(np.concatenate(all_colors))
    merged_w = np.bincount(inverse, weights=np.concatenate(all_weights), minlength=len(merged))
    return merged, merged_w, used_weights, pixel_counts


def build_palette(
    families: dict[str, list[np.ndarray]],
    *,
    n: int = 64,
    system: dict[str, str] = SYSTEM_TOKENS,
    weights: dict[str, float] | None = None,
    seed: int = 0,
    restarts: int = 3,
    name: str = "blindtuner_v1",
) -> Palette:
    """Paleta de `n` cores: `system` primeiro (exatos), depois as livres por k-means em Lab.

    `families`: arrays (..., 3) uint8 só de pixels de primeiro plano. Cada família pesa
    igual (ou `weights[família]`) qualquer que seja sua contagem de pixels. Pixels com
    `L* < 5` viram `#1A120C` antes do agrupamento. Reinício de menor SSE vence; as livres
    saem ordenadas por (L*, a*, b*). Com poucas cores distintas a paleta encolhe, sem
    repetir cores, e `derivation["note"]` diz por quê.
    """
    n_free = n - len(system)
    if n_free < 0:
        raise ValueError(f"n={n} é menor que os {len(system)} slots de sistema")
    if restarts < 1:
        raise ValueError("restarts deve ser >= 1")
    sys_rgb = np.array([hex_to_rgb(h) for h in system.values()], dtype=np.uint8).reshape(-1, 3)

    uniq, w, used_weights, pixel_counts = _collect_samples(families, weights, seed)
    sse = None
    if len(uniq) <= n_free:
        free_rgb = uniq  # nada a agrupar: cada cor distinta é um centroide
    else:
        x = srgb_to_lab(uniq)
        fixed = srgb_to_lab(sys_rgb)
        rng = np.random.default_rng(seed)
        best = None
        for _ in range(restarts):
            centers, cost = _kmeans_free(x, w, fixed, n_free, rng)
            if best is None or cost < best[1]:
                best = (centers, cost)
        free_rgb, sse = lab_to_srgb(best[0]), best[1]

    seen = {tuple(int(v) for v in c) for c in sys_rgb}
    free = []
    for c in free_rgb:
        key = tuple(int(v) for v in c)
        if key not in seen:
            seen.add(key)
            free.append(key)
    free_arr = np.array(free, dtype=np.uint8).reshape(-1, 3)
    lab = np.round(srgb_to_lab(free_arr), 6)
    free_arr = free_arr[np.lexsort((lab[:, 2], lab[:, 1], lab[:, 0]))]

    colors = tuple(system.values()) + tuple(rgb_to_hex(c) for c in free_arr)
    derivation = {
        "method": "kmeans++ ponderado em CIE L*a*b* (D65), distancia dE76, slots de sistema fixos",
        "n_requested": n,
        "n_system": len(system),
        "n_free": len(free),
        "seed": seed,
        "restarts": restarts,
        "sse": None if sse is None else round(sse, 4),
        "outline_lstar": OUTLINE_LSTAR,
        "family_weights": used_weights,
        "family_pixels": pixel_counts,
        "max_pixels_per_family": MAX_FAMILY_PIXELS,
    }
    if len(colors) < n:
        derivation["note"] = (
            f"paleta reduzida de {n} para {len(colors)} cores: sobraram so {len(free)} cores "
            f"livres distintas (amostras com poucas cores unicas ou iguais a slots de sistema)"
        )
    return Palette(name, 1, "draft", dict(system), colors, derivation)


def quantize_rgb(rgb: np.ndarray, p: Palette) -> np.ndarray:
    """Índices (H, W) uint8 da cor da paleta mais próxima em Lab (ΔE76); sem dithering."""
    rgb = np.asarray(rgb)
    if rgb.ndim != 3 or rgb.shape[2] != 3:
        raise ValueError(f"rgb deve ter forma (H, W, 3); recebido {rgb.shape}")
    if len(p.colors) > 256:
        raise ValueError(f"paleta com {len(p.colors)} cores não cabe em índices uint8")
    colors, inverse, _ = _unique_colors(rgb)
    nearest, _ = _nearest(srgb_to_lab(colors), srgb_to_lab(p.rgb()))
    return nearest.astype(np.uint8)[inverse].reshape(rgb.shape[:2])


def apply_palette(idx: np.ndarray, p: Palette) -> np.ndarray:
    """(H, W) de índices -> (H, W, 3) uint8 com as cores da paleta."""
    return p.rgb()[np.asarray(idx)]
