extends GutTest
## As gravações das cordas não entram de repente: o mp3 de origem salta do silêncio para o
## som por volta de 6,8 ms, e isso se ouve como um estalo.

func _pico(som: AudioStreamWAV, de: float, ate: float) -> float:
	var maior := 0
	for i in range(int(de * som.mix_rate), int(ate * som.mix_rate)):
		maior = maxi(maior, absi(som.data.decode_s16(i * 2)))
	return maior / 32768.0

func test_bowed_recordings_start_gently():
	for instrumento in ["cello", "violin"]:
		for midi in range(48, 84):
			var caminho := "res://assets/som/%s/%d.wav" % [instrumento, midi]
			if not ResourceLoader.exists(caminho):
				continue
			var som: AudioStreamWAV = load(caminho)
			var limite := maxf(0.03, 0.3 * _pico(som, 0.0, 0.1))
			assert_true(_pico(som, 0.0065, 0.0085) <= limite,
				"%s/%d começa de repente" % [instrumento, midi])

## Flauta e violão começam do zero e crescem: no primeiro milissegundo ainda quase não soam. A
## regra das cordas não serve para o violão, em que o dedilhado sobe depressa de propósito.
func test_flute_and_guitar_recordings_start_and_end_in_silence():
	var faixas := {"flute": [60, 83], "guitar": [48, 83]}
	for instrumento in faixas:
		for midi in range(faixas[instrumento][0], faixas[instrumento][1] + 1):
			var caminho := "res://assets/som/%s/%d.wav" % [instrumento, midi]
			if not ResourceLoader.exists(caminho):
				fail_test("falta " + caminho)
				continue
			var som: AudioStreamWAV = load(caminho)
			var aviso := "%s/%d" % [instrumento, midi]
			assert_eq(som.data.decode_s16(0), 0, aviso + " começa do zero")
			assert_true(_pico(som, 0.0, 0.001) <= 0.05 * _pico(som, 0.0, 0.1), aviso + " começa de repente")
			assert_eq(som.data.decode_s16(som.data.size() - 2), 0, aviso + " termina em silêncio")
