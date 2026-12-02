"""Receita `prop`: um móvel por imagem, fundo magenta chapado, reescalado para `height_px` de sujeito.

S1-S3 (prior; senão busca livre na região do sujeito) -> recorte do sujeito -> paleta -> moda de bloco com
escala `height_px / altura do sujeito em blocos` -> contorno redesenhado -> órfãos fora -> bbox + 1 px de margem.
"""

from pathlib import Path

import numpy as np
from PIL import Image

from pixelpipe.color import hex_to_rgb
from pixelpipe.errors import ComponentesInesperados, Warn
from pixelpipe.io_utils import sha256_file
from pixelpipe.manifest import safe_output_path
from pixelpipe.outline import add_outline, defringe, drop_orphans
from pixelpipe.palette import normalize_outline, quantize_rgb
from pixelpipe.recipes.common import (
    RecipeResult,
    RunContext,
    auto_scale,
    ingest_image,
    load_or_new_manifest,
    target_height_px,
    tool_versions,
)
from pixelpipe.resample import block_mode_resample
from pixelpipe.segment import significant_components

MARGIN = 1  # px transparentes em volta do sujeito (convenção dos estáticos atuais)


def _relative(path: Path, root: Path) -> str:
    try:
        return path.resolve().relative_to(root.resolve()).as_posix()
    except ValueError:
        return path.as_posix()


def _bbox(alpha: np.ndarray) -> tuple[int, int, int, int]:
    rows, cols = np.flatnonzero(alpha.any(axis=1)), np.flatnonzero(alpha.any(axis=0))
    return int(rows[0]), int(rows[-1]) + 1, int(cols[0]), int(cols[-1]) + 1


def _subject_mask(alpha: np.ndarray, name: str) -> np.ndarray:
    """A figura única do adereço: a maior componente. Segundo objeto (>= 5% da maior) ou corte pela borda são erros.

    Grãos soltos abaixo de 5% da maior componente saem da máscara, para não inflar a altura em blocos
    (`scale = height_px / subject_blocks`) nem entrar no PNG.
    """
    labels, figures = significant_components(alpha)
    if len(figures) > 1:
        raise ComponentesInesperados(
            f"{name}: {len(figures)} objetos na imagem (um adereço por imagem); sombra ou segundo objeto distorcem a altura do sujeito",
            hint="gere um único objeto sobre fundo magenta #FF00FF chapado, sem sombra projetada nem objetos soltos",
            found=len(figures),
            expected=1,
        )
    mask = labels == figures[0]
    r0, r1, c0, c1 = _bbox(mask)
    if r0 == 0 or c0 == 0 or r1 == mask.shape[0] or c1 == mask.shape[1]:
        raise ComponentesInesperados(
            f"{name}: o objeto toca a borda da imagem (figura cortada pela borda)",
            hint="regenere com o objeto inteiro e margem livre em volta",
            bbox=(c0, r0, c1, r1),
        )
    return mask


def run(item: dict, ctx: RunContext) -> RecipeResult:
    pal = ctx.palette
    manifest = load_or_new_manifest(ctx)
    if "output" in item:
        safe_output_path(ctx.out_dir, item["output"], manifest, asset_id=item["id"])  # caminho inseguro falha antes de ler qualquer imagem
    src = ctx.root / item["src"]
    ing = ingest_image(src, item, free_search=True)
    warnings: list[Warn] = list(ing.warnings)
    placeholder = ing.grid.mode == "area"

    if not ing.alpha.any():
        raise ComponentesInesperados(
            f"{src.name}: nenhum sujeito depois do keyout",
            hint="gere o objeto inteiro sobre fundo magenta #FF00FF chapado, sem a figura colada à borda",
        )
    subject = _subject_mask(ing.alpha, src.name)
    r0, r1, c0, c1 = _bbox(subject)
    subject_blocks = r1 - r0
    height_px = target_height_px(item)
    if height_px is not None:
        scale = height_px / subject_blocks
    elif item.get("scale", "auto") != "auto":
        scale = float(item["scale"])
    else:
        scale = auto_scale(ing.grid)  # EscalaIndefinida se a grade não tem classe

    outline_hex = pal.system["outline_espresso"]
    outline_i = pal.colors.index(outline_hex)
    rgb, alpha = ing.rgb[r0:r1, c0:c1], subject[r0:r1, c0:c1]
    rgb = defringe(rgb, alpha, hex_to_rgb(outline_hex))
    idx = quantize_rgb(normalize_outline(rgb), pal)
    idx, alpha = block_mode_resample(idx, alpha, scale, outline_idx=outline_i)
    idx, alpha = add_outline(idx, alpha, outline_i)
    idx, alpha = drop_orphans(idx, alpha)
    if not alpha.any():
        raise ComponentesInesperados(f"{src.name}: o sujeito sumiu na reamostragem (escala {scale:.3f})", hint="confira height_px")
    r0, r1, c0, c1 = _bbox(alpha)

    height, width = r1 - r0 + 2 * MARGIN, c1 - c0 + 2 * MARGIN
    rgba = np.zeros((height, width, 4), dtype=np.uint8)
    window = alpha[r0:r1, c0:c1]
    inner = rgba[MARGIN:-MARGIN, MARGIN:-MARGIN]
    inner[window, :3] = pal.rgb()[idx[r0:r1, c0:c1]][window]
    inner[window, 3] = 255

    rel = item.get("output", f"furniture/{item['id']}_{width}x{height}.png")
    target = safe_output_path(ctx.out_dir, rel, manifest, asset_id=item["id"])  # antes de qualquer escrita
    target.parent.mkdir(parents=True, exist_ok=True)
    Image.fromarray(rgba, "RGBA").save(target, format="PNG")

    grid = ing.grid
    entry = {
        "id": item["id"],
        "kind": "prop",
        "status": "placeholder" if placeholder else "candidate",
        "source": {
            "files": [{"path": _relative(src, ctx.root), "sha256": sha256_file(src)}],
            "grid": {
                "cls": grid.cls,
                "mode": grid.mode,
                "bx": float(round(grid.bx, 4)),
                "by": float(round(grid.by, 4)),
                "z_x": float(round(grid.z_x, 1)),
                "z_y": float(round(grid.z_y, 1)),
            },
        },
        "recipe": "prop",
        "params": {
            "height_px": height_px,
            "scale": float(round(scale, 6)),
            "subject_blocks": subject_blocks,
            "grid_fallback": item.get("grid_fallback", "none"),
        },
        "palette": {"name": pal.name, "version": pal.version, "sha256": pal.sha256()},
        "output": {"path": rel, "w": width, "h": height, "sha256": sha256_file(target)},
        "pivot": {"anchor": "base_center", "x": width // 2, "y": height - 1 - MARGIN},
        "known_issues": [],
        "waiver": None,
        "tools": tool_versions(),
    }
    return RecipeResult(entries={item["id"]: entry}, files=[target], warnings=warnings)
