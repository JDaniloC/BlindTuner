extends RefCounted
## A altura de um som gravado, em cents em relação a uma frequência: a fase dos primeiros
## harmônicos, quadro a quadro. Em cada quadro vale o consenso deles (mediana ponderada), para
## um que destoe (o fundamental com uma corda solta vibrando por simpatia) não arrastar a altura.
## É o mesmo método de tools/gerar_cordas.py, escrito à parte.

const JANELA := 1536
const AVANCO := 64
const PASSO := 1024

## A média dos quadros de `de` a `ate` segundos (só os que soam: 5% da energia do mais forte).
static func desvios(amostras: PackedFloat32Array, taxa: int, alvo: float, trechos: Array) -> Array[float]:
	var ks: Array[int] = []
	for k in range(1, 7):
		if k <= 4 or alvo * k <= 2000.0:
			ks.append(k)
	var hann := PackedFloat32Array()
	hann.resize(JANELA)
	for n in JANELA:
		hann[n] = 0.5 - 0.5 * cos(TAU * n / (JANELA - 1))
	var cossenos: Array[PackedFloat32Array] = []
	var senos: Array[PackedFloat32Array] = []
	for k in ks:
		var c := PackedFloat32Array()
		var s := PackedFloat32Array()
		c.resize(JANELA)
		s.resize(JANELA)
		for n in JANELA:
			c[n] = cos(TAU * alvo * k * n / taxa)
			s[n] = sin(TAU * alvo * k * n / taxa)
		cossenos.append(c)
		senos.append(s)

	var instantes: Array[float] = []
	var cents: Array[float] = []
	var energias: Array[float] = []
	var a := PackedFloat32Array()
	var b := PackedFloat32Array()
	a.resize(JANELA)
	b.resize(JANELA)
	for i in range(0, amostras.size() - JANELA - AVANCO, PASSO):
		var energia := 0.0
		for n in JANELA:
			a[n] = amostras[i + n] * hann[n]
			b[n] = amostras[i + AVANCO + n] * hann[n]
			energia += amostras[i + n] * amostras[i + n]
		if energia == 0.0:
			continue
		var votos: Array[Vector2] = []  # (cents, peso)
		var total := 0.0
		for j in ks.size():
			var co := cossenos[j]
			var se := senos[j]
			var ar := 0.0
			var ai := 0.0
			var br := 0.0
			var bi := 0.0
			for n in JANELA:
				ar += a[n] * co[n]
				ai -= a[n] * se[n]
				br += b[n] * co[n]
				bi -= b[n] * se[n]
			var hz: float = alvo * ks[j]
			# Fase andada em AVANCO amostras, além da que `hz` andaria.
			var fase := wrapf(atan2(bi * ar - br * ai, br * ar + bi * ai) - TAU * hz * AVANCO / taxa, -PI, PI)
			var razao := clampf(1.0 + fase * taxa / (TAU * AVANCO * hz), 0.5, 2.0)
			var peso := sqrt(sqrt(ar * ar + ai * ai))
			votos.append(Vector2(1200.0 * log(razao) / log(2.0), peso))
			total += peso
		votos.sort()
		var acumulado := 0.0
		for voto in votos:
			acumulado += voto.y
			if acumulado >= total * 0.5:
				cents.append(voto.x)
				break
		instantes.append((i + JANELA * 0.5) / taxa)
		energias.append(energia)

	var piso: float = 0.05 * energias.max()
	var saida: Array[float] = []
	for trecho in trechos:
		var soma := 0.0
		var quantos := 0
		for q in cents.size():
			if instantes[q] >= trecho[0] and instantes[q] <= trecho[1] and energias[q] >= piso:
				soma += cents[q]
				quantos += 1
		saida.append(soma / quantos if quantos > 0 else INF)
	return saida

static func amostras_de(stream: AudioStreamWAV) -> PackedFloat32Array:
	var x := PackedFloat32Array()
	x.resize(stream.data.size() / 2)
	for i in x.size():
		x[i] = stream.data.decode_s16(i * 2) / 32768.0
	return x
