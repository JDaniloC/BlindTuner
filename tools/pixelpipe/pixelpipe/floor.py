"""Piso do quarto: malha isométrica (30 graus verdadeiros) das cenas de vídeo e ladrilhos 64x32.

Coordenadas nativas = as do array snapado (um pixel por bloco da IA); o centro do pixel `(x, y)`
fica em `(x, y)`. A malha é calibrada uma vez por câmera (`fit_lattice`) e reaproveitada nas
outras imagens da mesma câmera (mesma fase), sem refitar.
"""

from dataclasses import dataclass

import numpy as np
from scipy import ndimage as ndi

from pixelpipe.color import hex_to_rgb
from pixelpipe.errors import AtlasVazio, GradeNaoDetectada
from pixelpipe.palette import Palette, quantize_rgb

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

LIGHT_TARGETS = {"dark": 72, "mid": 92, "light": 112}  # luma Rec.601 (0-255) mediana de cada classe de luz
AMBER_MIN = (215, 165, 80)  # marcador de passo: R > 215, 165 < G < 225, 80 < B < 165 e bem mais claro que o entorno
AMBER_MAX = (255, 225, 165)
AMBER_CONTRAST = 22  # luma acima da mediana 9x9 (o piso é mais escuro que o marcador)
X_CONTRAST = 7  # o `×` é mais escuro que a mediana 7x7 em ao menos isto ...
X_ZONE = ((32, 16), (10, 6))  # ... e só na elipse central (centro, raios) do ladrilho
BORDER_RING = 2  # largura (px) do anel herdado da IA que `discard_border` troca
GAIN_RANGE = (0.5, 2.0)  # o plano de luz nunca amplia ou reduz um ponto além disto
QA_DELTA = 35  # |(R-B) - mediana| acima disto é cor estranha (móvel, personagem) ...
QA_MIN_PIXELS = 10  # ... em tantos pixels ou mais reprova o ladrilho
QA_ERODE = 2  # o anel de 2 px (caixa 3x3) do losango não conta: ali ficam o contorno e a fresta, que não são piso
DEDUPE_MAE = 4.0
ATLAS_COLS = 8
_CROSS = np.array([[0, 1, 0], [1, 1, 1], [0, 1, 0]], dtype=bool)
_BOX = np.ones((3, 3), dtype=bool)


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


# --- limpeza, luz, QA e atlas -------------------------------------------------------------


def _luma(rgb: np.ndarray) -> np.ndarray:
    return np.asarray(rgb, dtype=float) @ LUMA


def _nearest_valid(rgb: np.ndarray, valid: np.ndarray) -> np.ndarray:
    """Cada pixel recebe a cor do pixel válido mais próximo (os válidos ficam como estão)."""
    iy, ix = ndi.distance_transform_edt(~valid, return_distances=False, return_indices=True)
    return rgb[iy, ix]


def _check_tile(rgb: np.ndarray, mask: np.ndarray) -> None:
    if rgb.shape != (TILE_H, TILE_W, 3) or mask.shape != (TILE_H, TILE_W):
        raise ValueError(f"ladrilho deve ser {(TILE_H, TILE_W, 3)} com máscara {(TILE_H, TILE_W)}; recebido {rgb.shape} / {mask.shape}")
    if not mask.any():
        raise ValueError("máscara do ladrilho vazia")


def discard_border(rgb: np.ndarray, mask: np.ndarray) -> np.ndarray:
    """Descarta o contorno herdado da IA: o anel de 2 px do losango recebe a cor do miolo mais próximo.

    A fresta entre ladrilhos (escura, às vezes com um fio claro na quina) cai nesse anel; o contorno de 1 px
    é redesenhado depois e o anel não contamina a luz nem as cores.
    """
    rgb = np.asarray(rgb, dtype=np.uint8)
    _check_tile(rgb, mask)
    interior = ndi.binary_erosion(mask, structure=_CROSS, iterations=BORDER_RING, border_value=0)
    if not interior.any():
        return rgb.copy()
    filled = _nearest_valid(rgb, interior)
    out = rgb.copy()
    out[mask & ~interior] = filled[mask & ~interior]
    return out


def inpaint_overlays(rgb: np.ndarray, mask: np.ndarray) -> np.ndarray:
    """Apaga marcador âmbar (≈5x3), seta (≈6x4) e `×` (≈7x7) preenchendo com o vizinho não mascarado mais próximo.

    Só pinta com cores que o próprio ladrilho já tem. O marcador é âmbar bem mais claro que o entorno; o `×` é
    mais escuro que a mediana local, só na elipse central. Ladrilho sem nada disso volta idêntico.
    """
    rgb = np.asarray(rgb, dtype=np.uint8)
    _check_tile(rgb, mask)
    bg = _nearest_valid(rgb, mask)  # fora do losango o zero não entra nas medianas
    luma = _luma(bg)
    r, g, b = (bg[..., k].astype(int) for k in range(3))
    amber = (
        (r > AMBER_MIN[0]) & (g > AMBER_MIN[1]) & (g < AMBER_MAX[1]) & (b > AMBER_MIN[2]) & (b < AMBER_MAX[2])
        & (luma - ndi.median_filter(luma, size=9) > AMBER_CONTRAST)
    )  # fmt: skip
    oy, ox = np.mgrid[0:TILE_H, 0:TILE_W]
    (cx, cy), (rx, ry) = X_ZONE
    zone = ((ox - cx) / rx) ** 2 + ((oy - cy) / ry) ** 2 <= 1
    cross = (luma < ndi.median_filter(luma, size=7) - X_CONTRAST) & zone
    marks = (ndi.binary_dilation(amber) | (ndi.binary_dilation(cross) & zone)) & mask
    if not marks.any() or not (mask & ~marks).any():
        return rgb.copy()
    filled = _nearest_valid(rgb, mask & ~marks)
    out = rgb.copy()
    out[marks] = filled[marks]
    return out


def flatten_light(rgb: np.ndarray, mask: np.ndarray) -> np.ndarray:
    """Tira o gradiente de luz assada: ajusta um plano à luma do ladrilho e divide por ele (mantém a luma média)."""
    rgb = np.asarray(rgb, dtype=np.uint8)
    _check_tile(rgb, mask)
    oy, ox = np.mgrid[0:TILE_H, 0:TILE_W]
    luma = _luma(rgb)
    design = np.c_[ox[mask], oy[mask], np.ones(int(mask.sum()))]
    coef = np.linalg.lstsq(design, luma[mask], rcond=None)[0]
    plane = coef[0] * ox + coef[1] * oy + coef[2]
    gain = np.clip(luma[mask].mean() / np.maximum(plane, 1.0), *GAIN_RANGE)
    out = np.zeros_like(rgb)
    out[mask] = np.clip(np.rint(rgb[mask].astype(float) * gain[mask][:, None]), 0, 255).astype(np.uint8)
    return out


def classify_light(rgb: np.ndarray, mask: np.ndarray) -> str:
    """`dark`, `mid` ou `light`: a classe de alvo (72/92/112) mais próxima da luma mediana do losango."""
    rgb = np.asarray(rgb, dtype=np.uint8)
    _check_tile(rgb, mask)
    median = float(np.median(_luma(rgb)[mask]))
    return min(LIGHT_TARGETS, key=lambda c: abs(LIGHT_TARGETS[c] - median))


def normalize_light(rgb: np.ndarray, mask: np.ndarray) -> np.ndarray:
    """Escala o ladrilho para a luma mediana do alvo da sua classe (72/92/112)."""
    rgb = np.asarray(rgb, dtype=np.uint8)
    cls = classify_light(rgb, mask)
    gain = LIGHT_TARGETS[cls] / max(float(np.median(_luma(rgb)[mask])), 1.0)
    out = np.zeros_like(rgb)
    out[mask] = np.clip(np.rint(rgb[mask].astype(float) * gain), 0, 255).astype(np.uint8)
    return out


def is_anomalous(rgb: np.ndarray, mask: np.ndarray) -> bool:
    """True se `|(R-B) - mediana| > 35` em >= 10 px do miolo (losango menos 2 px de borda): cor de móvel ou personagem."""
    rgb = np.asarray(rgb, dtype=np.uint8)
    _check_tile(rgb, mask)
    inner = ndi.binary_erosion(mask, structure=_BOX, iterations=QA_ERODE, border_value=0)
    if not inner.any():
        return False
    diff = rgb[..., 0].astype(int) - rgb[..., 2].astype(int)
    return int((np.abs(diff - np.median(diff[inner])) > QA_DELTA)[inner].sum()) >= QA_MIN_PIXELS


def draw_outline(rgb: np.ndarray, mask: np.ndarray, outline: tuple[int, int, int]) -> np.ndarray:
    """Contorno de 1 px na borda do losango (4-vizinhança); o desenhado pela IA é descartado."""
    out = np.array(rgb, dtype=np.uint8)
    out[mask & ~ndi.binary_erosion(mask, structure=_CROSS, border_value=0)] = outline
    return out


def quantize_tile(rgb: np.ndarray, mask: np.ndarray, pal: Palette) -> np.ndarray:
    """Ladrilho RGB só com cores da paleta (sem dithering, fora do losango zero) e contorno `outline_espresso` redesenhado."""
    rgb = np.asarray(rgb, dtype=np.uint8)
    _check_tile(rgb, mask)
    out = np.zeros_like(rgb)
    out[mask] = pal.rgb()[quantize_rgb(rgb, pal)][mask]
    return draw_outline(out, mask, hex_to_rgb(pal.system["outline_espresso"]))


def dedupe(tiles: list[np.ndarray], mae_min: float = DEDUPE_MAE) -> list[int]:
    """Índices a manter: um ladrilho que difere (MAE) menos que `mae_min` de um já mantido é duplicado.

    Ladrilhos RGBA comparam só o que é opaco nos dois; RGB, todos os pixels (o chamador zera o que está fora).
    """
    keep: list[int] = []
    for i, tile in enumerate(tiles):
        tile = np.asarray(tile)
        for j in keep:
            other = np.asarray(tiles[j])
            both = np.ones(tile.shape[:2], dtype=bool)
            if tile.shape[2] == 4 and other.shape[2] == 4:
                both = (tile[..., 3] > 0) & (other[..., 3] > 0)
            if not both.any():
                continue
            mae = float(np.abs(tile[..., :3].astype(int) - other[..., :3].astype(int))[both].mean())
            if mae < mae_min:
                break
        else:
            keep.append(i)
    return keep


def pack_atlas(tiles: list[np.ndarray], masks: list[np.ndarray], cols: int = ATLAS_COLS) -> tuple[np.ndarray, list[dict]]:
    """Atlas RGBA de `cols` colunas x N linhas de 64x32 (alfa 0/255 pela máscara) e o índice `{col, row}` de cada ladrilho."""
    if not tiles:
        raise AtlasVazio("nenhum ladrilho para empacotar no atlas", hint="revise as listas clean/inpaint das fontes de piso")
    if len(tiles) != len(masks):
        raise ValueError(f"{len(tiles)} ladrilhos para {len(masks)} máscaras")
    rows = -(-len(tiles) // cols)
    atlas = np.zeros((rows * TILE_H, cols * TILE_W, 4), dtype=np.uint8)
    index = []
    for k, (tile, mask) in enumerate(zip(tiles, masks)):
        row, col = divmod(k, cols)
        cell = atlas[row * TILE_H : (row + 1) * TILE_H, col * TILE_W : (col + 1) * TILE_W]
        cell[mask, :3] = np.asarray(tile)[..., :3][mask]
        cell[mask, 3] = 255
        index.append({"col": col, "row": row})
    return atlas, index
