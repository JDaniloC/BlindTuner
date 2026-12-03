# Manifest e gate de release

O `manifest.json` fica em `godot/assets/sprites/pipeline/` e é gravado só pela ferramenta (`python -m pixelpipe run`). Não edite à mão. Para conferir o manifest contra os PNGs: `python -m pixelpipe manifest check <manifest.json>`.

## `status` (por asset e por linha de folha)

| valor | significado |
| --- | --- |
| `placeholder` | provisório, só serve para encaixar a pipeline; não pode ir para release |
| `candidate` | gerado e processado, aguardando revisão do dono |
| `approved` | aprovado pelo dono depois da folha de revisão |

Quem pode mudar o status: o agente só produz `placeholder` ou `candidate`. **Somente o dono** marca `approved`. Se o PNG de um asset `approved` mudar numa nova execução, ele volta a `candidate` e o `waiver` é descartado.

## `known_issues`

Lista de textos curtos com defeitos conhecidos (por exemplo, "aba da boina ausente"). O agente registra o que observar; não apaga entradas para passar no gate.

## `waiver`

Objeto com texto e data que dispensa um `known_issues` ou `placeholder` no gate. **Somente o dono escreve `waiver`.** O agente nunca cria, edita nem copia um `waiver`.

## Gate de release

`python -m pixelpipe audit --release --manifest <manifest.json>` reprova qualquer asset ou linha `placeholder`, ou com `known_issues` não vazio, a menos que haja `waiver` do dono. Auditoria com `--baseline` falha só em regressão ou arquivo novo/aprovado. Reportar a saída do auditor ao dono; não tente "consertar" o manifest.
