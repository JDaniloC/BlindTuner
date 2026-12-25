"""Gera godot/scripts/CadernosPartituras.gd a partir de docs/cadernos/partituras.json.

    python godot/tools/gerar_cadernos.py

Notas, oitavas, durações, pausas e bpm vão como estão no JSON. A única coisa que se tira é o que
a 3_2 repete da 1_15: o Minueto do volume 3 é o Minueto nº 3 com um trio, e só o trio é novo.
"""

import json
from pathlib import Path

RAIZ = Path(__file__).resolve().parents[2]
ENTRADA = RAIZ / "docs" / "cadernos" / "partituras.json"
SAIDA = RAIZ / "godot" / "scripts" / "CadernosPartituras.gd"

# { peça: a peça de quem ela repete partes, que ficam de fora dela }
REPETE = {"3_2": "1_15"}

CABECALHO = """extends RefCounted
## GERADO por tools/gerar_cadernos.py a partir de docs/cadernos/partituras.json: não edite aqui.
## Uma peça por entrada; em "partes", uma linha por parte, com "NOTA+OITAVA:batidas" por nota e
## ":pausa" (em batidas) quando há silêncio depois dela. O título, a história e o cômodo de cada
## música ficam em Cadernos.gd.

const PECAS: Array = [
"""


def assinatura(parte):
    """O que se toca numa parte."""
    return [(n["n"], n["d"], n.get("pausa_depois", 0)) for n in parte["notas"]]


def texto_da_parte(parte):
    notas = []
    for n in parte["notas"]:
        campos = [n["n"], repr(n["d"])]
        if "pausa_depois" in n:
            campos.append(repr(n["pausa_depois"]))
        notas.append(":".join(campos))
    return " ".join(notas)


def texto(valor):
    return json.dumps(valor, ensure_ascii=False)


def partes_no_jogo(peca, por_id):
    if peca["id"] not in REPETE:
        return peca["partes"]
    ja_tocadas = [assinatura(p) for p in por_id[REPETE[peca["id"]]]["partes"]]
    return [p for p in peca["partes"] if assinatura(p) not in ja_tocadas]


def main():
    pecas = json.loads(ENTRADA.read_text(encoding="utf-8"))
    por_id = {p["id"]: p for p in pecas}
    linhas = [CABECALHO]
    total = 0
    for peca in pecas:
        partes = partes_no_jogo(peca, por_id)
        total += len(partes)
        fora = len(peca["partes"]) - len(partes)
        if fora:
            print(f"{peca['id']}: {fora} partes repetem a {REPETE[peca['id']]} e ficam de fora")
        linhas.append(
            '\t{"id": %s, "volume": %d, "bpm": %s,\n\t\t"musica": %s,\n\t\t"compositor": %s,\n'
            '\t\t"partes": [\n'
            % (texto(peca["id"]), int(peca["id"].split("_")[0]), repr(peca["bpm"]),
               texto(peca["titulo"]), texto(peca["compositor"]))
        )
        linhas.extend("\t\t\t%s,\n" % texto(texto_da_parte(p)) for p in partes)
        linhas.append("\t\t]},\n")
    linhas.append("]\n")
    SAIDA.write_text("".join(linhas), encoding="utf-8", newline="\n")
    print(f"{len(pecas)} peças, {total} partes em {SAIDA.relative_to(RAIZ)}")


if __name__ == "__main__":
    main()
