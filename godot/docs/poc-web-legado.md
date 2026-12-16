# Ideias da prova de conceito web (`poc-web/`), removida em 2026-12-16

A pasta `poc-web/` (TypeScript + PixiJS + Vite) era um port derivado do Godot e foi removida a pedido do dono: o runtime oficial é o Godot (decisão de 2026-11-28 em `project_state.md`). Quase tudo que ela fazia já existe no jogo. Esta nota guarda só o que **não** existe no Godot e pode valer a pena trazer. É a seção "Diferido / Futuro" dela: nada aqui está planejado nem decidido.

A última versão com a pasta é o commit `89ca3b9`. Para ler qualquer arquivo citado:

```bash
git show 89ca3b9:poc-web/src/render/visionOverlay.ts
```

## 1. Simulador de baixa visão com quatro condições

Arquivos: `poc-web/src/render/visionOverlay.ts` (filtros e desenho), `poc-web/index.html` linhas 264-270 (seletor). Todo desenho é centrado na posição do personagem na tela; `m` abaixo é o menor lado da tela.

| Condição | Filtro sobre a tela | Desenho por cima |
|---|---|---|
| Catarata | `blur(3.8px) contrast(0.68) sepia(0.24) brightness(1.04)` | nenhum |
| Degeneração macular | `contrast(0.92) blur(0.8px)` | escotoma central: círculo de raio `0,16·m`, gradiente radial `rgba(20,16,24,0.96)` em 0, `rgba(28,22,34,0.85)` em 0,55, `rgba(40,32,45,0.35)` em 0,85, transparente em 1 |
| Glaucoma em túnel | nenhum | raio-base `0,22·m`; raio do túnel = base · (1 + clareza_de_movimento · 0,25), ou seja, abre até 25% quando o personagem anda; raio externo = túnel + `0,35·m`; gradiente radial de `0,4·túnel` até o externo: `rgba(10,8,14,0)` em 0, `rgba(10,8,14,0.25)` em 0,35, `rgba(10,8,14,0.78)` em 0,7, `rgba(8,6,12,0.94)` em 1 |
| Retinopatia diabética | `contrast(0.85) blur(1.5px)` | 5 manchas escuras ao redor do foco, em px (deslocamento x, y, raio): (-70, -50, 35), (90, -30, 42), (-40, 80, 38), (80, 70, 48), (10, -90, 30); cada uma com gradiente radial `rgba(15,10,12,0.92)` em 0, `rgba(25,18,20,0.6)` em 0,7, transparente em 1 |

No Godot hoje: nenhuma das quatro existe como condição selecionável. O que há é visão por fase (`godot/shaders/vision_impairment.gdshader` e `godot/scripts/VisionImpairmentOverlay.gd`): foco circular centrado no personagem, com vinheta e desfoque periférico que se abre ao andar (parecido com o túnel do glaucoma); cone frontal com `cone_motion_boost_deg`; desfoque com dessaturação em tom quente (parecido com a catarata); escuridão; blackout. Não há escotoma central nem manchas de retinopatia. Como a lore diz que o Sr. Arthur tem retinopatia, as manchas da retinopatia são a mais interessante das ideias.

A captura de tela do simulador de glaucoma ligado está em `.github/vision_simulation.png` no commit `89ca3b9`; para extrair: `git show 89ca3b9:.github/vision_simulation.png > vision_simulation.png`.

## 2. Leitura de afinação em cents

Arquivo: `poc-web/src/input/pitchScroll.ts` linhas 207-214. Ao arrastar o braço do violoncelo, a tela mostrava o desvio em relação à nota mais próxima:

```
cents = round(1200 · log2(freq_atual / freq_da_nota))
Lá (A4)
430 Hz  -40¢
```

O Hz mostrado era arredondado; os cents saíam da frequência exata. O Godot mostra o nome e o Hz da nota alvo (`NotePanel`, Pista 0 e 1), mas não tem leitura ao vivo do que o dedo está produzindo no braço e, portanto, nem o desvio em cents. Combina com a ideia do jogo de inverter a lógica da afinação.

## 3. Fanfarra de vitória

Arquivo: `poc-web/src/audio/audioEngine.ts` linhas 399-446 (`playVictoryFanfare`).

- Arpejo C3 (130,81 Hz), G3 (196,00), E4 (329,63), C5 (523,25), uma nota a cada 120 ms; ondas alternando serra e triângulo; envelope de 0,01 a 0,35 em 80 ms e queda exponencial até 0,001 em 1,2 s.
- Dois sinos senoidais: 1046,5 Hz aos 0,45 s e 1318,51 Hz aos 0,60 s; envelope de 0,01 a 0,25 em 10 ms e queda exponencial até 0,001 em 0,85 s.

No Godot a tela de vitória não tem fanfarra: só toca o earcon "confirm" de 60 ms (varredura de 440 para 880 Hz, `godot/scripts/AccessibleAnnouncer.gd`) e, com o narrador ligado, lê o resumo.

## 4. Reverb de madeira do violoncelo (resposta ao impulso)

Arquivo: `poc-web/src/audio/audioEngine.ts` linhas 77-114 (`_generateCelloWoodIR`). Um impulso estéreo de 45 ms para um `ConvolverNode`: soma de quatro modos senoidais do corpo do instrumento, cada um com decaimento `exp(-t · f / Q)`, mais ruído de ataque `0,15 · exp(-220 · t)`; tudo multiplicado por `exp(-85 · t)` e por 0,55. O canal direito sai multiplicado por 0,95 (0,8 nas 9 primeiras amostras, `i ≤ 8`).

| Modo | Frequência (Hz) | Q | Peso |
|---|---|---|---|
| Ar (A0) | 108 | 6,0 | 0,85 |
| Tampo de abeto (B1) | 212 | 7,5 | 1,00 |
| Dipolo | 510 | 5,0 | 0,65 |
| Cavalete | 1950 | 4,0 | 0,40 |

O Godot já tem as mesmas quatro frequências como filtros biquad (`godot/scripts/AcousticSynth.gd`, com Q de 4,5, 5,0, 3,8 e 2,8, diferentes dos da tabela), mas não tem convolução.

## Também ficou só no histórico

- Seis citações do Sr. Arthur exibidas na tela de vitória (campo `storyQuote` em `poc-web/src/core/campaign.ts`, mostradas por `poc-web/src/ui/victoryModal.ts`) e o título "Capítulo 1: O Despertar da Memória" (campo `chapter`, anunciado ao iniciar a fase). São do enredo antigo (Arthur como luthier), já substituído pelo roteiro oficial (`godot/scripts/Roteiro.gd`); servem no máximo como referência de tom.
- As capturas de tela da versão web: `.github/web_gameplay.png`, `.github/vision_simulation.png`, `poc-web/poc_web_showcase.png`, `poc-web/poc_web_hd_showcase.png` e `poc-web/poc_web_tuning_showcase.png`. Para extrair uma: `git show 89ca3b9:<caminho> > arquivo.png`.
