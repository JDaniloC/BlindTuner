"""Receita `portrait`: o busto do Sr. Arthur (cabeça e ombros) para o medalhão do HUD.

Exceção aprovada pelo dono em 2026-12-16 à regra "UI e HUD não fazem parte do pipeline": só o ROSTO
entra aqui, tratado como arte de personagem (a moldura, a máscara e a cor por estado seguem no código).

Um busto por imagem, de frente, sobre fundo magenta chapado, no mesmo formato do `prop`. A grade do bruto é a
que o Flow desenhar (busca livre). A cabeça é medida (topo da boina até o queixo) e reescalada para
`HEAD_BLOCKS` blocos; fica alinhada pelo topo da boina e centrada no eixo da cabeça num quadro de
`FRAME_BLOCKS` x `FRAME_BLOCKS` blocos; o peito que sobra é cortado e o contorno de 1 bloco fecha a silhueta,
inclusive nas bordas cortadas. Cada bloco vira `PX_PER_BLOCK` px:
a arte final tem 98 x 98 px, um bloco por px: o rosto precisa de mais detalhe que o Arthur no mundo.

Peças soltas (gota de suor, traços de impacto) a até `KEEP_BLOCKS` blocos do busto ficam; mais longe, são
grão e saem. Não há limpeza de pixel órfão: um bloco isolado (brilho da gota, reflexo da lente) é desenho,
e a reamostragem por moda já não deixa ruído de 1 bloco.
"""

import numpy as np
from PIL import Image
from scipy import ndimage as ndi

from pixelpipe.background import drop_edge_frame, keyout
from pixelpipe.check_raw import EDGE_PX
from pixelpipe.color import hex_to_rgb
from pixelpipe.errors import ComponentesInesperados, Warn
from pixelpipe.grid import block_lattice
from pixelpipe.io_utils import sha256_file
from pixelpipe.manifest import safe_output_path
from pixelpipe.outline import add_outline, defringe
from pixelpipe.palette import normalize_outline, quantize_rgb
from pixelpipe.recipes.common import (
    RecipeResult,
    RunContext,
    grid_record,
    ingest_image,
    load_or_new_manifest,
    palette_record,
    relative_to_root,
    tool_versions,
)
from pixelpipe.resample import block_mode_resample
from pixelpipe.segment import significant_components

FRAME_BLOCKS = 98  # o quadro final: 98 x 98 blocos
PX_PER_BLOCK = 1  # um px por bloco: a cabeça gerada tem uns 75 blocos, e espremê-la em 32 deformava o rosto
HEAD_BLOCKS = 64  # topo da boina ao fundo do queixo, em blocos finais
HEAD_TOP_ROW = 12  # linha (de 0) do topo da boina no quadro final
AXIS_COL = FRAME_BLOCKS / 2  # eixo da cabeça, em blocos a partir da borda esquerda (49: entre as colunas 48 e 49)
KEEP_BLOCKS = 6  # alcance (blocos do bruto) das peças soltas que ficam com o busto
NECK_WINDOW = (0.60, 0.88)  # onde procurar o pescoço, em fração da altura do busto
HEAD_FRACTION = (0.38, 0.44)  # faixa pedida: cabeça = 38% a 44% da altura da imagem bruta
AXIS_TOLERANCE_FRACTION = 0.03  # eixo a mais de 3% da largura do centro da imagem: aviso
OUTPUT_PX = FRAME_BLOCKS * PX_PER_BLOCK  # 98
MAGENTA_EXCESS = 60  # vermelho e azul acima do verde por mais que isto: resto do fundo


def _bust_masks(alpha: np.ndarray, name: str, *, native_clipped: bool) -> tuple[np.ndarray, np.ndarray]:
    """`(busto, busto + peças soltas ao alcance)`: uma figura só, inteira dentro da imagem.

    Segunda figura (>= 5% do busto) ou corte pela borda são erros tipados; o que sobra abaixo de 5% e
    fica a mais de `KEEP_BLOCKS` blocos do busto é grão e sai da segunda máscara. Uma peça solta fica ou sai inteira.
    """
    labels, figures = significant_components(alpha)
    if len(figures) > 1:
        raise ComponentesInesperados(
            f"{name}: {len(figures)} figuras na imagem (um busto por imagem)",
            hint="gere UM busto só, centrado, sobre fundo magenta #FF00FF chapado; gota e traços de impacto devem ficar encostados ou bem perto da cabeça",
            found=len(figures),
            expected=1,
        )
    if native_clipped:
        raise ComponentesInesperados(
            f"{name}: o busto toca a borda da imagem (figura cortada pela borda)",
            hint="regenere com o busto centrado e margem livre de pelo menos 15% em volta (o corte reto do peito é feito pelo próprio busto, a 83% da altura)",
        )
    bust = labels == figures[0]
    near = ndi.binary_dilation(bust, structure=np.ones((3, 3), dtype=bool), iterations=KEEP_BLOCKS)
    # A peça solta fica INTEIRA se qualquer pedaço dela está ao alcance (cortada ao meio viraria só contorno).
    loose, count = ndi.label(alpha & ~bust, structure=np.ones((3, 3), dtype=bool))
    reached = np.unique(loose[near & (loose > 0)])
    return bust, bust | np.isin(loose, reached[reached > 0])


def _clean_magenta(rgb: np.ndarray, alpha: np.ndarray) -> np.ndarray:
    """O que sobrou do fundo dentro da figura (preso entre fios de cabelo ou misturado na borda) assume
    a cor limpa mais próxima: a 1 px por bloco ele aparecia como pontos vermelhos."""
    channels = rgb.astype(np.int16)
    tinted = alpha & (channels[..., 0] - channels[..., 1] > MAGENTA_EXCESS) & (channels[..., 2] - channels[..., 1] > MAGENTA_EXCESS)
    clean = alpha & ~tinted
    if not tinted.any() or not clean.any():
        return rgb
    rows, cols = ndi.distance_transform_edt(~clean, return_distances=False, return_indices=True)
    out = rgb.copy()
    out[tinted] = rgb[rows[tinted], cols[tinted]]
    return out


def head_metrics(bust: np.ndarray, *, chin_row: int | None = None) -> tuple[int, int, float]:
    """`(topo, queixo, eixo)` do busto, em blocos do bruto.

    Topo = primeira linha do busto (a boina). Queixo = a linha mais estreita do busto na janela do
    pescoço (a cabeça acaba e os ombros se abrem logo abaixo), ou `chin_row` se o item o fixou.
    Eixo = meio da largura da cabeça, de `topo` a `queixo`, em coordenada de borda de bloco.
    """
    rows = np.flatnonzero(bust.any(axis=1))
    top, bottom = int(rows[0]), int(rows[-1])
    if chin_row is None:
        height = bottom - top + 1
        lo, hi = int(height * NECK_WINDOW[0]), int(height * NECK_WINDOW[1])
        widths = np.array([np.flatnonzero(bust[r])[-1] - np.flatnonzero(bust[r])[0] + 1 if bust[r].any() else 0 for r in range(top, bottom + 1)])
        window = widths[lo : hi + 1]
        if window.size == 0:
            raise ComponentesInesperados("busto baixo demais para achar o pescoço", hint="o busto deve ir da boina até os ombros (cerca de 57% da altura da imagem)")
        chin_row = top + lo + int(np.argmin(window))
    if not top < chin_row <= bottom:
        raise ValueError(f"queixo na linha {chin_row} fora do busto ({top} a {bottom})")
    cols = np.flatnonzero(bust[top : chin_row + 1].any(axis=0))
    axis = (int(cols[0]) + int(cols[-1]) + 1) / 2.0
    return top, chin_row, axis


def _window(arr: np.ndarray, r0: int, r1: int, c0: int, c1: int, fill) -> np.ndarray:
    """`arr[r0:r1, c0:c1]` com o que cai fora do array preenchido com `fill`."""
    out = np.full((r1 - r0, c1 - c0) + arr.shape[2:], fill, dtype=arr.dtype)
    sr0, sr1, sc0, sc1 = max(r0, 0), min(r1, arr.shape[0]), max(c0, 0), min(c1, arr.shape[1])
    if sr0 < sr1 and sc0 < sc1:
        out[sr0 - r0 : sr1 - r0, sc0 - c0 : sc1 - c0] = arr[sr0:sr1, sc0:sc1]
    return out


def frame_from_bust(idx: np.ndarray, alpha: np.ndarray, top: int, axis: float, scale: float, outline_i: int) -> tuple[np.ndarray, np.ndarray]:
    """O quadro 98 x 98 (índices, alfa) com o topo da boina na linha `HEAD_TOP_ROW` e o eixo no meio, já com contorno."""
    body_rows = FRAME_BLOCKS - HEAD_TOP_ROW
    rows_in = max(1, round(body_rows / scale))
    cols_in = max(1, round(FRAME_BLOCKS / scale))
    left = int(round(axis - AXIS_COL / scale))
    win_idx = _window(idx, top, top + rows_in, left, left + cols_in, outline_i)
    win_alpha = _window(alpha, top, top + rows_in, left, left + cols_in, False)
    out_idx, out_alpha = block_mode_resample(win_idx, win_alpha, scale, outline_idx=outline_i)
    frame_idx = np.full((FRAME_BLOCKS, FRAME_BLOCKS), outline_i, dtype=np.uint8)
    frame_alpha = np.zeros((FRAME_BLOCKS, FRAME_BLOCKS), dtype=bool)
    h, w = min(out_idx.shape[0], body_rows), min(out_idx.shape[1], FRAME_BLOCKS)
    frame_idx[HEAD_TOP_ROW : HEAD_TOP_ROW + h, :w] = out_idx[:h, :w]
    frame_alpha[HEAD_TOP_ROW : HEAD_TOP_ROW + h, :w] = out_alpha[:h, :w]
    return add_outline(frame_idx, frame_alpha, outline_i)


def _check_item(item: dict) -> tuple[float | None, float | None]:
    scale = item.get("scale")
    if scale is not None and (isinstance(scale, bool) or not isinstance(scale, (int, float)) or not 0 < scale <= 4):
        raise ValueError(f"scale deve ser um número em (0, 4] (blocos finais por bloco do bruto); recebido {scale!r}")
    chin = item.get("chin_y_pct")
    if chin is not None and (isinstance(chin, bool) or not isinstance(chin, (int, float)) or not 0 < chin < 100):
        raise ValueError(f"chin_y_pct deve ser um número entre 0 e 100 (queixo, em % da altura da imagem bruta); recebido {chin!r}")
    return (None if scale is None else float(scale)), (None if chin is None else float(chin))


def run(item: dict, ctx: RunContext) -> RecipeResult:
    pal = ctx.palette
    fixed_scale, chin_pct = _check_item(item)
    manifest = load_or_new_manifest(ctx)
    if "output" in item:
        safe_output_path(ctx.out_dir, item["output"], manifest, asset_id=item["id"])  # caminho inseguro falha antes de ler qualquer imagem
    src = ctx.root / item["src"]
    ing = ingest_image(src, item, free_search=True)
    warnings: list[Warn] = list(ing.warnings)
    placeholder = ing.grid.mode == "area"

    if not ing.alpha.any():
        raise ComponentesInesperados(f"{src.name}: nenhum busto depois do keyout", hint="gere o busto sobre fundo magenta #FF00FF chapado, sem a figura colada à borda")
    native_alpha = drop_edge_frame(keyout(ing.native, ing.bg).alpha)
    n_labels, n_figs = significant_components(native_alpha)
    band = np.concatenate([n_labels[:EDGE_PX].ravel(), n_labels[-EDGE_PX:].ravel(), n_labels[:, :EDGE_PX].ravel(), n_labels[:, -EDGE_PX:].ravel()])
    native_clipped = bool(n_figs and np.isin(band, n_figs).any())
    bust, keep = _bust_masks(ing.alpha, src.name, native_clipped=native_clipped)

    chin_row = None
    if chin_pct is not None:
        starts, _ = block_lattice(ing.native.shape[0], ing.grid.by, ing.grid.phase_y)
        chin_row = int(np.searchsorted(starts, chin_pct / 100.0 * ing.native.shape[0], side="right")) - 1
    top, chin, axis = head_metrics(bust, chin_row=chin_row)
    head_blocks_native = chin - top + 1
    scale = fixed_scale if fixed_scale is not None else HEAD_BLOCKS / head_blocks_native

    head_fraction = head_blocks_native * ing.grid.by / ing.native.shape[0]
    if not HEAD_FRACTION[0] <= head_fraction <= HEAD_FRACTION[1]:
        warnings.append(Warn("CABECA_FORA_DA_FAIXA", f"{src.name}: a cabeça mede {head_fraction * 100:.1f}% da altura da imagem (pedido: {HEAD_FRACTION[0] * 100:.0f}% a {HEAD_FRACTION[1] * 100:.0f}%); confira o queixo medido (linha {chin}) ou fixe `chin_y_pct`"))
    axis_px = float(block_lattice(ing.native.shape[1], ing.grid.bx, ing.grid.phase_x)[0][0]) + axis * ing.grid.bx
    axis_off = abs(axis_px - ing.native.shape[1] / 2.0) / ing.native.shape[1]
    if axis_off > AXIS_TOLERANCE_FRACTION:
        warnings.append(Warn("EIXO_FORA_DO_CENTRO", f"{src.name}: o eixo da cabeça está {axis_off * 100:.1f}% da largura fora do meio da imagem (tolerância {AXIS_TOLERANCE_FRACTION * 100:.0f}%)"))

    outline_hex = pal.system["outline_espresso"]
    outline_i = pal.colors.index(outline_hex)
    rgb = defringe(_clean_magenta(ing.rgb, keep), keep, hex_to_rgb(outline_hex))
    idx = quantize_rgb(normalize_outline(rgb), pal)
    frame_idx, frame_alpha = frame_from_bust(idx, keep, top, axis, scale, outline_i)
    if not frame_alpha.any():
        raise ComponentesInesperados(f"{src.name}: o busto sumiu na reamostragem (escala {scale:.3f})", hint="confira `scale` e `chin_y_pct`")

    colors = pal.rgb()[frame_idx]
    rgba = np.zeros((OUTPUT_PX, OUTPUT_PX, 4), dtype=np.uint8)
    big_alpha = np.repeat(np.repeat(frame_alpha, PX_PER_BLOCK, axis=0), PX_PER_BLOCK, axis=1)
    rgba[..., :3] = np.repeat(np.repeat(colors, PX_PER_BLOCK, axis=0), PX_PER_BLOCK, axis=1)
    rgba[~big_alpha, :3] = 0
    rgba[big_alpha, 3] = 255

    rel = item.get("output", f"character/{item['id']}_{OUTPUT_PX}x{OUTPUT_PX}.png")
    target = safe_output_path(ctx.out_dir, rel, manifest, asset_id=item["id"])  # antes de qualquer escrita
    target.parent.mkdir(parents=True, exist_ok=True)
    Image.fromarray(rgba, "RGBA").save(target, format="PNG")

    entry = {
        "id": item["id"],
        "kind": "portrait",
        "status": "placeholder" if placeholder else "candidate",
        "source": {
            "files": [{"path": relative_to_root(src, ctx.root), "sha256": sha256_file(src)}],
            "grid": grid_record(ing.grid),
        },
        "recipe": "portrait",
        "params": {
            "frame_blocks": FRAME_BLOCKS,
            "px_per_block": PX_PER_BLOCK,
            "head_blocks": HEAD_BLOCKS,
            "head_top_row": HEAD_TOP_ROW,
            "scale": float(round(scale, 6)),
            "scale_fixed": fixed_scale is not None,
            "head_blocks_native": head_blocks_native,
            "head_fraction": float(round(head_fraction, 4)),
            "chin_row_native": chin,
            "grid_fallback": item.get("grid_fallback", "none"),
        },
        "palette": palette_record(pal),
        "output": {"path": rel, "w": OUTPUT_PX, "h": OUTPUT_PX, "sha256": sha256_file(target)},
        "known_issues": [],
        "waiver": None,
        "tools": tool_versions(),
    }
    return RecipeResult(entries={item["id"]: entry}, files=[target], warnings=warnings)
