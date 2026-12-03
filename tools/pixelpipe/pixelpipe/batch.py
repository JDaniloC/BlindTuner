"""Execução em lote: valida o batch spec, roda cada receita isolando os erros por item e salva o manifest.

O manifest só é gravado no fim, depois que cada receita validou o caminho de saída com `safe_output_path`
e cada entrada passou de novo pela mesma checagem: nada fora de `out_dir` é escrito.
"""

import re
from dataclasses import asdict, dataclass, field
from pathlib import Path

from pixelpipe.errors import CaminhoProibido, PixelpipeError
from pixelpipe.io_utils import read_json
from pixelpipe.manifest import load_manifest, merge_entry, new_manifest, output_key, safe_output_path, save_manifest
from pixelpipe.recipes import RECIPES, RunContext
from pixelpipe.recipes.common import GRID_FALLBACKS

ID_PATTERN = re.compile(r"[A-Za-z0-9][A-Za-z0-9_-]*")  # o id vira nome de arquivo


@dataclass(frozen=True)
class ItemReport:
    status: str  # "ok" | "error"
    code: str | None
    message: str
    warnings: list[str] = field(default_factory=list)
    files: list[str] = field(default_factory=list)  # relativos a `out_dir`


@dataclass(frozen=True)
class BatchReport:
    items: dict[str, ItemReport]

    @property
    def ok(self) -> bool:
        return all(r.status == "ok" for r in self.items.values())

    def to_json(self) -> dict:
        return {"ok": self.ok, "items": {item_id: asdict(r) for item_id, r in self.items.items()}}


def _problems(data) -> list[str]:
    if not isinstance(data, dict):
        return ["a raiz do batch spec deve ser um objeto JSON"]
    problems = []
    for key in ("batch", "palette"):
        if not isinstance(data.get(key), str) or not data[key].strip():
            problems.append(f"campo {key!r} ausente ou vazio (texto)")
    name = data.get("batch")
    if isinstance(name, str) and name.strip() and not ID_PATTERN.fullmatch(name):  # vira art_work/<lote> e art_in/<lote>: um só componente de caminho
        problems.append(f"campo 'batch' deve ser texto com letras, dígitos, '_' ou '-' (vira nome de pasta); recebido {name!r}")
    items = data.get("items")
    if not isinstance(items, list) or not items:
        problems.append("campo 'items' deve ser uma lista com pelo menos um item")
        return problems
    seen: set[str] = set()
    for n, item in enumerate(items, start=1):
        if not isinstance(item, dict):
            problems.append(f"item {n}: deve ser um objeto")
            continue
        item_id = item.get("id")
        where = f"item {item_id!r}" if isinstance(item_id, str) and item_id else f"item {n}"
        if not isinstance(item_id, str) or not ID_PATTERN.fullmatch(item_id):
            problems.append(f"{where}: 'id' deve ser texto com letras, dígitos, '_' ou '-' (vira nome de arquivo); recebido {item_id!r}")
        elif item_id in seen:
            problems.append(f"{where}: id duplicado")
        else:
            seen.add(item_id)
        recipe = item.get("recipe")
        if not isinstance(recipe, str) or recipe not in RECIPES:
            problems.append(f"{where}: receita {item.get('recipe')!r} desconhecida; receitas: {', '.join(sorted(RECIPES))}")
        if item.get("grid_fallback", "none") not in GRID_FALLBACKS:
            problems.append(f"{where}: grid_fallback {item.get('grid_fallback')!r} inválido; use um de {', '.join(GRID_FALLBACKS)}")
    return problems


def load_batch(path: Path) -> dict:
    """Lê e valida um batch spec (`batch`, `palette`, `items`); `ValueError` lista todos os problemas."""
    path = Path(path)
    try:
        data = read_json(path)
    except ValueError as err:  # JSON inválido
        raise ValueError(f"{path.name}: JSON inválido: {err}") from err
    problems = _problems(data)
    if problems:
        raise ValueError(f"{path.name}: batch spec inválido:\n- " + "\n- ".join(problems))
    return data


def _error_code(err: Exception) -> str:
    if isinstance(err, PixelpipeError):
        return err.code
    if isinstance(err, FileNotFoundError):
        return "ARQUIVO_AUSENTE"
    return "ITEM_INVALIDO"


def _claimed(ctx: RunContext, rel, claimed: set[str]) -> bool:
    """True se `rel` (em qualquer grafia equivalente: `./x`, `a/../x`, barra invertida) já é saída de outro item do lote."""
    key = output_key(ctx.out_dir, rel)
    return key is not None and key in claimed


def _run_item(item: dict, ctx: RunContext, manifest: dict, claimed: set[str]) -> ItemReport:
    declared = item.get("output")
    if _claimed(ctx, declared, claimed):  # antes de a receita sobrescrever o arquivo do outro
        raise CaminhoProibido(f"{declared!r} já é saída de outro item deste lote", hint="cada item precisa de um caminho de saída próprio")
    result = RECIPES[item["recipe"]](item, ctx)
    for entry_id, entry in result.entries.items():
        rel = (entry.get("output") or {}).get("path", "")
        safe_output_path(ctx.out_dir, rel, {"assets": {entry_id: entry}}, asset_id=entry_id)  # a mesma checagem das receitas, agora sobre a entrada
        if _claimed(ctx, rel, claimed):
            raise CaminhoProibido(f"{rel!r} já é saída de outro item deste lote", hint="cada item precisa de um caminho de saída próprio")
    for entry_id, entry in result.entries.items():
        merge_entry(manifest, entry_id, entry)
        claimed.add(output_key(ctx.out_dir, entry["output"]["path"]))
    files = [Path(f).resolve().relative_to(Path(ctx.out_dir).resolve()).as_posix() for f in result.files]
    return ItemReport("ok", None, "ok", [f"{w.code}: {w.message}" for w in result.warnings], files)


def run_batch(batch: dict, ctx: RunContext) -> BatchReport:
    """Roda todos os itens de `batch`; o erro de um item vira `ItemReport(status="error")` e não derruba os demais.

    Parte do `manifest.json` de `ctx.out_dir` (ou de `new_manifest(ctx.palette)`), junta as entradas dos itens
    que deram certo com `merge_entry` e grava o manifest uma vez, no fim, se algum item entrou.
    """
    manifest_path = Path(ctx.out_dir) / "manifest.json"
    manifest = load_manifest(manifest_path) if manifest_path.is_file() else new_manifest(ctx.palette)
    reports: dict[str, ItemReport] = {}
    claimed: set[str] = set()
    changed = False
    for item in batch["items"]:
        item_id = item["id"]
        try:
            reports[item_id] = _run_item(item, ctx, manifest, claimed)
            changed = True
        except Exception as err:  # noqa: BLE001 - o relatório é por item; nada daqui pode derrubar o lote
            hint = f"\n→ {err.hint}" if isinstance(err, PixelpipeError) and err.hint else ""
            message = str(err) if isinstance(err, PixelpipeError) else f"{type(err).__name__}: {err}{hint}"
            reports[item_id] = ItemReport("error", _error_code(err), message)
    if changed:
        manifest["palette"] = new_manifest(ctx.palette)["palette"]  # paleta recém-congelada ou trocada: o bloco de topo acompanha a deste run
        save_manifest(manifest, manifest_path)
    return BatchReport(reports)
