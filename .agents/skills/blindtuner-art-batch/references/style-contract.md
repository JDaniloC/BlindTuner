# Contrato visual

Fonte de verdade: `docs/style.md` (§4 regras de pixel art isométrico, §8 restrições negativas). Este arquivo resume só o que a geração precisa.

## Paleta `blindtuner_v1` (80 cores, congelada)

8 slots de sistema fixos + 72 cores livres, que saem do agrupamento das imagens aprovadas. A paleta está congelada (`frozen`): qualquer mudança vira `blindtuner_v2`. Todo pixel opaco do asset final pertence à paleta.

| token | hex | uso |
| --- | --- | --- |
| `outline_espresso` | `#1A120C` | contorno de 1 bloco |
| `background_void` | `#1B1821` | fundo do jogo |
| `hud_cardstock` | `#F5EFE4` | papel/partitura, miolo da bengala |
| `hud_staff_line` | `#D8CFC0` | pauta |
| `accent_tactile_cyan` | `#00E5FF` | destaque tátil |
| `accent_acoustic_amber` | `#FFD27A` | destaque acústico |
| `danger_blocked` | `#E11D48` | bloqueio/perigo |
| `cane_red` | `#B9414B` | faixas da bengala |

O magenta `#FF00FF` é só a cor de fundo do pedido (chave); ele nunca entra na paleta nem no asset.

## Regras visuais

- Pixel art em blocos quadrados de tamanho uniforme; contorno de 1 bloco em `#1A120C`.
- Sombreamento em degraus (2 a 3 tons por material), sem gradiente e sem antialiasing.
- Iluminação neutra e uniforme (sem luz dramática, sem brilho amarelado genérico).
- Alfa só 0 ou 255 no resultado; sem halo claro na borda.
- Móveis e adereços em isométrico 2:1 verdadeiro (26,57°), não 30° (a arte antiga do vídeo veio de 30°).
- Arthur: quadro 64x64, bengala de 3 px (contorno + miolo + contorno) com miolo `#F5EFE4` e faixas `cane_red` a cada cerca de 6 px; boina com aba direcional visível em todas as vistas, inclusive de costas.
- Piso: ladrilho 64x32, losango de 1024 px opacos.

## Proibido (negativos)

- Fundo que não seja magenta chapado; chão, sombra projetada, texto, UI ou moldura na imagem.
- Mais de um sujeito por imagem; sujeito cortado pela borda ou com margem < 15%.
- Blur, mistura de tamanhos de pixel, antialiasing, gradiente, halo branco na borda.
- Estética cyberpunk/neon; neblina branca opaca ou esfera preta para simular perda de visão.
- Vetor/SVG improvisado no lugar de pixel art.
- Cor como único canal de informação onde há pista visual.
- Mecânicas de combate, inventário ou UI de RPG.
