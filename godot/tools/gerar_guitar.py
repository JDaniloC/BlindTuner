"""Gera <midi>.wav do violão de náilon em dedilhado normal, de Dó3 (48) a Si5 (83).

Amostras: Philharmonia Orchestra, arquivos guitar_<nota>_very-long_<dinâmica>_normal.mp3, obtidas
do espelho <https://github.com/skratchdot/philharmonia-samples>, que declara
CC BY-SA 3.0; os WAVs derivados seguem a mesma licença.
A gravação só é filtrada (grave abaixo da fundamental: ronco da sala), recortada no dedilhado,
afinada e com o volume igualado (com os picos segurados onde passariam de 0,95). Sem vibrato
artificial nem reverberação.

O nome do arquivo baixado só serve para escolher a gravação: a altura de cada uma é MEDIDA, e é
dela que saem a transposição e o nome do WAV. Nota sem gravação própria na lista vem da vizinha
(até 2 semitons; as de TROCAS, até 4).

A afinação é ao cent: primeiro um ajuste constante; se a altura escorrega ao longo da nota,
compensa-se só a deriva lenta.

O medidor de altura é próprio (pesado pela amplitude, porque o dedilhado cai depressa); só a
reamostragem vem de gerar_cordas.py.

Uso: python -E gerar_guitar.py <pasta_das_amostras> <pasta_de_saida>
"""
import subprocess
import sys
import wave
from pathlib import Path

import numpy as np

from gerar_cordas import SR, reamostrar

FAIXA = (48, 83)
# Forte no grave e no médio, como as cordas. No agudo entra o piano do Ré#5 (o forte dele é curto,
# 1,3 s). O Ré5 e o Mi5, forte e piano, ficam de fora: até 0,3-0,45 s a nota cai 13 a 20 dB e
# depois volta 8 a 12 dB, como um segundo toque. Por isso o Dó#5 sai do Si4, e Ré5, Mi5 e Fá5 saem do
# Ré#5. O Sol#5 forte fica de fora porque o estalo dele é 15 vezes o corpo da nota; o Sol5 forte é o
# único Sol5 gravado.
FORTE = "C3 Cs3 D3 Ds3 E3 F3 Fs3 G3 Gs3 A3 As3 B3 C4 Cs4 D4 Ds4 E4 F4 Fs4 G4 Gs4 A4 As4 B4 G5".split()
PIANO = "Ds5".split()
# Lá#5 e Si5: perto deles só há o Dó6, que acaba em 0,7 s, metade das vizinhas. Saem do Sol5 (1,3 s),
# três e quatro semitons acima.
TROCAS = {82: 79, 83: 79}
# Segundos depois do dedilhado em que a nota tem de acabar. F4: há um clique aos 2,0 s. Ds5: dali em
# diante a corda já está abaixo do chiado da gravação (-55 dBFS), e só ele soaria.
ATE = {"F4": 1.95, "Ds5": 1.9}
# O jogo toca 0,6 s de uma nota e até o fim nas longas: a altura tem de estar certa no ataque,
# nesses 0,6 s e na nota inteira.
TRECHOS = ((0.0, 0.3), (0.0, 0.6), (0.0, 9.0))
ALVO_CENTS = 1.0
LIMITE_CENTS = 2.0
JANELA, AVANCO, PASSO = 2048, 64, 256
DURACAO_MAXIMA = 3.2
RMS_DO_PRIMEIRO_SEGUNDO = 0.11  # o do piano gravado, que também decai; a 0,12 (cordas) o violão sobrava
PICO_MAXIMO = 0.95


def decodificar(caminho, corte, razao=1.0):
    """A gravação em mono, sem o que está abaixo de `corte` Hz; `razao` transpõe."""
    filtro = f"highpass=f={corte}:p=2,highpass=f={corte}:p=2,asetrate={round(SR * razao)},aresample={SR}"
    cru = subprocess.run(["ffmpeg", "-v", "error", "-i", str(caminho), "-ac", "1", "-ar", str(SR), "-af", filtro,
                          "-f", "f32le", "-"], capture_output=True, check=True,
                         stdin=subprocess.DEVNULL, timeout=60).stdout
    return np.frombuffer(cru, np.float32).astype(float)


def no_dedilhado(x):
    """`x` a partir de poucos milissegundos antes do dedilhado, entrando sem estalo."""
    n, h = 132, 22
    env = np.sqrt(np.array([(x[i:i + n] ** 2).mean() for i in range(0, len(x) - n, h)]))
    cruza = i = int(np.argmax(env > 0.25 * env.max()))
    while i > 0 and env[i - 1] > 0.03 * env.max() and (cruza - i) * h < 0.015 * SR:
        i -= 1
    y = x[max(0, i * h - int(0.002 * SR)):].copy()
    entrada = int(0.002 * SR)
    y[:entrada] *= 0.5 - 0.5 * np.cos(np.pi * np.arange(entrada) / entrada)
    return y


def yin(x, fmin=55, fmax=1500, w=4096):
    """f0 de um trecho e quão periódico ele é (0: perfeito)."""
    tmax = int(SR / fmin) + 2
    x = np.pad(x[:w + tmax], (0, max(0, w + tmax - len(x))))
    n = 1 << 15
    cruz = np.fft.irfft(np.conj(np.fft.rfft(x[:w], n)) * np.fft.rfft(x, n), n)[:tmax]
    acum = np.concatenate(([0], np.cumsum(x ** 2)))
    d = acum[w] + (acum[w:w + tmax] - acum[:tmax]) - 2 * cruz
    dn = np.ones(tmax)
    dn[1:] = d[1:] * np.arange(1, tmax) / np.maximum(np.cumsum(d[1:]), 1e-20)
    tmin = int(SR / fmax)
    abaixo = np.where(dn[tmin:-1] < 0.12)[0]
    if len(abaixo):
        k = abaixo[0] + tmin
        while k + 1 < tmax - 1 and dn[k + 1] < dn[k]:
            k += 1
    else:
        k = int(np.argmin(dn[tmin:-1])) + tmin
    e, c, g = dn[k - 1:k + 2]
    return SR / (k + (0.5 * (e - g) / (e - 2 * c + g) if e - 2 * c + g else 0)), c


def altura_medida(caminho):
    """Número MIDI, com fração, do que a gravação de fato toca."""
    y = no_dedilhado(decodificar(caminho, 70))
    achadas = [yin(y[i:]) for i in range(int(0.03 * SR), int(0.6 * SR), 2048)]
    boas = [hz for hz, q in achadas if q < 0.2] or [min(achadas, key=lambda p: p[1])[0]]
    return 69 + 12 * float(np.log2(np.median(boas) / 440))


def quadros(x, alvo):
    """Instante, altura (cents em relação a `alvo` Hz) e amplitude dos quadros que soam.

    A altura de um quadro é o consenso (mediana ponderada) da fase dos primeiros harmônicos: um que
    destoa não arrasta o resultado.
    """
    janela, n = np.hanning(JANELA), np.arange(JANELA)
    ks = np.array([k for k in range(1, 7) if k <= 4 or alvo * k <= 2000])
    base = np.exp(-2j * np.pi * np.outer(alvo * ks, n) / SR)
    avanco = np.exp(-2j * np.pi * alvo * ks * AVANCO / SR)
    t, cents, energia = [], [], []
    for i in range(0, len(x) - JANELA - AVANCO, PASSO):
        a, b = base @ (x[i:i + JANELA] * janela), base @ (x[i + AVANCO:i + AVANCO + JANELA] * janela)
        peso = np.sqrt(np.abs(a))
        if peso.sum() == 0:
            continue
        fase = np.angle(b * np.conj(a) * avanco)
        c = 1200 * np.log2(np.clip(1 + fase * SR / (2 * np.pi * AVANCO * alvo * ks), 0.5, 2))
        ordem = np.argsort(c)
        acumulado = np.cumsum(peso[ordem])
        t.append((i + JANELA / 2) / SR)
        cents.append(c[ordem][np.searchsorted(acumulado, acumulado[-1] / 2)])
        energia.append((x[i:i + JANELA] ** 2).mean())
    t, cents, energia = np.array(t), np.array(cents), np.array(energia)
    soa = energia >= 0.001 * energia.max()  # até 30 dB abaixo do ataque: a cauda do dedilhado ainda se ouve
    return t[soa], cents[soa], np.sqrt(energia[soa])


def desvios(x, alvo):
    """A altura média, em cents, em cada um dos TRECHOS, pesada pela amplitude: o dedilhado cai
    depressa, e sem o peso a cauda baixa esconderia a altura do que se ouve."""
    t, c, a = quadros(x, alvo)
    return [float(np.average(c[m], weights=a[m])) for m in ((t >= de) & (t <= ate) for de, ate in TRECHOS)]


def desvio_autocorrelacao(x, alvo, janela=4096):
    """Controle independente do medidor: o pico da autocorrelação, de 0,03 a 1 s."""
    h = np.hanning(janela)
    atenuacao = np.correlate(h, h, "full")[janela - 1:]
    lag = np.arange(int(8 * SR / alvo / 1.04), int(8 * SR / alvo * 1.04) + 2)
    x = np.pad(x, (0, max(0, janela + 2048 - len(x))))
    piso = 0.05 * max((x[i:i + janela] ** 2).mean() for i in range(0, len(x) - janela, 1024))
    res = []
    for i in range(int(0.03 * SR), min(SR, len(x)) - janela, 1024):
        s = x[i:i + janela]
        if (s ** 2).mean() < piso:
            continue
        a = np.fft.irfft(np.abs(np.fft.rfft(s * h, 4 * janela)) ** 2, 32 * janela)
        v = a[lag] / np.interp(lag / 8, np.arange(janela), atenuacao)
        k = int(np.clip(np.argmax(v), 1, len(v) - 2))
        e, c, d = v[k - 1:k + 2]
        res.append(1200 * np.log2(8 * SR / (lag[k] + 0.5 * (e - d) / (e - 2 * c + d)) / alvo))
    return float(np.mean(res)) if res else float("nan")


def deriva_lenta(t, c, a, instantes, janela=0.25):
    """A altura média em janela de 0,25 s (pesada pela amplitude), em cada instante pedido."""
    centros = np.arange(t[0] + janela / 4, max(t[0] + janela / 4, t[-1] - janela / 4) + 0.01, 0.02)
    media = []
    for g in centros:
        w = a * np.where(np.abs(t - g) < janela / 2, 0.5 + 0.5 * np.cos(2 * np.pi * (t - g) / janela), 0)
        media.append((w * c).sum() / w.sum() if w.sum() else 0.0)
    return np.interp(instantes, centros, media)


def afinar(x, alvo):
    """`x` afinado em `alvo` Hz, a correção constante e quanto ela variou ao longo da nota."""
    instantes = np.arange(int(len(x) * 1.05)) / SR
    correcao = np.zeros(len(instantes))
    y = x
    for _ in range(3):  # o ajuste constante e os refinos dele
        if max(map(abs, desvios(y, alvo))) <= ALVO_CENTS:
            return y, float(correcao[0]), 0.0
        correcao -= desvios(y, alvo)[1]
        y = reamostrar(x, correcao[:len(x)])
    constante = float(correcao[0])
    for _ in range(6):  # a nota escorrega: compensa a deriva lenta
        if max(map(abs, desvios(y, alvo))) <= ALVO_CENTS:
            break
        t, c, a = quadros(y, alvo)
        correcao[:len(x)] -= deriva_lenta(t, c, a, instantes[:len(x)])
        y = reamostrar(x, correcao[:len(x)])
    return y, constante, float(np.ptp(correcao[:len(x)]))


def aparar(y):
    """Até onde a nota soa (no máximo DURACAO_MAXIMA), saindo em cosseno até zero."""
    passo = SR // 100
    env = np.sqrt(np.array([(y[i:i + passo] ** 2).mean() for i in range(0, len(y) - passo, passo)]))
    fim = (np.where(env > env.max() * 10 ** (-48 / 20))[0][-1] + 1) * passo
    som = y[:min(fim, int(DURACAO_MAXIMA * SR))].copy()
    cauda = min(int(0.25 * SR), len(som) // 3)
    som[-cauda:] *= 0.5 + 0.5 * np.cos(np.pi * np.arange(1, cauda + 1) / cauda)
    return som


def limitar(som):
    """Segura só os picos acima de PICO_MAXIMO (1,5 ms de antecipação, 30 ms de volta)."""
    ganho = np.minimum(1.0, PICO_MAXIMO / np.maximum(np.abs(som), 1e-9))
    antes = int(0.0015 * SR)
    ganho = np.array([ganho[i:i + 2 * antes].min() for i in range(len(ganho))])
    volta = np.exp(-1 / (0.03 * SR))
    for i in range(1, len(ganho)):
        ganho[i] = min(ganho[i], 1 - (1 - ganho[i - 1]) * volta)
    suave = np.hanning(antes)
    ganho = np.convolve(np.pad(ganho, (antes, antes), mode="edge"), suave / suave.sum(), mode="same")[antes:-antes]
    return som * ganho


def gravar(caminho, pcm):
    with wave.open(str(caminho), "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes(pcm.tobytes())


def banco_de(origem):
    """{midi medido: (arquivo, midi com fração)} das gravações escolhidas."""
    banco = {}
    for dinamica, notas in (("forte", FORTE), ("piano", PIANO)):
        for nota in notas:
            f = origem / f"guitar_{nota}_very-long_{dinamica}_normal.mp3"
            medido = altura_medida(f)
            midi = round(medido)
            assert abs(medido - midi) < 0.45 and midi not in banco, f"{f.name}: altura medida {medido:.2f}"
            banco[midi] = (f, medido)
    return banco


def main():
    origem, destino = Path(sys.argv[1]), Path(sys.argv[2])
    destino.mkdir(parents=True, exist_ok=True)
    banco = banco_de(origem)
    fora, pior, pior_controle = [], 0.0, 0.0
    for midi in range(FAIXA[0], FAIXA[1] + 1):
        base = TROCAS.get(midi, min(sorted(banco), key=lambda m: abs(m - midi)))
        assert abs(base - midi) <= (4 if midi in TROCAS else 2), f"falta gravação perto do midi {midi}"
        arquivo, medido = banco[base]
        alvo = 440 * 2 ** ((midi - 69) / 12)
        corte = round(min(0.7 * 440 * 2 ** ((medido - 69) / 12), 180))
        x = no_dedilhado(decodificar(arquivo, corte, 2 ** ((midi - base) / 12)))
        ate = ATE.get(arquivo.name.split("_")[1], DURACAO_MAXIMA + 0.3) / 2 ** ((midi - base) / 12)
        som, constante, variacao = afinar(x[:int(ate * SR)], alvo)
        som = aparar(som)
        som *= RMS_DO_PRIMEIRO_SEGUNDO / np.sqrt((som[:SR] ** 2).mean())
        excesso = 20 * np.log10(max(np.abs(som).max() / PICO_MAXIMO, 1.0))
        if excesso > 0:
            som = limitar(som)
        som *= min(1.0, PICO_MAXIMO / np.abs(som).max())
        pcm = np.round(som * 32767).astype("<i2")
        gravar(destino / f"{midi}.wav", pcm)
        # Mede o que foi de fato gravado.
        with wave.open(str(destino / f"{midi}.wav"), "rb") as w:
            gravado = np.frombuffer(w.readframes(w.getnframes()), "<i2").astype(float) / 32767
        d, controle = desvios(gravado, alvo), desvio_autocorrelacao(gravado, alvo)
        pior = max(pior, max(map(abs, d)))
        pior_controle = max(pior_controle, abs(controle))
        if max(map(abs, d)) > LIMITE_CENTS:
            fora.append(midi)
        silencio = 1000 * np.argmax(np.abs(gravado) > 0.05 * np.abs(gravado).max()) / SR
        print(f"{midi} {arquivo.name.replace('_very-long', '').replace('_normal.mp3', ''):22s} "
              f"{midi - base:+d} st  ajuste {constante:+5.1f} (variou {variacao:4.1f})  "
              f"desvio {d[0]:+.1f} {d[1]:+.1f} {d[2]:+.1f}  autocorrelação {controle:+5.1f}  "
              f"{len(gravado) / SR:4.2f} s  rms {np.sqrt((gravado[:SR] ** 2).mean()):.3f}  "
              f"pico {np.abs(gravado).max():.2f} (limitou {excesso:.1f} dB)  ataque {silencio:4.1f} ms  "
              f"pontas {pcm[0]} {pcm[-1]}", flush=True)
    print(f"maior desvio: {pior:.2f} cents (controle por autocorrelação: {pior_controle:.2f})")
    if fora:
        sys.exit(f"fora de ±{LIMITE_CENTS} cents: {fora}")


if __name__ == "__main__":
    main()
