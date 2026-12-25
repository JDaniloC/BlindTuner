extends GutTest
## O controle que o jogador escolhe fica gravado, vale no começo das cenas da história e dos
## cadernos, e trocá-lo pela Pausa, no meio da cena, vale na hora.

const PlaygroundScene := preload("res://scenes/Playground.tscn")
const SettingsScene := preload("res://scenes/SettingsScreen.tscn")
const InputModesScript := preload("res://scripts/InputModeSettings.gd")

const TEST_SAVE_PATH := "user://test_controle_do_jogador.json"
const RODA := InputModesScript.Mode.JOYSTICK
const PIANO := InputModesScript.Mode.PIANO
const BRACO := InputModesScript.Mode.PITCH_SCROLL
## Uma cena da história sem controle sugerido, uma da campanha antiga e uma de caderno.
const CENA := "hist_bolo_na_janela"

var _level_before = null

func before_each():
	_level_before = LevelManager.current_level
	SaveManager.save_file_path = TEST_SAVE_PATH
	if FileAccess.file_exists(TEST_SAVE_PATH):
		DirAccess.remove_absolute(TEST_SAVE_PATH)
	SaveManager.load_data()
	LevelManager.is_sandbox = true
	InputModeSettings.set_mode(RODA)

func after_each():
	if FileAccess.file_exists(TEST_SAVE_PATH):
		DirAccess.remove_absolute(TEST_SAVE_PATH)
	SaveManager.save_file_path = SaveManager.DEFAULT_SAVE_PATH
	SaveManager.load_data()
	LevelManager.current_level = _level_before
	LevelManager.is_sandbox = true
	CueSettings.set_level(0)
	InputModeSettings.set_mode(RODA)
	AudioManager.set_instrument("piano")

func _gravado() -> int:
	return int(SaveManager.get_preference("preferred_input_mode", -1))

func _abrir(id: String) -> Node:
	LevelManager.is_sandbox = false
	LevelManager.select_level(id)
	var p = PlaygroundScene.instantiate()
	add_child_autofree(p)
	return p

## Do bilhete até a primeira nota pedida.
func _ate_a_vez_do_jogador(p: Node) -> void:
	p._story_intro_modal._on_start_pressed()
	if p._story_intro_modal != null and p._story_intro_modal.dialogue != null:
		p._story_intro_modal.dialogue.skip()
	while p._conductor.phase == p._conductor.Phase.PREVIEW:
		p._conductor._advance()

func _so_aparece(p: Node, modo: int, onde := "") -> void:
	assert_eq(InputModeSettings.mode, modo, onde)
	assert_eq(p._joystick.visible, modo == RODA, "%s roda" % onde)
	assert_eq(p._special_actions.visible, modo == RODA, "%s ações" % onde)
	assert_eq(p._piano_input.visible, modo == PIANO, "%s piano" % onde)
	assert_eq(p._pitch_scroll_input.visible, modo == BRACO, "%s braço" % onde)

# --- A escolha fica ----------------------------------------------------------------------------

func test_the_choice_in_the_settings_is_saved():
	var tela = SettingsScene.instantiate()
	add_child_autofree(tela)
	tela._mode_seg.botoes[PIANO].button_pressed = true
	assert_eq(_gravado(), PIANO)

func test_the_choice_in_free_practice_is_saved():
	var p = PlaygroundScene.instantiate()
	add_child_autofree(p)
	p._hud._mode_seg.botoes[BRACO].button_pressed = true
	assert_eq(_gravado(), BRACO)

func test_a_new_session_starts_with_the_saved_control():
	InputModeSettings.escolher(BRACO)
	InputModeSettings.set_mode(RODA)
	SaveManager._data = {}  # o app fechou: o que vale é o que está no disco
	var outra = InputModesScript.new()
	add_child_autofree(outra)
	assert_eq(outra.mode, BRACO)

func test_a_new_player_and_a_damaged_value_start_on_the_wheel():
	assert_eq(InputModeSettings.preferido(), RODA)
	for lixo in ["piano", 7, -1, null]:
		SaveManager.set_preference("preferred_input_mode", lixo)
		assert_eq(InputModeSettings.preferido(), RODA, str(lixo))

## Trocar sem escolher (o controle de uma cena só) não mexe no que o jogador escolheu.
func test_setting_the_mode_alone_saves_nothing():
	InputModeSettings.set_mode(PIANO)
	assert_eq(_gravado(), RODA)

# --- Vale no começo das cenas ------------------------------------------------------------------

func test_story_scenes_and_notebooks_start_with_the_chosen_control():
	var caderno: String = LevelCatalog.by_chapter(101)[0].id
	var campanha: String = LevelCatalog.by_chapter(1)[0].id
	for modo in [PIANO, BRACO, RODA]:
		SaveManager.set_preference("preferred_input_mode", modo)
		for id in [CENA, campanha, caderno]:
			var p = _abrir(id)
			_so_aparece(p, modo, "%s no controle %d" % [id, modo])
			p.free()

func test_leaving_a_scene_gives_back_the_chosen_control():
	var p = _abrir(CENA)
	InputModeSettings.set_mode(PIANO)  # só desta cena
	p.free()
	assert_eq(InputModeSettings.mode, RODA)

func test_restarting_keeps_the_control_of_the_scene():
	var p = _abrir(CENA)
	_ate_a_vez_do_jogador(p)
	InputModeSettings.set_mode(PIANO)
	p._on_restart_requested()
	_so_aparece(p, PIANO)

# --- Pela Pausa, no meio da cena ----------------------------------------------------------------

func test_changing_the_control_from_the_pause_is_worth_at_once():
	var p = _abrir(CENA)
	_ate_a_vez_do_jogador(p)
	_so_aparece(p, RODA)
	var nota: int = p._conductor._index
	p._on_pause_requested()
	p._pause_modal._on_settings_pressed()
	var tela = p._pause_modal._sub_modal
	assert_true(tela._mode_seg.is_visible_in_tree(), "o controle se troca pela Pausa")
	tela._mode_seg.botoes[PIANO].button_pressed = true
	_so_aparece(p, PIANO, "ainda na Pausa")
	assert_eq(_gravado(), PIANO)
	tela.closed.emit()
	p._on_resume_from_pause()
	assert_eq(p._conductor._index, nota, "a cena segue da mesma nota")
	var tecla: int = p._piano_input._button_notes.find(p._conductor._preset.notes[nota])
	p._piano_input._buttons[tecla].pressed.emit()
	assert_eq(p._conductor._index, nota + 1, "a tecla do piano responde")

func test_changing_the_control_drops_an_armed_action():
	var p = _abrir(CENA)
	_ate_a_vez_do_jogador(p)
	p._character.handle_action("B4")
	assert_true(p._character._jump_next)
	InputModeSettings.escolher(PIANO)
	assert_false(p._character._jump_next)
