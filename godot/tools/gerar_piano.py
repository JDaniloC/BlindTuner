"""Gera assets/som/piano/<midi>.wav: o "piano sala" aprovado, uma gravação por nota de Dó3 a Si5.

Amostras: Salamander Grand Piano V3, de Alexander Holm (CC BY 3.0), arquivos <nota>v8.flac.
Uso: python -I gerar_piano.py <pasta_das_amostras> <pasta_de_saida>
"""
import subprocess
import sys
import wave
from pathlib import Path

import numpy as np

SR = 44100
SR_JOGO = 32000
SEGUNDOS = 3.2
SEMI = {"C": 0, "D": 2, "D#": 3, "F#": 6, "A": 9}


def carregar(caminho):
    raw = subprocess.run(["ffmpeg", "-v", "error", "-i", str(caminho), "-f", "f32le", "-ac", "1", "-ar", str(SR), "-"],
                         capture_output=True, check=True, stdin=subprocess.DEVNULL, timeout=60).stdout
    x = np.frombuffer(raw, np.float32).astype(float)
    inicio = max(0, int(np.argmax(np.abs(x) > 0.01 * np.abs(x).max())) - 200)
    return x[inicio:]


def sala(x):
    """A reverberação do áudio que o dono aprovou."""
    rng = np.random.default_rng(7)
    n = int(1.4 * SR)
    t = np.arange(n) / SR
    ir = rng.standard_normal((n, 2))[:, 0] * np.exp(-t / 0.28)
    ir[: int(0.012 * SR)] = 0
    ir = np.convolve(ir, np.ones(6) / 6, "same")
    ir /= np.sqrt((ir ** 2).sum())
    m = 1 << int(np.ceil(np.log2(len(x) + n)))
    out = 0.45 * np.fft.irfft(np.fft.rfft(x, m) * np.fft.rfft(ir, m), m)[: len(x)]
    return out + x


def main():
    origem, destino = Path(sys.argv[1]), Path(sys.argv[2])
    destino.mkdir(parents=True, exist_ok=True)
    banco = {}
    for f in origem.glob("*v8.flac"):
        nome = f.name[: -len("v8.flac")]
        banco[12 * (int(nome[-1]) + 1) + SEMI[nome[:-1]]] = carregar(f)
    for midi in range(48, 84):
        base = min(banco, key=lambda m: abs(m - midi))
        assert abs(base - midi) <= 1, f"falta amostra perto do midi {midi}"
        src = banco[base]
        razao = 2 ** ((midi - base) / 12) * SR / SR_JOGO
        n = int(SEGUNDOS * SR_JOGO)
        som = np.interp(np.arange(n) * razao, np.arange(len(src)), src)
        molhado = sala(np.interp(np.arange(int(n * SR / SR_JOGO)) * SR_JOGO / SR, np.arange(n), som))
        som = np.interp(np.arange(n) * SR / SR_JOGO, np.arange(len(molhado)), molhado)
        som *= 0.11 / np.sqrt((som[:SR_JOGO] ** 2).mean())
        som *= min(1.0, 0.9 / np.abs(som).max())
        cauda = int(0.3 * SR_JOGO)
        som[-cauda:] *= np.linspace(1, 0, cauda)
        with wave.open(str(destino / f"{midi}.wav"), "wb") as w:
            w.setnchannels(1)
            w.setsampwidth(2)
            w.setframerate(SR_JOGO)
            w.writeframes((som * 32767).astype("<i2").tobytes())
    print(84 - 48, "notas")


if __name__ == "__main__":
    main()
