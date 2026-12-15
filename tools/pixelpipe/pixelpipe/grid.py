"""Detecção da grade de blocos de "pixel art" gerada por IA.

A imagem não é pixel art de verdade: cada "pixel" é um bloco de ~5,7 px (fina) ou ~11,5 px
(grossa), com ruído e JPEG. A grade aparece como periodicidade nos perfis de gradiente de
cada eixo (soma de |diferença| por coluna / por linha). Três modos:

* `prior`: a classe de grade é conhecida (240 ou 480 colunas); busca de Fourier restrita a
  ±1,5% do período esperado, `z` contra um nulo de períodos vizinhos e consistência de fase
  em janelas 4x3. É o modo normal e o mais confiável.
* `free`: sem prior (`classes=[]`); busca 4-24 px, excluindo períodos de bloco JPEG, `z >= 10`.
* `local`: objeto cuja grade difere da cena (`detect_grid_local`); busca 3,5-8,5 px na caixa.

Convenção de fase: as bordas dos blocos ficam em `phase + i * b` (coordenadas da imagem
inteira, `phase` em `[0, b)`); o sinal correto é `-angle(z) / (2*pi) * b`. Caixas e regiões
são `(x0, y0, x1, y1)` em pixels, com `x1`/`y1` exclusivos.
"""

from dataclasses import dataclass, field
from pathlib import Path

import numpy as np
from scipy.signal import find_peaks

from pixelpipe.errors import GradeNaoDetectada, ResolucaoInsuficiente
from pixelpipe.io_utils import read_json

Box = tuple[int, int, int, int]

OVERSAMPLE = 8  # zero-padding da FFT / resolução da grade de frequências
DETREND_WINDOW = 96  # média móvel que remove o fundo lento do perfil
SEARCH_BAND = 0.015  # busca de Fourier a ±1,5% do período esperado
PERIOD_TOL = 0.003  # |período / prior - 1| < 0,3%
Z_ACCEPT = 6.0  # z mínimo; abaixo de Z_CLEAN aceita com aviso
Z_CLEAN = 10.0
Z_FREE = 10.0  # z mínimo nas buscas livre e local
FREE_SQUARE_TOL = 0.03  # |bx/by - 1| <= 3% na confirmação acoplada de prop
Z_FREE_MAX = 6.0
Z_FREE_MIN = 3.5
Z_FREE_SUM = 11.0
FREE_EDGE_MIN = 1.35
WINDOW_GRID = (4, 3)  # janelas (colunas, linhas) da consistência de fase
WINDOWS_REQUIRED = 6  # de 12; menos, se a figura só ocupa poucas janelas
WINDOW_PHASE_TOL = 0.5  # px
ACTIVE_FRACTION = 0.25  # janela "ativa": excesso de energia sobre a mais plana >= 25% do maior excesso
EDGE_RATIO_MIN = 1.0  # controle de meio bloco: a borda deve superar o gradiente a meio bloco dela (corpus >= 1,3)
PHASE_PRIOR_TOL = 0.6  # px; em x o prior de fase é 0 (bx = W / colunas); só avisa (corpus chega a 1,05)
COARSE_Q = 1.0  # S(grossa)/S(fina) acima disso => grossa (a fina é seu 2º harmônico)
MIN_BLOCK_PX = 4.0
MIN_VISIBLE = 0.4  # fração mínima visível de um bloco de borda
MIN_REGION_PX = 48
FREE_RANGE = (4.0, 24.0)
LOCAL_RANGE = (3.5, 8.5)
JPEG_PERIODS = (2.0, 2.0465, 4.0, 8.0, 16.0)
JPEG_EXCLUSION = 0.02


@dataclass(frozen=True)
class GridClass:
    name: str
    cells_x: int
    period_y: float  # a 1536 px de altura


@dataclass(frozen=True)
class GridResult:
    cls: str | None
    mode: str  # "prior" | "free" | "local"
    bx: float
    by: float
    phase_x: float
    phase_y: float
    z_x: float
    z_y: float
    n_cols: int
    n_rows: int
    warnings: tuple[str, ...] = ()


@dataclass(frozen=True)
class _AxisFit:
    b: float
    phase: float
    strength: float  # |Z| / soma do perfil
    z: float


@dataclass
class _Candidate:
    cls: GridClass
    priors: tuple[float, float]
    fits: tuple[_AxisFit, _AxisFit]
    reasons: list[str] = field(default_factory=list)

    @property
    def z_min(self) -> float:
        return min(self.fits[0].z, self.fits[1].z)


def load_grid_classes(path: Path | None = None) -> list[GridClass]:
    path = Path(path) if path is not None else Path(__file__).with_name("grid_classes.json")
    return [GridClass(str(c["name"]), int(c["cells_x"]), float(c["period_y"])) for c in read_json(path)]


def block_lattice(length: float, b: float, phase: float, min_visible: float = MIN_VISIBLE):
    """Início e fim dos blocos `[phase + i*b, phase + (i+1)*b)` com >= `min_visible` visível em `[0, length)`."""
    i_lo = int(np.floor(-phase / b)) - 1
    i_hi = int(np.ceil((length - phase) / b)) + 1
    starts = phase + np.arange(i_lo, i_hi + 1) * b
    ends = starts + b
    visible = (np.minimum(ends, length) - np.maximum(starts, 0.0)) / b
    keep = visible >= min_visible - 1e-9
    return starts[keep], ends[keep]


# --- sinais 1D -----------------------------------------------------------------------


def _gradient_maps(rgb: np.ndarray) -> tuple[np.ndarray, np.ndarray]:
    a = rgb.astype(np.int16)
    gx = np.abs(np.diff(a, axis=1)).sum(axis=2, dtype=np.int32)  # (H, W-1)
    gy = np.abs(np.diff(a, axis=0)).sum(axis=2, dtype=np.int32)  # (H-1, W)
    return gx, gy


def _profile(maps, axis: int, box: Box) -> tuple[np.ndarray, int]:
    """Perfil de gradiente do eixo (0 = x, 1 = y) na caixa e a coordenada de sua 1ª amostra.

    A amostra k separa os pixels `x0 + k` e `x0 + k + 1`: a borda fica em `x0 + k + 1`.
    """
    x0, y0, x1, y1 = box
    if axis == 0:
        return maps[0][y0:y1, x0 : x1 - 1].sum(axis=0, dtype=np.float64), x0
    return maps[1][y0 : y1 - 1, x0:x1].sum(axis=1, dtype=np.float64), y0


def _detrend(sig: np.ndarray) -> np.ndarray:
    w = min(DETREND_WINDOW, max(8, sig.size // 4))
    padded = np.pad(sig, (w // 2, w - w // 2 - 1), mode="edge")
    return sig - np.convolve(padded, np.ones(w) / w, mode="valid")


def _dft(s: np.ndarray, x0: int, freqs: np.ndarray) -> np.ndarray:
    x = np.arange(s.size, dtype=np.float64) + (x0 + 1.0)
    out = np.empty(len(freqs), dtype=np.complex128)
    for i in range(0, len(freqs), 128):
        f = np.asarray(freqs[i : i + 128], dtype=np.float64)
        out[i : i + 128] = np.exp(-2j * np.pi * f[:, None] * x[None, :]) @ s
    return out


def _wrap(delta: float, period: float) -> float:
    return (delta + period / 2) % period - period / 2


def _in_jpeg_band(periods: np.ndarray) -> np.ndarray:
    periods = np.asarray(periods, dtype=np.float64)
    hit = np.zeros(periods.shape, dtype=bool)
    for jp in JPEG_PERIODS:
        hit |= np.abs(periods / jp - 1.0) <= JPEG_EXCLUSION
    return hit


def _z_score(s: np.ndarray, x0: int, total: float, b: float, strength: float) -> float:
    """z da força em `b` contra 60 períodos nulos em 0,80-0,92 e 1,08-1,20 de `b`."""
    nulls = np.concatenate([np.linspace(0.80 * b, 0.92 * b, 30), np.linspace(1.08 * b, 1.20 * b, 30)])
    clean = nulls[~_in_jpeg_band(nulls)]
    if clean.size >= 20:
        nulls = clean
    null_strength = np.abs(_dft(s, x0, 1.0 / nulls)) / total
    return float((strength - null_strength.mean()) / (null_strength.std() + 1e-12))


def _refine(s: np.ndarray, x0: int, total: float, f_center: float, step: float) -> _AxisFit:
    """Pico fino em torno de `f_center` (±1,5 passos) e fase `-angle(z)/(2π)·b`."""
    freqs = f_center + step * np.linspace(-1.5, 1.5, 61)
    z = _dft(s, x0, freqs)
    j = int(np.argmax(np.abs(z)))
    b = 1.0 / freqs[j]
    strength = float(np.abs(z[j]) / total)
    phase = float((-np.angle(z[j]) / (2 * np.pi) * b) % b)
    return _AxisFit(b, phase, strength, _z_score(s, x0, total, b, strength))


def _fit_prior_axis(sig: np.ndarray, x0: int, prior_b: float) -> _AxisFit:
    s = _detrend(sig)
    total = float(sig.sum()) + 1e-9
    step = 1.0 / (OVERSAMPLE * s.size)
    f0 = 1.0 / prior_b
    half = int(np.ceil(SEARCH_BAND * f0 / step))
    freqs = f0 + step * np.arange(-half, half + 1)
    peak = int(np.argmax(np.abs(_dft(s, x0, freqs))))
    return _refine(s, x0, total, freqs[peak], step)


def _fit_free_axis(sig: np.ndarray, x0: int, lo: float, hi: float) -> _AxisFit | None:
    """Maior pico espectral em [lo, hi] px fora das faixas de bloco JPEG, ou `None`."""
    s = _detrend(sig)
    total = float(sig.sum()) + 1e-9
    n = s.size * OVERSAMPLE
    spectrum = np.abs(np.fft.rfft(s, n)) / total
    f = np.arange(spectrum.size) / n
    band = (f >= 1.0 / hi) & (f <= 1.0 / lo)
    f, score = f[band], spectrum[band]
    peaks, _ = find_peaks(score)
    peaks = peaks[~_in_jpeg_band(1.0 / f[peaks])]
    if peaks.size == 0:
        return None
    best = peaks[int(np.argmax(score[peaks]))]
    fit = _refine(s, x0, total, f[best], 1.0 / n)
    return None if _in_jpeg_band(np.array([fit.b]))[0] else fit


def _phase_agreement(maps, axis: int, box: Box, b: float, phase: float) -> tuple[int, int]:
    """(janelas ativas em acordo de fase com o ajuste global, mínimo exigido)."""
    x0, y0, x1, y1 = box
    xs = np.linspace(x0, x1, WINDOW_GRID[0] + 1).astype(int)
    ys = np.linspace(y0, y1, WINDOW_GRID[1] + 1).astype(int)
    energy, deviation = [], []
    for r in range(WINDOW_GRID[1]):
        for c in range(WINDOW_GRID[0]):
            sig, wx0 = _profile(maps, axis, (xs[c], ys[r], xs[c + 1], ys[r + 1]))
            energy.append(sig.sum())
            z = _dft(_detrend(sig), wx0, np.array([1.0 / b]))[0]
            deviation.append(abs(_wrap(-np.angle(z) / (2 * np.pi) * b - phase, b)))
    energy, deviation = np.array(energy), np.array(deviation)
    excess = energy - energy.min()  # o piso de ruído/JPEG é igual em todas as janelas
    active = excess >= ACTIVE_FRACTION * excess.max()
    n_active = int(active.sum())
    required = WINDOWS_REQUIRED if n_active >= WINDOWS_REQUIRED else -(-n_active // 2)
    return int((active & (deviation <= WINDOW_PHASE_TOL)).sum()), required


def _edge_ratio(sig: np.ndarray, x0: int, b: float, phase: float) -> float:
    """Controle de meio bloco: gradiente médio na borda (±1/8 de bloco) / a meio bloco dela."""
    x = np.arange(sig.size, dtype=np.float64) + (x0 + 1.0)
    frac = np.abs(((x - phase) / b + 0.5) % 1.0 - 0.5)  # distância à borda mais próxima, em blocos
    return float(sig[frac < 0.125].mean() / (sig[frac > 0.375].mean() + 1e-9))


# --- detecção ------------------------------------------------------------------------


def _where(source: str) -> str:
    return f"{source}: " if source else ""


def _prepare(rgb: np.ndarray, region: Box | None, source: str):
    """Valida `rgb`; devolve (caixa de análise, mapas de gradiente, (largura, altura))."""
    rgb = np.asarray(rgb)
    if rgb.ndim != 3 or rgb.shape[2] != 3 or rgb.dtype != np.uint8:
        raise ValueError(f"rgb deve ser (H, W, 3) uint8; recebido {rgb.shape} {rgb.dtype}")
    height, width = rgb.shape[:2]
    if region is None:
        box = (0, 0, width, height)
    else:
        x0, y0, x1, y1 = (int(v) for v in region)
        box = (max(0, x0), max(0, y0), min(width, x1), min(height, y1))
    if box[2] - box[0] < MIN_REGION_PX or box[3] - box[1] < MIN_REGION_PX:
        raise GradeNaoDetectada(
            f"{_where(source)}região {box} pequena demais para medir a grade",
            hint=f"a região precisa ter pelo menos {MIN_REGION_PX} px por lado",
            box=box,
            z_x=0.0,
            z_y=0.0,
        )
    return box, _gradient_maps(rgb), (width, height)


def _result(cls, mode, fits, size, warnings=()) -> GridResult:
    fx, fy = fits
    return GridResult(
        cls=cls,
        mode=mode,
        bx=fx.b,
        by=fy.b,
        phase_x=fx.phase,
        phase_y=fy.phase,
        z_x=fx.z,
        z_y=fy.z,
        n_cols=len(block_lattice(size[0], fx.b, fx.phase)[0]),
        n_rows=len(block_lattice(size[1], fy.b, fy.phase)[0]),
        warnings=tuple(warnings),
    )


def _evaluate_class(maps, box: Box, size: tuple[int, int], cls: GridClass) -> _Candidate:
    width, height = size
    priors = (width / cls.cells_x, cls.period_y * height / 1536.0)
    fits, reasons = [], []
    for axis, label in ((0, "x"), (1, "y")):
        sig, x0 = _profile(maps, axis, box)
        fit = _fit_prior_axis(sig, x0, priors[axis])
        fits.append(fit)
        if fit.z < Z_ACCEPT:
            reasons.append(f"z_{label}={fit.z:.1f} < {Z_ACCEPT:g}")
            continue
        dev = abs(fit.b / priors[axis] - 1.0)
        if dev >= PERIOD_TOL:
            reasons.append(f"período_{label} {dev * 100:.2f}% fora do prior")
            continue
        agree, required = _phase_agreement(maps, axis, box, fit.b, fit.phase)
        if agree < required:
            reasons.append(f"fase_{label}: {agree} janelas em acordo, mínimo {required}")
        ratio = _edge_ratio(sig, x0, fit.b, fit.phase)
        if ratio < EDGE_RATIO_MIN:
            reasons.append(f"controle_{label}: borda/miolo {ratio:.2f} < {EDGE_RATIO_MIN:g}")
    return _Candidate(cls, priors, (fits[0], fits[1]), reasons)


def _pick(accepted: list[_Candidate]) -> _Candidate:
    """Entre as classes aceitas, a mais grossa cujo S supera o do seu harmônico mais fino."""
    ordered = sorted(accepted, key=lambda c: -c.priors[0])
    for i, coarse in enumerate(ordered):
        finer = [
            f
            for f in ordered[i + 1 :]
            if round(coarse.priors[0] / f.priors[0]) >= 2
            and abs(coarse.priors[0] / f.priors[0] / round(coarse.priors[0] / f.priors[0]) - 1) < 0.03
        ]
        if all(_strength_ratio(coarse, f) >= COARSE_Q for f in finer):
            return coarse
    return ordered[-1]


def _strength_ratio(coarse: _Candidate, fine: _Candidate) -> float:
    return float(
        np.mean([coarse.fits[a].strength / max(fine.fits[a].strength, 1e-12) for a in (0, 1)])
    )


def detect_grid(
    rgb: np.ndarray,
    *,
    classes: list[GridClass] | None = None,
    region: Box | None = None,
    source: str = "",
) -> GridResult:
    """Detecta a grade de blocos de `rgb` (H, W, 3 uint8).

    `classes=None` usa as duas classes do projeto (modo `prior`); `classes=[]` é o caso sem
    prior (busca livre 4-24 px, `z >= 10`). `region` restringe a análise ao sujeito.
    Levanta `GradeNaoDetectada` (com `details["z_x"]`, `details["z_y"]`) ou, se a grade só
    existe com bloco < 4 px, `ResolucaoInsuficiente`.
    """
    box, maps, size = _prepare(rgb, region, source)
    classes = load_grid_classes() if classes is None else classes
    if not classes:
        return _detect_free(maps, box, size, FREE_RANGE, "free", source)

    candidates = [_evaluate_class(maps, box, size, c) for c in classes]
    accepted = [c for c in candidates if not c.reasons]
    if not accepted:
        best = max(candidates, key=lambda c: c.z_min)
        raise GradeNaoDetectada(
            f"{_where(source)}nenhuma classe de grade confirmada (melhor: {best.cls.name}: "
            f"{'; '.join(best.reasons)})",
            hint="se um objeto tem grade própria, use detect_grid_local com a caixa dele",
            cls=best.cls.name,
            z_x=best.fits[0].z,
            z_y=best.fits[1].z,
            b_x=best.fits[0].b,
            b_y=best.fits[1].b,
            reasons=tuple(best.reasons),
        )
    chosen = _pick(accepted)
    fx, fy = chosen.fits
    if min(fx.b, fy.b) < MIN_BLOCK_PX:
        raise ResolucaoInsuficiente(
            f"{_where(source)}bloco de {min(fx.b, fy.b):.2f} px (< {MIN_BLOCK_PX:g} px) na classe {chosen.cls.name}",
            hint="gere a imagem em resolução maior (o bloco precisa de pelo menos 4 px)",
            cls=chosen.cls.name,
            b_x=fx.b,
            b_y=fy.b,
        )
    warnings = []
    if chosen.z_min < Z_CLEAN:
        warnings.append(f"Z_BAIXO: z_x={fx.z:.1f}, z_y={fy.z:.1f} (< {Z_CLEAN:g}); confira a grade")
    off = abs(_wrap(fx.phase, fx.b))
    if off > PHASE_PRIOR_TOL:
        warnings.append(f"FASE_X_FORA_DO_PRIOR: fase x a {off:.2f} px da borda esquerda (> {PHASE_PRIOR_TOL:g})")
    return _result(chosen.cls.name, "prior", chosen.fits, size, warnings)


def _detect_free(maps, box: Box, size, period_range, mode: str, source: str) -> GridResult:
    profiles = [_profile(maps, axis, box) for axis in (0, 1)]
    fits = [_fit_free_axis(sig, x0, *period_range) for sig, x0 in profiles]
    z = [f.z if f is not None else 0.0 for f in fits]
    warnings: list[str] = []
    if any(f is None for f in fits):
        ok = False
    elif min(z) >= Z_FREE:
        ok = True
    elif mode == "free":
        fx, fy = fits[0], fits[1]
        square_ok = abs(fx.b / fy.b - 1.0) <= FREE_SQUARE_TOL
        z_ok = max(z) >= Z_FREE_MAX and min(z) >= Z_FREE_MIN and sum(z) >= Z_FREE_SUM
        edge_ok = min(
            _edge_ratio(profiles[0][0], profiles[0][1], fx.b, fx.phase),
            _edge_ratio(profiles[1][0], profiles[1][1], fy.b, fy.phase),
        ) >= FREE_EDGE_MIN
        ok = square_ok and z_ok and edge_ok
        if ok:
            warnings.append(f"Z_BAIXO: z_x={z[0]:.1f}, z_y={z[1]:.1f} (< {Z_FREE:g}; grade quadrada confirmada)")
    else:
        ok = False
    if not ok:
        raise GradeNaoDetectada(
            f"{_where(source)}sem grade na busca {mode} ({period_range[0]:g}-{period_range[1]:g} px): "
            f"z_x={z[0]:.1f}, z_y={z[1]:.1f} (mínimo {Z_FREE:g})",
            hint="confira a região do sujeito ou use um prior de classe",
            z_x=z[0],
            z_y=z[1],
            b_x=fits[0].b if fits[0] else None,
            b_y=fits[1].b if fits[1] else None,
        )
    return _result(None, mode, (fits[0], fits[1]), size, warnings)


def detect_grid_local(rgb: np.ndarray, bbox: Box, *, source: str = "") -> GridResult:
    """Grade própria de um objeto: busca livre 3,5-8,5 px dentro de `bbox` (`z >= 10`)."""
    box, maps, size = _prepare(rgb, bbox, source)
    return _detect_free(maps, box, size, LOCAL_RANGE, "local", source)
