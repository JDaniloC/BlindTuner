"""Gera assets/som/cello/<midi>.wav: o cello aprovado (sala, vibrato de 3,8 Hz), de Dó3 a Si5.

Amostras: karoryfer-bigcat.cello (CC0), arquivos sus/<nota>_mf_d.wav, de C2 a C5 na numeração do
banco, que é uma oitava abaixo da do jogo (o C3 dele é o Dó central).
Uso: python -I gerar_cello.py <pasta_das_amostras> <pasta_de_saida>
"""
import sys
import wave
from pathlib import Path

import numpy as np

sys.path.insert(0, str(Path(__file__).resolve().parent))
from gerar_piano import SR, SR_JOGO, SEGUNDOS, carregar, sala  # noqa: E402


def altura(x):
    """Frequência do trecho sustentado, por autocorrelação."""
    s = x[SR // 2 : SR // 2 + 16384]
    a = np.fft.irfft(np.abs(np.fft.rfft(s, 1 << 17)) ** 2)
    lag = np.arange(SR // 1200, SR // 55)
    melhor = lag[a[lag] > 0.9 * a[lag].max()][0]
    while a[melhor + 1] > a[melhor]:
        melhor += 1
    e, c, d = a[melhor - 1 : melhor + 2]
    return SR / (melhor + 0.5 * (e - d) / (e - 2 * c + d))


def vibrato(n, razao, hz=3.8, cents=11):
    """Posições de leitura na amostra: a transposição, mais o vibrato que entra aos poucos."""
    t = np.arange(n) / SR_JOGO
    fundo = cents * np.clip((t - 0.25) / 0.6, 0, 1)
    pos = np.cumsum(razao * 2 ** (fundo * np.sin(2 * np.pi * hz * t) / 1200))
    return pos - pos[0]


def main():
    origem, destino = Path(sys.argv[1]), Path(sys.argv[2])
    destino.mkdir(parents=True, exist_ok=True)
    banco = {}
    for f in origem.glob("*_mf_d.wav"):
        x = carregar(f)
        hz = altura(x)
        midi = int(round(69 + 12 * np.log2(hz / 440)))
        banco[midi] = (x, hz)
    for midi in range(48, 84):
        base = min(banco, key=lambda m: abs(m - midi))
        assert abs(base - midi) <= 2, f"falta amostra perto do midi {midi}"
        src, hz = banco[base]
        # Afina pela altura medida, não pelo nome do arquivo.
        razao = 440 * 2 ** ((midi - 69) / 12) / hz * SR / SR_JOGO
        n = int(SEGUNDOS * SR_JOGO)
        pos = vibrato(n, razao)
        assert pos[-1] < len(src), f"amostra curta para o midi {midi}"
        som = np.interp(pos, np.arange(len(src)), src)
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
    print("amostras em", sorted(banco), "->", 84 - 48, "notas")


if __name__ == "__main__":
    main()
