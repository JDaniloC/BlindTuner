extends GutTest
## Laboratório dos cadernos (Ajustes > Laboratório): três jeitos de tratar as notas de ação
## (Sol#, Lá, Lá#, Si) nos cadernos Suzuki, para o dono comparar no aparelho. Nada disto muda
## a campanha nem a Prática Livre, e "Como hoje" é o padrão.

const Lab := preload("res://scripts/Laboratorio.gd")
const PlaygroundScene := preload("res://scenes/Playground.tscn")
const SettingsScene := preload("res://scenes/SettingsScreen.tscn")
const SinglePathScript := preload("res://scripts/SinglePath.gd")

## Gravar escolhas e concluir sequências escreve em disco: nunca no save de quem joga.
const TEST_SAVE_PATH := "user://test_laboratorio_save.json"

## "Brilha, Brilha" em Dó: só duas notas de ação (os dois Lás), nenhuma emenda de oitava.
const S11_EM_DO := ["C4", "C4", "G4", "G4", "A4", "A4", "G4", "F4", "F4", "E4", "E4", "D4", "D4", "C4"]

var _level_before = null

func before_each():
	_level_before = LevelManager.current_level
	SaveManager.save_file_path = TEST_SAVE_PATH
	if FileAccess.file_exists(TEST_SAVE_PATH):
		DirAccess.remove_absolute(TEST_SAVE_PATH)
	SaveManager.load_data()
	LevelManager.is_sandbox = true
	InputModeSettings.set_mode(InputModeSettings.Mode.JOYSTICK)

func after_each():
	if FileAccess.file_exists(TEST_SAVE_PATH):
		DirAccess.remove_absolute(TEST_SAVE_PATH)
	SaveManager.save_file_path = SaveManager.DEFAULT_SAVE_PATH
	SaveManager.load_data()
	LevelManager.current_level = _level_before
	LevelManager.is_sandbox = true
	InputModeSettings.set_mode(InputModeSettings.Mode.JOYSTICK)
	CueSettings.set_level(0)

func _playground() -> Node:
	var p = PlaygroundScene.instantiate()
	add_child_autofree(p)
	return p

## Os gestos que o Arthur de fato faz, na ordem.
func _gestures_of(p: Node) -> Array:
	var gestures := []
	p._character.action_performed.connect(func(aid: String, _cell, _dir): gestures.append(aid))
	return gestures

# --- A escolha ---------------------------------------------------------------

func test_the_default_is_how_it_is_today():
	assert_eq(Lab.modo(), Lab.HOJE)

func test_the_choice_is_saved_and_nonsense_is_ignored():
	Lab.definir(Lab.SO_SOAM)
	assert_eq(Lab.modo(), Lab.SO_SOAM)
	assert_eq(SaveManager.get_preference(Lab.PREFERENCIA), "so_soam")
	Lab.definir("qualquer coisa")
	assert_eq(Lab.modo(), Lab.SO_SOAM, "um valor que não existe não troca a escolha")
	SaveManager.set_preference(Lab.PREFERENCIA, "lixo gravado")
	assert_eq(Lab.modo(), Lab.HOJE, "um save com lixo volta ao padrão")

func test_every_mode_has_a_name_and_a_spoken_line():
	assert_eq(Lab.MODOS.size(), 3)
	assert_eq(Lab.NOMES.size(), 3)
	assert_eq(Lab.FALAS.size(), 3)
	assert_eq(Lab.NOMES, ["Como hoje", "Só soam", "C1.1 em Dó"])

func test_only_sound_is_for_the_notebooks_alone():
	var notebook = LevelCatalog.by_id("arcade_suzuki_1_1_1")
	var campaign = LevelCatalog.by_id(SaveManager.FIRST_LEVEL_ID)
	assert_false(Lab.acoes_so_soam(notebook), "hoje, o gesto")
	Lab.definir(Lab.SO_SOAM)
	assert_true(Lab.acoes_so_soam(notebook))
	assert_false(Lab.acoes_so_soam(campaign), "na campanha o Si salta o bueiro")
	assert_false(Lab.acoes_so_soam(null))
	var practice = SequencePresets.by_id("curto")
	assert_false(Lab.acoes_so_soam(practice), "a Prática Livre não tem capítulo")
	Lab.definir(Lab.EM_DO)
	assert_false(Lab.acoes_so_soam(notebook), "em Dó os gestos continuam")

# --- "Brilha, Brilha" em Dó --------------------------------------------------

func test_in_c_the_first_notebook_changes_its_notes_and_its_scene_only():
	var original = LevelCatalog.by_id("arcade_suzuki_1_1_1")
	var notes_before: Array = original.notes.duplicate()
	assert_same(Lab.variante(original), original, "hoje: o mesmo nível")
	Lab.definir(Lab.EM_DO)
	var variant = Lab.variante(original)
	assert_ne(variant, original)
	assert_eq(variant.notes, S11_EM_DO)
	assert_eq(variant.map_id, "arcade_s1_twinkle_do")
	assert_eq(variant.id, original.id, "é a mesma sequência para o save e o ranking")
	assert_eq(variant.note_durations, original.note_durations)
	assert_eq(variant.note_rests, original.note_rests)
	assert_eq(original.notes, notes_before, "o catálogo não muda")
	assert_eq(original.map_id, "mapa_arcade_suzuki_1_1_1")
	var other = LevelCatalog.by_id("arcade_suzuki_1_1_2")
	assert_same(Lab.variante(other), other, "só a primeira parte de C1.1 tem versão em Dó")
	assert_null(Lab.variante(null))

func test_the_c_scene_has_one_clear_path_from_start_to_goal():
	Lab.definir(Lab.EM_DO)
	var variant = Lab.variante(LevelCatalog.by_id("arcade_suzuki_1_1_1"))
	var map = MapPresets.by_id(variant.map_id)
	assert_not_null(map)
	var path := SinglePathScript.path_cells(map.start_grid, variant.notes, false)
	assert_eq(path.back(), map.goal_grid, "a melodia termina no objetivo")
	var obstacles := SinglePathScript.obstacles(map, variant.notes, false)
	for cell: Vector2i in path:
		assert_false(map.walls.has(cell), "%s: parede em cima do caminho" % cell)
		assert_false(obstacles.has(cell), "%s: obstáculo em cima do caminho" % cell)
		assert_true(cell.x > 0 and cell.y > 0 and cell.x < map.size.x - 1 and cell.y < map.size.y - 1,
				"%s: o caminho encosta na borda" % cell)
	assert_true(obstacles.size() > 0, "as casas ao lado do caminho viram obstáculo")

func test_beginning_the_first_notebook_in_c_plays_the_c_version():
	Lab.definir(Lab.EM_DO)
	var p = _playground()
	p._begin_preset("arcade_suzuki_1_1_1", 0)
	var map = MapPresets.by_id("arcade_s1_twinkle_do")
	assert_eq(p._conductor._preset.notes, S11_EM_DO)
	assert_eq(p._current_map_id, "arcade_s1_twinkle_do")
	assert_eq(p._character.grid_position, map.start_grid)

func test_beginning_it_today_keeps_the_stored_melody():
	var p = _playground()
	p._begin_preset("arcade_suzuki_1_1_1", 0)
	assert_eq(p._conductor._preset.notes[0], "A4")
	assert_eq(p._conductor._preset.notes[2], "E4")
	assert_eq(p._current_map_id, "mapa_arcade_suzuki_1_1_1")

# --- Só soam -----------------------------------------------------------------

func test_today_the_action_note_of_the_demonstration_does_its_gesture():
	var p = _playground()
	p._begin_preset("arcade_suzuki_1_1_1", 0)
	var gestures := _gestures_of(p)
	p._on_replay_note("B4", 11)
	assert_eq(gestures, ["pular"])
	assert_true(p._character._jump_next, "o Si arma o salto")

func test_only_sound_the_demonstration_plays_the_action_note_and_does_no_gesture():
	Lab.definir(Lab.SO_SOAM)
	var p = _playground()
	p._begin_preset("arcade_suzuki_1_1_1", 0)
	var gestures := _gestures_of(p)
	for pair in [["A4", 0], ["B4", 11]]:
		p._on_replay_note(pair[0], pair[1])
	assert_eq(gestures, [], "nem pegar nem pular")
	assert_false(p._character._jump_next, "o Si não arma o salto")
	assert_eq(p._character.state, p._character.State.IDLE)
	assert_eq(p._note_panel._last_note, "B4", "a nota continua aparecendo na pílula")

func test_today_the_players_action_note_does_its_gesture():
	var p = _playground()
	p._begin_preset("arcade_suzuki_1_1_1", 0)
	var gestures := _gestures_of(p)
	p._on_note_resolved(true, 0)  # Lá (a melodia guardada começa nele)
	assert_eq(gestures, ["pegar"])

func test_today_the_players_si_arms_the_jump():
	var p = _playground()
	p._begin_preset("arcade_suzuki_1_1_1", 0)
	p._on_note_resolved(true, 11)  # Si
	assert_true(p._character._jump_next)

func test_only_sound_the_players_action_note_does_no_gesture_and_still_counts():
	Lab.definir(Lab.SO_SOAM)
	var p = _playground()
	p._begin_preset("arcade_suzuki_1_1_1", 0)
	var gestures := _gestures_of(p)
	var position_before: Vector2i = p._character.grid_position
	p._on_note_resolved(true, 0)   # Lá
	p._on_note_resolved(true, 11)  # Si
	assert_eq(gestures, [])
	assert_false(p._character._jump_next)
	assert_eq(p._character.grid_position, position_before, "nota de ação não anda")

func test_only_sound_does_not_touch_the_free_practice():
	Lab.definir(Lab.SO_SOAM)
	var p = _playground()
	p._begin_preset("curto", 0)
	var gestures := _gestures_of(p)
	p._on_replay_note("B4", 0)
	assert_eq(gestures, ["pular"], "na Prática Livre o gesto segue valendo")

# --- Os Ajustes --------------------------------------------------------------

func _settings(in_a_match := false) -> Node:
	var settings = SettingsScene.instantiate()
	settings.em_partida = in_a_match
	add_child_autofree(settings)
	return settings

func test_the_settings_have_a_lab_with_the_three_choices():
	var settings = _settings()
	assert_eq(settings._lab_seg.botoes.map(func(b): return b.text), Lab.NOMES)
	assert_eq(settings._lab_seg.selecionado, 0, "como hoje")
	var texts := settings.find_children("*", "Label", true, false).map(func(l): return l.text)
	assert_has(texts, "Laboratório")

func test_the_lab_shows_the_saved_choice():
	Lab.definir(Lab.EM_DO)
	var settings = _settings()
	assert_eq(settings._lab_seg.selecionado, 2)

func test_choosing_in_the_lab_saves_and_says_it():
	var settings = _settings()
	settings._lab_seg.botoes[1].button_pressed = true
	assert_eq(Lab.modo(), Lab.SO_SOAM)
	assert_eq(AccessibleAnnouncer._last_announced_text.begins_with("Só soam"), true, AccessibleAnnouncer._last_announced_text)
	settings._lab_seg.botoes[2].button_pressed = true
	assert_eq(Lab.modo(), Lab.EM_DO)
	settings._lab_seg.botoes[0].button_pressed = true
	assert_eq(Lab.modo(), Lab.HOJE)

func test_in_a_match_the_lab_is_hidden():
	var settings = _settings(true)
	assert_false(settings._lab_seg.is_visible_in_tree())
	var visible_texts := settings.find_children("*", "Label", true, false).filter(
		func(l: Label): return l.is_visible_in_tree()).map(func(l): return l.text)
	assert_does_not_have(visible_texts, "Laboratório")
