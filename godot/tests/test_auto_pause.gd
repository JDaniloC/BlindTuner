extends GutTest

# O jogo saiu da tela (ligação, notificação, troca de app): a cena em andamento pausa
# sozinha e só volta quando o jogador pedir.

const PlaygroundScene := preload("res://scenes/Playground.tscn")

const TEST_SAVE_PATH := "user://test_auto_pause_save.json"
const HOUSE := "ch1_tempo_partitura"

var _level_before = null

func before_each():
	_level_before = LevelManager.current_level
	SaveManager.save_file_path = TEST_SAVE_PATH
	if FileAccess.file_exists(TEST_SAVE_PATH):
		DirAccess.remove_absolute(TEST_SAVE_PATH)
	SaveManager.load_data()
	SceneManager._is_transitioning = false

func after_each():
	if FileAccess.file_exists(TEST_SAVE_PATH):
		DirAccess.remove_absolute(TEST_SAVE_PATH)
	SaveManager.save_file_path = SaveManager.DEFAULT_SAVE_PATH
	SaveManager.load_data()
	LevelManager.current_level = _level_before
	LevelManager.is_sandbox = true
	CueSettings.set_level(0)

func _campaign() -> Node:
	LevelManager.is_sandbox = false
	LevelManager.select_level(HOUSE)
	var node = PlaygroundScene.instantiate()
	add_child_autofree(node)
	return node

## Passa o bilhete e as falas: a melodia começa a tocar.
func _start_melody(p) -> void:
	p._story_intro_modal._on_start_pressed()
	if p._story_intro_modal != null and p._story_intro_modal.dialogue != null:
		p._story_intro_modal.dialogue.skip()

func test_leaving_the_app_pauses_the_melody():
	var p = _campaign()
	_start_melody(p)
	var c = p._conductor
	assert_eq(c.phase, c.Phase.PREVIEW)

	p.notification(NOTIFICATION_APPLICATION_PAUSED)

	assert_not_null(p._pause_modal, "abre a pausa")
	assert_true(c._timer.paused, "a melodia para")

func test_losing_focus_also_pauses_and_coming_back_does_not_resume():
	var p = _campaign()
	_start_melody(p)

	p.notification(NOTIFICATION_APPLICATION_FOCUS_OUT)
	p.notification(NOTIFICATION_APPLICATION_RESUMED)
	p.notification(NOTIFICATION_APPLICATION_FOCUS_IN)

	assert_not_null(p._pause_modal, "só o jogador retoma")
	assert_true(p._conductor._timer.paused)

## Só a pausa que o jogador não pediu explica por que parou.
func test_only_the_automatic_pause_carries_the_banner():
	var p = _campaign()
	_start_melody(p)

	p._on_pause_requested()
	assert_false(p._pause_modal._aviso.visible, "pedida pelo jogador, sem faixa")
	p._on_resume_from_pause()
	await wait_frames(1)

	p._hud._pause_btn.pressed.emit()
	assert_false(p._pause_modal._aviso.visible, "pelo botão, sem faixa")
	p._on_resume_from_pause()
	await wait_frames(1)

	p.notification(NOTIFICATION_APPLICATION_PAUSED)
	await wait_frames(1)
	assert_true(p._pause_modal._aviso.visible, "o jogo saiu da tela")
	assert_true(AccessibleAnnouncer._last_announced_text.begins_with("Pausado"),
		AccessibleAnnouncer._last_announced_text)

func test_nothing_to_pause_on_the_card():
	var p = _campaign()

	p.notification(NOTIFICATION_APPLICATION_PAUSED)

	assert_null(p._pause_modal, "no bilhete nada está andando")

func test_a_finished_scene_is_not_covered_by_the_pause():
	var p = _campaign()
	_start_melody(p)
	var c = p._conductor
	while c.phase == c.Phase.PREVIEW:
		c._advance()
	for note in c._preset.notes:
		p._on_note_triggered(note)
	while c.phase == c.Phase.REPLAY:
		c._advance()
	assert_eq(c.phase, c.Phase.DONE)

	p.notification(NOTIFICATION_APPLICATION_PAUSED)

	assert_null(p._pause_modal)

# O gerador do tom contínuo tem de sobreviver ao player: a thread de áudio ainda pode
# estar misturando o som, e a engine trava se ele for liberado nesse instante.
func test_the_continuous_tone_generator_outlives_its_player():
	var player: AudioStreamPlayer = AudioManager.play_continuous_pitch(440.0)
	var generator: WeakRef = weakref(player.stream)
	AudioManager.stop_continuous_pitch()

	await wait_seconds(AudioManager.PITCH_STOP_FADE_SEC + 0.2)

	assert_false(is_instance_valid(player), "o player já saiu")
	assert_not_null(generator.get_ref(), "o gerador continua vivo por um instante")
