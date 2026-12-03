"""Segmentação da folha de vistas: componentes 4-conexos do alfa, da esquerda para a direita."""

import math
from dataclasses import dataclass

import numpy as np
from scipy import ndimage as ndi

from pixelpipe.errors import ComponentesInesperados
from pixelpipe.grid import GridResult


SIGNIFICANT_FRACTION = 0.05  # componente com menos de 5% da área da maior é grão solto, não figura


MIN_AREA_PX = 2000  # área mínima de uma figura da folha de personagem, em pixels da imagem cheia (receita e check-raw)


def significant_components(alpha: np.ndarray, min_area_px: int | None = None) -> tuple[np.ndarray, list[int]]:
    """Rótulos (8-conexos) de `alpha` e os rótulos das figuras: área >= 5% da maior componente (a maior sempre entra).

    Com `min_area_px`, também entra toda componente de área >= `min_area_px` (a união das duas regras): é como
    a receita `character_sheet` conta figuras, e o `check-raw` nunca pode ser mais permissivo que ela.
    """
    labels, count = ndi.label(np.asarray(alpha, dtype=bool), structure=np.ones((3, 3), dtype=bool))
    if count == 0:
        return labels, []
    areas = np.bincount(labels.ravel(), minlength=count + 1)
    areas[0] = 0
    keep = areas >= SIGNIFICANT_FRACTION * areas.max()
    if min_area_px is not None:
        keep |= areas >= min_area_px
    keep[0] = False
    return labels, [int(i) for i in np.flatnonzero(keep)]


@dataclass(frozen=True)
class View:
    """Uma figura da folha: `bbox` = `(x0, y0, x1, y1)` em blocos (fim exclusivo); `mask` é
    bool `(y1 - y0, x1 - x0)` e só tem a componente desta figura (nada dos vizinhos)."""

    bbox: tuple[int, int, int, int]
    mask: np.ndarray


def split_views(alpha: np.ndarray, *, expected: int, min_area_blocks: int, grid: GridResult) -> list[View]:
    """Separa `alpha` (bool, resolução do snap) em `expected` figuras, ordenadas da esquerda para a direita.

    Componentes com menos de `min_area_blocks` blocos (grãos soltos) são ignoradas. Levanta
    `ComponentesInesperados` se a contagem não bate ou se alguma figura toca a borda da
    imagem (figura cortada): nunca devolve uma folha parcial em silêncio.
    """
    alpha = np.asarray(alpha, dtype=bool)
    height, width = alpha.shape
    labels, count = ndi.label(alpha)
    areas = np.bincount(labels.ravel(), minlength=count + 1)
    slices = ndi.find_objects(labels)
    figures = sorted(
        (slices[i][1].start, slices[i][0].start, slices[i][1].stop, slices[i][0].stop, i + 1)
        for i in range(count)
        if areas[i + 1] >= min_area_blocks
    )
    if len(figures) != expected:
        raise ComponentesInesperados(
            f"a folha tem {len(figures)} figuras (esperado {expected}; grãos abaixo de {min_area_blocks} blocos ignorados)",
            hint="regenere a folha com exatamente as vistas pedidas, separadas entre si e sobre fundo chapado",
            found=len(figures),
            expected=expected,
        )
    for x0, y0, x1, y1, _ in figures:
        if x0 == 0 or y0 == 0 or x1 == width or y1 == height:
            raise ComponentesInesperados(
                f"a figura em x≈{math.floor(x0 * grid.bx)}..{math.ceil(x1 * grid.bx)} px, y≈{math.floor(y0 * grid.by)}"
                f"..{math.ceil(y1 * grid.by)} px toca a borda da imagem (figura cortada)",
                hint="regenere com margem livre em volta de todas as vistas",
                bbox=(x0, y0, x1, y1),
            )
    return [View((x0, y0, x1, y1), labels[y0:y1, x0:x1] == lab) for x0, y0, x1, y1, lab in figures]
