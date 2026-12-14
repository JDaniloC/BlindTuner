extends GutTest

const StoryIntroModalScript := preload("res://scripts/StoryIntroModal.gd")
const STORY_INTRO_MODAL_SCENE := preload("res://scenes/StoryIntroModal.tscn")
const LevelDataScript := preload("res://scripts/LevelData.gd")

var _modal: Control = null

func before_each():
	_modal = STORY_INTRO_MODAL_SCENE.instantiate()
	add_child_autofree(_modal)

func test_modal_instantiates_ui_elements():
	assert_not_null(_modal)
	assert_not_null(_modal._title_lbl, "Título deve existir")
	assert_not_null(_modal._story_lbl, "Texto de história deve existir")
	assert_not_null(_modal._beacon_lbl, "Label do farol sonoro deve existir")
	assert_not_null(_modal._start_btn, "Botão de início deve existir")

func test_setup_populates_data_from_level_data():
	var lvl = LevelDataScript.new()
	lvl.id = "test_lvl"
	lvl.chapter = 1
	lvl.level_number = 2
	lvl.title = "A Canção de Ninar"
	lvl.story_intro = "Caminho no escuro em direção à cama."
	lvl.beacon_hint = "Siga o som da caixinha de música."
	lvl.default_cue_level = 1
	lvl.default_input_mode = 0

	_modal.setup(lvl)

	assert_eq(_modal._title_lbl.text, "A Canção de Ninar")
	assert_eq(_modal._story_lbl.text, "Caminho no escuro em direção à cama.")
	assert_true(_modal._beacon_lbl.text.contains("Siga o som da caixinha de música"))
	assert_true(_modal._chapter_tag_lbl.text.contains("1.2"))

func test_clicking_start_button_emits_started_signal():
	watch_signals(_modal)
	_modal._on_start_pressed()
	assert_signal_emitted(_modal, "started")

func test_key_press_ui_accept_triggers_start():
	watch_signals(_modal)
	var ev := InputEventAction.new()
	ev.action = "ui_accept"
	ev.pressed = true
	_modal._unhandled_input(ev)
	assert_signal_emitted(_modal, "started")

# --------------------------------------------------------------------------
# "Toque em qualquer lugar", com o dedo de verdade sobre o bilhete
# --------------------------------------------------------------------------

## O bilhete como o celular o mostra, sem falas depois dele.
func _on_phone(story := "Caminho no escuro em direção à cama.") -> Control:
	var screen := SubViewport.new()
	screen.size = Vector2i(720, 1280)
	add_child_autofree(screen)
	var lvl = LevelDataScript.new()
	lvl.chapter = 1
	lvl.level_number = 2
	lvl.title = "A Canção de Ninar"
	lvl.song_title = "Canção de Ninar"
	lvl.composer = "Brahms"
	lvl.story_intro = story
	lvl.beacon_sound_id = "radio"
	var modal = STORY_INTRO_MODAL_SCENE.instantiate()
	modal.setup(lvl)
	screen.add_child(modal)
	watch_signals(modal)
	return modal

## Como se o bilhete já estivesse na tela há tempo bastante para aceitar um toque.
func _settle(modal: Control) -> void:
	modal._shown_at_ms -= 1000

func _long_story() -> String:
	return "Caminho no escuro em direção à cama, sem pressa. ".repeat(40)

func _finger(at: Vector2, down: bool) -> InputEventMouseButton:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
	event.pressed = down
	event.position = at
	event.global_position = at
	return event

func _moved(from: Vector2, step: Vector2) -> InputEventMouseMotion:
	var event := InputEventMouseMotion.new()
	event.button_mask = MOUSE_BUTTON_MASK_LEFT
	event.position = from + step
	event.global_position = event.position
	event.relative = step
	return event

## Um dedo que encosta em `from`, desliza `motion` e levanta.
func _touch(modal: Control, from: Vector2, motion := Vector2.ZERO) -> void:
	var screen := modal.get_viewport()
	screen.push_input(_finger(from, true))
	if motion != Vector2.ZERO:
		for i in 4:
			screen.push_input(_moved(from + motion * i / 4.0, motion / 4.0))
	screen.push_input(_finger(from + motion, false))

func _scroll_of(modal: Control) -> ScrollContainer:
	return modal.find_children("*", "ScrollContainer", true, false)[0]

func test_a_tap_anywhere_on_the_note_starts_the_scene():
	var targets := ["_title_lbl", "_song_lbl", "_portrait", "_story_lbl", "_beacon_thumb",
		"_beacon_lbl", "_config_lbl"]
	var notes: Array = targets.map(func(_t): return _on_phone())
	await wait_frames(3)
	for i in targets.size():
		_settle(notes[i])
		var target: Control = notes[i].get(targets[i])
		_touch(notes[i], target.get_global_rect().get_center())
		assert_signal_emitted(notes[i], "started", "o toque sobre %s não começa" % targets[i])

func test_the_tap_that_opened_the_note_does_not_start_it():
	var modal := _on_phone()
	await wait_frames(3)
	var at: Vector2 = modal._story_lbl.get_global_rect().get_center()
	_touch(modal, at)
	assert_signal_not_emitted(modal, "started", "toque repetido, logo que o bilhete abre")
	_settle(modal)
	_touch(modal, at)
	assert_signal_emitted(modal, "started")

func test_dragging_to_read_does_not_start_the_scene():
	var emulating := Input.is_emulating_touch_from_mouse()
	Input.set_emulate_touch_from_mouse(true)  # sem toque o ScrollContainer ignora o arrasto
	var long := _on_phone(_long_story())
	var short := _on_phone()
	await wait_frames(3)
	_settle(long)
	_settle(short)
	var scroll := _scroll_of(long)
	assert_gt(scroll.get_v_scroll_bar().max_value, scroll.size.y, "há o que rolar")
	_touch(long, scroll.get_global_rect().get_center(), Vector2(0, -200))
	assert_gt(scroll.scroll_vertical, 100, "o arrasto rola o bilhete")
	assert_signal_not_emitted(long, "started")
	# Num bilhete que cabe inteiro a rolagem não muda: conta o quanto o dedo andou.
	_touch(short, short._story_lbl.get_global_rect().get_center(), Vector2(0, -200))
	assert_signal_not_emitted(short, "started")
	Input.set_emulate_touch_from_mouse(emulating)

func test_a_tap_with_a_trembling_finger_still_starts():
	var emulating := Input.is_emulating_touch_from_mouse()
	Input.set_emulate_touch_from_mouse(true)
	var modal := _on_phone(_long_story())
	await wait_frames(3)
	_settle(modal)
	var scroll := _scroll_of(modal)
	_touch(modal, scroll.get_global_rect().get_center(), Vector2(5, -12))
	assert_eq(scroll.scroll_vertical, 0, "tocar não mexe o bilhete")
	assert_signal_emitted(modal, "started")
	Input.set_emulate_touch_from_mouse(emulating)

func test_the_tap_that_stops_the_gliding_note_does_not_start():
	var emulating := Input.is_emulating_touch_from_mouse()
	var max_fps := Engine.max_fps
	Engine.max_fps = 60  # ritmo de aparelho: sem tela a velocidade do dedo sai enorme
	Input.set_emulate_touch_from_mouse(true)
	var modal := _on_phone(_long_story().repeat(4))
	await wait_frames(3)
	_settle(modal)
	var scroll := _scroll_of(modal)
	var screen := modal.get_viewport()
	var at: Vector2 = scroll.get_global_rect().get_center()
	await get_tree().process_frame
	screen.push_input(_finger(at, true))
	for i in 4:
		screen.push_input(_moved(at, Vector2(0, -40)))
		at.y -= 40
		# A velocidade do dedo é medida nos quadros de desenho, não nos de física.
		await get_tree().process_frame
	screen.push_input(_finger(at, false))
	var released_at := scroll.scroll_vertical
	for frame in 4:
		await get_tree().process_frame
	assert_gt(scroll.scroll_vertical, released_at, "pré-condição: o bilhete segue no embalo")
	_touch(modal, at)
	assert_signal_not_emitted(modal, "started", "o toque só parou a rolagem")
	await wait_frames(3)
	_touch(modal, at)
	assert_signal_emitted(modal, "started", "parado, o toque começa")
	Input.set_emulate_touch_from_mouse(emulating)
	Engine.max_fps = max_fps
