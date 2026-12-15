extends GutTest

# A Pausa aberta sobre o Bilhete: o teclado e o controle são dela e dos Ajustes dela. O cartão
# atrás do véu não recebe o foco nem começa a cena até o jogador voltar.

const PlaygroundScene := preload("res://scenes/Playground.tscn")

const TEST_SAVE_PATH := "user://test_pause_over_card_save.json"
const HOUSE := "ch1_tempo_partitura"
const LINES := [
	{ "quem": "Arthur", "texto": "Primeira." },
	{ "quem": "Helena", "texto": "Segunda." },
]
## Enter, Espaço e o A do controle são ui_accept; o Y é ui_select.
const ACIONAR: Array = [["Enter", KEY_ENTER, false], ["Espaço", KEY_SPACE, false],
	["A", JOY_BUTTON_A, true], ["Y", JOY_BUTTON_Y, true]]

var _level_before = null
var _lines_before: Array = []
var _narrator_before := false
var _cues_before := true

func before_each():
	_level_before = LevelManager.current_level
	_narrator_before = AccessibleAnnouncer.is_tts_enabled()
	_cues_before = ColorSchemeSettings.shows_control_cues()
	SaveManager.save_file_path = TEST_SAVE_PATH
	if FileAccess.file_exists(TEST_SAVE_PATH):
		DirAccess.remove_absolute(TEST_SAVE_PATH)
	SaveManager.load_data()
	var lvl = LevelCatalog.by_id(HOUSE)
	_lines_before = lvl.dialogue_before
	SceneManager._is_transitioning = false

func after_each():
	LevelCatalog.by_id(HOUSE).dialogue_before = _lines_before
	AccessibleAnnouncer.set_tts_enabled(_narrator_before)
	ColorSchemeSettings.set_control_cues(_cues_before)
	ColorSchemeSettings.save_to_disk()
	if FileAccess.file_exists(TEST_SAVE_PATH):
		DirAccess.remove_absolute(TEST_SAVE_PATH)
	SaveManager.save_file_path = SaveManager.DEFAULT_SAVE_PATH
	SaveManager.load_data()
	LevelManager.current_level = _level_before
	LevelManager.is_sandbox = true
	CueSettings.set_level(0)
	InputModeSettings.set_mode(InputModeSettings.Mode.JOYSTICK)

## Uma partida num telefone, parada no Bilhete. Os eventos entram pelo viewport dela.
func _campaign(lines: Array) -> Node:
	LevelCatalog.by_id(HOUSE).dialogue_before = lines.duplicate(true)
	var screen := SubViewport.new()
	screen.size = Vector2i(720, 1280)
	add_child_autofree(screen)
	LevelManager.is_sandbox = false
	LevelManager.select_level(HOUSE)
	var p = PlaygroundScene.instantiate()
	screen.add_child(p)
	return p

func _discard(p: Node) -> void:
	p.get_viewport().queue_free()
	await wait_frames(2)

func _key(p: Node, code: Key) -> void:
	for pressed in [true, false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.physical_keycode = code
		event.pressed = pressed
		p.get_viewport().push_input(event)

func _pad(p: Node, button: JoyButton) -> void:
	for pressed in [true, false]:
		var event := InputEventJoypadButton.new()
		event.button_index = button
		event.pressed = pressed
		p.get_viewport().push_input(event)

func _focus_of(p: Node) -> Control:
	return p.get_viewport().gui_get_focus_owner()

func _assert_card_untouched(p: Node, when: String) -> void:
	assert_not_null(p._story_intro_modal, "%s: o bilhete continua" % when)
	if p._story_intro_modal == null:
		return
	assert_null(p._story_intro_modal.dialogue, "%s: as falas não abrem" % when)
	assert_eq(p._conductor.phase, p._conductor.Phase.IDLE, "%s: a cena não começa" % when)

func test_the_arrows_stay_in_the_pause_over_the_card():
	var p = _campaign(LINES)
	await wait_frames(3)
	_key(p, KEY_P)
	assert_not_null(p._pause_modal)
	await wait_frames(2)
	var steps: Array[Callable] = [_key.bind(p, KEY_DOWN), _key.bind(p, KEY_DOWN),
		_key.bind(p, KEY_UP), _key.bind(p, KEY_LEFT), _key.bind(p, KEY_RIGHT),
		_key.bind(p, KEY_TAB), _pad.bind(p, JOY_BUTTON_DPAD_DOWN),
		_pad.bind(p, JOY_BUTTON_DPAD_DOWN), _pad.bind(p, JOY_BUTTON_DPAD_UP)]
	for i in steps.size():
		steps[i].call()
		assert_true(p._pause_modal.is_ancestor_of(_focus_of(p)), "passo %d: o foco saiu da Pausa" % i)

func test_the_arrows_stay_in_the_settings_opened_from_that_pause():
	var p = _campaign(LINES)
	await wait_frames(3)
	_key(p, KEY_P)
	await wait_frames(2)
	p._pause_modal._settings_btn.grab_focus()
	_key(p, KEY_ENTER)
	var settings: Control = p._pause_modal._sub_modal
	assert_not_null(settings, "pré-condição: os Ajustes abriram")
	if settings == null:
		return
	await wait_frames(3)
	for i in 8:
		_key(p, KEY_DOWN)
		assert_true(settings.is_ancestor_of(_focus_of(p)), "seta %d: o foco saiu dos Ajustes" % i)
	_key(p, KEY_ENTER)
	_assert_card_untouched(p, "Enter nos Ajustes")

func test_accepting_on_any_item_of_the_pause_leaves_the_card_alone():
	for lines: Array in [LINES, []]:
		for input: Array in ACIONAR:
			for item in 6:
				var p = _campaign(lines)
				await wait_frames(2)
				_key(p, KEY_P)
				await wait_frames(1)
				var button: Button = p._pause_modal._itens()[item]
				var name: String = button.get("rotulo") if button.get("rotulo") != null else button.text
				var what := "%s em \"%s\", %s falas" % [input[0], name,
					"com" if not lines.is_empty() else "sem"]
				button.grab_focus()
				if input[2]:
					_pad(p, input[1])
				else:
					_key(p, input[1])
				await wait_frames(1)
				_assert_card_untouched(p, what)
				await _discard(p)

func test_the_card_answers_again_after_resuming_or_restarting():
	for leave: String in ["voltar", "recomeçar"]:
		var p = _campaign(LINES)
		await wait_frames(2)
		_key(p, KEY_P)
		await wait_frames(1)
		if leave == "voltar":
			_key(p, KEY_ENTER)  # o foco inicial é o "Voltar a tocar"
		else:
			p._pause_modal._restart_btn.pressed.emit()
			p._pause_modal._confirm_dialog.get_node("ConfirmBtn").pressed.emit()
		await wait_frames(2)
		assert_null(p._pause_modal, leave)
		_assert_card_untouched(p, leave)
		_key(p, KEY_DOWN)
		assert_true(p._story_intro_modal.is_ancestor_of(_focus_of(p)), "%s: a seta é do bilhete" % leave)
		_key(p, KEY_ENTER)
		assert_not_null(p._story_intro_modal.dialogue, "%s: o Enter volta a começar" % leave)
		await _discard(p)
