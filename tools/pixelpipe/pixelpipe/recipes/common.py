"""Peças comuns às receitas: contexto de execução, resultado e a ingestão S1-S3 de uma imagem."""

from dataclasses import dataclass
from pathlib import Path

import numpy as np

from pixelpipe.background import BgModel, estimate_bg, keyout
from pixelpipe.errors import GradeNaoDetectada, Warn
from pixelpipe.grid import GridResult, detect_grid, detect_grid_local
from pixelpipe.io_utils import load_rgb
from pixelpipe.manifest import load_manifest, new_manifest
from pixelpipe.palette import Palette
from pixelpipe.snap import snap_to_grid

GRID_FALLBACKS = ("none", "local", "area_placeholder")
COARSE_SCALE = 2 / 3  # a grade grossa (~11,5 px) vira ~7,6 px de sprite por bloco


@dataclass(frozen=True)
class RunContext:
    """`root` = raiz do repositório; `out_dir` = `<root>/godot/assets/sprites/pipeline`;
    `work_dir` = `<root>/art_work/<lote>`; imagens brutas em `<root>/art_in/<lote>/raw/`."""

    root: Path
    palette: Palette
    out_dir: Path
    work_dir: Path
    corpus: Path | None


@dataclass(frozen=True)
class RecipeResult:
    entries: dict[str, dict]
    files: list[Path]
    warnings: list[Warn]


@dataclass(frozen=True)
class Ingested:
    rgb: np.ndarray  # (n_rows, n_cols, 3) uint8: um pixel por bloco
    grid: GridResult
    bg: BgModel
    native: np.ndarray  # a imagem cheia
    alpha: np.ndarray  # bool (n_rows, n_cols): True = figura
    warnings: list[Warn]


def _grid_warn(text: str) -> Warn:
    code, _, message = text.partition(":")
    return Warn(code.strip(), message.strip())


def _local_grid(native: np.ndarray, bg: BgModel, name: str) -> GridResult | None:
    """Grade própria da figura (caixa do sujeito por keyout em resolução cheia), ou None se não há sujeito."""
    alpha = keyout(native, bg).alpha
    rows, cols = np.flatnonzero(alpha.any(axis=1)), np.flatnonzero(alpha.any(axis=0))
    if rows.size == 0:
        return None
    return detect_grid_local(native, (int(cols[0]), int(rows[0]), int(cols[-1]) + 1, int(rows[-1]) + 1), source=name)


def ingest_image(path: Path, item: dict) -> Ingested:
    """S1-S3: lê o RGB, detecta a grade (prior, sem busca livre), faz o snap e o keyout.

    `item["grid_fallback"]` (padrão `"none"`): com `"none"` a `GradeNaoDetectada` sobe; com
    `"local"` tenta a grade própria da figura; `"area_placeholder"` ainda não existe.
    """
    path = Path(path)
    fallback = item.get("grid_fallback", "none")
    if fallback not in GRID_FALLBACKS:
        raise ValueError(f"grid_fallback deve ser um de {GRID_FALLBACKS}; recebido {fallback!r}")
    native = load_rgb(path)
    bg = estimate_bg(native)
    try:
        grid = detect_grid(native, source=path.name)
    except GradeNaoDetectada as err:
        if fallback == "none":
            raise
        if fallback == "area_placeholder":
            raise NotImplementedError("grid_fallback 'area_placeholder' será implementado na Task 13") from err
        grid = _local_grid(native, bg, path.name)
        if grid is None:
            raise err
    rgb = snap_to_grid(native, grid)
    ko = keyout(rgb, bg, grid=grid)
    warnings = [_grid_warn(w) for w in grid.warnings] + list(ko.warnings)
    return Ingested(rgb=rgb, grid=grid, bg=bg, native=native, alpha=ko.alpha, warnings=warnings)


def auto_scale(grid: GridResult) -> float:
    """Escala de saída `auto`: grade grossa x 2/3, demais classes x 1."""
    return COARSE_SCALE if grid.cls == "grossa" else 1.0


def load_or_new_manifest(ctx: RunContext) -> dict:
    """Manifest de `out_dir` (para validar caminhos) ou um vazio, se ainda não existe."""
    path = ctx.out_dir / "manifest.json"
    return load_manifest(path) if path.is_file() else new_manifest(ctx.palette)
