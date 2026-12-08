extends GutTest

func test_chapter_2_levels_exist_and_have_metadata():
	var levels = LevelCatalog.by_chapter(2)
	assert_eq(levels.size(), 4, "Capítulo 2 deve ter exatamente 4 fases")
	
	var expected_ids := ["ch2_sem_baba", "ch2_gravacao_esquecida", "ch2_treino_bairro", "ch2_ligacao_maestro"]
	for i in range(4):
		var lvl = levels[i]
		assert_eq(lvl.id, expected_ids[i])
		assert_eq(lvl.chapter, 2)
		assert_eq(lvl.level_number, i + 1)
		assert_false(lvl.title.is_empty())
		assert_false(lvl.song_title.is_empty(), "Fase %s deve ter música clássica definida" % lvl.id)
		assert_false(lvl.composer.is_empty(), "Fase %s deve ter compositor definido" % lvl.id)
		assert_false(lvl.beacon_sound_id.is_empty(), "Fase %s deve ter farol sonoro" % lvl.id)
		assert_false(lvl.beacon_hint.is_empty(), "Fase %s deve ter dica de farol" % lvl.id)

func test_chapter_2_beacons_in_audio_manager():
	var expected_beacons := ["gate_latch", "cello_drone", "fountain_birds", "shop_bell"]
	for i in range(expected_beacons.size()):
		var b: String = expected_beacons[i]
		assert_eq(LevelCatalog.by_chapter(2)[i].beacon_sound_id, b)
		var stream = AudioManager.get_beacon_stream(b)
		assert_not_null(stream, "Farol %s deve ser sintetizado pelo AudioManager" % b)

# Peças provisórias, herdadas dos níveis de onde vieram as melodias.
func test_chapter_2_classical_songs_in_public_domain():
	var lvl_2_1 = LevelCatalog.by_id("ch2_sem_baba")
	assert_eq(lvl_2_1.song_title, "Musette em Ré Maior (BWV Anh. 126)")
	assert_eq(lvl_2_1.composer, "J.S. Bach (1725)")

	var lvl_2_2 = LevelCatalog.by_id("ch2_gravacao_esquecida")
	assert_eq(lvl_2_2.song_title, "Élégie, Op. 24")
	assert_eq(lvl_2_2.composer, "Gabriel Fauré (1880)")
	assert_eq(lvl_2_2.instrument, "cello")

	var lvl_2_3 = LevelCatalog.by_id("ch2_treino_bairro")
	assert_eq(lvl_2_3.song_title, "Primavera: Allegro (Op. 8 nº 1)")
	assert_eq(lvl_2_3.composer, "Antonio Vivaldi (1725)")

	var lvl_2_4 = LevelCatalog.by_id("ch2_ligacao_maestro")
	assert_eq(lvl_2_4.song_title, "Ah! vous dirai-je, maman (K. 265)")
	assert_eq(lvl_2_4.composer, "W.A. Mozart (1781)")
	assert_eq(lvl_2_4.instrument, "cello")

func test_chapter_2_visual_scaffolding_progression():
	var lvl_2_1 = LevelCatalog.by_id("ch2_sem_baba")
	assert_eq(lvl_2_1.default_cue_level, 1, "2.1 deve usar Pista 1 (freq + cor)")
	assert_true(lvl_2_1.show_floor)
	assert_true(lvl_2_1.show_visual_cues)

	var lvl_2_2 = LevelCatalog.by_id("ch2_gravacao_esquecida")
	assert_eq(lvl_2_2.default_cue_level, 1, "2.2 deve usar Pista 1 (freq + cor)")
	assert_true(lvl_2_2.show_floor)
	assert_true(lvl_2_2.show_visual_cues)

	var lvl_2_3 = LevelCatalog.by_id("ch2_treino_bairro")
	assert_eq(lvl_2_3.default_cue_level, 2, "2.3 deve usar Pista 2 (só cor)")
	assert_true(lvl_2_3.show_floor)
	assert_false(lvl_2_3.show_visual_cues, "2.3 deve retirar pistas visuais de chão")

	var lvl_2_4 = LevelCatalog.by_id("ch2_ligacao_maestro")
	assert_eq(lvl_2_4.default_cue_level, 2, "2.4 deve usar Pista 2 (só cor)")
	assert_true(lvl_2_4.show_floor)
	assert_false(lvl_2_4.show_visual_cues)

# Era o teste do estúdio (antigo 3.3): o gato foi junto com o cômodo para a 2.2.
func test_chapter_2_mimi_in_the_back_room():
	var l2_2 = LevelCatalog.by_id("ch2_gravacao_esquecida")
	assert_eq(l2_2.mobs_data.size(), 1, "Fase 2.2 deve conter o gato Mimi")
	assert_eq(l2_2.mobs_data[0].get("type"), "cat")
	assert_eq(l2_2.mobs_data[0].get("grid"), Vector2i(7, 3))
