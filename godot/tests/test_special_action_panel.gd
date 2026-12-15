extends GutTest
## As quatro ações redondas. O aro é a stylebox do botão, na cor da nota; o miolo de 100 leva
## o ícone e a palavra da ação; o nome da nota vai num adesivo sobre o topo do aro.

const PanelScene := preload("res://scenes/SpecialActionPanel.tscn")
# ColorDistance é RefCounted, não autoload -- precisa de preload pra ser usado.
const ColorDistance := preload("res://scripts/ColorDistance.gd")
const ActionIconScript := preload("res://scripts/ActionIcon.gd")
const HudLayout := preload("res://scripts/HudLayout.gd")

const PAPER := Color("#f5efe4")
const PAPER_PRESSED := Color("#e6dbc8")
const INK := Color("#1a120c")
const NIGHT := Color("#241c16")
const NIGHT_PRESSED := Color("#3a2d23")
const AMBER := Color("#ffd27a")
const SOFT_PAPER := Color("#cfc4b2")
const WORDS := ["Usar", "Pegar", "Correr", "Pular"]
const SCHEMES := ["classico", "pedagogico", "alto_contraste"]

func _make() -> Node:
	var p = PanelScene.instantiate()
	add_child_autofree(p)
	return p

## O painel numa tela do tamanho de projeto, para o toque de verdade.
func _on_screen() -> Node:
	var screen := SubViewport.new()
	screen.size = Vector2i(720, 1280)
	add_child_autofree(screen)
	var p = PanelScene.instantiate()
	screen.add_child(p)
	p.position = Vector2(100, 100)
	p.size = HudLayout.ACTIONS_SIZE
	return p

func _push(viewport: Viewport, at: Vector2, pressed: bool) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.position = at
	event.global_position = at
	event.pressed = pressed
	viewport.push_input(event)

## Cor do aro. Ela mora na StyleBoxFlat e NÃO no modulate: modulate se propaga pros
## filhos, e tingir o botão com a cor da nota tingiria o miolo junto.
func _bg(btn: Button) -> Color:
	return btn.get_theme_stylebox("normal").bg_color

func _ring(btn: Button, state := "normal") -> StyleBoxFlat:
	return btn.get_theme_stylebox(state) as StyleBoxFlat

func _core(p: Node, i: int) -> StyleBoxFlat:
	return p._cores[i].get_theme_stylebox("panel") as StyleBoxFlat

## Retângulo de um filho, nas coordenadas do botão dele. Somado pelas posições locais:
## o pulso do toque aumenta o botão inteiro e entraria no retângulo global.
func _within(btn: Button, child: Control) -> Rect2:
	var at := Vector2.ZERO
	var walker: Control = child
	while walker != btn:
		at += walker.position
		walker = walker.get_parent()
	return Rect2(at, child.size)

func before_each():
	ColorSchemeSettings.reset_to_defaults()

func after_each():
	# O painel não consulta mais o nível de pista, mas há teste aqui que o sobe
	# justamente para provar isso -- e CueSettings é autoload, não se reseta
	# sozinho. reset_to_defaults() religa o interruptor de pistas junto.
	CueSettings.set_level(0)
	ColorSchemeSettings.reset_to_defaults()

func test_four_buttons_created():
	var p = _make()
	assert_eq(p._buttons.size(), 4)

func test_button_notes_in_expected_order():
	var p = _make()
	assert_eq(p._button_notes, ["Gs4", "A4", "As4", "B4"])

func test_button_press_emits_note_triggered_gs4():
	var p = _make()
	watch_signals(p)
	p._buttons[0].pressed.emit()
	assert_signal_emitted_with_parameters(p, "note_triggered", ["Gs4"])

func test_button_press_emits_note_triggered_a4():
	var p = _make()
	watch_signals(p)
	p._buttons[1].pressed.emit()
	assert_signal_emitted_with_parameters(p, "note_triggered", ["A4"])

func test_button_press_emits_note_triggered_as4():
	var p = _make()
	watch_signals(p)
	p._buttons[2].pressed.emit()
	assert_signal_emitted_with_parameters(p, "note_triggered", ["As4"])

func test_button_press_emits_note_triggered_b4():
	var p = _make()
	watch_signals(p)
	p._buttons[3].pressed.emit()
	assert_signal_emitted_with_parameters(p, "note_triggered", ["B4"])

func test_panel_visible_in_all_cue_levels():
	var p = _make()
	for lvl in range(4):
		CueSettings.set_level(lvl)
		assert_true(p.visible, "nível %d: painel visível" % lvl)

# --- A forma -------------------------------------------------------------------

func test_four_round_buttons_of_120_in_the_corners_of_the_panel():
	var p = _make()
	await wait_frames(1)
	var corners := [Vector2(0, 0), Vector2(136, 0), Vector2(0, 148), Vector2(136, 148)]
	for i in range(4):
		var btn: Button = p._buttons[i]
		assert_eq(btn.position, corners[i], "ação %d" % i)
		assert_eq(btn.size, Vector2(120, 120), "ação %d" % i)
		for state in ["normal", "pressed", "hover", "disabled"]:
			assert_eq(_ring(btn, state).corner_radius_top_left, 60, "ação %d %s: redonda" % [i, state])
			assert_eq(_ring(btn, state).border_width_left, 3, "ação %d %s: borda" % [i, state])
		assert_eq(_ring(btn).border_color, INK, "ação %d" % i)

func test_each_button_has_a_core_of_100_in_the_middle():
	var p = _make()
	await wait_frames(1)
	for i in range(4):
		assert_eq(_within(p._buttons[i], p._cores[i]), Rect2(10, 10, 100, 100), "ação %d" % i)
		var core := _core(p, i)
		assert_eq(core.bg_color, PAPER, "ação %d" % i)
		assert_eq(core.border_color, INK, "ação %d" % i)
		assert_eq(core.border_width_left, 2, "ação %d" % i)
		assert_eq(core.corner_radius_top_left, 50, "ação %d: redondo" % i)

func test_the_panel_and_everything_inside_the_buttons_let_the_touch_through():
	var p = _make()
	assert_eq(p.mouse_filter, Control.MOUSE_FILTER_IGNORE, "a raiz não segura o toque nos vãos")
	for btn: Button in p._buttons:
		assert_eq(btn.mouse_filter, Control.MOUSE_FILTER_STOP)
		for node in btn.find_children("*", "Control", true, false):
			assert_eq(node.mouse_filter, Control.MOUSE_FILTER_IGNORE, "%s come o toque" % node.name)

func test_a_real_touch_on_each_circle_plays_its_note_and_the_gaps_play_nothing():
	var p = _on_screen()
	await wait_frames(2)
	watch_signals(p)
	for i in range(4):
		var at: Vector2 = p._buttons[i].get_global_rect().get_center()
		_push(p.get_viewport(), at, true)
		_push(p.get_viewport(), at, false)
		assert_signal_emit_count(p, "note_triggered", i + 1, "ação %d" % i)
		assert_signal_emitted_with_parameters(p, "note_triggered", [p._button_notes[i]])
	# Entre as colunas, entre as linhas (ao lado do adesivo) e no meio dos quatro.
	for gap: Vector2 in [Vector2(128, 60), Vector2(10, 134), Vector2(128, 134)]:
		_push(p.get_viewport(), p.global_position + gap, true)
		_push(p.get_viewport(), p.global_position + gap, false)
	assert_signal_emit_count(p, "note_triggered", 4, "vão não toca nada")

## Um toque no alto do adesivo, que passa do topo do botão.
func _tap_sticker(p: Node, i: int) -> void:
	var sticker: Rect2 = p._stickers[i].get_global_rect()
	var at := Vector2(sticker.get_center().x, sticker.position.y + 2.0)
	assert_lt(at.y, p._buttons[i].global_position.y, "pré-condição: acima do botão")
	_push(p.get_viewport(), at, true)
	_push(p.get_viewport(), at, false)

## O adesivo é parte do botão que o jogador vê: tocar nele toca a nota.
func test_a_touch_on_the_sticker_plays_its_note():
	var p = _on_screen()
	await wait_frames(2)
	watch_signals(p)
	for i in range(4):
		_tap_sticker(p, i)
		assert_signal_emit_count(p, "note_triggered", i + 1, "ação %d" % i)
		assert_signal_emitted_with_parameters(p, "note_triggered", [p._button_notes[i]])

func test_without_the_sticker_the_space_above_the_ring_plays_nothing():
	ColorSchemeSettings.set_control_cues(false)
	var p = _on_screen()
	await wait_frames(2)
	watch_signals(p)
	for i in range(4):
		_tap_sticker(p, i)
	assert_signal_not_emitted(p, "note_triggered")

func test_a_finger_down_sinks_the_face_and_darkens_the_core():
	var p = _on_screen()
	await wait_frames(2)
	for night in [false, true]:
		p.set_night(night)
		await wait_frames(1)
		var btn: Button = p._buttons[0]
		var rest_core := _within(btn, p._cores[0])
		var at: Vector2 = btn.get_global_rect().get_center()
		_push(p.get_viewport(), at, true)
		await wait_frames(2)
		assert_eq(_within(btn, p._cores[0]).position, rest_core.position + Vector2(0, 4), "noite %s: afunda" % night)
		assert_eq(_core(p, 0).bg_color, NIGHT_PRESSED if night else PAPER_PRESSED, "noite %s" % night)
		assert_eq(_ring(btn, "pressed").expand_margin_top, -4.0, "noite %s: o aro desce junto" % night)
		assert_eq(_ring(btn, "pressed").expand_margin_bottom, 4.0, "noite %s: o aro desce junto" % night)
		_push(p.get_viewport(), at, false)
		await wait_frames(2)
		assert_eq(_within(btn, p._cores[0]), rest_core, "noite %s: volta" % night)
		assert_eq(_core(p, 0).bg_color, NIGHT if night else PAPER, "noite %s" % night)

# --- Palavra, ícone e adesivo ---------------------------------------------------

func test_each_button_has_action_icon_child():
	var p = _make()
	var expected_actions = ["interagir", "pegar", "correr", "pular"]
	for i in range(p._buttons.size()):
		var btn = p._buttons[i]
		var icon: Node = null
		for child in btn.find_children("*", "", true, false):
			if child.get_script() == ActionIconScript:
				icon = child
				break
		assert_not_null(icon, "botão %d sem ActionIcon" % i)
		assert_eq(icon.action_id, expected_actions[i],
			"ActionIcon do botão %d deveria ser %s" % [i, expected_actions[i]])

func test_set_action_updates_action_id():
	var icon = ActionIconScript.new()
	icon.size = Vector2(64, 64)
	add_child_autofree(icon)
	icon.set_action("pular")
	assert_eq(icon.action_id, "pular")

func test_action_icon_ignores_unknown_action():
	var icon = ActionIconScript.new()
	icon.size = Vector2(64, 64)
	add_child_autofree(icon)
	icon.set_action("inexistente")
	await get_tree().process_frame  # força _draw() para garantir que o match no-op não quebra
	assert_eq(icon.action_id, "inexistente")

func test_with_names_each_core_shows_a_30px_icon_over_the_action_word():
	var p = _make()
	await wait_frames(2)
	for i in range(4):
		var btn: Button = p._buttons[i]
		var icon: Control = p._icons[i]
		var word: Label = p._labels[i]
		assert_true(word.visible, "ação %d" % i)
		assert_eq(word.text, WORDS[i])
		assert_eq(word.get_theme_font_size("font_size"), 26, "ação %d" % i)
		assert_eq(_within(btn, icon), Rect2(45, 25, 30, 30), "ação %d: ícone" % i)
		assert_eq(icon.frac, 1.0, "ação %d: o desenho enche os 30" % i)
		var box := _within(btn, word)
		assert_almost_eq(box.get_center().x, 60.0, 0.5, "ação %d: palavra no meio" % i)
		var font := word.get_theme_font("font")
		var baseline := box.position.y + (box.size.y - font.get_height(26)) * 0.5 + font.get_ascent(26)
		assert_almost_eq(baseline, 78.0, 2.0, "ação %d: linha de base" % i)
		assert_gte(baseline - 0.73 * 26.0 - 55.0, 3.0, "ação %d: respiro entre o ícone e a palavra" % i)
		var width := font.get_string_size(word.text, HORIZONTAL_ALIGNMENT_LEFT, -1, 26).x
		assert_lte(width, 85.0, "%s: não cabe na corda do círculo (%.1f)" % [word.text, width])

func test_without_names_only_a_48px_icon_sits_in_the_middle():
	var p = _make()
	p.set_level_names_allowed(false)
	await wait_frames(2)
	for i in range(4):
		assert_false(p._labels[i].visible, "ação %d: sem palavra" % i)
		assert_eq(p._labels[i].text, "", "ação %d" % i)
		assert_false(p._stickers[i].visible, "ação %d: sem adesivo" % i)
		assert_eq(p._sticker_labels[i].text, "", "ação %d" % i)
		assert_eq(_bg(p._buttons[i]), NoteMapping.color_for(p._button_notes[i]))
		assert_eq(_within(p._buttons[i], p._icons[i]), Rect2(36, 36, 48, 48), "ação %d" % i)
	p.set_level_names_allowed(true)
	await wait_frames(1)
	assert_eq(_within(p._buttons[0], p._icons[0]), Rect2(45, 25, 30, 30), "e volta")

func test_the_sticker_on_the_ring_names_the_note():
	var p = _make()
	await wait_frames(2)
	for i in range(4):
		var sticker: Control = p._stickers[i]
		assert_true(sticker.visible, "ação %d" % i)
		assert_eq(_within(p._buttons[i], sticker), Rect2(22, -18, 76, 30), "ação %d" % i)
		var box := sticker.get_theme_stylebox("panel") as StyleBoxFlat
		assert_eq(box.bg_color, PAPER, "ação %d" % i)
		assert_eq(box.border_color, INK, "ação %d" % i)
		assert_eq(box.border_width_left, 2, "ação %d" % i)
		assert_eq(box.corner_radius_top_left, 15, "ação %d" % i)
		var name: Label = p._sticker_labels[i]
		assert_eq(name.text, NoteMapping.label_for(p._button_notes[i]), "ação %d" % i)
		assert_eq(name.get_theme_font_size("font_size"), 26, "ação %d" % i)
		assert_almost_eq(name.get_global_rect().get_center().y, sticker.get_global_rect().get_center().y, 0.5)

# --- Pistas ---------------------------------------------------------------------

func test_control_cues_on_shows_name_and_color():
	var p = _make()
	assert_eq(p._sticker_labels[0].text, NoteMapping.label_for("Gs4"))
	assert_eq(_bg(p._buttons[0]), NoteMapping.color_for("Gs4"))

## O interruptor tira a cor e o nome da nota; a palavra da ação continua.
func test_control_cues_off_is_neutral_and_keeps_only_the_word():
	ColorSchemeSettings.set_control_cues(false)
	var p = _make()
	assert_eq(p._labels[0].text, "Usar")
	assert_true(p._labels[0].visible)
	assert_false(p._stickers[0].visible)
	assert_eq(p._sticker_labels[0].text, "")
	assert_eq(_bg(p._buttons[0]), p.NEUTRAL_BUTTON)
	assert_eq(p.NEUTRAL_BUTTON.to_html(false), "8c8c94")

func test_flipping_the_switch_repaints_without_restarting():
	# Sem a conexão de control_cues_changed, virar a chave não mexeria nos 4 botões até
	# a fase reiniciar -- e nenhum outro teste pega isso.
	var p = _make()
	ColorSchemeSettings.set_control_cues(false)
	assert_eq(_bg(p._buttons[0]), p.NEUTRAL_BUTTON, "o aro tem que ficar neutro na hora")
	assert_false(p._stickers[0].visible, "o adesivo tem que sumir na hora")
	ColorSchemeSettings.set_control_cues(true)
	assert_eq(_bg(p._buttons[0]), NoteMapping.color_for("Gs4"), "e voltar na hora")
	assert_true(p._stickers[0].visible)

func test_the_cue_level_no_longer_touches_the_plates():
	# O nível de PISTA não mexe nas ações. Quem tira nome e cor é a CENA da campanha
	# (set_level_names_allowed / set_level_cues_allowed), como manda docs/story.md.
	var p = _make()
	for lvl in range(4):
		CueSettings.set_level(lvl)
		assert_eq(p._sticker_labels[0].text, NoteMapping.label_for("Gs4"),
			"nível %d: o nome é material didático, não dificuldade" % lvl)
		assert_eq(_bg(p._buttons[0]), NoteMapping.color_for("Gs4"),
			"nível %d: a cor é material didático, não dificuldade" % lvl)

func test_buttons_repaint_when_scheme_changes():
	var p = _make()
	var antes = _bg(p._buttons[0])
	ColorSchemeSettings.set_scheme("alto_contraste")
	var depois = _bg(p._buttons[0])
	assert_ne(antes, depois, "os botões de ação deveriam seguir o esquema ativo")
	ColorSchemeSettings.reset_to_defaults()

# --- Noite ----------------------------------------------------------------------

func test_act_two_at_night_keeps_the_note_color_around_a_night_core():
	var p = _make()
	p.set_level_names_allowed(false)
	p.set_night(true)
	for i in range(4):
		assert_eq(_bg(p._buttons[i]), NoteMapping.color_for(p._button_notes[i]), "ação %d" % i)
		assert_eq(_ring(p._buttons[i]).border_color, PAPER, "ação %d" % i)
		assert_eq(_core(p, i).bg_color, NIGHT, "ação %d" % i)
		assert_eq(_core(p, i).border_color, PAPER, "ação %d" % i)
		assert_eq(p._icons[i]._tint, PAPER, "ação %d" % i)
	p.set_night(false)
	assert_eq(_core(p, 0).bg_color, PAPER, "e volta ao papel claro")
	assert_eq(p._icons[0]._tint, INK)

func test_act_three_at_night_has_a_brown_ring_without_color():
	var p = _make()
	p.set_level_cues_allowed(false)
	p.set_level_names_allowed(false)
	p.set_night(true)
	for i in range(4):
		assert_eq(_bg(p._buttons[i]), NIGHT_PRESSED, "ação %d" % i)
		assert_eq(_ring(p._buttons[i]).border_color, PAPER, "ação %d" % i)
		assert_eq(_core(p, i).bg_color, NIGHT, "ação %d" % i)
		assert_eq(_core(p, i).border_color, SOFT_PAPER, "ação %d" % i)

# --- Armada ---------------------------------------------------------------------

func test_on_armed_state_changed_brightens_correr_button():
	var p = _make()
	var base = _bg(p._buttons[2])  # As4 = correr (índice 2)
	p.on_armed_state_changed(true, false)
	assert_gt(_bg(p._buttons[2]).get_luminance(), base.get_luminance(), "armed brighten")
	assert_eq(p._armed, [false, false, true, false])

func test_on_armed_state_changed_brightens_pular_button():
	var p = _make()
	var base = _bg(p._buttons[3])  # B4 = pular (índice 3)
	p.on_armed_state_changed(false, true)
	assert_gt(_bg(p._buttons[3]).get_luminance(), base.get_luminance(), "armed brighten")
	assert_eq(p._armed, [false, false, false, true])

## Armada: o aro clareia (55% de branco) e ganha um anel âmbar chapado de 8 por fora. Uma
## sombra esmaeceria para fora e quase sumiria no escuro.
func test_an_armed_ring_whitens_and_gets_a_solid_amber_ring():
	var p = _make()
	await wait_frames(1)
	p.on_armed_state_changed(false, true)
	assert_eq(_bg(p._buttons[3]), NoteMapping.color_for("B4").lerp(Color.WHITE, 0.55))
	var halo: Panel = p._halos[3]
	assert_true(halo.visible)
	assert_eq(_within(p._buttons[3], halo), Rect2(-8, -8, 136, 136), "8 para fora de cada lado")
	var ring := halo.get_theme_stylebox("panel") as StyleBoxFlat
	assert_false(ring.draw_center, "só o anel")
	assert_eq(ring.border_width_left, 8)
	assert_eq(ring.border_color, AMBER)
	assert_eq(ring.corner_radius_top_left, 68, "redondo")
	assert_eq(ring.shadow_size, 0, "chapado")
	assert_true(halo.show_behind_parent, "o anel de foco continua por cima")
	for state in ["normal", "pressed"]:
		assert_ne(_ring(p._buttons[3], state).shadow_color, AMBER, "sem halo de sombra: " + state)
	assert_false(p._halos[2].visible, "só a armada")
	p.on_armed_state_changed(false, false)
	assert_false(halo.visible, "o anel sai")

func test_the_amber_ring_sinks_with_the_button():
	var p = _on_screen()
	await wait_frames(2)
	p.on_armed_state_changed(true, false)
	var btn: Button = p._buttons[2]
	var at: Vector2 = btn.get_global_rect().get_center()
	_push(p.get_viewport(), at, true)
	await wait_frames(2)
	assert_eq(_within(btn, p._halos[2]).position, Vector2(-8, -4), "apertado")
	_push(p.get_viewport(), at, false)
	await wait_frames(2)
	assert_eq(_within(btn, p._halos[2]).position, Vector2(-8, -8), "solto")

func test_disarm_restores_plate_color_to_cue_base():
	var p = _make()
	var base = _bg(p._buttons[2])
	p.on_armed_state_changed(true, false)
	p.on_armed_state_changed(false, false)
	assert_eq(_bg(p._buttons[2]), base, "o aro volta ao base após disarm")

func test_armed_brighten_respects_the_neutral_plate():
	# Com o interruptor desligado a cor base é NEUTRAL_BUTTON; armada clareia em cima
	# dela, e não da cor da nota.
	var p = _make()
	ColorSchemeSettings.set_control_cues(false)
	p.on_armed_state_changed(true, false)
	assert_eq(_bg(p._buttons[2]), p.NEUTRAL_BUTTON.lerp(Color.WHITE, 0.55))

func test_action_icons_have_nonzero_width():
	# Regressão: set_anchors_preset com keep_offsets preservava o rect 0x0 do
	# Control recém-criado, e o ícone desenhava um retângulo de lado zero --
	# invisível, sem erro nem warning.
	var p = _make()
	await wait_frames(2)
	for i in range(p._buttons.size()):
		assert_gt(p._icons[i].size.x, 0.0, "ícone %d com largura zero não desenha nada" % i)
		assert_gt(p._icons[i].size.y, 0.0, "ícone %d com altura zero não desenha nada" % i)

func test_button_color_is_in_the_stylebox_not_in_modulate():
	# modulate propaga pros filhos: com a cor da nota no modulate, o ícone e o miolo
	# seriam tingidos junto.
	var p = _make()
	assert_eq(p._buttons[0].modulate, Color.WHITE, "a cor não pode morar no modulate")
	assert_eq(_bg(p._buttons[0]), NoteMapping.color_for("Gs4"))

# --- Contraste ------------------------------------------------------------------

## Ícone e palavra são lidos contra o miolo (o aro só distingue a nota), e o nome da nota
## contra o papel do adesivo. De dia e de noite, com os três esquemas e armada.
func test_icon_and_word_are_readable_against_the_core():
	var p = _make()
	var medidas := 0
	for night in [false, true]:
		p.set_night(night)
		for esquema in SCHEMES:
			ColorSchemeSettings.set_scheme(esquema)
			for armed in [false, true]:
				p.on_armed_state_changed(armed, armed)
				for i in range(4):
					var where := "%s, noite %s, ação %d" % [esquema, night, i]
					var fundo := _core(p, i).bg_color
					var ink: Color = p._labels[i].get_theme_color("font_color")
					assert_gte(ColorDistance.contrast_ratio(ink, fundo), 7.0, "palavra: " + where)
					assert_gte(ColorDistance.contrast_ratio(p._icons[i]._tint, fundo), 7.0, "ícone: " + where)
					var box := p._stickers[i].get_theme_stylebox("panel") as StyleBoxFlat
					var name_ink: Color = p._sticker_labels[i].get_theme_color("font_color")
					assert_gte(ColorDistance.contrast_ratio(name_ink, box.bg_color), 7.0, "adesivo: " + where)
					medidas += 1
	p.on_armed_state_changed(false, false)
	assert_eq(medidas, 2 * 3 * 2 * 4)

# --- Foco -----------------------------------------------------------------------

## Todo estado em que um aro pode ser desenhado: os dois lados do interruptor de pistas,
## os 3 esquemas, armado/desarmado e os 2 fundos que o anel pode ter ao lado.
const ESTADOS_DE_PLACA := 4 * 2 * 3 * 2 * 2

## O anel de foco é o do tema (âmbar e tinta), redondo, por fora do botão: uma cor só não
## daria 3:1 contra todos os aros.
func test_focus_ring_is_visible_against_the_plate_it_marks():
	var p = _make()
	var piores: Array[String] = []
	var medidas := 0
	for pistas in [true, false]:
		ColorSchemeSettings.set_control_cues(pistas)
		for esquema in SCHEMES:
			ColorSchemeSettings.set_scheme(esquema)
			for armado in [false, true]:
				p.on_armed_state_changed(armado, armado)
				for i in range(p._buttons.size()):
					var btn: Button = p._buttons[i]
					var anel := btn.get_theme_stylebox("focus")
					assert_true(anel.has_method("ring_layers"), "%s sem o anel duplo" % p._button_notes[i])
					if not anel.has_method("ring_layers"):
						continue
					for estado in ["normal", "pressed"]:
						var fundo: Color = btn.get_theme_stylebox(estado).bg_color
						var razao := 0.0
						for layer in anel.ring_layers():
							razao = maxf(razao, ColorDistance.contrast_ratio(layer.color, fundo))
						medidas += 1
						if razao < ColorDistance.GRAPHIC_MIN:
							piores.append("%s/%s %s armado=%s %s: %.2f:1" % [
								esquema, "pistas" if pistas else "neutro",
								p._button_notes[i], str(armado), estado, razao])
	p.on_armed_state_changed(false, false)
	assert_eq(piores.size(), 0, "anel de foco abaixo de %.1f:1 em: %s" % [
		ColorDistance.GRAPHIC_MIN, ", ".join(piores)])
	# Sem esta linha a varredura aprova de graça se algum laço deixar de iterar.
	assert_eq(medidas, ESTADOS_DE_PLACA,
		"a varredura mediu %d fundos, e o aro tem %d estados de desenho" % [medidas, ESTADOS_DE_PLACA])

## O anel cresce para fora a partir da borda do botão: nunca cobre o ícone nem a palavra.
func test_focus_ring_follows_the_circle_from_outside():
	var p = _make()
	for i in range(p._buttons.size()):
		var anel: StyleBox = p._buttons[i].get_theme_stylebox("focus")
		assert_true(anel.has_method("ring_layers"), "ação %d" % i)
		assert_eq(int(anel.get("radius")), 60, "ação %d: redondo como o botão" % i)

func test_the_armed_plate_never_leaves_the_gamut():
	# A tela pinta qualquer canal acima de 1,0 como 1,0, mas a régua calcula sobre o
	# número: os dois têm que ler a mesma cor.
	var p = _make()
	var fora: Array[String] = []
	var medidas := 0
	for pistas in [true, false]:
		ColorSchemeSettings.set_control_cues(pistas)
		for esquema in SCHEMES:
			ColorSchemeSettings.set_scheme(esquema)
			p.on_armed_state_changed(true, true)
			for i in range(p._buttons.size()):
				for estado in ["normal", "pressed", "disabled"]:
					var c: Color = p._buttons[i].get_theme_stylebox(estado).bg_color
					medidas += 1
					if maxf(maxf(c.r, c.g), maxf(c.b, c.a)) > 1.0:
						fora.append("%s/%s %s %s: (%.3f, %.3f, %.3f)" % [
							esquema, "pistas" if pistas else "neutro",
							p._button_notes[i], estado, c.r, c.g, c.b])
	p.on_armed_state_changed(false, false)
	assert_eq(fora.size(), 0,
		"a tela pinta 1,0 e a régua lê outra coisa em: %s" % ", ".join(fora))
	assert_eq(medidas, 4 * 2 * 3 * 3,
		"a varredura de gamut mediu %d styleboxes, e há %d" % [medidas, 4 * 2 * 3 * 3])
