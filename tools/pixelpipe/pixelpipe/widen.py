"""Alargar uma ilustração pronta: o miolo continua o aprovado e só os lados vêm de uma imagem mais larga.

O gerador recebe o quadro no meio de uma tela 16:9 e preenche os lados. Ele devolve o miolo um pouco repintado, e às
vezes um pouco fora do lugar ou do tamanho; por isso a imagem larga é primeiro encaixada sobre a base, e dela só se
aproveitam os lados, lidos na grade da base.
"""

import dataclasses

import numpy as np

from pixelpipe.errors import ComponentesInesperados
from pixelpipe.grid import GridResult, block_lattice
from pixelpipe.snap import snap_to_grid

MAX_DIFF = 16.0  # diferença média por canal no miolo encaixado; acima disso o gerador mexeu no desenho
MAX_MAGENTA = 0.002  # fração dos lados que pode ser magenta
SCALE_SPAN = 0.04  # quanto a escala pode sair da esperada
SHIFT_BLOCKS = 6  # quanto o miolo pode sair do lugar, em px de arte
MAX_SHORT = 4  # px de arte que podem faltar na borda da imagem larga: 16:9 cobre 568,9 dos 570

_HINT = "peça de novo a imagem larga a partir do quadro aprovado, mudando só os lados, sem mexer no miolo"


def _centers(length: int, b: float, phase: float) -> np.ndarray:
    starts, ends = block_lattice(length, b, phase)
    return (starts + ends) / 2


def _diff(wide: np.ndarray, art: np.ndarray, xs: np.ndarray, ys: np.ndarray, scale: float, ox: float, oy: float) -> float:
    px = np.clip((ox + xs * scale).astype(np.intp), 0, wide.shape[1] - 1)
    py = np.clip((oy + ys * scale).astype(np.intp), 0, wide.shape[0] - 1)
    return float(np.abs(wide[py[:, None], px[None, :]].astype(np.int16) - art).mean())


def register(art: np.ndarray, grid: GridResult, base_size: tuple[int, int], wide: np.ndarray) -> tuple[float, float, float, float]:
    """Onde a base está dentro da imagem larga: (escala, x, y, diferença); px largo = (x, y) + px da base * escala.

    `art` é a base já reduzida (uma cor por bloco) e `base_size` é (largura, altura) do arquivo dela.
    """
    width, height = base_size
    xs, ys = _centers(width, grid.bx, grid.phase_x), _centers(height, grid.by, grid.phase_y)
    art = art.astype(np.int16)
    expected = wide.shape[0] / height  # a imagem larga tem a altura toda da cena
    left = (wide.shape[1] - width * expected) / 2  # e o miolo no meio
    block = grid.bx * expected

    def search(step: int, scales, dxs, dys, center) -> tuple[float, float, float, float]:
        s0, x0, y0 = center
        best = None
        for ds in scales:
            s = s0 * (1 + ds)
            # a escala cresce em volta do meio do miolo, para não arrastar a posição junto
            cx = x0 + width * (s0 - s) / 2
            cy = y0 + height * (s0 - s) / 2
            for dx in dxs:
                for dy in dys:
                    d = _diff(wide, art[::step, ::step], xs[::step], ys[::step], s, cx + dx, cy + dy)
                    if best is None or d < best[3]:
                        best = (s, cx + dx, cy + dy, d)
        return best

    shifts = np.arange(-SHIFT_BLOCKS, SHIFT_BLOCKS + 0.25, 0.5) * block
    coarse = search(4, np.linspace(-SCALE_SPAN, SCALE_SPAN, 9), shifts, shifts, (expected, left, 0.0))
    fine = np.arange(-2, 2.5, 1) * block / 8
    return search(1, np.linspace(-0.005, 0.005, 5), fine, fine, coarse[:3])


def check_fit(art: np.ndarray, grid: GridResult, base_size: tuple[int, int], wide: np.ndarray, name: str) -> tuple[float, float, float]:
    """O encaixe da imagem larga sobre a base, ou o motivo para pedir de novo."""
    scale, ox, oy, diff = register(art, grid, base_size, wide)
    if diff > MAX_DIFF:
        raise ComponentesInesperados(
            f"{name}: o miolo não bate com a ilustração aprovada (diferença média {diff:.0f}; o máximo é {MAX_DIFF:.0f})",
            hint=_HINT,
        )
    return scale, ox, oy


def sides(art: np.ndarray, grid: GridResult, base_size: tuple[int, int], wide: np.ndarray, columns: int, name: str) -> np.ndarray:
    """A cena com `columns` px de arte de largura, lida da imagem larga na grade da base. O miolo vem junto, repintado
    pelo gerador: quem chama põe o aprovado por cima."""
    scale, ox, oy = check_fit(art, grid, base_size, wide, name)
    width, height = base_size
    rows, cols = art.shape[:2]
    margin = (columns - cols) // 2
    first = float(block_lattice(width, grid.bx, grid.phase_x)[0][0])
    left = ox + (first - margin * grid.bx) * scale  # onde a cena larga começa, na imagem larga
    art_px = grid.bx * scale
    if max(-left, left + columns * art_px - wide.shape[1]) > MAX_SHORT * art_px:
        raise ComponentesInesperados(
            f"{name}: a imagem larga não cobre os {columns} px de largura da cena; ela tem de ser 16:9", hint=_HINT
        )
    # estende a base para os dois lados, na grade dela: o bloco `margin` da imagem estendida é o primeiro da base
    xs = first + (np.arange(round(columns * grid.bx)) + 0.5) - margin * grid.bx
    ys = np.arange(height) + 0.5
    px = np.clip((ox + xs * scale).astype(np.intp), 0, wide.shape[1] - 1)
    py = np.clip((oy + ys * scale).astype(np.intp), 0, wide.shape[0] - 1)
    extended = wide[py[:, None], px[None, :]]
    picture = snap_to_grid(extended, dataclasses.replace(grid, phase_x=0.0, n_cols=columns))[:rows, :columns]
    red, green, blue = (picture[..., i].astype(int) for i in range(3))
    magenta = (red > 200) & (blue > 200) & (green < 90)
    magenta[:, margin : margin + cols] = False
    if magenta.sum() > MAX_MAGENTA * rows * (columns - cols):
        raise ComponentesInesperados(f"{name}: sobrou magenta nos lados", hint=_HINT)
    return picture
