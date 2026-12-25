extends GutTest

# Violino, violoncelo e flauta sustentam a nota pela duração pedida, sem buraco: o começo é a
# gravação aprovada, como sempre, e depois dela toca um trecho preparado em laço (tools/laco.py;
# os pontos de laço vão no WAV, no chunk smpl). Piano e violão decaem por natureza: não têm laço.

const FAIXA := {"cello": [48, 83], "violin": [55, 83], "flute": [60, 83]}
const SEM_LACO := {"piano": [48, 83], "guitar": [48, 83]}
## Uma nota bem mais longa que qualquer gravação.
const LONGA := 4.0
## Onde a soltura de uma nota longa começa (AudioManager.RELEASE_SEC antes do fim).
const SOLTURA_EM := LONGA - 0.3
## O começo que tem de sair igual ao de antes do laço.
const COMECO_S := 0.3
## Do corte, até onde a gravação fica intacta, ao começo do laço (tools/laco.py).
const PASSAGEM_S := 0.2
## Medidor de altura: quadro, salto entre quadros e a distância entre as duas medidas de fase (amostras).
const QUADRO := 1536
const SALTO := 512
const AVANCO := 64
## Altura pico a pico, em 0,25 s, a partir da qual a variação do vibrato se ouve.
const VIBRATO_CENTS := 15.0
## Onde o vibrato entra tarde na gravação: violoncelo em Sol3, Fá4, Fá#4, Sol4 e Si4; flauta em Dó#4.
const VIBRATO_TARDIO := [["cello", 55], ["cello", 65], ["cello", 66], ["cello", 67], ["cello", 71], ["flute", 61]]
## MD5 dos primeiros 0,3 s de cada gravação aprovada, do midi mais grave ao mais agudo.
const COMECO := {
	"cello": [
		"c4d9bc95a7ec9af2be65a6415ebec95c", "a2a28853ae0419d58e90ca78e9c4312b", "6a6c4ffc8e06ee4fb9142146f7844536",
		"73d993484ecd583a50c0619a362aa0c8", "c651af58af9ac025265d406e7b1cf93e", "f53a7efd5e1203e898133d9b120b5533",
		"38633732b2c7f61eb4e9dd598800bca3", "124a993445697f117811205c0231d231", "8f048f2ff3cc7d691b9aa5777e252e43",
		"169a5443959c29a8e5ef98d75f944108", "d51e788bcc8af2ad4463c30c78cabf29", "43d6fe142114d7d3dc24db1f64ab8d63",
		"c6ebb0ed8b15aa59840179df066c6f72", "54d19264f59f212043fa39c9f74b29e9", "3471fb8690021b368f4f91f4d1c19d65",
		"cb2ca419810750cc9d357ee4d41541e8", "2133f650846d871d5bee56a81f012e31", "8471b18dc31e8c98fb7afacd48eb0b3e",
		"d4c71ef4101b8d6126eabcae1c8dcc52", "1275c6675e2fcfdcbcb2ab9c84c53a2f", "0e3d5e3a6e82871af7dcbb35eb540c84",
		"bb1442088e110ceb00f2c34632dcbf9a", "3234826336f43fa4f13a19a01f36cb99", "3106b50d0f15d12f8a55729c3c19206b",
		"2be0153926e09a3d9e74b717b3c807ea", "058aafdce601c1c7989a404d21b731de", "a48eeba6e1b3bedce9f448f8df8845a9",
		"dd76d7946ab84420d48e4555f6474f02", "81604291d781e96ca5d552a2042ced2f", "e785030b57778bc89619463ee00361d2",
		"c5210a41bc316d68c17f6f3f83888a19", "ce5f107b37cec3a4ea35f46ca8b7d34c", "f6149126c55a83938c1c06f9e0a89c2b",
		"b1f85ddc59d0b2767ce76ccbce9642db", "b034552daf4894b2853764369bc4f1b6", "5a5587d504fa00ae86ead0a5cac67b2e",
	],
	"violin": [
		"4de0396b087d6dc156237b36be0f255a", "9ec93c8668341d157439acfa15895149", "4bee90296762a1c99c73d8ee49944f5f",
		"98e8e6b66f3c76cd321faed5e9424082", "45ce5ec193b3a020acac006d6167fe1a", "4cfe62f45103432a341423b2a4a8cd36",
		"34a292bbb4e591bec5cd140b39c1af72", "3bb50459a2cb0681f21c0d8625ee49a5", "20637547af1a1a30832492ec44c2fd3c",
		"f21373d32455150ab97726a5f587e01b", "83ff52a083f9e45cdcc6b47aadb196d8", "32ab4d8e7dd835a267a09a1b350241bd",
		"1ea854a35df2794deeddfe4857ee1480", "9b8f5fc9ca95b622a9d8039f3c59ad10", "249a2e8fedd55bf40ec68b5838c502b9",
		"57be1aac324f53155ee473e1e1401d07", "329a419cff0c7abee2bb31efc96f99f1", "ef099ca37fd11839abaf50342329502a",
		"c2d70f1bf7ef7c177d212b55af8eeaa9", "232d30528b5d931395332a633f24fe98", "c5b3d606b79f2bb9ff0b859e3f85e20a",
		"7e2d72a0d9eefd048822c10b8300e27c", "ac740e7f45a53987c2edb6d6ed9ad3e8", "5a8083942e2d12bb70b76b84aa0cc0dd",
		"7fc249bf3840ed2924b5468178846126", "920459a6bf709ce767ba815c9a5165fd", "5f83a254e1b2b133811e7ae4a679df88",
		"85da41048cecad9d7cb6b2565de8480b", "02176c0b0e658668ac89ccc87ca22e6c",
	],
	"flute": [
		"da565ca8edd6e708e0c373010011df66", "3c0dd41b8acdabb3514b3e661db775bd", "1a5b79e031ad5b6459da8f367d0204a1",
		"a265f46388085e5f0acdee0ba7cc475c", "a26d107c91d5c997f7ea255578ff5546", "fd1cd91b3ebdea882adf7e51855e77fa",
		"148a770101a3c1160623337bf918c0c0", "cd6fdf9085cb166cedd336b05e510ae6", "232cd684563be2d8f2a33f21956d1b67",
		"1373879222fee0fd4112978f245c3fa6", "4b3bec90df9f2a35354c1df7ab97d5a4", "d05fdfe430c76948e9d6479dbd4257b0",
		"8f03e76509ca24012c3133c267f49463", "0817c14230fc9cd3a0d06421016a2501", "2c270f6f30b101a6a684542606171f6c",
		"e0e772b09485316a3b2abf36a9785430", "84a20b1e3ad7bba38c7da6b6c6427b8f", "fb980d945a047bed1af8f242a92ffd0e",
		"51ea8aa91dd69cf3c8d3efa8c719a240", "9a4cc966ab23965493798f9efb89ce95", "e638e661488fd81d3e91a1e9e30ce11c",
		"dbedce384e666789ab73c4f7d59b8964", "1b2d7f277c46688fdd137a96298b581e", "073f602e9a88394f5c59a1ca567ce15c",
	],
}

func after_each():
	AudioManager.set_instrument("piano")

func _freq(midi: int) -> float:
	return 440.0 * pow(2.0, (midi - 69) / 12.0)

func _caminho(instrumento: String, midi: int) -> String:
	return "res://assets/som/%s/%d.wav" % [instrumento, midi]

func _nota(instrumento: String, freq: float, duracao: float) -> AudioStreamWAV:
	AudioManager.set_instrument(instrumento)
	return AudioManager._make_stream(freq, false, duracao)

## [instrumento, midi] de cada gravação sustentada.
func _sustentadas() -> Array:
	var todas: Array = []
	for instrumento in FAIXA:
		for midi in range(FAIXA[instrumento][0], FAIXA[instrumento][1] + 1):
			todas.append([instrumento, midi])
	return todas

## Volume (RMS, em dB) em janelas de 50 ms a cada 25 ms, de `de` a `ate` segundos.
func _volumes(dados: PackedByteArray, taxa: int, de: float, ate: float) -> Array:
	var janela := int(0.05 * taxa)
	var passo := int(0.025 * taxa)
	var saida: Array = []
	var inicio := int(de * taxa)
	while inicio + janela <= int(ate * taxa):
		var soma := 0.0
		var quantas := 0
		for i in range(inicio, inicio + janela, 3):
			var v := dados.decode_s16(i * 2) / 32768.0
			soma += v * v
			quantas += 1
		saida.append(10.0 * log(soma / quantas + 1e-12) / log(10.0))
		inicio += passo
	return saida

func _mediana(valores: Array) -> float:
	var ordenados := valores.duplicate()
	ordenados.sort()
	return ordenados[ordenados.size() / 2]

## O quanto o volume chega a cair abaixo do que vinha soando (uma nota que cresce não conta).
func _afundamento(volumes: Array) -> float:
	var pior := 0.0
	for i in volumes.size():
		pior = minf(pior, volumes[i] - _mediana(volumes.slice(0, i + 1)))
	return pior

## O maior salto de inclinação (um estalo é um salto maior que os do próprio som).
func _maior_estalo(dados: PackedByteArray, de: int, ate: int) -> int:
	var maior := 0
	var a := dados.decode_s16((de - 2) * 2)
	var b := dados.decode_s16((de - 1) * 2)
	for i in range(de, ate):
		var c := dados.decode_s16(i * 2)
		maior = maxi(maior, absi(c - 2 * b + a))
		a = b
		b = c
	return maior

func _md5(bytes: PackedByteArray) -> String:
	var contexto := HashingContext.new()
	contexto.start(HashingContext.HASH_MD5)
	contexto.update(bytes)
	return contexto.finish().hex_encode()

## O recorte em si, com uma gravação de dez amostras: o laço repete e o que vem depois dele não toca.
## A taxa de 10 Hz faz os pedidos durarem mais que AudioManager.NOTA_CURTA_SEC.
func test_the_cut_repeats_the_loop_and_leaves_the_tail_out():
	var gravacao := AudioStreamWAV.new()
	gravacao.format = AudioStreamWAV.FORMAT_16_BITS
	gravacao.mix_rate = 10
	var bytes := PackedByteArray()
	bytes.resize(20)
	for i in 10:
		bytes.encode_s16(i * 2, i + 1)
	gravacao.data = bytes
	var sem_soltura := PackedInt32Array([0, 0, 0, 0])
	var lidos := func(som: AudioStreamWAV) -> Array:
		var dados := som.data
		return range(dados.size() / 2).map(func(i): return dados.decode_s16(i * 2))
	assert_eq(lidos.call(AudioManager._recorte(gravacao, 1.6, sem_soltura, 1.0)),
		[1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 0, 0, 0, 0, 0, 0], "sem laço, completa com silêncio")
	gravacao.loop_mode = AudioStreamWAV.LOOP_FORWARD
	gravacao.loop_begin = 4
	gravacao.loop_end = 8
	assert_eq(lidos.call(AudioManager._recorte(gravacao, 1.6, sem_soltura, 1.0)),
		[1, 2, 3, 4, 5, 6, 7, 8, 5, 6, 7, 8, 5, 6, 7, 8], "com laço, repete do 5º ao 8º")
	assert_eq(lidos.call(AudioManager._recorte(gravacao, 0.6, sem_soltura, 1.0)),
		[1, 2, 3, 4, 5, 6], "pedido que acaba antes do laço: só o começo")

func test_every_sustained_recording_carries_loop_points():
	for caso in _sustentadas():
		var gravacao: AudioStreamWAV = load(_caminho(caso[0], caso[1]))
		var aviso := "%s/%d" % caso
		assert_eq(gravacao.loop_mode, AudioStreamWAV.LOOP_FORWARD, aviso)
		assert_gt(gravacao.loop_begin, int(COMECO_S * gravacao.mix_rate), aviso + ": o começo fica fora do laço")
		assert_true(gravacao.loop_end <= gravacao.data.size() / 2, aviso + ": o laço cabe no arquivo")
		assert_gt(gravacao.loop_end - gravacao.loop_begin, gravacao.mix_rate, aviso + ": laço de mais de 1 s")

## Os .import ficam fora do git: o laço vem do próprio WAV, e o padrão do projeto não pode desligar isso.
func test_the_import_reads_the_loop_from_the_wav():
	var padrao: Dictionary = ProjectSettings.get_setting("importer_defaults/wav", {})
	assert_eq(padrao.get("edit/loop_mode", 0), 0, "0 = ler os pontos de laço do WAV")

func test_piano_and_guitar_have_no_invented_sustain():
	for instrumento in SEM_LACO:
		for midi in range(SEM_LACO[instrumento][0], SEM_LACO[instrumento][1] + 1):
			var gravacao: AudioStreamWAV = load(_caminho(instrumento, midi))
			assert_eq(gravacao.loop_mode, AudioStreamWAV.LOOP_DISABLED, "%s/%d" % [instrumento, midi])

func test_the_start_of_every_note_is_the_approved_recording():
	var bytes := int(COMECO_S * 44100) * 2
	for caso in _sustentadas():
		var esperado: String = COMECO[caso[0]][caso[1] - FAIXA[caso[0]][0]]
		for duracao in [0.6, LONGA]:
			var som := _nota(caso[0], _freq(caso[1]), duracao)
			assert_eq(_md5(som.data.slice(0, bytes)), esperado, "%s/%d, nota de %s s" % [caso[0], caso[1], duracao])

## A nota curta começa já soando (ver AudioManager._fim_do_ataque) e sai inteira da gravação aprovada,
## mesmo reafinada (um quarto de tom nas comas; dois semitons nas pontas da faixa): nunca chega ao
## trecho preparado, 0,2 s antes do laço.
func test_a_short_note_stays_inside_the_approved_recording():
	for caso in _sustentadas():
		var gravacao: AudioStreamWAV = load(_caminho(caso[0], caso[1]))
		var corte := gravacao.loop_begin - int(PASSAGEM_S * gravacao.mix_rate)
		var ponta: bool = caso[1] in FAIXA[caso[0]]
		var semitons := float(AudioManager.ALCANCE_DA_REAFINACAO) if ponta else 0.5
		var pedido := int(AudioManager.NOTA_CURTA_SEC * gravacao.mix_rate * pow(2.0, semitons / 12.0))
		var fim := AudioManager._fim_do_ataque(gravacao) + pedido
		assert_lt(fim, corte, "%s/%d: a nota curta vai até %d, o corte é %d" % [caso[0], caso[1], fim, corte])

## Sem buraco, sem queda brusca e, depois que o laço começa, sem pulsar.
func test_a_long_note_holds_until_the_release():
	for caso in _sustentadas():
		var gravacao: AudioStreamWAV = load(_caminho(caso[0], caso[1]))
		var som := _nota(caso[0], _freq(caso[1]), LONGA)
		var dados := som.data
		var aviso := "%s/%d" % caso
		assert_eq(dados.size(), int(LONGA * 44100) * 2, aviso + ": dura o que foi pedido")
		var tudo := _volumes(dados, som.mix_rate, 0.25, SOLTURA_EM)
		assert_gt(_afundamento(tudo), -9.0, aviso + ": sem buraco (dB abaixo do que vinha soando)")
		var queda := 0.0
		for i in tudo.size() - 1:
			queda = maxf(queda, tudo[i] - tudo[i + 1])
		assert_lt(queda, 6.0, aviso + ": sem queda brusca (dB em 25 ms)")
		if gravacao.loop_mode != AudioStreamWAV.LOOP_FORWARD:
			continue
		var laco := _volumes(dados, som.mix_rate, float(gravacao.loop_begin) / som.mix_rate, SOLTURA_EM)
		assert_lt(laco.max() - laco.min(), 4.0, aviso + ": sem pulsar no laço (dB)")

func test_the_long_note_repeats_the_loop_without_a_click():
	for caso in _sustentadas():
		var gravacao: AudioStreamWAV = load(_caminho(caso[0], caso[1]))
		var aviso := "%s/%d" % caso
		if gravacao.loop_mode != AudioStreamWAV.LOOP_FORWARD:
			fail_test(aviso + ": sem laço")
			continue
		var dados := _nota(caso[0], _freq(caso[1]), LONGA).data
		var fim := gravacao.loop_end
		var volta := fim - gravacao.loop_begin
		var trecho := mini(volta, int(SOLTURA_EM * 44100) - fim)
		assert_eq(dados.slice(fim * 2, (fim + trecho) * 2),
			dados.slice(gravacao.loop_begin * 2, (gravacao.loop_begin + trecho) * 2), aviso + ": repete o laço")
		var na_emenda := _maior_estalo(dados, fim - 64, fim + 64)
		var no_som := _maior_estalo(dados, gravacao.loop_begin + 64, fim - 64)
		assert_true(na_emenda <= no_som, "%s: estalo na emenda (%d contra %d)" % [aviso, na_emenda, no_som])

func test_a_long_note_still_releases_at_the_end():
	for caso in _sustentadas():
		var dados := _nota(caso[0], _freq(caso[1]), LONGA).data
		var aviso := "%s/%d" % caso
		assert_eq(dados.decode_s16(dados.size() - 2), 0, aviso + ": termina em silêncio")
		var antes := _volumes(dados, 44100, SOLTURA_EM - 0.1, SOLTURA_EM)
		var fim := _volumes(dados, 44100, LONGA - 0.05, LONGA)
		assert_lt(fim[0] - _mediana(antes), -12.0, aviso + ": a soltura de sempre")

## A altura, em cents em relação a `alvo`, de um quadro que começa em `inicio`: o consenso (mediana
## ponderada) da fase dos primeiros harmônicos, como o medidor de tools/gerar_cordas.py.
func _altura(dados: PackedByteArray, inicio: int, alvo: float, tabelas: Array) -> float:
	var leituras: Array = []
	var total := 0.0
	for h in tabelas.size():
		var cossenos: PackedFloat32Array = tabelas[h][0]
		var senos: PackedFloat32Array = tabelas[h][1]
		var a := Vector2.ZERO
		var b := Vector2.ZERO
		for i in cossenos.size():
			var no := (inicio + 2 * i) * 2
			var base := Vector2(cossenos[i], senos[i])
			a += base * dados.decode_s16(no)
			b += base * dados.decode_s16(no + 2 * AVANCO)
		var fase := wrapf(b.angle() - a.angle() - TAU * alvo * (h + 1) * AVANCO / 44100.0, -PI, PI)
		var razao := 1.0 + fase * 44100.0 / (TAU * AVANCO * alvo * (h + 1))
		var peso := sqrt(a.length())
		leituras.append([1200.0 * log(clampf(razao, 0.5, 2.0)) / log(2.0), peso])
		total += peso
	leituras.sort_custom(func(x, y): return x[0] < y[0])
	var somado := 0.0
	for leitura in leituras:
		somado += leitura[1]
		if somado >= total / 2.0:
			return leitura[0]
	return 0.0

## A altura pico a pico em janelas de 0,25 s, de `de` a `ate` amostras: (percentil 5, percentil 95).
func _faixa_do_vibrato(dados: PackedByteArray, alvo: float, de: int, ate: int) -> Vector2:
	var tabelas: Array = []
	for k in range(1, 7):
		if k > 4 and alvo * k > 2000.0:
			break
		var cossenos := PackedFloat32Array()
		var senos := PackedFloat32Array()
		for i in QUADRO / 2:
			var janela := 0.5 - 0.5 * cos(TAU * (2 * i) / (QUADRO - 1))
			cossenos.append(janela * cos(TAU * alvo * k * (2 * i) / 44100.0))
			senos.append(-janela * sin(TAU * alvo * k * (2 * i) / 44100.0))
		tabelas.append([cossenos, senos])
	var alturas: Array = []
	for inicio in range(de, ate - QUADRO - AVANCO, SALTO):
		alturas.append(_altura(dados, inicio, alvo, tabelas))
	var faixas: Array = []
	var quantos := int(0.25 * 44100 / SALTO)
	for i in alturas.size() - quantos + 1:
		var trecho := alturas.slice(i, i + quantos)
		faixas.append(trecho.max() - trecho.min())
	faixas.sort()
	return Vector2(faixas[int(0.05 * (faixas.size() - 1))], faixas[int(0.95 * (faixas.size() - 1))])

## A faixa do vibrato nas duas primeiras voltas do laço de uma nota longa.
func _vibrato_no_laco(instrumento: String, midi: int) -> Vector2:
	var gravacao: AudioStreamWAV = load(_caminho(instrumento, midi))
	var som := _nota(instrumento, _freq(midi), LONGA)
	var ate := mini(2 * gravacao.loop_end - gravacao.loop_begin, int(SOLTURA_EM * 44100))
	return _faixa_do_vibrato(som.data, _freq(midi), gravacao.loop_begin, ate)

## O músico só começa a vibrar no meio da nota: um laço que junte o começo liso com o vibrato cheio
## liga e desliga o vibrato a cada volta.
func test_the_vibrato_does_not_switch_on_and_off_in_the_loop():
	for caso in _sustentadas():
		var faixa := _vibrato_no_laco(caso[0], caso[1])
		assert_false(faixa.y - faixa.x >= VIBRATO_CENTS and faixa.y >= 2.0 * faixa.x,
			"%s/%d: o vibrato vai de %.0f a %.0f cents dentro do laço" % [caso[0], caso[1], faixa.x, faixa.y])

## Nas notas em que isso acontecia (14,5 a 29 cents de diferença entre uma janela e outra), o laço
## guarda um vibrato só, do começo ao fim de cada volta.
func test_the_notes_with_a_late_vibrato_keep_it_steady():
	for caso in VIBRATO_TARDIO:
		var faixa := _vibrato_no_laco(caso[0], caso[1])
		assert_lt(faixa.y - faixa.x, 13.0, "%s/%d: de %.0f a %.0f cents" % [caso[0], caso[1], faixa.x, faixa.y])

func test_a_long_comma_holds_too():
	for caso in [["violin", 69], ["violin", 76], ["cello", 52], ["cello", 60], ["flute", 62], ["flute", 74]]:
		var som := _nota(caso[0], _freq(caso[1]) * 81.0 / 80.0, LONGA)
		var tudo := _volumes(som.data, som.mix_rate, 0.25, SOLTURA_EM)
		assert_gt(_afundamento(tudo), -9.0, "%s/%d com coma" % caso)

## O dedilhado decai sozinho, mas nenhuma gravação do violão acaba muito antes das vizinhas.
func test_no_guitar_recording_is_much_shorter_than_its_neighbors():
	var duracoes: Dictionary = {}
	for midi in range(SEM_LACO["guitar"][0], SEM_LACO["guitar"][1] + 1):
		duracoes[midi] = (load(_caminho("guitar", midi)) as AudioStreamWAV).get_length()
	for midi in duracoes:
		var vizinhas: Array = []
		for outra in range(midi - 3, midi + 4):
			if outra != midi and duracoes.has(outra):
				vizinhas.append(duracoes[outra])
		assert_gt(duracoes[midi], 0.6 * _mediana(vizinhas), "guitar/%d (%.2f s)" % [midi, duracoes[midi]])
