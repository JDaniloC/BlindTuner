extends GutTest

# Os instrumentos gravados (piano e cello): uma gravação por nota temperada de Dó3 a Si5;
# o resto continua sintetizado.

const GRAVADO_HZ := 32000
const HZ := {"piano": GRAVADO_HZ, "cello": 44100}
const GRAVADOS := ["piano", "cello"]

func _freq(midi: int) -> float:
	return 440.0 * pow(2.0, (midi - 69) / 12.0)

func _stream(freq: float, duration := 0.5, instrument := "piano") -> AudioStreamWAV:
	AudioManager.set_instrument(instrument)
	return AudioManager._make_stream(freq, false, duration)

func after_each():
	AudioManager.set_instrument("piano")

func test_every_tempered_note_of_three_octaves_is_a_recording():
	for instrument in GRAVADOS:
		for midi in range(48, 84):
			var stream := _stream(_freq(midi), 0.5, instrument)
			assert_eq(stream.mix_rate, HZ[instrument], "%s midi %d" % [instrument, midi])
			assert_eq(stream.data.size(), int(0.5 * HZ[instrument]) * 2, "%s midi %d: dura o que foi pedido" % [instrument, midi])

func test_piano_and_cello_are_different_recordings():
	assert_ne(_stream(_freq(60)).data, _stream(_freq(60), 0.5, "cello").data)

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

func test_a_comma_off_the_tempered_note_and_other_instruments_stay_synthesized():
	assert_ne(_stream(440.0 * pow(2.0, 22.0 / 1200.0)).mix_rate, GRAVADO_HZ)
	assert_ne(_stream(_freq(84)).mix_rate, GRAVADO_HZ, "fora das três oitavas")
	assert_eq(_stream(_freq(60), 0.5, "guitar").data.size(), int(0.5 * AudioManager.MIX_RATE) * 2)
