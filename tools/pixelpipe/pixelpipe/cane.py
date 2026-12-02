"""A bengala como camada separada: isolar na imagem bruta, remover do corpo e repintar em 3 px.

Cores em RGB; coordenadas de eixo em (linha, coluna). `isolate_cane_mask`, `cane_axis` e
`remove_cane` trabalham na resolução do snap; quem chama escala o eixo para a saída antes de
`paint_cane`, que trabalha em índices de paleta na resolução do sprite final.
"""

import math
from dataclasses import dataclass

import numpy as np
from scipy import ndimage as ndi

from pixelpipe.palette import Palette

_BOX = np.ones((3, 3), dtype=bool)  # vizinhança-8
_CROSS = ndi.generate_binary_structure(2, 1)  # vizinhança-4
_LUMA = np.array([0.299, 0.587, 0.114])  # Rec.601

CORE_MIN_LUMA = 120.0  # miolo da bengala: claro...
CORE_MAX_SATURATION = 0.25  # ...e neutro
LOWER_FRACTION = 2 / 3  # a bengala só é procurada do 2/3 da altura da figura para baixo
SAMPLES_PER_PX = 4  # amostragem do traço do eixo ao rasterizar


@dataclass(frozen=True)
class CaneAxis:
    """Extremos do eixo da bengala em (linha, coluna): `hand` é o mais alto, `tip` o mais baixo."""

    hand: tuple[float, float]
    tip: tuple[float, float]


def _light_neutral(rgb: np.ndarray) -> np.ndarray:
    rgb = np.asarray(rgb, dtype=np.float64)
    peak = rgb.max(axis=-1)
    saturation = (peak - rgb.min(axis=-1)) / np.maximum(peak, 1.0)
    return (rgb @ _LUMA > CORE_MIN_LUMA) & (saturation < CORE_MAX_SATURATION)


def isolate_cane_mask(rgb: np.ndarray, alpha: np.ndarray) -> np.ndarray:
    """Máscara bool da bengala em `rgb` (H, W, 3) uint8 com `alpha` (H, W) bool.

    Miolo = pixel opaco claro (`lum > 120`) e neutro (`sat < 0,25`) no terço inferior da figura;
    a máscara final dilata 1 bloco (8-vizinhança) dentro do alfa para incluir o contorno.
    """
    alpha = np.asarray(alpha, dtype=bool)
    rows = np.flatnonzero(alpha.any(axis=1))
    if rows.size == 0:
        return np.zeros_like(alpha)
    top, bottom = int(rows[0]), int(rows[-1])
    first_row = top + math.ceil((bottom - top + 1) * LOWER_FRACTION)
    lower = np.arange(alpha.shape[0])[:, None] >= first_row
    core = alpha & lower & _light_neutral(rgb)
    return ndi.binary_dilation(core, structure=_BOX) & alpha


def cane_axis(mask: np.ndarray) -> CaneAxis:
    """Eixo da maior componente (8-conexa) de `mask`: extremos da projeção na direção principal (PCA)."""
    labels, count = ndi.label(np.asarray(mask, dtype=bool), structure=_BOX)
    if count == 0:
        raise ValueError("mascara da bengala vazia")
    main = labels == 1 + int(np.bincount(labels.ravel())[1:].argmax())
    points = np.argwhere(main).astype(np.float64)  # (n, 2) em (linha, coluna)
    center = points.mean(axis=0)
    centered = points - center
    direction = np.linalg.eigh(centered.T @ centered)[1][:, -1]
    along = centered @ direction
    ends = sorted(
        (tuple(float(v) for v in center + along.min() * direction), tuple(float(v) for v in center + along.max() * direction))
    )
    return CaneAxis(hand=ends[0], tip=ends[1])


def remove_cane(rgb: np.ndarray, alpha: np.ndarray, mask: np.ndarray) -> np.ndarray:
    """Cópia de `rgb` em que cada pixel de `mask` assume a cor do pixel opaco mais próximo fora dela.

    Pixels claros e neutros também não servem de fonte, para não deixar resíduo da bengala.
    O alfa não muda (a assinatura devolve só a cor).
    """
    rgb = np.asarray(rgb, dtype=np.uint8)
    mask = np.asarray(mask, dtype=bool)
    out = rgb.copy()
    if not mask.any():
        return out
    source = np.asarray(alpha, dtype=bool) & ~mask & ~_light_neutral(rgb)
    if not source.any():
        raise ValueError("nao ha pixel opaco fora da bengala para cobrir a mascara")
    rows, cols = ndi.distance_transform_edt(~source, return_distances=False, return_indices=True)
    out[mask] = rgb[rows[mask], cols[mask]]
    return out


def paint_cane(
    idx: np.ndarray,
    alpha: np.ndarray,
    axis: CaneAxis,
    p: Palette,
    *,
    band_period: int = 6,
) -> tuple[np.ndarray, np.ndarray, np.ndarray]:
    """Pinta a bengala sobre `idx` (H, W) uint8 e `alpha` (H, W) bool, com o eixo nas coordenadas deles.

    Traço de 3 px de largura: miolo de 1 px (`hud_cardstock`, com faixas de `cane_red` de
    `band_period // 3` px a cada `band_period` px ao longo do eixo) e contorno `outline_espresso`
    nos vizinhos-4 do miolo. Devolve `(idx, alfa, máscara dos pixels pintados)`, tudo nas
    coordenadas de saída; o que cai fora do array é descartado.
    """
    if band_period < 2:
        raise ValueError(f"band_period deve ser >= 2; recebido {band_period}")
    outline_i = p.colors.index(p.system["outline_espresso"])
    white_i = p.colors.index(p.system["hud_cardstock"])
    red_i = p.colors.index(p.system["cane_red"])

    height, width = idx.shape
    (r0, c0), (r1, c1) = axis.hand, axis.tip
    length = math.hypot(r1 - r0, c1 - c0)
    s = np.linspace(0.0, 1.0, int(math.ceil(length * SAMPLES_PER_PX)) + 1)
    rows = np.floor(r0 + (r1 - r0) * s + 0.5).astype(np.int64)
    cols = np.floor(c0 + (c1 - c0) * s + 0.5).astype(np.int64)
    core = np.unique(np.stack([rows, cols], axis=1), axis=0)

    # Canvas com 1 px de folga: o contorno de um miolo na borda ainda entra no array.
    canvas = np.zeros((height + 2, width + 2), dtype=bool)
    inside = (core[:, 0] >= -1) & (core[:, 0] <= height) & (core[:, 1] >= -1) & (core[:, 1] <= width)
    core = core[inside]
    canvas[core[:, 0] + 1, core[:, 1] + 1] = True
    painted = ndi.binary_dilation(canvas, structure=_CROSS)
    outline = (painted & ~canvas)[1:-1, 1:-1]
    mask = painted[1:-1, 1:-1]

    out_idx = np.array(idx, dtype=np.uint8, copy=True)
    out_idx[outline] = outline_i
    unit = np.array([r1 - r0, c1 - c0]) / length if length > 0 else np.zeros(2)
    along = (core - np.array([r0, c0])) @ unit  # posição do pixel do miolo ao longo do eixo
    red_len = max(1, band_period // 3)
    colors = np.where(np.mod(along, band_period) >= band_period - red_len, red_i, white_i)
    visible = (core[:, 0] >= 0) & (core[:, 0] < height) & (core[:, 1] >= 0) & (core[:, 1] < width)
    out_idx[core[visible, 0], core[visible, 1]] = colors[visible]
    out_alpha = np.asarray(alpha, dtype=bool) | mask
    return out_idx, out_alpha, mask
