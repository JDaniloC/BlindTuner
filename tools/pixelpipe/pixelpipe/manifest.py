"""Manifest versionado dos assets gerados, gate de release e caminhos de saída seguros.

O manifest embute as cores da paleta (o teste do Godot as lê daqui, sem depender do pacote).
`root` nas funções de caminho é a pasta `pipeline/`: todo `output.path` é relativo a ela.
"""

import copy
import os
from pathlib import Path

from PIL import Image

from pixelpipe.errors import CaminhoProibido
from pixelpipe.io_utils import read_json, sha256_file, write_json
from pixelpipe.palette import Palette

VERSION = 1


def new_manifest(p: Palette) -> dict:
    return {
        "version": VERSION,
        "palette": {
            "name": p.name,
            "version": p.version,
            "sha256": p.sha256(),
            "status": p.status,
            "colors": list(p.colors),
        },
        "assets": {},
    }


def load_manifest(path) -> dict:
    return read_json(Path(path))


def save_manifest(m: dict, path) -> None:
    write_json(Path(path), m)


def _output_sha(entry: dict | None) -> str | None:
    return ((entry or {}).get("output") or {}).get("sha256")


def _keep_signed(new: dict, old: dict) -> None:
    """Passa para `new` o `waiver` válido de `old` e os `known_issues` que ele cobria (o dono assinou essa imagem)."""
    if _waived(old.get("waiver")) and not _waived(new.get("waiver")):
        new["waiver"] = copy.deepcopy(old["waiver"])
        new["known_issues"] = list(dict.fromkeys([*old.get("known_issues", []), *new.get("known_issues", [])]))


def merge_entry(m: dict, asset_id: str, entry: dict) -> None:
    """Grava `entry` em `m["assets"][asset_id]`, sem perder aprovação do dono por engano.

    Asset já `approved` com o mesmo `output.sha256` fica intocado (reexecutar não muda nada).
    Qualquer outro asset com o mesmo `output.sha256` recebe a entrada nova (o status vem da
    receita) mas conserva os `waiver`s do dono, no asset e nas linhas (por `dir`), com os
    `known_issues` que eles cobriam. Se o PNG mudou, a nova entrada volta a `candidate` e os
    `waiver`s são descartados: a aprovação era de outra imagem.
    """
    old = m["assets"].get(asset_id)
    if old is not None:
        same_png = _output_sha(old) == _output_sha(entry)
        if old.get("status") == "approved":
            if same_png:
                return
            entry = copy.deepcopy(entry)
            if entry.get("status") == "approved":  # nunca apaga um `placeholder` novo
                entry["status"] = "candidate"
            entry["waiver"] = None
            for row in entry.get("rows") or []:
                row["waiver"] = None
        elif same_png and _output_sha(old) is not None:
            entry = copy.deepcopy(entry)
            _keep_signed(entry, old)
            old_rows = {r.get("dir"): r for r in old.get("rows") or []}
            for row in entry.get("rows") or []:
                if row.get("dir") in old_rows:
                    _keep_signed(row, old_rows[row["dir"]])
    m["assets"][asset_id] = entry


def _waived(waiver) -> bool:
    return isinstance(waiver, dict) and bool(str(waiver.get("text", "")).strip()) and bool(str(waiver.get("date", "")).strip())


def release_blockers(m: dict) -> list[str]:
    """Motivos pelos quais o lote não pode ser liberado; vazio = liberado.

    Reprovam asset ou linha `placeholder` e `known_issues` não vazio, salvo `waiver` (texto +
    data) escrito pelo dono no próprio asset ou na linha. Um waiver de asset cobre as linhas.
    """
    blockers: list[str] = []
    for asset_id in sorted(m.get("assets", {})):
        entry = m["assets"][asset_id]
        asset_waived = _waived(entry.get("waiver"))
        if not asset_waived:
            if entry.get("status") == "placeholder":
                blockers.append(f"{asset_id}: status placeholder")
            if entry.get("known_issues"):
                blockers.append(f"{asset_id}: known_issues: {'; '.join(entry['known_issues'])}")
        for row in entry.get("rows") or []:
            if asset_waived or _waived(row.get("waiver")):
                continue
            where = f"{asset_id}[{row.get('dir')}]"
            if row.get("status") == "placeholder":
                blockers.append(f"{where}: status placeholder")
            if row.get("known_issues"):
                blockers.append(f"{where}: known_issues: {'; '.join(row['known_issues'])}")
    return blockers


def _inside(root: Path, rel: str) -> Path | None:
    """`root/rel` resolvido, ou None se `rel` é vazio, absoluto, com unidade ou escapa de `root`."""
    if not rel or rel.startswith(("/", "\\")) or Path(rel).is_absolute() or Path(rel).drive:
        return None
    base = Path(root).resolve()
    target = (base / rel).resolve()
    try:
        target.relative_to(base)
    except ValueError:
        return None
    return None if target == base else target


def output_key(root: Path, rel: str) -> str | None:
    """Chave canônica de um caminho de saída (`./x`, `a/../x` e `x` coincidem, com `/` ou barra invertida; sem caixa no Windows); None se inseguro."""
    target = _inside(root, rel.replace("\\", "/")) if isinstance(rel, str) else None
    return None if target is None else os.path.normcase(str(target))


def safe_output_path(root: Path, rel: str, m: dict, asset_id: str | None = None) -> Path:
    """Caminho de saída validado, sem criar nada. Chamar ANTES de qualquer escrita.

    `CaminhoProibido` se `rel` escapa de `root` (`..`, absoluto), se já existe um arquivo ali que não está
    listado no manifest (nunca sobrescrever o que não é nosso) ou, com `asset_id`, se o manifest lista o
    caminho para OUTRO asset (o mesmo id pode refazer a própria saída).
    """
    target = _inside(root, rel)
    if target is None:
        raise CaminhoProibido(
            f"caminho de saída fora de {Path(root).name}/: {rel!r}",
            hint="use um caminho relativo dentro da pasta de saída do pipeline",
        )
    key = output_key(root, rel)
    owners = sorted(aid for aid, e in m.get("assets", {}).items() if (path := (e.get("output") or {}).get("path")) and output_key(root, path) == key)
    if asset_id is not None and owners and asset_id not in owners:
        raise CaminhoProibido(
            f"{rel!r} é a saída de {', '.join(owners)} no manifest, não de {asset_id!r}",
            hint="cada asset tem o próprio caminho de saída; dê outro `output` ao item ou remova o asset antigo do manifest de propósito",
        )
    if (target.exists() or target.is_symlink()) and not owners:
        raise CaminhoProibido(
            f"{rel!r} já existe e não pertence ao manifest",
            hint="o pipeline não sobrescreve arquivos que não gerou; mude o caminho ou apague o arquivo",
        )
    return target


def validate_manifest(m: dict, root: Path) -> list[str]:
    """Confere o manifest contra o disco; cada problema começa com `ESCOPO_DO_MANIFEST:`."""
    problems: list[str] = []
    for asset_id in sorted(m.get("assets", {})):
        out = m["assets"][asset_id].get("output") or {}
        rel = out.get("path", "")
        target = _inside(root, rel)
        if target is None:
            problems.append(f"ESCOPO_DO_MANIFEST: {asset_id}: caminho fora da pasta de saída: {rel!r}")
            continue
        if not target.is_file():
            problems.append(f"ESCOPO_DO_MANIFEST: {asset_id}: arquivo ausente: {rel}")
            continue
        with Image.open(target) as img:
            size = img.size
        if (out.get("w"), out.get("h")) != size:
            problems.append(
                f"ESCOPO_DO_MANIFEST: {asset_id}: tamanho {size[0]}x{size[1]} no disco, "
                f"{out.get('w')}x{out.get('h')} no manifest ({rel})"
            )
        if out.get("sha256") and sha256_file(target) != out["sha256"]:
            problems.append(f"ESCOPO_DO_MANIFEST: {asset_id}: sha256 do disco difere do manifest ({rel})")
    return problems
