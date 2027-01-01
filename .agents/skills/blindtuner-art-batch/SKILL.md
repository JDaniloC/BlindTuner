---
name: blindtuner-art-batch
description: Gera e processa lotes de arte pixel art do BlindTuner (sprites, adereços, ladrilhos de piso, cenários e vistas do Arthur) no pipeline tools/pixelpipe. Use quando o pedido for "gerar sprite", "cenário", "Arthur", "lote de arte", gerar uma vista nova do personagem, um móvel ou um fundo isométrico. Cobre o pedido de imagem (2K, fundo magenta #FF00FF), a cópia para art_in/, a validação com check-raw, a execução do lote e a folha de revisão para o dono aprovar. Não use para UI/HUD, menus, telas ou código de jogo.
---

# Lote de arte do BlindTuner

O pipeline fica em `tools/pixelpipe`. Rode tudo a partir dessa pasta e use `python -m pixelpipe --help` (e `<subcomando> --help`) antes de qualquer comando novo. Saída: 0 ok; 1 erro de item, gate ou auditoria; 2 uso incorreto.

## Fluxo (siga a ordem)

1. **Pedidos.** O lote vem de um `requests.json` (pacote em `art_in/<lote>/prompts/`, com um `.md` por pedido). Para gerar o pacote: `python -m pixelpipe prompts <requests.json>`.
2. **Gerar** cada imagem com as regras abaixo. O modelo de prompt está em `references/prompt-template.md`.
3. **Copiar** a imagem de `~/.gemini/antigravity/brain/<conversa>/` para `art_in/<lote>/raw/<id>.<ext>`. Nunca aponte o lote para o arquivo dentro de `brain/`.
4. **Validar** com `python -m pixelpipe check-raw art_in/<lote>/raw/<id>.<ext>`. Resposta `OK` segue; resposta `REGENERAR: ...` significa gerar de novo seguindo a instrução do motivo (não edite a imagem à mão). Informe o tipo com `--kind character` (padrão: folha de 4 vistas, `--views N` ajusta), `--kind floor` (cenário) ou `--kind prop` (adereço, único que aceita grade fora de 240/480 colunas). Pedidos de vista única (`arthur_ne`, `arthur_n_brim`) usam `--views 1`; móveis e adereços usam `--kind prop`; retratos das falas (busto cortado pela base, receita `bust`, 160x200 blocos, olhando para a ESQUERDA ou de frente: o jogo espelha quem fica à esquerda) usam `--kind bust`; folhas completas de 4 vistas usam o padrão. Ilustrações cheias das cenas animadas (receita `cena`, 180x320 blocos, 9:16, **sem** fundo magenta, anexando um retrato aprovado para fixar o bloco) usam `--kind scene`; uma variação (ex.: boca aberta) é a edição da base, e no batch leva `base` e `region` [x, y, largura, altura em px de arte]. **Toda cena nasce larga** (tablet e desktop): aprovado o quadro 9:16, ponha-o no meio de uma tela magenta 16:9 e peça para preencher só o magenta, sem mudar o centro; valide com `--kind scene --base <quadro 9:16>` e, no batch, aponte `lados` para essa imagem (a variação usa a mesma). A saída é 570x320 e o miolo de 180 continua idêntico ao aprovado. Quadros do mesmo lugar: cole o quadro 9:16 sobre a imagem larga do primeiro e use a colagem como `lados`, sem gerar de novo, para o cenário não mudar (só gere se um braço ou objeto ficar cortado na emenda).
5. **Executar o lote** (`run`) com `python -m pixelpipe run <batch.json>`, só depois de todas as imagens passarem no `check-raw`. A saída vai para `godot/assets/sprites/pipeline/` (nunca direto em `godot/assets/sprites`).
6. **Folha de revisão:** `python -m pixelpipe contact-sheet --out <folha.png> <manifest.json>`. Entregue o caminho da folha ao dono.
7. **Aprovação é do dono.** Você nunca marca um asset como `approved` e nunca escreve `waiver`. Relate problemas conhecidos em `known_issues` (ver `references/manifest-schema.md`).

## Regras do pedido de imagem (você escolhe resolução e formato sozinho, então seja exigente)

- Peça **2K** explicitamente (K maiúsculo), proporção certa (16:9 para folhas e cenas; 1:1 ou 4:3 para objeto único) e PNG se oferecido. Sem isso o agente entrega JPEG 1K e a detecção de grade falha.
- Fundo **`#FF00FF`** (magenta) chapado; sem sombra no chão, sem chão, sem texto nem UI.
- **Um sujeito por imagem**, centrado, margem >= 15%.
- Pixels em bloco de tamanho uniforme e quadrado (sem antialiasing, sem gradiente, sem tamanhos de pixel misturados), contorno quase preto de 1 bloco, sombreamento em degraus.
- Iluminação neutra e uniforme.
- Móveis e adereços em **isométrico 2:1 verdadeiro (26,57°), não 30°**.
- Anexe como referência a imagem de estilo e a folha de turnaround do Arthur.

Detalhes: `references/style-contract.md` (paleta e proibições), `references/prompt-template.md` (esqueleto do prompt e pedidos NE/N do Arthur), `references/manifest-schema.md` (status e gate de release), `references/flow-generation-learnings.md` (rota 2K no Google Flow via Chrome CDP, referências limpas sem HUD, câmera isométrica elevada e armadilhas conhecidas).

## Segurança

- Não abra `blindtuner_video` como raiz do workspace (contém `.env`); copie só o necessário para `art_in/`.
- Wrappers: `scripts/check_raw.cmd` e `scripts/run_batch.cmd` entram em `tools/pixelpipe` e repassam os argumentos; por isso passe caminhos absolutos.
- Terminal: a política padrão do Antigravity é `request-review`. Não amplie com uma regra larga como `python .*` (autoriza qualquer script Python sem revisão). Se o dono quiser menos confirmações, a sugestão é uma regra estreita: `command(regex:python -m pixelpipe .*)`. Não mexa nas configurações dele.
