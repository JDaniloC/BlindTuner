"""Receita `breath_from_idle`: respiração derivada da folha idle versionada, sem imagem bruta.

Os pés não se mexem: tudo acima de uma linha do casaco desce 1 ou 2 px, e as linhas logo acima
do corte somem sob o que desceu. A folha tem uma coluna por deslocamento (0, 1, 2 px) e uma linha
por direção; o ritmo (que coluna, por quanto tempo) é decisão do jogo.
"""

import numpy as np
from PIL import Image

from pixelpipe.io_utils import sha256_file
from pixelpipe.manifest import safe_output_path
from pixelpipe.recipes.common import RecipeResult, RunContext, load_or_new_manifest, palette_record, relative_to_root, tool_versions
from pixelpipe.recipes.walk_from_idle import DEFAULT_SRC, FLIP_FOR, FRAME, PIVOT, ROWS

DEFAULT_OUTPUT = "character/arthur_breath_64x64.png"
MAX_DY = 2
CUT_RANGE = range(40, 49)  # altura do casaco: abaixo das mãos, acima da barra


def cut_row(frame: np.ndarray) -> int:
    """Linha do casaco onde esconder até `MAX_DY` linhas altera menos o desenho."""

    def cost(row: int) -> int:
        return sum(int((frame[row - k] != frame[row]).any(axis=1).sum()) for k in range(1, MAX_DY + 1))

    return min(CUT_RANGE, key=cost)


def breathe(frame: np.ndarray, cut: int, dy: int) -> np.ndarray:
    """`frame` com tudo acima de `cut` deslocado `dy` px para baixo."""
    out = frame.copy()
    if dy:
        out[:cut] = 0
        out[dy:cut] = frame[: cut - dy]
    return out


def run(item: dict, ctx: RunContext) -> RecipeResult:
    src = ctx.root / item.get("src", DEFAULT_SRC)
    with Image.open(src) as img:
        idle = np.array(img.convert("RGBA"), dtype=np.uint8)
    if idle.shape != (FRAME * len(ROWS), FRAME, 4):
        raise ValueError(f"folha idle deve ter {FRAME}x{FRAME * len(ROWS)}; recebido {idle.shape[1]}x{idle.shape[0]}")

    rgba = np.zeros((FRAME * len(ROWS), FRAME * (MAX_DY + 1), 4), dtype=np.uint8)
    cuts = {}
    for row, direction in enumerate(ROWS):
        frame = idle[row * FRAME : (row + 1) * FRAME]
        cuts[direction] = cut_row(frame)
        for dy in range(MAX_DY + 1):
            rgba[row * FRAME : (row + 1) * FRAME, dy * FRAME : (dy + 1) * FRAME] = breathe(frame, cuts[direction], dy)
    height, width = rgba.shape[:2]

    rel = item.get("output", DEFAULT_OUTPUT)
    target = safe_output_path(ctx.out_dir, rel, load_or_new_manifest(ctx), asset_id=item["id"])  # antes de qualquer escrita
    target.parent.mkdir(parents=True, exist_ok=True)
    Image.fromarray(rgba, "RGBA").save(target, format="PNG")

    entry = {
        "id": item["id"],
        "kind": "strip",
        "status": "candidate",
        "source": {"files": [{"path": relative_to_root(src, ctx.root), "sha256": sha256_file(src)}]},
        "recipe": "breath_from_idle",
        "params": {"animation": "breath", "cut_rows": cuts},
        "palette": palette_record(ctx.palette),
        "output": {
            "path": rel,
            "w": width,
            "h": height,
            "frame_w": FRAME,
            "frame_h": FRAME,
            "frames": MAX_DY + 1,
            "rows": len(ROWS),
            "sha256": sha256_file(target),
        },
        "pivot": dict(PIVOT),
        "flip_for": dict(FLIP_FOR),
        "rows": [{"dir": d, "status": "candidate", "known_issues": [], "waiver": None} for d in ROWS],
        "known_issues": [],
        "waiver": None,
        "tools": tool_versions(),
    }
    return RecipeResult(entries={item["id"]: entry}, files=[target], warnings=[])
