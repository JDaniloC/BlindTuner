# Créditos de som

Piano: **Salamander Grand Piano V3**, de Alexander Holm, licença [CC BY 3.0](https://creativecommons.org/licenses/by/3.0/).
<https://github.com/sfzinstruments/SalamanderGrandPiano>

Modificações: notas recortadas, transpostas em até um semitom, com reverberação e volume igualado (`godot/tools/gerar_piano.py`).

Cello: amostras da **Philharmonia Orchestra** (<https://philharmonia.co.uk/resources/sound-samples/>), obtidas pelo espelho <https://github.com/skratchdot/philharmonia-samples>, que declara [CC BY-SA 3.0](https://creativecommons.org/licenses/by-sa/3.0/); os arquivos derivados em `cello/` seguem a mesma licença.

Violino: amostras da **Philharmonia Orchestra**, obtidas da cópia do acervo no Internet Archive, <https://archive.org/details/philharmonicorchestrasamples>, que declara [CC BY-SA 4.0](https://creativecommons.org/licenses/by-sa/4.0/); os arquivos derivados em `violin/` seguem a mesma licença. (O espelho do GitHub não tem o violino; o `cello.zip` dessa cópia é idêntico, arquivo por arquivo, ao do espelho.)

Flauta e violão: amostras da **Philharmonia Orchestra**, obtidas do mesmo espelho do cello, <https://github.com/skratchdot/philharmonia-samples>, que declara [CC BY-SA 3.0](https://creativecommons.org/licenses/by-sa/3.0/); os arquivos derivados em `flute/` e `guitar/` seguem a mesma licença.

Modificações (flauta): notas recortadas, sem o ronco abaixo de 100 Hz, afinadas ao cent, com o volume igualado; Mi5, Sol5 e Si5 saem da gravação vizinha, transposta um semitom (`godot/tools/gerar_flute.py`).

Modificações (violão): notas recortadas no dedilhado, sem o ronco abaixo da fundamental, afinadas ao cent, transpostas em até um tom (Lá#5 e Si5, do Sol5, em três e quatro semitons), com o volume igualado e os picos segurados (`godot/tools/gerar_guitar.py`). No jogo, na flauta e no violão, uma altura entre duas notas toca a gravação mais próxima com a velocidade ajustada; abaixo do Dó4 a flauta toca a mesma nota na oitava de cima.

Modificações (cello e violino): notas recortadas, afinadas ao cent (com a deriva lenta compensada), transpostas em até um tom e com o volume igualado (`godot/tools/gerar_cordas.py`). No jogo, uma altura entre duas notas toca a gravação mais próxima com a velocidade ajustada.

Modificações (flauta, cello e violino), para sustentar as notas longas: depois do começo da própria gravação, cada arquivo traz um trecho em laço montado com pedaços do miolo dela, emendados e no mesmo volume (`godot/tools/laco.py`). Piano e violão não têm laço: decaem sozinhos.
