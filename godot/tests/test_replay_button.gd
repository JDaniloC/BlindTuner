extends GutTest
## "Ouvir de novo", a faixa da coluna direita: o desenho dela e o que o toque faz na cena.
## O toque na vez do jogador, sem contar erro, está em test_act_hud.gd.

const ReplayScript := preload("res://scripts/ReplayButton.gd")
const PlaygroundScene := preload("res://scenes/Playground.tscn")
const HudLayout := preload("res://scripts/HudLayout.gd")
const ColorDistance := preload("res://scripts/ColorDistance.gd")

const PAPER := Color("#f5efe4")
const PAPER_PRESSED := Color("#e6dbc8")
const INK := Color("#1a120c")
const NIGHT := Color("#241c16")
const NIGHT_PRESSED := Color("#3a2d23")

var _level_before = null
var _sandbox_before := true

func before_each():
	_level_before = LevelManager.current_level
	_sandbox_before = LevelManager.is_sandbox
	LevelManager.is_sandbox = true
	InputModeSettings.set_mode(InputModeSettings.Mode.JOYSTICK)

func after_each():
	LevelManager.current_level = _level_before
	LevelManager.is_sandbox = _sandbox_before
	CueSettings.set_level(0)
	InputModeSettings.set_mode(InputModeSettings.Mode.JOYSTICK)

func _button() -> Button:
	var b: Button = ReplayScript.new()
	add_child_autofree(b)
	b.size = HudLayout.REPLAY_SIZE
	return b

## A cena no tamanho de projeto, com a campanha já na escuta da primeira nota.
func _playground(level_id := "ch1_tempo_partitura") -> Node:
	var screen := SubViewport.new()
	screen.size = Vector2i(720, 1280)
	add_child_autofree(screen)
	LevelManager.is_sandbox = false
	LevelManager.select_level(level_id)
	var p = PlaygroundScene.instantiate()
	screen.add_child(p)
	var bilhete = p._story_intro_modal
	bilhete._on_start_pressed()
	if bilhete.dialogue != null:
		bilhete.dialogue.skip()
	bilhete.free()
	await wait_frames(2)
	return p

func _player_turn(p: Node) -> void:
	var c = p._conductor
	while c.phase == c.Phase.PREVIEW:
		c._advance()

func _push(viewport: Viewport, at: Vector2, pressed: bool) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.position = at
	event.global_position = at
	event.pressed = pressed
	viewport.push_input(event)

func test_the_button_says_what_it_does_without_emoji():
	assert_eq(_button().text, "Ouvir de novo")

func test_reaching_listen_by_keyboard_still_says_what_it_does():
	var b := _button()
	AccessibleAnnouncer._last_announced_text = ""
	b.grab_focus()
	assert_string_contains(AccessibleAnnouncer._last_announced_text, "Ouvir a nota novamente")

func test_it_is_paper_by_day_and_night_paper_in_the_dark():
	var b := _button()
	for case in [[false, PAPER, PAPER_PRESSED, INK], [true, NIGHT, NIGHT_PRESSED, PAPER]]:
		b.set_night(case[0])
		var normal := b.get_theme_stylebox("normal") as StyleBoxFlat
		var pressed := b.get_theme_stylebox("pressed") as StyleBoxFlat
		assert_eq(normal.bg_color, case[1], "noite %s: corpo" % case[0])
		assert_eq(normal.border_color, case[3], "noite %s: contorno" % case[0])
		assert_eq(pressed.bg_color, case[2], "noite %s: apertado" % case[0])
		for state in ["font_color", "font_pressed_color", "font_focus_color"]:
			assert_eq(b.get_theme_color(state), case[3], "noite %s: %s" % [case[0], state])
			assert_gte(ColorDistance.contrast_ratio(case[3], case[1]), 7.0, "noite %s" % case[0])
			assert_gte(ColorDistance.contrast_ratio(case[3], case[2]), 7.0, "noite %s, apertado" % case[0])

func test_it_is_a_rounded_strip_with_big_bold_words():
	var b := _button()
	for night in [false, true]:
		b.set_night(night)
		for state in ["normal", "pressed", "hover"]:
			var box := b.get_theme_stylebox(state) as StyleBoxFlat
			assert_eq(box.corner_radius_top_left, 24, "noite %s, %s: raio" % [night, state])
			assert_eq(box.corner_radius_bottom_right, 24, "noite %s, %s: raio" % [night, state])
		assert_eq((b.get_theme_stylebox("normal") as StyleBoxFlat).border_width_left, 3, "contorno")
		var ring := b.get_theme_stylebox("focus")
		assert_true(ring.has_method("ring_layers"), "o anel de foco do tema")
		assert_eq(int(ring.get("radius")), 24, "o anel acompanha o canto do botão")
		assert_eq(b.get_theme_font_size("font_size"), 32)

## O alto-falante é desenhado em código antes das palavras, e o par fica no meio.
func test_the_speaker_sits_before_the_words_and_the_pair_is_centred():
	var b := _button()
	assert_true(b.has_method("glyph_rect"), "o botão desenha o alto-falante")
	if not b.has_method("glyph_rect"):
		return
	await wait_frames(1)
	var glyph: Rect2 = b.glyph_rect()
	assert_eq(glyph.size, Vector2(38, 38))
	assert_almost_eq(glyph.get_center().y, 48.0, 0.5, "no meio da altura")
	var box := b.get_theme_stylebox("normal") as StyleBoxFlat
	var words := b.get_theme_font("font").get_string_size(b.text, HORIZONTAL_ALIGNMENT_LEFT, -1,
		b.get_theme_font_size("font_size")).x
	# O Button centra as palavras no miolo que as margens deixam.
	var words_left := (box.content_margin_left + b.size.x - box.content_margin_right - words) * 0.5
	assert_almost_eq(words_left - glyph.end.x, 12.0, 1.0, "vão entre o desenho e a primeira letra")
	assert_almost_eq(glyph.position.x, b.size.x - (words_left + words), 1.5, "o par está centrado")
	assert_lte(box.content_margin_left + words + box.content_margin_right, b.size.x,
		"as palavras cabem sem alargar o botão")

func test_the_speaker_sinks_with_the_words_while_the_finger_is_down():
	var p = await _playground()
	_player_turn(p)
	var b: Button = p._replay_button
	assert_true(b.has_method("glyph_rect"), "o botão desenha o alto-falante")
	if not b.has_method("glyph_rect"):
		return
	var rest: Rect2 = b.glyph_rect()
	var at := b.get_global_rect().get_center()
	_push(p.get_viewport(), at, true)
	await wait_frames(1)
	assert_eq(b.glyph_rect().position.y, rest.position.y + 4.0, "apertado")
	_push(p.get_viewport(), at, false)
	await wait_frames(1)
	assert_eq(b.glyph_rect(), rest, "solto")

func test_listen_is_the_layout_rect_in_the_three_modes():
	var p = await _playground()
	for mode in InputModeSettings.Mode.values():
		InputModeSettings.set_mode(mode)
		p._apply_input_mode()
		await wait_frames(1)
		var expected: Rect2 = HudLayout.compute(Vector2(720, 1280), 0.0, 0.0, mode).replay
		assert_eq(p._replay_button.get_global_rect(), expected, "modo %d" % mode)
		assert_true(p._replay_button.is_visible_in_tree(), "modo %d" % mode)

## Fora da vez o botão esmaece como os controles.
func test_listen_fades_together_with_the_controls():
	var p = await _playground()
	var c = p._conductor
	assert_eq(c.phase, c.Phase.PREVIEW, "pré-condição: ouvindo")
	assert_almost_eq(p._replay_button.modulate.a, p._joystick.modulate.a, 0.001, "na escuta")
	assert_lt(p._replay_button.modulate.a, 1.0, "esmaecido na escuta")
	_player_turn(p)
	assert_eq(p._replay_button.modulate.a, 1.0, "na vez do jogador")
	p._character.trip_state_changed.emit(true)
	assert_almost_eq(p._replay_button.modulate.a, p._joystick.modulate.a, 0.001, "no tropeço")
	assert_lt(p._replay_button.modulate.a, 1.0, "esmaecido no tropeço")
	p._character.trip_state_changed.emit(false)
	assert_eq(p._replay_button.modulate.a, 1.0)
	c._set_phase(c.Phase.REPLAY)
	assert_lt(p._replay_button.modulate.a, 1.0, "esmaecido nos passos")

func test_a_touch_outside_the_player_turn_does_nothing():
	var p = await _playground()
	var c = p._conductor
	assert_eq(c.phase, c.Phase.PREVIEW, "pré-condição: ouvindo")
	watch_signals(c)
	var at: Vector2 = p._replay_button.get_global_rect().get_center()
	_push(p.get_viewport(), at, true)
	_push(p.get_viewport(), at, false)
	assert_signal_not_emitted(c, "call_cue")
	assert_signal_not_emitted(c, "note_resolved")
	assert_eq(c.phase, c.Phase.PREVIEW)

# --- Toque de verdade, com mais de um dedo ----------------------------------------

## A cena na janela de verdade, acima da interface do GUT, já na vez do jogador: o dedo
## passa pelo caminho do aparelho, em que só o primeiro na tela vira mouse.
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
	_player_turn(p)
	await wait_frames(2)
	return p

func _send(event: InputEvent) -> void:
	Input.parse_input_event(event)
	Input.flush_buffered_events()

func _finger(index: int, at: Vector2, pressed: bool, canceled := false) -> void:
	var touch := InputEventScreenTouch.new()
	touch.index = index
	touch.position = get_tree().root.get_final_transform() * at
	touch.pressed = pressed
	touch.canceled = canceled
	_send(touch)

func _slide(index: int, at: Vector2) -> void:
	var drag := InputEventScreenDrag.new()
	drag.index = index
	drag.position = get_tree().root.get_final_transform() * at
	_send(drag)

## O polegar parado numa fatia da roda.
func _thumb_on_the_wheel(p: Node) -> Vector2:
	return p._joystick.get_global_rect().get_center() + Vector2(0, -90)

func test_one_finger_listens_exactly_once_and_leaves_the_button_at_rest():
	var p = await _turn_on_top()
	var c = p._conductor
	watch_signals(c)
	var at: Vector2 = p._replay_button.get_global_rect().get_center()
	for tap in range(2):
		# O índice não importa: o primeiro dedo na tela é o que vira mouse.
		_finger(tap, at, true)
		_finger(tap, at, false)
		await wait_frames(2)
		assert_signal_emit_count(c, "call_cue", tap + 1, "toque %d" % (tap + 1))
		assert_eq(p._replay_button.get_draw_mode(), BaseButton.DRAW_NORMAL, "toque %d" % (tap + 1))

func test_a_second_finger_listens_while_the_thumb_holds_the_wheel():
	var p = await _turn_on_top()
	var c = p._conductor
	watch_signals(c)
	var thumb := _thumb_on_the_wheel(p)
	var at: Vector2 = p._replay_button.get_global_rect().get_center()
	_finger(0, thumb, true)
	assert_true(p._joystick._dragging, "pré-condição: o polegar segura a roda")
	_finger(1, at, true)
	_finger(1, at, false)
	assert_signal_emit_count(c, "call_cue", 1)
	assert_true(p._joystick._dragging, "a roda continua na mão")
	assert_signal_not_emitted(c, "note_resolved", "ouvir de novo não é uma resposta")
	_finger(0, thumb, false, true)

func test_the_face_goes_down_under_any_finger_and_sliding_off_gives_up():
	var p = await _turn_on_top()
	var c = p._conductor
	watch_signals(c)
	var thumb := _thumb_on_the_wheel(p)
	var b: Button = p._replay_button
	var rest: Rect2 = b.glyph_rect()
	var at := b.get_global_rect().get_center()
	var outside := at + Vector2(0, -200)
	_finger(0, thumb, true)
	_finger(1, at, true)
	await wait_frames(1)
	assert_eq(b.glyph_rect().position.y, rest.position.y + 4.0, "apertado")
	_slide(1, outside)
	await wait_frames(1)
	assert_eq(b.glyph_rect(), rest, "o dedo saiu: solto")
	_slide(1, at)
	await wait_frames(1)
	assert_eq(b.glyph_rect().position.y, rest.position.y + 4.0, "voltou: apertado")
	_slide(1, outside)
	_finger(1, outside, false)
	await wait_frames(1)
	assert_signal_not_emitted(c, "call_cue", "soltar fora desiste")
	assert_eq(b.glyph_rect(), rest)
	# O sistema tomando o dedo (gesto de voltar) também não é uma escolha.
	_finger(1, at, true)
	_finger(1, at, false, true)
	await wait_frames(1)
	assert_signal_not_emitted(c, "call_cue", "toque cancelado")
	assert_eq(b.glyph_rect(), rest)
	_finger(0, thumb, false, true)

func test_listen_is_night_paper_in_acts_two_and_three():
	for case in [["ch1_tempo_partitura", PAPER], ["ch2_sem_baba", NIGHT], ["ch3_saguao_embarque", NIGHT]]:
		var p = await _playground(case[0])
		var box := p._replay_button.get_theme_stylebox("normal") as StyleBoxFlat
		assert_eq(box.bg_color, case[1], case[0])
