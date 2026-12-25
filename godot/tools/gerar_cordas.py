"""Gera assets/som/<instrumento>/<midi>.wav das cordas em arco normal: o cello aprovado, de Dó3 a Si5,
e o violino, do Sol3 (a corda mais grave) ao Si5 das partituras do Suzuki.

Amostras: Philharmonia Orchestra, arquivos <instrumento>_<nota>_<duração>_<dinâmica>_arco-normal.mp3.
Sem vibrato artificial nem reverberação: é a gravação, só recortada, afinada e com o volume igualado, e
com o trecho em laço de laco.py para sustentar as notas longas.

A afinação é ao cent, para as comas (21,5 cents) valerem também entre notas diferentes: primeiro um
ajuste constante; se a altura escorrega ao longo da nota, compensa-se só a deriva lenta (o vibrato fica).
Uso: python -E gerar_cordas.py <cello|violin> <pasta_das_amostras> <pasta_de_saida>
(-E e não -I: o -I tira a pasta do script do caminho de importação.)
"""
import subprocess
import sys
from pathlib import Path

import numpy as np

import laco

SR = 44100
FAIXAS = {"cello": (48, 83), "violin": (55, 83)}
NOMES = ["C", "Cs", "D", "Ds", "E", "F", "Fs", "G", "Gs", "A", "As", "B"]
# Onde a primeira opção de `escolher` é ruim: (instrumento, nota) -> (nota gravada, arquivo).
# Mi3 do cello: o "1_forte" escorrega 12 cents, demora a atacar e o volume oscila; este é o mais estável.
# Lá5 do violino: nas gravações de Lá5 os harmônicos discordam em até 6 cents (a altura fica ambígua);
# o Sol#5 transposto um semitom não tem isso.
TROCAS = {("cello", 52): (52, "cello_E3_15_piano_arco-normal.mp3"),
          ("violin", 81): (80, "violin_Gs5_15_forte_arco-normal.mp3")}
# O jogo toca 0,6 s de uma nota e até o fim nas longas: a altura tem de estar certa nos três trechos.
TRECHOS = ((0.06, 0.6), (0.06, 1.0), (0.06, 9.0))
ALVO_CENTS = 1.0
LIMITE_CENTS = 1.5
# Medidor de altura: quadros curtos, para o vibrato não borrar os harmônicos.
JANELA, AVANCO, PASSO = 1536, 64, 256


def ler(caminho, razao=1.0):
    """A gravação em mono; `razao` transpõe (com o filtro de reamostragem do ffmpeg)."""
    filtro = f"asetrate={round(SR * razao)},aresample={SR}"
    raw = subprocess.run(["ffmpeg", "-v", "error", "-i", str(caminho), "-ac", "1", "-ar", str(SR), "-af", filtro,
                          "-f", "f32le", "-"], capture_output=True, check=True,
                         stdin=subprocess.DEVNULL, timeout=60).stdout
    x = np.frombuffer(raw, np.float32).astype(float)
    inicio = int(np.argmax(np.abs(x) > 0.05 * np.abs(x).max()))
    return x[max(0, inicio - 300):]


def quadros(x, alvo):
    """Instante e altura (cents em relação a `alvo` Hz) dos quadros que soam.

    A altura de um quadro é o consenso (mediana ponderada) da fase dos primeiros harmônicos: um que
    destoa, como o fundamental com uma corda solta vibrando por simpatia, não arrasta o resultado.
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
    soa = energia >= 0.05 * energia.max()
    return t[soa], cents[soa]


def desvios(x, alvo):
    """A altura média, em cents, em cada um dos TRECHOS."""
    t, c = quadros(x, alvo)
    return [float(c[(t >= de) & (t <= ate)].mean()) for de, ate in TRECHOS]


def desvio_autocorrelacao(x, alvo, janela=4096):
    """Controle independente do medidor: o pico da autocorrelação, de 0,06 a 1 s."""
    h = np.hanning(janela)
    atenuacao = np.correlate(h, h, "full")[janela - 1:]
    lag = np.arange(int(8 * SR / alvo / 1.04), int(8 * SR / alvo * 1.04) + 2)
    piso = 0.05 * max((x[i:i + janela] ** 2).mean() for i in range(0, len(x) - janela, 1024))
    res = []
    for i in range(int(0.06 * SR), min(SR, len(x)) - janela, 1024):
        s = x[i:i + janela]
        if (s ** 2).mean() < piso:
            continue
        a = np.fft.irfft(np.abs(np.fft.rfft(s * h, 4 * janela)) ** 2, 32 * janela)
        v = a[lag] / np.interp(lag / 8, np.arange(janela), atenuacao)
        k = int(np.clip(np.argmax(v), 1, len(v) - 2))
        e, c, d = v[k - 1:k + 2]
        res.append(1200 * np.log2(8 * SR / (lag[k] + 0.5 * (e - d) / (e - 2 * c + d)) / alvo))
    return float(np.mean(res))


def reamostrar(x, cents):
    """`x` com a altura mudada de `cents[i]` na amostra i (interpolação sinc de 32 pontos)."""
    passo = 2 ** (cents / 1200)
    pos = np.concatenate(([0.0], np.cumsum(passo[:-1])))
    pos = pos[pos < len(x) - 1]
    k = np.arange(-15, 17)
    saida = np.empty(len(pos))
    for a in range(0, len(pos), 16384):
        p = pos[a:a + 16384]
        i = p.astype(int)
        d = k - (p - i)[:, None]
        h = np.sinc(d) * np.i0(8 * np.sqrt(np.clip(1 - (d / 16) ** 2, 0, 1))) / np.i0(8)
        saida[a:a + len(p)] = (x[np.clip(i[:, None] + k, 0, len(x) - 1)] * h).sum(axis=1)
    return saida


def deriva_lenta(t, c, instantes, janela=0.35):
    """A altura sem o vibrato (média em janela de ~2 ciclos), em cada instante pedido."""
    centros = np.arange(t[0] + janela / 4, max(t[0] + janela / 4, t[-1] - janela / 4) + 0.01, 0.03)
    media = []
    for g in centros:
        w = np.where(np.abs(t - g) < janela / 2, 0.5 + 0.5 * np.cos(2 * np.pi * (t - g) / janela), 0)
        media.append((w * c).sum() / w.sum())
    return np.interp(instantes, centros, media)


def afinar(x, alvo):
    """`x` afinado em `alvo` Hz, e quantos cents a correção variou de um ponto a outro (0: constante)."""
    instantes = np.arange(int(len(x) * 1.05)) / SR
    correcao = np.zeros(len(instantes))
    y = x
    for _ in range(3):  # o ajuste constante e os refinos dele
        if max(map(abs, desvios(y, alvo))) <= ALVO_CENTS:
            return y, float(np.ptp(correcao))
        correcao -= desvios(y, alvo)[1]
        y = reamostrar(x, correcao[:len(x)])
    for _ in range(6):  # a nota escorrega: compensa a deriva lenta
        if max(map(abs, desvios(y, alvo))) <= ALVO_CENTS:
            break
        t, c = quadros(y, alvo)
        correcao[:len(x)] -= deriva_lenta(t, c, instantes[:len(x)])
        y = reamostrar(x, correcao[:len(x)])
    return y, float(np.ptp(correcao[:len(x)]))


def entrada_suave(som):
    """O mp3 salta do silêncio do codificador para o som por volta de 6,8 ms: um estalo."""
    logo = np.abs(som[int(0.0065 * SR):int(0.0085 * SR)]).max()
    if logo <= max(0.03, 0.3 * np.abs(som[:int(0.1 * SR)]).max()):
        return som
    ini, fim = int(0.006 * SR), int(0.020 * SR)
    ganho = np.zeros(fim)
    ganho[ini:] = 0.5 - 0.5 * np.cos(np.pi * np.arange(fim - ini) / (fim - ini))
    som = som.copy()
    som[:fim] *= ganho
    return som


def escolher(pasta, instrumento, midi):
    nota = f"{NOMES[midi % 12]}{midi // 12 - 1}"
    for dur in ("1", "15", "05"):
        for dinamica in ("forte", "mezzo-forte", "mezzo-piano", "piano"):
            f = pasta / f"{instrumento}_{nota}_{dur}_{dinamica}_arco-normal.mp3"
            if f.exists():
                return f
    return None


def main():
    instrumento, origem, destino = sys.argv[1], Path(sys.argv[2]), Path(sys.argv[3])
    grave, agudo = FAIXAS[instrumento]
    destino.mkdir(parents=True, exist_ok=True)
    banco = {m: f for m in range(36, 96) if (f := escolher(origem, instrumento, m))}
    fora, pior, pior_controle = [], 0.0, 0.0
    for midi in range(grave, agudo + 1):
        base = min(banco, key=lambda m: abs(m - midi))
        assert abs(base - midi) <= 2, f"falta gravação perto do midi {midi}"
        arquivo = banco[base]
        if (instrumento, midi) in TROCAS:
            base, nome = TROCAS[instrumento, midi]
            arquivo = origem / nome
        alvo = 440 * 2 ** ((midi - 69) / 12)
        som, variacao = afinar(ler(arquivo, 2 ** ((midi - base) / 12))[: int(3.2 * SR)], alvo)
        som = som * 0.12 / np.sqrt((som[:SR] ** 2).mean())
        som *= min(1.0, 0.95 / np.abs(som).max())
        cauda = min(int(0.15 * SR), len(som))
        som[-cauda:] *= np.linspace(1, 0, cauda)
        som = entrada_suave(som)
        pcm, inicio, fim = laco.preparar((som * 32767).astype("<i2"), midi, instrumento)
        laco.gravar(destino / f"{midi}.wav", pcm, inicio, fim, midi)
        # Mede o que foi de fato gravado.
        gravado = pcm.astype(float) / 32767
        d, controle = desvios(gravado, alvo), desvio_autocorrelacao(gravado, alvo)
        pior = max(pior, max(map(abs, d)))
        pior_controle = max(pior_controle, abs(controle))
        if max(map(abs, d)) > LIMITE_CENTS:
            fora.append(midi)
        print(f"{midi} {arquivo.name} correção variou {variacao:4.1f}  desvio {d[0]:+.1f} {d[1]:+.1f} {d[2]:+.1f}"
              f"  autocorrelação {controle:+.1f}")
    print(f"maior desvio: {pior:.2f} cents (controle por autocorrelação: {pior_controle:.2f})")
    if fora:
        sys.exit(f"fora de ±{LIMITE_CENTS} cents: {fora}")


if __name__ == "__main__":
    main()
