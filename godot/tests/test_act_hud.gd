extends GutTest

# HUD por ato, como na coluna "HUD / Auxílio Visual" de docs/story.md.
# Do Ato II em diante os controles não dizem o nome das notas; no Ato III a pílula
# fica sem nome, frequência nem cor, e o botão de ouvir de novo continua fora dela.

const PlaygroundScene := preload("res://scenes/Playground.tscn")
const ColorDistance := preload("res://scripts/ColorDistance.gd")
const HudPalette := preload("res://scripts/HudPalette.gd")

const ACT_TWO := ["ch2_sem_baba", "ch2_gravacao_esquecida", "ch2_treino_bairro", "ch2_ligacao_maestro"]
const ACT_THREE := ["ch3_rumo_estacao", "ch3_saguao_embarque", "ch3_porta_vagao"]
## Roda (8), piano (12) e ações (4 palavras e 4 adesivos): o braço de afinação não escreve nomes.
const NAMES_ON_ALL_CONTROLS := 28

var _level_before = null
var _sandbox_before := true
var _scheme_before := ""
var _cues_before := true

func before_each():
	_level_before = LevelManager.current_level
	_sandbox_before = LevelManager.is_sandbox
	_scheme_before = ColorSchemeSettings.scheme_id
	_cues_before = ColorSchemeSettings.control_cues
	LevelManager.is_sandbox = true
	ColorSchemeSettings.set_control_cues(true)
	InputModeSettings.set_mode(InputModeSettings.Mode.JOYSTICK)

func after_each():
	LevelManager.current_level = _level_before
	LevelManager.is_sandbox = _sandbox_before
	ColorSchemeSettings.set_scheme(_scheme_before)
	ColorSchemeSettings.set_control_cues(_cues_before)
	CueSettings.set_level(0)
	InputModeSettings.set_mode(InputModeSettings.Mode.JOYSTICK)

func _playground() -> Node:
	var p = PlaygroundScene.instantiate()
	add_child_autofree(p)
	return p

func _load(p: Node, preset_id: String) -> void:
	var lvl = LevelCatalog.by_id(preset_id)
	p._begin_preset(preset_id, lvl.default_cue_level if lvl != null else 0)

## Todo texto que os controles de jogo exibem, no modo de input que for.
func _control_names(p: Node) -> Array:
	var names: Array = []
	for control in [p._joystick, p._piano_input, p._pitch_scroll_input, p._special_actions]:
		for node in control.find_children("*", "", true, false):
			if (node is Label or node is Button) and node.text != "":
				names.append(node.text)
	return names

func _assert_controls_colored(p: Node, what: String) -> void:
	var wheel = p._joystick
	for i in range(wheel._slice_note_keys.size()):
		var expected: Color = NoteMapping.color_for(wheel._slice_note_keys[i])
		assert_eq(Color(wheel._slice_polygons[i].color, 1.0), Color(expected, 1.0), "%s: fatia %d" % [what, i])
		assert_true(wheel._slice_icons[i].visible, "%s: seta %d" % [what, i])
	for i in range(p._piano_input._buttons.size()):
		var key: Button = p._piano_input._buttons[i]
		assert_eq(key.get_theme_stylebox("normal").bg_color,
			NoteMapping.color_for(p._piano_input._button_notes[i]), "%s: tecla %d" % [what, i])
		assert_true(p._piano_input._key_icons[i].visible, "%s: ícone da tecla %d" % [what, i])
	for i in range(p._special_actions._buttons.size()):
		var plate: Button = p._special_actions._buttons[i]
		assert_eq(plate.get_theme_stylebox("normal").bg_color,
			NoteMapping.color_for(p._special_actions._button_notes[i]), "%s: placa %d" % [what, i])
		assert_true(p._special_actions._icons[i].visible, "%s: ícone da placa %d" % [what, i])
	assert_eq(p._pitch_scroll_input._tapes().size(), 12, "%s: fitinhas do braço" % what)

func test_only_acts_two_and_three_of_the_story_remove_the_note_names():
	for lvl in LevelCatalog.ALL:
		assert_eq(lvl.get("remove_control_names"), lvl.chapter == 2 or lvl.chapter == 3, lvl.id)

func test_act_two_controls_keep_color_and_icons_but_say_no_name():
	var p = _playground()
	for id in ACT_TWO:
		_load(p, id)
		assert_eq(_control_names(p), [], id)
		_assert_controls_colored(p, id)

func test_act_three_controls_have_neither_color_nor_name():
	var p = _playground()
	for id in ACT_THREE:
		_load(p, id)
		assert_eq(_control_names(p), [], id)
		# Papel noturno, como o resto do HUD: nenhuma cor de nota.
		assert_eq(p._joystick._slice_polygons[0].color, HudPalette.NIGHT, id)
		# No braço ficam só as marcas de posição, sem cor (como o desenho do teclado).
		var marcas: Array = p._pitch_scroll_input._tapes()
		assert_eq(marcas.size(), 12, id)
		for marca in marcas:
			for camada in marca["layers"]:
				assert_lt(camada["color"].s, 0.15, id)

func test_names_come_back_in_act_one_the_notebooks_and_free_play():
	var p = _playground()
	for id in ["ch1_tempo_partitura", "arcade_suzuki_1_1_1", "curto"]:
		_load(p, "ch2_sem_baba")
		_load(p, id)
		assert_eq(_control_names(p).size(), NAMES_ON_ALL_CONTROLS, id)

func test_the_switch_never_brings_names_back_where_the_scene_removes_them():
	var p = _playground()
	_load(p, "ch2_sem_baba")
	ColorSchemeSettings.set_control_cues(false)
	assert_eq(_control_names(p), [], "desligado")
	assert_eq(p._special_actions._buttons[0].get_theme_stylebox("normal").bg_color,
		p._special_actions.NEUTRAL_BUTTON, "o interruptor continua desligando a cor")
	ColorSchemeSettings.set_control_cues(true)
	assert_eq(_control_names(p), [], "religado")
	_assert_controls_colored(p, "religado")
	ColorSchemeSettings.set_scheme("alto_contraste")
	p._special_actions.on_armed_state_changed(true, true)
	p._piano_input.on_armed_state_changed(true, true)
	assert_eq(_control_names(p), [], "repintar não reescreve os nomes")

# --------------------------------------------------------------------------
# A barra e a faixa da nota escurecem junto com a visão do Arthur
# --------------------------------------------------------------------------

## O corpo pintado atrás de um texto: papel claro de dia, papel noturno à noite.
func _body(control: Control, box := "panel") -> Color:
	return (control.get_theme_stylebox(box) as StyleBoxFlat).bg_color

func _assert_paper(control: Control, inks: Array, night: bool, what: String, box := "panel") -> void:
	var body := _body(control, box)
	if night:
		assert_lt(body.get_luminance(), 0.2, "%s: papel noturno" % what)
	else:
		assert_gt(body.get_luminance(), 0.8, "%s: papel claro" % what)
	for ink: Color in inks:
		if night:
			assert_gt(ink.get_luminance(), 0.6, "%s: texto claro (%s)" % [what, ink.to_html(false)])
		assert_gte(ColorDistance.contrast_ratio(ink, body), 4.5,
			"%s: texto %s sobre %s" % [what, ink.to_html(false), body.to_html(false)])

func _assert_hud_paper(p: Node, night: bool, what: String) -> void:
	var pause: Button = p._hud._pause_btn
	_assert_paper(pause, [pause.get_theme_color("font_color"), pause.get_theme_color("glyph_color")],
		night, what + ", pausa", "normal")
	var listen: Button = p._replay_button
	_assert_paper(listen, [listen.get_theme_color("font_color")], night, what + ", ouvir", "normal")
	var note = p._note_panel
	_assert_paper(note, [note._label, note._freq, note._counter, note._guide_lbl].map(
		func(label: Label): return label.get_theme_color("font_color")), night, what + ", pílula")

func test_the_hud_is_night_paper_only_in_acts_two_and_three():
	var p = _playground()
	var seen := {true: 0, false: 0}
	for lvl in LevelCatalog.ALL:
		var night: bool = lvl.chapter == 2 or lvl.chapter == 3
		# Vindo do escuro, a cena clara tem de voltar ao papel claro, e vice-versa.
		_load(p, "ch1_tempo_partitura" if night else "ch2_sem_baba")
		_load(p, lvl.id)
		_assert_hud_paper(p, night, lvl.id)
		seen[night] += 1
		await get_tree().process_frame  # libera a cena anterior antes da próxima
	assert_eq(seen[true], ACT_TWO.size() + ACT_THREE.size(), "todas as cenas com cone ou apagão")
	assert_gt(seen[false], 10, "Ato I e cadernos")
	_load(p, "ch2_sem_baba")
	_load(p, "curto")
	_assert_hud_paper(p, false, "prática livre")

## Sem os efeitos de visão o Arthur não escurece, e o HUD também não.
func test_turning_the_vision_effects_off_brings_the_light_paper_back():
	var p = _playground()
	_load(p, "ch2_sem_baba")
	CueSettings.set_vision_effects_enabled(false)
	_assert_hud_paper(p, false, "efeitos desligados")
	CueSettings.set_vision_effects_enabled(true)
	_assert_hud_paper(p, true, "efeitos religados")

## O retrato faz parte do HUD: fica no escuro junto, sem perder a cor do estado.
func test_the_portrait_card_darkens_with_the_hud():
	var p = _playground()
	var portrait: CharacterPortrait = p._character_portrait
	_load(p, "ch3_rumo_estacao")
	for state in CharacterPortrait.State.values():
		portrait.set_state(state)
		assert_lt(_body(portrait).get_luminance(), 0.3, "estado %d à noite" % state)
		assert_lt(portrait._texture_rect.self_modulate.get_luminance(), 0.75, "a arte %d também" % state)
		var border: Color = (portrait.get_theme_stylebox("panel") as StyleBoxFlat).border_color
		assert_gte(ColorDistance.contrast_ratio(border, Color.BLACK), 3.0, "a moldura %d se vê no apagão" % state)
	_load(p, "ch1_tempo_partitura")
	portrait.set_state(CharacterPortrait.State.IDLE)
	assert_gt(_body(portrait).get_luminance(), 0.7, "de dia o cartão volta a ser claro")
	assert_eq(portrait._texture_rect.self_modulate, Color.WHITE, "e a arte também")

## O emoji sai escuro sobre o papel noturno: o HUD fica no texto e no desenho em código.
func test_the_hud_has_no_note_emoji():
	var p = _playground()
	_load(p, "ch2_sem_baba")
	p._note_panel.set_phase(Conductor.Phase.CALL)
	assert_eq(p._note_panel._badge_label.text, "SUA VEZ")
	assert_eq(p._replay_button.text, "Ouvir de novo")
	p._note_panel.show_title("Memória 2.1", "Sem Babá")
	assert_eq(p._note_panel._title_name.text, "Sem Babá")

# --------------------------------------------------------------------------
# Ouvir de novo no escuro
# --------------------------------------------------------------------------

## Tela no tamanho de projeto: a janela raiz em headless daria folga que o
## aparelho não tem.
func _phone_screen() -> SubViewport:
	var screen := SubViewport.new()
	screen.size = Vector2i(
		ProjectSettings.get_setting("display/window/size/viewport_width"),
		ProjectSettings.get_setting("display/window/size/viewport_height"))
	add_child_autofree(screen)
	return screen

## A cena 3.1 como o jogador a recebe: HUD de campanha no tamanho de projeto, o
## bilhete dispensado e a vez dele chegada.
func _station_on_the_player_turn() -> Node:
	LevelManager.is_sandbox = false
	LevelManager.select_level("ch3_rumo_estacao")
	var screen := _phone_screen()
	var p = PlaygroundScene.instantiate()
	screen.add_child(p)
	var bilhete = p._story_intro_modal
	bilhete._on_start_pressed()
	if bilhete.dialogue != null:  # falas antes, se o roteiro tiver
		bilhete.dialogue.skip()
	bilhete.free()
	var c = p._conductor
	while c.phase == c.Phase.PREVIEW:
		c._advance()
	await wait_frames(2)
	return p

func _tap(viewport: Viewport, at: Vector2) -> void:
	for pressed in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.position = at
		event.global_position = at
		event.pressed = pressed
		viewport.push_input(event)

func test_the_station_keeps_a_listen_button_clear_of_the_clock_and_controls():
	var p = await _station_on_the_player_turn()
	var button: Button = p._replay_button
	assert_true(p._is_blackout(), "pré-condição: apagão")
	assert_true(p._clock_label.visible, "pré-condição: relógio na tela")
	assert_true(button.is_visible_in_tree(), "o botão de ouvir aparece no escuro")
	for mode in InputModeSettings.Mode.values():
		InputModeSettings.set_mode(mode)
		p._apply_input_mode()
		await wait_frames(1)
		var area := button.get_global_rect()
		assert_gte(area.size.y, 96.0, "modo %d: baixo demais para achar no escuro" % mode)
		assert_true(p.get_viewport().get_visible_rect().encloses(area), "modo %d: fora da tela" % mode)
		for other: Control in [p._clock_label, p._note_panel, p._hud._pause_btn, p._character_portrait,
				p._joystick, p._special_actions, p._piano_input, p._pitch_scroll_input]:
			if other.visible:
				assert_false(area.intersects(other.get_global_rect()),
					"modo %d: o botão cobre %s" % [mode, other.name])

func test_tapping_listen_in_the_station_replays_the_note_without_a_miss():
	var p = await _station_on_the_player_turn()
	var c = p._conductor
	watch_signals(c)
	_tap(p.get_viewport(), p._replay_button.get_global_rect().get_center())
	assert_signal_emit_count(c, "call_cue", 1, "um toque, uma repetição da nota")
	assert_signal_emitted_with_parameters(c, "call_cue", [c._preset.notes[0], 0])
	assert_signal_not_emitted(c, "note_resolved")
	assert_eq(c._stats.pitch_misses, 0)
	assert_false(p._character.is_tripping())
	assert_eq(c.phase, c.Phase.CALL)

## O toque que pede a nota não pode ser coberto pela descrição do botão.
func test_tapping_listen_does_not_talk_over_the_note():
	var p = await _station_on_the_player_turn()
	var button: Button = p._replay_button
	AccessibleAnnouncer._last_announced_text = ""
	_tap(p.get_viewport(), button.get_global_rect().get_center())
	assert_true(button.has_focus(), "pré-condição: o toque deu foco ao botão")
	assert_eq(AccessibleAnnouncer._last_announced_text, "")

func test_a_miss_in_the_station_is_spoken_without_note_or_direction():
	var p = await _station_on_the_player_turn()
	# Sem o medidor: na história a voz diz a confiança logo depois do erro (test_confianca_na_partida).
	p._conductor.confianca.regra = p._conductor.confianca.Regra.ESTUDO
	p._on_note_triggered("A4")  # nota de ação: errada em qualquer melodia
	assert_eq(p._conductor._stats.pitch_misses, 1, "pré-condição: errou")
	assert_eq(AccessibleAnnouncer._last_announced_text, "Nota errada.")

## Na Prática Livre há a faixa de escolhas: o Ouvir não cruza nem ela nem o braço.
func test_the_listen_button_clears_the_pitch_board_in_free_play():
	var screen := _phone_screen()
	var p = PlaygroundScene.instantiate()
	screen.add_child(p)
	p._begin_preset("curto", 3, InputModeSettings.Mode.PITCH_SCROLL)
	await wait_frames(2)
	var area: Rect2 = p._replay_button.get_global_rect()
	assert_false(area.intersects(p._pitch_scroll_input.get_global_rect()), "braço")
	assert_false(area.intersects(p._hud._top_panel.get_global_rect()), "faixa da Prática")
