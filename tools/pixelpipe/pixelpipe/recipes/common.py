"""Peças comuns às receitas: contexto de execução, resultado e a ingestão S1-S3 de uma imagem."""

import platform
import re
from dataclasses import dataclass
from pathlib import Path

import numpy as np
import PIL
import scipy

from scipy import ndimage as ndi
import pixelpipe
from pixelpipe.background import BgModel, drop_edge_frame, estimate_bg, keyout
from pixelpipe.color import hex_to_rgb
from pixelpipe.errors import EscalaIndefinida, GradeNaoDetectada, Warn
from pixelpipe.grid import GridResult, block_lattice, detect_grid, detect_grid_local
from pixelpipe.io_utils import load_rgb
from pixelpipe.manifest import load_manifest, new_manifest
from pixelpipe.palette import Palette
from pixelpipe.snap import snap_to_grid

GRID_FALLBACKS = ("none", "local", "area_placeholder")
COARSE_SCALE = 2 / 3  # a grade grossa (~11,5 px) vira ~7,6 px de sprite por bloco
RECOLOR_TOL = 14  # por canal: cobre o ruído do JPEG num material liso sem alcançar o material vizinho
HEX_COLOR = re.compile(r"#[0-9A-Fa-f]{6}")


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


def grid_warn(text: str) -> Warn:
    """Aviso de grade (`CODIGO: mensagem`, como `GridResult.warnings` os entrega) como `Warn`."""
    code, _, message = text.partition(":")
    return Warn(code.strip(), message.strip())


def relative_to_root(path: Path, root: Path) -> str:
    """`path` relativo à raiz do repositório (posix); fora dela, o próprio caminho."""
    try:
        return path.resolve().relative_to(root.resolve()).as_posix()
    except ValueError:
        return path.as_posix()


def grid_record(grid: GridResult) -> dict:
    """O bloco `source.grid` de uma entrada de manifest."""
    return {
        "cls": grid.cls,
        "mode": grid.mode,
        "bx": float(round(grid.bx, 4)),
        "by": float(round(grid.by, 4)),
        "z_x": float(round(grid.z_x, 1)),
        "z_y": float(round(grid.z_y, 1)),
    }


def palette_record(pal: Palette) -> dict:
    """O bloco `palette` de uma entrada de manifest."""
    return {"name": pal.name, "version": pal.version, "sha256": pal.sha256()}


def tool_versions() -> dict[str, str]:
    """Versões das ferramentas que gravam a imagem, para toda entrada de manifest (reprodutibilidade)."""
    return {
        "python": platform.python_version(),
        "pillow": PIL.__version__,
        "numpy": np.__version__,
        "scipy": scipy.__version__,
        "pixelpipe": pixelpipe.__version__,
    }


def target_height_px(item: dict) -> int | None:
    """Altura de saída do sujeito (`height_px` do item ou de `item["target"]`); None se não foi pedida."""
    target = item.get("target")
    value = item.get("height_px", target.get("height_px") if isinstance(target, dict) else None)
    if value is None:
        return None
    if isinstance(value, bool) or not isinstance(value, (int, float)) or value < 1 or value != int(value):
        raise ValueError(f"height_px deve ser um inteiro >= 1; recebido {value!r}")
    return int(value)


def _subject_box(native: np.ndarray, bg: BgModel) -> tuple[int, int, int, int] | None:
    """Caixa `(x0, y0, x1, y1)` da figura (keyout em resolução cheia, sem moldura fina), ou None se não há sujeito."""
    alpha = drop_edge_frame(keyout(native, bg).alpha)
    rows, cols = np.flatnonzero(alpha.any(axis=1)), np.flatnonzero(alpha.any(axis=0))
    if rows.size == 0:
        return None
    return int(cols[0]), int(rows[0]), int(cols[-1]) + 1, int(rows[-1]) + 1


def _interval_weights(length: int, starts: np.ndarray, ends: np.ndarray) -> np.ndarray:
    """(n_blocos, length): área de cada pixel dentro de cada intervalo `[start, end)`."""
    px = np.arange(length, dtype=np.float32)
    lo = np.maximum(starts.astype(np.float32)[:, None], px[None, :])
    hi = np.minimum(ends.astype(np.float32)[:, None], px[None, :] + 1.0)
    return np.clip(hi - lo, 0.0, None)


def _area_ingest(native: np.ndarray, bg: BgModel, name: str, item: dict, cause: GradeNaoDetectada) -> Ingested:
    """Último recurso (`area_placeholder`): reduz a imagem por área para `height_px` linhas de sujeito.

    Cada bloco recebe a média das cores do sujeito sob ele (o fundo não entra: nada de halo);
    a figura é o bloco com >= 50% de sujeito. A grade devolvida tem `mode == "area"`.
    """
    height_px = target_height_px(item)
    if height_px is None:
        raise GradeNaoDetectada(
            cause.message,
            hint="grid_fallback 'area_placeholder' precisa de height_px (altura do sujeito em px) para saber o tamanho de saída",
            **cause.details,
        ) from cause
    ko = keyout(native, bg)
    rows, cols = np.flatnonzero(ko.alpha.any(axis=1)), np.flatnonzero(ko.alpha.any(axis=0))
    if rows.size == 0:
        raise cause
    top, left, subject_h = int(rows[0]), int(cols[0]), int(rows[-1]) + 1 - int(rows[0])
    block = subject_h / height_px
    if block < 1.0:
        raise ValueError(f"{name}: height_px={height_px} é maior que o sujeito ({subject_h} px); o fallback só reduz")
    height, width = native.shape[:2]
    ys, xs = block_lattice(height, block, top % block), block_lattice(width, block, left % block)
    wy, wx = _interval_weights(height, *ys), _interval_weights(width, *xs).T
    mask = ko.alpha.astype(np.float32)
    area = wy @ mask @ wx
    colors = np.stack([wy @ (mask * native[..., c]) @ wx for c in range(3)], axis=-1)
    rgb = np.where(area[..., None] > 0, colors / np.maximum(area[..., None], 1e-6), np.array(bg.color, dtype=np.float32))
    alpha = area >= 0.5 * block * block
    grid = GridResult(None, "area", block, block, left % block, top % block, 0.0, 0.0, len(xs[0]), len(ys[0]))
    warnings = list(ko.warnings) + [
        Warn(
            "GRADE_AUSENTE_PLACEHOLDER",
            f"{name}: sem grade de blocos ({cause.message.splitlines()[0]}); reduzido por área para {height_px} px de altura; asset marcado placeholder",
        )
    ]
    return Ingested(rgb=np.rint(rgb).astype(np.uint8), grid=grid, bg=bg, native=native, alpha=alpha, warnings=warnings)


def ingest_image(path: Path, item: dict, *, free_search: bool = False) -> Ingested:
    """S1-S3: lê o RGB, detecta a grade (prior das classes), faz o snap e o keyout.

    `free_search=True` (props, cuja grade o agente não controla) tenta, depois do prior, a busca livre
    restrita à caixa do sujeito (`z >= 10`). Se ainda não há grade, vale `item["grid_fallback"]`
    (padrão `"none"`): `"none"` deixa subir a `GradeNaoDetectada`; `"local"` usa a grade própria da figura
    (3,5-8,5 px); `"area_placeholder"` reduz por área até `height_px` e o resultado tem `grid.mode == "area"`.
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
        box = _subject_box(native, bg)
        grid = None
        if free_search and box is not None:
            try:
                grid = detect_grid(native, classes=[], region=box, source=path.name)
            except GradeNaoDetectada:
                pass
        if grid is None:
            if fallback == "none" or box is None:
                raise err
            if fallback == "area_placeholder":
                return _area_ingest(native, bg, path.name, item, err)
            grid = detect_grid_local(native, box, source=path.name)
    rgb = snap_to_grid(native, grid)
    ko = keyout(rgb, bg, grid=grid)
    warnings = [grid_warn(w) for w in grid.warnings] + list(ko.warnings)
    return Ingested(rgb=rgb, grid=grid, bg=bg, native=native, alpha=ko.alpha, warnings=warnings)


def auto_scale(grid: GridResult) -> float:
    """Escala de saída `auto`: grade grossa x 2/3, fina x 1. Sem classe (grade livre/local), não há `auto`."""
    if grid.cls == "grossa":
        return COARSE_SCALE
    if grid.cls == "fina":
        return 1.0
    raise EscalaIndefinida(
        f"a grade medida (modo {grid.mode}, bloco {grid.bx:.2f}x{grid.by:.2f} px) não pertence a uma classe do projeto: não há escala `auto`",
        hint="informe a escala do item: height_px (props) ou scale numérico (saída por bloco, ex.: 1.0)",
        mode=grid.mode,
    )


def load_or_new_manifest(ctx: RunContext) -> dict:
    """Manifest de `out_dir` (para validar caminhos) ou um vazio, se ainda não existe."""
    path = ctx.out_dir / "manifest.json"
    return load_manifest(path) if path.is_file() else new_manifest(ctx.palette)


MAGENTA_EXCESS = 60  # vermelho e azul acima do verde por mais que isto: resto do fundo


def _tinted(rgb: np.ndarray) -> np.ndarray:
    """Blocos puxados para o magenta do fundo (vermelho e azul bem acima do verde)."""
    channels = rgb.astype(np.int16)
    return (channels[..., 0] - channels[..., 1] > MAGENTA_EXCESS) & (channels[..., 2] - channels[..., 1] > MAGENTA_EXCESS)


def peel_halo(rgb: np.ndarray, alpha: np.ndarray) -> np.ndarray:
    """`alpha` sem o brilho magenta em volta da figura: os blocos puxados para o fundo que se ligam a
    ele (em 8 direções). O que está preso dentro do contorno fica, e `clean_magenta` o repinta."""
    outside = ndi.binary_propagation(~alpha, structure=np.ones((3, 3), dtype=bool), mask=~alpha | _tinted(rgb))
    return alpha & ~outside


def recolor_rgb(rgb: np.ndarray, mapping: dict[str, str], tol: int) -> np.ndarray:
    """Todo bloco a até `tol` (por canal) de uma cor de origem vira a cor de destino; a origem mais
    próxima ganha. Serve para igualar um material que o gerador desviou de uma imagem para outra."""
    sources = np.array([hex_to_rgb(k) for k in mapping], dtype=np.int16)
    targets = np.array([hex_to_rgb(v) for v in mapping.values()], dtype=np.uint8)
    distance = np.abs(rgb[..., None, :].astype(np.int16) - sources).max(axis=-1)
    nearest = distance.argmin(axis=-1)
    hit = distance.min(axis=-1) <= tol
    out = rgb.copy()
    out[hit] = targets[nearest[hit]]
    return out


def cleanup_options(item: dict) -> tuple[bool, dict[str, str], int]:
    """`(peel_halo, recolor, recolor_tol)` do item do lote, validados."""
    peel, mapping, tol = item.get("peel_halo", False), item.get("recolor", {}), item.get("recolor_tol", RECOLOR_TOL)
    if not isinstance(peel, bool):
        raise ValueError(f"peel_halo {peel!r} inválido; use true ou false")
    if not isinstance(mapping, dict) or not all(isinstance(v, str) and HEX_COLOR.fullmatch(v) for pair in mapping.items() for v in pair):
        raise ValueError(f"recolor {mapping!r} inválido; use {{\"#RRGGBB\" de origem: \"#RRGGBB\" de destino}}")
    if type(tol) is not int or not 0 <= tol <= 255:
        raise ValueError(f"recolor_tol {tol!r} inválido; use um inteiro de 0 a 255")
    return peel, mapping, tol


def cleanup_params(peel: bool, mapping: dict[str, str], tol: int) -> dict:
    """Só o que foi ligado entra no manifest: as entradas antigas não mudam."""
    return {**({"peel_halo": True} if peel else {}), **({"recolor": dict(mapping), "recolor_tol": tol} if mapping else {})}


def clean_magenta(rgb: np.ndarray, alpha: np.ndarray) -> np.ndarray:
    """O que sobrou do fundo dentro da figura (preso entre fios de cabelo ou misturado na borda) assume
    a cor limpa mais próxima: sem isto ele aparece como pontos vermelhos."""
    tinted = alpha & _tinted(rgb)
    clean = alpha & ~tinted
    if not tinted.any() or not clean.any():
        return rgb
    rows, cols = ndi.distance_transform_edt(~clean, return_distances=False, return_indices=True)
    out = rgb.copy()
    out[tinted] = rgb[rows[tinted], cols[tinted]]
    return out
