"""Pacote de prompts: a partir dos `requests` de um lote, o que o agente visual precisa para gerar cada imagem.

`build_requests` valida e normaliza os pedidos (`requests.json`); `write_prompt_pack` grava esse JSON e um
`.md` por pedido, com as instruções em português para o agente e o prompt em inglês (os geradores de imagem
respondem melhor em inglês). As cláusulas obrigatórias vêm do contrato de geração (spec §10): 2K explícito,
fundo magenta chapado, pixels em bloco uniforme, contorno de 1 bloco, um sujeito centrado com margem >= 15%,
sem sombra/chão/texto/UI, luz neutra e, para adereços, isométrico 2:1 verdadeiro (não 30°).
"""

import re
from pathlib import Path

from pixelpipe.io_utils import write_json, write_text

ID_PATTERN = re.compile(r"[A-Za-z0-9][A-Za-z0-9_-]*")  # o id vira nome de arquivo
KINDS = ("prop", "character_view")
ASPECTS = ("1:1", "4:3", "3:4", "16:9", "9:16")
DEFAULT_ASPECT = {"prop": "1:1", "character_view": "16:9"}  # vista de personagem: mesma grade da folha (2752x1536)
SIZE = "2K"
KEY_COLOR = "#FF00FF"
OUTLINE_HEX = "#1A120C"
OUTPUT_EXT = "png"

ISO_CLAUSE = "true 2:1 isometric (26.57°), NOT 30° isometric"
DEFAULT_PROP_VIEW = "isometric three-quarter view with the front corner toward the camera"
BRIM_CLAUSE = "cap brim on the right edge of the silhouette"
ALIGN_CLAUSE = "cap top and soles aligned with the other views"

CHARACTER_VIEWS = {
    "s": "front view (facing the camera)",
    "se": "three-quarter front view, turned to the viewer's left-down diagonal",
    "e": "side view (profile)",
    "ne": (
        "three-quarter back view: head seen from behind and turned up-right, white hair at the nape and the right ear visible; "
        f"{BRIM_CLAUSE} (2-4 blocks wide); center seam and vent of the coat visible; "
        "right hand holding the cane on the viewer's right side, cane tip on the ground at the front-right"
    ),
    "n": (
        "back view (facing directly away from the camera): head seen from behind with white hair at the nape; "
        f"the directional cap brim must still show, {BRIM_CLAUSE} (2-4 blocks wide); center seam and vent of the coat visible; "
        "cane held in the right hand, tip on the ground"
    ),
}


def _text(request: dict, key: str, where: str) -> str:
    value = request.get(key)
    if not isinstance(value, str) or not value.strip():
        raise ValueError(f"{where}: campo {key!r} ausente ou vazio (texto)")
    return value.strip()


def build_requests(batch: dict) -> list[dict]:
    """Pedidos normalizados de `batch["requests"]` (cada um com `size`, `key_color` e `output`); `ValueError` lista os problemas."""
    name = batch.get("batch") if isinstance(batch, dict) else None
    problems: list[str] = []
    if not isinstance(name, str) or not name.strip():
        problems.append("campo 'batch' ausente ou vazio (texto)")
    items = batch.get("requests") if isinstance(batch, dict) else None
    if not isinstance(items, list) or not items:
        problems.append("campo 'requests' deve ser uma lista com pelo menos um pedido")
    if problems:
        raise ValueError("pedidos inválidos:\n- " + "\n- ".join(problems))

    requests: list[dict] = []
    seen: set[str] = set()
    for n, item in enumerate(items, start=1):
        if not isinstance(item, dict):
            problems.append(f"pedido {n}: deve ser um objeto")
            continue
        req_id = item.get("id")
        where = f"pedido {req_id!r}" if isinstance(req_id, str) and req_id else f"pedido {n}"
        try:
            if not isinstance(req_id, str) or not ID_PATTERN.fullmatch(req_id):
                raise ValueError(f"{where}: 'id' deve ser texto com letras, dígitos, '_' ou '-' (vira nome de arquivo); recebido {req_id!r}")
            if req_id in seen:
                raise ValueError(f"{where}: id duplicado")
            seen.add(req_id)
            kind = item.get("kind")
            if kind not in KINDS:
                raise ValueError(f"{where}: 'kind' {kind!r} inválido; use um de {', '.join(KINDS)}")
            subject = _text(item, "subject", where)
            view = item.get("view")
            if view is None:
                view = DEFAULT_PROP_VIEW if kind == "prop" else ""
            if not isinstance(view, str) or (kind == "character_view" and not view.strip()):
                raise ValueError(f"{where}: 'view' deve ser texto" + ("; para character_view use " + ", ".join(CHARACTER_VIEWS) if kind == "character_view" else ""))
            aspect = item.get("aspect", DEFAULT_ASPECT[kind])
            if aspect not in ASPECTS:
                raise ValueError(f"{where}: 'aspect' {aspect!r} inválido; use um de {', '.join(ASPECTS)}")
            refs = item.get("refs", [])
            if not isinstance(refs, list) or not all(isinstance(r, str) and r.strip() for r in refs):
                raise ValueError(f"{where}: 'refs' deve ser uma lista de caminhos (texto)")
        except ValueError as err:
            problems.append(str(err))
            continue
        requests.append(
            {
                "id": req_id,
                "kind": kind,
                "subject": subject,
                "view": view.strip(),
                "aspect": aspect,
                "size": SIZE,
                "key_color": KEY_COLOR,
                "refs": [r.strip() for r in refs],
                "output": f"art_in/{name.strip()}/raw/{req_id}.{OUTPUT_EXT}",
            }
        )
    if problems:
        raise ValueError("pedidos inválidos:\n- " + "\n- ".join(problems))
    return requests


def build_prompt(request: dict) -> str:
    """Prompt em inglês de um pedido já normalizado (`build_requests`)."""
    kind, view = request["kind"], request["view"]
    lines = []
    if kind == "prop":
        lines.append(f"A single {request['subject']}, as pixel art, {view}.")
        lines.append(f"Perspective: {ISO_CLAUSE}. Top edges run at a 2:1 pixel ratio (2 px across for every 1 px up or down).")
    else:
        view_text = CHARACTER_VIEWS.get(view.lower(), view)
        lines.append(f"A single pixel art character: {request['subject']}. Draw only this view: {view_text}.")
        lines.append(
            "Same character, same clothes and same proportions as the attached turnaround sheet; no new colors. "
            "Use the same grid as the attached sheet (pixel blocks of about 11.5 px at 2752x1536) and keep "
            f"the {ALIGN_CLAUSE} (same height for the top of the cap, same ground line for the soles)."
        )
    lines += [
        f"Output: one image at {request['size']} resolution (2K, capital K), aspect ratio {request['aspect']}; PNG if the generator offers it.",
        f"Background: one flat, uniform magenta {request['key_color']} fill from edge to edge: no gradient, no vignette, no texture, no noise.",
        "Pixel style: true pixel art made of uniform square pixel blocks of one single size over the whole image; "
        "no antialiasing, no gradients, no blur, no mixed pixel sizes. Stepped (banded) shading only.",
        f"Outline: a clean 1-block near-black outline ({OUTLINE_HEX}) around the whole subject.",
        "Composition: a single subject, centered, with a margin of at least 15% of the image on every side; nothing cropped.",
        "Do not include: no shadow (neither cast nor contact), no floor or ground plane, no text, no UI, no watermark, no extra objects.",
        "Lighting: neutral and uniform, flat soft light; no dramatic light, no rim light, no color cast.",
        "Reference: use the attached reference image(s) for style, palette, outline weight and pixel block size.",
    ]
    return "\n".join(lines)


def build_markdown(request: dict, batch_name: str) -> str:
    """`.md` de um pedido: instruções em português para o agente + o prompt em inglês."""
    out = request["output"]
    refs = request["refs"]
    ref_lines = "\n".join(f"   - `{r}`" for r in refs) if refs else "   - (nenhuma listada: anexe a imagem de estilo aprovada e a folha do personagem, se houver)"
    # o padrão do check-raw é --kind character --views 4; cada pedido gerado é de UMA imagem
    flags = "--kind prop" if request["kind"] == "prop" else "--views 1"
    check = f"python -m pixelpipe check-raw {flags} ../../{out}"
    return "\n".join(
        [
            f"# Pedido `{request['id']}` ({request['kind']})",
            "",
            f"- **Lote:** `{batch_name}`",
            f"- **Sujeito:** {request['subject']}",
            f"- **Vista:** {request['view']}",
            f"- **Proporção:** {request['aspect']} | **Resolução:** {request['size']} | **Cor-chave do fundo:** `{request['key_color']}`",
            f"- **Arquivo de saída:** `{out}` (use a extensão real do arquivo: png, jpg ou jpeg)",
            "",
            "## O que fazer",
            "",
            "1. Anexe ao gerador de imagem as referências:",
            ref_lines,
            "2. Gere UMA imagem com o prompt em inglês abaixo (resolução 2K, K maiúsculo; PNG se o gerador oferecer).",
            f"3. Copie o arquivo gerado de `~/.gemini/antigravity/brain/<conversa>/` para `{out}`. Nunca grave em `godot/assets/sprites`.",
            f"4. Valide, a partir de `tools/pixelpipe`: `{check}`",
            "5. Resposta `OK`: pare e avise que a imagem está pronta. Resposta `REGENERAR: ...`: siga a instrução, gere de novo e valide de novo. "
            "Depois de 3 `REGENERAR` seguidos, pare e relate ao dono o que a ferramenta disse.",
            "",
            "## Regras inegociáveis",
            "",
            f"- Fundo magenta `{request['key_color']}` chapado, sem sombra, sem chão, sem texto/UI; um sujeito por imagem, centrado, margem de pelo menos 15%.",
            "- Pixels em bloco de tamanho uniforme, sem antialiasing nem gradiente, sem tamanhos de pixel misturados; contorno preto de 1 bloco.",
            "- Iluminação neutra e uniforme.",
            "- Não abra `blindtuner_video` como raiz do workspace (contém `.env`); copie só o que precisar para `art_in/`.",
            "",
            "## Prompt (inglês)",
            "",
            "```text",
            build_prompt(request),
            "```",
            "",
        ]
    )


def write_prompt_pack(batch: dict, out_dir: Path) -> list[Path]:
    """Grava `requests.json` e um `<id>.md` por pedido em `out_dir`; devolve os caminhos gravados (JSON primeiro)."""
    requests = build_requests(batch)
    out_dir = Path(out_dir)
    name = batch["batch"].strip()
    written = [out_dir / "requests.json"]
    write_json(written[0], {"batch": name, "requests": requests})
    for request in requests:
        path = out_dir / f"{request['id']}.md"
        write_text(path, build_markdown(request, name))
        written.append(path)
    return written
