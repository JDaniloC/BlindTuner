extends GutTest
## O eco da fatia: durante o arrasto, repete acima da roda o que a fatia sob o polegar
## mostra, porque o dedo a cobre.

const PlaygroundScene := preload("res://scenes/Playground.tscn")
const JoystickScene := preload("res://scenes/DirectionJoystick.tscn")
const HudLayout := preload("res://scripts/HudLayout.gd")
const HudPalette := preload("res://scripts/HudPalette.gd")
const ColorDistance := preload("res://scripts/ColorDistance.gd")

var _screen: SubViewport
var _level_before = null
var _sandbox_before := true

func before_each():
	_level_before = LevelManager.current_level
	_sandbox_before = LevelManager.is_sandbox
	ColorSchemeSettings.reset_to_defaults()
	InputModeSettings.set_mode(InputModeSettings.Mode.JOYSTICK)

func after_each():
	LevelManager.current_level = _level_before
	LevelManager.is_sandbox = _sandbox_before
	CueSettings.set_level(0)
	ColorSchemeSettings.reset_to_defaults()
	InputModeSettings.set_mode(InputModeSettings.Mode.JOYSTICK)

## A campanha na vez do jogador.
func _playground(level_id := "ch1_tempo_partitura", size := Vector2i(720, 1280)) -> Node:
	_screen = SubViewport.new()
	_screen.size = size
	add_child_autofree(_screen)
	LevelManager.is_sandbox = false
	LevelManager.select_level(level_id)
	var p = PlaygroundScene.instantiate()
	_screen.add_child(p)
	var bilhete = p._story_intro_modal
	bilhete._on_start_pressed()
	if bilhete.dialogue != null:
		bilhete.dialogue.skip()
	bilhete.free()
	var c = p._conductor
	while c.phase == c.Phase.PREVIEW:
		c._advance()
	await wait_frames(2)
	return p

func _echo(p: Node) -> Control:
	return p.get_node_or_null("UI/SliceEcho") as Control

## Um ponto a 100 px do centro da roda, no ângulo da bússola dado.
func _at(p: Node, degrees: float, distance := 100.0) -> Vector2:
	return p._joystick.get_global_rect().get_center() \
		+ Vector2(0, -distance).rotated(deg_to_rad(degrees))

func _button_event(at: Vector2, pressed: bool, canceled := false) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.position = at
	event.global_position = at
	event.pressed = pressed
	event.canceled = canceled
	_screen.push_input(event)

func _drag(at: Vector2) -> void:
	var event := InputEventMouseMotion.new()
	event.button_mask = MOUSE_BUTTON_MASK_LEFT
	event.position = at
	event.global_position = at
	_screen.push_input(event)

func test_the_wheel_says_which_slice_is_under_the_finger_only_when_it_changes():
	var j = JoystickScene.instantiate()
	add_child_autofree(j)
	assert_true(j.has_signal("slice_hovered"), "a roda avisa a fatia sob o dedo")
	if not j.has_signal("slice_hovered"):
		return
	var heard: Array = []
	j.slice_hovered.connect(func(note): heard.append(note))
	j._update_thumb(Vector2(0, -100))
	j._update_thumb(Vector2(2, -100))
	j._update_thumb(Vector2(100, 0))
	j._update_thumb(Vector2(5, 0))  # zona morta
	j._update_thumb(Vector2(0, 100))
	j._reset_thumb()
	j._reset_thumb()
	assert_eq(heard, ["C4", "D4", "", "E4", ""])

func test_it_shows_while_dragging_changes_with_the_slice_and_leaves_on_release():
	var p = await _playground()
	var echo := _echo(p)
	assert_not_null(echo, "a cena tem o eco")
	if echo == null:
		return
	assert_false(echo.visible, "parado, sem eco")
	watch_signals(p._joystick)
	_button_event(_at(p, 0), true)
	assert_true(echo.visible, "no toque")
	assert_eq(echo._name.text, "Dó")
	_drag(_at(p, 90))
	assert_eq(echo._name.text, "Ré", "troca com a fatia")
	_button_event(_at(p, 90), false)
	assert_false(echo.visible, "some ao soltar")
	assert_signal_emitted_with_parameters(p._joystick, "note_triggered", ["D4"])

func test_it_leaves_in_the_dead_zone_on_cancel_and_with_the_wheel():
	var p = await _playground()
	var echo := _echo(p)
	if echo == null:
		fail_test("a cena tem o eco")
		return
	_button_event(_at(p, 0), true)
	_drag(_at(p, 0, 5))
	assert_false(echo.visible, "na zona morta")
	_drag(_at(p, 180))
	assert_true(echo.visible)
	watch_signals(p._joystick)
	_button_event(_at(p, 180), false, true)
	assert_false(echo.visible, "toque cancelado")
	assert_signal_not_emitted(p._joystick, "note_triggered")
	_button_event(_at(p, 0), true)
	assert_true(echo.visible)
	InputModeSettings.set_mode(InputModeSettings.Mode.PIANO)
	p._apply_input_mode()
	assert_false(echo.visible, "a roda saiu")
	for mode in [InputModeSettings.Mode.PIANO, InputModeSettings.Mode.PITCH_SCROLL]:
		InputModeSettings.set_mode(mode)
		p._apply_input_mode()
		await wait_frames(1)
		assert_false(echo.visible, "modo %d" % mode)

func test_it_repeats_what_the_slice_shows():
	# Ato I: chip da cor com a seta, e o nome.
	var p = await _playground("ch1_tempo_partitura")
	var echo := _echo(p)
	if echo == null:
		fail_test("a cena tem o eco")
		return
	_button_event(_at(p, 0), true)
	assert_true(echo.visible, "Ato I")
	assert_true(echo._name.visible)
	var chip := echo._chip.get_theme_stylebox("panel") as StyleBoxFlat
	assert_eq(chip.bg_color, NoteMapping.color_for("C4"))
	assert_eq(chip.border_width_left, 3)
	assert_eq(echo._chip.size, Vector2(34, 34))
	assert_eq(echo._arrow._texture.resource_path, "res://assets/ui/icons/north.svg")
	assert_gte(ColorDistance.contrast_ratio(echo._arrow._tint, chip.bg_color), 3.0)
	assert_eq(echo._name.get_theme_font_size("font_size"), 40)
	_button_event(_at(p, 0), false)
	# Interruptor de pistas desligado: a fatia não diz nada, o eco também não.
	ColorSchemeSettings.set_control_cues(false)
	_button_event(_at(p, 0), true)
	assert_false(echo.visible, "pistas desligadas")
	_button_event(_at(p, 0), false)
	ColorSchemeSettings.set_control_cues(true)
	# Ato II: só cor, chip com a seta.
	p = await _playground("ch2_sem_baba")
	echo = _echo(p)
	_button_event(_at(p, 90), true)
	assert_true(echo.visible, "Ato II")
	assert_false(echo._name.visible, "Ato II sem nome")
	assert_eq(echo._name.text, "")
	assert_eq(echo._arrow._texture.resource_path, "res://assets/ui/icons/east.svg")
	assert_eq((echo._chip.get_theme_stylebox("panel") as StyleBoxFlat).bg_color, NoteMapping.color_for("D4"))
	_button_event(_at(p, 90), false)
	# Ato III: a fatia não tem cor nem nome.
	p = await _playground("ch3_rumo_estacao")
	echo = _echo(p)
	_button_event(_at(p, 0), true)
	assert_false(echo.visible, "Ato III")

func test_it_is_paper_by_day_and_night_paper_in_the_dark():
	for case in [["ch1_tempo_partitura", false], ["ch2_sem_baba", true]]:
		var p = await _playground(case[0])
		var echo := _echo(p)
		if echo == null:
			fail_test("a cena tem o eco")
			return
		var night: bool = case[1]
		var box := echo.get_theme_stylebox("panel") as StyleBoxFlat
		var paper := HudPalette.NIGHT if night else HudPalette.PAPER
		var ink := HudPalette.PAPER if night else HudPalette.INK
		assert_eq(box.bg_color, paper, case[0])
		assert_eq(box.border_color, ink, case[0])
		assert_eq(box.border_width_left, 3, case[0])
		assert_eq(box.corner_radius_top_left, 28, case[0])
		assert_eq(box.shadow_size > 0, not night, "%s: sombra só de dia" % case[0])
		assert_eq((echo._chip.get_theme_stylebox("panel") as StyleBoxFlat).border_color, ink, case[0])
		assert_eq(echo._name.get_theme_color("font_color"), ink, case[0])

func test_nothing_in_it_takes_the_touch_and_the_note_still_arrives():
	var p = await _playground()
	var echo := _echo(p)
	if echo == null:
		fail_test("a cena tem o eco")
		return
	for node: Control in [echo] + echo.find_children("*", "Control", true, false):
		assert_eq(node.mouse_filter, Control.MOUSE_FILTER_IGNORE, "%s come o toque" % node.name)
	watch_signals(p._joystick)
	_button_event(_at(p, 0), true)
	# Arrasta até em cima do próprio eco e solta lá.
	var over := echo.get_global_rect().get_center()
	_drag(over)
	_button_event(over, false)
	assert_signal_emitted_with_parameters(p._joystick, "note_triggered", ["C4"])

func test_it_sits_above_the_drawn_ring_and_below_the_board():
	for size in [Vector2i(720, 1280), Vector2i(720, 1600)]:
		var p = await _playground("ch1_tempo_partitura", size)
		var echo := _echo(p)
		if echo == null:
			fail_test("a cena tem o eco")
			return
		var expected: Rect2 = HudLayout.compute(Vector2(size), 0.0, 0.0, InputModeSettings.mode).echo
		var ring_top: float = p._joystick.get_global_rect().get_center().y \
			- (p._joystick.RADIUS + p._joystick.TURN_RING_PX)
		var seen := 0
		for note_key in p._joystick._slice_note_keys:
			echo.show_slice(note_key, true, true)
			await wait_frames(1)
			assert_eq(echo.get_global_rect(), expected, "%s %s: o nome cabe sem esticar" % [size, note_key])
			seen += 1
		assert_eq(seen, 8)
		assert_lt(expected.end.y, ring_top, "%s: acima do aro" % size)
		assert_gte(expected.position.y, p.board_rect().end.y, "%s: fora do tabuleiro" % size)
