extends GutTest

# No aparelho o clique é emulado a partir do toque: o hover fica preso no botão depois
# que o dedo sai, e o foco dado por código desenha o anel para quem não tem teclado.

const PauseModalScene := preload("res://scenes/PauseModal.tscn")

var _layer: CanvasLayer
var _screen: Control
var _narrator_before := false
var _presses := 0

func before_each():
	_narrator_before = AccessibleAnnouncer.tts_enabled
	AccessibleAnnouncer.tts_enabled = false
	_presses = 0
	_layer = CanvasLayer.new()
	_layer.layer = 200  # acima da interface do GUT: o toque passa pelo caminho real
	add_child_autofree(_layer)
	# Os botões dividem um pai: é dentro dele que as setas procuram o vizinho.
	_screen = Control.new()
	_screen.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_layer.add_child(_screen)
	await _key(KEY_SHIFT)

func after_each():
	await _key(KEY_SHIFT)
	AccessibleAnnouncer.tts_enabled = _narrator_before

func _button(y: float, toggle := false) -> Button:
	var button := Button.new()
	button.theme = preload("res://assets/ui/blindtuner_theme.tres")
	button.text = "Botão"
	button.toggle_mode = toggle
	button.position = Vector2(100, y)
	button.size = Vector2(300, 96)
	button.pressed.connect(func(): _presses += 1)
	_screen.add_child(button)
	return button

func _send(event: InputEvent) -> void:
	Input.parse_input_event(event)
	Input.flush_buffered_events()

func _center(control: Control) -> Vector2:
	return get_tree().root.get_final_transform() * control.get_global_rect().get_center()

## Um dedo na tela: a engine emula o clique a partir do toque.
func _tap(control: Control) -> void:
	for pressed in [true, false]:
		var touch := InputEventScreenTouch.new()
		touch.position = _center(control)
		touch.pressed = pressed
		_send(touch)
	await wait_frames(3)

func _key(code: Key) -> void:
	for pressed in [true, false]:
		var key := InputEventKey.new()
		key.keycode = code
		key.physical_keycode = code
		key.pressed = pressed
		_send(key)
	await wait_frames(2)

func _mouse_over(control: Control) -> void:
	var motion := InputEventMouseMotion.new()
	motion.position = _center(control)
	motion.global_position = motion.position
	_send(motion)
	await wait_frames(2)

func _ring_shows(control: Control) -> bool:
	return control.has_focus(true)

# --------------------------------------------------------------------------
# Hover
# --------------------------------------------------------------------------

func test_after_a_tap_the_button_looks_normal_again():
	var button := _button(200)
	await wait_frames(2)
	await _tap(button)
	assert_eq(_presses, 1, "o toque apertou")
	assert_false(button.is_hovered(), "o hover não fica preso")
	assert_eq(button.get_draw_mode(), BaseButton.DRAW_NORMAL)

func test_the_next_tap_still_works():
	var button := _button(200)
	await wait_frames(2)
	await _tap(button)
	await _tap(button)
	assert_eq(_presses, 2)
	assert_eq(button.get_draw_mode(), BaseButton.DRAW_NORMAL)

func test_a_toggle_tapped_on_shows_just_on():
	var button := _button(200, true)
	await wait_frames(2)
	await _tap(button)
	assert_true(button.button_pressed)
	assert_eq(button.get_draw_mode(), BaseButton.DRAW_PRESSED, "ligado, sem o realce de hover")

func test_what_appears_under_the_finger_is_not_hovered():
	var button := _button(200)
	await wait_frames(2)
	var appeared: Array[Button] = []
	button.pressed.connect(func(): appeared.append(_button(200)))
	await _tap(button)
	assert_eq(appeared.size(), 1)
	if appeared.is_empty():
		return
	assert_false(appeared[0].is_hovered(), "o botão novo não nasce realçado")

func test_a_real_mouse_keeps_its_hover():
	var button := _button(200)
	await wait_frames(2)
	await _mouse_over(button)
	for pressed in [true, false]:
		var click := InputEventMouseButton.new()
		click.button_index = MOUSE_BUTTON_LEFT
		click.position = _center(button)
		click.global_position = click.position
		click.pressed = pressed
		_send(click)
	await wait_frames(3)
	assert_eq(_presses, 1)
	assert_true(button.is_hovered(), "o ponteiro continua em cima")

# --------------------------------------------------------------------------
# Anel de foco: só para teclado, controle ou narrador
# --------------------------------------------------------------------------

func test_focus_given_by_code_after_a_touch_hides_the_ring():
	var first := _button(200)
	var second := _button(320)
	await wait_frames(2)
	await _tap(first)
	second.grab_focus()
	await wait_frames(2)
	assert_true(second.has_focus(), "o foco continua lá")
	assert_false(_ring_shows(second), "sem anel para quem está no toque")

func test_the_ring_comes_back_with_the_keyboard():
	var first := _button(200)
	var second := _button(320)
	await wait_frames(2)
	await _tap(first)
	first.grab_focus()
	await wait_frames(2)
	await _key(KEY_DOWN)
	assert_true(second.has_focus())
	assert_true(_ring_shows(second))

func test_the_ring_comes_back_with_the_controller():
	var first := _button(200)
	var second := _button(320)
	await wait_frames(2)
	await _tap(first)
	first.grab_focus()
	await wait_frames(2)
	for pressed in [true, false]:
		var pad := InputEventJoypadButton.new()
		pad.button_index = JOY_BUTTON_DPAD_DOWN
		pad.pressed = pressed
		_send(pad)
	await wait_frames(2)
	assert_true(second.has_focus())
	assert_true(_ring_shows(second))
	second.grab_focus()
	first.grab_focus()
	await wait_frames(2)
	assert_true(_ring_shows(first), "o foco dado por código também aparece para o controle")

func test_the_narrator_keeps_the_ring_even_with_touch():
	var first := _button(200)
	var second := _button(320)
	await wait_frames(2)
	AccessibleAnnouncer.tts_enabled = true
	await _tap(first)
	second.grab_focus()
	await wait_frames(2)
	assert_true(_ring_shows(second))

## O voltar do Android chega como tecla, mas quem o usa está no toque.
func test_the_android_back_key_is_not_a_keyboard():
	var first := _button(200)
	var second := _button(320)
	await wait_frames(2)
	await _tap(first)
	await _key(KEY_BACK)
	second.grab_focus()
	await wait_frames(2)
	assert_false(_ring_shows(second))

func test_the_pause_opened_by_touch_focuses_without_a_ring():
	var opener := _button(40)
	await wait_frames(2)
	await _tap(opener)
	var pause = PauseModalScene.instantiate()
	_layer.add_child(pause)
	await wait_frames(3)
	assert_true(pause._resume_btn.has_focus())
	assert_false(_ring_shows(pause._resume_btn))
