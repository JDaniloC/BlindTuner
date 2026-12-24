<h1 align="center">BlindTuner</h1>

<p align="center">
  <em>Um jogo musical e de acessibilidade que inverte a lógica da afinação: em vez de afinar para tocar, você toca para encontrar o caminho.</em>
</p>

<p align="center">
  <img src="https://img.shields.io/badge/Engine-Godot%204.6-478CBF?style=for-the-badge&logo=godotengine&logoColor=white" alt="Godot 4.6">
  <img src="https://img.shields.io/badge/Tests-GUT-success?style=for-the-badge" alt="Testes com GUT">
</p>

<p align="center">
  <img src=".github/menu.png" alt="Menu principal, com o rádio e o botão Começar" width="250">
  <img src=".github/jogo.png" alt="O Sr. Arthur no quarto, com a roda de notas e as ações" width="250">
  <img src=".github/aula.png" alt="Um caminho entre objetos até o piano" width="250">
</p>

---

## 💡 Sobre o projeto

Normalmente afinamos nossos instrumentos para tocar música. **E se invertêssemos essa ordem?**

No **BlindTuner**, você acompanha o **Sr. Arthur**, um violoncelista idoso que está perdendo a visão. Cada fase é uma música e cada nota é uma direção: o jogador ouve a frase, repete as notas e assim atravessa a casa, o bairro e a estação. Errar faz Arthur esbarrar ou tropeçar.

---

## 🎮 Como se joga

<p align="center">
  <img src=".github/cena.png" alt="Abertura de uma fase, com a história e a música" width="250">
  <img src=".github/fim.png" alt="Fim de fase, com o objeto da cena e três estrelas" width="250">
</p>

- **Roda de notas:** de Dó a Sol, cada nota aponta para uma das oito direções. Sol♯, Lá, Lá♯ e Si são as ações Usar, Pegar, Correr e Pular.
- **Ouvir mais, ver menos:** a ajuda visual diminui ao longo da campanha.
- **Três estrelas:** Memória Resgatada (chegar), Ouvido Fino (afinar de primeira) e Passo Firme (não esbarrar).
- **Som:** piano e violoncelo gravados; o violão e as alturas contínuas são sintetizados. Créditos das gravações em [`godot/assets/som/CREDITOS.md`](godot/assets/som/CREDITOS.md).
- **Acessibilidade:** esquemas de cores com alto contraste, anúncios falados e navegação por teclado e controle.

---

## 🚀 Como executar

Requer Godot 4.6.

```bash
# Abrir no editor
godot --editor --path godot

# Jogar
godot --path godot

# Rodar os testes (GUT)
godot --headless --path godot -s "res://addons/gut/gut_cmdln.gd" -gdir="res://tests" -gexit
```

A arte é processada por [`tools/pixelpipe`](tools/pixelpipe/README.md).

---

## 🏛️ Versão original

O BlindTuner nasceu como um protótipo mobile em React Native + Expo. Ele saiu da árvore atual e continua no histórico do git.

---

## 👥 Equipe e Créditos

Desenvolvido com carinho por:
- [José Danilo](http://github.com/jdaniloc)
- [Sofia Melo](https://github.com/Sofiamdl)
- [Caio Barreto](https://github.com/CaiolBarreto)
- [Pedro Queiroz](https://github.com/pccql)
- [Alex Damascena](https://github.com/apfdamascena)
- [Marcos André](https://github.com/MarcosND)
