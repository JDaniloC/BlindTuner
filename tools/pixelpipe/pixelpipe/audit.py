"""Auditor de PNGs: alfa, halo, paleta, contorno, órfãos, geometria de ladrilho, nome x tamanho e legibilidade.

`audit_png` olha um arquivo; `audit_paths` junta vários, cruza com o manifest (gate de release)
e, com `baseline`, só reprova regressão (mais alfa parcial, mais cores, contorno perdido) ou
arquivo fora do baseline. `OUTLINE_MIN_FRACTION` e `ORPHANS_MAX_PER_100PX` foram aprovados no C1;
o limite de órfãos vale só para personagens e adereços (ladrilhos e atlas de piso são isentos).
"""

import math
import re
from dataclasses import dataclass, field
from pathlib import Path, PurePosixPath

import numpy as np
from PIL import Image

from pixelpipe.cane import LOWER_FRACTION, _light_neutral
from pixelpipe.color import hex_to_rgb, lightness, rgb_to_hex, wcag_contrast
from pixelpipe.floor import TILE_H, TILE_W, diamond_mask
from pixelpipe.io_utils import read_json
from pixelpipe.manifest import release_blockers
from pixelpipe.palette import OUTLINE_RGB, Palette

OUTLINE_MIN_FRACTION = 0.90  # fração mínima dos pixels de borda que são `#1A120C`
ORPHANS_MAX_PER_100PX = 3.0  # órfãos (opaco sem vizinho-8 da mesma cor) por 100 pixels opacos
HALO_MIN_LSTAR = 70.0  # pixel de borda (fora o contorno) claro assim ...
HALO_MIN_GAP = 15.0  # ... e mais claro que a mediana da figura em ao menos isto é halo
# o veio de madeira do piso e o brilho do olho de um retrato são pixels isolados por natureza; o limite vale para os demais
ORPHAN_EXEMPT_KINDS = ("tile", "bust")
SCENE_MAX_COLORS = 64  # a ilustração da cena também tem paleta própria, e é opaca de borda a borda
BUST_MAX_COLORS = 64  # o retrato tem paleta própria, da pessoa: só a quantidade de cores é conferida
KINDS = ("static", "strip", "tile", "character", "bust", "scene")
KIND_OF_RECIPE = {"bust": "bust", "character_sheet": "character", "floor_atlas": "tile", "portrait": "static", "prop": "static", "scene": "scene"}
LEGIBILITY_PATH = Path(__file__).with_name("legibility.json")
_NAME_SIZE = re.compile(r"(\d+)x(\d+)", re.IGNORECASE)


@dataclass(frozen=True)
class Finding:
    path: str
    code: str
    severity: str  # "error" | "warn" | "info"
    message: str


@dataclass
class AuditReport:
    findings: list[Finding] = field(default_factory=list)
    regressions: list[str] = field(default_factory=list)
    baseline_mode: bool = False

    @property
    def ok(self) -> bool:
        if self.baseline_mode:
            return not self.regressions and not any(f.code == "STATUS_RELEASE" for f in self.findings)
        return not any(f.severity == "error" for f in self.findings)


def load_legibility() -> dict:
    return read_json(LEGIBILITY_PATH)


def _load_rgba(path: Path) -> np.ndarray:
    with Image.open(path) as img:
        return np.array(img.convert("RGBA"), dtype=np.uint8)


def _pack(rgb: np.ndarray) -> np.ndarray:
    rgb = rgb.astype(np.int64)
    return (rgb[..., 0] << 16) | (rgb[..., 1] << 8) | rgb[..., 2]


def _edge(solid: np.ndarray) -> np.ndarray:
    """Pixels visíveis com algum vizinho-4 transparente (fora da imagem não conta como transparente)."""
    pad = np.pad(solid, 1, constant_values=True)
    inner = pad[1:-1, 1:-1] & pad[:-2, 1:-1] & pad[2:, 1:-1] & pad[1:-1, :-2] & pad[1:-1, 2:]
    return solid & ~inner


def outline_fraction(rgba: np.ndarray) -> float:
    """Fração dos pixels de borda que têm exatamente a cor de contorno; 0 se não há pixel visível."""
    edge = _edge(rgba[..., 3] > 0)
    if not edge.any():
        return 0.0
    return float((rgba[..., :3][edge] == OUTLINE_RGB).all(axis=-1).mean())


def _stats(rgba: np.ndarray) -> dict:
    alpha = rgba[..., 3]
    solid = alpha > 0
    return {
        "semi_alpha": int(((alpha > 0) & (alpha < 255)).sum()),
        "colors": int(np.unique(_pack(rgba[..., :3][solid])).size),
        "has_outline": outline_fraction(rgba) >= OUTLINE_MIN_FRACTION,
    }


def _orphans(packed: np.ndarray, solid: np.ndarray) -> np.ndarray:
    """Pixels visíveis sem nenhum vizinho-8 visível da mesma cor."""
    height, width = solid.shape
    key = np.where(solid, packed, -1)
    pad = np.pad(key, 1, constant_values=-2)
    has_same = np.zeros(solid.shape, dtype=bool)
    for dy in (0, 1, 2):
        for dx in (0, 1, 2):
            if (dy, dx) != (1, 1):
                has_same |= pad[dy : dy + height, dx : dx + width] == key
    return solid & ~has_same


def _name_size(path: Path) -> tuple[int, int] | None:
    found = _NAME_SIZE.findall(path.stem)
    return (int(found[-1][0]), int(found[-1][1])) if found else None


def _check_alpha_halo_palette(rgba, palette, add, kind="static") -> None:
    alpha = rgba[..., 3]
    solid = alpha > 0
    semi = int(((alpha > 0) & (alpha < 255)).sum())
    if semi:
        add("ALFA_NAO_BINARIO", "error", f"{semi} pixel(s) com alfa entre 1 e 254 (o contrato é 0 ou 255)")
    if not solid.any():
        add("SEM_CONTORNO", "warn", "imagem sem pixels visíveis")
        return
    rgb = rgba[..., :3]
    if kind == "scene":
        if not solid.all():
            add("CENA_COM_FURO", "error", f"{int((~solid).sum())} pixel(s) transparente(s); a cena cobre a tela inteira")
        count = len(np.unique(rgb[solid], axis=0))
        if count > SCENE_MAX_COLORS:
            add("PALETA_ABERTA", "error", f"{count} cores; a cena usa no máximo {SCENE_MAX_COLORS}")
        return
    edge = _edge(solid)
    halo_pool = edge & ~(rgb == OUTLINE_RGB).all(axis=-1)
    if halo_pool.any():
        median_l = float(np.median(lightness(rgb[solid])))
        l_edge = lightness(rgb[halo_pool])
        halo = int(((l_edge >= HALO_MIN_LSTAR) & (l_edge - median_l >= HALO_MIN_GAP)).sum())
        if halo:
            # no retrato grande, cabelo e bigode brancos chegam à borda: avisa, não reprova
            add("HALO", "warn" if kind == "bust" else "error", f"{halo} pixel(s) claro(s) na borda da figura (halo de recorte)")
    if kind == "bust":
        count = len(np.unique(rgb[solid], axis=0))
        if count > BUST_MAX_COLORS:
            add("PALETA_ABERTA", "error", f"{count} cores; o retrato usa no máximo {BUST_MAX_COLORS}")
        return
    if palette is not None:
        packed = _pack(rgb)
        outside = solid & ~np.isin(packed, _pack(palette.rgb()))
        if outside.any():
            colors = [rgb_to_hex(c) for c in np.unique(rgb[outside], axis=0)]
            shown = ", ".join(colors[:5]) + (" ..." if len(colors) > 5 else "")
            add("PALETA_ABERTA", "error", f"{int(outside.sum())} pixel(s) em {len(colors)} cor(es) fora da paleta {palette.name}: {shown}")
    fraction = outline_fraction(rgba)
    if fraction < OUTLINE_MIN_FRACTION:
        add("SEM_CONTORNO", "warn", f"só {fraction:.0%} da borda tem o contorno #1A120C (mínimo {OUTLINE_MIN_FRACTION:.0%})")
    if kind in ORPHAN_EXEMPT_KINDS:
        return
    orphans = int(_orphans(_pack(rgb), solid).sum())
    rate = orphans / int(solid.sum()) * 100
    if rate > ORPHANS_MAX_PER_100PX:
        add("ORFAOS", "warn", f"{orphans} pixel(s) órfão(s) ({rate:.1f} por 100 px opacos; máximo {ORPHANS_MAX_PER_100PX})")


def _check_tile_geometry(rgba, entry, add) -> None:
    out = (entry or {}).get("output") or {}
    tile_w, tile_h = out.get("tile_w", TILE_W), out.get("tile_h", TILE_H)
    height, width = rgba.shape[:2]
    if (tile_w, tile_h) != (TILE_W, TILE_H):
        add("GEOMETRIA_LADRILHO", "error", f"ladrilho declarado {tile_w}x{tile_h}; o contrato é {TILE_W}x{TILE_H}")
        return
    if width % TILE_W or height % TILE_H:
        add("GEOMETRIA_LADRILHO", "error", f"imagem {width}x{height} não é múltiplo de {TILE_W}x{TILE_H}")
        return
    rows, cols = height // TILE_H, width // TILE_W
    cells = (rgba[..., 3] > 0).reshape(rows, TILE_H, cols, TILE_W).transpose(0, 2, 1, 3)
    counts = cells.sum(axis=(2, 3))
    bad = ~((cells == diamond_mask()).all(axis=(2, 3)) | (counts == 0))
    if bad.any():
        where = [f"{r},{c}={int(counts[r, c])}px" for r, c in np.argwhere(bad)[:6]]
        add("GEOMETRIA_LADRILHO", "error", f"{int(bad.sum())} célula(s) fora do losango de {int(diamond_mask().sum())} px (linha,coluna=px): {'; '.join(where)}")
    elif not counts.any():
        add("GEOMETRIA_LADRILHO", "error", "nenhum ladrilho opaco na imagem")


def _check_name_size(path, rgba, kind, entry, add) -> None:
    height, width = rgba.shape[:2]
    out = (entry or {}).get("output") or {}
    named = _name_size(path)
    if out.get("w") is not None and (out["w"], out.get("h")) != (width, height):
        add("NOME_TAMANHO", "error", f"manifest diz {out['w']}x{out.get('h')}; o arquivo tem {width}x{height}")
    if named is None:
        add("NOME_TAMANHO", "info", "nome sem LxA; nada a conferir")
        return
    nw, nh = named
    if kind in ("static", "character", "bust", "scene"):
        if (nw, nh) != (width, height):
            add("NOME_TAMANHO", "error", f"nome diz {nw}x{nh}; o arquivo tem {width}x{height}")
    if kind == "character" and {"frame_w", "frame_h"} <= out.keys():
        got = (out["frame_w"] * out.get("frames", 1), out["frame_h"] * out.get("rows", 1))
        if got != (width, height):
            add("NOME_TAMANHO", "error", f"quadro {out['frame_w']}x{out['frame_h']} x frames/linhas do manifest = {got[0]}x{got[1]}; o arquivo tem {width}x{height}")
    if kind == "strip":
        if {"frame_w", "frame_h", "frames"} <= out.keys():
            if (nw, nh) != (out["frame_w"], out["frame_h"]):
                add("NOME_TAMANHO", "error", f"nome diz quadro {nw}x{nh}; manifest diz {out['frame_w']}x{out['frame_h']}")
            got = (out["frame_w"] * out["frames"], out["frame_h"] * out.get("rows", 1))
            if got != (width, height):
                add("NOME_TAMANHO", "error", f"{out['frames']} quadro(s) de {out['frame_w']}x{out['frame_h']} dão {got[0]}x{got[1]}; o arquivo tem {width}x{height}")
        elif width % nw or height % nh:
            add("NOME_TAMANHO", "error", f"arquivo {width}x{height} não é múltiplo do quadro {nw}x{nh} do nome")
    if kind == "tile":
        tile = (out.get("tile_w", nw), out.get("tile_h", nh))
        if (nw, nh) != tile:
            add("NOME_TAMANHO", "error", f"nome diz ladrilho {nw}x{nh}; manifest diz {tile[0]}x{tile[1]}")


def _mode_color(rgb: np.ndarray) -> tuple[int, int, int]:
    """Cor mais frequente de `rgb` (N, 3); empate vai para a menor."""
    colors, counts = np.unique(rgb, axis=0, return_counts=True)
    return tuple(int(v) for v in colors[int(np.argmax(counts))])


def _check_legibility(rgba, entry, add) -> None:
    rules = load_legibility()
    floors = rules["floors"]
    out = (entry or {}).get("output") or {}
    height, width = rgba.shape[:2]
    frame_h = out.get("frame_h") or min(width, height)
    labels = [r.get("dir") for r in (entry or {}).get("rows") or []]
    cane = rules["cane_core"]
    cores, torso = [], []
    for r in range(max(1, height // frame_h)):
        frame = rgba[r * frame_h : (r + 1) * frame_h]
        solid = frame[..., 3] > 0
        used = np.flatnonzero(solid.any(axis=1))
        if not used.size:
            continue
        top, bottom = int(used[0]), int(used[-1])
        span = bottom - top + 1
        rowix = np.arange(frame.shape[0])[:, None]
        lower = rowix >= top + math.ceil(span * LOWER_FRACTION)
        core = solid & lower & _light_neutral(frame[..., :3])
        label = labels[r] if r < len(labels) and labels[r] else str(r)
        if core.any():
            cores.append((label, _mode_color(frame[..., :3][core])))
        mid = (rowix >= top + span // 3) & (rowix < top + math.ceil(span * LOWER_FRACTION))
        body = solid & mid & ~(frame[..., :3] == OUTLINE_RGB).all(axis=-1)
        torso.append(frame[..., :3][body])
    if not cores:
        add("LEGIBILIDADE_BENGALA", "warn", "nenhum miolo de bengala (pixel claro e neutro na parte baixa) para medir")
    worst = None
    for label, color in cores:
        hex_core = rgb_to_hex(color)
        ratios = {name: wcag_contrast(hex_core, floors[name]) for name in cane["against"]}
        for name, ratio in ratios.items():
            if ratio < cane["min_contrast"]:
                add("LEGIBILIDADE_BENGALA", "error", f"linha {label}: miolo {hex_core} tem {ratio:.2f}:1 contra o piso {name} {floors[name]} (mínimo {cane['min_contrast']}:1)")
        if worst is None or min(ratios.values()) < min(worst[2].values()):
            worst = (label, hex_core, ratios)
    if worst is not None:
        extra = {name: wcag_contrast(worst[1], floors[name]) for name in cane["informative"]}
        text = ", ".join(f"{n} {v:.2f}" for n, v in {**worst[2], **extra}.items())
        add("LEGIBILIDADE_BENGALA", "info", f"menor contraste do miolo (linha {worst[0]}, {worst[1]}): {text}")
    body_pixels = np.concatenate(torso) if torso else np.zeros((0, 3), dtype=np.uint8)
    if body_pixels.size:
        coat = rgb_to_hex(_mode_color(body_pixels))
        coat_rule = rules["coat"]
        reference = floors[coat_rule["against"]]
        delta = abs(float(lightness(np.array(hex_to_rgb(coat), dtype=np.uint8))) - float(lightness(np.array(hex_to_rgb(reference), dtype=np.uint8))))
        if delta < coat_rule["min_delta_lstar"]:
            add("LEGIBILIDADE_CASACO", "error", f"casaco {coat}: ΔL* de {delta:.1f} contra o piso {coat_rule['against']} {reference} (mínimo {coat_rule['min_delta_lstar']})")


def audit_png(path: Path, *, palette: Palette | None = None, entry: dict | None = None, kind: str = "static") -> list[Finding]:
    """Achados de um PNG. `kind`: `static`, `strip`, `tile` (ladrilho ou atlas) ou `character` (folha de personagem)."""
    if kind not in KINDS:
        raise ValueError(f"kind inválido {kind!r}; use um de {KINDS}")
    path = Path(path)
    rgba = _load_rgba(path)
    findings: list[Finding] = []

    def add(code: str, severity: str, message: str) -> None:
        findings.append(Finding(path.as_posix(), code, severity, message))

    _check_alpha_halo_palette(rgba, palette, add, kind)
    _check_name_size(path, rgba, kind, entry, add)
    if kind == "tile":
        _check_tile_geometry(rgba, entry, add)
    if kind == "character":
        _check_legibility(rgba, entry, add)
    return findings


def make_baseline(paths: list[Path], root: Path) -> dict:
    """Retrato dos PNGs de hoje: `{"files": {caminho relativo a root: {semi_alpha, colors, has_outline}}}`."""
    root = Path(root).resolve()
    files = {}
    for path in sorted(Path(p) for p in paths):
        files[Path(path).resolve().relative_to(root).as_posix()] = _stats(_load_rgba(path))
    return {"files": files}


def _longest_suffix_match(posix: str, keys) -> str | None:
    hits = [k for k in keys if posix == k or posix.endswith("/" + k)]
    return max(hits, key=len) if hits else None


def _entry_index(manifest: dict | None) -> dict[str, tuple[str, dict]]:
    index = {}
    for asset_id, entry in ((manifest or {}).get("assets") or {}).items():
        rel = (entry.get("output") or {}).get("path")
        if rel:
            index[PurePosixPath(rel.replace("\\", "/")).as_posix()] = (asset_id, entry)
    return index


def _kind_of(entry: dict | None) -> str:
    if entry is None:
        return "static"
    kind = KIND_OF_RECIPE.get(entry.get("kind", ""))
    if kind:
        return kind
    return "strip" if (entry.get("output") or {}).get("frames", 1) > 1 else "static"


def audit_paths(paths: list[Path], *, palette: Palette | None = None, manifest: dict | None = None, baseline: dict | None = None, release: bool = False) -> AuditReport:
    """Audita vários PNGs. `manifest` dá a entrada (e o tipo) de cada um; `release` aplica o gate de release; `baseline` troca "sem achados" por "sem regressão"."""
    if release and manifest is None:
        raise ValueError("release=True exige o manifest")
    report = AuditReport(baseline_mode=baseline is not None)
    index = _entry_index(manifest)
    for path in (Path(p) for p in paths):
        posix = path.as_posix()
        hit = _longest_suffix_match(posix, index)
        entry = index[hit][1] if hit else None
        report.findings.extend(audit_png(path, palette=palette, entry=entry, kind=_kind_of(entry)))
        if baseline is not None:
            _compare_baseline(path, posix, baseline, report)
    if release:
        for blocker in release_blockers(manifest):
            asset_id = blocker.split(":", 1)[0].split("[", 1)[0]
            where = ((manifest["assets"].get(asset_id) or {}).get("output") or {}).get("path", asset_id)
            report.findings.append(Finding(where, "STATUS_RELEASE", "error", blocker))
    return report


def _compare_baseline(path: Path, posix: str, baseline: dict, report: AuditReport) -> None:
    files = baseline.get("files", {})
    key = _longest_suffix_match(posix, files)
    if key is None:
        report.regressions.append(f"{posix}: arquivo novo, fora do baseline")
        return
    now, was = _stats(_load_rgba(path)), files[key]
    if now["semi_alpha"] > was["semi_alpha"]:
        report.regressions.append(f"{posix}: alfa parcial subiu de {was['semi_alpha']} para {now['semi_alpha']}")
    if now["colors"] > was["colors"]:
        report.regressions.append(f"{posix}: cores subiram de {was['colors']} para {now['colors']}")
    if was["has_outline"] and not now["has_outline"]:
        report.regressions.append(f"{posix}: perdeu o contorno")
