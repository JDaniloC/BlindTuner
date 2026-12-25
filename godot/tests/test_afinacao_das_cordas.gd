extends GutTest

# Cada gravação das cordas, da flauta e do violão está na altura da nota, para as comas valerem
# também entre notas diferentes (uma coma tem 21,5 cents). O jogo toca 0,6 s de uma nota e até o
# fim nas longas.

const Medidor := preload("res://tests/medidor_de_altura.gd")

const FAIXA := {"cello": [48, 83], "violin": [55, 83], "flute": [60, 83], "guitar": [48, 83]}
const TOLERANCIA_CENTS := 3.0
const TRECHOS := [[0.06, 0.6], [0.06, 1.0], [0.06, 9.0]]
const NOMES_DOS_TRECHOS := ["0,6 s", "1,0 s", "inteira"]

func _freq(midi: int) -> float:
	return 440.0 * pow(2.0, (midi - 69) / 12.0)

## Harmônicos com vibrato de ±20 cents em torno de `cents` de `alvo`, fundamental fraca e uma
## segunda fonte 40 cents acima dele: o medidor tem de devolver `cents`.
func _sintetico(alvo: float, cents: float) -> PackedFloat32Array:
	const PESOS := [0.15, 1.0, 0.7, 0.5, 0.4, 0.3]
	var x := PackedFloat32Array()
	x.resize(int(1.1 * 44100))
	var fase := 0.0
	for i in x.size():
		var t := i / 44100.0
		fase += TAU * alvo * pow(2.0, (cents + 20.0 * sin(TAU * 5.7 * t)) / 1200.0) / 44100.0
		var v := 0.08 * sin(TAU * alvo * pow(2.0, 40.0 / 1200.0) * t)
		for k in PESOS.size():
			v += 0.1 * PESOS[k] * sin((k + 1) * fase + k)
		x[i] = v
	return x

func test_the_meter_reads_a_known_pitch():
	for caso in [[196.0, -9.0], [440.0, 2.0], [987.77, 15.0]]:
		var medido := Medidor.desvios(_sintetico(caso[0], caso[1]), 44100, caso[0], [[0.06, 1.0]])
		assert_almost_eq(medido[0], caso[1], 1.0, "%s Hz" % caso[0])

func test_every_recording_that_takes_commas_is_in_tune():
	for instrumento in FAIXA:
		for midi in range(FAIXA[instrumento][0], FAIXA[instrumento][1] + 1):
			var caminho := "res://assets/som/%s/%d.wav" % [instrumento, midi]
			if not ResourceLoader.exists(caminho):
				fail_test("falta " + caminho)
				continue
			var gravacao: AudioStreamWAV = load(caminho)
			var medido := Medidor.desvios(Medidor.amostras_de(gravacao), gravacao.mix_rate, _freq(midi), TRECHOS)
			for i in TRECHOS.size():
				assert_almost_eq(medido[i], 0.0, TOLERANCIA_CENTS,
					"%s midi %d, %s" % [instrumento, midi, NOMES_DOS_TRECHOS[i]])
