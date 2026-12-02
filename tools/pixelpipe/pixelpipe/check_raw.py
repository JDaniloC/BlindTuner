"""Validador de imagem bruta: o ciclo de feedback do agente que gera as imagens.

`check_raw` olha o que o agente acabou de gerar (um sujeito sobre fundo chapado) e responde
`OK` ou `REGENERAR: <motivo e instrução>`. Cada motivo diz o que pedir de novo, em português,
porque quem lê a resposta é o agente (ou o dono) e não deve precisar decifrar um código.

Ordem das checagens (a primeira que falha responde): arquivo legível e sem transparência,
resolução >= 2K, fundo plano, sujeito presente e inteiro, grade medível, uma única escala de pixel.
"""

from dataclasses import dataclass
from pathlib import Path

import numpy as np

from pixelpipe.background import estimate_bg, keyout
from pixelpipe.errors import FundoNaoPlano, GradeNaoDetectada, ResolucaoInsuficiente
from pixelpipe.grid import (
    ACTIVE_FRACTION,
    MIN_BLOCK_PX,
    WINDOW_GRID,
    GridResult,
    _gradient_maps,
    _profile,
    detect_grid,
)
from pixelpipe.io_utils import load_rgb

MIN_LONG_SIDE = 2000  # "2K": lado maior >= 2000 px (os geradores entregam 2048 ou 2752)
EDGE_PX = 2  # faixa da borda da imagem onde o sujeito não pode tocar
EDGE_MIN_PIXELS = 20  # pixels de sujeito na faixa para contar como "tocando" (ruído isolado não conta)
SUBJECT_MIN_LINE_PIXELS = 8  # linha/coluna com menos pixels de sujeito é ruído, não entra na caixa
PARITY_BAD = 6.0  # linhas pares/ímpares da malha com energia 6x diferente: blocos mais grossos que a malha (folhas reais: <= 1,4)
PARITY_GOOD = 2.0  # ... e janela que concorda com a malha
MID_BAD = 1.2  # borda/meio-bloco abaixo disso: blocos mais finos que a malha (folhas reais: >= 4,4)
MID_GOOD = 4.0  # ... e janela que concorda com a malha
MIN_BAD_WINDOWS = 2


@dataclass(frozen=True)
class CheckResult:
    ok: bool
    message: str  # `OK` ou `REGENERAR: <motivo e instrução>`


_OK = CheckResult(True, "OK")


def _regen(reason: str, instruction: str) -> CheckResult:
    return CheckResult(False, f"REGENERAR: {reason}. {instruction}")


def _subject_box(alpha: np.ndarray) -> tuple[int, int, int, int] | None:
    """Caixa `(x0, y0, x1, y1)` do sujeito, ignorando linhas/colunas com só ruído; None se não há sujeito."""
    rows = np.flatnonzero(alpha.sum(axis=1) >= SUBJECT_MIN_LINE_PIXELS)
    cols = np.flatnonzero(alpha.sum(axis=0) >= SUBJECT_MIN_LINE_PIXELS)
    if rows.size == 0 or cols.size == 0:
        return None
    return int(cols[0]), int(rows[0]), int(cols[-1]) + 1, int(rows[-1]) + 1


def _touches_edge(alpha: np.ndarray) -> bool:
    edge = int(alpha[:EDGE_PX].sum() + alpha[-EDGE_PX:].sum() + alpha[:, :EDGE_PX].sum() + alpha[:, -EDGE_PX:].sum())
    return edge >= EDGE_MIN_PIXELS


def _window_ratios(maps, axis: int, box: tuple[int, int, int, int], b: float, phase: float):
    """Por janela (4x3 sobre `box`): (ativa, borda/meio-bloco, razão entre linhas pares e ímpares da malha)."""
    x0, y0, x1, y1 = box
    xs = np.linspace(x0, x1, WINDOW_GRID[0] + 1).astype(int)
    ys = np.linspace(y0, y1, WINDOW_GRID[1] + 1).astype(int)
    energy, r_mid, r_par = [], [], []
    for r in range(WINDOW_GRID[1]):
        for c in range(WINDOW_GRID[0]):
            sig, wx0 = _profile(maps, axis, (xs[c], ys[r], xs[c + 1], ys[r + 1]))
            u = ((np.arange(sig.size) + wx0 + 1.0 - phase) / b) % 1.0  # posição dentro do bloco
            edge, mid = np.minimum(u, 1.0 - u) < 0.125, np.abs(u - 0.5) < 0.125
            line = np.rint((np.arange(sig.size) + wx0 + 1.0 - phase) / b).astype(int)
            even, odd = edge & (line % 2 == 0), edge & (line % 2 == 1)
            energy.append(float(sig.sum()))
            if min(int(mid.sum()), int(even.sum()), int(odd.sum())) < 2:
                r_mid.append(np.nan)
                r_par.append(np.nan)
                continue
            r_mid.append(float(sig[edge].mean() / (sig[mid].mean() + 1e-9)))
            lo, hi = sorted((float(sig[even].mean()), float(sig[odd].mean())))
            r_par.append(hi / (lo + 1e-9))
    energy = np.array(energy)
    excess = energy - energy.min()
    active = (excess >= ACTIVE_FRACTION * excess.max()) if excess.max() > 0 else np.zeros(len(energy), dtype=bool)
    return active, np.array(r_mid), np.array(r_par)


def has_mixed_scales(rgb: np.ndarray, box: tuple[int, int, int, int], grid: GridResult) -> bool:
    """True se as janelas com figura não concordam sobre o tamanho do bloco da grade global.

    Numa imagem de escala única todas as janelas ativas têm o mesmo perfil: as linhas pares e
    ímpares da malha têm a mesma energia (`r_par` ~1) e a borda domina o meio do bloco (`r_mid` alto).
    Com blocos de outro tamanho, parte das janelas destoa: sob malha fina, blocos grossos deixam as
    linhas ímpares vazias (`r_par` alto); sob malha grossa, blocos finos enchem o meio do bloco
    (`r_mid` ~1). Só vale quando há janelas que concordam E pelo menos duas que destoam.
    """
    maps = _gradient_maps(rgb)
    for axis, b, phase in ((0, grid.bx, grid.phase_x), (1, grid.by, grid.phase_y)):
        active, r_mid, r_par = _window_ratios(maps, axis, box, b, phase)
        with np.errstate(invalid="ignore"):
            checks = (
                (active & (r_par >= PARITY_BAD), active & (r_par <= PARITY_GOOD)),
                (active & (r_mid < MID_BAD), active & (r_mid >= MID_GOOD)),
            )
        for bad, good in checks:
            if int(bad.sum()) >= MIN_BAD_WINDOWS and bool(good.any()):
                return True
    return False


def check_raw(path: Path) -> CheckResult:
    """Valida uma imagem bruta; `FileNotFoundError` se o arquivo não existe (não é caso de regerar)."""
    path = Path(path)
    if not path.is_file():
        raise FileNotFoundError(f"arquivo não encontrado: {path}")
    try:
        rgb = load_rgb(path)
    except ValueError:
        return _regen(
            "a imagem tem transparência (canal alfa)",
            "Gere de novo com fundo magenta #FF00FF chapado e opaco, sem canal alfa nem fundo transparente",
        )
    except OSError:
        return _regen(
            "o arquivo não abre como imagem (corrompido, incompleto ou formato não suportado)",
            "Copie o arquivo gerado de novo, inteiro (PNG ou JPEG); se o erro continuar, regenerar em 2K",
        )

    height, width = rgb.shape[:2]
    if max(width, height) < MIN_LONG_SIDE:
        return _regen(
            f"resolução {width}x{height} abaixo de 2K",
            "Precisa regenerar em 2K: escreva '2K' (K maiúsculo) no pedido da imagem, mantenha a proporção pedida e use PNG se o gerador oferecer; "
            "em 1K o bloco de pixel fica pequeno demais para medir a grade",
        )

    try:
        bg = estimate_bg(rgb)
    except FundoNaoPlano as err:
        sigma, fraction = err.details.get("sigma", 0.0), err.details.get("border_fraction", 0.0)
        return _regen(
            f"o fundo não é chapado (variação {sigma:.1f}; só {fraction:.0%} da borda perto da cor dominante)",
            "Gere de novo com fundo magenta #FF00FF chapado e uniforme, sem gradiente, vinheta, textura, chão nem sombra",
        )

    alpha = keyout(rgb, bg).alpha
    box = _subject_box(alpha)
    if box is None:
        return _regen(
            "não achei nenhum sujeito (a imagem é só fundo)",
            "Gere de novo com um único sujeito, centrado, sobre fundo magenta #FF00FF chapado",
        )
    if _touches_edge(alpha):
        return _regen(
            "o sujeito toca a borda da imagem (pode estar cortado)",
            "Gere de novo com o sujeito inteiro, único e centrado, com margem de pelo menos 15% em todos os lados",
        )

    try:
        try:
            grid = detect_grid(rgb, source=path.name)
        except GradeNaoDetectada:
            grid = detect_grid(rgb, classes=[], region=box, source=path.name)
    except ResolucaoInsuficiente as err:
        return _regen(
            f"o bloco de pixel mede {min(err.details.get('b_x', 0.0), err.details.get('b_y', 0.0)):.1f} px (mínimo {MIN_BLOCK_PX:g} px)",
            "Regenerar em 2K, com blocos de pixel maiores e bem visíveis (pouca resolução de arte, sujeito grande)",
        )
    except GradeNaoDetectada as err:
        z_x, z_y = err.details.get("z_x", 0.0), err.details.get("z_y", 0.0)
        return _regen(
            f"não consegui medir a grade de blocos de pixel (z_x={z_x:.1f}, z_y={z_y:.1f})",
            "Gere de novo com blocos de pixel quadrados de tamanho uniforme, sem antialiasing, suavização nem gradiente, "
            "em 2K, com o sujeito grande e nítido",
        )

    if has_mixed_scales(rgb, box, grid):
        return _regen(
            "partes da imagem têm blocos de tamanho diferente (escalas de pixel misturadas)",
            "Gere de novo com uma única escala de pixel: todos os blocos quadrados e do mesmo tamanho em toda a imagem, sem tamanhos de pixel misturados",
        )
    return _OK
