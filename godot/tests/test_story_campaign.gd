extends GutTest

# A campanha da história: as cenas 1.1 a 3.3 de docs/story.md, em ordem.
# Melodias, peças e cenários são provisórios, reaproveitados dos níveis anteriores.
# Os textos (título, bilhetes e falas) moram em scripts/Roteiro.gd e podem mudar à
# vontade: aqui só se confere a estrutura deles.

const PlaygroundScene := preload("res://scenes/Playground.tscn")
const LevelSelectScene := preload("res://scenes/LevelSelectScreen.tscn")
const SinglePath := preload("res://scripts/SinglePath.gd")
const Roteiro := preload("res://scripts/Roteiro.gd")

const TEST_SAVE_PATH := "user://test_story_campaign_save.json"
## Ritmo de um jogador que pensa antes de cada nota; o Ato III precisa permitir.
const SECONDS_PER_NOTE := 4.0
## No escuro e só de ouvido erra-se: o relógio aguenta alguns erros nesse ritmo.
const MISSES_TOLERATED := 3
## De Arthur ao canto da sala visível, logo acima dos controles, na unidade de
## distância do shader (px / 1280): ele fica em (360, 573) e o canto em (0, 889).
const PLAY_AREA_CORNER := 0.374

const SCENES := [
	{ "id": "ch1_tempo_partitura", "num": "1.1", "map": "quarto", "bpm": 60.0, "cue": 0, "limit": 0.0,
		"notes": "Cs4 D4 D4 D4 Ds4 D4", "mobs": [] },
	{ "id": "ch1_gaveta_trancada", "num": "1.2", "map": "quarto_lullaby", "bpm": 66.0, "cue": 0, "limit": 0.0,
		"notes": "E4 E4 G4 E4 E4 G4 E4 G4 C4", "mobs": [["cat", Vector2i(4, 8)]] },
	{ "id": "ch1_cancelamento", "num": "1.3", "map": "sala", "bpm": 72.0, "cue": 0, "limit": 0.0,
		"notes": "C4 Cs4 C4 G4 Cs4 C4 Cs4 C4 G4 Cs4 Cs4 G4 G4 G4", "mobs": [["cat", Vector2i(4, 5)], ["canary", Vector2i(3, 3)]] },
	{ "id": "ch2_sem_baba", "num": "2.1", "map": "jardim_portao", "bpm": 82.0, "cue": 1, "limit": 0.0,
		"notes": "D4 D4 D4 Ds4 B4 D4 D4", "mobs": [["dog", Vector2i(7, 2)], ["postman", Vector2i(3, 4)]] },
	{ "id": "ch2_gravacao_esquecida", "num": "2.2", "map": "estudio_conservatorio", "bpm": 92.0, "cue": 1, "limit": 0.0,
		"notes": "D4 D4 Cs4 D4 D4 D4 D4 D4", "mobs": [["cat", Vector2i(7, 3)]] },
	{ "id": "ch2_treino_bairro", "num": "2.3", "map": "praca_chafariz", "bpm": 104.0, "cue": 2, "limit": 0.0,
		"notes": "D4 D4 D4 Ds4 D4 D4 D4", "mobs": [["pigeon", Vector2i(7, 4)], ["pigeon", Vector2i(8, 3)], ["baker", Vector2i(9, 4)]] },
	{ "id": "ch2_ligacao_maestro", "num": "2.4", "map": "padaria_calcada", "bpm": 114.0, "cue": 2, "limit": 0.0,
		"notes": "D4 D4 G4 D4 D4 Cs4 D4 Ds4", "mobs": [["pedestrian", Vector2i(4, 3)], ["baker", Vector2i(7, 3)]] },
	{ "id": "ch3_rumo_estacao", "num": "3.1", "map": "largo_matriz", "bpm": 122.0, "cue": 3, "limit": 60.0,
		"notes": "C4 C4 Cs4 G4 C4 C4 Cs4 G4 C4 C4", "mobs": [] },
	{ "id": "ch3_saguao_embarque", "num": "3.2", "map": "estacao_plataforma", "bpm": 130.0, "cue": 3, "limit": 45.0,
		"notes": "C4 C4 C4 C4 C4 C4 C4", "mobs": [] },
	{ "id": "ch3_porta_vagao", "num": "3.3", "map": "teatro_palco", "bpm": 136.0, "cue": 3, "limit": 50.0,
		"notes": "Fs4 Fs4 G4 Fs4 Fs4 Fs4 Fs4 Fs4", "mobs": [] },
]

var _level_before = null

func before_each():
	_level_before = LevelManager.current_level
	LevelManager.is_sandbox = true
	SaveManager.save_file_path = TEST_SAVE_PATH
	if FileAccess.file_exists(TEST_SAVE_PATH):
		DirAccess.remove_absolute(TEST_SAVE_PATH)
	SaveManager.load_data()

func after_each():
	if FileAccess.file_exists(TEST_SAVE_PATH):
		DirAccess.remove_absolute(TEST_SAVE_PATH)
	SaveManager.save_file_path = SaveManager.DEFAULT_SAVE_PATH
	SaveManager.load_data()
	LevelManager.current_level = _level_before
	LevelManager.is_sandbox = true
	CueSettings.set_level(0)
	InputModeSettings.set_mode(InputModeSettings.Mode.JOYSTICK)

func _act(chapter: int) -> Array:
	return LevelCatalog.by_chapter(chapter)

func test_campaign_is_the_ten_scenes_of_the_script_before_the_notebooks():
	var expected: Array = SCENES.map(func(s): return s.id)
	var story: Array = LevelCatalog.ALL.filter(func(l): return l.chapter <= 3).map(func(l): return l.id)
	assert_eq(story, expected)
	var head: Array = LevelCatalog.ALL.slice(0, SCENES.size()).map(func(l): return l.id)
	assert_eq(head, expected, "a campanha vem antes dos cadernos: a ordem do catálogo é a da história")

func test_each_scene_has_the_number_map_tempo_and_melody():
	for s in SCENES:
		var lvl = LevelCatalog.by_id(s.id)
		assert_not_null(lvl, s.id)
		if lvl == null:
			continue
		assert_eq("%d.%d" % [lvl.chapter, lvl.level_number], s.num, s.id)
		assert_eq(lvl.map_id, s.map, s.id)
		assert_eq(lvl.bpm, s.bpm, s.id)
		assert_eq(" ".join(PackedStringArray(lvl.notes)), s.notes, s.id)
		assert_eq(lvl.instrument, "cello", "%s: Arthur toca violoncelo" % s.id)
		assert_eq(lvl.default_input_mode, InputModeSettings.Mode.JOYSTICK, s.id)
		assert_false(lvl.beacon_sound_id.is_empty(), s.id)
		assert_false(lvl.beacon_hint.is_empty(), s.id)

func test_every_scene_of_the_campaign_takes_its_texts_from_the_script():
	for lvl in LevelCatalog.ALL.filter(func(l): return l.chapter <= 3):
		assert_true(Roteiro.CENAS.has(lvl.id), "%s: falta a cena no Roteiro.gd" % lvl.id)
		var cena: Dictionary = Roteiro.CENAS.get(lvl.id, {})
		assert_eq(lvl.title, cena.get("titulo"), lvl.id)
		assert_eq(lvl.story_intro, cena.get("abertura"), lvl.id)
		assert_eq(lvl.story_outro, cena.get("fechamento"), lvl.id)
		assert_eq(lvl.dialogue_before, cena.get("antes", []), lvl.id)
		assert_eq(lvl.dialogue_after, cena.get("depois", []), lvl.id)
		for text in [lvl.title, lvl.story_intro, lvl.story_outro]:
			assert_false(text.strip_edges().is_empty(), "%s: título e bilhetes não ficam vazios" % lvl.id)
		for quote in ["\"", "“", "”"]:
			assert_false((lvl.story_intro + lvl.story_outro).contains(quote), "%s: a tela já põe as aspas" % lvl.id)

## Pega erro de digitação: id que não é cena, chave trocada, falante que não existe.
func test_the_script_has_no_stray_scene_key_speaker_or_empty_line():
	var campaign: Array = LevelCatalog.ALL.filter(func(l): return l.chapter <= 3).map(func(l): return l.id)
	for id in Roteiro.CENAS:
		assert_has(campaign, id, "%s: não é uma cena da campanha" % id)
		var cena: Dictionary = Roteiro.CENAS[id]
		for key in cena:
			assert_has(["titulo", "abertura", "fechamento", "antes", "depois"], key, id)
		for moment in ["antes", "depois"]:
			for line in cena.get(moment, []):
				var keys: Array = line.keys()
				keys.sort()
				assert_eq(keys, ["quem", "texto"], "%s %s" % [id, moment])
				assert_has(Roteiro.QUEM_FALA, line.get("quem"), "%s %s" % [id, moment])
				assert_false(str(line.get("texto", "")).strip_edges().is_empty(), "%s %s" % [id, moment])

func test_the_notebooks_have_no_lines():
	for lvl in LevelCatalog.ALL.filter(func(l): return l.chapter > 3):
		assert_eq(lvl.dialogue_before, [], lvl.id)
		assert_eq(lvl.dialogue_after, [], lvl.id)

func test_hud_clue_gets_poorer_and_the_controls_lose_names_and_then_colors():
	for s in SCENES:
		var lvl = LevelCatalog.by_id(s.id)
		if lvl == null:
			fail_test("falta a cena " + s.id)
			continue
		assert_eq(lvl.default_cue_level, s.cue, s.id)
		assert_eq(lvl.get("remove_control_names"), lvl.chapter >= 2, s.id)
		assert_eq(lvl.remove_control_colors, lvl.chapter == 3, s.id)

func test_act_one_sees_the_house_and_loses_the_periphery_little_by_little():
	var act := _act(1)
	assert_eq(act.size(), 3)
	for lvl in act:
		assert_eq(lvl.vision_mode, "full", lvl.id)
		assert_gt(lvl.vision_darkness, 0.0, "%s: sem darkness o shader não desenha vinheta" % lvl.id)
	for i in range(1, act.size()):
		assert_lt(act[i].vision_vignette, act[i - 1].vision_vignette, act[i].id)
		assert_gt(act[i].vision_darkness, act[i - 1].vision_darkness, act[i].id)
		assert_gt(act[i].vision_blur, act[i - 1].vision_blur, act[i].id)
		assert_gt(act[i].vision_desaturation, act[i - 1].vision_desaturation, act[i].id)

## Escurecimento da vinheta a `dist` de Arthur parado. Espelha a conta de
## shaders/vision_impairment.gdshader, com a vignette_softness padrão (0,45).
func _vignette_darkening(lvl, dist: float) -> float:
	var start := maxf(0.12, lvl.vision_vignette * 0.28) * 1.25
	var end := maxf(start + 0.15, lvl.vision_vignette + 0.45)
	return smoothstep(start, end, dist) * clampf(lvl.vision_darkness * 0.60, 0.0, 0.68)

func test_act_one_vignette_can_actually_be_seen():
	var floors := [0.09, 0.15, 0.28]
	var act := _act(1)
	for i in range(act.size()):
		assert_gt(_vignette_darkening(act[i], PLAY_AREA_CORNER), floors[i], act[i].id)

func test_act_two_looks_through_a_front_cone():
	var act := _act(2)
	assert_eq(act.size(), 4)
	if act.size() != 4:
		return
	for lvl in act:
		assert_eq(lvl.vision_mode, "cone", lvl.id)
		assert_eq(lvl.vision_blur, 0.0, lvl.id)
	assert_eq(act.map(func(l): return l.cone_angle_deg), [50.0, 70.0, 60.0, 100.0])
	assert_eq(act.map(func(l): return l.cone_motion_boost_deg), [0.0, 0.0, 30.0, 0.0])
	assert_eq(act.map(func(l): return l.cone_softness), [0.18, 0.18, 0.18, 0.45])

func test_act_three_is_dark_and_timed_with_room_to_finish():
	var act := _act(3)
	assert_eq(act.size(), 3)
	for lvl in act:
		assert_eq(lvl.vision_mode, "blackout", lvl.id)
		assert_gte(lvl.time_limit_sec, (lvl.total_steps() + MISSES_TOLERATED) * SECONDS_PER_NOTE, lvl.id)
	for s in SCENES:
		var lvl = LevelCatalog.by_id(s.id)
		if lvl != null:
			assert_eq(lvl.time_limit_sec, s.limit, s.id)

func test_act_three_can_be_finished_after_a_few_misses():
	for lvl in _act(3):
		_play_through(lvl, MISSES_TOLERATED)

func test_each_scene_has_its_mobs_and_none_stands_on_the_path():
	for s in SCENES:
		var lvl = LevelCatalog.by_id(s.id)
		if lvl == null:
			fail_test("falta a cena " + s.id)
			continue
		var found: Array = lvl.mobs_data.map(func(m): return [m.type, m.grid])
		assert_eq(found, s.mobs, s.id)
		var path: Array = SinglePath.path_cells(MapPresets.by_id(lvl.map_id).start_grid, lvl.notes, SinglePath.jumps_in(lvl))
		var on_path: Array = lvl.mobs_data.filter(func(m): return path.has(m.grid)).map(func(m): return m.name)
		assert_eq(on_path, [], "%s: quem para no caminho fica em cima de Arthur" % s.id)

func test_next_level_walks_the_story_and_ends_at_the_wagon_door():
	for i in range(SCENES.size() - 1):
		var next = LevelCatalog.get_next_level(SCENES[i].id)
		assert_eq(next.id if next != null else "", SCENES[i + 1].id, SCENES[i].id)
	assert_null(LevelCatalog.get_next_level(SCENES[-1].id))

func test_a_new_save_opens_only_the_first_scene_of_the_story():
	assert_eq(LevelCatalog.get_first_level().id, SCENES[0].id)
	assert_eq(SaveManager.get_default_data()["unlocked_levels"], [SCENES[0].id])
	for i in range(SCENES.size()):
		assert_eq(SaveManager.is_level_unlocked(SCENES[i].id), i == 0, SCENES[i].id)

## Texto dos cards em cartaz (os do capítulo anterior ainda estão na fila para sair).
func _diary_text(screen: Control) -> String:
	var out := ""
	for card in screen._cards_container.get_children():
		if card.is_queued_for_deletion():
			continue
		for label in card.find_children("*", "Label", true, false):
			out += label.text + "\n"
	return out

func test_diary_keeps_the_bilhetes_of_locked_scenes_to_itself():
	var screen: Control = LevelSelectScene.instantiate()
	add_child_autofree(screen)
	for chapter in [1, 2, 3]:
		screen._populate_levels_for_chapter(chapter)
		var text := _diary_text(screen)
		for s in SCENES.filter(func(s): return s.num.begins_with(str(chapter))):
			assert_eq(text.contains(LevelCatalog.by_id(s.id).story_intro), s.num == "1.1", s.id)
	SaveManager.unlock_level(SCENES[-1].id)
	screen._populate_levels_for_chapter(3)
	assert_string_contains(_diary_text(screen), LevelCatalog.by_id(SCENES[-1].id).story_intro)

func test_diary_does_not_name_the_provisional_maps_of_the_story():
	var screen: Control = LevelSelectScene.instantiate()
	add_child_autofree(screen)
	for chapter in [1, 2, 3]:
		screen._populate_levels_for_chapter(chapter)
		var text := _diary_text(screen)
		for lvl in _act(chapter):
			assert_false(text.contains("• %s •" % screen._format_scenario_name(lvl.map_id)), lvl.id)
		assert_false(text.contains("Padaria"), "a 2.4 é a mercearia de Dona Rosa")
	screen._populate_levels_for_chapter(1)
	screen._first_focusable.focus_entered.emit()
	assert_false(AccessibleAnnouncer._last_announced_text.contains("Cenário"), "nem o leitor de tela")
	screen._populate_levels_for_chapter(101)
	var suzuki = LevelCatalog.by_chapter(101)[0]
	assert_string_contains(_diary_text(screen), "• %s •" % screen._format_scenario_name(suzuki.map_id))

func test_chapters_carry_the_names_of_the_acts():
	var names := ["A Casa Pesada", "O Bairro", "A Estação de Trem"]
	var screen: Control = LevelSelectScene.instantiate()
	add_child_autofree(screen)
	for i in range(names.size()):
		var info: Dictionary = LevelCatalog.get_chapter_info(i + 1)
		assert_string_contains(str(info.get("title")), names[i])
		assert_eq(screen._chapter_opt.get_item_text(i), info.get("title"), "o seletor repete o título do catálogo")
		assert_eq(screen._chapter_opt.get_item_metadata(i), i + 1)
		assert_false(info.has("teasers"), "capítulo com cenas não precisa de 'em breve'")

func test_every_scene_can_be_finished_in_the_playground():
	for s in SCENES:
		var lvl = LevelCatalog.by_id(s.id)
		if lvl == null:
			fail_test("falta a cena " + s.id)
			continue
		_play_through(lvl)

## Joga a cena inteira: ouve, responde nota a nota e assiste à repetição até o fim.
## Cada erro (nas primeiras `misses` notas) gasta o mesmo tempo de um acerto.
func _play_through(lvl, misses: int = 0) -> void:
	LevelManager.is_sandbox = false  # estrela e desbloqueio são coisa da campanha
	LevelManager.select_level(lvl.id)
	var p = PlaygroundScene.instantiate()
	add_child_autofree(p)
	p._begin_preset(lvl.id, lvl.default_cue_level, lvl.default_input_mode)
	var c = p._conductor
	while c.phase == c.Phase.PREVIEW:
		c._advance()
	var map = MapPresets.by_id(lvl.map_id)
	var path: Array = SinglePath.path_cells(map.start_grid, lvl.notes, SinglePath.jumps_in(lvl))
	var steps := 0  # notas de movimento já tocadas: o Si não anda
	for i in range(lvl.notes.size()):
		if i < misses:
			c.tick_clock(SECONDS_PER_NOTE)
			p._on_note_triggered("A4")  # nota de ação: errada em qualquer melodia
			p._character._exit_trip()
		c.tick_clock(SECONDS_PER_NOTE)
		assert_eq(c.phase, c.Phase.CALL, "%s: o tempo acabou antes da nota %d" % [lvl.id, i])
		p._on_note_triggered(lvl.notes[i])
		if NoteMapping.is_movement_note(lvl.notes[i]):
			steps += 1
		if i < lvl.notes.size() - 1:
			assert_eq(p._character.grid_position, path[steps], "%s: passo %d" % [lvl.id, i])
	assert_eq(c.phase, c.Phase.REPLAY, lvl.id)
	while c.phase == c.Phase.REPLAY:
		c._advance()
	assert_eq(p._character.grid_position, map.goal_grid, "%s: chega ao objetivo" % lvl.id)
	if not lvl.dialogue_after.is_empty():
		assert_null(p._victory_modal, "%s: as falas vêm antes da vitória" % lvl.id)
		p._dialogue_modal.skip()
	assert_not_null(p._victory_modal, lvl.id)
	if misses == 0:
		assert_eq(SaveManager.get_level_stars(lvl.id), 3, "%s: sem erro nem esbarrão" % lvl.id)
	var next = LevelCatalog.get_next_level(lvl.id)
	if next != null:
		assert_true(SaveManager.is_level_unlocked(next.id), "%s libera a cena seguinte" % lvl.id)
