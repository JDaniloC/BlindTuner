"""Receita `bust`: o retrato grande das falas (cabeça e ombros), na resolução que o gerador desenhou.

Diferente do `portrait` (o medalhão 98 x 98 do HUD): um bloco do bruto vira um px, sem reamostrar, num quadro de
`CANVAS_W` x `CANVAS_H` com o busto rente à base. A paleta é da pessoa (até `colors` cores), não a do jogo.

Uma expressão é a edição da imagem neutra: com `base`, ela herda a grade e a paleta da neutra, e o rosto não treme
nem muda de cor de uma fala para outra.
"""

import numpy as np
from PIL import Image

from pixelpipe.background import estimate_bg, keyout
from pixelpipe.check_raw import BUST_CANVAS
from pixelpipe.errors import ComponentesInesperados, Warn
from pixelpipe.io_utils import load_rgb, sha256_file
from pixelpipe.manifest import safe_output_path
from pixelpipe.palette import build_palette, quantize_rgb
from pixelpipe.recipes.common import (
    Ingested,
    RecipeResult,
    RunContext,
    clean_magenta,
    grid_record,
    ingest_image,
    load_or_new_manifest,
    palette_record,
    peel_halo,
    relative_to_root,
    tool_versions,
)
from pixelpipe.recipes.portrait import _bust_masks
from pixelpipe.snap import snap_to_grid

CANVAS_W, CANVAS_H = BUST_CANVAS  # o que o gerador entrega a 1817 x 2272 (blocos de 11,36 px)
COLORS = 48


def _figure(rgb: np.ndarray, alpha: np.ndarray, name: str) -> tuple[np.ndarray, np.ndarray]:
    """`(cores limpas, máscara)` do busto, sem o halo do fundo e sem grãos soltos."""
    _, keep = _bust_masks(peel_halo(rgb, alpha), name, native_clipped=False)
    if keep[0].any():
        raise ComponentesInesperados(
            f"{name}: a figura toca o topo da imagem (cabeça cortada)",
            hint="regenere com margem livre acima da cabeça; só os ombros podem sair pela base",
        )
    return clean_magenta(rgb, keep), keep


def _snap_like(src, base: Ingested) -> tuple[np.ndarray, np.ndarray]:
    """`(cores, máscara)` de `src` lida na grade da imagem neutra."""
    native = load_rgb(src)
    if native.shape != base.native.shape:
        raise ComponentesInesperados(
            f"{src.name}: {native.shape[1]}x{native.shape[0]}, mas a imagem base tem {base.native.shape[1]}x{base.native.shape[0]}",
            hint="gere a expressão como EDIÇÃO da imagem base, no mesmo tamanho",
        )
    rgb = snap_to_grid(native, base.grid)
    return rgb, keyout(rgb, estimate_bg(native), grid=base.grid).alpha


def _place(rgba: np.ndarray, name: str) -> np.ndarray:
    """O busto no quadro: centrado como veio, com a última linha da figura na base."""
    alpha = rgba[..., 3] > 0
    rows, cols = np.flatnonzero(alpha.any(axis=1)), np.flatnonzero(alpha.any(axis=0))
    shift = (CANVAS_W - rgba.shape[1]) // 2
    height, left, right = int(rows[-1] - rows[0]) + 1, int(cols[0]) + shift, int(cols[-1]) + shift
    if height > CANVAS_H or left < 0 or right >= CANVAS_W:
        raise ComponentesInesperados(
            f"{name}: a figura tem {cols[-1] - cols[0] + 1}x{height} blocos e não cabe no quadro {CANVAS_W}x{CANVAS_H}",
            hint="regenere com pixels maiores (anexe um retrato aprovado como referência de estilo)",
        )
    out = np.zeros((CANVAS_H, CANVAS_W, 4), dtype=np.uint8)
    out[CANVAS_H - height :, left : right + 1] = rgba[rows[0] : rows[-1] + 1, cols[0] : cols[-1] + 1]
    return out


def run(item: dict, ctx: RunContext) -> RecipeResult:
    colors = item.get("colors", COLORS)
    if type(colors) is not int or not 2 <= colors <= 64:
        raise ValueError(f"colors deve ser um inteiro de 2 a 64; recebido {colors!r}")
    manifest = load_or_new_manifest(ctx)
    if "output" in item:
        safe_output_path(ctx.out_dir, item["output"], manifest, asset_id=item["id"])  # caminho inseguro falha antes de ler qualquer imagem
    src = ctx.root / item["src"]
    base_src = ctx.root / item["base"] if item.get("base") else src
    base = ingest_image(base_src, item, free_search=True)
    warnings: list[Warn] = list(base.warnings)
    base_rgb, base_alpha = _figure(base.rgb, base.alpha, base_src.name)
    rgb, alpha = (base_rgb, base_alpha) if base_src == src else _figure(*_snap_like(src, base), src.name)

    pal = build_palette({"busto": [base_rgb[base_alpha]]}, n=colors, system={}, restarts=1, name=f"bust_{item['id']}")
    rgba = np.zeros(rgb.shape[:2] + (4,), dtype=np.uint8)
    rgba[alpha, :3] = pal.rgb()[quantize_rgb(rgb, pal)][alpha]
    rgba[alpha, 3] = 255
    frame = _place(rgba, src.name)

    rel = item.get("output", f"character/bust_{item['id']}_{CANVAS_W}x{CANVAS_H}.png")
    target = safe_output_path(ctx.out_dir, rel, manifest, asset_id=item["id"])  # antes de qualquer escrita
    target.parent.mkdir(parents=True, exist_ok=True)
    Image.fromarray(frame, "RGBA").save(target, format="PNG")

    sources = [src] if base_src == src else [src, base_src]
    entry = {
        "id": item["id"],
        "kind": "bust",
        "status": "candidate",
        "source": {
            "files": [{"path": relative_to_root(f, ctx.root), "sha256": sha256_file(f)} for f in sources],
            "grid": grid_record(base.grid),
        },
        "recipe": "bust",
        "params": {"colors": colors, "canvas": [CANVAS_W, CANVAS_H], "grid_fallback": item.get("grid_fallback", "none")},
        "palette": palette_record(pal),
        "output": {"path": rel, "w": CANVAS_W, "h": CANVAS_H, "sha256": sha256_file(target)},
        "known_issues": [],
        "waiver": None,
        "tools": tool_versions(),
    }
    return RecipeResult(entries={item["id"]: entry}, files=[target], warnings=warnings)
