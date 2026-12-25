extends GutTest
## A Prática Livre na cena de jogo: a pílula que reage à nota tocada antes de Começar e o
## controle que se troca ao vivo, sem começar nada. Como em test_playground_input_layout.gd, a
## cena roda num SubViewport de 720x1280 (a janela raiz em headless não tem esse tamanho).

const PlaygroundScene := preload("res://scenes/Playground.tscn")
const HudLayout := preload("res://scripts/HudLayout.gd")
const Modes := preload("res://scripts/InputModeSettings.gd")

const TEST_SAVE_PATH := "user://test_playground_free_control.json"

var _level_before = null
var _sandbox_before := true

## O controle escolhido no segmento fica gravado: num save de teste, nunca no de quem joga.
func before_each():
	_level_before = LevelManager.current_level
	_sandbox_before = LevelManager.is_sandbox
	LevelManager.is_sandbox = true
	SaveManager.save_file_path = TEST_SAVE_PATH
	if FileAccess.file_exists(TEST_SAVE_PATH):
		DirAccess.remove_absolute(TEST_SAVE_PATH)
	SaveManager.load_data()
	InputModeSettings.set_mode(Modes.Mode.JOYSTICK)
	CueSettings.set_level(0)

func after_each():
	if FileAccess.file_exists(TEST_SAVE_PATH):
		DirAccess.remove_absolute(TEST_SAVE_PATH)
	SaveManager.save_file_path = SaveManager.DEFAULT_SAVE_PATH
	SaveManager.load_data()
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
	assert_eq(p.board_rect(), Rect2(0, 342, 720, 486))
	assert_eq(p._replay_button.get_global_rect(), layout.replay, "o Ouvir sobe para cima do teclado")
	# O braço: a faixa dele sai de baixo da faixa de escolhas.
	_choose(p, Modes.Mode.PITCH_SCROLL)
	await wait_frames(2)
	layout = _expected()
	assert_true(p._pitch_scroll_input.visible)
	assert_false(p._piano_input.visible)
	assert_eq(p._pitch_scroll_input.get_global_rect(), Rect2(554, 358, 150, 780))
	assert_eq(p._pitch_scroll_input.get_global_rect(), layout.pitch)
	assert_false(p._pitch_scroll_input.get_global_rect().intersects(p._hud._top_panel.get_global_rect()),
		"o braço não cruza a faixa")
	assert_eq(p.board_rect(), Rect2(0, 342, 538, 802))
	assert_eq(p._conductor.phase, p._conductor.Phase.IDLE)
	# De volta à roda: o joystick devolve o toque que tinha.
	_choose(p, Modes.Mode.JOYSTICK)
	await wait_frames(2)
	assert_true(p._joystick.visible)
	assert_eq(p._joystick.mouse_filter, joystick_filter)
	assert_false(p._pitch_scroll_input.visible)
	assert_eq(p._pitch_scroll_input.mouse_filter, Control.MOUSE_FILTER_IGNORE)
	assert_eq(p.board_rect(), Rect2(0, 342, 720, 492))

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

## Soltar a ação armada ao trocar de controle é uma decisão (conservadora), não uma necessidade:
## o Piano também arma Lá# e Si. Quem muda de controle recomeça sem ação pendente do antigo.
func test_swapping_during_a_run_keeps_the_melody_and_releases_the_armed_action_by_decision():
	var p = _practice()
	await wait_frames(2)
	# Correr armado antes de Começar: trocar de controle o solta, mesmo no Piano, que também o arma.
	p._character.handle_action("As4")
	assert_true(p._note_panel._armed_row.visible, "pré-condição: Correr armado na pílula")
	_choose(p, Modes.Mode.PIANO)
	await wait_frames(2)
	assert_false(p._note_panel._armed_row.visible, "trocar de controle solta a ação armada (decisão)")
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

# --- O foco direcional da faixa -----------------------------------------------------------

## O desenho da faixa nas telas altas, para ler o foco: no alto a linha do Instrumento; no meio
## Curto e Pista; embaixo Roda, Piano, Braço e Começar. Curto e Roda ficam na ponta da esquerda;
## Pista e Começar, na da direita.
##
## Cada seta vai para a peça que está do lado dela e, nas pontas, o foco fica onde está (a faixa
## não deixa o foco sair sem querer). A única saída é de propósito: o Instrumento, para cima, vai
## para a Pausa, que fica logo acima dele, e a Pausa já volta para ele para baixo. Curto e Pista
## sobem para o Instrumento, que desce para o Curto. Pista, para baixo, vai para o Começar (é o que
## está embaixo da maior parte dela), e Piano e Roda sobem para o Curto.
const STRIP_FOCUS_TALL := {
	"Instrumento": {SIDE_LEFT: "Instrumento", SIDE_RIGHT: "Instrumento", SIDE_TOP: "Pausa",
		SIDE_BOTTOM: "Curto"},
	"Curto": {SIDE_LEFT: "Curto", SIDE_RIGHT: "Pista", SIDE_TOP: "Instrumento", SIDE_BOTTOM: "Roda"},
	"Pista": {SIDE_LEFT: "Curto", SIDE_RIGHT: "Pista", SIDE_TOP: "Instrumento", SIDE_BOTTOM: "Começar"},
	"Roda": {SIDE_LEFT: "Roda", SIDE_RIGHT: "Piano", SIDE_TOP: "Curto", SIDE_BOTTOM: "Roda"},
	"Piano": {SIDE_LEFT: "Roda", SIDE_RIGHT: "Braço", SIDE_TOP: "Curto", SIDE_BOTTOM: "Piano"},
	"Braço": {SIDE_LEFT: "Piano", SIDE_RIGHT: "Começar", SIDE_TOP: "Pista", SIDE_BOTTOM: "Braço"},
	"Começar": {SIDE_LEFT: "Braço", SIDE_RIGHT: "Começar", SIDE_TOP: "Pista", SIDE_BOTTOM: "Começar"},
}
## Em 16:9 o Instrumento é um botão à esquerda do Curto, acima da Roda: o Curto passa a ficar em
## cima do Piano.
const STRIP_FOCUS_LOW := {
	"Instrumento": {SIDE_LEFT: "Instrumento", SIDE_RIGHT: "Curto", SIDE_TOP: "Pausa",
		SIDE_BOTTOM: "Roda"},
	"Curto": {SIDE_LEFT: "Instrumento", SIDE_RIGHT: "Pista", SIDE_TOP: "Curto", SIDE_BOTTOM: "Piano"},
	"Pista": {SIDE_LEFT: "Curto", SIDE_RIGHT: "Pista", SIDE_TOP: "Pista", SIDE_BOTTOM: "Começar"},
	"Roda": {SIDE_LEFT: "Roda", SIDE_RIGHT: "Piano", SIDE_TOP: "Instrumento", SIDE_BOTTOM: "Roda"},
	"Piano": {SIDE_LEFT: "Roda", SIDE_RIGHT: "Braço", SIDE_TOP: "Curto", SIDE_BOTTOM: "Piano"},
	"Braço": {SIDE_LEFT: "Piano", SIDE_RIGHT: "Começar", SIDE_TOP: "Pista", SIDE_BOTTOM: "Braço"},
	"Começar": {SIDE_LEFT: "Braço", SIDE_RIGHT: "Começar", SIDE_TOP: "Pista", SIDE_BOTTOM: "Começar"},
}
const SIDE_NAMES := {SIDE_LEFT: "esquerda", SIDE_RIGHT: "direita", SIDE_TOP: "cima", SIDE_BOTTOM: "baixo"}

## As peças da faixa e a Pausa pelo nome, na ordem em que o Tab as visita.
func _strip_pieces(p) -> Dictionary:
	var seg = p._hud._mode_seg
	return {"Instrumento": p._hud._linha, "Curto": p._hud._preset_opt, "Pista": p._hud._cue_opt,
		"Roda": seg.botoes[0],
		"Piano": seg.botoes[1], "Braço": seg.botoes[2], "Começar": p._hud._start_btn,
		"Pausa": p._hud._pause_btn}

func _name_of(pieces: Dictionary, control: Control) -> String:
	for key in pieces:
		if pieces[key] == control:
			return key
	return "(nenhuma)" if control == null else "(outra: %s)" % control.name

func test_the_arrows_move_the_focus_to_the_piece_beside_in_the_strip():
	for case in [[Vector2i(720, 1280), STRIP_FOCUS_LOW], [Vector2i(720, 1600), STRIP_FOCUS_TALL]]:
		var p = _practice(case[0])
		await wait_frames(2)
		var pieces := _strip_pieces(p)
		var mapa: Dictionary = case[1]
		for piece in mapa:
			for side in mapa[piece]:
				var got := _name_of(pieces, pieces[piece].find_valid_focus_neighbor(side))
				assert_eq(got, mapa[piece][side],
					"%s: de %s para %s" % [case[0], piece, SIDE_NAMES[side]])

## De cada peça de `pieces` se chega a todas as outras só pelas setas, ida e volta.
func _assert_every_piece_reaches_every_other(pieces: Dictionary, where: String) -> void:
	for start in pieces:
		var seen := {start: true}
		var queue := [start]
		while not queue.is_empty():
			var at: String = queue.pop_front()
			for side in SIDE_NAMES:
				var next := _name_of(pieces, pieces[at].find_valid_focus_neighbor(side))
				if pieces.has(next) and not seen.has(next):
					seen[next] = true
					queue.append(next)
		for piece in pieces:
			assert_true(seen.has(piece), "%s: de %s, pelas setas, não se chega a %s" % [where, start, piece])

## O foco nunca isola uma peça: de qualquer uma das sete (a faixa e a Pausa) se chega a todas as
## outras só pelas setas, ida e volta.
func test_every_piece_reaches_every_other_by_the_arrows():
	for size in [Vector2i(720, 1280), Vector2i(720, 1600)]:
		var p = _practice(size)
		await wait_frames(2)
		_assert_every_piece_reaches_every_other(_strip_pieces(p), "%s, painel fechado" % [size])

## No fim de toda sequência da Prática o painel de resultado abre, e o Repetir é a oitava peça do
## foco. Sem ligá-lo, a seta para baixo de Roda, Piano, Braço e Começar caía neles mesmos (o foco
## "fica onde está") e só o Tab chegava ao Repetir: quem joga com o direcional do controle, que
## não tem Tab, não o alcançava.
const STATS := {"first_try_hits": 3, "total_trips": 1, "elapsed_sec": 4.0}

func _again_button(p) -> Button:
	return p._hud._stats_panel.find_children("*", "Button", true, false)[0]

func test_the_arrows_reach_the_again_button_when_the_result_is_open():
	for size in [Vector2i(720, 1280), Vector2i(720, 1600)]:
		var p = _practice(size)
		await wait_frames(2)
		p._hud.show_stats(STATS)
		await wait_frames(2)
		var again := _again_button(p)
		assert_true(again.is_visible_in_tree(), "pré-condição: o Repetir aparece com o painel")
		var pieces := _strip_pieces(p)
		pieces["Repetir"] = again
		for piece in ["Roda", "Piano", "Braço", "Começar"]:
			assert_eq(_name_of(pieces, pieces[piece].find_valid_focus_neighbor(SIDE_BOTTOM)), "Repetir",
				"%s: de %s, a seta para baixo vai ao Repetir" % [size, piece])
		assert_eq(_name_of(pieces, again.find_valid_focus_neighbor(SIDE_TOP)), "Braço",
			"%s: do Repetir, a seta para cima volta para a faixa" % [size])
		_assert_every_piece_reaches_every_other(pieces, "%s, painel aberto" % [size])
		# O Tab segue a ordem da árvore: o Repetir vem depois da Pausa e dá a volta no Curto.
		assert_eq(_name_of(pieces, pieces["Pausa"].find_next_valid_focus()), "Repetir", "Tab depois da Pausa")
		assert_eq(_name_of(pieces, again.find_next_valid_focus()), "Instrumento", "Tab depois do Repetir")

## Fechado o painel, o Repetir some do foco: as quatro peças de baixo voltam a segurar a seta
## para baixo, e as sete de antes continuam se alcançando.
func test_closing_the_result_gives_the_strip_its_arrows_back():
	var p = _practice()
	await wait_frames(2)
	p._hud.show_stats(STATS)
	await wait_frames(2)
	p._hud.hide_stats()
	await wait_frames(2)
	var pieces := _strip_pieces(p)
	for piece in ["Roda", "Piano", "Braço", "Começar"]:
		assert_eq(_name_of(pieces, pieces[piece].find_valid_focus_neighbor(SIDE_BOTTOM)), piece,
			"%s volta a segurar a seta para baixo" % piece)
	_assert_every_piece_reaches_every_other(pieces, "painel fechado de novo")

## O Tab segue a ordem de leitura da faixa: a de cima, a de baixo e a Pausa.
func test_tab_visits_the_strip_in_reading_order_then_the_pause():
	var p = _practice()
	await wait_frames(2)
	var pieces := _strip_pieces(p)
	var order: Array = pieces.keys()
	for i in range(order.size() - 1):
		assert_eq(_name_of(pieces, pieces[order[i]].find_next_valid_focus()), order[i + 1],
			"Tab depois de %s" % order[i])

## De ponta a ponta: a tecla de seta, empurrada na tela, leva o foco de verdade (o que o
## find_valid_focus_neighbor promete, o motor cumpre ao tratar a tecla).
func test_the_arrow_keys_move_the_focus_in_the_strip():
	var p = _practice()
	await wait_frames(2)
	var pieces := _strip_pieces(p)
	var screen: Viewport = p.get_viewport()
	var steps := [["Braço", KEY_RIGHT, "Começar"], ["Começar", KEY_LEFT, "Braço"],
		["Pista", KEY_DOWN, "Começar"], ["Começar", KEY_UP, "Pista"], ["Pista", KEY_LEFT, "Curto"],
		["Curto", KEY_RIGHT, "Pista"], ["Curto", KEY_DOWN, "Piano"], ["Piano", KEY_UP, "Curto"],
		["Curto", KEY_LEFT, "Instrumento"], ["Instrumento", KEY_RIGHT, "Curto"],
		["Instrumento", KEY_DOWN, "Roda"], ["Roda", KEY_UP, "Instrumento"],
		["Instrumento", KEY_UP, "Pausa"], ["Pausa", KEY_DOWN, "Instrumento"]]
	for step in steps:
		pieces[step[0]].grab_focus()
		for pressed in [true, false]:
			var key := InputEventKey.new()
			key.keycode = step[1]
			key.physical_keycode = step[1]
			key.pressed = pressed
			screen.push_input(key)
		await wait_frames(1)
		assert_eq(_name_of(pieces, screen.gui_get_focus_owner()), step[2],
			"%s, tecla %s" % [step[0], OS.get_keycode_string(step[1])])
