extends GutTest

# A campanha da história: as cenas 1.1 a 3.3 de docs/story.md, em ordem.
# Melodias, peças e cenários são provisórios.
# Os textos (título, bilhetes e falas) moram em scripts/Roteiro.gd e podem mudar à
# vontade: aqui só se confere a estrutura deles.

const PlaygroundScene := preload("res://scenes/Playground.tscn")
const LevelSelectScene := preload("res://scenes/LevelSelectScreen.tscn")
const SinglePath := preload("res://scripts/SinglePath.gd")
const Roteiro := preload("res://scripts/Roteiro.gd")
const SceneryLook := preload("res://scripts/SceneryLook.gd")

const TEST_SAVE_PATH := "user://test_story_campaign_save.json"
## Ritmo de um jogador que pensa antes de cada nota; o Ato III precisa permitir.
const SECONDS_PER_NOTE := 4.0
## No escuro e só de ouvido erra-se: o relógio aguenta alguns erros nesse ritmo.
const MISSES_TOLERATED := 3
## De Arthur ao canto da sala visível, logo acima dos controles, na unidade de
## distância do shader (px / 1280): ele fica em (360, 573) e o canto em (0, 889).
const PLAY_AREA_CORNER := 0.374

const SCENES := [
	{ "id": "ch1_tempo_partitura", "num": "1.1", "map": "casa_estudio", "bpm": 60.0, "cue": 0, "limit": 0.0,
		"notes": "F4 F4 G4 A4 A4 G4 F4 E4 D4 D4 E4 F4 F4 E4 E4", "mobs": [] },
	{ "id": "ch1_gaveta_trancada", "num": "1.2", "map": "quarto_lullaby", "bpm": 66.0, "cue": 0, "limit": 0.0,
		"notes": "E4 E4 F4 E4 D4 C4 D4 E4 E4 F4 E4 D4 E4 A4", "mobs": [["cat", Vector2i(4, 6)]] },
	{ "id": "ch1_cancelamento", "num": "1.3", "map": "casa_cozinha", "bpm": 72.0, "cue": 0, "limit": 0.0,
		"notes": "E4 G4 Fs4 E4 Ds4 E4 Fs4 G4 E4 Fs4 Ds4 E4 G4 Fs4", "mobs": [["cat", Vector2i(5, 4)], ["canary", Vector2i(2, 6)]] },
	{ "id": "ch2_sem_baba", "num": "2.1", "map": "jardim_portao", "bpm": 82.0, "cue": 1, "limit": 0.0,
		"notes": "D4 D4 Ds4 D4 C4 D4 As4 G4 D4 D4 Ds4 D4 B4 C4 D4 D4", "mobs": [["dog", Vector2i(8, 6)], ["postman", Vector2i(3, 10)]] },
	{ "id": "ch2_gravacao_esquecida", "num": "2.2", "map": "estudio_conservatorio", "bpm": 92.0, "cue": 1, "limit": 0.0,
		"notes": "Ds4 G4 F4 Ds4 D4 D4 C4 E4 G4 F4 E4 D4 D4 C4", "mobs": [["cat", Vector2i(7, 5)]] },
	{ "id": "ch2_treino_bairro", "num": "2.3", "map": "praca_chafariz", "bpm": 104.0, "cue": 2, "limit": 0.0,
		"notes": "C4 E4 E4 E4 D4 C4 G4 G4 F4 E4 E4 E4 D4 C4 G4 G4 F4 E4", "mobs": [["pigeon", Vector2i(6, 2)], ["pigeon", Vector2i(7, 3)], ["baker", Vector2i(2, 6)]] },
	{ "id": "ch2_ligacao_maestro", "num": "2.4", "map": "padaria_calcada", "bpm": 114.0, "cue": 2, "limit": 0.0,
		"notes": "D4 F4 Ds4 D4 C4 D4 As4 F4 G4 F4 Ds4 D4 C4 D4 Ds4 F4 D4", "mobs": [["pedestrian", Vector2i(3, 3)], ["baker", Vector2i(7, 5)]] },
	{ "id": "ch3_rumo_estacao", "num": "3.1", "map": "largo_matriz", "bpm": 122.0, "cue": 3, "limit": 80.0,
		"notes": "C4 E4 F4 G4 C4 E4 F4 G4 C4 E4 F4 G4 E4 C4 E4 D4", "mobs": [] },
	{ "id": "ch3_saguao_embarque", "num": "3.2", "map": "estacao_plataforma", "bpm": 130.0, "cue": 3, "limit": 70.0,
		"notes": "D4 F4 E4 D4 E4 G4 F4 E4 D4 C4 E4 G4 F4 E4", "mobs": [] },
	{ "id": "ch3_porta_vagao", "num": "3.3", "map": "teatro_palco", "bpm": 136.0, "cue": 3, "limit": 85.0,
		"notes": "Fs4 A4 G4 Fs4 E4 E4 D4 E4 G4 Fs4 E4 Fs4 A4 G4 Fs4 E4 D4", "mobs": [] },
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
	for lvl in LevelCatalog.ALL.filter(func(l): return l.chapter > 100):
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
	assert_eq(LevelCatalog.by_chapter(1)[0].id, SCENES[0].id)
	assert_eq(SaveManager.get_default_data()["unlocked_levels"], [SCENES[0].id])
	for i in range(SCENES.size()):
		assert_eq(SaveManager.is_level_unlocked(SCENES[i].id), i == 0, SCENES[i].id)

## Tudo o que a lista do Diário escreve, e o que cada cartão fala.
func _diary_text(screen: Control) -> String:
	var out := ""
	for node: Control in screen._cards_container.find_children("*", "Control", true, false):
		if node is Label or node is Button:
			out += node.text + "\n" + node.accessibility_name + "\n"
	return out

## O bilhete é da cena: o Diário não o repete, nem o das cenas já abertas.
func test_the_diary_keeps_the_bilhetes_to_itself():
	var screen: Control = LevelSelectScene.instantiate()
	add_child_autofree(screen)
	for scene in SCENES:
		SaveManager.unlock_level(scene.id)
	screen._mostrar_aba(screen.ABA_DA_PRIMEIRA_VERSAO)
	var text := _diary_text(screen)
	for s in SCENES:
		assert_string_contains(text, LevelCatalog.by_id(s.id).title)
		assert_false(text.contains(LevelCatalog.by_id(s.id).story_intro), s.id)

## Os cartões não dizem o cômodo do mapa: na história os mapas ainda são provisórios, e o
## nome deles contradiria a cena.
func test_the_diary_does_not_name_the_maps():
	var screen: Control = LevelSelectScene.instantiate()
	add_child_autofree(screen)
	for tab in [0, 1]:
		screen._mostrar_aba(tab)
		var text := _diary_text(screen)
		assert_false(text.contains("Padaria"), "a 2.4 é a mercearia de Dona Rosa")
		assert_false(text.contains("Sala da Veneziana"))
		assert_false(text.contains("Farol"), "o farol fica no bilhete")
	screen._mostrar_aba(0)
	screen._first_focusable.focus_entered.emit()
	assert_false(AccessibleAnnouncer._last_announced_text.contains("Cenário"), "nem o leitor de tela")

func test_chapters_carry_the_names_of_the_acts():
	var names := ["A Casa Pesada", "O Bairro", "A Estação de Trem"]
	var screen: Control = LevelSelectScene.instantiate()
	add_child_autofree(screen)
	screen._mostrar_aba(screen.ABA_DA_PRIMEIRA_VERSAO)
	var text := _diary_text(screen)
	for i in range(names.size()):
		var info: Dictionary = LevelCatalog.get_chapter_info(i + 1)
		assert_string_contains(str(info.get("title")), names[i])
		assert_string_contains(text, "Capítulo %d · %s" % [i + 1, names[i]])
		assert_string_contains(text, "“%s”" % info.get("subtitle"))
		assert_false(info.has("teasers"), "capítulo com cenas não precisa de 'em breve'")

func test_every_scene_can_be_finished_in_the_playground():
	for s in SCENES:
		var lvl = LevelCatalog.by_id(s.id)
		if lvl == null:
			fail_test("falta a cena " + s.id)
			continue
		_play_through(lvl)

func _campaign() -> Array:
	return LevelCatalog.ALL.filter(func(l): return l.chapter <= 3)

## Música de verdade: uma frase com ritmo e um caminho que vira várias vezes.
func test_every_scene_plays_a_phrase_with_its_rhythm():
	for lvl in _campaign():
		assert_gte(lvl.notes.size(), 14, lvl.id)
		assert_eq(lvl.note_durations.size(), lvl.notes.size(), "%s: uma duração por nota" % lvl.id)
		var movement := {}
		for note in lvl.notes:
			if NoteMapping.is_movement_note(note):
				movement[note] = true
		assert_gte(movement.size(), 4, "%s: direções diferentes" % lvl.id)
		assert_true(lvl.note_durations.any(func(d): return d != lvl.note_durations[0]),
			"%s: nem todas as notas duram o mesmo" % lvl.id)

## Arthur não atravessa o objeto do objetivo antes de a melodia acabar.
func test_no_scene_crosses_its_goal_before_the_last_step():
	for lvl in _campaign():
		var map = MapPresets.by_id(lvl.map_id)
		var path: Array = SinglePath.path_cells(map.start_grid, lvl.notes, SinglePath.jumps_in(lvl))
		assert_eq(path.find(map.goal_grid), path.size() - 1, lvl.id)

## A fita da 2.2 é o que ele segue no saguão e na porta do vagão.
func test_the_childhood_song_returns_at_the_station():
	for id in ["ch2_gravacao_esquecida", "ch3_saguao_embarque", "ch3_porta_vagao"]:
		assert_eq(LevelCatalog.by_id(id).song_title, "Canção da Infância", id)

## Joga a cena inteira: ouve, responde nota a nota e assiste à repetição até o fim.
## Cada erro (nas primeiras `misses` notas) gasta o mesmo tempo de um acerto.
## Lá# arma a corrida e a direção seguinte corre, na vez do jogador e na repetição.
func test_the_step_after_la_sharp_is_a_run():
	for id in ["ch2_sem_baba", "ch2_ligacao_maestro"]:
		var lvl = LevelCatalog.by_id(id)
		var armed_at: int = lvl.notes.find("As4")
		assert_gt(armed_at, 0, "%s: a melodia tem a corrida" % id)
		var p = _in_call(lvl)
		var c = p._conductor
		for i in range(armed_at + 1):
			p._on_note_triggered(lvl.notes[i])
		var edge: Vector2i = p._character.grid_position
		p._on_note_triggered(lvl.notes[armed_at + 1])
		assert_eq(p._character.state, p._character.State.RUN, "%s: na vez do jogador" % id)
		assert_false(p._character._run_next, "%s: o botão apaga" % id)
		p._character.reset()
		p._character.grid_position = edge
		p._character.position = p._character.grid_to_world(edge)
		p._on_replay_note(lvl.notes[armed_at], armed_at)
		p._on_replay_note(lvl.notes[armed_at + 1], armed_at + 1)
		assert_eq(p._character.state, p._character.State.RUN, "%s: na repetição" % id)

## Depois do Lá# Arthur se assenta na largada; ao soltar a direção, recua e só então corre.
func test_the_step_after_la_sharp_starts_with_the_windup():
	for id in ["ch2_sem_baba", "ch2_ligacao_maestro"]:
		var lvl = LevelCatalog.by_id(id)
		var armed_at: int = lvl.notes.find("As4")
		var p = _in_call(lvl)
		var c = p._character
		for i in range(armed_at + 1):
			p._on_note_triggered(lvl.notes[i])
		# armar no meio de um passo não o congela: a largada vem quando o passo termina
		c._tween.pause()
		c._tween.custom_step(1.0)
		assert_true(String(c._animated_sprite.animation).begins_with("runprep"), "%s: na largada, esperando" % id)
		var edge: Vector2i = c.grid_position
		p._on_note_triggered(lvl.notes[armed_at + 1])
		assert_eq(c.state, c.State.RUN, "%s: na vez do jogador" % id)
		assert_true(String(c._animated_sprite.animation).begins_with("runset"), "%s: recua primeiro (vez do jogador)" % id)
		c.reset()
		c.grid_position = edge
		c.position = c.grid_to_world(edge)
		p._on_replay_note(lvl.notes[armed_at], armed_at)
		assert_true(String(c._animated_sprite.animation).begins_with("runprep"), "%s: na largada (repetição)" % id)
		p._on_replay_note(lvl.notes[armed_at + 1], armed_at + 1)
		assert_eq(c.state, c.State.RUN, "%s: na repetição" % id)
		assert_true(String(c._animated_sprite.animation).begins_with("runset"), "%s: recua primeiro (repetição)" % id)

## A antecipação cabe antes da nota seguinte nas duas cenas, mesmo a 114 bpm, e Arthur não corta a quina.
func test_the_run_windup_fits_before_the_next_note_in_both_scenes():
	for id in ["ch2_sem_baba", "ch2_ligacao_maestro"]:
		var lvl = LevelCatalog.by_id(id)
		var armed_at: int = lvl.notes.find("As4")
		var p = _in_call(lvl)
		var c = p._conductor
		var max_sec: float = c.get_replay_step_sec(armed_at + 1) * 0.9
		var t: Vector2 = p._character.run_step_timing(true, max_sec)
		assert_almost_eq(t.x, p._character.RUN_WINDUP_SEC, 0.0001, "%s: a antecipação inteira" % id)
		assert_lte(t.x + t.y, max_sec, "%s: antecipação + passo cabem no teto" % id)
		assert_gte(max_sec - (t.x + t.y), 0.10, "%s: com folga" % id)
		for i in range(armed_at + 1):
			p._on_note_triggered(lvl.notes[i])
		var edge: Vector2i = p._character.grid_position
		var dir := NoteMapping.direction_for(lvl.notes[armed_at + 1])
		p._character.reset()
		p._character.grid_position = edge
		p._character.position = p._character.grid_to_world(edge)
		p._on_replay_note(lvl.notes[armed_at], armed_at)
		p._on_replay_note(lvl.notes[armed_at + 1], armed_at + 1)
		p._character._tween.pause()
		p._character._tween.custom_step(max_sec)
		assert_eq(p._character.position, p._character.grid_to_world(edge + dir), "%s: chegou antes da nota seguinte" % id)
		assert_eq(String(p._character._animated_sprite.animation).get_slice("_", 0), "idle", id)

## Um erro entre o Lá# e a direção não apaga a corrida que a melodia pede.
func test_a_miss_between_la_sharp_and_the_direction_still_runs():
	var lvl = LevelCatalog.by_id("ch2_sem_baba")
	var armed_at: int = lvl.notes.find("As4")
	var p = _in_call(lvl)
	for i in range(armed_at + 1):
		p._on_note_triggered(lvl.notes[i])
	p._on_note_triggered("Gs4")
	p._character._exit_trip()
	p._on_note_triggered(lvl.notes[armed_at + 1])
	assert_eq(p._character.state, p._character.State.RUN)
	assert_true(String(p._character._animated_sprite.animation).begins_with("runset"),
		"a corrida da melodia também recua antes de correr")

## Na repetição cada passo termina antes da nota seguinte: Arthur não corta as quinas.
func test_the_replay_finishes_each_step_before_the_next_note():
	var lvl = LevelCatalog.by_id("ch2_ligacao_maestro")
	var p = _in_call(lvl)
	# Montar a cena pesa num quadro só, que adiantaria o cronômetro em relação ao passo.
	await get_tree().process_frame
	await get_tree().process_frame
	var c = p._conductor
	var short := -1
	for i in range(1, lvl.notes.size()):
		if NoteMapping.is_movement_note(lvl.notes[i]) and c.get_replay_step_sec(i) < p._character.MOVE_DURATION \
				and not SinglePath.is_jump(lvl.notes, i, true):
			short = i
			break
	assert_gt(short, 0, "a cena tem um passo mais curto que o andar normal")
	var map = MapPresets.by_id(lvl.map_id)
	var path: Array = SinglePath.path_cells(map.start_grid, lvl.notes, true)
	var walked: int = lvl.notes.slice(0, short).filter(NoteMapping.is_movement_note).size()
	p._character.grid_position = path[walked]
	p._character.position = p._character.grid_to_world(path[walked])
	p._on_replay_note(lvl.notes[short], short)
	assert_eq(p._character.grid_position, path[walked + 1], "deu o passo")
	await get_tree().create_timer(c.get_replay_step_sec(short)).timeout
	assert_eq(p._character.position, p._character.grid_to_world(p._character.grid_position))

## Móvel não entra no caminho, em bicho nem na borda, e não fica na frente de porta.
func test_scene_furniture_stays_out_of_the_path_and_of_the_doors():
	for lvl in _campaign():
		var p = _in_call(lvl)
		var map = MapPresets.by_id(lvl.map_id)
		var taken: Array = SinglePath.path_cells(map.start_grid, lvl.notes, SinglePath.jumps_in(lvl))
		taken.append_array(SinglePath.holes(map.start_grid, lvl.notes, SinglePath.jumps_in(lvl)))
		for mob in lvl.mobs_data:
			taken.append(mob.grid)
		if lvl.map_id in ["casa_estudio", "quarto_lullaby", "casa_cozinha", "estudio_conservatorio"]:
			assert_gt(p._furniture_cells.size(), 0, "%s: a casa tem móveis" % lvl.id)
		for cell: Vector2i in p._furniture_cells:
			assert_does_not_have(taken, cell, "%s: móvel no caminho em %s" % [lvl.id, cell])
			assert_true(cell.x > 0 and cell.y > 0 and cell.x < map.size.x and cell.y < map.size.y,
				"%s: móvel fora da sala em %s" % [lvl.id, cell])
		for opening: Vector2i in SceneryLook.OPENINGS.get(lvl.map_id, {}):
			if SceneryLook.opening(lvl.map_id, opening) == "porta":
				assert_false(p._furniture_cells.has(opening + Vector2i(1, 1)),
					"%s: móvel na frente da porta %s" % [lvl.id, opening])

## Os dois primeiros compassos da Primavera repetem o ritmo.
func test_primavera_repeats_its_rhythm():
	var lvl = LevelCatalog.by_id("ch2_treino_bairro")
	assert_eq(lvl.notes.slice(1, 9), lvl.notes.slice(9, 17), "as mesmas notas")
	assert_eq(lvl.note_durations.slice(1, 9), lvl.note_durations.slice(9, 17), "e o mesmo ritmo")

## A cena aberta, já na vez do jogador.
func _in_call(lvl) -> Node:
	LevelManager.is_sandbox = false
	LevelManager.select_level(lvl.id)
	var p = PlaygroundScene.instantiate()
	add_child_autofree(p)
	p._begin_preset(lvl.id, lvl.default_cue_level, lvl.default_input_mode)
	var c = p._conductor
	while c.phase == c.Phase.PREVIEW:
		c._advance()
	return p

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
			p._on_note_triggered("Gs4")  # interagir não está em melodia nenhuma da campanha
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
