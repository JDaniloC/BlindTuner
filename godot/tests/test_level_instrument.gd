extends GutTest

# Cada fase toca com o instrumento que declara (LevelData.instrument); fora delas, piano.

const PlaygroundScene := preload("res://scenes/Playground.tscn")

const TEST_SAVE_PATH := "user://test_level_instrument_save.json"
const CELLO_SCENE := "ch1_tempo_partitura"
const NOTEBOOK_LEVEL := "arcade_suzuki_1_1_1"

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

func _open(level_id: String) -> Node:
	LevelManager.is_sandbox = false
	LevelManager.select_level(level_id)
	var p = PlaygroundScene.instantiate()
	add_child_autofree(p)
	return p

## Fecha o bilhete (e as falas, se houver): a demonstração começa.
func _start_scene(p) -> void:
	p._story_intro_modal._on_start_pressed()
	if p._story_intro_modal != null:
		p._story_intro_modal.dialogue.skip()

## Instrumento do som que está tocando (o cache de notas separa por instrumento).
## Depois de lido, o som é parado: a próxima pergunta não herda este.
func _heard() -> String:
	var player: AudioStreamPlayer = AudioManager._current_player
	var instrument := ""
	if player != null:
		for key in AudioManager._note_stream_cache:
			if AudioManager._note_stream_cache[key] == player.stream:
				instrument = key.get_slice("|", 0)
	AudioManager._stop_current()
	return instrument

func test_a_cello_scene_plays_everything_on_the_cello():
	assert_eq(LevelCatalog.by_id(CELLO_SCENE).instrument, "cello")
	var p = _open(CELLO_SCENE)
	_start_scene(p)
	var c = p._conductor
	c._advance()
	assert_eq(_heard(), "cello", "demonstração")
	while c.phase == c.Phase.PREVIEW:
		c._advance()
	assert_eq(_heard(), "cello", "nota pedida")
	p._replay_button.pressed.emit()
	assert_eq(_heard(), "cello", "botão Ouvir")
	p._on_note_triggered(c._preset.notes[0])
	assert_eq(_heard(), "cello", "nota do jogador")
	for note in c._preset.notes.slice(1):
		p._on_note_triggered(note)
	assert_eq(c.phase, c.Phase.REPLAY)
	AudioManager._stop_current()
	c._advance()
	assert_eq(_heard(), "cello", "repetição")

func test_leaving_a_cello_scene_gives_the_menus_the_piano_back():
	var p = _open(CELLO_SCENE)
	assert_eq(AudioManager.get_instrument(), "cello")
	remove_child(p)  # a troca de cena tira a antiga da árvore
	assert_eq(AudioManager.get_instrument(), "piano")

func test_a_notebook_after_a_cello_scene_is_on_the_violin():
	assert_eq(LevelCatalog.by_id(NOTEBOOK_LEVEL).instrument, "violin")
	remove_child(_open(CELLO_SCENE))
	var p = _open(NOTEBOOK_LEVEL)
	_start_scene(p)
	p._conductor._advance()
	assert_eq(_heard(), "violin")

func test_free_practice_after_a_cello_scene_is_on_the_piano():
	remove_child(_open(CELLO_SCENE))
	LevelManager.is_sandbox = true
	var p = PlaygroundScene.instantiate()
	add_child_autofree(p)
	p._on_note_triggered("D4")
	assert_eq(_heard(), "piano", "modo livre")
	p._begin_preset("curto", 0)
	p._conductor._advance()
	assert_eq(_heard(), "piano", "sequência da Prática Livre")
