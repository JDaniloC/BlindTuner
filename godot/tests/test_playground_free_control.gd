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
