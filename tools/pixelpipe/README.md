# pixelpipe

Ferramenta de linha de comando que transforma imagens de pixel art geradas por IA (JPEG/PNG "em bloco", com grade fracionária e fundo magenta) em assets de jogo limpos: grade detectada, fundo removido, paleta fechada, contorno de 1 px `#1A120C`, alfa 0/255. Nada é gravado direto em `godot/assets/sprites`: as saídas vão para `godot/assets/sprites/pipeline/` (com `manifest.json`), e o trabalho intermediário fica em `art_work/<lote>/` (gitignorado, assim como `art_in/`).

Spec: `docs/superpowers/specs/2026-12-01-pixel-art-pipeline-design.md`.

## Instalação

Python 3.13 (testado), a partir de `tools/pixelpipe`:

```bash
pip install -r requirements.txt   # pillow==13.0.0, numpy==2.4.2, scipy==1.17.1
python -m pixelpipe --help
```

Todo comando roda **de `tools/pixelpipe`** (os caminhos dos exemplos abaixo são relativos a essa pasta). Saída: `0` ok; `1` erro de item, gate ou auditoria; `2` uso incorreto.

## Comandos

| Comando | Para que serve | Exemplo |
| --- | --- | --- |
| `probe` | relatório de formato, fundo e grade de cada imagem (diagnóstico, não grava nada) | `python -m pixelpipe probe ../../art_in/lote01/raw/arthur.jpg` |
| `check-raw` | valida uma imagem recém-gerada; responde `OK` ou `REGENERAR: <motivo e instrução>`; `--kind character` (padrão, folha com `--views` 4), `floor` ou `prop` (único que aceita grade fora de 240/480 colunas) | `python -m pixelpipe check-raw --views 1 ../../art_in/lote01/raw/arthur_ne.png` |
| `run` | executa um batch spec e grava os PNGs e o `manifest.json` em `godot/assets/sprites/pipeline` | `python -m pixelpipe run data/batch_lote01.json` |
| `palette build` | deriva a paleta (`draft`) de famílias de imagens aprovadas | `python -m pixelpipe palette build --family arthur=../../art_in/lote01/raw/arthur.jpg --family cenario=../../art_in/lote01/raw/01_01_a.jpg,../../art_in/lote01/raw/00_00_d.jpg --n 80 --out pixelpipe/palettes/blindtuner_v1.json` |
| `palette freeze` | marca a paleta como `frozen` (mesmas cores) | `python -m pixelpipe palette freeze pixelpipe/palettes/blindtuner_v1.json` |
| `audit` | audita PNGs (alfa, halo, paleta, contorno, número de cores); baseline e gate de release | `python -m pixelpipe audit ../../godot/assets/sprites/pipeline --manifest ../../godot/assets/sprites/pipeline/manifest.json` |
| `contact-sheet` | PNG de revisão do manifest (paleta, assets ampliados, maquete isométrica) | `python -m pixelpipe contact-sheet ../../godot/assets/sprites/pipeline/manifest.json --out ../../art_work/lote01/contact_sheet.png` |
| `prompts` | gera o pacote de pedidos de imagem (`requests.json` + um `.md` por pedido) | `python -m pixelpipe prompts data/requests_lote01_m2.json --out ../../art_in/lote01/prompts` |
| `manifest check` | confere o manifest contra os PNGs no disco (tamanho, sha256, escopo) e lista os bloqueios de release | `python -m pixelpipe manifest check ../../godot/assets/sprites/pipeline/manifest.json` |

Use `python -m pixelpipe <comando> --help` para as opções de cada um. Duas execuções de `run` sobre as mesmas entradas geram PNG e manifest idênticos byte a byte.

## Códigos de erro e o que fazer

Erros tipados saem como `CODIGO: mensagem` seguida de `→ dica`. O código é estável (não dependa do texto da mensagem).

| Código | O que significa | Ação |
| --- | --- | --- |
| `GRADE_NAO_DETECTADA` | nenhuma classe de grade (grossa 240 colunas, fina 480) foi confirmada na imagem; no piso, nenhuma fresta escura entre ladrilhos | Regenerar em 2K com blocos de pixel uniformes e sem mistura de tamanhos. Não force a grade nem mude `grid_fallback` sem decisão do dono (`01_01_c`, `01_01_e` e `blindtuner_style_ref` são recusadas de propósito). Diagnostique com `probe`. |
| `RESOLUCAO_INSUFICIENTE` | o bloco medido tem menos de 4 px | Gerar em resolução maior: 2K explícito (1K dá bloco de cena perto de 2,9 px). |
| `FUNDO_NAO_PLANO` | a borda não é de uma cor só (sigma robusto > 6 ou menos de 50% da borda perto da cor-chave) | Regenerar pedindo fundo magenta `#FF00FF` chapado: sem vinheta, sombra, textura ou gradiente. |
| `COMPONENTES_INESPERADOS` | número de figuras diferente do esperado, figura cortada pela borda, ou nada sobrou depois do keyout | Regenerar com exatamente as vistas pedidas, separadas entre si, com margem livre (>= 15%) e sobre fundo chapado; num adereço, conferir também `height_px`. |
| `PALETA_ABERTA` | achado de auditoria: há pixels opacos fora da paleta | Rodar `run` de novo (a recipe quantiza na paleta); se persistir em PNG legado, ele é regressão contra o baseline. Nunca "consertar" ampliando a paleta: depois de congelada, mudança é `blindtuner_v2`. |
| `ESCOPO_DO_MANIFEST` | o manifest aponta para arquivo ausente, fora de `pipeline/`, de tamanho ou sha256 diferentes; ou uma fonte de piso não está em `floor_sources.json` | Rodar `run` de novo para regravar PNG e manifest juntos; para fonte de piso, acrescentar a fonte (`file`, `camera`, `clean`, `inpaint`) a `data/floor_sources.json`. |
| `ATLAS_VAZIO` | nenhum ladrilho utilizável sobrou depois do controle de qualidade do piso | Revisar as fontes e as listas `clean`/`inpaint` em `data/floor_sources.json`; nunca aceitar atlas vazio. |
| `CAMINHO_PROIBIDO` | caminho de saída que escapa de `pipeline/`, que já existe e não é do manifest, ou repetido em dois itens do lote | Usar caminho relativo dentro de `pipeline/` e único por item; o pipeline não sobrescreve o que não gerou (mude o caminho ou apague o arquivo). |
| `ESCALA_INDEFINIDA` | a grade medida não pertence a uma classe do projeto, então não existe escala `auto` | Informar a escala no item do batch: `height_px` (adereços) ou `scale` numérico (ex.: `1.0`). |

Avisos não fatais (por exemplo `FIGURA_FURADA`, `Z_BAIXO`) aparecem nos relatórios de `run`, `probe` e `check-raw`; confira a contact sheet antes de aprovar.

## Fluxo do agente (Antigravity)

1. **Pedidos:** `python -m pixelpipe prompts <requests.json> --out ../../art_in/<lote>/prompts` gera um `.md` por imagem (instruções em português + prompt em inglês, com 2K, fundo `#FF00FF` e, para adereços, isométrico 2:1 verdadeiro, não 30°).
2. **Gerar:** o agente anexa as referências listadas no `.md` e gera UMA imagem por pedido.
3. **Copiar** a imagem de `~/.gemini/antigravity/brain/<conversa>/` para `art_in/<lote>/raw/<id>.<ext>`. Nunca gravar em `godot/assets/sprites`.
4. **Validar:** `python -m pixelpipe check-raw [--kind character|floor|prop] ../../art_in/<lote>/raw/<id>.<ext>` (adereço: `--kind prop`; pedido de vista única como `arthur_ne`: `--views 1`; o padrão `character` espera uma folha de 4 vistas). `REGENERAR: ...` ⇒ seguir a instrução, gerar de novo, validar de novo (após 3 seguidos, parar e relatar ao dono).
5. **Processar:** `python -m pixelpipe run data/batch_<lote>.json`.
6. **Revisar:** `python -m pixelpipe contact-sheet ... --out ../../art_work/<lote>/contact_sheet.png`.
7. **O dono aprova** (ou escreve um `waiver`, texto + data, no manifest). Só então os assets viram `approved`.

Não abra `blindtuner_video` como raiz do workspace (contém `.env`); copie só o que precisar para `art_in/`. O contrato resumido para o agente está em `AGENTS.md`, `.agents/skills/blindtuner-art-batch/` e `.agents/rules/art-contract.md`.

### Marco 2 (aguarda geração no Antigravity)

`data/requests_lote01_m2.json` tem 10 pedidos: `arthur_ne` (vista 3/4 de costas), `arthur_n_brim` (costas com a aba da boina visível na borda direita da silhueta) e 8 adereços (`armchair`, `dresser` sem o rádio, `radio`, `mirror`, `coat_rack`, `wardrobe`, `bed_single`, `blanket_folded`). O pacote já gerado fica em `art_in/lote01/prompts/` (regere com o comando `prompts` acima). As referências `arthur.jpg` e `blindtuner_style_ref.jpg` precisam estar em `art_in/lote01/raw/` (gitignorado).

Depois de gerar: copiar as imagens para `art_in/lote01/raw/`, rodar `check-raw` em cada uma (`--kind prop` nos adereços), acrescentar ao `data/batch_lote01.json` os itens `prop` (`id`, `recipe`, `src`, `height_px` de `data/props_lote01.json`), rodar `run` e revisar a contact sheet.

O Arthur do lote já vem de uma folha de **5 vistas** (`arthur_sheet5.jpg`: s, se, e, ne, n; validar com `check-raw --views 5`), então `arthur_ne` não é mais necessário. Opções do item `character_sheet`: `views`/`rows`/`fill_missing`, `scale` (0,63 nesta folha, mais alta que a antiga) e `flip_views` (vistas geradas viradas para o lado errado, espelhadas antes da bengala e do pivô; aqui `["se"]`, que veio olhando para sudoeste). A bengala pode vir cinza ou já branca/vermelha: nos dois casos a receita apaga a original e repinta uma de 3 px.

Para as folhas de pose (`data/batch_lote03.json`) há mais duas opções: `clear_trapped_bg` (`true` apaga o magenta um pouco fora da tolerância que o recorte deixou dentro da figura, por exemplo entre as pernas) e `nudge` (`{vista: [dx, dy]}`, em px inteiros do quadro). O pivô sai dos sapatos: numa pose de pés escalonados isso joga o corpo para o lado em relação ao idle, e o `nudge` devolve o registro (cabeça, chão e ponta da bengala, onde o pulso sonoro nasce). Não muda nenhum pixel da pose, só o lugar dela no quadro.

Na receita `prop`, `clear_trapped_bg: true` faz o mesmo nos vãos fechados do objeto (a grade de uma gaiola).

`data/props_lote01.json` guarda a altura final de cada adereço (`height_px`), proporcional ao Arthur (61 px; na cena `01_01_a` ele mede 66 px nativos, fator 0,924). Os valores atuais são iniciais: conferir na maquete isométrica 7x7 da contact sheet e ajustar.

### Animações do Arthur (`data/batch_walk.json`)

`python -m pixelpipe run data/batch_walk.json` gera, nesta ordem:

- `character/arthur_walk_poses_e_64x128.png` (`character_sheet`): as duas poses geradas da caminhada de lado (perna esticada, perna recuada), a partir de `art_in/lote01/raw/arthur_walk_e.jpg`. Sem a imagem bruta, só este item falha; os outros usam o PNG versionado.
- `character/arthur_walk_64x64.png` (`walk_from_idle`): a caminhada. `poses` no item troca, por direção, o rig por um par de poses.
- `character/arthur_breath_64x64.png` (`breath_from_idle`): a respiração parado, com colunas de 0, 1 e 2 px; o ritmo fica no jogo (`Character.BREATH_CYCLE`).
- `character/arthur_{bengala,tropeco,pegar}_poses_e_64x128.png` (`character_sheet`): pares neutro/ação de lado. O jogo usa só a pose de ação (`Character.ACTION_POSE_SHEETS`); o neutro é o idle.
- `character/arthur_bengala_poses_diag_64x128.png` (`character_sheet`): bengalada nas diagonais (linhas `se` e `ne`), da folha de 5 vistas `arthur_bengala5.jpg`; frente e costas ficaram iguais ao idle e não entram.
- `character/arthur_walk_poses_s_64x128.png` (`character_sheet`): 2 poses de caminhada de frente (`arthur_walk_s.jpg`), usadas pelo `walk_from_idle` na linha `s`, como as de lado.
- `character/arthur_walk_poses_ne_64x128.png` (`character_sheet`): idem para a diagonal de costas (`arthur_walk_ne.jpg`), linha `ne`.
- `character/arthur_{bengala,pegar,tropeco}_poses_sn_64x128.png` (`character_sheet`): as mesmas ações de frente (linha 0) e de costas (linha 1), de `arthur_{bengala,pegar,tropeco}_sn.jpg`, geradas com `tools/flow/`. Na bengalada a ponta precisa ficar a menos de 32 px do meio dos pés, senão a figura não cabe no quadro de 64 px.
- `character/arthur_bengala_poses_ne_64x64.png` e `character/arthur_pegar_poses_n_64x64.png` (`character_sheet`): refeitas de `arthur_bengala_diag.jpg` e `arthur_pegar_n.jpg`. `rows` pede só a vista que o jogo usa; a outra não é desenhada, então não precisa caber no quadro. Com um pé mais baixo que o outro, o quadro é centrado nele: peça os dois pés na mesma linha quando a bengala vai para o lado.
- `character/arthur_pulo_poses_64x320.png` (`character_sheet`): pulo nas 5 vistas (`arthur_pulo5.jpg`). A vista `n` herda o `known_issue` da aba; o `waiver` é do dono.
- `character/arthur_pegar_poses_diag_64x128.png` (`character_sheet`): pegar nas diagonais, no mesmo formato do tropeço abaixo.
- `character/arthur_tropeco_poses_diag_64x128.png` (`character_sheet`): tropeço nas diagonais (linhas `se` e `ne`), de uma folha de 2 figuras gerada sobre a guia das colunas 2 e 4 da `arthur_sheet5.jpg`. Duas figuras por imagem dão largura para poses que não cabem em 5 colunas.

### Caminhada do Arthur (`walk_from_idle`)

`python -m pixelpipe run data/batch_walk.json` gera `character/arthur_walk_64x64.png` (4 quadros x 5 linhas) a partir da folha idle versionada, sem nada em `art_in/`. Recortes e deslocamentos inteiros por quadro ficam em `data/walk_rig_arthur.json`; os quadros 0 e 2 são os contatos, 1 e 3 as passagens (corpo 1 px acima). Se a folha idle mudar, os recortes do rig precisam ser conferidos.

### Retrato do medalhão (`portrait`)

Exceção aprovada pelo dono em 2026-12-16 à regra "UI e HUD não fazem parte do pipeline": só o **rosto** do Sr. Arthur entra aqui, como arte de personagem (a moldura, a máscara e a cor por estado seguem no código do jogo). `python -m pixelpipe run data/batch_lote04.json` processa os cinco retratos de `art_in/lote04/raw/retrato_<estado>.png` (`idle`, `listening`, `bump`, `confused`, `happy`; se o Flow entregou `.jpg`, troque a extensão no `src` do item) e grava `character/portrait_<estado>.png` em `godot/assets/sprites/pipeline/`.

A receita `portrait` pede UM busto de frente por imagem (16:9, fundo `#FF00FF`, margem livre de 15%, o peito cortado reto a 83% da altura; veja `art_in/lote04/prompts/retrato_vovo.md`) e faz: grade livre do bruto (como o `prop`) → mede a cabeça (topo da boina até o queixo; o queixo é a linha mais estreita do busto onde o pescoço acaba e os ombros se abrem) → reescala para **32 blocos** → topo da boina na linha **6** de um quadro de **49 x 49 blocos**, eixo da cabeça no meio → peito que sobra cortado → contorno de 1 bloco `#1A120C` fechado em toda a silhueta, inclusive nas bordas cortadas → cada bloco vira **2 x 2 px** (vizinho mais próximo): **98 x 98 px**, alfa 0 ou 255, só cores da `blindtuner_v1`. O jogo mostra o miolo de 90 x 90 px (blocos 2 a 46); os 2 blocos de cada lado são sangria. Peças soltas (gota de suor, traços de impacto) a até 6 blocos do busto ficam inteiras; mais longe, são grão e saem. Não há limpeza de pixel órfão: um bloco isolado (brilho da gota, reflexo da lente) é desenho.

Opções do item: `scale` (blocos finais por bloco do bruto; fixa a escala em vez de medir a cabeça) e `chin_y_pct` (queixo em % da altura da imagem bruta, quando a medida automática errar o pescoço). Avisos: `CABECA_FORA_DA_FAIXA` (cabeça fora de 38% a 44% da altura da imagem) e `EIXO_FORA_DO_CENTRO` (eixo a mais de 3% da largura do meio).

**As cinco precisam ser a mesma cabeça no mesmo lugar.** Rode o `idle`, leia `params.scale` dele no `manifest.json` e ponha esse número como `scale` nos outros quatro itens: assim os cinco saem com a mesma escala e só o topo da boina e o eixo (medidos em cada imagem) as alinham. Confira na contact sheet, lado a lado, antes de ligar no jogo.

### Limpeza de imagens editadas (`peel_halo`, `recolor`)

Vale nas receitas `portrait` e `character_sheet`. Cada edição de uma imagem no gerador desvia um pouco as cores e deixa um brilho magenta em volta da figura: a pele muda de tom de uma expressão para outra e a silhueta engorda 1 bloco.

- `peel_halo` (`true`): tira da figura os blocos puxados para o magenta que se ligam ao fundo.
- `recolor` (`{"#origem": "#destino"}`, com `recolor_tol`, padrão 14 por canal): todo bloco perto da cor de origem vira a de destino, antes de quantizar. Use como destino uma cor da paleta; a origem é a cor do material **naquele bruto**. Também acaba com o salpicado de um material liso que caía entre duas cores da paleta.

Os retratos e as poses da Helena (`data/batch_lote11.json` e `data/batch_lote12.json`) usam as duas, com `scale` 0,8 em todos os retratos dela.

## Testes

Python (`unittest`; não há pytest). De `tools/pixelpipe`:

```bash
python -m unittest discover -s tests -t . -v      # suíte inteira
python -m unittest tests.test_grid -v             # um módulo
```

`tests/__init__.py` é obrigatório: sem ele o diretório é ignorado em silêncio.

- `PIXELPIPE_CORPUS`: pasta do corpus real de imagens (padrão `C:/Users/danil/Documents/code/blindtuner_video/assets`). Testes que usam o corpus são pulados se ele não existir.
- `PIXELPIPE_SLOW=1`: liga a varredura completa das 88 imagens do corpus (lenta).

Godot (4.6.2, `godot` no PATH), da raiz do repositório. Importe antes de qualquer GUT (sem isso ele trava) e use sempre `timeout`:

```bash
godot --headless --path godot --import
timeout 120 godot --headless --path godot -s "res://addons/gut/gut_cmdln.gd" -gtest=res://tests/test_sprite_manifest.gd -gexit
```

Para a suíte completa, troque `-gtest=...` por `-gdir="res://tests"` e aumente o `timeout`: ela leva uns 10 minutos (o `test_afinacao_das_cordas.gd` é um dos demorados). Não junte as duas opções: com `-gdir`, o GUT roda a pasta inteira mesmo com `-gtest`.

## Auditoria: baseline legado e gate de release

Baseline dos PNGs legados (comando canônico; falha só em regressão ou arquivo novo, saída 0 hoje):

```bash
python -m pixelpipe audit ../../godot/assets/sprites --baseline data/baseline_legacy.json --exclude backup --exclude pipeline
```

Para regerar o retrato: `python -m pixelpipe audit --make-baseline ../../godot/assets/sprites --exclude backup --exclude pipeline --out data/baseline_legacy.json`.

Gate de release dos assets do pipeline:

```bash
python -m pixelpipe audit ../../godot/assets/sprites/pipeline --manifest ../../godot/assets/sprites/pipeline/manifest.json --release
```

**Hoje isto sai com código 1, de propósito.** O gate reprova linha ou asset `placeholder` e qualquer `known_issues` não vazio, salvo `waiver` (texto + data) escrito pelo DONO. O bloqueio atual é a linha `n` do Arthur (`candidate` com o problema conhecido "aba da boina não visível de costas"). Fica resolvido quando houver uma vista N com a aba e o dono aprovar, ou se o dono assinar um `waiver`. Quem não é o dono nunca escreve o `waiver`.

## Paleta

- Ciclo: `draft` → `frozen`. `blindtuner_v1` está **congelada** com **80 cores** = 8 slots de sistema fixos (`outline_espresso`, `background_void`, `hud_cardstock`, `hud_staff_line`, `accent_tactile_cyan`, `accent_acoustic_amber`, `danger_blocked`, `cane_red`) + 72 livres (k-means em Lab, peso igual por família). Qualquer mudança depois de congelar é uma nova paleta, `blindtuner_v2`.
- Tamanho e sobrescrita: `palette build --n` tem padrão **80** (o tamanho da `blindtuner_v1`); só a função `build_palette` mantém 64, valor usado em alguns testes unitários, e isso é intencional. As famílias de origem (`arthur` e `cenario`) e os parâmetros estão em `derivation` no JSON; o exemplo da tabela de comandos é ilustrativo. `palette build` **recusa** (saída 2) gravar sobre uma paleta `frozen`: para mudar as cores, use outro nome, como `blindtuner_v2`.
- A paleta de quantização nunca contém transparência; o magenta `#FF00FF` é só a cor-chave do pedido e nunca entra na paleta nem no asset.

## Limitações conhecidas

- **Atlas de piso com 17 variantes** (2 `dark`, 5 `mid`, 10 `light`), abaixo das ≈23 previstas: ladrilhos quase idênticos colapsam no dedupe por MAE >= 4 quando todos passam pela mesma paleta compartilhada. Mais variantes exigem mais fontes de piso em `data/floor_sources.json` (ou revisar o limiar com o dono).
- Cenas a 2.752 x 1.536 (bloco de 5,74 px) ainda dependem da rota do Flow enquanto o Antigravity só entregar 1K; valide a grade com `check-raw` antes de depender dela.

## Permissões de terminal do Antigravity

Mantenha a política padrão `request-review`. Se quiser reduzir os pedidos de confirmação, use uma regra estreita como `command(regex:python -m pixelpipe .*)`, nunca `python .*` (autoriza qualquer script Python sem revisão). Esta ferramenta não altera as configurações do Antigravity.

## Pré-visualização no Godot

`godot/scenes/PipelinePreview.tscn` mostra a arte do pipeline na escala real do jogo (decisão D1: 1 px de arte = 1 px de mundo): piso 7x7 com o atlas novo, o Arthur novo (quadro 64x64 @1x) no tile central e, para comparar, o personagem atual (32x32 @2x) numa tile vizinha. Câmera com zoom 1,6 no viewport 720x1280, filtro nearest, z-order e sombra de contato iguais aos do jogo. A cena não altera nada do jogo e funciona mesmo antes de o editor importar os PNGs novos.

Para abrir: no editor do Godot 4.6, abra `godot/scenes/PipelinePreview.tscn` e rode a cena atual com **F6** (não F5, que roda a cena principal).

| Controle | Efeito |
| --- | --- |
| seta esquerda / direita | gira a direção entre as 8 (N, NE, E, SE, S, SW, W, NW), as duas figuras juntas; oeste é leste espelhado (`flip_for` do manifest); a legenda mostra a direção e a linha da folha |
| `L` | mostra/esconde o personagem atual |
| clique numa tile | move o Arthur até lá (tween curto) e vira os dois para a direção do movimento |

Captura de tela em linha de comando (precisa de janela, não roda com `--headless`), a partir da raiz do repositório:

```bash
godot --path godot res://scenes/PipelinePreview.tscn -- --screenshot=C:/caminho/absoluto/preview_scene.png
```

Depois de 3 quadros a cena grava o PNG (720x1280) e fecha. `--facing=<n|ne|e|se|s|sw|w|nw>` (opcional, também depois do `--`) escolhe a direção da captura; o padrão é `s`.

## Layout

```
tools/pixelpipe/
  pixelpipe/            módulos por estágio, receitas (recipes/) e __main__
    palettes/           blindtuner_v1.json (frozen)
  data/                 batch_lote01.json, floor_sources.json, baseline_legacy.json,
                        props_lote01.json, requests_lote01_m2.json
  tests/                unittest (com __init__.py), fixtures
art_in/<lote>/{raw,prompts}/   gitignorado: imagens geradas e pacote de prompts
art_work/<lote>/               gitignorado: intermediários e contact sheets
godot/assets/sprites/pipeline/ saídas versionadas + manifest.json
```
