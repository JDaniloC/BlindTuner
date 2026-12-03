"""Fundo -> alfa: cor-chave medida na borda e flood-fill de borda (nunca key global).

O fundo é sempre MEDIDO (mediana da borda), nunca assumido: a cor pedida ao agente (magenta)
chega do render com desvio de matiz/JPEG. A tolerância é euclidiana em RGB.
"""

import math
from dataclasses import dataclass

import numpy as np
from scipy import ndimage as ndi

from pixelpipe.errors import FundoNaoPlano, Warn
from pixelpipe.grid import GridResult

MIN_TOL = 8.0  # tolerância mínima (distância RGB)
TOL_SIGMAS = 6.0  # tol = max(MIN_TOL, TOL_SIGMAS * sigma)
ISLAND_DIST = 4.0  # ilha fechada = região a até 4 da cor do fundo
MAX_SIGMA = 6.0  # acima disso o fundo não é plano
MIN_BORDER_FRACTION = 0.5  # fração da borda que deve cair dentro da tolerância
HOLE_WARN_FRACTION = 0.0025  # >= 0,25% dos pixels "tipo fundo" presos na figura
FRAME_BAND_PX = 8  # moldura fina que o gerador/upscaler deixa nas bordas externas
_MAD_TO_SIGMA = 1.4826


@dataclass(frozen=True)
class BgModel:
    color: tuple[int, int, int]  # mediana da borda
    sigma: float  # desvio robusto (MAD) por canal, médio
    border_fraction: float  # fração da borda a até `tol` da cor


@dataclass(frozen=True)
class KeyoutResult:
    alpha: np.ndarray  # bool (H, W): True = figura
    warnings: tuple[Warn, ...]


def _as_rgb(rgb: np.ndarray) -> np.ndarray:
    rgb = np.asarray(rgb)
    if rgb.ndim != 3 or rgb.shape[2] != 3:
        raise ValueError(f"rgb deve ter forma (H, W, 3); recebido {rgb.shape}")
    return rgb


def _border(rgb: np.ndarray) -> np.ndarray:
    """(N, 3) pixels da moldura externa, de largura ~2% do lado menor (mínimo 1 px)."""
    h, w = rgb.shape[:2]
    b = max(1, min(h, w) // 50)
    b = min(b, (min(h, w) + 1) // 2)
    mask = np.zeros((h, w), dtype=bool)
    mask[:b] = mask[-b:] = True
    mask[:, :b] = mask[:, -b:] = True
    return rgb[mask]


def _sq_dist(rgb: np.ndarray, color) -> np.ndarray:
    """Distância euclidiana ao quadrado em RGB até `color` (int32, sem sqrt)."""
    d = rgb.astype(np.int32) - np.asarray(color, dtype=np.int32)
    return np.einsum("...c,...c->...", d, d)


def _tol(sigma: float) -> float:
    return max(MIN_TOL, TOL_SIGMAS * sigma)


def estimate_bg(rgb: np.ndarray) -> BgModel:
    """Mede o fundo na borda: cor = mediana por canal, sigma = MAD robusto (média dos canais).

    Levanta `FundoNaoPlano` se sigma > 6 (vinheta, textura) ou se menos de 50% da borda
    ficar dentro da tolerância da cor medida.
    """
    border = _border(_as_rgb(rgb))
    med = np.median(border, axis=0)
    mad = np.median(np.abs(border.astype(np.float64) - med), axis=0)
    sigma = float(_MAD_TO_SIGMA * mad.mean())
    color = tuple(int(round(c)) for c in med)
    fraction = float((_sq_dist(border, color) <= _tol(sigma) ** 2).mean())

    if sigma > MAX_SIGMA or fraction < MIN_BORDER_FRACTION:
        raise FundoNaoPlano(
            f"o fundo da borda não é plano (sigma robusto {sigma:.1f}, "
            f"{fraction:.0%} da borda perto da cor {color})",
            hint="peça fundo chapado de uma cor só, sem vinheta, sombra ou textura",
            sigma=sigma,
            border_fraction=fraction,
            color=color,
        )
    return BgModel(color=color, sigma=sigma, border_fraction=fraction)


def keyout(
    rgb: np.ndarray,
    bg: BgModel,
    *,
    grid: GridResult | None = None,
    min_island_px: int = 200,
) -> KeyoutResult:
    """Alfa booleano por flood-fill de borda; ilhas fechadas grandes também viram fundo.

    `rgb` é a imagem cheia (sem `grid`: `min_island_px` conta pixels) ou o array snapado
    (com `grid`: `min_island_px` vira `ceil(min_island_px / (bx*by))` blocos). Só entra no
    fundo o que a 4-conectividade liga à borda: pixels escuros dentro da figura ficam.
    """
    rgb = _as_rgb(rgb)
    tol = _tol(bg.sigma)
    sq = _sq_dist(rgb, bg.color)
    like_bg = sq <= tol * tol

    labels, count = ndi.label(like_bg)  # estrutura padrão: 4-conectividade
    touches_border = np.zeros(count + 1, dtype=bool)
    for edge in (labels[0], labels[-1], labels[:, 0], labels[:, -1]):
        touches_border[edge] = True
    touches_border[0] = False
    figure = ~touches_border[labels]

    min_area = math.ceil(min_island_px / (grid.bx * grid.by)) if grid is not None else int(min_island_px)
    islands, n_islands = ndi.label(figure & (sq <= ISLAND_DIST * ISLAND_DIST))
    if n_islands:
        too_big = np.bincount(islands.ravel(), minlength=n_islands + 1) >= min_area
        too_big[0] = False
        figure &= ~too_big[islands]

    warnings: list[Warn] = []
    trapped = int((like_bg & figure).sum())
    total = int(like_bg.sum())
    if total and trapped / total >= HOLE_WARN_FRACTION:
        warnings.append(
            Warn(
                "FIGURA_FURADA",
                f"{trapped} px com cor de fundo ({trapped / total:.2%} dos pixels tipo fundo) "
                f"ficaram presos dentro da figura; confira buracos entre partes do corpo",
            )
        )
    return KeyoutResult(alpha=figure, warnings=tuple(warnings))


def drop_edge_frame(alpha: np.ndarray) -> np.ndarray:
    """`alpha` sem os componentes (8-conexos) que cabem inteiros na faixa de `FRAME_BAND_PX` da borda.

    São a moldura fina do gerador, não um sujeito. Uma figura cortada entra muito além da faixa,
    então continua inteira na máscara e segue reprovada por tocar a borda.
    """
    labels, count = ndi.label(alpha, structure=np.ones((3, 3), dtype=bool))
    if count == 0:
        return alpha
    reaches_inside = np.zeros(count + 1, dtype=bool)
    reaches_inside[np.unique(labels[FRAME_BAND_PX:-FRAME_BAND_PX, FRAME_BAND_PX:-FRAME_BAND_PX])] = True
    reaches_inside[0] = False
    return reaches_inside[labels]
