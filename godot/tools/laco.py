"""Prepara o trecho em laço das notas sustentadas (violino, violoncelo e flauta).

As gravações da Philharmonia soam cerca de 1 s e o jogo pede notas mais longas. Cada WAV fica assim:
  [0, x)        a gravação aprovada, amostra por amostra (x fica entre 0,3 e 0,8 s);
  [x, inicio)   a passagem dela para o trecho preparado;
  [inicio, fim) o laço: pedaços do miolo da própria gravação, emendados em fase e no mesmo volume, em
                ordem embaralhada (um trecho curto repetido sozinho pulsaria);
  [fim, ...)    20 ms da volta do laço sumindo, para o arquivo acabar em silêncio.
Os pontos de laço vão no chunk smpl do WAV, que o importador do Godot lê (edit/loop_mode: Detect From
WAV); `fim` é exclusivo, como o Godot o usa. Piano e violão decaem por natureza: não passam por aqui.

Uso: python -E laco.py <pasta assets/som> [violin cello flute]   (quem já tem laço fica como está)
gerar_cordas.py e gerar_flute.py chamam `preparar` e `gravar` ao gerar as gravações.
"""
import struct
import sys
import zlib
from pathlib import Path

import numpy as np

SR = 44100
ALVO_CENTS = 0.8  # o quanto a altura do laço pode fugir da nota
INSTRUMENTOS = ("violin", "cello", "flute")
DURACAO_DO_LACO = 1.2
## A gravação fica como está até X_MAXIMO, ou até onde começa a cair, mas nunca menos que X_MINIMO.
X_MINIMO, X_MAXIMO = 0.33, 0.8
PASSAGEM = 0.2  # do fim da gravação ao começo do laço
CAUDA = 0.02
TIMBRE_MAXIMO_DB = 5.0  # o quanto o miolo pode se afastar do timbre de logo antes do corte
VIBRATO_JANELA = 0.25
VIBRATO_CENTS = 15.0  # altura pico a pico, na janela, a partir da qual o vibrato se ouve


def quadros(x, alvo):
    """O medidor de altura das cordas (importado na hora: gerar_cordas.py também importa este módulo)."""
    import gerar_cordas
    return gerar_cordas.quadros(x, alvo)


def reamostrar(x, cents):
    import gerar_cordas
    return gerar_cordas.reamostrar(x, cents)


def _suavizar(y, segundos):
    """Média móvel com janela de Hann."""
    n = int(segundos * SR) | 1
    janela = np.hanning(n)
    tamanho = len(y) + n - 1
    somado = np.fft.irfft(np.fft.rfft(y, tamanho) * np.fft.rfft(janela / janela.sum(), tamanho), tamanho)
    return somado[n // 2: n // 2 + len(y)]


def volume(x, janela=0.06):
    """RMS em torno de cada amostra."""
    return np.sqrt(np.maximum(_suavizar(x ** 2, janela), 1e-12))


def _primeira(condicao, de, senao):
    achadas = np.flatnonzero(condicao[de:])
    return de + int(achadas[0]) if len(achadas) else senao


def _ultima(condicao, senao):
    """Uma depois da última amostra em que a condição vale."""
    achadas = np.flatnonzero(condicao)
    return int(achadas[-1]) + 1 if len(achadas) else senao


def timbre_ao_longo(x, f0, de, ate):
    """Distância (dB), a cada 256 amostras, entre os harmônicos ali e os de [de, ate): 0 é o mesmo timbre."""
    n, passo = 2048, 256
    ks = [k for k in range(1, 13) if k * f0 < 0.45 * SR]
    base = np.exp(-2j * np.pi * np.outer(np.array(ks) * f0, np.arange(n)) / SR) * np.hanning(n)
    centros = np.arange(n // 2, len(x) - n // 2, passo)
    amp = np.array([np.abs(base @ x[c - n // 2: c + n // 2]) for c in centros])
    db = 20 * np.log10(amp / np.maximum(np.linalg.norm(amp, axis=1, keepdims=True), 1e-9) + 1e-3)
    referencia = np.median(db[(centros >= de) & (centros < ate)], axis=0)
    peso = 10 ** (referencia / 40)  # os harmônicos fortes contam mais
    distancia = (np.abs(db - referencia) * peso).sum(axis=1) / peso.sum()
    return _suavizar(np.interp(np.arange(len(x)), centros, distancia), 0.08)


def trechos(x, f0):
    """(a, corte, b, nível): o miolo que se aproveita é [a, b) e a gravação fica intacta até o corte."""
    e = volume(x)
    nivel = np.percentile(e[int(0.1 * SR): min(int(0.9 * SR), len(x) - int(0.2 * SR))], 80)
    db = 20 * np.log10(e / nivel)
    fim = len(x) - int(0.17 * SR)  # a cauda das gravações some em 0,15 s
    a = _primeira(db >= -3, int(0.1 * SR), int(0.15 * SR))
    # A queda é de vez: um afundamento passageiro, do arco ou do sopro, não conta.
    queda = _ultima(db[:fim] >= -3, fim)
    corte = max(min(queda, int(X_MAXIMO * SR)), int(X_MINIMO * SR))
    while corte > int(X_MINIMO * SR) and db[corte] < -2:
        corte -= 64
    b = min(max(_ultima(db[:fim] >= -7, fim), corte, a + int(0.25 * SR)), fim)
    # Depois que o arco ou o sopro largam, o volume demora a cair mas o timbre já é outro: fica fora.
    longe = timbre_ao_longo(x, f0, max(a, corte - int(0.25 * SR)), corte) > TIMBRE_MAXIMO_DB
    saiu = _primeira(longe[: b], corte, b)
    entrou = _ultima(longe[: max(a, corte - int(0.25 * SR))], a)
    a = max(a, min(entrou, corte - int(0.25 * SR)))
    return a, corte, max(saiu, a + int(0.25 * SR)), nivel


def _correlacoes(fonte, modelo):
    """Correlação normalizada de `modelo` com cada posição de `fonte`."""
    n, tamanho = len(modelo), len(fonte) + len(modelo)
    soma = np.fft.irfft(np.fft.rfft(fonte, tamanho) * np.fft.rfft(modelo[::-1], tamanho), tamanho)[n - 1: len(fonte)]
    energia = np.concatenate(([0.0], np.cumsum(fonte ** 2)))
    energia = energia[n:] - energia[:-n]
    return soma / np.sqrt(np.maximum(energia * np.dot(modelo, modelo), 1e-20))


def cruzar(sai, entra):
    """Passa de `sai` para `entra` sem afundar nem estufar o volume, seja qual for a fase entre eles."""
    t = (np.arange(len(sai)) + 0.5) / len(sai)
    sobe = 0.5 - 0.5 * np.cos(np.pi * t)
    desce = 1 - sobe
    r = np.clip(np.dot(sai, entra) / np.sqrt(max(np.dot(sai, sai) * np.dot(entra, entra), 1e-20)), 0, 1)
    return (sai * desce + entra * sobe) / np.sqrt(sobe ** 2 + desce ** 2 + 2 * r * sobe * desce)


def faixa_do_vibrato(x, alvo):
    """(instantes em s, altura pico a pico em cents) em janelas de VIBRATO_JANELA ao longo de `x`."""
    t, cents = quadros(x, alvo)
    n = int(VIBRATO_JANELA * SR / 256)  # 256: o passo dos quadros de gerar_cordas
    faixa = np.array([np.ptp(cents[i: i + n]) for i in range(len(cents) - n)])
    return t[n // 2: n // 2 + len(faixa)], faixa


def _vibrato_vai_e_vem(volta, alvo):
    """Se, repetindo o laço, o vibrato quase some e volta: a faixa de uma janela é o dobro da de outra."""
    _, faixa = faixa_do_vibrato(np.concatenate((volta, volta, volta[: int(VIBRATO_JANELA * SR)])), alvo)
    pouco, muito = np.percentile(faixa, [5, 95])
    return muito - pouco >= VIBRATO_CENTS and muito >= 2 * pouco


def miolo_parelho(x, alvo):
    """(a, b): a parte do miolo com o vibrato que a nota tem logo antes do corte.

    O músico começa a vibrar no meio da nota. Se no corte já vibra, o miolo começa depois que o
    vibrato entra; se ainda não, o miolo acaba antes dele."""
    a, corte, b, _ = trechos(x, alvo)
    t, faixa = faixa_do_vibrato(x, alvo)
    util = (t >= a / SR) & (t <= b / SR)
    entra = int(t[util][np.argmax(faixa[util] >= 0.5 * faixa[util].max())] * SR)
    minimo = int(0.25 * SR)
    if np.ptp(quadros(x[corte - int(VIBRATO_JANELA * SR): corte], alvo)[1]) >= VIBRATO_CENTS:
        return max(a, min(entra, b - minimo)), b
    return a, max(entra, a + minimo)


def esticar(x, periodo, semente, acerto=0.0, miolo=None):
    """`x` continuado a partir de x[corte] até passar do fim do laço. Devolve (y, corte).

    `acerto` muda a altura do miolo, em cents (só do que vem depois do corte). `miolo` é o (a, b) de
    onde saem os pedaços, no lugar do de `trechos`."""
    a, corte, b, nivel = trechos(x, SR / periodo)
    a, b = miolo or (a, b)
    e = volume(x)
    # Parado no volume de logo antes do corte, sem passar muito da média da nota (o do primeiro segundo,
    # pelo qual as gravações são igualadas): uma nota que cresce não fica mais forte que as outras.
    media = np.sqrt(np.mean(x[:SR] ** 2))
    alvo = float(np.clip(e[corte - int(0.1 * SR): corte].mean(), 0.8 * media, 1.6 * media))
    afinado = x
    if acerto:
        afinado = reamostrar(x, np.full(len(x) + SR // 10, acerto))[: len(x)]
        afinado = np.pad(afinado, (0, len(x) - len(afinado)))
    nivelado = afinado * np.clip(alvo / e, 0.4, 2.5)
    distancia = timbre_ao_longo(x, SR / periodo, max(a, corte - int(0.25 * SR)), corte)
    k = int(np.clip(8 * periodo, 0.035 * SR, 0.06 * SR))
    sorte = np.random.default_rng(semente)
    precisa = corte + int((PASSAGEM + DURACAO_DO_LACO + 0.4) * SR)
    pedacos, pronto = [x[:corte]], corte
    modelo, anterior = x[corte: corte + k], corte
    usos = np.zeros(len(x))
    while pronto < precisa:
        folga = b - a - k
        passo = int(min(sorte.uniform(0.11, 0.2) * SR, 0.7 * folga))
        ultimo = b - passo - k
        nota = _correlacoes(nivelado[a: ultimo + k], modelo)
        inicios = np.arange(a, a + len(nota))
        # Variar: perde ponto quem já foi muito usado e quem recomeça onde o pedaço anterior começou.
        usado = np.concatenate(([0.0], np.cumsum(usos)))
        longe = np.concatenate(([0.0], np.cumsum(distancia)))
        repetido = (usado[inicios + passo] - usado[inicios]) / passo
        outro_timbre = (longe[inicios + passo] - longe[inicios]) / passo
        nota = nota - 0.01 * (repetido - repetido.min()) - 0.04 * (np.abs(inicios - anterior) < 0.03 * SR)
        nota = nota - 0.01 * (outro_timbre - outro_timbre.min())
        picos = np.flatnonzero((nota >= np.roll(nota, 1)) & (nota >= np.roll(nota, -1)) & (nota >= nota.max() - 0.02))
        q = int(inicios[sorte.choice(picos)] if len(picos) else inicios[np.argmax(nota)])
        pedacos.append(cruzar(modelo, nivelado[q: q + k]))
        pedacos.append(nivelado[q + k: q + passo])
        usos[q: q + passo] += 1
        modelo, anterior, pronto = nivelado[q + passo: q + passo + k], q, pronto + passo
    y = np.concatenate(pedacos)
    # O volume do trecho novo vai do que a gravação tinha no corte até o alvo, e fica parado.
    ey = volume(y, 0.08)
    subida = np.clip((np.arange(len(y)) - corte) / (0.2 * SR), 0, 1)
    meta = ey[corte] * (alvo / ey[corte]) ** subida
    ganho = np.clip(meta / ey, 0.7, 1.4)
    entrada = np.clip((np.arange(len(y)) - corte) / (0.03 * SR), 0, 1)
    return y * (1 + entrada * (ganho - 1)), corte


def _montar(x, periodo, semente, acerto, miolo):
    """(y, inicio, fim): `x` com o trecho em laço, que vai de `inicio` até antes de `fim`."""
    y, corte = esticar(x, periodo, semente, acerto, miolo)
    k = int(np.clip(8 * periodo, 0.035 * SR, 0.06 * SR))
    inicio = corte + int(PASSAGEM * SR)
    # O fim é o ponto, perto da duração pedida, onde a onda mais parece com a que vem antes do início.
    meio, margem = inicio + int(DURACAO_DO_LACO * SR), int(0.1 * SR)
    nota = _correlacoes(y[meio - margem - k: meio + margem], y[inicio - k: inicio])
    fim = meio - margem + int(np.argmax(nota))
    y = y[: fim].copy()
    y[fim - k:] = cruzar(y[fim - k:], y[inicio - k: inicio])
    cauda = y[inicio: inicio + int(CAUDA * SR)] * np.linspace(1, 0, int(CAUDA * SR))
    return np.concatenate((y, cauda)), inicio, fim


def com_laco(x, midi, semente):
    """(y, inicio, fim) como em _montar, com o laço na altura da nota e sem o vibrato ir e vir."""
    alvo = 440 * 2 ** ((midi - 69) / 12)
    y, inicio, fim = _na_altura(x, alvo, semente, None)
    if _vibrato_vai_e_vem(y[inicio: fim], alvo):
        y, inicio, fim = _na_altura(x, alvo, semente, miolo_parelho(x, alvo))
    return y, inicio, fim


def _na_altura(x, alvo, semente, miolo):
    """O miolo é curto e pode pegar só a metade de um vibrato: se o laço sai da altura, o miolo é
    reafinado e o laço, refeito (as comas do jogo têm 21,5 cents)."""
    acerto = 0.0
    melhor = None
    for _ in range(5):
        y, inicio, fim = _montar(x, SR / alvo, semente, acerto, miolo)
        desvio = float(quadros(y[inicio: fim], alvo)[1].mean())
        if melhor is None or abs(desvio) < melhor[0]:
            melhor = (abs(desvio), y, inicio, fim)
        if abs(desvio) <= ALVO_CENTS:
            break
        acerto -= desvio
    return melhor[1:]


def preparar(pcm, midi, instrumento):
    """O mesmo sobre PCM de 16 bits. O começo (até o corte) sai idêntico ao que entrou."""
    x = pcm.astype(float) / 32768
    semente = zlib.crc32(f"{instrumento}/{midi}".encode())
    y, inicio, fim = com_laco(x, midi, semente)
    novo = np.clip(np.round(y * 32768), -32767, 32767).astype("<i2")
    corte = inicio - int(PASSAGEM * SR)
    novo[:corte] = pcm[:corte]
    return novo, inicio, fim


def gravar(caminho, pcm, inicio, fim, midi):
    """WAV PCM 16 mono com os pontos de laço no chunk smpl."""
    dados = pcm.astype("<i2").tobytes()
    fmt = struct.pack("<4sIHHIIHH", b"fmt ", 16, 1, 1, SR, SR * 2, 2, 16)
    data = struct.pack("<4sI", b"data", len(dados)) + dados
    smpl = struct.pack("<4sI9I6I", b"smpl", 60, 0, 0, round(1e9 / SR), midi, 0, 0, 0, 1, 0,
                       0, 0, inicio, fim, 0, 0)  # um laço, para a frente
    corpo = b"WAVE" + fmt + data + smpl
    Path(caminho).write_bytes(b"RIFF" + struct.pack("<I", len(corpo)) + corpo)


def ler(caminho):
    """(pcm, laço) de um WAV PCM 16 mono a 44,1 kHz; laço é (inicio, fim) ou None."""
    bruto = Path(caminho).read_bytes()
    assert bruto[:4] == b"RIFF" and bruto[8:12] == b"WAVE", caminho
    pcm, laco, i = None, None, 12
    while i + 8 <= len(bruto):
        nome, tamanho = struct.unpack_from("<4sI", bruto, i)
        if nome == b"fmt ":
            assert struct.unpack_from("<HHI", bruto, i + 8) == (1, 1, SR), caminho
        elif nome == b"data":
            pcm = np.frombuffer(bruto, "<i2", tamanho // 2, i + 8)
        elif nome == b"smpl":
            laco = struct.unpack_from("<II", bruto, i + 8 + 36 + 8)
        i += 8 + tamanho + tamanho % 2
    return pcm, laco


def main():
    raiz = Path(sys.argv[1])
    for instrumento in sys.argv[2:] or INSTRUMENTOS:
        assert instrumento in INSTRUMENTOS, f"{instrumento} decai sozinho: não ganha laço"
        for arquivo in sorted((raiz / instrumento).glob("*.wav"), key=lambda p: int(p.stem)):
            pcm, laco = ler(arquivo)
            if laco:
                print(f"{instrumento}/{arquivo.name} já tem laço")
                continue
            midi = int(arquivo.stem)
            novo, inicio, fim = preparar(pcm, midi, instrumento)
            gravar(arquivo, novo, inicio, fim, midi)
            print(f"{instrumento}/{arquivo.name}  intacta até {(inicio / SR) - PASSAGEM:.2f} s  "
                  f"laço {inicio / SR:.2f}-{fim / SR:.2f} s  {len(pcm) / SR:.2f} -> {len(novo) / SR:.2f} s", flush=True)


if __name__ == "__main__":
    main()
