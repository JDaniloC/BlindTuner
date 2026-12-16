<p align="center">
  <img src=".github/godot_gameplay.png" alt="BlindTuner - Godot 4 Gameplay Isométrico" width="850">
</p>

<h1 align="center">BlindTuner</h1>

<p align="center">
  <em>Um jogo musical e de acessibilidade que inverte a lógica da afinação: descubra notas, frequências e caminhos através do som, cores inclusivas e ecolocalização.</em>
</p>

<p align="center">
  <img src="https://img.shields.io/badge/Engine-Godot%204-478CBF?style=for-the-badge&logo=godotengine&logoColor=white" alt="Godot 4">
  <img src="https://img.shields.io/badge/Tests-GUT-success?style=for-the-badge" alt="Tests Status">
</p>

---

## 💡 Sobre o Projeto

Normalmente afinamos nossos instrumentos para tocar música usando afinadores eletrônicos ou aplicativos. **E se invertêssemos essa ordem?**

No **BlindTuner**, você acompanha a rotina do **Sr. Arthur**, um violoncelista idoso com baixa visão, navegando por sua casa através de estímulos sonoros, afinação contínua de cordas e pistas visuais de alto contraste. O jogador precisa reconhecer alturas, navegar por ângulos sonoros de 360° e desviar de obstáculos diários guiando-se pela escuta e pela bengala tátil.

---

## 🖼️ Versão Godot 4

O projeto ativo em `godot/` reimagina a experiência como um jogo isométrico 2.5D com renderização em pixel art detalhada, simulação de física acústica e suíte com mais de 500 testes automatizados.

### Gameplay e Sistema de Notas (Godot 4)
<p align="center">
  <img src=".github/godot_gameplay.png" alt="Cena de jogo no Godot 4 com piano roll e indicadores de afinação" width="800">
</p>

- **Controle de 12 Semitons / 360°**: Mapeamento harmônico onde cada semitom aponta em uma direção do espaço isométrico.
- **Áudio Sintético PCM**: Síntese procedural sem estalos, envoltória contínua e microtons.
- **Acessibilidade e Contraste**: Motor de cálculo de distância de cor que garante conformidade WCAG AAA em todos os esquemas cromáticos (Clássico, Pedagógico e Alto Contraste).

### Cômodos e Level Design
<p align="center">
  <img src=".github/godot_rooms.png" alt="Visão dos cômodos isométricos: Quarto, Banheiro e Sala de Estar" width="800">
</p>

---

## 🚀 Como Executar

### Versão Godot (`godot/`)
Requer Godot 4.3+:

```bash
# Abrir no editor
godot --path godot

# Executar a suíte de testes GUT via linha de comando
godot --headless --path godot -s "res://addons/gut/gut_cmdln.gd" -gdir="res://tests" -gexit
```

---

## 🏛️ Versão Legada (`blindturner/`)

O protótipo original mobile desenvolvido em React Native + Expo encontra-se preservado na pasta `blindturner/` como registro histórico do projeto.

<p align="center">
  <img src=".github/practice.png" alt="BlindTuner protótipo original" width="400">
</p>

---

## 👥 Equipe e Créditos

Desenvolvido com carinho por:
- [José Danilo](http://github.com/jdaniloc)
- [Sofia Melo](https://github.com/Sofiamdl)
- [Caio Barreto](https://github.com/CaiolBarreto)
- [Pedro Queiroz](https://github.com/pccql)
- [Alex Damascena](https://github.com/apfdamascena)
- [Marcos André](https://github.com/MarcosND)
