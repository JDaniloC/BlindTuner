"""Snap: uma cor por bloco da grade, pela moda por densidade do miolo do bloco."""

import numpy as np

from pixelpipe.grid import GridResult, block_lattice

K_COARSE = 6  # amostras por eixo no miolo, grade grossa
K_FINE = 4  # demais classes
ROW_CHUNK = 8  # linhas de blocos por passo (limita a memória do (S, S) de vizinhança)


def _sample_positions(starts: np.ndarray, ends: np.ndarray, length: int, k: int, core: float) -> np.ndarray:
    """(n_blocos, k) índices de pixel: k amostras uniformes no miolo `core` da parte visível."""
    lo = np.maximum(starts, 0.0)
    hi = np.minimum(ends, float(length))
    t = 0.5 - core / 2 + core * (np.arange(k) + 0.5) / k
    pos = np.floor(lo[:, None] + (hi - lo)[:, None] * t[None, :]).astype(np.intp)
    return np.clip(pos, 0, length - 1)


def snap_to_grid(rgb: np.ndarray, grid: GridResult, *, core: float = 0.5, tol: int = 14) -> np.ndarray:
    """Reduz `rgb` (H, W, 3 uint8) a `(n_rows, n_cols, 3)` uint8: uma cor por bloco.

    Cada bloco com >= 40% visível amostra K x K pixels em seu miolo (`core` = fração central
    do bloco; K = 6 na grade grossa, 4 nas demais) e fica com a moda por densidade: a amostra
    com mais vizinhas a até `tol` por canal, tirando a média dessas vizinhas. Assim a borda
    do bloco, o ruído e o JPEG não contaminam a cor.
    """
    rgb = np.asarray(rgb)
    height, width = rgb.shape[:2]
    k = K_COARSE if grid.cls == "grossa" else K_FINE
    xs = _sample_positions(*block_lattice(width, grid.bx, grid.phase_x), width, k, core)
    ys = _sample_positions(*block_lattice(height, grid.by, grid.phase_y), height, k, core)
    n_rows, n_cols = len(ys), len(xs)

    out = np.empty((n_rows, n_cols, 3), dtype=np.uint8)
    for r0 in range(0, n_rows, ROW_CHUNK):
        py = ys[r0 : r0 + ROW_CHUNK]
        rows = len(py)
        samples = rgb[py[:, None, :, None], xs[None, :, None, :]]  # (rows, n_cols, k, k, 3)
        samples = samples.reshape(rows, n_cols, k * k, 3).astype(np.int16)
        near = np.abs(samples[:, :, :, None, :] - samples[:, :, None, :, :]).max(axis=-1) <= tol
        center = near.sum(axis=-1).argmax(axis=-1)  # (rows, n_cols): amostra mais densa
        members = np.take_along_axis(near, center[..., None, None], axis=2)[:, :, 0, :]
        mean = (samples * members[..., None]).sum(axis=2) / members.sum(axis=-1, keepdims=True)
        out[r0 : r0 + rows] = np.rint(mean)
    return out
