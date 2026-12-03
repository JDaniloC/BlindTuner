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
RED_MIN_R = 60  # bengala já branca/vermelha: faixa e alça...
RED_MAX_RATIO = 0.45  # ...com verde e azul abaixo desta fração do vermelho
MIN_RED_PIXELS = 2  # vermelho na haste para tratá-la como já pintada
SKIN_MIN_LUMA = 85.0  # pele/punho: não escuro (a mão de costas fica em ~94)...
SKIN_MIN_WARMTH = 40.0  # ...e quente (R - B)
GRIP_MAX_FRACTION = 0.15  # o punho escuro vai no máximo esta fração da altura acima da haste
STRAP_RADIUS_FRACTION = 0.10  # a alça vermelha pende a no máximo esta fração da altura do topo do punho
TRAPPED_BG_TOL = 24  # por canal: bloco preso com a cor do fundo (nas folhas reais difere em até ~10)
TRAPPED_BG_REACH = 2  # blocos entre a bengala e o furo (o contorno da alça fica no meio)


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


def _red(rgb: np.ndarray) -> np.ndarray:
    """Vermelho de faixa/alça: verde e azul bem abaixo do vermelho (pele e marrom não passam)."""
    r, g, b = (np.asarray(rgb, dtype=np.float64)[..., i] for i in range(3))
    return (r > RED_MIN_R) & (g < RED_MAX_RATIO * r) & (b < RED_MAX_RATIO * r)


def _skin(rgb: np.ndarray) -> np.ndarray:
    """Quente e não escuro (pele, inclusive na sombra, e punho de camisa): é onde o punho da bengala termina."""
    rgb = np.asarray(rgb, dtype=np.float64)
    return (rgb @ _LUMA > SKIN_MIN_LUMA) & (rgb[..., 0] - rgb[..., 2] > SKIN_MIN_WARMTH) & ~_red(rgb)


def _line(shape: tuple[int, int], start: tuple[float, float], end: tuple[float, float]) -> np.ndarray:
    """Segmento de `start` a `end` (linha, coluna) com 3 blocos de largura."""
    length = math.hypot(end[0] - start[0], end[1] - start[1])
    s = np.linspace(0.0, 1.0, int(math.ceil(length * SAMPLES_PER_PX)) + 1)
    rows = np.clip(np.rint(start[0] + (end[0] - start[0]) * s).astype(np.int64), 0, shape[0] - 1)
    cols = np.clip(np.rint(start[1] + (end[1] - start[1]) * s).astype(np.int64), 0, shape[1] - 1)
    mask = np.zeros(shape, dtype=bool)
    mask[rows, cols] = True
    return ndi.binary_dilation(mask, structure=_BOX)


def _banded_shaft(rgb: np.ndarray, alpha: np.ndarray, top: int, height: int) -> np.ndarray | None:
    """Pixels claros e vermelhos de uma bengala que JÁ vem branca/vermelha; None se ela não é assim.

    Agrupa claro + vermelho da metade de baixo da figura (cabelo e gola ficam de fora), ligando
    vãos de até 2 blocos (a faixa bege entre duas vermelhas). A bengala é o grupo mais comprido na
    vertical que chega ao terço inferior; sem vermelho nele, é a bengala cinza de sempre.
    """
    rows = np.arange(alpha.shape[0])[:, None]
    half = alpha & (rows >= top + height // 2)
    red = half & _red(rgb)
    candidates = red | (half & _light_neutral(rgb))
    linked, _ = ndi.label(ndi.binary_dilation(candidates, structure=_BOX), structure=_BOX)
    labels = np.where(candidates, linked, 0)
    lower = top + math.ceil(height * LOWER_FRACTION)
    best, span = None, 0
    for i, box in enumerate(ndi.find_objects(labels), start=1):
        if box is not None and box[0].stop > lower and box[0].stop - box[0].start > span:
            best, span = labels == i, box[0].stop - box[0].start
    if best is None or int((best & red).sum()) < MIN_RED_PIXELS:
        return None
    return best


def _grip_top(rgb: np.ndarray, alpha: np.ndarray, axis: CaneAxis, max_steps: int) -> tuple[float, float]:
    """Sobe do topo da haste pelo prolongamento do eixo até a mão; sem mão à vista, fica no topo da haste."""
    (r0, c0), (r1, c1) = axis.hand, axis.tip
    length = math.hypot(r1 - r0, c1 - c0)
    if length == 0:
        return axis.hand
    skin = _skin(rgb)
    last = axis.hand
    for step in range(1, max_steps + 1):
        point = (r0 - (r1 - r0) / length * step, c0 - (c1 - c0) / length * step)
        r, c = int(round(point[0])), int(round(point[1]))
        if not (0 <= r < alpha.shape[0] and 0 <= c < alpha.shape[1]) or not alpha[r, c]:
            break
        if skin[r, c]:
            return last
        last = point
    return axis.hand


def _trapped_bg(rgb: np.ndarray, alpha: np.ndarray, cane: np.ndarray, bg) -> np.ndarray:
    """Furos com a cor do fundo `bg` que o recorte deixou na figura, junto da bengala (o miolo do laço da alça)."""
    like_bg = alpha & (np.abs(rgb.astype(np.int16) - np.asarray(bg, dtype=np.int16)).max(axis=-1) <= TRAPPED_BG_TOL)
    labels, _ = ndi.label(like_bg)
    near = ndi.binary_dilation(cane, structure=_BOX, iterations=TRAPPED_BG_REACH)
    return like_bg & np.isin(labels, np.unique(labels[near & like_bg]))


def find_cane(rgb: np.ndarray, alpha: np.ndarray, *, bg=None) -> tuple[np.ndarray, CaneAxis | None]:
    """Máscara a apagar do corpo e eixo a repintar; `(máscara vazia, None)` sem bengala.

    Bengala cinza: `isolate_cane_mask` e o eixo dela. Bengala já branca/vermelha: a máscara cobre a
    haste com as faixas, o punho escuro até a mão (onde o eixo passa a começar) e a alça vermelha
    perto da mão, para não sobrar pedaço da original ao lado da repintada. Com `bg` (cor do fundo),
    entra também o fundo preso junto da bengala, que senão vira uma cor estranha no sprite.
    """
    rgb = np.asarray(rgb)
    alpha = np.asarray(alpha, dtype=bool)
    rows = np.flatnonzero(alpha.any(axis=1))
    if rows.size:
        top, height = int(rows[0]), int(rows[-1] - rows[0] + 1)
        shaft = _banded_shaft(rgb, alpha, top, height)
    else:
        shaft = None
    if shaft is None:
        mask = isolate_cane_mask(rgb, alpha)
        return mask, (cane_axis(mask) if mask.any() else None)

    mask = ndi.binary_dilation(shaft, structure=_BOX) & alpha
    axis = cane_axis(mask)
    hand = _grip_top(rgb, alpha, axis, math.ceil(height * GRIP_MAX_FRACTION))
    grid_rows, grid_cols = np.indices(alpha.shape)
    near = np.hypot(grid_rows - hand[0], grid_cols - hand[1]) <= height * STRAP_RADIUS_FRACTION
    strap = ndi.binary_dilation(alpha & near & _red(rgb), structure=_BOX)
    mask |= (strap | _line(alpha.shape, hand, axis.hand)) & alpha & ~_skin(rgb)
    if bg is not None:
        mask |= _trapped_bg(rgb, alpha, mask, bg)
    return mask, CaneAxis(hand=hand, tip=axis.tip)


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


def keep_hand(
    before_idx: np.ndarray, before_alpha: np.ndarray, idx: np.ndarray, mask: np.ndarray, p: Palette
) -> tuple[np.ndarray, np.ndarray]:
    """A mão fica por cima do contorno da bengala: devolve a pele que `paint_cane` cobriu com contorno.

    `before_*` é o sprite antes da pintura; o miolo não muda. Devolve `(idx, máscara da bengala)`.
    """
    outline_i = p.colors.index(p.system["outline_espresso"])
    hand = mask & before_alpha & _skin(p.rgb()[before_idx]) & (idx == outline_i)
    out = idx.copy()
    out[hand] = before_idx[hand]
    return out, mask & ~hand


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
    along = np.maximum((core - np.array([r0, c0])) @ unit, 0.0)  # posição ao longo do eixo; o arredondamento não pode dar a volta para o vermelho
    red_len = max(1, band_period // 3)
    colors = np.where(np.mod(along, band_period) >= band_period - red_len, red_i, white_i)
    visible = (core[:, 0] >= 0) & (core[:, 0] < height) & (core[:, 1] >= 0) & (core[:, 1] < width)
    out_idx[core[visible, 0], core[visible, 1]] = colors[visible]
    out_alpha = np.asarray(alpha, dtype=bool) | mask
    return out_idx, out_alpha, mask
