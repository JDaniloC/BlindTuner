# Aprendizados de Geração 2K no Google Flow (BlindTuner)

Registro operacional das descobertas ao gerar sprites e folhas de personagem em **2K (`2752×1536`)** para o pipeline `tools/pixelpipe`.

---

## 1. Escolha do Gerador (Rota Oficial 2K sem Custo Extra)

| Gerador | Resolução / Saída | Problema / Limitação | Uso no Projeto |
| :--- | :--- | :--- | :--- |
| **`image-generator` interno (Antigravity)** | `1376×768` (`1K` `.jpg`) | Não expõe parâmetro de resolução `2K`; reprova no `check-raw` (`resolução abaixo de 2K`). | **Não usar** para assets finais do `pixelpipe`. |
| **Gemini Web (`gemini.google.com`)** | `2752×1536` (`2K`) | Estampa a marca d'água `✦` no canto inferior direito (`2749, 1535`), que o `check-raw` conta como sujeito tocando a borda. | **Evitar** para folhas/sprites com `check-raw`. |
| **API paga (`gemini-api`)** | `2K` `.png` | Gera custo de API em vez de usar os créditos da assinatura. | **Não usar** salvo autorização explícita. |
| **Google Flow (`flow.google.com`)** | **`2752×1536` via `2K Aprimorada`** | Sem marca d'água no canto; requer fluxo via Chrome autenticado + CDP e atenção às bordas/referências abaixo. | **Rota oficial** para geração 2K. |

---

## 2. Automação no Google Flow via Chrome Autenticado (CDP)

- Iniciar o Chrome com perfil autenticado:
  ```powershell
  chrome.exe --remote-debugging-port=9222 --user-data-dir="%USERPROFILE%\.gemini\chrome_automacao"
  ```
- **Armadilha de anexo (`Incluir no comando`):** `Fazer upload de mídia` apenas envia o arquivo para a biblioteca do projeto. Para que o modelo realmente enxergue a referência, é obrigatório selecionar o item no picker (`Adicionar elementos à caixa de comando`) e clicar em **`Incluir no comando`**.
- **Download 2K:** no card gerado, abrir `Mais opções` → `Fazer o download` → **`2K Aprimorada`** (a opção padrão entrega `1K Tamanho original` em `1376×768`, e `4K Aprimorada` pode não iniciar download dependendo do plano).

---

## 3. Referências Limpas e Câmera Isométrica Elevada

- **Não anexar captura com HUD ou moldura escura (`blindtuner_style_ref.jpg` inteiro):** o upscaler `2K Aprimorada` pode vazar elementos da HUD (roda cromática, botões) ou vinheta escura para o rodapé da imagem gerada.
- **Não anexar `arthur.jpg` (nível dos olhos `0°`, 4 vistas) quando o objetivo for ângulo do jogo ou 5 vistas:** ele puxa a câmera para o nível dos olhos (personagem alto/reto) e tende a travar o gerador em 4 vistas em vez de 5.
- **Prática recomendada:** usar um **recorte limpo apenas do sprite no ângulo do jogo** (salvo apenas na pasta temporária `scratch/` da conversa, nunca dentro de `art_in/` ou do repositório) e explicitar no prompt:
  - **Câmera isométrica 2:1 elevada olhando de cima (`~35°`)**, com topo da boina e dos ombros visíveis de cima e proporções compactas estilo RPG (`chibi-RPG`), igual ao personagem sobre o ladrilho no cenário de referência;
  - **Bengala firmemente conectada à mão** (sem fresta de magenta, para não dividir a silhueta em duas figuras);
  - **Aba da boina** projetada `2–4` blocos à direita nas vistas `3/4 costas` e `costas`.

---

## 4. Artefato Conhecido do Upscaler `2K Aprimorada` e Calibração para Móveis (`--kind prop`)

- **Moldura fina nas bordas externas (`2–3 px`):** quando o fundo `#FF00FF` sai muito limpo (`sigma ≈ 1.48`), o upscaler `2K Aprimorada` do Flow costuma escurecer levemente os 2–3 px externos das bordas inferior e direita. Isso já é tratado em `background.py:drop_edge_frame` e reutilizado em `check_raw.py`, `common.py:_subject_box`, `cli.py:_probe_row` e `prop.py`.
- **Checagem de borda em `prop.py`:** móveis inteiros próximos à borda (ex.: 4–10 px de margem nativa intacta) podem mapear para a linha `r0 = 0` após `snap_to_grid`; por isso `prop.py` valida corte pela borda na imagem cheia (`EDGE_PX = 2` sem moldura fina), alinhado ao `check_raw.py`.
- **Busca livre de grade em móveis isométricos `2:1`:** um único móvel isométrico tem poucos ciclos horizontais (passos `2:1` dobram o passo em X vs. Y), ficando abaixo de `Z_FREE = 10.0` em X mesmo com grade quadrada nítida. `grid.py` aceita grade `free` confirmada quando os blocos são quadrados (`|bx/by - 1| <= 0.03`), `edge_ratio >= 1.35` nos dois eixos, `max(z) >= 6.0`, `min(z) >= 3.5` e `z_x + z_y >= 11.0`, mantendo a reprovação de ruído e grades não quadradas; `check_raw.py:has_mixed_scales` exige `>= 2` janelas boas concordando na checagem de meio-bloco.
- **Referências para móveis (`--kind prop`):**
  - Gerar em **`16:9` (`2752×1536`)** em vez de `1:1` para evitar deriva de fase e manter o alinhamento próximo da grade `grossa` (`240×134`).
  - Usar recortes `1.0×` da cena limpa sem HUD (`01_01_a.jpg`, sem resize e sem texto) centralizados num card escuro `#212129` (`800×800`) para que o Flow não trate a referência como inpainting de fundo.
  - Ancorar estilo/fundo magenta em um móvel neutro já gerado sem personagem (ex.: `dresser.jpg` para peças grandes, `radio.jpg` para peças finas/pequenas como `coat_rack` e `blanket_folded`), evitando `arthur_sheet5.jpg` ou móveis grandes atrás de peças finas (que podem deixar fantasma).
- **Regra do contrato:** nunca editar a imagem bruta à mão para passar no `check-raw`.

---

## 4b. Ciclo de caminhada (`arthur_walk_e`) no Flow

- **Gatilho de imagem:** sem a primeira linha `Generate ONE IMAGE (NOT a video) using Nano Banana 2.1, aspect ratio 16:9 (2752x1536), 2K resolution.` o agente do Flow só responde em texto e nenhuma imagem nasce.
- **Referência de 5 vistas puxa 5 figuras:** anexar `arthur_sheet5.jpg` inteira faz o Flow devolver 5 colunas (ou 4 + uma mão/bengala fantasma). Recorte de pose única em canvas 1:1 muda o estilo (corpo esguio, calça azul-acinzentada).
- **O que funciona para manter estilo e grade:** referência `2752x1536` com **4 colunas** montada a partir das figuras de `arthur_sheet5.jpg` sem redimensionar, deslocadas por múltiplos inteiros de `bx` (mesma fase de grade) e validada com `check-raw --views 4` (`OK`). Usar só a vista lateral direita repetida 4x (`arthur_e4_ref.jpg`) preserva o estilo exato.
- **Limite conhecido:** contato A e contato B têm silhueta quase igual em perfil; o modelo copia a pose 1 na pose 3 e repete a pose 2 na 4, mesmo descrevendo pernas por perto/longe, tom mais escuro ou posição na tela. Os passos também saem curtos. Não depender da IA para a alternância das pernas: usar a receita `walk_from_idle` (rig procedural) ou gerar cada pose em pedido separado.
- **Upload no runner CDP:** clicar `Fazer upload de mídia` com `Runtime.evaluate` + `userGesture: true` abre o seletor de arquivo de forma confiável; clique de mouse sintético às vezes não dispara `Page.fileChooserOpened`.

---

## 5. Python no Sandbox (Windows + `pyenv`)

- No Windows dentro do sandbox, o shim `python` do `pyenv` pode falhar com `No global/local python version has been set yet`.
- Quando isso ocorrer, invocar diretamente o executável do ambiente com as dependências (`Pillow`, `numpy`, `scipy`, `websockets`):
  `C:\Users\danil\.pyenv\pyenv-win\versions\3.13.5\python.exe`
