"""CLI único do pixelpipe: `python -m pixelpipe <subcomando>` (rodado de `tools/pixelpipe`).

Códigos de saída: 0 tudo certo; 1 erro de item, gate ou auditoria reprovada; 2 uso incorreto
(argumento inválido, arquivo ausente, JSON ilegível). A raiz do repositório é o ancestral deste
arquivo que contém `godot/` e `tools/pixelpipe/` (nunca o diretório atual).
"""

import argparse
import os
import sys
from pathlib import Path

import numpy as np
from PIL import Image

from pixelpipe.audit import audit_paths, make_baseline
from pixelpipe.background import drop_edge_frame, estimate_bg, keyout
from pixelpipe.batch import ID_PATTERN, load_batch, run_batch
from pixelpipe.check_raw import DEFAULT_VIEWS, KINDS, check_raw
from pixelpipe.contact_sheet import render_contact_sheet
from pixelpipe.errors import FundoNaoPlano, GradeNaoDetectada, PixelpipeError
from pixelpipe.grid import detect_grid
from pixelpipe.io_utils import load_rgb, read_json, setup_console, write_json
from pixelpipe.manifest import load_manifest, release_blockers, validate_manifest
from pixelpipe.palette import SYSTEM_TOKENS, Palette, build_palette, freeze_palette, load_palette, normalize_outline, save_palette
from pixelpipe.prompts import write_prompt_pack
from pixelpipe.recipes import RunContext
from pixelpipe.snap import snap_to_grid

PALETTES_DIR = Path(__file__).with_name("palettes")
OUT_REL = "godot/assets/sprites/pipeline"
SCENE_FAMILIES = {"floor", "piso", "quarto", "scene", "cena", "cenario", "cenário"}  # cenários: o fundo não é plano
SCENE_BG = ((27, 24, 33), (33, 32, 38))  # `background_void` e o carvão dos renders
SCENE_BG_TOL = 10.0  # distância RGB até o carvão para o pixel ser descartado
BASELINE_COLOR_LIMIT = 64


class UsageError(Exception):
    """Argumento ou arquivo de entrada inválido (saída 2)."""


def find_root(start: Path | None = None) -> Path | None:
    """Ancestral de `start` (padrão: este arquivo) que contém `godot/` e `tools/pixelpipe/`."""
    here = Path(start if start is not None else __file__).resolve()
    for parent in (here, *here.parents):
        if (parent / "godot").is_dir() and (parent / "tools" / "pixelpipe").is_dir():
            return parent
    return None


def _root(args) -> Path:
    root = Path(args.root) if getattr(args, "root", None) else find_root()
    if root is None:
        raise UsageError("não achei a raiz do repositório (pasta com godot/ e tools/pixelpipe/); use --root")
    return root


def _input_path(raw: str) -> Path:
    """O caminho como foi dado; se não existe daqui, tenta a partir da raiz do repositório."""
    path = Path(raw)
    if not path.exists():
        root = find_root()
        if root is not None and (root / path).exists():
            return root / path
    return path


def _positive_int(text: str) -> int:
    try:
        value = int(text)
    except ValueError:
        raise argparse.ArgumentTypeError(f"deve ser um inteiro >= 1; recebido {text!r}") from None
    if value < 1:
        raise argparse.ArgumentTypeError(f"deve ser um inteiro >= 1; recebido {text!r}")
    return value


def _first_line(text: str) -> str:
    return text.strip().splitlines()[0] if text.strip() else ""


# --- probe ----------------------------------------------------------------------------


def _hex(color) -> str:
    return "#{:02X}{:02X}{:02X}".format(*(int(c) for c in color))


def _probe_row(path: Path) -> dict:
    row = {"arquivo": path.as_posix(),"formato": "-", "tamanho": "-", "fundo": "-", "grade": "-", "bloco": "-", "z": "-", "avisos": "", "ok": True}
    try:
        rgb = load_rgb(path)
    except (ValueError, OSError) as err:
        row.update(grade="ERRO", avisos=_first_line(str(err)), ok=False)
        return row
    with Image.open(path) as img:
        row["formato"] = img.format or "-"
    height, width = rgb.shape[:2]
    row["tamanho"] = f"{width}x{height}"
    box = None
    try:
        bg = estimate_bg(rgb)
        row["fundo"] = f"{_hex(bg.color)} s={bg.sigma:.1f}"
        alpha = drop_edge_frame(keyout(rgb, bg).alpha)
        rows, cols = np.flatnonzero(alpha.any(axis=1)), np.flatnonzero(alpha.any(axis=0))
        if rows.size:
            box = (int(cols[0]), int(rows[0]), int(cols[-1]) + 1, int(rows[-1]) + 1)
    except FundoNaoPlano as err:
        row["fundo"] = f"NAO PLANO s={err.details.get('sigma', 0.0):.1f}"
    notes = []
    try:
        try:
            grid = detect_grid(rgb, source=path.name)
        except GradeNaoDetectada:
            if box is None:
                raise
            grid = detect_grid(rgb, classes=[], region=box, source=path.name)
        row.update(grade=grid.cls or f"livre ({grid.mode})", bloco=f"{grid.bx:.2f}x{grid.by:.2f}", z=f"{grid.z_x:.1f}/{grid.z_y:.1f}")
        notes += list(grid.warnings)
    except PixelpipeError as err:
        row.update(grade=f"ERRO {err.code}", ok=False)
        notes.append(_first_line(err.message))
    row["avisos"] = "; ".join(notes)
    return row


def cmd_probe(args) -> int:
    columns = ("arquivo", "formato", "tamanho", "fundo", "grade", "bloco", "z", "avisos")
    rows = [_probe_row(_input_path(raw)) for raw in args.images]
    widths = {c: max(len(c), *(len(r[c]) for r in rows)) for c in columns[:-1]}
    print("  ".join(c.ljust(widths[c]) for c in columns[:-1]) + "  avisos")
    for r in rows:
        print("  ".join(r[c].ljust(widths[c]) for c in columns[:-1]) + ("  " + r["avisos"] if r["avisos"] else ""))
    return 0 if all(r["ok"] for r in rows) else 1


# --- check-raw ------------------------------------------------------------------------


def cmd_check_raw(args) -> int:
    base = _input_path(args.base) if args.base else None
    result = check_raw(_input_path(args.image), kind=args.kind, views=args.views, base=base)
    print(result.message)
    return 0 if result.ok else 1


# --- run ------------------------------------------------------------------------------


def cmd_run(args) -> int:
    batch = load_batch(_input_path(args.batch))
    root = _root(args)
    name = batch["palette"]
    palettes_dir = Path(args.palettes_dir) if args.palettes_dir else PALETTES_DIR
    palette_path = palettes_dir / f"{name}.json"
    if Path(name).name != name or not palette_path.is_file():
        raise UsageError(
            f"paleta {name!r} não encontrada em {palettes_dir.as_posix()}/\n"
            f"→ gere com: python -m pixelpipe palette build --family NOME=caminho[,caminho...] --out pixelpipe/palettes/{name}.json"
        )
    corpus = os.environ.get("PIXELPIPE_CORPUS")
    ctx = RunContext(
        root=root,
        palette=load_palette(palette_path),
        out_dir=root / OUT_REL,
        work_dir=root / "art_work" / batch["batch"],
        corpus=Path(corpus) if corpus and Path(corpus).is_dir() else None,
    )
    report = run_batch(batch, ctx)
    for item_id, item in report.items.items():
        if item.status == "ok":
            print(f"OK {item_id}" + (f": {', '.join(item.files)}" if item.files else ""))
            for warning in item.warnings:
                print(f"  AVISO {warning}")
        else:
            message = item.message.split(": ", 1)[1] if item.message.startswith(f"{item.code}: ") else item.message
            print(f"ERRO {item.code}: {item_id}: " + message.replace("\n", "\n  "))
    code = 0 if report.ok else 1
    manifest_path = ctx.out_dir / "manifest.json"
    if manifest_path.is_file():
        manifest = load_manifest(manifest_path)
        problems = validate_manifest(manifest, ctx.out_dir)
        for problem in problems:
            print(f"ERRO {problem}")
        code = 1 if problems else code
        blockers = release_blockers(manifest)
        if blockers:
            print(f"INFO {len(blockers)} bloqueio(s) de release (placeholder/known_issues); veja: audit --manifest {manifest_path.as_posix()} --release")
    return code


# --- palette --------------------------------------------------------------------------


def _family_pixels(path: Path, scene: bool) -> np.ndarray:
    """Pixels de primeiro plano de uma imagem (um por bloco), contorno normalizado.

    Personagens e adereços: keyout pela borda. Cenários (`floor`, `quarto`...): o fundo não é plano,
    então vale a imagem inteira menos os blocos quase carvão (`SCENE_BG`, distância RGB <= 10).
    """
    rgb = load_rgb(path)
    grid = detect_grid(rgb, source=path.name)
    snapped = snap_to_grid(rgb, grid)
    if scene:
        dist = np.min([np.linalg.norm(snapped.astype(np.float64) - np.array(c), axis=-1) for c in SCENE_BG], axis=0)
        keep = dist > SCENE_BG_TOL
    else:
        try:
            bg = estimate_bg(rgb)
        except FundoNaoPlano as err:
            raise FundoNaoPlano(
                f"{path.name}: {err.message}", hint="se a imagem é um cenário, dê à família o nome floor/quarto/scene para usar a imagem inteira"
            ) from err
        keep = keyout(snapped, bg, grid=grid).alpha
    return normalize_outline(snapped[keep])


def _parse_families(specs: list[str]) -> dict[str, list[Path]]:
    families: dict[str, list[Path]] = {}
    for spec in specs:
        name, sep, paths = spec.partition("=")
        name = name.strip()
        files = [p.strip() for p in paths.split(",") if p.strip()]
        if not sep or not name or not files:
            raise UsageError(f"--family deve ser NOME=caminho[,caminho...]; recebido {spec!r}")
        families.setdefault(name, []).extend(_input_path(p) for p in files)
    return families


def cmd_palette_build(args) -> int:
    families = _parse_families(args.family)
    out = Path(args.out)
    if out.is_file() and load_palette(out).status == "frozen":
        raise UsageError(f"{out} já é uma paleta frozen e não é sobrescrita; para mudar as cores, grave uma paleta nova com outro nome (ex.: blindtuner_v2.json)")
    pixels: dict[str, list[np.ndarray]] = {}
    for name, paths in families.items():
        scene = name.lower() in SCENE_FAMILIES
        for path in paths:
            try:
                pixels.setdefault(name, []).append(_family_pixels(path, scene))
            except PixelpipeError as err:
                print(f"ERRO {err.code}: {path}: {err.message}" + (f"\n→ {err.hint}" if err.hint else ""))
                return 1
            except (ValueError, OSError) as err:
                raise UsageError(f"{path}: {err}") from err
    palette = build_palette(pixels, n=args.n, seed=0)
    save_palette(palette, args.out)
    print(f"{args.out}: paleta {palette.name} v{palette.version} ({palette.status}), {len(palette.colors)} cores, sha256 {palette.sha256()[:12]}")
    for name, count in palette.derivation.get("family_pixels", {}).items():
        print(f"  família {name}: {count} pixels")
    if "note" in palette.derivation:
        print(f"AVISO {palette.derivation['note']}")
    return 0


def cmd_palette_freeze(args) -> int:
    path = _input_path(args.palette)
    palette = load_palette(path)
    if palette.status == "frozen":
        print(f"{path}: já está frozen (sha256 {palette.sha256()[:12]})")
        return 0
    frozen = freeze_palette(palette)
    save_palette(frozen, path)
    print(f"{path}: {palette.status} -> frozen (sha256 {frozen.sha256()[:12]}; mudança depois disso = nova paleta v2)")
    return 0


# --- audit ----------------------------------------------------------------------------


def _pngs_under(directory: Path, excludes: list[str] = ()) -> list[Path]:
    needles = [e.lower() for e in excludes]
    found = []
    for path in sorted(directory.rglob("*.png")):
        rel = path.relative_to(directory).as_posix().lower()
        if not any(n in rel for n in needles):
            found.append(path)
    return found


def _cmd_make_baseline(args) -> int:
    directory = _input_path(args.make_baseline)
    if not directory.is_dir():
        raise UsageError(f"--make-baseline: {directory} não é uma pasta")
    if not args.out:
        raise UsageError("--make-baseline exige --out <json>")
    paths = _pngs_under(directory, args.exclude)
    baseline = make_baseline(paths, directory)
    write_json(Path(args.out), baseline)
    files = baseline["files"].values()
    print(
        f"{args.out}: {len(paths)} arquivos; {sum(f['semi_alpha'] > 0 for f in files)} com alfa parcial; "
        f"{sum(f['colors'] > BASELINE_COLOR_LIMIT for f in files)} com mais de {BASELINE_COLOR_LIMIT} cores; "
        f"{sum(bool(f['has_outline']) for f in files)} com o contorno #1A120C"
    )
    return 0


def cmd_audit(args) -> int:
    if args.make_baseline:
        return _cmd_make_baseline(args)
    manifest_path = _input_path(args.manifest) if args.manifest else None
    manifest = load_manifest(manifest_path) if manifest_path else None
    if args.release and manifest is None:
        raise UsageError("--release exige --manifest <json>")
    paths: list[Path] = []
    for raw in args.paths:
        path = _input_path(raw)
        if path.is_dir():
            paths += _pngs_under(path, args.exclude)
        elif path.is_file():
            paths.append(path)
        else:
            raise UsageError(f"caminho não encontrado: {raw}")
    if not paths and manifest is not None:  # sem caminhos: audita o que o manifest declara
        paths = [manifest_path.parent / a["output"]["path"] for _, a in sorted(manifest.get("assets", {}).items()) if (a.get("output") or {}).get("path")]
    if not paths:
        raise UsageError("nada para auditar: passe PNGs/pastas ou --manifest")
    palette = load_palette(_input_path(args.palette)) if args.palette else None
    baseline = read_json(_input_path(args.baseline)) if args.baseline else None
    report = audit_paths(paths, palette=palette, manifest=manifest, baseline=baseline, release=args.release)
    for f in report.findings:
        print(f"{f.severity.upper()} {f.code} {f.path}: {f.message}")
    for regression in report.regressions:
        print(f"REGRESSAO {regression}")
    errors = sum(f.severity == "error" for f in report.findings)
    print(f"{len(paths)} arquivo(s); {len(report.findings)} achado(s), {errors} erro(s), {len(report.regressions)} regressão(ões): {'OK' if report.ok else 'REPROVADO'}")
    return 0 if report.ok else 1


# --- contact-sheet, prompts, manifest ---------------------------------------------------


def _palette_of_manifest(manifest: dict) -> Palette:
    info = manifest.get("palette") or {}
    colors = tuple(info.get("colors") or ())
    if len(colors) < len(SYSTEM_TOKENS):
        raise UsageError("o manifest não traz palette.colors (rode o `run` de novo para gravá-lo)")
    return Palette(
        name=info.get("name", "?"),
        version=int(info.get("version", 1)),
        status=info.get("status", "draft"),
        system=dict(zip(SYSTEM_TOKENS, colors)),
        colors=colors,
        derivation={},
    )


def cmd_contact_sheet(args) -> int:
    manifest_path = _input_path(args.manifest)
    manifest = load_manifest(manifest_path)
    out = render_contact_sheet(manifest, manifest_path.parent, Path(args.out), palette=_palette_of_manifest(manifest))
    print(f"{out}: {len(manifest.get('assets', {}))} asset(s)")
    return 0


def cmd_prompts(args) -> int:
    data = read_json(_input_path(args.requests))
    if not isinstance(data, dict) or "requests" not in data:
        raise UsageError(f"{args.requests}: esperado um objeto com a chave 'requests' (arquivo de pedidos ou batch spec completo)")
    if args.out:
        out = Path(args.out)
    else:
        name = data.get("batch", "lote")
        if not isinstance(name, str) or not ID_PATTERN.fullmatch(name):  # vira art_in/<lote>/prompts: um só componente de caminho
            raise UsageError(f"campo 'batch' deve ser texto com letras, dígitos, '_' ou '-' (vira nome de pasta); recebido {name!r}")
        out = _root(args) / "art_in" / name / "prompts"
    for path in write_prompt_pack(data, out):
        print(path.as_posix())
    return 0


def cmd_manifest_check(args) -> int:
    path = _input_path(args.manifest)
    manifest = load_manifest(path)
    problems = validate_manifest(manifest, path.parent)
    for problem in problems:
        print(f"ERRO {problem}")
    blockers = release_blockers(manifest)
    for blocker in blockers:
        print(f"INFO release: {blocker}")
    count = len(manifest.get("assets", {}))
    print(f"{path}: {count} asset(s); {len(problems)} problema(s); {len(blockers)} bloqueio(s) de release")
    return 1 if problems else 0


# --- parser ---------------------------------------------------------------------------


def _parser() -> argparse.ArgumentParser:
    parser = argparse.ArgumentParser(
        prog="python -m pixelpipe",
        description="Transforma imagens de pixel art geradas por IA em assets de jogo. Rode de tools/pixelpipe.",
        epilog="Saída: 0 ok; 1 erro de item, gate ou auditoria; 2 uso incorreto.",
    )
    sub = parser.add_subparsers(dest="command", metavar="<subcomando>", required=True)

    p = sub.add_parser("probe", help="relatório de formato, fundo e grade de cada imagem")
    p.add_argument("images", nargs="+", metavar="imagem")
    p.set_defaults(func=cmd_probe)

    p = sub.add_parser("check-raw", help="valida uma imagem recém-gerada: responde OK ou REGENERAR: <motivo e instrução>")
    p.add_argument("image", metavar="imagem")
    p.add_argument("--kind", choices=KINDS, default="character", help="tipo da imagem: character (folha de vistas, padrão), floor (cenário), prop (adereço) bust (retrato das falas) ou scene (ilustração cheia de cena animada); só prop, bust e scene aceitam grade fora das classes")
    p.add_argument("--base", metavar="imagem", help="com --kind scene: o quadro 9:16 aprovado, quando a imagem é a versão alargada dele")
    p.add_argument("--views", type=_positive_int, default=DEFAULT_VIEWS, help="com --kind character: figuras esperadas na folha (padrão 4)")
    p.set_defaults(func=cmd_check_raw)

    p = sub.add_parser("run", help="executa um batch spec e grava os PNGs e o manifest em godot/assets/sprites/pipeline")
    p.add_argument("batch", metavar="batch.json")
    p.add_argument("--root", help="raiz do repositório (padrão: achada a partir do próprio pixelpipe)")
    p.add_argument("--palettes-dir", help="pasta das paletas (padrão: pixelpipe/palettes)")
    p.set_defaults(func=cmd_run)

    p = sub.add_parser("palette", help="constrói ou congela a paleta")
    psub = p.add_subparsers(dest="palette_command", metavar="<ação>", required=True)
    b = psub.add_parser("build", help="deriva a paleta (draft) de famílias de imagens aprovadas")
    b.add_argument("--family", action="append", required=True, metavar="NOME=caminho[,caminho...]", help="família de imagens; repita para várias (peso igual por família)")
    b.add_argument("--n", type=int, default=80, help="tamanho da paleta (padrão 80, o da blindtuner_v1)")
    b.add_argument("--out", required=True, metavar="paleta.json")
    b.set_defaults(func=cmd_palette_build)
    f = psub.add_parser("freeze", help="marca a paleta como frozen (mesmas cores)")
    f.add_argument("palette", metavar="paleta.json")
    f.set_defaults(func=cmd_palette_freeze)

    p = sub.add_parser("audit", help="audita PNGs (alfa, halo, paleta, contorno, ...); gate de release e baseline")
    p.add_argument("paths", nargs="*", metavar="caminho", help="PNGs ou pastas (sem caminhos: os assets do --manifest)")
    p.add_argument("--palette", metavar="paleta.json")
    p.add_argument("--manifest", metavar="manifest.json")
    p.add_argument("--baseline", metavar="baseline.json", help="só reprova regressão ou arquivo novo")
    p.add_argument("--make-baseline", metavar="PASTA", help="grava o retrato dos PNGs de PASTA em --out")
    p.add_argument("--exclude", action="append", default=[], metavar="TRECHO", help="ignora, ao varrer pastas, os caminhos que contenham TRECHO (repetível; vale também com --make-baseline)")
    p.add_argument("--out", metavar="baseline.json", help="com --make-baseline: arquivo de saída")
    p.add_argument("--release", action="store_true", help="gate de release: reprova placeholder e known_issues sem waiver")
    p.set_defaults(func=cmd_audit)

    p = sub.add_parser("contact-sheet", help="PNG de revisão do manifest (paleta, assets, maquete isométrica)")
    p.add_argument("manifest", metavar="manifest.json")
    p.add_argument("--out", required=True, metavar="folha.png")
    p.set_defaults(func=cmd_contact_sheet)

    p = sub.add_parser("prompts", help="gera o pacote de prompts (requests.json + um .md por pedido)")
    p.add_argument("requests", metavar="requests.json", help="arquivo de pedidos ou batch spec com a chave 'requests'")
    p.add_argument("--out", metavar="PASTA", help="padrão: <raiz>/art_in/<lote>/prompts")
    p.add_argument("--root", help="raiz do repositório")
    p.set_defaults(func=cmd_prompts)

    p = sub.add_parser("manifest", help="ferramentas do manifest")
    msub = p.add_subparsers(dest="manifest_command", metavar="<ação>", required=True)
    c = msub.add_parser("check", help="confere o manifest contra os PNGs no disco")
    c.add_argument("manifest", metavar="manifest.json")
    c.set_defaults(func=cmd_manifest_check)
    return parser


def main(argv: list[str] | None = None) -> int:
    setup_console()
    parser = _parser()
    try:
        args = parser.parse_args(argv)
    except SystemExit as exit_:  # --help (0) e erro de uso do argparse (2)
        return exit_.code if isinstance(exit_.code, int) else (0 if exit_.code is None else 2)
    try:
        return args.func(args)
    except UsageError as err:
        print(f"ERRO: {err}", file=sys.stderr)
        return 2
    except PixelpipeError as err:
        print(f"ERRO {err}", file=sys.stderr)
        return 1
    except (OSError, ValueError) as err:  # arquivo ausente, JSON ilegível, batch spec inválido
        print(f"ERRO: {err}", file=sys.stderr)
        return 2
