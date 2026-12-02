import dataclasses
import unittest

from pixelpipe import errors
from pixelpipe.errors import (
    AtlasVazio,
    CaminhoProibido,
    ComponentesInesperados,
    EscalaIndefinida,
    EscopoDoManifest,
    FundoNaoPlano,
    GradeNaoDetectada,
    PaletaAberta,
    PixelpipeError,
    ResolucaoInsuficiente,
    Warn,
)


class ErrorCodesTest(unittest.TestCase):
    def test_grade_nao_detectada_code(self):
        self.assertEqual(GradeNaoDetectada.code, "GRADE_NAO_DETECTADA")

    def test_resolucao_insuficiente_code(self):
        self.assertEqual(ResolucaoInsuficiente.code, "RESOLUCAO_INSUFICIENTE")

    def test_fundo_nao_plano_code(self):
        self.assertEqual(FundoNaoPlano.code, "FUNDO_NAO_PLANO")

    def test_componentes_inesperados_code(self):
        self.assertEqual(ComponentesInesperados.code, "COMPONENTES_INESPERADOS")

    def test_paleta_aberta_code(self):
        self.assertEqual(PaletaAberta.code, "PALETA_ABERTA")

    def test_escopo_do_manifest_code(self):
        self.assertEqual(EscopoDoManifest.code, "ESCOPO_DO_MANIFEST")

    def test_atlas_vazio_code(self):
        self.assertEqual(AtlasVazio.code, "ATLAS_VAZIO")

    def test_caminho_proibido_code(self):
        self.assertEqual(CaminhoProibido.code, "CAMINHO_PROIBIDO")

    def test_escala_indefinida_code(self):
        self.assertEqual(EscalaIndefinida.code, "ESCALA_INDEFINIDA")

    def test_all_subclasses_are_pixelpipe_errors_with_distinct_codes(self):
        subclasses = [
            obj
            for obj in vars(errors).values()
            if isinstance(obj, type)
            and issubclass(obj, PixelpipeError)
            and obj is not PixelpipeError
        ]
        self.assertEqual(len(subclasses), 9)
        codes = {cls.code for cls in subclasses}
        self.assertEqual(len(codes), 9)
        for cls in subclasses:
            self.assertTrue(issubclass(cls, Exception))


class ErrorFormattingTest(unittest.TestCase):
    def test_str_without_hint(self):
        err = GradeNaoDetectada("sem pico de Fourier")
        self.assertEqual(str(err), "GRADE_NAO_DETECTADA: sem pico de Fourier")

    def test_str_includes_hint(self):
        err = ResolucaoInsuficiente("bloco de 3 px", hint="gere a imagem maior")
        self.assertEqual(
            str(err),
            "RESOLUCAO_INSUFICIENTE: bloco de 3 px\n→ gere a imagem maior",
        )

    def test_details_are_kept(self):
        err = CaminhoProibido("fora de pipeline/", hint="use um caminho relativo", path="../x")
        self.assertEqual(err.message, "fora de pipeline/")
        self.assertEqual(err.hint, "use um caminho relativo")
        self.assertEqual(err.details, {"path": "../x"})

    def test_can_be_raised_and_caught_as_base(self):
        with self.assertRaises(PixelpipeError) as ctx:
            raise AtlasVazio("nenhum ladrilho aprovado")
        self.assertEqual(ctx.exception.code, "ATLAS_VAZIO")


class WarnTest(unittest.TestCase):
    def test_warn_fields(self):
        w = Warn("FIGURA_FURADA", "0,4% de pixels tipo fundo presos")
        self.assertEqual(w.code, "FIGURA_FURADA")
        self.assertEqual(w.message, "0,4% de pixels tipo fundo presos")

    def test_warn_is_frozen(self):
        w = Warn("FIGURA_FURADA", "msg")
        with self.assertRaises(dataclasses.FrozenInstanceError):
            w.code = "OUTRO"


if __name__ == "__main__":
    unittest.main()
