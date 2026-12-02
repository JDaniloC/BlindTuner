"""Utilitários de I/O determinísticos (UTF-8, LF, JSON ordenado, leitura RGB)."""

import hashlib
import json
import sys
from pathlib import Path

import numpy as np
from PIL import Image

_CHUNK = 1 << 20


def setup_console() -> None:
    """Força stdout/stderr em UTF-8 (o console do Windows usa cp1252 por padrão)."""
    for stream in (sys.stdout, sys.stderr):
        reconfigure = getattr(stream, "reconfigure", None)
        if reconfigure is not None:
            reconfigure(encoding="utf-8")


def write_text(path: Path, text: str) -> None:
    """Grava `text` em UTF-8 com LF, criando as pastas que faltarem."""
    path = Path(path)
    path.parent.mkdir(parents=True, exist_ok=True)
    with open(path, "w", encoding="utf-8", newline="\n") as fh:
        fh.write(text)


def write_json(path: Path, obj) -> None:
    """JSON canônico: chaves ordenadas, indent 2, sem escapar não-ASCII, `\\n` final."""
    text = json.dumps(obj, sort_keys=True, indent=2, ensure_ascii=False) + "\n"
    write_text(path, text)


def read_json(path: Path):
    with open(Path(path), "r", encoding="utf-8") as fh:
        return json.load(fh)


def sha256_file(path: Path) -> str:
    digest = hashlib.sha256()
    with open(Path(path), "rb") as fh:
        for chunk in iter(lambda: fh.read(_CHUNK), b""):
            digest.update(chunk)
    return digest.hexdigest()


def load_rgb(path: Path) -> np.ndarray:
    """Lê uma imagem qualquer como RGB (H, W, 3) uint8.

    O perfil ICC é ignorado (os valores do arquivo valem como sRGB). Alfa totalmente
    opaco é descartado; qualquer transparência real levanta `ValueError`.
    """
    path = Path(path)
    with Image.open(path) as img:
        img.load()
        has_alpha = img.mode in ("RGBA", "LA", "PA") or "transparency" in img.info
        if has_alpha:
            rgba = img.convert("RGBA")
            alpha = np.asarray(rgba)[..., 3]
            if alpha.min() != 255:
                raise ValueError(
                    f"{path.name}: a imagem tem alfa não opaco "
                    f"({int((alpha != 255).sum())} pixels); o pipeline espera um "
                    f"render opaco, sem transparência"
                )
            rgb = rgba.convert("RGB")
        else:
            rgb = img.convert("RGB")
    return np.array(rgb, dtype=np.uint8)
