extends GutTest
## Testes de validação do Capítulo 3: A Estação de Trem (Clímax Narrativo)
## Valida o Ato III (0% de visão, relógio, só som), violoncelo solo,
## faróis sonoros e progressão de desbloqueio da história.

func test_chapter_3_metadata():
	var ch3 = LevelCatalog.get_chapter_info(3)
	assert_eq(ch3.get("status"), "available", "Capítulo 3 deve estar disponível")
	assert_true(str(ch3.get("title")).contains("A Estação de Trem"))
	assert_false(str(ch3.get("subtitle", "")).is_empty())

func test_chapter_3_level_count_and_ids():
	var ch3_levels = LevelCatalog.by_chapter(3)
	assert_eq(ch3_levels.size(), 3, "Capítulo 3 deve conter 3 fases (3.1 a 3.3)")

	var expected_ids := [
		"ch3_rumo_estacao",
		"ch3_saguao_embarque",
		"ch3_porta_vagao"
	]
	for i in range(expected_ids.size()):
		assert_eq(ch3_levels[i].id, expected_ids[i])

func test_chapter_3_blindness_and_cello_invariants():
	var ch3_levels = LevelCatalog.by_chapter(3)
	for lvl in ch3_levels:
		assert_eq(lvl.instrument, "cello", "Fase %s deve utilizar violoncelo solo" % lvl.id)
		assert_true(lvl.show_floor, "Fase %s mantém o chão para quem desliga os efeitos visuais" % lvl.id)
		assert_eq(lvl.default_cue_level, 3, "Fase %s deve estar no nível de pista 3 (só som)" % lvl.id)
		assert_eq(lvl.vision_mode, "blackout", "Fase %s é 0%% de visão do cenário" % lvl.id)
		assert_true(lvl.remove_control_colors, "Fase %s não pinta os controles" % lvl.id)
		assert_gt(lvl.time_limit_sec, 0.0, "Fase %s tem relógio" % lvl.id)
		assert_false(lvl.show_visual_cues, "Fase %s não tem pistas visuais do mundo" % lvl.id)

# Peças provisórias, herdadas dos níveis de onde vieram as melodias.
func test_chapter_3_songs_and_composers():
	var l3_1 = LevelCatalog.by_id("ch3_rumo_estacao")
	assert_eq(l3_1.song_title, "See, the Conquering Hero Comes (Judas Macabeu)")
	assert_true(l3_1.composer.contains("Händel"))
	assert_eq(l3_1.beacon_sound_id, "train_whistle")

	var l3_2 = LevelCatalog.by_id("ch3_saguao_embarque")
	assert_eq(l3_2.song_title, "O Cisne (Le Cygne)")
	assert_true(l3_2.composer.contains("Saint-Saëns"))
	assert_eq(l3_2.beacon_sound_id, "cello_drone")

	var l3_3 = LevelCatalog.by_id("ch3_porta_vagao")
	assert_eq(l3_3.song_title, "Largo da Sinfonia do Novo Mundo (Going Home)")
	assert_true(l3_3.composer.contains("Dvořák"))
	assert_eq(l3_3.beacon_sound_id, "cello_drone")

func test_chapter_3_beacon_audio_streams():
	var beacons := ["ocean_waves", "train_whistle", "cello_drone", "wind_chimes"]
	for b in beacons:
		var stream = AudioManager.get_beacon_stream(b)
		assert_not_null(stream, "Stream para farol %s não deve ser nulo" % b)
		assert_true(stream is AudioStreamWAV)
		assert_eq(stream.mix_rate, 44100)
		assert_eq(stream.format, AudioStreamWAV.FORMAT_16_BITS)
		assert_gt(stream.data.size(), 0)

func test_chapter_3_mobs():
	for lvl in LevelCatalog.by_chapter(3):
		assert_eq(lvl.mobs_data, [], "Fase %s: no escuro não há bicho no caminho" % lvl.id)

func test_story_campaign_progression_chain():
	# 1.3 -> 2.1
	var next_from_1_3 = LevelCatalog.get_next_level("ch1_cancelamento")
	assert_not_null(next_from_1_3)
	assert_eq(next_from_1_3.id, "ch2_sem_baba")

	# 2.4 -> 3.1 (Transição para o Capítulo 3)
	var next_from_2_4 = LevelCatalog.get_next_level("ch2_ligacao_maestro")
	assert_not_null(next_from_2_4)
	assert_eq(next_from_2_4.id, "ch3_rumo_estacao", "Concluir 2.4 deve conduzir ao início do Capítulo 3 (3.1)")

	# 3.1 -> 3.2
	var next_from_3_1 = LevelCatalog.get_next_level("ch3_rumo_estacao")
	assert_not_null(next_from_3_1)
	assert_eq(next_from_3_1.id, "ch3_saguao_embarque")

	# 3.2 -> 3.3
	var next_from_3_2 = LevelCatalog.get_next_level("ch3_saguao_embarque")
	assert_not_null(next_from_3_2)
	assert_eq(next_from_3_2.id, "ch3_porta_vagao")

	# 3.3 encerra a história
	assert_null(LevelCatalog.get_next_level("ch3_porta_vagao"))
