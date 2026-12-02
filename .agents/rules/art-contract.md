---
trigger: glob
globs: ["godot/assets/sprites/**", "art_in/**"]
description: Contrato de arte do BlindTuner (regras inegociáveis para sprites e lotes)
---

# Contrato de arte (inegociável)

1. Use a skill `blindtuner-art-batch` para qualquer trabalho aqui; leia o `SKILL.md` primeiro.
2. Nunca grave direto em `godot/assets/sprites`: só o pipeline (`python -m pixelpipe run`) grava em `godot/assets/sprites/pipeline/`.
3. Imagem nova: peça 2K (K maiúsculo), fundo `#FF00FF` chapado, um sujeito por imagem; copie para `art_in/<lote>/raw/` e rode `check-raw` com o `--kind`/`--views` certos (ver a skill) antes de `run`.
4. Se `check-raw` responder `REGENERAR`, gere de novo; não contorne a validação.
5. Adereços e móveis em isométrico 2:1 verdadeiro (26,57°), não 30°.
6. Nunca marque `approved` nem escreva `waiver`: só o dono aprova.
7. Não abra `blindtuner_video` como raiz do workspace (contém `.env`); nunca leia `.env`.
8. Não sobrescreva nem edite assets, cenas ou scripts existentes; não crie `.agents/workflows/` (deprecado).
