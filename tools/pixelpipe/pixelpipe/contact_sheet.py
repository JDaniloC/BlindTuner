"""Contact sheet de revisão visual do dono e folha de curadoria de ladrilhos.

Tudo é determinístico (mesmas entradas, mesmos bytes): ordem por id, fonte embutida do Pillow
(`ImageFont.load_default()`), ampliação só por repetição de pixels (nearest) e composição
vetorizada em numpy.
"""

from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFont

from pixelpipe.audit import load_legibility
from pixelpipe.color import hex_to_rgb
from pixelpipe.floor import TILE_H, TILE_W, Lattice, draw_outline, diamond_mask, sample_tile
from pixelpipe.palette import Palette
from pixelpipe.recipes.prop import footprint_span

SWATCH = 20  # lado de cada amostra da paleta (px)
SWATCH_GAP = 2
SWATCH_COLS = 16
MARGIN = 8
GAP = 12
FLOW_MAX_W = 1536  # largura a partir da qual as renditions de um asset quebram de linha
PAGE = (38, 36, 46)
TEXT = (235, 235, 240)
WARN = (255, 96, 120)
AMBER = (255, 210, 122)
LUMA = np.array([0.299, 0.587, 0.114])  # Rec.601
ZOOM = 4  # ampliação das renditions de cada asset
MOCK_N = 7
MOCK_PAD = 8
MOCK_TOP = 56  # folga acima do ladrilho (0,0) para sprites altos
MOCK_ZOOM = 3
REVIEW_ZOOM = 3
ARTHUR_VIEWS = ("s", "se", "e", "ne", "n", "sw", "w", "nw")
ARTHUR_TILES = ((3, 1), (3, 2), (3, 3), (3, 4), (3, 5), (4, 2), (4, 3), (4, 4))
PROP_TILES = ((1, 5), (5, 1), (1, 1), (5, 5), (0, 3), (3, 0), (6, 3), (3, 6), (2, 2), (2, 4))
PROP_LAYOUT = {
    "coat_rack": (0, 0),
    "wardrobe": (0, 2),
    "dresser": (0, 4),
    "armchair": (2, 5),
    "mirror": (1, 0),
    "blanket_folded": (1, 1),
    "bed_single": (5, 0),
    "radio": (5, 5),
}
SHADOW_RGB = (13, 8, 5)

_font_cache: list = []


def _font():
    if not _font_cache:
        _font_cache.append(ImageFont.load_default())
    return _font_cache[0]


def _text(text: str, color=TEXT) -> np.ndarray:
    """Linha de texto RGB sobre `PAGE` (caracteres fora do latin-1 viram `?`)."""
    text = text.encode("latin-1", "replace").decode("latin-1") or " "
    font = _font()
    _, _, right, bottom = ImageDraw.Draw(Image.new("RGB", (1, 1))).textbbox((0, 0), text, font=font)
    img = Image.new("RGB", (right + 2, bottom + 2), PAGE)
    ImageDraw.Draw(img).text((0, 0), text, font=font, fill=color)
    return np.asarray(img, dtype=np.uint8)


def _vstack(blocks: list[np.ndarray], gap: int = 0, width: int | None = None) -> np.ndarray:
    width = max(b.shape[1] for b in blocks) if width is None else width
    height = sum(b.shape[0] for b in blocks) + gap * (len(blocks) - 1)
    canvas = np.empty((height, width, 3), dtype=np.uint8)
    canvas[:] = PAGE
    y = 0
    for b in blocks:
        canvas[y : y + b.shape[0], : b.shape[1]] = b
        y += b.shape[0] + gap
    return canvas


def _hstack(blocks: list[np.ndarray], gap: int) -> np.ndarray:
    height = max(b.shape[0] for b in blocks)
    width = sum(b.shape[1] for b in blocks) + gap * (len(blocks) - 1)
    canvas = np.empty((height, width, 3), dtype=np.uint8)
    canvas[:] = PAGE
    x = 0
    for b in blocks:
        canvas[: b.shape[0], x : x + b.shape[1]] = b
        x += b.shape[1] + gap
    return canvas


def _flow(items: list[np.ndarray], max_w: int = FLOW_MAX_W, gap: int = GAP) -> np.ndarray:
    """Itens lado a lado, quebrando de linha quando passam de `max_w` (um item largo fica sozinho)."""
    shelves, current, used = [], [], 0
    for item in items:
        if current and used + gap + item.shape[1] > max_w:
            shelves.append(current)
            current, used = [], 0
        used += item.shape[1] + (gap if current else 0)
        current.append(item)
    if current:
        shelves.append(current)
    return _vstack([_hstack(s, gap) for s in shelves], gap)


def _labeled(label: str, img: np.ndarray) -> np.ndarray:
    return _vstack([_text(label), img], gap=2)


def _over(rgba: np.ndarray, background) -> np.ndarray:
    """RGBA sobre `background` (cor ou array (h, w, 3)); alfa 0 e 255 saem exatos."""
    alpha = rgba[..., 3:4].astype(np.uint16)
    bg = np.asarray(background, dtype=np.uint16)
    blended = (rgba[..., :3].astype(np.uint16) * alpha + bg * (255 - alpha) + 127) // 255
    return blended.astype(np.uint8)


def _scale(arr: np.ndarray, k: int) -> np.ndarray:
    """Ampliação inteira por repetição de pixels (igual a `np.kron(arr, ones((k, k, 1)))`)."""
    return np.repeat(np.repeat(arr, k, axis=0), k, axis=1)


def _gray(rgba: np.ndarray) -> np.ndarray:
    out = np.array(rgba, dtype=np.uint8)
    out[..., :3] = np.rint(rgba[..., :3].astype(np.float64) @ LUMA).astype(np.uint8)[..., None]
    return out


def _gray_rgb(rgb: np.ndarray) -> np.ndarray:
    return np.rint(rgb.astype(np.float64) @ LUMA).astype(np.uint8)[..., None].repeat(3, axis=-1)


def _load_rgba(path: Path) -> np.ndarray:
    with Image.open(path) as img:
        return np.array(img.convert("RGBA"), dtype=np.uint8)


def _save_png(arr: np.ndarray, out: Path) -> Path:
    out = Path(out)
    out.parent.mkdir(parents=True, exist_ok=True)
    Image.fromarray(arr, "RGB").save(out, format="PNG", compress_level=6)
    return out


def _colors(palette: Palette) -> tuple[tuple[int, int, int], tuple[int, int, int], tuple[int, int, int]]:
    """(void, piso aceso, contorno) em RGB."""
    lit = hex_to_rgb(load_legibility()["floors"]["lit"])
    return hex_to_rgb(palette.system["background_void"]), lit, hex_to_rgb(palette.system["outline_espresso"])


def _swatches(palette: Palette) -> np.ndarray:
    rgb = palette.rgb()
    rows = -(-len(rgb) // SWATCH_COLS)
    step = SWATCH + SWATCH_GAP
    canvas = np.empty((rows * step - SWATCH_GAP, SWATCH_COLS * step - SWATCH_GAP, 3), dtype=np.uint8)
    canvas[:] = PAGE
    for k, color in enumerate(rgb):
        r, c = divmod(k, SWATCH_COLS)
        canvas[r * step : r * step + SWATCH, c * step : c * step + SWATCH] = color
    return canvas


def iso_tile_center(row: int, col: int) -> tuple[int, int]:
    """Centro `(x, y)` do ladrilho `(row, col)` na maquete isométrica (pixels da maquete)."""
    width = MOCK_N * TILE_W + 2 * MOCK_PAD
    return width // 2 + (col - row) * (TILE_W // 2), MOCK_TOP + TILE_H // 2 + (row + col) * (TILE_H // 2)


def iso_footprint_center(row: int, col: int, fu: int = 1, fv: int = 1) -> tuple[int, int]:
    """Centro `(x, y)` da área de `fv` linhas x `fu` colunas a partir de `(row, col)`."""
    x0, y0 = iso_tile_center(row, col)
    x1, y1 = iso_tile_center(row + fv - 1, col + fu - 1)
    return (x0 + x1) // 2, (y0 + y1) // 2


def _blit(canvas: np.ndarray, rgba: np.ndarray, x0: int, y0: int) -> None:
    height, width = canvas.shape[:2]
    top, left = max(y0, 0), max(x0, 0)
    bottom, right = min(y0 + rgba.shape[0], height), min(x0 + rgba.shape[1], width)
    if top >= bottom or left >= right:
        return
    region = canvas[top:bottom, left:right]
    region[...] = _over(rgba[top - y0 : bottom - y0, left - x0 : right - x0], region)


def _atlas_tiles(manifest: dict, assets_root: Path) -> list[np.ndarray] | None:
    for asset_id in sorted(manifest.get("assets", {})):
        entry = manifest["assets"][asset_id]
        out = entry.get("output") or {}
        path = Path(assets_root) / out.get("path", "")
        if entry.get("kind") != "floor_atlas" or not out.get("path") or not path.is_file():
            continue
        atlas = _load_rgba(path)
        cols = out.get("cols") or atlas.shape[1] // TILE_W
        spots = [(t["row"], t["col"]) for t in entry.get("tiles") or []]
        if not spots:
            spots = [(r, c) for r in range(atlas.shape[0] // TILE_H) for c in range(cols) if atlas[r * TILE_H : (r + 1) * TILE_H, c * TILE_W : (c + 1) * TILE_W, 3].any()]
        tiles = [atlas[r * TILE_H : (r + 1) * TILE_H, c * TILE_W : (c + 1) * TILE_W] for r, c in spots]
        if tiles:
            return tiles
    return None


def _flat_tile(lit, outline) -> np.ndarray:
    mask = diamond_mask()
    rgb = draw_outline(np.where(mask[..., None], np.array(lit, dtype=np.uint8), 0).astype(np.uint8), mask, outline)
    return np.dstack([rgb, np.where(mask, 255, 0).astype(np.uint8)])


def _character_frames(entry: dict, frame_h: int, rgba: np.ndarray) -> dict[str, np.ndarray]:
    """Quadro de cada linha da folha por direção, mais as vistas espelhadas (`flip_for`)."""
    frames = {row["dir"]: rgba[k * frame_h : (k + 1) * frame_h] for k, row in enumerate(entry.get("rows") or [])}
    for name, source in (entry.get("flip_for") or {}).items():
        if source in frames:
            frames[name] = frames[source][:, ::-1]
    return frames


def _objects(manifest: dict, assets_root: Path) -> list[tuple[str, tuple[int, int], tuple[int, int], np.ndarray, tuple[int, int]]]:
    """`(kind, tile, footprint, sprite RGBA, pivô)` do Arthur nas 8 vistas e dos props, em ordem de id."""
    placed = []
    assets = manifest.get("assets", {})
    used_tiles = {PROP_LAYOUT[aid] for aid in assets if aid in PROP_LAYOUT}
    fallback_tiles = [t for t in PROP_TILES if t not in used_tiles]
    fallback_idx = 0
    for asset_id in sorted(assets):
        entry = assets[asset_id]
        out = entry.get("output") or {}
        path = Path(assets_root) / out.get("path", "")
        if not out.get("path") or not path.is_file():
            continue
        rgba = _load_rgba(path)
        if entry.get("kind") == "character_sheet" and out.get("frame_h"):
            frame_h = out["frame_h"]
            pivot = (entry.get("pivot") or {}).get("x", out.get("frame_w", rgba.shape[1]) // 2), (entry.get("pivot") or {}).get("y", frame_h - 4)
            frames = _character_frames(entry, frame_h, rgba)
            slots = [(v, frames[v]) for v in ARTHUR_VIEWS if v in frames]
            for tile, (view, frame) in zip(ARTHUR_TILES, slots):
                flipped = view in (entry.get("flip_for") or {})
                placed.append(("character", tile, (1, 1), frame, (frame.shape[1] - 1 - pivot[0] if flipped else pivot[0], pivot[1])))
        elif entry.get("kind") == "prop":
            if asset_id in PROP_LAYOUT:
                tile = PROP_LAYOUT[asset_id]
            elif fallback_idx < len(fallback_tiles):
                tile = fallback_tiles[fallback_idx]
                fallback_idx += 1
            else:
                continue
            fp = entry.get("footprint") or [1, 1]
            fu, fv = int(fp[0]), int(fp[1])
            pivot = entry.get("pivot") or {}
            placed.append(("prop", tile, (fu, fv), rgba, (pivot.get("x", rgba.shape[1] // 2), pivot.get("y", rgba.shape[0] - 1))))
    return placed


def _draw_shadow(canvas: np.ndarray, floor_mask: np.ndarray, kind: str, sprite: np.ndarray, cx: int, cy: int) -> None:
    """Desenha sombra de contato sutil sobre o piso (`floor_mask`) antes dos sprites."""
    height, width = canvas.shape[:2]
    if kind == "character":
        scx, scy, rx, ry, alpha_val = cx, cy - 1, 14.0, 7.0, 92
        x0, x1 = max(0, int(scx - rx - 1)), min(width, int(scx + rx + 2))
        y0, y1 = max(0, int(scy - ry - 1)), min(height, int(scy + ry + 2))
        if x0 >= x1 or y0 >= y1:
            return
        yy, xx = np.mgrid[y0:y1, x0:x1]
        mask = (((xx - scx) / rx) ** 2 + ((yy - scy) / ry) ** 2) <= 1.0
    else:
        alpha = sprite[..., 3] > 0
        if not alpha.any():
            return
        _, _, lu, lv, is_box = footprint_span(alpha)
        scx, scy, alpha_val = cx, cy + 1, 78
        if is_box:
            hu, hv = lu + 3.0, lv + 3.0
            half_w = int(np.ceil((hu + hv) * 0.5)) + 1
            half_h = int(np.ceil((hu + hv) * 0.25)) + 1
            x0, x1 = max(0, scx - half_w), min(width, scx + half_w + 1)
            y0, y1 = max(0, scy - half_h), min(height, scy + half_h + 1)
            if x0 >= x1 or y0 >= y1:
                return
            yy, xx = np.mgrid[y0:y1, x0:x1]
            dx, dy = xx - scx, yy - scy
            mask = (np.abs(dx + 2.0 * dy) <= hu) & (np.abs(-dx + 2.0 * dy) <= hv)
        else:
            rx = float(max(4, min(sprite.shape[1] // 2, 16)))
            ry = float(max(2.0, rx * 0.5))
            x0, x1 = max(0, int(scx - rx - 1)), min(width, int(scx + rx + 2))
            y0, y1 = max(0, int(scy - ry - 1)), min(height, int(scy + ry + 2))
            if x0 >= x1 or y0 >= y1:
                return
            yy, xx = np.mgrid[y0:y1, x0:x1]
            mask = (((xx - scx) / rx) ** 2 + ((yy - scy) / ry) ** 2) <= 1.0

    mask &= floor_mask[y0:y1, x0:x1]
    if not mask.any():
        return
    rgba = np.zeros((y1 - y0, x1 - x0, 4), dtype=np.uint8)
    rgba[..., :3] = SHADOW_RGB
    rgba[mask, 3] = alpha_val
    region = canvas[y0:y1, x0:x1]
    region[...] = _over(rgba, region)


def render_iso_mock(manifest: dict, assets_root: Path, *, palette: Palette) -> np.ndarray:
    """Maquete isométrica 7x7 em escala de jogo (RGB): piso do atlas sobre `background_void`, Arthur nas vistas e os props."""
    void, lit, outline = _colors(palette)
    tiles = _atlas_tiles(manifest, assets_root) or [_flat_tile(lit, outline)]
    width = MOCK_N * TILE_W + 2 * MOCK_PAD
    height = MOCK_TOP + MOCK_N * TILE_H + TILE_H // 2 + MOCK_PAD
    canvas = np.empty((height, width, 3), dtype=np.uint8)
    canvas[:] = void
    floor_mask = np.zeros((height, width), dtype=bool)
    for r in range(MOCK_N):
        for c in range(MOCK_N):
            cx, cy = iso_tile_center(r, c)
            tile = tiles[(r * 3 + c * 5 + r * c) % len(tiles)]
            x0, y0 = cx - TILE_W // 2, cy - TILE_H // 2
            _blit(canvas, tile, x0, y0)
            top, left = max(y0, 0), max(x0, 0)
            bottom, right = min(y0 + tile.shape[0], height), min(x0 + tile.shape[1], width)
            if top < bottom and left < right:
                floor_mask[top:bottom, left:right] |= tile[top - y0 : bottom - y0, left - x0 : right - x0, 3] > 0

    objects = sorted(
        _objects(manifest, assets_root),
        key=lambda o: (o[1][0] + o[2][1] - 1 + o[1][1] + o[2][0] - 1, o[1][0] + o[2][1] - 1, o[1][1] + o[2][0] - 1),
    )
    for kind, (r, c), (fu, fv), sprite, _ in objects:
        cx, cy = iso_footprint_center(r, c, fu, fv)
        _draw_shadow(canvas, floor_mask, kind, sprite, cx, cy)
    for _, (r, c), (fu, fv), sprite, (px, py) in objects:
        cx, cy = iso_footprint_center(r, c, fu, fv)
        _blit(canvas, sprite, cx - px, cy - py)
    return canvas


def _asset_block(asset_id: str, entry: dict, assets_root: Path, void, lit) -> np.ndarray:
    out = entry.get("output") or {}
    rel = out.get("path", "")
    issues = "; ".join(entry.get("known_issues") or [])
    header = f"{asset_id}  [{entry.get('kind', '?')}]  {entry.get('status', '?')}  {out.get('w', '?')}x{out.get('h', '?')}  {rel}"
    if issues:
        header += f"  issues: {issues[:100]}"
    path = Path(assets_root) / rel
    if not rel or not path.is_file():
        return _vstack([_text(header), _text(f"ARQUIVO AUSENTE: {rel}", WARN)], gap=2)
    rgba = _load_rgba(path)
    on_void, on_lit = _over(rgba, void), _over(rgba, lit)
    items = [
        _labeled("1x void", on_void),
        _labeled("1x piso aceso", on_lit),
        _labeled("4x void", _scale(on_void, ZOOM)),
        _labeled("4x piso aceso", _scale(on_lit, ZOOM)),
        _labeled("4x cinza", _scale(_over(_gray(rgba), void), ZOOM)),
    ]
    blocks = [_text(header), _flow(items)]
    if entry.get("kind") == "character_sheet" and out.get("frame_h"):
        frame_h = out["frame_h"]
        frames = _character_frames(entry, frame_h, rgba)
        views = [_labeled(v, _scale(_over(frames[v], lit), ZOOM)) for v in ARTHUR_VIEWS if v in frames]
        if views:
            blocks.append(_flow(views))
    return _vstack(blocks, gap=4)


def render_contact_sheet(manifest: dict, assets_root: Path, out: Path, *, palette: Palette) -> Path:
    """PNG de revisão: paleta, cada asset a 1x e 4x (void e piso aceso, e em cinza) e a maquete isométrica 7x7."""
    void, lit, _ = _colors(palette)
    assets = manifest.get("assets", {})
    sections = [
        _text(f"BlindTuner contact sheet | paleta {palette.name} v{palette.version} ({palette.status}) | {len(palette.colors)} cores | sha {palette.sha256()[:12]}"),
        _swatches(palette),
    ]
    for asset_id in sorted(assets):
        sections.append(_asset_block(asset_id, assets[asset_id], Path(assets_root), void, lit))
    mock = render_iso_mock(manifest, assets_root, palette=palette)
    sections.append(_text("maquete isometrica 7x7 (piso do atlas, Arthur nas vistas e props, escala de jogo)"))
    sections.append(
        _flow(
            [
                _labeled("1x", mock),
                _labeled(f"{MOCK_ZOOM}x", _scale(mock, MOCK_ZOOM)),
                _labeled(f"{MOCK_ZOOM}x cinza", _scale(_gray_rgb(mock), MOCK_ZOOM)),
            ]
        )
    )
    body = _vstack(sections, gap=GAP)
    page = np.empty((body.shape[0] + 2 * MARGIN, body.shape[1] + 2 * MARGIN, 3), dtype=np.uint8)
    page[:] = PAGE
    page[MARGIN : MARGIN + body.shape[0], MARGIN : MARGIN + body.shape[1]] = body
    return _save_png(page, out)


def render_floor_review_sheet(native: np.ndarray, lat: Lattice, source_id: str, out: Path) -> Path:
    """Folha de curadoria: a imagem nativa com a malha numerada e cada ladrilho `r,c` ampliado (vermelho = cortado pela borda)."""
    native = np.asarray(native, dtype=np.uint8)[..., :3]
    overview = Image.fromarray(native, "RGB")
    draw = ImageDraw.Draw(overview)
    font = _font()
    tiles = []
    for r in range(lat.n):
        for c in range(lat.n):
            cx, cy = lat.center(r, c)
            draw.text((cx - 8 + 1, cy - 5 + 1), f"{r},{c}", font=font, fill=(0, 0, 0))
            draw.text((cx - 8, cy - 5), f"{r},{c}", font=font, fill=AMBER)
            rgb, mask = sample_tile(native, lat, r, c)
            complete = int(mask.sum()) == int(diamond_mask().sum())
            rgba = np.dstack([rgb, np.where(mask, 255, 0).astype(np.uint8)])
            tiles.append(_labeled(f"{r},{c}" + ("" if complete else " (cortado)"), _scale(_over(rgba, PAGE), REVIEW_ZOOM)))
    rows = [_hstack(tiles[r * lat.n : (r + 1) * lat.n], GAP) for r in range(lat.n)]
    body = _vstack(
        [
            _text(f"curadoria de piso | fonte {source_id} | malha {lat.n}x{lat.n} (linha,coluna)"),
            np.asarray(overview, dtype=np.uint8),
            _vstack(rows, gap=GAP),
        ],
        gap=GAP,
    )
    page = np.empty((body.shape[0] + 2 * MARGIN, body.shape[1] + 2 * MARGIN, 3), dtype=np.uint8)
    page[:] = PAGE
    page[MARGIN : MARGIN + body.shape[0], MARGIN : MARGIN + body.shape[1]] = body
    return _save_png(page, out)
