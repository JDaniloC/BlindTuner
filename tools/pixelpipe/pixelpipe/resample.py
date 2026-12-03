"""Reamostragem de sprite indexado: moda de bloco ponderada por área, com prioridade de contorno.

Nunca há média de cores: cada célula de saída escolhe um índice que já existe na entrada.
"""

import numpy as np

EPS = 1e-9  # tolerância de ponto flutuante nas comparações de fração


def _overlap_weights(n_src: int, n_out: int) -> np.ndarray:
    """(n_out, n_src): fração de cada célula de saída coberta por cada pixel de origem."""
    step = n_src / n_out
    edges = np.arange(n_out + 1, dtype=np.float64) * step
    lo = np.maximum(edges[:-1, None], np.arange(n_src, dtype=np.float64)[None, :])
    hi = np.minimum(edges[1:, None], np.arange(1, n_src + 1, dtype=np.float64)[None, :])
    weights = np.clip(hi - lo, 0.0, None)
    return weights / weights.sum(axis=1, keepdims=True)


def block_mode_resample(
    idx: np.ndarray,
    alpha: np.ndarray,
    scale: float,
    *,
    outline_idx: int,
    outline_priority: float = 0.55,
    cover_threshold: float = 0.5,
) -> tuple[np.ndarray, np.ndarray]:
    """Reamostra `idx` (H, W) uint8 e `alpha` (H, W) bool para `round(H*scale) x round(W*scale)`.

    Cada célula de saída cobre uma janela fracionária da entrada; os votos são a área de
    sobreposição de cada pixel opaco (o índice sob alfa=0 não vota). O índice vencedor é a
    moda por área, exceto que `outline_idx` vence quando sua fração na célula é pelo menos
    `outline_priority` vezes a da moda das demais cores: um contorno de 1 px não some só por
    cair a 2/3 da escala. O alfa é binário: célula opaca quando a cobertura é
    `>= cover_threshold` (use um limiar menor, por exemplo 0,3, para peças finas como a
    bengala). O índice das células transparentes é `outline_idx` (irrelevante sob alfa=0).
    """
    idx = np.asarray(idx)
    alpha = np.asarray(alpha, dtype=bool)
    if idx.ndim != 2 or idx.shape != alpha.shape:
        raise ValueError(f"idx e alpha devem ser (H, W) de mesma forma; recebido {idx.shape} e {alpha.shape}")
    if not scale > 0:
        raise ValueError(f"scale deve ser positiva; recebido {scale}")
    if not 0 < outline_priority <= 1:
        raise ValueError(f"outline_priority deve estar em (0, 1]; recebido {outline_priority}")
    height, width = idx.shape
    out_h, out_w = round(height * scale), round(width * scale)
    if out_h < 1 or out_w < 1:
        raise ValueError(f"escala {scale} reduz {height}x{width} a uma imagem vazia ({out_h}x{out_w})")

    wy = _overlap_weights(height, out_h)
    wx = _overlap_weights(width, out_w).T

    def share(mask: np.ndarray) -> np.ndarray:
        """Fração de cada célula de saída coberta por `mask` (arredondada: empates reais são empates)."""
        return np.round(wy @ mask.astype(np.float64) @ wx, 9)

    coverage = share(alpha)
    outline_frac = np.zeros((out_h, out_w))
    best_frac = np.zeros((out_h, out_w))
    best_idx = np.full((out_h, out_w), outline_idx, dtype=np.uint8)
    for k in np.unique(idx[alpha]):  # crescente: no empate vence o menor índice
        frac = share(alpha & (idx == k))
        if k == outline_idx:
            outline_frac = frac
            continue
        better = frac > best_frac
        best_frac[better] = frac[better]
        best_idx[better] = k

    outline_wins = (outline_frac > 0) & (outline_frac + EPS >= outline_priority * best_frac)
    out_alpha = coverage + EPS >= cover_threshold
    out_idx = np.where(outline_wins, np.uint8(outline_idx), best_idx)
    out_idx = np.where(out_alpha, out_idx, np.uint8(outline_idx)).astype(np.uint8)
    return out_idx, out_alpha
