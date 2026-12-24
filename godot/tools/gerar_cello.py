"""Gera assets/som/cello/<midi>.wav: o cello aprovado (arco normal), de Dó3 a Si5.

Amostras: Philharmonia Orchestra, arquivos cello_<nota>_<duração>_<dinâmica>_arco-normal.mp3.
Sem vibrato artificial nem reverberação: é a gravação, só recortada, afinada e com o volume igualado.
Uso: python -I gerar_cello.py <pasta_das_amostras> <pasta_de_saida>
"""
import subprocess
import sys
import wave
from pathlib import Path

import numpy as np

SR = 44100
NOMES = ["C", "Cs", "D", "Ds", "E", "F", "Fs", "G", "Gs", "A", "As", "B"]


def ler(caminho, razao=1.0):
    """A gravação em mono; `razao` transpõe (com o filtro de reamostragem do ffmpeg)."""
    filtro = f"asetrate={round(SR * razao)},aresample={SR}"
    raw = subprocess.run(["ffmpeg", "-v", "error", "-i", str(caminho), "-ac", "1", "-ar", str(SR), "-af", filtro,
                          "-f", "f32le", "-"], capture_output=True, check=True,
                         stdin=subprocess.DEVNULL, timeout=60).stdout
    x = np.frombuffer(raw, np.float32).astype(float)
    inicio = int(np.argmax(np.abs(x) > 0.05 * np.abs(x).max()))
    return x[max(0, inicio - 300):]


def desvio(x, alvo):
    """Quantos semitons a gravação está de `alvo` Hz, procurando só perto dele."""
    s = x[int(0.15 * SR):][:16384]
    a = np.fft.irfft(np.abs(np.fft.rfft(s, 1 << 17)) ** 2)
    lag = np.arange(int(SR / alvo / 1.06), int(SR / alvo * 1.06) + 2)
    k = int(lag[np.argmax(a[lag])])
    e, c, d = a[k - 1 : k + 2]
    return 12 * np.log2(SR / (k + 0.5 * (e - d) / (e - 2 * c + d)) / alvo)


def escolher(pasta, midi):
    nota = f"{NOMES[midi % 12]}{midi // 12 - 1}"
    for dur in ("1", "15", "05"):
        for dinamica in ("forte", "mezzo-forte", "mezzo-piano", "piano"):
            f = pasta / f"cello_{nota}_{dur}_{dinamica}_arco-normal.mp3"
            if f.exists():
                return f
    return None


def main():
    origem, destino = Path(sys.argv[1]), Path(sys.argv[2])
    destino.mkdir(parents=True, exist_ok=True)
    banco = {m: f for m in range(36, 96) if (f := escolher(origem, m))}
    for midi in range(48, 84):
        base = min(banco, key=lambda m: abs(m - midi))
        assert abs(base - midi) <= 2, f"falta gravação perto do midi {midi}"
        erro = desvio(ler(banco[base]), 440 * 2 ** ((base - 69) / 12))
        ajuste = midi - base - (erro if abs(erro) > 0.1 else 0)
        som = ler(banco[base], 2 ** (ajuste / 12))
        som = som[: int(3.2 * SR)].copy()
        som *= 0.12 / np.sqrt((som[:SR] ** 2).mean())
        som *= min(1.0, 0.95 / np.abs(som).max())
        cauda = min(int(0.15 * SR), len(som))
        som[-cauda:] *= np.linspace(1, 0, cauda)
        with wave.open(str(destino / f"{midi}.wav"), "wb") as w:
            w.setnchannels(1)
            w.setsampwidth(2)
            w.setframerate(SR)
            w.writeframes((som * 32767).astype("<i2").tobytes())
        print(midi, banco[base].name, f"ajuste {ajuste:+.2f}")


if __name__ == "__main__":
    main()
