"""Piso do quarto: malha isométrica (30 graus verdadeiros) das cenas de vídeo e ladrilhos 64x32.

Coordenadas nativas = as do array snapado (um pixel por bloco da IA); o centro do pixel `(x, y)`
fica em `(x, y)`. A malha é calibrada uma vez por câmera (`fit_lattice`) e reaproveitada nas
outras imagens da mesma câmera (mesma fase), sem refitar.
"""

from dataclasses import dataclass

import numpy as np
from scipy import ndimage as ndi

from pixelpipe.errors import GradeNaoDetectada

TILE_W, TILE_H = 64, 32
LUMA = np.array([0.299, 0.587, 0.114])  # Rec.601

SILHOUETTE_TOL = 10  # soma |dRGB| do fundo (mediana da borda) acima da qual o pixel é "laje"
BORDER = 4  # largura da borda (px) que mede o fundo
GROOVE_RATIO = 0.55  # fresta: luma < 55% do máximo local ...
GROOVE_MAX_LUMA = 60  # ... e abaixo disto em valor absoluto
GROOVE_SIGMA = 1.5  # borrão gaussiano da máscara de frestas (px): o custo desce até o CENTRO da fresta
GROOVE_PEAK = 0.818  # resposta do borrão no centro de uma fresta reta de 4 px (erf(2 / (sigma * sqrt 2)))
LINE_SAMPLES = 60  # pontos por linha interna da malha
MIN_POINTS = 20  # menos pontos úteis que isto: custo máximo
NO_FIT_COST = 9.0
PITCH_WEIGHT = 0.004  # a priori fraco no passo (por px^2 de desvio): só desempata onde as frestas não decidem
COARSE_STEP = 2.0
REFINE_STEPS = (1.0, 0.5, 0.25)
REFINE_ROUNDS = 4  # voltas por passo (cada uma só continua se melhorou)


@dataclass(frozen=True)
class Lattice:
    """Malha `n x n` de ladrilhos: `top` = vértice de cima; `u` (linha) e `v` (coluna) = passo de um ladrilho."""

    top: tuple[float, float]
    u: tuple[float, float]
    v: tuple[float, float]
    n: int

    def center(self, row: int, col: int) -> tuple[float, float]:
        """Centro do ladrilho `(row, col)`; `row` anda ao longo de `u` (para a direita), `col` ao longo de `v`."""
        return (
            self.top[0] + (row + 0.5) * self.u[0] + (col + 0.5) * self.v[0],
            self.top[1] + (row + 0.5) * self.u[1] + (col + 0.5) * self.v[1],
        )


def diamond_mask() -> np.ndarray:
    """Losango 64x32 de exatamente 1024 px (= alfa de `floor_wood_oak_b.png`): `|dx| + |dy| <= 1` no centro do pixel."""
    oy, ox = np.mgrid[0:TILE_H, 0:TILE_W]
    return (np.abs((ox + 0.5 - TILE_W / 2) / (TILE_W / 2)) + np.abs((oy + 0.5 - TILE_H / 2) / (TILE_H / 2))) <= 1


def sample_tile(native: np.ndarray, lat: Lattice, row: int, col: int) -> tuple[np.ndarray, np.ndarray]:
    """Ladrilho `(row, col)` como RGB `(32, 64, 3)` por *nearest* sobre o losango de passo `|dx|+|dy| <= 1`.

    Devolve também a máscara: o losango, menos o que cai fora da imagem (então ela só soma 1024
    se o ladrilho cabe inteiro). Fora da máscara o RGB é 0.
    """
    cx, cy = lat.center(row, col)
    half_w = ((lat.u[0] - lat.v[0]) / 2, (lat.u[1] - lat.v[1]) / 2)  # de um vértice lateral ao centro
    half_h = ((lat.u[0] + lat.v[0]) / 2, (lat.u[1] + lat.v[1]) / 2)  # do vértice de cima ao centro
    oy, ox = np.mgrid[0:TILE_H, 0:TILE_W]
    dx, dy = (ox + 0.5 - TILE_W / 2) / (TILE_W / 2), (oy + 0.5 - TILE_H / 2) / (TILE_H / 2)
    sx = np.floor(cx + dx * half_w[0] + dy * half_h[0] + 0.5).astype(int)
    sy = np.floor(cy + dx * half_w[1] + dy * half_h[1] + 0.5).astype(int)
    height, width = native.shape[:2]
    mask = diamond_mask() & (sx >= 0) & (sx < width) & (sy >= 0) & (sy < height)
    rgb = np.zeros((TILE_H, TILE_W, 3), dtype=np.uint8)
    rgb[mask] = native[sy[mask], sx[mask]]
    return rgb, mask


def _silhouette(native: np.ndarray) -> np.ndarray:
    """Maior componente que difere do fundo (mediana da borda), com os buracos preenchidos: a laje com o que há nela."""
    a = native.astype(int)
    border = np.concatenate([a[:BORDER].reshape(-1, 3), a[-BORDER:].reshape(-1, 3), a[:, :BORDER].reshape(-1, 3), a[:, -BORDER:].reshape(-1, 3)])
    mask = np.abs(a - np.median(border, axis=0)).sum(axis=2) > SILHOUETTE_TOL
    labels, count = ndi.label(mask)
    if count == 0:
        return mask
    sizes = ndi.sum(mask, labels, range(1, count + 1))
    return ndi.binary_fill_holes(labels == (int(np.argmax(sizes)) + 1))


def _groove_cost(native: np.ndarray, slab: np.ndarray) -> np.ndarray:
    """Custo por pixel (0 no centro de uma fresta, 1 longe): fresta = pixel muito mais escuro que o máximo local, na laje."""
    luma = native.astype(float) @ LUMA
    local_max = ndi.maximum_filter(ndi.median_filter(luma, size=5), size=9)
    groove = ((luma / np.maximum(local_max, 1)) < GROOVE_RATIO) & slab & (luma < GROOVE_MAX_LUMA)
    if not groove.any():
        raise GradeNaoDetectada("nenhuma fresta escura entre ladrilhos na imagem", hint="a imagem tem o piso em grade visível?")
    return 1.0 - np.clip(ndi.gaussian_filter(groove.astype(float), GROOVE_SIGMA) / GROOVE_PEAK, 0.0, 1.0)


def _line_points(n: int) -> tuple[np.ndarray, np.ndarray]:
    """Coordenadas de malha `(a, b)` dos pontos sobre as linhas internas (as duas famílias)."""
    t = np.linspace(0.04, 0.96, LINE_SAMPLES) * n
    k = np.repeat(np.arange(1, n, dtype=float), LINE_SAMPLES)
    t = np.tile(t, n - 1)
    return np.concatenate([k, t]), np.concatenate([t, k])


def _costs(cost_map: np.ndarray, params: np.ndarray, n: int, pitch_prior: tuple[float, float]) -> np.ndarray:
    """Custo médio das linhas internas das malhas `(cx, cy, hw, hh)` (M, 4), mais o a priori fraco no passo."""
    a, b = _line_points(n)
    cx, cy, hw, hh = (params[:, i : i + 1] for i in range(4))
    x = np.floor(cx + (a - b) * hw / n + 0.5).astype(int)
    y = np.floor(cy - hh + (a + b) * hh / n + 0.5).astype(int)
    height, width = cost_map.shape
    ok = (y >= 0) & (y < height) & (x >= 0) & (x < width)
    d = cost_map[np.clip(y, 0, height - 1), np.clip(x, 0, width - 1)]
    count = ok.sum(axis=1)
    mean = np.where(count > MIN_POINTS, (d * ok).sum(axis=1) / np.maximum(count, 1), NO_FIT_COST)
    pitch = (2 * params[:, 2] / n - pitch_prior[0]) ** 2 + (2 * params[:, 3] / n - pitch_prior[1]) ** 2
    return mean + PITCH_WEIGHT * pitch


def _grid_around(center: np.ndarray, spans, step: float) -> np.ndarray:
    axes = [c + np.arange(-s, s + step / 2, step) for c, s in zip(center, spans)]
    return np.stack([g.ravel() for g in np.meshgrid(*axes, indexing="ij")], axis=1)


def fit_lattice(native: np.ndarray, *, n: int = 5, pitch_prior: tuple[float, float] = (64.5, 36.4)) -> Lattice:
    """Ajusta a malha `n x n` ao piso maximizando o encontro das linhas internas com as frestas (calibrar uma vez por câmera).

    A silhueta da laje dá o centro em x e a faixa de y do vértice esquerdo; `pitch_prior` (largura x
    altura do passo, px nativos) dá o tamanho. Busca grossa e refino em 0,25 px.
    """
    slab = _silhouette(native)
    cost_map = _groove_cost(native, slab)
    cols = np.flatnonzero(slab.any(axis=0))
    left_rows = np.flatnonzero(slab[:, cols[0] : cols[0] + 5].any(axis=1))
    cy_lo, cy_hi = float(left_rows[0]) - COARSE_STEP, float(left_rows[-1]) + COARSE_STEP
    start = np.array([(cols[0] + cols[-1]) / 2, (cy_lo + cy_hi) / 2, n * pitch_prior[0] / 2, n * pitch_prior[1] / 2])

    grid = _grid_around(start, (6, (cy_hi - cy_lo) / 2, 6, 4), COARSE_STEP)
    cost = _costs(cost_map, grid, n, pitch_prior)
    best, best_cost = grid[int(np.argmin(cost))], float(cost.min())
    for step in REFINE_STEPS:
        for _ in range(REFINE_ROUNDS):
            near = _grid_around(best, (2 * step,) * 4, step)
            cost = _costs(cost_map, near, n, pitch_prior)
            if cost.min() >= best_cost:
                break
            best, best_cost = near[int(np.argmin(cost))], float(cost.min())
    cx, cy, hw, hh = (float(v) for v in best)
    return Lattice(top=(cx, cy - hh), u=(hw / n, hh / n), v=(-hw / n, hh / n), n=n)
