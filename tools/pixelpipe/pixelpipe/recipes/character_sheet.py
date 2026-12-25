"""Receita `character_sheet`: a folha de vistas do Arthur vira uma folha 64x320 (linhas s, se, e, ne, n)."""

import math

import numpy as np
from PIL import Image
from scipy import ndimage as ndi

from pixelpipe.background import drop_edge_frame
from pixelpipe.canvas import FRAME, FRAME_PIVOT, place_in_frame, shoe_pivot
from pixelpipe.cane import TRAPPED_BG_TOL, CaneAxis, find_cane, keep_hand, paint_cane, remove_cane
from pixelpipe.color import hex_to_rgb
from pixelpipe.errors import Warn
from pixelpipe.io_utils import sha256_file
from pixelpipe.manifest import safe_output_path
from pixelpipe.outline import add_outline, defringe, drop_orphans
from pixelpipe.palette import Palette, normalize_outline, quantize_rgb
from pixelpipe.recipes.common import (
    RecipeResult,
    RunContext,
    clean_magenta,
    cleanup_options,
    cleanup_params,
    auto_scale,
    grid_record,
    ingest_image,
    load_or_new_manifest,
    palette_record,
    peel_halo,
    recolor_rgb,
    relative_to_root,
    tool_versions,
)
from pixelpipe.resample import block_mode_resample
from pixelpipe.segment import MIN_AREA_PX, split_views  # MIN_AREA_PX: a mesma contagem de figuras do check-raw

DEFAULT_VIEWS = ["s", "se", "e", "n"]
DEFAULT_ROWS = ["s", "se", "e", "ne", "n"]
DEFAULT_FILL = {"ne": "n"}
FLIP_FOR = {"sw": "se", "w": "e", "nw": "ne"}  # o jogo espelha (flip_h); não são gravadas
# Só o Arthur usa boina.
KNOWN_ISSUES = {"n": ["aba da boina não visível de costas (style.md §3)"]}


def cap_issues(asset_id: str, direction: str) -> list[str]:
    return list(KNOWN_ISSUES.get(direction, [])) if asset_id.startswith("arthur") else []
PAD = 2  # margem (blocos) em volta da vista, para o contorno da bengala não ser cortado
CLOSE_ITERATIONS = 2  # a bengala que cruza o corpo (3/4) fica preenchida se o fecho do corpo a cobre
_BOX = np.ones((3, 3), dtype=bool)


HEAD_PART = 0.3  # fração de cima da figura onde se mede o eixo (acima das mãos e da bengala)


def _scaled_axis(axis: CaneAxis, scale: float) -> CaneAxis:
    """Eixo da bengala da resolução do snap para a de saída (centros de pixel: `(v + 0,5) * scale - 0,5`)."""

    def point(p):
        return tuple((v + 0.5) * scale - 0.5 for v in p)

    return CaneAxis(hand=point(axis.hand), tip=point(axis.tip))


def _center_on_head(rgb: np.ndarray, alpha: np.ndarray) -> tuple[np.ndarray, np.ndarray]:
    """Completa as laterais até o eixo da cabeça ficar no meio: assim a redução amostra os dois lados
    em posições espelhadas, e olhos ou bigode simétricos continuam simétricos."""
    rows = np.flatnonzero(alpha.any(axis=1))
    head = alpha[rows[0] : rows[0] + max(1, int((rows[-1] - rows[0] + 1) * HEAD_PART))]
    cols = np.flatnonzero(head.any(axis=0))
    axis2 = int(cols[0]) + int(cols[-1]) + 1  # duas vezes o eixo, em blocos
    width = max(axis2, 2 * alpha.shape[1] - axis2)
    left = (width - axis2) // 2
    sides = (left, width - alpha.shape[1] - left)
    return np.pad(rgb, ((0, 0), sides, (0, 0))), np.pad(alpha, ((0, 0), sides))


def _render_view(rgb: np.ndarray, alpha: np.ndarray, pal: Palette, scale: float, bg: np.ndarray | None = None, *, with_cane: bool = True, symmetric: bool = False, clear_trapped_bg: bool = False):
    """Uma vista do snap (rgb, alfa) -> `(idx, alfa, máscara da bengala, pivô)` na resolução de saída, sem quadro."""
    outline_hex = pal.system["outline_espresso"]
    outline_i = pal.colors.index(outline_hex)
    rgb, alpha = np.pad(rgb, ((PAD, PAD), (PAD, PAD), (0, 0))), np.pad(alpha, PAD)

    if clear_trapped_bg and bg is not None:
        # o recorte deixa na figura o magenta um pouco fora da tolerância (frestas entre as pernas, halo):
        # vira vazio; o que é mistura com o traço assume a cor limpa vizinha
        like_bg = np.abs(rgb.astype(np.int16) - np.asarray(bg, dtype=np.int16)).max(axis=-1) <= TRAPPED_BG_TOL
        alpha = alpha & ~like_bg
        rgb = clean_magenta(rgb, alpha)

    if symmetric:
        rgb, alpha = _center_on_head(rgb, alpha)
    if not with_cane:
        rgb, axis = clean_magenta(rgb, alpha), None
    else:
        cane, axis = find_cane(rgb, alpha, bg=bg)
    if axis is not None:
        body = alpha & ~cane
        # a máscara dilatada deixaria um fantasma de alfa: só fica o que o corpo envolve (bengala sobre as pernas)
        alpha = body | (cane & ndi.binary_closing(body, structure=_BOX, iterations=CLOSE_ITERATIONS))
        rgb = remove_cane(rgb, alpha | cane, cane)
    rgb = defringe(rgb, alpha, hex_to_rgb(outline_hex))
    idx = quantize_rgb(normalize_outline(rgb), pal)
    idx, alpha = block_mode_resample(idx, alpha, scale, outline_idx=outline_i)
    idx, alpha = add_outline(idx, alpha, outline_i)
    if not symmetric:  # a limpeza desempata sempre para o mesmo lado e apaga o brilho de um olho só
        idx, alpha = drop_orphans(idx, alpha)
    cane_mask = np.zeros_like(alpha)
    if axis is not None:
        body_idx, body_alpha = idx, alpha
        idx, alpha, cane_mask = paint_cane(idx, alpha, _scaled_axis(axis, scale), pal)
        idx, cane_mask = keep_hand(body_idx, body_alpha, idx, cane_mask, pal)
    return idx, alpha, cane_mask, shoe_pivot(idx, alpha, cane_mask)


def _body_height(alpha: np.ndarray, cane_mask: np.ndarray) -> int:
    rows = np.flatnonzero((alpha & ~cane_mask).any(axis=1))
    return int(rows[-1] - rows[0] + 1)


def run(item: dict, ctx: RunContext) -> RecipeResult:
    pal = ctx.palette
    cane_mode = item.get("cane", "layer")
    if cane_mode not in ("layer", "none"):
        raise ValueError(f"cane {cane_mode!r} inválido; use \"layer\" (bengala pintada por cima) ou \"none\"")
    with_cane = cane_mode == "layer"
    clear_trapped = item.get("clear_trapped_bg", False)
    if not isinstance(clear_trapped, bool):
        raise ValueError(f"clear_trapped_bg {clear_trapped!r} inválido; use true ou false")
    symmetric = item.get("symmetric", [])  # vistas de frente ou de costas: redução centrada no eixo da cabeça
    if not isinstance(symmetric, list) or any(v not in item.get("views", DEFAULT_VIEWS) for v in symmetric):
        raise ValueError(f"symmetric {symmetric!r} inválido; use uma lista com nomes de views")
    peel, recolor, recolor_tol = cleanup_options(item)
    src = ctx.root / item["src"]
    ing = ingest_image(src, item)
    warnings: list[Warn] = list(ing.warnings)
    placeholder = ing.grid.mode == "area"  # reduzido por área, sem grade: nada aqui é arte final
    snapped = recolor_rgb(ing.rgb, recolor, recolor_tol) if recolor else ing.rgb

    names = list(item.get("views", DEFAULT_VIEWS))
    order = list(item.get("rows", DEFAULT_ROWS))
    fill = dict(item.get("fill_missing", DEFAULT_FILL))
    unresolved = [d for d in order if d not in names and fill.get(d) not in names]
    if len(set(names)) != len(names) or unresolved:
        raise ValueError(f"rows {order} não se resolve com views {names} e fill_missing {fill}")
    flip = item.get("flip_views", [])  # vistas geradas viradas para o lado errado: espelhadas antes da bengala e do pivô
    if not isinstance(flip, list) or any(f not in names for f in flip):
        raise ValueError(f"flip_views {flip!r} inválido; use uma lista com nomes de views: {', '.join(names)}")
    scale =auto_scale(ing.grid) if item.get("scale", "auto") == "auto" else float(item["scale"])
    # acerto de registro por vista, em px do quadro: o pivô sai dos sapatos, e numa pose de pés
    # escalonados isso joga o corpo para o lado em relação ao idle
    nudge = item.get("nudge", {})
    if not isinstance(nudge, dict) or any(
        view not in names or not isinstance(d, list) or len(d) != 2 or any(type(v) is not int for v in d)
        for view, d in nudge.items()
    ):
        raise ValueError(f"nudge {nudge!r} inválido; use {{vista: [dx, dy]}} em px inteiros, com vistas de: {', '.join(names)}")

    min_area = math.ceil(MIN_AREA_PX / (ing.grid.bx * ing.grid.by))
    alpha = drop_edge_frame(ing.alpha)  # a moldura fina do upscaler não é uma vista (como no check-raw)
    if peel:
        alpha = peel_halo(ing.rgb, alpha)
    views = split_views(alpha, expected=len(names), min_area_blocks=min_area, grid=ing.grid)

    used = {d if d in names else fill[d] for d in order}  # o que nenhuma linha usa não precisa caber no quadro
    frames: dict[str, tuple[np.ndarray, np.ndarray, int]] = {}
    for name, view in zip(names, views):
        if name not in used:
            continue
        x0, y0, x1, y1 = view.bbox
        mirror = -1 if name in flip else 1
        idx, alpha, cane_mask, pivot = _render_view(snapped[y0:y1, x0:x1][:, ::mirror], view.mask[:, ::mirror], pal, scale, ing.bg.color, with_cane=with_cane, symmetric=name in symmetric, clear_trapped_bg=clear_trapped)
        if with_cane and not cane_mask.any():
            warnings.append(Warn("BENGALA_AUSENTE", f"vista {name}: nenhuma bengala isolada; a linha sai sem bengala"))
        height = _body_height(alpha, cane_mask)
        dx, dy = nudge.get(name, (0, 0))
        frames[name] = (*place_in_frame(idx, alpha, (pivot[0] - dx, pivot[1] - dy)), height)

    rows, sheet_idx, sheet_alpha = [], [], []
    for d in order:
        source = d if d in frames else fill[d]
        idx, alpha, height = frames[source]
        sheet_idx.append(idx)
        sheet_alpha.append(alpha)
        rows.append(
            {
                "dir": d,
                "status": "candidate" if d in frames and not placeholder else "placeholder",
                "known_issues": cap_issues(item["id"], d) if d in frames else [],
                "waiver": None,
                "body_height_px": height,
            }
        )
    idx, alpha = np.concatenate(sheet_idx), np.concatenate(sheet_alpha)
    rgba = np.zeros((*idx.shape, 4), dtype=np.uint8)
    rgba[alpha, :3] = pal.rgb()[idx[alpha]]
    rgba[alpha, 3] = 255
    height, width = rgba.shape[:2]

    rel = item.get("output", f"character/{item['id']}_idle_{width}x{height}.png")
    target = safe_output_path(ctx.out_dir, rel, load_or_new_manifest(ctx), asset_id=item["id"])  # antes de qualquer escrita
    target.parent.mkdir(parents=True, exist_ok=True)
    Image.fromarray(rgba, "RGBA").save(target, format="PNG")

    grid = ing.grid
    entry = {
        "id": item["id"],
        "kind": "character_sheet",
        "status": "placeholder" if placeholder else "candidate",
        "source": {
            "files": [{"path": relative_to_root(src, ctx.root), "sha256": sha256_file(src)}],
            "grid": grid_record(grid),
        },
        "recipe": "character_sheet",
        "params": {
            "views": names,
            "fill_missing": fill,
            "flip_views": list(flip),
            "scale": scale,
            "cane": cane_mode,
            "symmetric": symmetric,
            "grid_fallback": item.get("grid_fallback", "none"),
            **({"clear_trapped_bg": True} if clear_trapped else {}),  # só quando ligada: os manifests antigos não mudam
            **({"nudge": nudge} if nudge else {}),
            **cleanup_params(peel, recolor, recolor_tol),
        },
        "palette": palette_record(pal),
        "output": {
            "path": rel,
            "w": width,
            "h": height,
            "frame_w": FRAME[1],
            "frame_h": FRAME[0],
            "frames": 1,
            "rows": len(order),
            "sha256": sha256_file(target),
        },
        "pivot": {"x": FRAME_PIVOT[0], "y": FRAME_PIVOT[1]},
        "flip_for": dict(FLIP_FOR),
        "rows": rows,
        "known_issues": [],
        "waiver": None,
        "tools": tool_versions(),
    }
    return RecipeResult(entries={item["id"]: entry}, files=[target], warnings=warnings)
