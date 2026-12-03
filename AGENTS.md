# BlindTuner: instruções para agentes

## Arte

- Para QUALQUER tarefa de arte (sprite, cenário, Arthur, ladrilho, lote), use a skill `blindtuner-art-batch` em `.agents/skills/blindtuner-art-batch/`. Leia o `SKILL.md` antes de gerar qualquer imagem.
- Nunca grave direto em godot/assets/sprites. A saída do pipeline vai só para `godot/assets/sprites/pipeline/`, e quem grava lá é a ferramenta.
- Nunca abra `blindtuner_video` como raiz do workspace: a pasta contém um `.env`. Copie só o que for preciso para `art_in/` (ignorado pelo git).
- O pipeline vive em `tools/pixelpipe`. Rode `python -m pixelpipe --help` dentro dessa pasta antes de qualquer subcomando.
- Você nunca marca um asset como `approved` nem escreve `waiver`: só o dono faz isso.
- UI e HUD não fazem parte do pipeline de arte.
- Nunca leia nem copie arquivos `.env`.
