extends GutTest

# Os instrumentos gravados: uma gravação por nota temperada (piano e cello de Dó3 a Si5,
# violino do Sol3, a sua corda mais grave, ao Si5). Nas cordas, uma altura entre duas notas
# (coma) é a gravação mais próxima com a velocidade ajustada; no piano, segue sintetizada.

const AcousticSynthScript := preload("res://scripts/AcousticSynth.gd")
const Medidor := preload("res://tests/medidor_de_altura.gd")
const SettingsScene := preload("res://scenes/SettingsScreen.tscn")

const GRAVADO_HZ := 32000
const HZ := {"piano": GRAVADO_HZ, "cello": 44100, "violin": 44100}
const FAIXA := {"piano": [48, 83], "cello": [48, 83], "violin": [55, 83]}
const GRAVADOS := ["piano", "cello", "violin"]
const CORDAS := ["cello", "violin"]
## Comas sintônica e pitagórica, para cima e para baixo, e quase um quarto de tom.
const COMAS := [-49.0, -23.46, -21.51, -12.0, 12.0, 21.51, 23.46, 49.0]

func _freq(midi: int) -> float:
	return 440.0 * pow(2.0, (midi - 69) / 12.0)

func _cents(razao: float) -> float:
	return 1200.0 * log(razao) / log(2.0)

func _stream(freq: float, duration := 0.5, instrument := "piano") -> AudioStreamWAV:
	AudioManager.set_instrument(instrument)
	return AudioManager._make_stream(freq, false, duration)

## O começo do som sai, byte a byte, da gravação de `midi`.
func _vem_da_gravacao(stream: AudioStreamWAV, instrument: String, midi: int) -> bool:
	var path := "res://assets/som/%s/%d.wav" % [instrument, midi]
	return ResourceLoader.exists(path) and stream.data.slice(0, 4000) == (load(path) as AudioStreamWAV).data.slice(0, 4000)

## Cents entre a altura que o som tem ao tocar e `alvo` Hz, nos primeiros 0,6 s. O medidor é exato
## perto do alvo: cada som se mede contra a altura que deve ter.
func _desvio_soado(stream: AudioStreamWAV, alvo: float) -> float:
	return Medidor.desvios(Medidor.amostras_de(stream), stream.mix_rate, alvo, [[0.06, 0.6]])[0]

func after_each():
	AudioManager.set_instrument("piano")

func test_every_tempered_note_of_the_range_is_a_recording():
	for instrument in GRAVADOS:
		for midi in range(FAIXA[instrument][0], FAIXA[instrument][1] + 1):
			var stream := _stream(_freq(midi), 0.5, instrument)
			var aviso := "%s midi %d" % [instrument, midi]
			assert_eq(stream.mix_rate, HZ[instrument], aviso)
			assert_eq(stream.data.size(), int(0.5 * HZ[instrument]) * 2, aviso + ": dura o que foi pedido")
			assert_true(_vem_da_gravacao(stream, instrument, midi), aviso + ": vem da gravação")

func test_each_instrument_has_its_own_recording():
	assert_ne(_stream(_freq(60)).data, _stream(_freq(60), 0.5, "cello").data)
	assert_ne(_stream(_freq(60), 0.5, "violin").data, _stream(_freq(60), 0.5, "cello").data)

func test_the_game_frequencies_rounded_to_hertz_find_their_recording():
	for freq in [262.0, 277.0, 294.0, 311.0, 330.0, 349.0, 370.0, 392.0, 415.0, 440.0, 466.0, 494.0, 131.0, 988.0]:
		assert_eq(_stream(freq).mix_rate, GRAVADO_HZ, "%s Hz" % freq)

func test_it_sounds_and_ends_in_silence_without_a_click():
	for instrument in GRAVADOS:
		var data := _stream(_freq(60), 0.5, instrument).data
		var pico := 0
		for i in range(0, data.size(), 2):
			pico = maxi(pico, absi(data.decode_s16(i)))
		assert_gt(pico, 1000, "%s não é silêncio" % instrument)
		assert_eq(data.decode_s16(data.size() - 2), 0, instrument)

func test_a_note_longer_than_the_recording_still_lasts_what_was_asked():
	assert_eq(_stream(_freq(60), 5.0).data.size(), 5 * GRAVADO_HZ * 2)

func test_strings_play_a_comma_by_changing_the_speed_of_the_nearest_recording():
	for instrument in CORDAS:
		for midi in [FAIXA[instrument][0], 60, 69, FAIXA[instrument][1]]:
			for cents in COMAS:
				var stream := _stream(_freq(midi) * pow(2.0, cents / 1200.0), 0.5, instrument)
				var aviso := "%s midi %d %+.2f cents" % [instrument, midi, cents]
				assert_true(_vem_da_gravacao(stream, instrument, midi), aviso + ": vem da gravação")
				assert_almost_eq(_cents(stream.mix_rate / 44100.0), cents, 0.1, aviso + ": velocidade")
				assert_almost_eq(stream.data.size() / 2.0 / stream.mix_rate, 0.5, 0.001, aviso + ": a duração pedida")
				assert_eq(stream.data.decode_s16(stream.data.size() - 2), 0, aviso + ": termina em silêncio")

func test_two_violin_commas_side_by_side_are_heard_a_comma_apart():
	for midi in [62, 69, 76]:
		var baixo := _stream(_freq(midi), 0.6, "violin")
		var alto := _stream(_freq(midi) * 81.0 / 80.0, 0.6, "violin")
		var distancia := _cents(81.0 / 80.0) + _desvio_soado(alto, _freq(midi) * 81.0 / 80.0) - _desvio_soado(baixo, _freq(midi))
		assert_almost_eq(distancia, 21.51, 1.0, "midi %d" % midi)

## Ré4 e Mi4 no violino, Mi3 e Fá#3 no cello: notas vizinhas, cada uma da sua gravação.
func test_a_comma_is_a_comma_between_different_notes_too():
	for caso in [["violin", 62, 64], ["violin", 69, 74], ["cello", 52, 54], ["cello", 58, 60]]:
		var pura := _stream(_freq(caso[1]), 0.6, caso[0])
		var acima := _stream(_freq(caso[2]) * 81.0 / 80.0, 0.6, caso[0])
		var distancia := _cents(81.0 / 80.0) + _desvio_soado(acima, _freq(caso[2]) * 81.0 / 80.0) - _desvio_soado(pura, _freq(caso[1]))
		assert_almost_eq(distancia, 21.51, 3.0, "%s %d e %d" % caso)

func test_outside_the_recorded_range_the_violin_is_synthesized_with_a_bow():
	for midi in [48, 54, 84]:
		var esperado := AcousticSynthScript.generate_cello_discrete_stream(_freq(midi), AudioManager._envelope_segments(0.5))
		assert_eq(_stream(_freq(midi), 0.5, "violin").data, esperado.data, "midi %d" % midi)

func test_a_comma_on_the_piano_and_other_instruments_stay_synthesized():
	assert_ne(_stream(440.0 * pow(2.0, 22.0 / 1200.0)).mix_rate, GRAVADO_HZ)
	assert_ne(_stream(_freq(84)).mix_rate, GRAVADO_HZ, "fora das três oitavas")
	assert_eq(_stream(_freq(60), 0.5, "guitar").data.size(), int(0.5 * AudioManager.MIX_RATE) * 2)

func test_the_settings_credit_the_violin_samples():
	var settings = SettingsScene.instantiate()
	add_child_autofree(settings)
	var textos: Array = settings.find_children("*", "Label", true, false).map(func(l): return l.text)
	assert_true(textos.any(func(t): return "Violino: Philharmonia Orchestra (CC BY-SA 4.0)" in t), "crédito do violino")
	assert_true(textos.any(func(t): return "Cello: Philharmonia Orchestra (CC BY-SA 3.0)" in t), "crédito do cello")
