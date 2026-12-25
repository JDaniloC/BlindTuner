extends GutTest

# A nota soa na oitava da partitura (LevelData.note_octaves); o acerto e a direção
# continuam olhando só o nome. A resposta do jogador soa na oitava do que foi pedido.

const PlaygroundScene := preload("res://scenes/Playground.tscn")
const Laboratorio := preload("res://scripts/Laboratorio.gd")

const TEST_SAVE_PATH := "user://test_note_octaves_save.json"
const LEVEL := "arcade_suzuki_1_1_1" # A4 A4 E5 E5 ...

var _level_before = null

func before_each():
	_level_before = LevelManager.current_level
	SaveManager.save_file_path = TEST_SAVE_PATH
	SaveManager.load_data()
	AudioManager.set_instrument("piano")
	AudioManager._stop_current()

func after_each():
	if FileAccess.file_exists(TEST_SAVE_PATH):
		DirAccess.remove_absolute(TEST_SAVE_PATH)
	SaveManager.save_file_path = SaveManager.DEFAULT_SAVE_PATH
	SaveManager.load_data()
	LevelManager.current_level = _level_before
	LevelManager.is_sandbox = true
	CueSettings.set_level(0)
	InputModeSettings.set_mode(InputModeSettings.Mode.JOYSTICK)
	AudioManager.set_instrument("piano")
	AudioManager._stop_current()

func _open() -> Node:
	LevelManager.is_sandbox = false
	LevelManager.select_level(LEVEL)
	var p = PlaygroundScene.instantiate()
	add_child_autofree(p)
	p._story_intro_modal._on_start_pressed()
	if p._story_intro_modal != null:
		p._story_intro_modal.dialogue.skip()
	return p

## Frequência do som que está tocando (o cache separa por instrumento, Hz e duração).
func _heard_hz() -> int:
	var player: AudioStreamPlayer = AudioManager._current_player
	var hz := 0
	if player != null:
		for key in AudioManager._note_stream_cache:
			if AudioManager._note_stream_cache[key] == player.stream:
				hz = int(float(key.get_slice("|", 1)))
	AudioManager._stop_current()
	return hz

func test_frequency_follows_the_octave():
	assert_eq(NoteMapping.frequency_for("A4"), 440)
	assert_eq(NoteMapping.frequency_for("E4", 5), 660)
	assert_eq(NoteMapping.frequency_for("A4", 3), 220)

func test_a_level_without_octaves_stays_in_the_fourth():
	var level = load("res://scripts/LevelData.gd").new()
	level.notes = ["C4", "D4"]
	assert_eq(level.octave_of(1), 4)
	assert_eq(level.octave_of(9), 4)

func test_call_preview_and_replay_sound_in_the_score_octave():
	var p = _open()
	p._on_call_cue("E4", 2)
	assert_eq(_heard_hz(), 660, "chamado")
	p._on_preview_note("E4", 2)
	assert_eq(_heard_hz(), 660, "demonstração")
	p._on_replay_note("E4", 2)
	assert_eq(_heard_hz(), 660, "repetição")

func test_the_note_pill_shows_the_frequency_that_sounds():
	var p = _open()
	p._on_call_cue("E4", 2)
	assert_eq(p._note_panel._freq.text, "660 Hz")

func test_the_player_answers_in_the_octave_that_was_asked():
	var p = _open()
	p._conductor.phase = p._conductor.Phase.CALL
	p._conductor._index = 2
	p._on_note_triggered("E4")
	assert_eq(_heard_hz(), 660)

func test_the_neck_drag_follows_the_asked_octave():
	var p = _open()
	p._on_call_cue("E4", 2)
	assert_eq(p._pitch_scroll_input.sound_octave, 5)
	p._on_call_cue("A4", 0)
	assert_eq(p._pitch_scroll_input.sound_octave, 4)

func test_the_one_octave_lab_version_drops_the_score_octaves():
	var before := Laboratorio.modo()
	Laboratorio.definir(Laboratorio.EM_DO)
	var copy = Laboratorio.variante(LevelCatalog.by_id(LEVEL))
	Laboratorio.definir(before)
	assert_eq(copy.note_octaves.size(), 0)
