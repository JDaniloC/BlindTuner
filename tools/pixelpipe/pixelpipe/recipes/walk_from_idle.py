"""Receita `walk_from_idle`: caminhada de 4 quadros derivada por código da folha idle do Arthur.

Uma direção pode trocar o rig por duas poses geradas (`poses` no item do lote), alinhadas pela cabeça.

O rig (`data/walk_rig_arthur.json`) recorta cada direção em partes (corpo de cima, duas pernas, forro e
bengala) e dá os deslocamentos inteiros por quadro. Só há translação inteira e cisalhamento por linha:
sem escala, rotação ou cor nova. Parte da folha idle já versionada, sem imagem bruta em `art_in/`.

Quadros: 0 e 2 são os contatos (uma perna à frente), 1 e 3 as passagens (corpo 1 px acima).
Ordem de pintura: forro, pernas (a do fundo primeiro), corpo de cima, bengala.
"""

import numpy as np
from PIL import Image
from scipy import ndimage as ndi

from pixelpipe.color import hex_to_rgb
from pixelpipe.io_utils import read_json, sha256_file
from pixelpipe.manifest import safe_output_path
from pixelpipe.recipes.common import RecipeResult, RunContext, load_or_new_manifest, palette_record, relative_to_root, tool_versions

DEFAULT_SRC = "godot/assets/sprites/pipeline/character/arthur_idle_64x320.png"
DEFAULT_RIG = "tools/pixelpipe/data/walk_rig_arthur.json"
DEFAULT_OUTPUT = "character/arthur_walk_64x64.png"
ROWS = ["s", "se", "e", "ne", "n"]
FRAMES = 4
FRAME = 64
PIVOT = {"x": 32, "y": 60}
FLIP_FOR = {"sw": "se", "w": "e", "nw": "ne"}
FOOT_ROWS = 4  # as linhas da canela mais perto do pé acompanham o pé; as de cima, o corpo
PINHOLE_PX = 4  # furo menor que isto (fresta de 1 px entre as pernas) lê como defeito
_FOUR = ((1, 0), (-1, 0), (0, 1), (0, -1))


def _rgba(hex_color: str) -> tuple[int, int, int, int]:
    return (*hex_to_rgb(hex_color), 255)


def _at(img: np.ndarray, x: int, y: int) -> tuple:
    return tuple(int(v) for v in img[y, x])


def _inside(x: int, y: int) -> bool:
    return 0 <= x < FRAME and 0 <= y < FRAME


def _cells(rects):
    """Pixels de retângulos `[x0, y0, x1, y1]` (cantos inclusos)."""
    for x0, y0, x1, y1 in rects:
        for y in range(y0, y1 + 1):
            for x in range(x0, x1 + 1):
                yield x, y


def _part(src: np.ndarray, spec: dict, legend: dict) -> dict:
    """Pixels de uma parte: recortados da fonte (`rects`) e/ou pintados à mão com cores dela (`paint`)."""
    out = {(x, y): _at(src, x, y) for x, y in _cells(spec.get("rects", [])) if src[y, x, 3]}
    for y, x0, keys in spec.get("paint", []):
        out.update({(x0 + i, y): _rgba(legend[k]) for i, k in enumerate(keys) if k != "."})
    recolor = {_rgba(a): _rgba(b) for a, b in spec.get("recolor", {}).items()}
    return {p: recolor.get(c, c) for p, c in out.items()}


def _leg(src: np.ndarray, spec: dict, legend: dict, offset, body) -> dict:
    """Perna posada: quadril preso ao corpo, pé (`y >= shoe_row`) rígido em `offset`, canela cisalhada por linha."""
    pixels = _part(src, spec, legend)
    hip, ankle = spec["hip"], spec["shoe_row"] - 1
    shin: dict[int, dict] = {}
    for (x, y), c in pixels.items():
        if y <= ankle:
            shin.setdefault(y, {})[x] = c
    first = min(shin)
    for y in range(hip, first):  # parte escondida pelo casaco: repete a primeira linha, inclinada até o quadril
        dx = int(round(spec.get("hip_dx", 0) * (first - y) / (first - hip)))
        shin[y] = {x + dx: c for x, c in shin[first].items()}

    ox, oy = (o + a for o, a in zip(offset, spec.get("at", (0, 0))))
    bx, by = body
    top, bottom = hip + by, ankle + oy
    out = {}
    for y in range(top, bottom + 1):
        t = (y - top) / max(1, bottom - top)
        dx = int(round(ox * t + bx * (1 - t)))
        source = y - oy if y > bottom - FOOT_ROWS else y - by
        out.update({(x + dx, y): c for x, c in shin[min(max(source, hip), ankle)].items()})
    out.update({(x + ox, y + oy): c for (x, y), c in pixels.items() if y > ankle})
    return out


def _paint(dst: np.ndarray, core: dict, outline: tuple, protect=frozenset()) -> None:
    """Contorno de 1 px (4 vizinhos) em volta da parte e depois o miolo. Sair do quadro é erro de rig."""
    outside = [p for p in core if not _inside(*p)]
    if outside:
        raise ValueError(f"parte sai do quadro 64x64: {outside[:4]}")
    for x, y in core:
        for dx, dy in _FOUR:
            n = (x + dx, y + dy)
            if n not in core and _inside(*n) and _at(dst, *n) not in protect:
                dst[n[1], n[0]] = outline
    for (x, y), c in core.items():
        dst[y, x] = c


def _upper(src: np.ndarray, spec: dict, outline: tuple) -> np.ndarray:
    """O idle sem pernas nem haste; o contorno que só pertencia ao que saiu vai junto."""
    up = src.copy()
    erased = set(_cells(spec.get("erase", [])))
    erased |= {p for p in _cells(spec.get("erase_fill", [])) if _at(src, *p) != outline}
    erased |= set(_cells(spec["cane"]["rects"]))
    for x, y in erased:
        up[y, x] = 0
    near = {(x + dx, y + dy) for x, y in erased for dx, dy in _FOUR if _inside(x + dx, y + dy)} - erased
    snapshot = up.copy()
    for x, y in near:
        if _at(snapshot, x, y) != outline:
            continue
        neighbours = (_at(snapshot, x + dx, y + dy) for dx, dy in _FOUR if _inside(x + dx, y + dy))
        if not any(c[3] and c != outline for c in neighbours):
            up[y, x] = 0
    return up


def _sway_hem(up: np.ndarray, hem: dict, s: int) -> np.ndarray:
    """Barra do casaco: as linhas `rows` andam `s` px entre a borda externa e a coluna interna de `x`."""
    if not s:
        return up
    (r0, r1), (x0, x1), left = hem["rows"], hem["x"], hem["side"] == "left"
    out = up.copy()
    for y in range(r0, r1 + 1):
        solid = [x for x in range(x0, x1 + 1) if up[y, x, 3]]
        if not solid:
            continue
        run = range(solid[0], x1 + 1) if left else range(x0, solid[-1] + 1)
        for x in run:
            out[y, x] = 0
        for x in run:
            out[y, x + s] = up[y, x]
        if (s < 0) == left:  # andou para fora: preenche a coluna interna que ficou vaga
            anchor = x1 if left else x0
            out[y, anchor] = up[y, anchor]
    return out


def _shift(layer: np.ndarray, dx: int, dy: int) -> np.ndarray:
    out = np.zeros_like(layer)
    for y, x in zip(*np.nonzero(layer[..., 3])):
        if _inside(x + dx, y + dy):
            out[y + dy, x + dx] = layer[y, x]
    return out


def _cane(src: np.ndarray, spec: dict, sweep, body) -> dict:
    """Haste redesenhada em degraus: punho preso à mão (corpo), ponta deslocada por `sweep`."""
    colors: dict[int, tuple] = {}
    for x, y in sorted(_cells(spec["rects"])):
        colors.setdefault(y, _at(src, x, y))
    (gx, gy), (tx, ty) = spec["grip"], spec["tip"]
    x0, y0 = gx + body[0], gy + body[1]
    x1, y1 = tx + sweep[0], ty + sweep[1] + body[1]
    out, previous = {}, x0
    for y in range(y0, y1 + 1):
        t = (y - y0) / max(1, y1 - y0)
        x = int(x0 + (x1 - x0) * t + 0.5)
        c = colors[int(round(gy + t * (ty - gy)))]
        out[(x, y)] = c
        out[(previous, y)] = c
        previous = x
    if spec.get("tip_width", 1) == 2:
        out[(x1 + 1, y1)] = out[(x1, y1)]
    return out


def _fill_pinholes(img: np.ndarray, outline: tuple) -> None:
    """Furos de até `PINHOLE_PX` px, cercados por partes que se cruzaram, viram contorno."""
    solid = img[..., 3] > 0
    labels, count = ndi.label(ndi.binary_fill_holes(solid) & ~solid)
    for n in range(1, count + 1):
        hole = labels == n
        if hole.sum() <= PINHOLE_PX:
            img[hole] = outline


def walk_frame(idle: np.ndarray, rig: dict, direction: str, index: int, *, with_cane: bool = True) -> np.ndarray:
    """Quadro `index` (0..3) da caminhada de `direction`, a partir do quadro idle 64x64 RGBA dessa direção."""
    spec = rig["directions"][direction]
    legend = rig["legend"]
    pose = spec["frames"][index]
    outline = _rgba(rig["outline"])
    body = tuple(pose["body"])
    img = np.zeros((FRAME, FRAME, 4), dtype=np.uint8)

    lining = _part(idle, spec.get("lining", {}), legend)
    if lining:
        _paint(img, {(x + body[0], y + body[1]): c for (x, y), c in lining.items()}, outline)
    for name, leg in spec["legs"].items():  # a ordem do JSON é a de pintura: a perna do fundo primeiro
        _paint(img, _leg(idle, leg, legend, pose[name], body), outline)

    upper = _upper(idle, spec, outline)
    for hem in spec.get("hem", []):
        upper = _sway_hem(upper, hem, pose.get("hem", 0))
    upper = _shift(upper, *body)
    img = np.where(upper[..., 3:] > 0, upper, img)
    _fill_pinholes(img, outline)

    if with_cane:
        protect = frozenset(_rgba(c) for c in rig.get("hand", []))  # o contorno da haste não come a mão
        _paint(img, _cane(idle, spec["cane"], pose["cane"], body), outline, protect)
    return img


def _head_center(frame: np.ndarray) -> float:
    """Coluna central da cabeça (boina + rosto): as 18 primeiras linhas opacas."""
    top = int(np.flatnonzero(frame[..., 3].any(axis=1))[0])
    cols = np.flatnonzero(frame[top : top + 18, :, 3].any(axis=0))
    return (int(cols[0]) + int(cols[-1])) / 2


def _align_head(pose: np.ndarray, idle: np.ndarray) -> np.ndarray:
    """Pose gerada deslocada na horizontal para a cabeça ficar onde está a do idle."""
    out = _shift(pose, int(round(_head_center(idle) - _head_center(pose))), 0)
    if (out[..., 3] > 0).sum() != (pose[..., 3] > 0).sum():
        raise ValueError("alinhar a pose pela cabeça corta o desenho")
    return out


def walk_sheet(sheet: np.ndarray, rig: dict, poses: dict | None = None) -> np.ndarray:
    """Folha idle (5 linhas de 64x64) -> folha de caminhada 4 colunas x 5 linhas.

    `poses` troca o rig, nas direções dadas, por duas poses geradas (perna esticada, perna
    recuada), uma sobre a outra em 64x128: cada tile andado mostra as duas.
    """
    out = np.zeros((FRAME * len(ROWS), FRAME * FRAMES, 4), dtype=np.uint8)
    for row, direction in enumerate(ROWS):
        idle = sheet[row * FRAME : (row + 1) * FRAME, :FRAME]
        if poses and direction in poses:
            pair = [_align_head(poses[direction][n * FRAME : (n + 1) * FRAME], idle) for n in range(2)]
            out[row * FRAME : (row + 1) * FRAME] = np.concatenate(pair * (FRAMES // 2), axis=1)
            continue
        source = {tuple(c) for c in idle[idle[..., 3] > 0].tolist()}
        for col in range(FRAMES):
            frame = walk_frame(idle, rig, direction, col)
            new = {tuple(c) for c in frame[frame[..., 3] > 0].tolist()} - source
            if new:
                raise ValueError(f"{direction}[{col}]: o rig criou cores que o idle não tem: {sorted(new)[:4]}")
            out[row * FRAME : (row + 1) * FRAME, col * FRAME : (col + 1) * FRAME] = frame
    return out


def run(item: dict, ctx: RunContext) -> RecipeResult:
    src = ctx.root / item.get("src", DEFAULT_SRC)
    rig_path = ctx.root / item.get("rig", DEFAULT_RIG)
    with Image.open(src) as img:
        sheet = np.array(img.convert("RGBA"), dtype=np.uint8)
    if sheet.shape != (FRAME * len(ROWS), FRAME, 4):
        raise ValueError(f"folha idle deve ter {FRAME}x{FRAME * len(ROWS)}; recebido {sheet.shape[1]}x{sheet.shape[0]}")
    pose_paths = dict(item.get("poses", {}))
    if unknown := sorted(set(pose_paths) - set(ROWS)):
        raise ValueError(f"poses para direções desconhecidas: {unknown}; use {ROWS}")
    poses = {}
    for direction, rel_path in pose_paths.items():
        with Image.open(ctx.root / rel_path) as img:
            poses[direction] = np.array(img.convert("RGBA"), dtype=np.uint8)
        if poses[direction].shape != (FRAME * 2, FRAME, 4):
            raise ValueError(f"poses de {direction!r} devem ter {FRAME}x{FRAME * 2} (duas poses empilhadas)")
    rgba = walk_sheet(sheet, read_json(rig_path), poses)
    height, width = rgba.shape[:2]

    rel = item.get("output", DEFAULT_OUTPUT)
    target = safe_output_path(ctx.out_dir, rel, load_or_new_manifest(ctx), asset_id=item["id"])  # antes de qualquer escrita
    target.parent.mkdir(parents=True, exist_ok=True)
    Image.fromarray(rgba, "RGBA").save(target, format="PNG")

    entry = {
        "id": item["id"],
        "kind": "strip",
        "status": "candidate",
        "source": {
            "files": [
                {"path": relative_to_root(p, ctx.root), "sha256": sha256_file(p)}
                for p in (src, rig_path, *(ctx.root / rel_path for rel_path in pose_paths.values()))
            ]
        },
        "recipe": "walk_from_idle",
        "params": {"animation": "walk", "contact_frames": [0, 2], **({"poses": pose_paths} if pose_paths else {})},
        "palette": palette_record(ctx.palette),
        "output": {
            "path": rel,
            "w": width,
            "h": height,
            "frame_w": FRAME,
            "frame_h": FRAME,
            "frames": FRAMES,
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
