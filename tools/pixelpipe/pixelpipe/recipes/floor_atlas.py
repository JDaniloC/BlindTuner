"""Receita `floor_atlas`: ladrilhos 64x32 do piso das cenas de vídeo, limpos e empacotados num atlas de 8 colunas.

Por fonte: grade -> snap -> malha isométrica (uma vez por câmera) -> amostra dos ladrilhos listados ->
descarta o anel herdado da IA -> inpaint do marcador/`×` (só nos de `inpaint`) -> achata a luz -> classe de luz -> QA de cor estranha.
Depois, com a paleta: quantiza, redesenha o contorno de 1 px, repete o QA, tira os duplicados e empacota.
"""

import json
from dataclasses import dataclass
from pathlib import Path

import numpy as np
import PIL
import scipy
from PIL import Image

from pixelpipe.errors import AtlasVazio, EscopoDoManifest, Warn
from pixelpipe.floor import (
    ATLAS_COLS,
    DEDUPE_MAE,
    LIGHT_TARGETS,
    TILE_H,
    TILE_W,
    Lattice,
    classify_light,
    dedupe,
    discard_border,
    fit_lattice,
    flatten_light,
    inpaint_overlays,
    is_anomalous,
    normalize_light,
    pack_atlas,
    quantize_tile,
    sample_tile,
)
from pixelpipe.grid import detect_grid
from pixelpipe.io_utils import load_rgb, sha256_file
from pixelpipe.manifest import safe_output_path
from pixelpipe.recipes.common import RecipeResult, RunContext, load_or_new_manifest
from pixelpipe.snap import snap_to_grid

DEFAULT_OUTPUT = "tilemap/floor_wood_atlas_64x32.png"
SOURCES_FILE = Path(__file__).resolve().parents[2] / "data" / "floor_sources.json"
CLASS_ORDER = tuple(LIGHT_TARGETS)  # dark, mid, light


@dataclass(frozen=True)
class PreparedTile:
    """Ladrilho já limpo e com a luz normalizada, ainda em cores da imagem (antes da paleta)."""

    source: str
    row: int
    col: int
    rgb: np.ndarray  # (32, 64, 3) uint8
    mask: np.ndarray  # (32, 64) bool: o losango de 1024 px
    light_class: str


@dataclass(frozen=True)
class Prepared:
    tiles: list[PreparedTile]
    sources: list[dict]  # `{id, camera, path, sha256}` de cada fonte lida
    lattices: dict[str, Lattice]
    warnings: list[Warn]
    rejected: int  # reprovados pelo QA antes da paleta


def _relative(path: Path, root: Path) -> str:
    try:
        return path.resolve().relative_to(root.resolve()).as_posix()
    except ValueError:
        return path.as_posix()


def _load_table(item: dict, ctx: RunContext) -> dict:
    path = Path(item["sources_file"]) if item.get("sources_file") else SOURCES_FILE
    path = path if path.is_absolute() else ctx.root / path
    if not path.is_file():
        raise FileNotFoundError(f"lista de fontes de piso ausente: {path}")
    return json.loads(path.read_text(encoding="utf-8"))["sources"]


def _pairs(spec: dict, key: str) -> list[tuple[int, int]]:
    return [(int(r), int(c)) for r, c in spec.get(key, [])]


def _warn(text: str) -> Warn:
    code, _, message = text.partition(":")
    return Warn(code.strip(), message.strip())


def prepare(item: dict, ctx: RunContext) -> Prepared:
    """Lê as fontes de `item["sources"]` (ids de `floor_sources.json`) e devolve os ladrilhos limpos, sem paleta."""
    table = _load_table(item, ctx)
    ids = list(item.get("sources", table))
    missing = [i for i in ids if i not in table]
    if missing:
        raise EscopoDoManifest(
            f"fonte de piso fora de floor_sources.json: {', '.join(missing)}",
            hint=f"ids conhecidos: {', '.join(sorted(table))}; acrescente a fonte (file, camera, clean, inpaint) ao arquivo",
        )
    raw_dir = Path(item["raw_dir"]) if item.get("raw_dir") else ctx.root / "art_in" / ctx.work_dir.name / "raw"
    raw_dir = raw_dir if raw_dir.is_absolute() else ctx.root / raw_dir

    tiles: list[PreparedTile] = []
    sources: list[dict] = []
    lattices: dict[str, Lattice] = {}
    warnings: list[Warn] = []
    rejected = 0
    for sid in ids:
        spec = table[sid]
        path = raw_dir / spec["file"]
        if not path.is_file():
            raise FileNotFoundError(f"fonte de piso {sid!r}: arquivo ausente: {path}")
        rgb = load_rgb(path)
        grid = detect_grid(rgb, source=path.name)
        warnings += [_warn(w) for w in grid.warnings]
        native = snap_to_grid(rgb, grid)
        camera = spec["camera"]
        if camera not in lattices:  # a malha é calibrada uma vez por câmera e reaproveitada (mesma fase, sem refitar)
            lattices[camera] = fit_lattice(native)
        sources.append({"id": sid, "camera": camera, "path": _relative(path, ctx.root), "sha256": sha256_file(path)})

        inpaint = _pairs(spec, "inpaint")
        for row, col in dict.fromkeys(_pairs(spec, "clean") + inpaint):
            tile, mask = sample_tile(native, lattices[camera], row, col)
            if int(mask.sum()) != TILE_W * TILE_H // 2:
                warnings.append(Warn("LADRILHO_FORA_DA_IMAGEM", f"{sid} [{row},{col}] não cabe inteiro na imagem; ignorado"))
                continue
            tile = discard_border(tile, mask)
            if (row, col) in inpaint:
                tile = inpaint_overlays(tile, mask)
            tile = flatten_light(tile, mask)
            light_class = classify_light(tile, mask)
            tile = normalize_light(tile, mask)
            if is_anomalous(tile, mask):
                warnings.append(Warn("LADRILHO_ANOMALO", f"{sid} [{row},{col}]: cor estranha no ladrilho (móvel, personagem?); rejeitado"))
                rejected += 1
                continue
            tiles.append(PreparedTile(sid, row, col, tile, mask, light_class))
    return Prepared(tiles=tiles, sources=sources, lattices=lattices, warnings=warnings, rejected=rejected)


def _target(item: dict, ctx: RunContext) -> tuple[str, Path]:
    rel = item.get("output", DEFAULT_OUTPUT)
    return rel, safe_output_path(ctx.out_dir, rel, load_or_new_manifest(ctx))


def build(item: dict, ctx: RunContext, prepared: Prepared) -> RecipeResult:
    """Paleta, contorno, QA, dedupe e atlas dos ladrilhos de `prepare`; `AtlasVazio` se nenhum sobrevive."""
    pal = ctx.palette
    rel, target = _target(item, ctx)  # antes de qualquer escrita
    warnings = list(prepared.warnings)

    finals: list[tuple[PreparedTile, np.ndarray]] = []
    rejected = prepared.rejected
    for t in prepared.tiles:
        q = quantize_tile(t.rgb, t.mask, pal)
        if is_anomalous(q, t.mask):
            warnings.append(Warn("LADRILHO_ANOMALO", f"{t.source} [{t.row},{t.col}]: cor estranha depois da paleta; rejeitado"))
            rejected += 1
            continue
        finals.append((t, q))
    if not finals:
        raise AtlasVazio(
            f"nenhum ladrilho utilizável ({rejected} reprovados pelo QA de cor, {len(prepared.tiles)} chegaram à paleta)",
            hint="confira as listas clean/inpaint de cada fonte em floor_sources.json (móvel, personagem ou marcador não listado em inpaint)",
            rejected=rejected,
        )

    rgba = [np.dstack([q, np.where(t.mask, 255, 0).astype(np.uint8)]) for t, q in finals]
    keep = dedupe(rgba, DEDUPE_MAE)
    kept = sorted((finals[i] for i in keep), key=lambda tq: CLASS_ORDER.index(tq[0].light_class))  # estável: dark, mid, light
    atlas, index = pack_atlas([q for _, q in kept], [t.mask for t, _ in kept], ATLAS_COLS)

    target.parent.mkdir(parents=True, exist_ok=True)
    Image.fromarray(atlas, "RGBA").save(target, format="PNG")

    height, width = atlas.shape[:2]
    entry_id = item.get("id", "floor_wood_atlas")
    entry = {
        "id": entry_id,
        "kind": "floor_atlas",
        "status": "candidate",
        "source": {"files": [{k: s[k] for k in ("id", "camera", "path", "sha256")} for s in prepared.sources]},
        "recipe": "floor_atlas",
        "params": {
            "sources": [s["id"] for s in prepared.sources],
            "cols": ATLAS_COLS,
            "light_targets": dict(LIGHT_TARGETS),
            "mae_min": DEDUPE_MAE,
            "lattices": {
                cam: {"top": [round(v, 2) for v in lat.top], "u": [round(v, 2) for v in lat.u], "v": [round(v, 2) for v in lat.v]}
                for cam, lat in prepared.lattices.items()
            },
            "qa": {
                "candidates": len(prepared.tiles) + prepared.rejected,
                "anomalous": rejected,
                "duplicates": len(finals) - len(keep),
                "kept": len(kept),
            },
        },
        "palette": {"name": pal.name, "version": pal.version, "sha256": pal.sha256()},
        "output": {"path": rel, "w": width, "h": height, "tile_w": TILE_W, "tile_h": TILE_H, "cols": ATLAS_COLS, "sha256": sha256_file(target)},
        "tiles": [
            {"col": ix["col"], "row": ix["row"], "light_class": t.light_class, "origin": {"source": t.source, "tile": [t.row, t.col]}}
            for ix, (t, _) in zip(index, kept)
        ],
        "known_issues": [],
        "waiver": None,
        "tools": {"pillow": PIL.__version__, "numpy": np.__version__, "scipy": scipy.__version__},
    }
    return RecipeResult(entries={entry_id: entry}, files=[target], warnings=warnings)


def run(item: dict, ctx: RunContext) -> RecipeResult:
    _target(item, ctx)  # caminho inseguro falha antes de ler qualquer imagem
    return build(item, ctx, prepare(item, ctx))
