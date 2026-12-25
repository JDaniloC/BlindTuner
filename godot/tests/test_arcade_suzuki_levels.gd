extends GutTest
## Testes de validação dos níveis do Modo Arcade (cadernos dos volumes 1 a 3, em partes).
## Valida capítulos, metadados, faróis procedurais, mobs (Canário, Gato, Cão) e caminhos livres de colisão.

const CanaryMobScript := preload("res://scripts/mobs/CanaryMob.gd")
const BaseMobScript := preload("res://scripts/mobs/BaseMob.gd")

func test_suzuki_chapters_in_catalog():
	var ch101 = LevelCatalog.get_chapter_info(101)
	assert_eq(ch101.get("status"), "available")
	assert_true(str(ch101.get("title")).contains("Caderno 1"))

	var ch102 = LevelCatalog.get_chapter_info(102)
	assert_eq(ch102.get("status"), "available")
	assert_true(str(ch102.get("title")).contains("Caderno 2"))

## Os cadernos são partituras para violino, e nenhuma nota deles cai no som sintetizado.
func test_the_notebooks_play_the_violin_with_recordings():
	var notebooks: Array = LevelCatalog.ALL.filter(func(l): return l.chapter >= 101)
	assert_gt(notebooks.size(), 17)
	AudioManager.set_instrument("violin")
	for level in notebooks:
		assert_eq(level.instrument, "violin", level.id)
		for i in level.notes.size():
			var note: String = level.notes[i]
			if not NoteMapping.is_rest(note):
				assert_not_null(AudioManager._gravacao(NoteMapping.frequency_for(note, level.octave_of(i))),
					"%s: %s na oitava %d" % [level.id, note, level.octave_of(i)])
	AudioManager.set_instrument("piano")

## [peça, título, farol, trecho do nome da música]: o que a casa diz de cada uma.
const CASAS := [
	["1_1", "A Janela e as Estrelas da Noite", "music_box", "Brilha, Brilha Estrelinha"],
	["1_2", "O Barquinho no Riacho", "watering_can", "Remando Suavemente"],
	["1_3", "A Janela Batendo no Vento", "window_wind", "Canção do Vento"],
	["1_4", "O Recado da Tia Rhody", "keys_jingle", "Tia Rhody"],
	["1_16", "A Samambaia da Sala", "watering_can", "O Fazendeiro Alegre"],
	["1_17", "Cadê os Meus Óculos?", "wrist_watch", "Gavota"],
	["2_3", "A Fuga do Gato Mimi", "cat_bell", "Coro dos Caçadores"],
	["2_5", "A Valsa da Vassoura", "broom_sweep", "Valsa"],
	["2_10", "O Pêndulo da Meia-Noite", "clock", "Gavota"],
	["2_11", "O Molho de Chaves Antigo", "keys_jingle", "Minueto em Sol Maior"],
	["3_3", "O Aroma do Café Moído", "coffee_grinder", "Gavota em Sol menor"],
	["3_7", "O Chá na Cozinha Tarde da Noite", "tea_cup", "Bourrée"],
]

func test_each_song_keeps_its_name_in_the_house():
	for casa: Array in CASAS:
		var fase = LevelCatalog.by_id("arcade_suzuki_%s_1" % casa[0])
		assert_not_null(fase, casa[0])
		assert_eq(fase.piece_title, casa[1], casa[0])
		assert_eq(fase.beacon_sound_id, casa[2], casa[0])
		assert_string_contains(fase.song_title, casa[3], casa[0])
		assert_eq(fase.instrument, "violin", casa[0])

func test_suzuki_audio_beacons():
	var beacons := [
		"window_wind", "wrist_watch", "watering_can", "tea_cup",
		"cat_bell", "broom_sweep", "keys_jingle"
	]
	for b in beacons:
		var stream = AudioManager.get_beacon_stream(b)
		assert_not_null(stream, "Stream do farol %s não deve ser nulo" % b)
		assert_true(stream is AudioStreamWAV)
		assert_eq(stream.mix_rate, 44100)
		assert_eq(stream.format, AudioStreamWAV.FORMAT_16_BITS)
		assert_gt(stream.data.size(), 0, "Dados de áudio para %s não podem ser vazios" % b)

## Os bichos acompanham a música: todas as partes dela têm os mesmos.
func test_suzuki_mobs_placement():
	var bichos := {"1_6": ["canary"], "1_17": ["cat"], "2_3": ["cat"], "2_11": ["dog"],
		"3_4": ["postman", "pigeon"]}
	for peca: String in bichos:
		var partes: Array = LevelCatalog.ALL.filter(func(l): return l.piece_id == peca)
		assert_gt(partes.size(), 0, peca)
		for fase in partes:
			assert_eq(fase.mobs_data.map(func(m): return m["type"]), bichos[peca], fase.id)

func test_canary_mob_properties_and_reactions():
	var canary = CanaryMobScript.new()
	add_child_autofree(canary)
	canary.setup(Vector2i(5, 3), "Piu-Piu")
	
	assert_eq(canary.grid_position, Vector2i(5, 3))
	assert_eq(canary.mob_name, "Piu-Piu")
	assert_eq(canary.idle_sound_id, "canary_sing")
	assert_eq(canary.alert_sound_id, "canary_flap")
	assert_true(canary.is_passable)
	assert_not_null(canary._sprite.texture, "Textura do canário deve carregar")
	
	watch_signals(canary)
	# Pulso distante (> 2 tiles)
	canary.on_tactile_pulse(Vector2.ZERO, Vector2i(1, 1))
	assert_signal_not_emitted(canary, "alerted")
	
	# Pulso próximo (distância <= 2 tiles)
	canary.on_tactile_pulse(Vector2.ZERO, Vector2i(5, 4))
	assert_signal_emitted(canary, "alerted")
	
	# Pisar no canário
	canary.on_player_moved(Vector2i(5, 3))
	assert_signal_emitted(canary, "stepped_on")

func test_canary_audio_streams():
	for s in ["canary_sing", "canary_flap"]:
		var stream = AudioManager.get_mob_stream(s)
		assert_not_null(stream, "Stream %s não deve ser nulo" % s)
		assert_gt(stream.data.size(), 0, "Stream %s deve conter amostras" % s)
		assert_eq(stream.mix_rate, int(AudioManager.MIX_RATE))

func test_suzuki_initial_unlocked_levels():
	assert_true(SaveManager.is_level_unlocked("arcade_suzuki_1_1_1"), "C1.1 deve estar desbloqueada inicialmente para estudo livre")
	assert_true(SaveManager.is_level_unlocked("arcade_suzuki_2_1_1"), "C2.1 deve estar desbloqueada inicialmente para estudo livre")
