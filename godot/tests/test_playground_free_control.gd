extends GutTest
## A Prática Livre na cena de jogo: a pílula que reage à nota tocada antes de Começar e o
## controle que se troca ao vivo, sem começar nada. Como em test_playground_input_layout.gd, a
## cena roda num SubViewport de 720x1280 (a janela raiz em headless não tem esse tamanho).

const PlaygroundScene := preload("res://scenes/Playground.tscn")
const HudLayout := preload("res://scripts/HudLayout.gd")
const Modes := preload("res://scripts/InputModeSettings.gd")

var _level_before = null
var _sandbox_before := true

func before_each():
	_level_before = LevelManager.current_level
	_sandbox_before = LevelManager.is_sandbox
	LevelManager.is_sandbox = true
	InputModeSettings.set_mode(Modes.Mode.JOYSTICK)
	CueSettings.set_level(0)

func after_each():
	LevelManager.current_level = _level_before
	LevelManager.is_sandbox = _sandbox_before
	CueSettings.set_level(0)
	InputModeSettings.set_mode(Modes.Mode.JOYSTICK)

func _practice(size := Vector2i(720, 1280)) -> Node:
	var screen := SubViewport.new()
	screen.size = size
	add_child_autofree(screen)
	var p = PlaygroundScene.instantiate()
	screen.add_child(p)
	return p

## A pílula de uma nota só, em coordenadas externas.
func _ext(p, node: Control) -> Rect2:
	var pill: Control = p._note_panel
	return Rect2(node.get_global_rect().position - pill.get_global_rect().position, node.get_size())

func test_the_free_practice_pill_reacts_to_a_played_note():
	var p = _practice()
	await wait_frames(2)
	var pill = p._note_panel
	assert_eq(pill._badge_label.text, "LIVRE", "antes de Começar")
	assert_true(pill._badge.visible)
	assert_true(pill._hint.visible, "a dica de tocar")
	p._on_note_triggered("Ds4")
	if pill._chip_tween != null:
		pill._chip_tween.kill()
	pill._chip_frame.scale = Vector2.ONE
	await wait_frames(2)
	assert_false(pill._hint.visible)
	assert_true(pill._chip_frame.visible)
	assert_eq(pill._label.text, "Ré#")
	assert_eq(pill._freq.text, "311 Hz")
	var chip := _ext(p, pill._chip_frame)
	assert_almost_eq(chip.get_center().y, 56.0, 0.5, "o chip no meio da altura")
	assert_almost_eq(chip.position.x, 32.0, 0.5, "a 32 px da esquerda")
	assert_eq(pill._badge_label.text, "LIVRE", "tocar não começa nada")

func test_the_campaign_pill_is_not_a_free_one():
	LevelManager.is_sandbox = false
	LevelManager.select_level("ch1_tempo_partitura")
	var p = _practice()
	await wait_frames(2)
	assert_false(p._note_panel.free_play)
	assert_false(p._note_panel._hint.visible)
	assert_false(p._note_panel._badge_label.text == "LIVRE")

# --- O controle trocado ao vivo ----------------------------------------------------------

func _expected(size := Vector2i(720, 1280)) -> Dictionary:
	return HudLayout.compute(Vector2(size), 0.0, 0.0, InputModeSettings.mode, false, true)

## O toque no segmento: liga o botão do controle, que é o que o dedo faz.
func _choose(p, mode: int) -> void:
	p._hud._mode_seg.botoes[mode].button_pressed = true

func test_swapping_the_control_in_free_practice_shows_it_without_starting():
	var p = _practice()
	await wait_frames(2)
	assert_eq(p._conductor.phase, p._conductor.Phase.IDLE)
	var joystick_filter: int = p._joystick.mouse_filter
	_choose(p, Modes.Mode.PIANO)
	await wait_frames(2)
	var layout := _expected()
	assert_eq(InputModeSettings.mode, Modes.Mode.PIANO)
	assert_eq(p._hud._mode_seg.selecionado, 1)
	assert_true(p._piano_input.visible)
	assert_eq(p._piano_input.get_global_rect(), layout.piano)
	assert_false(p._joystick.visible)
	assert_false(p._special_actions.visible)
	assert_eq(p._joystick.mouse_filter, Control.MOUSE_FILTER_IGNORE)
	assert_eq(p._special_actions.mouse_filter, Control.MOUSE_FILTER_IGNORE)
	assert_eq(p._conductor.phase, p._conductor.Phase.IDLE, "trocar o controle não começa nada")
	assert_eq(p.board_rect(), Rect2(0, 336, 720, 492))
	assert_eq(p._replay_button.get_global_rect(), layout.replay, "o Ouvir sobe para cima do teclado")
	# O braço: a faixa dele sai de baixo da faixa de escolhas.
	_choose(p, Modes.Mode.PITCH_SCROLL)
	await wait_frames(2)
	layout = _expected()
	assert_true(p._pitch_scroll_input.visible)
	assert_false(p._piano_input.visible)
	assert_eq(p._pitch_scroll_input.get_global_rect(), Rect2(554, 352, 150, 780))
	assert_eq(p._pitch_scroll_input.get_global_rect(), layout.pitch)
	assert_false(p._pitch_scroll_input.get_global_rect().intersects(p._hud._top_panel.get_global_rect()),
		"o braço não cruza a faixa")
	assert_eq(p.board_rect(), Rect2(0, 336, 538, 808))
	assert_eq(p._conductor.phase, p._conductor.Phase.IDLE)
	# De volta à roda: o joystick devolve o toque que tinha.
	_choose(p, Modes.Mode.JOYSTICK)
	await wait_frames(2)
	assert_true(p._joystick.visible)
	assert_eq(p._joystick.mouse_filter, joystick_filter)
	assert_false(p._pitch_scroll_input.visible)
	assert_eq(p._pitch_scroll_input.mouse_filter, Control.MOUSE_FILTER_IGNORE)
	assert_eq(p.board_rect(), Rect2(0, 336, 720, 498))

func test_swapping_in_a_tall_screen_moves_only_what_is_below():
	var p = _practice(Vector2i(720, 1600))
	await wait_frames(2)
	var strip: Rect2 = p._hud._top_panel.get_global_rect()
	var pill: Rect2 = p._note_panel.get_global_rect()
	_choose(p, Modes.Mode.PIANO)
	await wait_frames(2)
	assert_eq(p._hud._top_panel.get_global_rect(), strip)
	assert_eq(p._note_panel.get_global_rect(), pill)
	assert_eq(p._piano_input.get_global_rect(), _expected(Vector2i(720, 1600)).piano)

func test_swapping_during_a_run_keeps_the_melody_and_drops_the_armed_action():
	var p = _practice()
	await wait_frames(2)
	# Correr armado antes de Começar: trocar para um controle sem ação o solta.
	p._character.handle_action("As4")
	assert_true(p._note_panel._armed_row.visible, "pré-condição: Correr armado na pílula")
	_choose(p, Modes.Mode.PIANO)
	await wait_frames(2)
	assert_false(p._note_panel._armed_row.visible, "a ação armada não existe no piano")
	# Começar, e trocar no meio da vez de ouvir: a melodia segue.
	p._hud._start_btn.pressed.emit()
	await wait_frames(2)
	var conductor = p._conductor
	assert_eq(conductor.phase, conductor.Phase.PREVIEW)
	var preset = conductor._preset
	var index: int = conductor._index
	_choose(p, Modes.Mode.PITCH_SCROLL)
	await wait_frames(2)
	assert_eq(conductor.phase, conductor.Phase.PREVIEW, "a fase fica")
	assert_eq(conductor._preset, preset, "a melodia fica")
	assert_eq(conductor._index, index, "o índice fica")
	assert_eq(p._note_panel._badge_label.text, "OUÇA")
	assert_almost_eq(p._pitch_scroll_input.modulate.a, 0.65, 0.001, "o esmaecer da fase no controle novo")
	assert_true(p._pitch_scroll_input.visible)

func test_start_after_a_swap_runs_with_the_chosen_control():
	var p = _practice()
	await wait_frames(2)
	assert_eq(p._note_panel._badge_label.text, "LIVRE")
	_choose(p, Modes.Mode.PIANO)
	await wait_frames(2)
	p._hud._start_btn.pressed.emit()
	await wait_frames(2)
	assert_eq(InputModeSettings.mode, Modes.Mode.PIANO, "Começar não desfaz a escolha")
	assert_eq(p._conductor.phase, p._conductor.Phase.PREVIEW)
	assert_eq(p._note_panel._badge_label.text, "OUÇA", "o selo passa de LIVRE a OUÇA")
	assert_true(p._piano_input.visible)
	assert_eq(p._hud._mode_seg.selecionado, 1)

func test_the_strip_opens_on_the_saved_control_in_the_game():
	InputModeSettings.set_mode(Modes.Mode.PIANO)
	var p = _practice()
	await wait_frames(2)
	assert_eq(p._hud._mode_seg.selecionado, 1, "a faixa diz o controle que está valendo")
	assert_true(p._piano_input.visible)
	assert_true(p._hud._mode_seg.botoes[1].button_pressed)
