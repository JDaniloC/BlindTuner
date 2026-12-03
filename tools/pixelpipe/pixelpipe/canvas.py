"""Quadro do sprite: pivô nos sapatos e colocação no quadro 64x64. Pontos em (x, y) = (coluna, linha)."""

import numpy as np

FRAME = (64, 64)  # (altura, largura)
FRAME_PIVOT = (32, 60)  # (x, y) do pivô dentro do quadro
SHOE_BAND_ROWS = 3  # altura da faixa de sapatos medida a partir da linha mais baixa


def shoe_pivot(idx: np.ndarray, alpha: np.ndarray, cane_mask: np.ndarray) -> tuple[int, int]:
    """Pivô `(x, y)` do sprite: o corpo sem a bengala (`cane_mask`, nas coordenadas de `idx`).

    `y` é a linha mais baixa do corpo (o contorno da sola dos sapatos); `x` é o ponto médio das
    extremidades da faixa de `SHOE_BAND_ROWS` linhas que termina nela, para cobrir os dois pés
    mesmo se a sola de um estiver uma linha acima.
    """
    body = np.asarray(alpha, dtype=bool) & ~np.asarray(cane_mask, dtype=bool)
    rows = np.flatnonzero(body.any(axis=1))
    if rows.size == 0:
        raise ValueError("corpo vazio: nao ha pixel opaco fora da bengala")
    bottom = int(rows[-1])
    cols = np.flatnonzero(body[max(0, bottom - SHOE_BAND_ROWS + 1) : bottom + 1].any(axis=0))
    return (int(cols[0]) + int(cols[-1])) // 2, bottom


def place_in_frame(
    idx: np.ndarray,
    alpha: np.ndarray,
    pivot: tuple[int, int],
    *,
    frame: tuple[int, int] = FRAME,
    frame_pivot: tuple[int, int] = FRAME_PIVOT,
) -> tuple[np.ndarray, np.ndarray]:
    """Cola o sprite no quadro `frame` (altura, largura) de modo que `pivot` caia em `frame_pivot`.

    Só os pixels opacos contam: margem transparente pode sair do quadro. Se algum pixel opaco
    ficaria fora, `ValueError("sprite nao cabe no quadro")`. O índice sob alfa=0 é 0.
    """
    idx = np.asarray(idx, dtype=np.uint8)
    alpha = np.asarray(alpha, dtype=bool)
    frame_h, frame_w = frame
    out_idx = np.zeros(frame, dtype=np.uint8)
    out_alpha = np.zeros(frame, dtype=bool)
    rows, cols = np.nonzero(alpha)
    if rows.size == 0:
        return out_idx, out_alpha
    dx, dy = frame_pivot[0] - pivot[0], frame_pivot[1] - pivot[1]
    new_rows, new_cols = rows + dy, cols + dx
    if new_rows.min() < 0 or new_rows.max() >= frame_h or new_cols.min() < 0 or new_cols.max() >= frame_w:
        raise ValueError("sprite nao cabe no quadro")
    out_idx[new_rows, new_cols] = idx[rows, cols]
    out_alpha[new_rows, new_cols] = True
    return out_idx, out_alpha
