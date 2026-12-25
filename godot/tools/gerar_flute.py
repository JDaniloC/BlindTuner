"""Gera assets/som/flute/<midi>.wav da flauta transversal, de Dó4 a Si5 (MIDI 60 a 83).

A flauta não tem as notas abaixo de Dó4 nesta fonte; nenhum WAV é transposto para inventá-las (no
jogo, abaixo do Dó4 o AudioManager toca a mesma nota na oitava de cima).

Amostras: Philharmonia Orchestra, arquivos flute_<nota>_15_piano_normal.mp3 (sopro normal, 1,5 s,
piano: é o conjunto completo com menos vibrato e volume mais parado), obtidas do espelho
<https://github.com/skratchdot/philharmonia-samples>, que declara CC BY-SA 3.0; os WAVs derivados
seguem a mesma licença.
Sem vibrato artificial, emenda nem reverberação: é a gravação, só recortada, afinada e com o volume igualado.

A afinação e o medidor de altura são os das cordas, importados de gerar_cordas.py: primeiro um ajuste
constante; se a altura escorrega ao longo da nota, compensa-se só a deriva lenta (o vibrato fica).
Uso: python -E gerar_flute.py <pasta_das_amostras> <pasta_de_saida>
(-E e não -I: o -I tira a pasta do script do caminho de importação.)
"""
import subprocess
import sys
import wave
from pathlib import Path

import numpy as np

from gerar_cordas import LIMITE_CENTS, NOMES, SR, afinar, desvio_autocorrelacao, desvios

FAIXA = (60, 83)
# Onde a gravação da própria nota é ruim: nota -> nota gravada usada no lugar, transposta um semitom.
# Mi5 (76): o som falha no ataque (cai 15 dB entre 0,1 e 0,2 s).
# Sol5 (79): o som afunda 6,7 dB aos 0,26 s e a altura cai 12 cents; no toque de 0,6 s soa como dois
# pulsos. A do Sol#5, baixada, oscila 3,1 dB, como a vizinha de cima oscila sozinha.
# Si5 (83): muito sopro (os harmônicos só 15,7 dB acima do resto; nas vizinhas, 27 dB ou mais).
TROCAS = {76: 75, 79: 80, 83: 82}


def passa_altas(x, corte=100.0):
    """Tira o que está abaixo de `corte` Hz, sem atraso de fase. As pontas são espelhadas antes do filtro,
    para uma gravação que começa ou acaba fora do zero não ganhar um degrau."""
    n = min(len(x) - 1, SR // 5)
    y = np.concatenate((2 * x[0] - x[n:0:-1], x, 2 * x[-1] - x[-2: -n - 2: -1]))
    razao = (np.fft.rfftfreq(len(y), 1 / SR) / corte) ** 8
    return np.fft.irfft(np.fft.rfft(y) * razao / (1 + razao), len(y))[n: n + len(x)]


def ler(caminho, razao=1.0):
    """A gravação em mono e limpa; `razao` transpõe (com o filtro de reamostragem do ffmpeg).

    Dois defeitos do material saem aqui. O mp3 traz 24 ms de silêncio do codificador antes da gravação e até
    54 ms depois, e ela começa e acaba num degrau (estalo): as margens cortam as sobras com os degraus.
    E há um ronco de 13 a 24 Hz (até 6 dB abaixo do total no Dó#4), que o ganho ampliaria e que entraria
    na conta do volume: o passa-altas o tira sem tocar na flauta (Dó4 = 262 Hz).
    """
    filtro = f"asetrate={round(SR * razao)},aresample={SR}"
    raw = subprocess.run(["ffmpeg", "-v", "error", "-i", str(caminho), "-ac", "1", "-ar", str(SR), "-af", filtro,
                          "-f", "f32le", "-"], capture_output=True, check=True,
                         stdin=subprocess.DEVNULL, timeout=60).stdout
    x = np.frombuffer(raw, np.float32).astype(float)
    x = passa_altas(x[int(0.025 / razao * SR): len(x) - int(0.060 / razao * SR)])
    inicio = int(np.argmax(np.abs(x) > 0.05 * np.abs(x).max()))
    x = x[max(0, inicio - 300):]
    # Fora o silêncio do fim: depois do último trecho de 10 ms a menos de 40 dB do mais forte.
    n = SR // 100
    rms = np.sqrt((x[: len(x) // n * n].reshape(-1, n) ** 2).mean(axis=1))
    return x[: (len(rms) - int(np.argmax(rms[::-1] > 0.01 * rms.max())) + 1) * n]


def arquivo(midi):
    return f"flute_{NOMES[midi % 12]}{midi // 12 - 1}_15_piano_normal.mp3"


def main():
    origem, destino = Path(sys.argv[1]), Path(sys.argv[2])
    destino.mkdir(parents=True, exist_ok=True)
    fora, pior, pior_controle = [], 0.0, 0.0
    for midi in range(FAIXA[0], FAIXA[1] + 1):
        base = TROCAS.get(midi, midi)
        alvo = 440 * 2 ** ((midi - 69) / 12)
        som, variacao = afinar(ler(origem / arquivo(base), 2 ** ((midi - base) / 12))[: int(3.2 * SR)], alvo)
        som = som * 0.12 / np.sqrt((som[:SR] ** 2).mean())
        som *= min(1.0, 0.95 / np.abs(som).max())
        entrada = int(0.005 * SR)
        som[:entrada] *= np.linspace(0, 1, entrada)
        cauda = min(int(0.15 * SR), len(som))
        som[-cauda:] *= np.linspace(1, 0, cauda)
        pcm = (som * 32767).astype("<i2")
        with wave.open(str(destino / f"{midi}.wav"), "wb") as w:
            w.setnchannels(1)
            w.setsampwidth(2)
            w.setframerate(SR)
            w.writeframes(pcm.tobytes())
        # Mede o que foi de fato gravado.
        gravado = pcm.astype(float) / 32767
        d, controle = desvios(gravado, alvo), desvio_autocorrelacao(gravado, alvo)
        pior = max(pior, max(map(abs, d)))
        pior_controle = max(pior_controle, abs(controle))
        if max(map(abs, d)) > LIMITE_CENTS:
            fora.append(midi)
        print(f"{midi} {arquivo(base)} {len(pcm) / SR:.2f} s  correção variou {variacao:4.1f}"
              f"  desvio {d[0]:+.1f} {d[1]:+.1f} {d[2]:+.1f}  autocorrelação {controle:+.1f}", flush=True)
    print(f"maior desvio: {pior:.2f} cents (controle por autocorrelação: {pior_controle:.2f})")
    if fora:
        sys.exit(f"fora de ±{LIMITE_CENTS} cents: {fora}")


if __name__ == "__main__":
    main()
