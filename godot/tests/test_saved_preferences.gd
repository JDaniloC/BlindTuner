extends GutTest

# Volume geral e efeitos visuais valem entre uma sessão e outra. A "sessão nova" é
# uma instância nova do autoload, que lê o save ao nascer.

const SettingsScene := preload("res://scenes/SettingsScreen.tscn")
const CueScript := preload("res://scripts/CueSettings.gd")
const AudioScript := preload("res://scripts/AudioManager.gd")

const TEST_SAVE_PATH := "user://test_saved_preferences.json"

var _volume_before := 0.0
var _vision_before := true

func before_each():
	_volume_before = AudioServer.get_bus_volume_db(0)
	_vision_before = CueSettings.vision_effects_enabled
	AudioServer.set_bus_volume_db(0, 0.0)
	CueSettings.set_vision_effects_enabled(true)
	SaveManager.save_file_path = TEST_SAVE_PATH
	if FileAccess.file_exists(TEST_SAVE_PATH):
		DirAccess.remove_absolute(TEST_SAVE_PATH)
	SaveManager.load_data()

func after_each():
	AudioServer.set_bus_volume_db(0, _volume_before)
	CueSettings.set_vision_effects_enabled(_vision_before)
	if FileAccess.file_exists(TEST_SAVE_PATH):
		DirAccess.remove_absolute(TEST_SAVE_PATH)
	SaveManager.save_file_path = SaveManager.DEFAULT_SAVE_PATH
	SaveManager.load_data()

func _settings() -> Node:
	var settings = SettingsScene.instantiate()
	add_child_autofree(settings)
	return settings

func _switch(settings: Node, rotulo: String) -> Button:
	for button: Button in settings.find_children("*", "Button", true, false):
		if button.get("rotulo") == rotulo:
			return button
	return null

func _vision_toggle(settings: Node) -> Button:
	return _switch(settings, "Efeitos de transição")

## O que o app faz ao abrir de novo: nada na memória, e os autoloads nascem. Quem
## traz o save do disco é a primeira leitura deles.
func _new_session() -> Node:
	AudioServer.set_bus_volume_db(0, 0.0)
	SaveManager._data = {}
	add_child_autofree(AudioScript.new())
	var cues = CueScript.new()
	add_child_autofree(cues)
	return cues

func _master_volume() -> float:
	return db_to_linear(AudioServer.get_bus_volume_db(0))

func test_the_master_volume_comes_back_next_session():
	_settings()._master_slider.value = 0.4
	assert_almost_eq(_master_volume(), 0.4, 0.001, "vale na hora")
	_new_session()
	assert_almost_eq(_master_volume(), 0.4, 0.001)
	assert_almost_eq(_settings()._master_slider.value, 0.4, 0.001, "e os Ajustes mostram")

func test_silence_comes_back_as_silence():
	_settings()._master_slider.value = 0.0
	_new_session()
	assert_lt(_master_volume(), 0.001)

func test_turning_the_visual_effects_off_is_remembered():
	var toggle := _vision_toggle(_settings())
	assert_not_null(toggle)
	toggle.button_pressed = false
	assert_false(CueSettings.vision_effects_enabled, "vale na hora")
	var cues = _new_session()
	assert_false(cues.vision_effects_enabled)
	toggle.button_pressed = true
	assert_true(_new_session().vision_effects_enabled, "e ligar de novo também")

func test_a_new_player_starts_loud_and_with_the_effects():
	var cues = _new_session()
	assert_almost_eq(_master_volume(), 1.0, 0.001)
	assert_true(cues.vision_effects_enabled)

func test_a_damaged_value_counts_as_the_default():
	SaveManager.set_preference("master_volume", "alto")
	SaveManager.set_preference("vision_effects", "não")
	var cues = _new_session()
	assert_almost_eq(_master_volume(), 1.0, 0.001)
	assert_true(cues.vision_effects_enabled)

func test_resetting_the_progress_keeps_them():
	var settings = _settings()
	settings._master_slider.value = 0.3
	_vision_toggle(settings).button_pressed = false
	SaveManager.reset_progress()
	var cues = _new_session()
	assert_almost_eq(_master_volume(), 0.3, 0.001)
	assert_false(cues.vision_effects_enabled)

func test_vibration_comes_back_next_session_and_survives_the_reset():
	var toggle := _switch(_settings(), "Vibração")
	assert_not_null(toggle)
	assert_true(toggle.button_pressed)
	toggle.button_pressed = false
	SaveManager.reset_progress()
	_new_session()
	assert_false(SaveManager.get_preference("vibration", true))
	assert_false(_switch(_settings(), "Vibração").button_pressed)
