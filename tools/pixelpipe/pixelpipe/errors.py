"""Erros tipados e avisos do pixelpipe.

Cada erro carrega um `code` estável (MAIÚSCULAS_COM_UNDERSCORE) para que relatórios,
manifestos e testes não dependam do texto da mensagem.
"""

from dataclasses import dataclass


class PixelpipeError(Exception):
    """Base: `str(e) == f"{code}: {message}"`, mais `"\\n→ {hint}"` se houver dica."""

    code = "PIXELPIPE_ERROR"

    def __init__(self, message: str, hint: str = "", **details):
        super().__init__(message)
        self.message = message
        self.hint = hint
        self.details = details

    def __str__(self) -> str:
        text = f"{self.code}: {self.message}"
        if self.hint:
            text += f"\n→ {self.hint}"
        return text


class GradeNaoDetectada(PixelpipeError):
    code = "GRADE_NAO_DETECTADA"


class ResolucaoInsuficiente(PixelpipeError):
    code = "RESOLUCAO_INSUFICIENTE"


class FundoNaoPlano(PixelpipeError):
    code = "FUNDO_NAO_PLANO"


class ComponentesInesperados(PixelpipeError):
    code = "COMPONENTES_INESPERADOS"


class PaletaAberta(PixelpipeError):
    code = "PALETA_ABERTA"


class EscopoDoManifest(PixelpipeError):
    code = "ESCOPO_DO_MANIFEST"


class AtlasVazio(PixelpipeError):
    code = "ATLAS_VAZIO"


class CaminhoProibido(PixelpipeError):
    code = "CAMINHO_PROIBIDO"


class EscalaIndefinida(PixelpipeError):
    code = "ESCALA_INDEFINIDA"


@dataclass(frozen=True)
class Warn:
    """Aviso não fatal (ex.: `FIGURA_FURADA`), acumulado nos relatórios."""

    code: str
    message: str
