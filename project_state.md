# BlindTuner — Estado do Projeto (`project_state.md`)

> Controle persistente de decisões, hipóteses, pendências e escopo do projeto (seguindo o protocolo do *Manual de Técnicas para Criação de Jogos com IA*).

- **Fase Atual:** Pré-produção final (contratos de estilo e história definidos, runtime oficial travado; preparando Vertical Slice).
- **Último Checkpoint:** `2026-12-03` — Marco 2 (`lote01`: 8 móveis do quarto em `godot/assets/sprites/pipeline/furniture/` + pivô `footprint_center` + contact sheet aprovada visualmente pelo dono) concluído; integrando piso e móveis no Godot.
- **Runtime Oficial:** `[DECISÃO]` **Godot 4 (`godot/`)** — escolhido pela facilidade de implementar tiles/sprites isométricos `2:1`, shaders 2D (cone frontal e apagão `0%`), suíte GUT existente e **compilação/exportação nativa para Android e iOS** (além de Desktop e Web).

---

## 1. Aprovado (`[DECISÃO]`)

- `2026-11-28` — **Runtime Oficial Único:** **Godot 4** (`godot/`). A versão web em `poc-web/` não será promovida a produto paralelo, ficando apenas como referência descartável de protótipos.
- `2026-11-28` — **Protagonista & Elenco:** Sr. Arthur (cortes geométricos *Storybook C* + traje *Maestro B* + boina tweed e óculos escuros da *Cena 3*), Helena, Seu Alberto, Dona Rosa, Mimi e Piu-Piu.
- `2026-11-28` — **Tabuleiro & Direção Visual:** Pixel Art / Storybook Geométrico em projeção isométrica `2:1` com ladrilhos chanfrados claros estilo *Habbo / Tibia* (hierarquia 60–30–10 e restrições negativas em [docs/style.md](docs/style.md)).
- `2026-11-28` — **HUD Aberta v3 (Cartolina & Partitura):** Sem card envolvente gigante; barra superior fina flutuante; **roda cromática no canto inferior esquerdo**; **4 botões de ação circulados individualmente no canto inferior direito**.
- `2026-11-28` — **Eixo Principal de Dificuldade:** Retirada gradual das pistas visuais (nome da nota → Hz → cor/ícone → só som), apoiada esteticamente pelo cone de visão frontal no Ato II.
- `2026-12-03` — **Clímax na Estação de Trem (`[DECISÃO]`):** Confirmado o embarque da orquestra de **trem** no Ato III (Arthur cruza a estação às cegas até a porta do vagão).
- `2026-11-29` — **Roteiro Oficial Completo:** História de Arthur (maestro aposentado) e Helena consolidada em [docs/story.md](docs/story.md) (atrito inicial e turnê da orquestra no Ato I; descoberta e cancelamento no Ato I/II; amolecimento gradual no bairro e ligação ao regente no Ato II; clímax na **estação de trem** no Ato III com **0% de visão do cenário** e **tempo limitado**).
- `2026-12-04` — **Fonte de verdade da campanha:** [docs/story.md](docs/story.md). Onde `godot/scripts/LevelCatalog.gd` divergir (os capítulos 1–3 ainda seguem o enredo anterior), vale o roteiro.

---

## 2. Hipóteses a Validar (`[HIPÓTESE]`)

- **H1 — Navegação com 0% de Visibilidade + Cronômetro (Clímax 3.3):** Verificar em playtest real se o jogador consegue se orientar apenas pelo som (com retrato mínimo + cronômetro) dentro do tempo limite sem frustração injusta.
- **H2 — Ritmo e Duração das Cenas:** Ajustar contagem de notas, BPM exato e bilhetes curtos em cartolina após medir o tempo médio por passo na Vertical Slice.

---

## 3. Pendências Bloqueadoras (`[PENDÊNCIA]`)

1. **Prototipar HUD do Cronômetro (Cena 3.3):** Desenhar conceito visual compacto do relógio/chamada de embarque em cartolina para o clímax sem visão.
2. **Model Sheet Multiângulo Neutro do Sr. Arthur e Helena:** Gerar referência neutra antes dos sprite sheets de animação no Godot 4.
3. **Título da Campanha (`[PENDÊNCIA]`):** Definir o título oficial da campanha (o jogo se chama **BlindTuner**).

### Implementado (movido das pendências)

- `2026-12-02` — **Pipeline Real de Pixel Art em Lote (`§6.9`):** implementado em `tools/pixelpipe` (README em `tools/pixelpipe/README.md`; spec em `docs/superpowers/specs/2026-12-01-pixel-art-pipeline-design.md`). Paleta `blindtuner_v1` congelada (80 cores). Saídas em `godot/assets/sprites/pipeline/` com `manifest.json`: folha do Arthur 64x64 (5 linhas), atlas de piso (`floor_wood_atlas_64x32.png`) e **8 móveis do quarto (Marco 2, `lote01`)** com pivô `footprint_center` e contact sheet aprovada visualmente pelo dono (status `candidate` aguardando aprovação formal/`waiver` do dono). **Clímax na Estação de Trem** aprovado em `2026-12-03`.

---

## 4. Fora do Escopo Atual (`[FORA DO ESCOPO]`)

- Manter código de produção duplicado em `poc-web/` para novas features narrativas ou visuais.
- Produção em lote de todas as 10 fases antes da validação da 1ª fatia jogável no Godot 4.
- Projeto legado React Native `blindturner/` (removido do repositório).

---

## 5. Próxima Ação

1. Integrar `feat/arthur-no-quarto` (depois de o dono testar bengalada, pegar e tropeço).
2. Protótipo da **H1** (cena às cegas com cronômetro), incluindo o conceito da **HUD do Cronômetro**.
3. Depois: alinhar o `LevelCatalog` ao [docs/story.md](docs/story.md). O título definitivo continua pendente.
