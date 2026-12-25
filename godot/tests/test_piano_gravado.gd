extends GutTest

# Os instrumentos gravados: uma gravação por nota temperada (piano, cello e violão de Dó3 a Si5,
# violino do Sol3, a sua corda mais grave, ao Si5, flauta do Dó4 ao Si5). Fora o piano, uma altura
# entre duas notas (coma) é a gravação mais próxima com a velocidade ajustada; no piano, segue
# sintetizada. Abaixo do Dó4 a flauta toca a mesma nota na oitava de cima. Até dois semitons além
# da faixa gravada (os Dó6 dos cadernos), a gravação da ponta é reafinada.

const AcousticSynthScript := preload("res://scripts/AcousticSynth.gd")
const Medidor := preload("res://tests/medidor_de_altura.gd")
const SettingsScene := preload("res://scenes/SettingsScreen.tscn")

const GRAVADO_HZ := 32000
const HZ := {"piano": GRAVADO_HZ, "cello": 44100, "violin": 44100, "flute": 44100, "guitar": 44100}
const FAIXA := {"piano": [48, 83], "cello": [48, 83], "violin": [55, 83], "flute": [60, 83], "guitar": [48, 83]}
const GRAVADOS := ["piano", "cello", "violin", "flute", "guitar"]
## Os que tocam alturas entre duas notas.
const AFINAVEIS := ["cello", "violin", "flute", "guitar"]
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
	var sons: Array = []
	for instrument in GRAVADOS:
		var som := _stream(_freq(60), 0.5, instrument).data
		assert_false(som in sons, "%s não repete o som de outro" % instrument)
		sons.append(som)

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

func test_all_but_the_piano_play_a_comma_by_changing_the_speed_of_the_nearest_recording():
	for instrument in AFINAVEIS:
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
	for caso in [["violin", 62, 64], ["violin", 69, 74], ["cello", 52, 54], ["cello", 58, 60],
			["flute", 62, 64], ["flute", 69, 74], ["guitar", 52, 54], ["guitar", 69, 74]]:
		var pura := _stream(_freq(caso[1]), 0.6, caso[0])
		var acima := _stream(_freq(caso[2]) * 81.0 / 80.0, 0.6, caso[0])
		var distancia := _cents(81.0 / 80.0) + _desvio_soado(acima, _freq(caso[2]) * 81.0 / 80.0) - _desvio_soado(pura, _freq(caso[1]))
		assert_almost_eq(distancia, 21.51, 3.0, "%s %d e %d" % caso)

func test_far_outside_the_recorded_range_the_violin_is_synthesized_with_a_bow():
	for midi in [48, 52, 86]:
		var esperado := AcousticSynthScript.generate_cello_discrete_stream(_freq(midi), AudioManager._envelope_segments(0.5))
		assert_eq(_stream(_freq(midi), 0.5, "violin").data, esperado.data, "midi %d" % midi)

func test_a_comma_on_the_piano_stays_synthesized():
	assert_ne(_stream(440.0 * pow(2.0, 22.0 / 1200.0)).mix_rate, GRAVADO_HZ)
	assert_eq(_stream(_freq(86)).mix_rate, int(AudioManager.MIX_RATE), "longe das três oitavas")

func test_far_outside_the_recorded_range_the_guitar_is_synthesized_as_a_plucked_string():
	for midi in [45, 86]:
		var som := _stream(_freq(midi), 0.5, "guitar")
		assert_eq(som.data.size(), int(0.5 * AudioManager.MIX_RATE) * 2, "midi %d" % midi)
		for gravado in [midi - 3, midi + 3]:
			assert_false(_vem_da_gravacao(som, "guitar", gravado), "midi %d" % midi)

## Um ou dois semitons além da ponta: a gravação dela, mais depressa ou mais devagar.
func test_just_outside_the_recorded_range_the_end_recording_is_retuned():
	for instrument in GRAVADOS:
		for caso: Array in [[FAIXA[instrument][1], 1], [FAIXA[instrument][1], 2],
				[FAIXA[instrument][0], -1], [FAIXA[instrument][0], -2]]:
			# Abaixo do Dó4 a flauta já tem a sua regra (a oitava de cima).
			if instrument == "flute" and caso[1] < 0:
				continue
			var midi: int = caso[0] + caso[1]
			var stream := _stream(_freq(midi), 0.5, instrument)
			var aviso := "%s midi %d" % [instrument, midi]
			assert_true(_vem_da_gravacao(stream, instrument, caso[0]), aviso + ": vem da ponta")
			assert_almost_eq(_cents(float(stream.mix_rate) / HZ[instrument]), 100.0 * caso[1], 0.2,
				aviso + ": velocidade")
			assert_almost_eq(stream.data.size() / 2.0 / stream.mix_rate, 0.5, 0.001, aviso + ": duração")

func _pico(stream: AudioStreamWAV) -> int:
	var pico := 0
	for i in range(0, stream.data.size(), 2):
		pico = maxi(pico, absi(stream.data.decode_s16(i)))
	return pico

## As partituras trazem notas de 63 ms, que o ataque lento da gravação e a soltura apagavam. Toda
## nota abaixo de 0,25 s das fases chega a pelo menos metade do volume dela inteira, no mesmo tempo
## e sem estalo nas pontas.
func test_a_short_note_of_the_levels_is_heard_on_every_instrument():
	var curtas := {}
	for level in LevelCatalog.ALL:
		for i in mini(level.notes.size(), level.note_durations.size()):
			var duracao: float = level.note_durations[i] * 60.0 / level.bpm
			if duracao < 0.25:
				var freq := float(NoteMapping.frequency_for(level.notes[i], level.octave_of(i)))
				curtas["%.0f Hz %.4f s" % [freq, duracao]] = [freq, duracao]
	assert_gt(curtas.size(), 50, "pré-condição: há notas curtas")
	for instrument in GRAVADOS:
		var inteiras := {}
		var fracas: Array = []
		var estalos: Array = []
		for nome: String in curtas:
			var freq: float = curtas[nome][0]
			var duracao: float = curtas[nome][1]
			if not inteiras.has(freq):
				inteiras[freq] = _pico(_stream(freq, 0.6, instrument))
			var stream := _stream(freq, duracao, instrument)
			if _pico(stream) < inteiras[freq] * 0.5:
				fracas.append(nome)
			if stream.data.size() != int(duracao * stream.mix_rate) * 2 or stream.data.decode_s16(0) != 0 \
					or stream.data.decode_s16(stream.data.size() - 2) != 0:
				estalos.append(nome)
		assert_eq(fracas.size(), 0, "%s: %d notas quase mudas, como %s" % [instrument, fracas.size(),
			fracas.slice(0, 3)])
		assert_eq(estalos.size(), 0, "%s: tempo ou pontas erradas, como %s" % [instrument,
			estalos.slice(0, 3)])

## Os três Dó6 das partituras, na frequência que o jogo pede (Hz inteiro).
func test_the_high_c_of_the_notebooks_sounds_in_tune_on_the_violin():
	var alvo := float(NoteMapping.frequency_for("C4", 6))
	var stream := _stream(alvo, 0.6, "violin")
	assert_true(_vem_da_gravacao(stream, "violin", 83))
	assert_almost_eq(_desvio_soado(stream, alvo), _desvio_soado(_stream(_freq(83), 0.6, "violin"), _freq(83)), 3.0)

func test_below_middle_c_the_flute_plays_the_same_note_an_octave_up():
	for midi in range(48, 60):
		var som := _stream(_freq(midi), 0.5, "flute")
		assert_true(_vem_da_gravacao(som, "flute", midi + 12), "midi %d: a gravação da oitava de cima" % midi)
		var coma := _stream(_freq(midi) * 81.0 / 80.0, 0.5, "flute")
		assert_true(_vem_da_gravacao(coma, "flute", midi + 12), "midi %d com coma" % midi)
		assert_almost_eq(_cents(coma.mix_rate / 44100.0), _cents(81.0 / 80.0), 0.1, "midi %d com coma" % midi)

## Nada do que a flauta ou o violão podem ser chamados a tocar é sintetizado: qualquer uma das doze
## notas (errar também soa), nas oitavas 3 a 5 do que se pede e na 4ª (andando livre). Na 6ª só há
## o Dó dos cadernos; um erro ali, longe da faixa, segue sintetizado.
func test_nothing_the_flute_or_the_guitar_can_be_asked_for_is_synthesized():
	var oitavas := {4: true}
	for level in LevelCatalog.ALL:
		for i in level.notes.size():
			if level.octave_of(i) < 6:
				oitavas[level.octave_of(i)] = true
	for instrument in ["flute", "guitar"]:
		AudioManager.set_instrument(instrument)
		assert_eq(AudioManager.get_instrument(), instrument)
		for oitava in oitavas:
			for key in NoteMapping.NOTES:
				assert_not_null(AudioManager._gravacao(NoteMapping.frequency_for(key, oitava)),
					"%s: %s na oitava %d" % [instrument, key, oitava])

## Nos cadernos o instrumento é o que se escolher, e toda nota pedida, os Dó6 também, é gravação.
func test_every_note_the_notebooks_ask_for_is_a_recording_on_every_instrument():
	var pedidas := {}
	for level in LevelCatalog.ALL.filter(func(l): return l.chapter >= 101):
		for i in level.notes.size():
			pedidas["%s %d" % [level.notes[i], level.octave_of(i)]] = [level.notes[i], level.octave_of(i)]
	assert_true(pedidas.has("C4 6"), "pré-condição: há Dó6")
	for instrument in GRAVADOS:
		AudioManager.set_instrument(instrument)
		for pedida: Array in pedidas.values():
			assert_not_null(AudioManager._gravacao(NoteMapping.frequency_for(pedida[0], pedida[1])),
				"%s: %s na oitava %d" % [instrument, pedida[0], pedida[1]])

func test_the_settings_credit_the_flute_and_guitar_samples():
	var settings = SettingsScene.instantiate()
	add_child_autofree(settings)
	var textos: Array = settings.find_children("*", "Label", true, false).map(func(l): return l.text)
	assert_true(textos.any(func(t): return "Flauta e violão: Philharmonia Orchestra (CC BY-SA 3.0)" in t), "crédito")
	var creditos := FileAccess.get_file_as_string("res://assets/som/CREDITOS.md")
	for trecho in ["`flute/`", "`guitar/`", "gerar_flute.py", "gerar_guitar.py"]:
		assert_true(trecho in creditos, "CREDITOS.md cita " + trecho)

## As exportações levam todos os recursos, e nenhum filtro delas tira uma gravação do pacote.
func test_the_exports_carry_every_recording():
	var cfg := ConfigFile.new()
	assert_eq(cfg.load("res://export_presets.cfg"), OK)
	var presets := Array(cfg.get_sections()).filter(func(s: String): return not s.ends_with(".options"))
	assert_eq(presets.size(), 2, "Web e Android")
	for secao in presets:
		assert_eq(cfg.get_value(secao, "export_filter"), "all_resources")
		var filtros := str(cfg.get_value(secao, "exclude_filter", "")).split(",", false)
		for instrumento in FAIXA:
			var fora: Array = []
			for midi in range(FAIXA[instrumento][0], FAIXA[instrumento][1] + 1):
				var arquivo := "assets/som/%s/%d.wav" % [instrumento, midi]
				var excluido := Array(filtros).any(func(f: String):
					return arquivo.matchn(f.strip_edges()) or arquivo.get_file().matchn(f.strip_edges()))
				if excluido or not ResourceLoader.exists("res://" + arquivo):
					fora.append(midi)
			assert_eq(fora, [], "%s: %s" % [cfg.get_value(secao, "name"), instrumento])

func test_the_settings_credit_the_violin_samples():
	var settings = SettingsScene.instantiate()
	add_child_autofree(settings)
	var textos: Array = settings.find_children("*", "Label", true, false).map(func(l): return l.text)
	assert_true(textos.any(func(t): return "Violino: Philharmonia Orchestra (CC BY-SA 4.0)" in t), "crédito do violino")
	# Com o nome que a folha de instrumentos usa.
	assert_true(textos.any(func(t): return "Violoncelo: Philharmonia Orchestra (CC BY-SA 3.0)" in t), "crédito do violoncelo")
