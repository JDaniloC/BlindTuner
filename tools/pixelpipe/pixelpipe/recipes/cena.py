"""Receita `cena`: a ilustração cheia de uma cena animada (sem fundo magenta), na resolução de arte 180 x 320.

Um bloco do bruto vira um px, sem reamostrar. A paleta é da própria cena (até `colors` cores), não a do jogo.

Uma variação (a boca falando) é a edição da imagem base: com `base` e `region` (x, y, largura, altura em px de arte),
só o retângulo vem da edição, com a grade e a paleta da base. O gerador repinta de leve o resto do quadro, e trocar
a imagem inteira faria a cena tremer.
"""

import numpy as np
from PIL import Image

from pixelpipe.check_raw import SCENE_CANVAS
from pixelpipe.errors import ComponentesInesperados
from pixelpipe.grid import GridResult, detect_grid
from pixelpipe.io_utils import load_rgb, sha256_file
from pixelpipe.manifest import safe_output_path
from pixelpipe.palette import Palette, build_palette, quantize_rgb
from pixelpipe.recipes.common import (
    RecipeResult,
    RunContext,
    grid_record,
    load_or_new_manifest,
    palette_record,
    relative_to_root,
    tool_versions,
)
from pixelpipe.snap import snap_to_grid

CANVAS_W, CANVAS_H = SCENE_CANVAS  # 9:16; na tela de 720 x 1280 cada px de arte vira 4
COLORS = 64


def _grid(native: np.ndarray, name: str) -> GridResult:
    height, width = native.shape[:2]
    grid = detect_grid(native, classes=[], region=(0, 0, width, height), source=name)
    if (grid.n_cols, grid.n_rows) != (CANVAS_W, CANVAS_H):
        raise ComponentesInesperados(
            f"{name}: a cena tem {grid.n_cols}x{grid.n_rows} blocos; o quadro é {CANVAS_W}x{CANVAS_H}",
            hint="gere em 9:16 anexando um retrato aprovado, que fixa o tamanho do bloco",
        )
    return grid


def _quantized(rgb: np.ndarray, pal: Palette) -> np.ndarray:
    return pal.rgb()[quantize_rgb(rgb, pal)]


def _region(item: dict) -> tuple[int, int, int, int]:
    region = item.get("region")
    ok = isinstance(region, (list, tuple)) and len(region) == 4 and all(type(v) is int for v in region)
    if ok:
        x, y, w, h = region
        ok = x >= 0 and y >= 0 and w > 0 and h > 0 and x + w <= CANVAS_W and y + h <= CANVAS_H
    if not ok:
        raise ValueError(f"region deve ser [x, y, largura, altura] dentro de {CANVAS_W}x{CANVAS_H}; recebido {region!r}")
    return tuple(region)


def run(item: dict, ctx: RunContext) -> RecipeResult:
    colors = item.get("colors", COLORS)
    if type(colors) is not int or not 2 <= colors <= 64:
        raise ValueError(f"colors deve ser um inteiro de 2 a 64; recebido {colors!r}")
    manifest = load_or_new_manifest(ctx)
    if "output" in item:
        safe_output_path(ctx.out_dir, item["output"], manifest, asset_id=item["id"])  # caminho inseguro falha antes de ler qualquer imagem
    src = ctx.root / item["src"]
    base_src = ctx.root / item["base"] if item.get("base") else src
    if "region" in item and base_src == src:
        raise ValueError("region só vale com uma base diferente de src")
    region = _region(item) if base_src != src else None

    native = load_rgb(base_src)
    grid = _grid(native, base_src.name)
    base_rgb = snap_to_grid(native, grid)
    pal = build_palette({"cena": [base_rgb.reshape(-1, 3)]}, n=colors, system={}, restarts=1, name=f"scene_{item['id']}")
    picture = _quantized(base_rgb, pal)

    if region is not None:
        edit = load_rgb(src)
        if edit.shape != native.shape:
            raise ComponentesInesperados(
                f"{src.name}: {edit.shape[1]}x{edit.shape[0]}, mas a imagem base tem {native.shape[1]}x{native.shape[0]}",
                hint="gere a variação como EDIÇÃO da imagem base, no mesmo tamanho",
            )
        x, y, w, h = region
        picture = picture.copy()
        picture[y : y + h, x : x + w] = _quantized(snap_to_grid(edit, grid), pal)[y : y + h, x : x + w]

    frame = np.dstack([picture, np.full(picture.shape[:2], 255, dtype=np.uint8)]).astype(np.uint8)
    rel = item.get("output", f"scene/{item['id']}_{CANVAS_W}x{CANVAS_H}.png")
    target = safe_output_path(ctx.out_dir, rel, manifest, asset_id=item["id"])  # antes de qualquer escrita
    target.parent.mkdir(parents=True, exist_ok=True)
    Image.fromarray(frame, "RGBA").save(target, format="PNG")

    sources = [src] if base_src == src else [src, base_src]
    params = {"colors": colors, "canvas": [CANVAS_W, CANVAS_H]}
    if region is not None:
        params["region"] = list(region)
    entry = {
        "id": item["id"],
        "kind": "scene",
        "status": "candidate",
        "source": {
            "files": [{"path": relative_to_root(f, ctx.root), "sha256": sha256_file(f)} for f in sources],
            "grid": grid_record(grid),
        },
        "recipe": "cena",
        "params": params,
        "palette": palette_record(pal),
        "output": {"path": rel, "w": CANVAS_W, "h": CANVAS_H, "sha256": sha256_file(target)},
        "known_issues": [],
        "waiver": None,
        "tools": tool_versions(),
    }
    return RecipeResult(entries={item["id"]: entry}, files=[target], warnings=[])
