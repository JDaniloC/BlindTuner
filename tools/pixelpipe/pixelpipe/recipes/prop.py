"""Receita `prop`: um móvel por imagem, fundo magenta chapado, reescalado para `height_px` de sujeito.

S1-S3 (prior; senão busca livre na região do sujeito) -> recorte do sujeito -> paleta -> moda de bloco com
escala `height_px / altura do sujeito em blocos` -> contorno redesenhado -> órfãos fora -> bbox + 1 px de margem.
"""

import numpy as np
from PIL import Image

from pixelpipe.background import drop_edge_frame, keyout
from pixelpipe.cane import TRAPPED_BG_TOL
from pixelpipe.check_raw import EDGE_PX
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
    clean_magenta,
    grid_record,
    ingest_image,
    load_or_new_manifest,
    palette_record,
    relative_to_root,
    target_height_px,
    tool_versions,
)
from pixelpipe.resample import block_mode_resample
from pixelpipe.segment import significant_components

MARGIN = 1  # px transparentes em volta do sujeito (convenção dos estáticos atuais)
PIVOT_ANCHORS = ("base_center", "footprint_center")


def _bbox(alpha: np.ndarray) -> tuple[int, int, int, int]:
    rows, cols = np.flatnonzero(alpha.any(axis=1)), np.flatnonzero(alpha.any(axis=0))
    return int(rows[0]), int(rows[-1]) + 1, int(cols[0]), int(cols[-1]) + 1


def footprint_span(alpha: np.ndarray) -> tuple[int, int, float, float, bool]:
    """Calcula `(cx, cy, lu, lv, is_box)` da base isométrica de `alpha` (bool `(h, w)`)."""
    height, width = alpha.shape
    y_bot = np.array([int(np.flatnonzero(alpha[:, x])[-1]) if alpha[:, x].any() else -1 for x in range(width)])
    cols = np.flatnonzero(y_bot >= 0)
    c0, c1 = int(cols[0]), int(cols[-1])
    pts = [(x, int(y_bot[x])) for x in range(c0, c1 + 1) if y_bot[x] >= 0]
    hull: list[tuple[int, int]] = []
    for p in pts:
        while len(hull) >= 2:
            o, b = hull[-2], hull[-1]
            if (b[0] - o[0]) * (p[1] - o[1]) - (b[1] - o[1]) * (p[0] - o[0]) >= 0:
                hull.pop()
            else:
                break
        hull.append(p)
    max_y = max(y for _, y in hull)
    front_xs = [x for x, y in hull if y == max_y]
    x_f = 0.5 * (front_xs[0] + front_xs[-1])
    i_fl = next(i for i, (_, y) in enumerate(hull) if y == max_y)
    i_fr = len(hull) - 1 - next(i for i, (_, y) in enumerate(reversed(hull)) if y == max_y)

    il = i_fl
    while il > 0:
        x1, y1 = hull[il - 1]
        x2, y2 = hull[il]
        slope = (y2 - y1) / max(x2 - x1, 1e-6)
        if 0.20 <= slope <= 0.85:
            il -= 1
        else:
            break

    ir = i_fr
    while ir < len(hull) - 1:
        x1, y1 = hull[ir]
        x2, y2 = hull[ir + 1]
        slope = (y2 - y1) / max(x2 - x1, 1e-6)
        if -0.85 <= slope <= -0.20:
            ir += 1
        else:
            break

    p_l, p_r = hull[il], hull[ir]
    lu, lv = float(x_f - p_l[0]), float(p_r[0] - x_f)
    span_w = c1 - c0 + 1

    if p_l[1] == max_y and p_r[1] == max_y:
        cx = int(round(0.5 * (p_l[0] + p_r[0])))
        cy = int(round(max_y - (p_r[0] - p_l[0]) * 0.14))
        is_box = False
    elif lu >= 4.0 and lv >= 4.0:
        cx = int(round(0.5 * (p_l[0] + p_r[0])))
        cy = int(round(0.5 * (p_l[1] + p_r[1])))
        dy_up = max(0, min(max_y - cy, int(round(0.30 * span_w))))
        cy = max_y - dy_up
        is_box = True
    else:
        cx = int(round(0.5 * (c0 + c1)))
        cy = int(round(max_y - (c1 - c0) * 0.14))
        is_box = False

    cx = max(0, min(width - 1, cx))
    cy = max(0, min(height - 1, cy))
    return cx, cy, lu, lv, is_box


def footprint_pivot(alpha: np.ndarray) -> tuple[int, int]:
    """Centro `(x, y)` da pegada no chão para âncora `footprint_center`."""
    cx, cy, _, _, _ = footprint_span(alpha)
    return cx, cy


def _parse_footprint(raw) -> list[int] | None:
    if raw is None:
        return None
    if not isinstance(raw, (list, tuple)) or len(raw) != 2:
        raise ValueError(f"footprint deve ser [fu, fv] com 2 inteiros >= 1; recebido {raw!r}")
    out: list[int] = []
    for v in raw:
        if isinstance(v, bool) or not isinstance(v, int) or v < 1:
            raise ValueError(f"footprint deve ser [fu, fv] com 2 inteiros >= 1; recebido {raw!r}")
        out.append(v)
    return out


def _subject_mask(alpha: np.ndarray, name: str, *, native_clipped: bool = False) -> np.ndarray:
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
    if native_clipped:
        raise ComponentesInesperados(
            f"{name}: o objeto toca a borda da imagem (figura cortada pela borda)",
            hint="regenere com o objeto inteiro e margem livre em volta",
        )
    return labels == figures[0]


def run(item: dict, ctx: RunContext) -> RecipeResult:
    pal = ctx.palette
    pivot_anchor = item.get("pivot", "base_center")
    if pivot_anchor not in PIVOT_ANCHORS:
        raise ValueError(f"pivot deve ser um de {PIVOT_ANCHORS}; recebido {pivot_anchor!r}")
    footprint = _parse_footprint(item.get("footprint"))
    clear_trapped = item.get("clear_trapped_bg", False)
    if not isinstance(clear_trapped, bool):
        raise ValueError(f"clear_trapped_bg {clear_trapped!r} inválido; use true ou false")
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
    native_alpha = drop_edge_frame(keyout(ing.native, ing.bg).alpha)
    n_labels, n_figs = significant_components(native_alpha)
    band = np.concatenate([
        n_labels[:EDGE_PX].ravel(),
        n_labels[-EDGE_PX:].ravel(),
        n_labels[:, :EDGE_PX].ravel(),
        n_labels[:, -EDGE_PX:].ravel(),
    ])
    native_clipped = bool(n_figs and np.isin(band, n_figs).any())
    subject = _subject_mask(ing.alpha, src.name, native_clipped=native_clipped)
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
    if clear_trapped:
        # vãos fechados (a grade de uma gaiola) que o recorte, que entra pela borda, não alcança
        bg = np.asarray(ing.bg.color, dtype=np.int16)
        alpha = alpha & (np.abs(rgb.astype(np.int16) - bg).max(axis=-1) > TRAPPED_BG_TOL)
        rgb = clean_magenta(rgb, alpha)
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

    if pivot_anchor == "footprint_center":
        px, py = footprint_pivot(rgba[..., 3] > 0)
        pivot = {"anchor": "footprint_center", "x": px, "y": py}
    else:
        pivot = {"anchor": "base_center", "x": width // 2, "y": height - 1 - MARGIN}

    params = {
        "height_px": height_px,
        "scale": float(round(scale, 6)),
        "subject_blocks": subject_blocks,
        "grid_fallback": item.get("grid_fallback", "none"),
        **({"clear_trapped_bg": True} if clear_trapped else {}),  # só quando ligada: os manifests antigos não mudam
    }
    if footprint is not None:
        params["footprint"] = footprint

    grid = ing.grid
    entry = {
        "id": item["id"],
        "kind": "prop",
        "status": "placeholder" if placeholder else "candidate",
        "source": {
            "files": [{"path": relative_to_root(src, ctx.root), "sha256": sha256_file(src)}],
            "grid": grid_record(grid),
        },
        "recipe": "prop",
        "params": params,
        "palette": palette_record(pal),
        "output": {"path": rel, "w": width, "h": height, "sha256": sha256_file(target)},
        "pivot": pivot,
        "known_issues": [],
        "waiver": None,
        "tools": tool_versions(),
    }
    if footprint is not None:
        entry["footprint"] = footprint
    return RecipeResult(entries={item["id"]: entry}, files=[target], warnings=warnings)
