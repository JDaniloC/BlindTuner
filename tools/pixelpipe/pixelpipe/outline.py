"""Acabamento de sprite indexado: contorno interno de 1 px, defringe e pixels órfãos."""

import numpy as np
from scipy import ndimage as ndi

_CROSS = ndi.generate_binary_structure(2, 1)  # vizinhança-4
_BOX = np.ones((3, 3), dtype=bool)  # vizinhança-8
_LUMA = np.array([0.299, 0.587, 0.114])  # Rec.601
_OFFSETS = [(-1, -1), (-1, 0), (-1, 1), (0, -1), (0, 1), (1, -1), (1, 0), (1, 1)]

FRINGE_BRIGHTNESS = 180  # acima disso, pixel de borda é halo claro
FRINGE_REACH = 2.0  # distância máxima (px) até a cor sólida que substitui o halo


def add_outline(idx: np.ndarray, alpha: np.ndarray, outline_idx: int) -> tuple[np.ndarray, np.ndarray]:
    """Pinta de `outline_idx` todo pixel opaco com um vizinho-4 fora da silhueta (ou fora do array).

    A silhueta (`alpha`) não muda: o contorno é interno, de 1 px.
    """
    alpha = np.asarray(alpha, dtype=bool)
    edge = alpha & ~ndi.binary_erosion(alpha, structure=_CROSS, border_value=0)
    out_idx = np.array(idx, copy=True)
    out_idx[edge] = outline_idx
    return out_idx, alpha.copy()


def defringe(rgb: np.ndarray, alpha: np.ndarray, outline_rgb: tuple[int, int, int]) -> np.ndarray:
    """Cópia de `rgb` (H, W, 3) uint8 sem o halo claro que o recorte de fundo deixa na borda.

    Halo = pixel opaco com brilho (Rec.601) acima de 180 e algum vizinho-8 transparente (ou fora
    do array). Cada um assume a cor do pixel sólido escuro (opaco, não-halo, brilho <= 180) mais
    próximo, se estiver a até 2 px; senão, `outline_rgb`.
    """
    rgb = np.asarray(rgb, dtype=np.uint8)
    alpha = np.asarray(alpha, dtype=bool)
    luma = rgb @ _LUMA
    touches_empty = ndi.binary_dilation(~alpha, structure=_BOX, border_value=1)
    fringe = alpha & (luma > FRINGE_BRIGHTNESS) & touches_empty
    out = rgb.copy()
    if not fringe.any():
        return out
    solid = alpha & ~fringe & (luma <= FRINGE_BRIGHTNESS)
    out[fringe] = np.asarray(outline_rgb, dtype=np.uint8)
    if solid.any():
        dist, (rows, cols) = ndi.distance_transform_edt(~solid, return_indices=True)
        near = fringe & (dist <= FRINGE_REACH)
        out[near] = rgb[rows[near], cols[near]]
    return out


def _neighbours(values: np.ndarray, fill) -> np.ndarray:
    """(8, H, W): o valor de cada um dos 8 vizinhos de cada pixel (`fill` fora do array)."""
    height, width = values.shape
    padded = np.pad(values, 1, constant_values=fill)
    return np.stack([padded[1 + dy : 1 + dy + height, 1 + dx : 1 + dx + width] for dy, dx in _OFFSETS])


def drop_orphans(idx: np.ndarray, alpha: np.ndarray) -> tuple[np.ndarray, np.ndarray]:
    """Limpa pixels soltos, num único passo calculado sobre a entrada.

    Pixel opaco sem nenhum vizinho-8 opaco da mesma cor assume a cor majoritária dos vizinhos-8
    opacos (empate: o primeiro na ordem dos vizinhos); se não tem vizinho opaco (componente de
    1 px), é removido do alfa.
    """
    idx = np.asarray(idx)
    alpha = np.asarray(alpha, dtype=bool)
    nb_alpha = _neighbours(alpha, False)
    nb_idx = np.where(nb_alpha, _neighbours(idx.astype(np.int16), -1), -1)
    has_same = (nb_idx == idx[None].astype(np.int16)).any(axis=0)
    orphan = alpha & ~has_same
    # votos: quantos vizinhos válidos têm a mesma cor que o vizinho i
    votes = ((nb_idx[:, None] == nb_idx[None, :]) & nb_alpha[None, :]).sum(axis=1)
    votes = np.where(nb_alpha, votes, -1)
    majority = np.take_along_axis(nb_idx, votes.argmax(axis=0)[None], axis=0)[0]
    has_neighbour = nb_alpha.any(axis=0)
    out_idx = np.where(orphan & has_neighbour, majority, idx).astype(idx.dtype)
    out_alpha = alpha & ~(orphan & ~has_neighbour)
    return out_idx, out_alpha
