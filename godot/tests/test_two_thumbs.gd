extends GutTest
## Dois polegares: com um parado na roda, o outro ainda aciona as ações e a Pausa.
## Um Button comum só reage ao primeiro dedo, o único que vira mouse.

const PlaygroundScene := preload("res://scenes/Playground.tscn")

var _level_before
var _sandbox_before

func before_each() -> void:
	_level_before = LevelManager.current_level
	_sandbox_before = LevelManager.is_sandbox
	InputModeSettings.set_mode(InputModeSettings.Mode.JOYSTICK)

func after_each() -> void:
	LevelManager.current_level = _level_before
	LevelManager.is_sandbox = _sandbox_before
	CueSettings.set_level(0)
	InputModeSettings.set_mode(InputModeSettings.Mode.JOYSTICK)

## A cena na janela de verdade, acima da interface do GUT, já na vez do jogador.
func _turn_on_top() -> Node:
	LevelManager.is_sandbox = false
	LevelManager.select_level("ch1_tempo_partitura")
	var p = PlaygroundScene.instantiate()
	add_child_autofree(p)
	p.get_node("UI").layer = 200
	var bilhete = p._story_intro_modal
	bilhete._on_start_pressed()
	if bilhete.dialogue != null:
		bilhete.dialogue.skip()
	bilhete.free()
	await wait_frames(2)
	var c = p._conductor
	while c.phase == c.Phase.PREVIEW:
		c._advance()
	await wait_frames(2)
	return p

func _finger(index: int, at: Vector2, pressed: bool, canceled := false) -> void:
	var touch := InputEventScreenTouch.new()
	touch.index = index
	touch.position = get_tree().root.get_final_transform() * at
	touch.pressed = pressed
	touch.canceled = canceled
	Input.parse_input_event(touch)
	Input.flush_buffered_events()

## O polegar parado numa fatia da roda.
func _thumb_on_the_wheel(p: Node) -> Vector2:
	return p._joystick.get_global_rect().get_center() + Vector2(0, -90)

func _action(p: Node, i: int) -> Button:
	return p._special_actions._buttons[i]

func test_a_second_finger_acts_once_while_the_thumb_holds_the_wheel() -> void:
	var p = await _turn_on_top()
	var thumb := _thumb_on_the_wheel(p)
	_finger(0, thumb, true)
	assert_true(p._joystick._dragging, "pré-condição: o polegar segura a roda")
	watch_signals(p._special_actions)
	var at := _action(p, 2).get_global_rect().get_center()
	_finger(1, at, true)
	assert_signal_emit_count(p._special_actions, "note_triggered", 0, "só vale ao soltar")
	_finger(1, at, false)
	assert_signal_emit_count(p._special_actions, "note_triggered", 1)
	assert_true(p._joystick._dragging, "a roda continua na mão")
	_finger(0, thumb, false, true)

func test_one_finger_acts_exactly_once_and_leaves_the_button_at_rest() -> void:
	var p = await _turn_on_top()
	watch_signals(p._special_actions)
	var button := _action(p, 2)
	var at := button.get_global_rect().get_center()
	_finger(0, at, true)
	_finger(0, at, false)
	await wait_frames(2)
	assert_signal_emit_count(p._special_actions, "note_triggered", 1)
	assert_eq(button.get_draw_mode(), BaseButton.DRAW_NORMAL)

## O adesivo com o nome da nota passa do topo do botão e também é o botão.
func test_the_sticker_answers_the_second_finger_too() -> void:
	var p = await _turn_on_top()
	var thumb := _thumb_on_the_wheel(p)
	_finger(0, thumb, true)
	watch_signals(p._special_actions)
	var sticker: Rect2 = p._special_actions._stickers[3].get_global_rect()
	var at := Vector2(sticker.get_center().x, sticker.position.y + 2.0)
	assert_lt(at.y, _action(p, 3).global_position.y, "pré-condição: acima do botão")
	_finger(1, at, true)
	_finger(1, at, false)
	assert_signal_emit_count(p._special_actions, "note_triggered", 1)
	_finger(0, thumb, false, true)

func test_a_second_finger_pauses_while_the_thumb_holds_the_wheel() -> void:
	var p = await _turn_on_top()
	var thumb := _thumb_on_the_wheel(p)
	_finger(0, thumb, true)
	watch_signals(p._hud)
	var at: Vector2 = p._hud._pause_btn.get_global_rect().get_center()
	_finger(1, at, true)
	_finger(1, at, false)
	assert_signal_emit_count(p._hud, "pause_requested", 1)
	_finger(0, thumb, false, true)
	get_tree().paused = false
