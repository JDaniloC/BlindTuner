extends GutTest
## Peças comuns dos menus: ícones desenhados, botão de linha, folha inferior e o nome de
## peça que não se parte no parêntese.

const ICONE := "res://scripts/UiIcon.gd"
const BOTAO := "res://scripts/BotaoLinha.gd"
const FOLHA := "res://scripts/FolhaInferior.gd"
const TEXTO := "res://scripts/TextoPeca.gd"
const THEME := preload("res://assets/ui/blindtuner_theme.tres")

const GLIFOS := [&"play", &"chevron", &"voltar", &"estrela", &"estrela_vazia", &"check",
	&"cadeado", &"falante", &"sair", &"recomecar", &"tela"]

var _effects_before: bool

func before_each() -> void:
	_effects_before = CueSettings.vision_effects_enabled
	CueSettings.vision_effects_enabled = false

func after_each() -> void:
	CueSettings.vision_effects_enabled = _effects_before

func _script(path: String) -> GDScript:
	assert_true(ResourceLoader.exists(path), "%s existe" % path)
	return load(path) if ResourceLoader.exists(path) else null

func _phone(height := 1280) -> SubViewport:
	var screen := SubViewport.new()
	screen.size = Vector2i(720, height)
	add_child_autofree(screen)
	return screen

func _finger(screen: Viewport, at: Vector2, down: bool) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
	event.pressed = down
	event.position = at
	event.global_position = at
	screen.push_input(event)

func _tap(screen: Viewport, at: Vector2) -> void:
	_finger(screen, at, true)
	_finger(screen, at, false)

func _action(screen: Viewport, action: StringName) -> void:
	var event := InputEventAction.new()
	event.action = action
	event.pressed = true
	screen.push_input(event)

# --- Ícones ---

func test_every_glyph_draws_itself() -> void:
	var Icone := _script(ICONE)
	if Icone == null:
		return
	var screen := _phone()
	var icons := []
	for glyph: StringName in GLIFOS:
		assert_true(glyph in Icone.GLIFOS, "%s está entre os glifos" % glyph)
		var icon: Control = Icone.new(glyph, 48.0)
		screen.add_child(icon)
		watch_signals(icon)
		icons.append(icon)
	await wait_frames(2)
	for icon: Control in icons:
		assert_signal_emitted(icon, "draw", "%s desenhou" % icon.glifo)
		assert_eq(icon.mouse_filter, Control.MOUSE_FILTER_IGNORE, "%s não pega toque" % icon.glifo)
		assert_eq(icon.size, Vector2(48, 48), "%s no quadro pedido" % icon.glifo)

func test_inside_a_button_the_icon_has_the_colour_of_the_letters() -> void:
	var Icone := _script(ICONE)
	if Icone == null:
		return
	var screen := _phone()
	var button := Button.new()
	button.theme = THEME
	button.theme_type_variation = &"BotaoPrincipal"
	button.position = Vector2(48, 100)
	button.size = Vector2(624, 120)
	screen.add_child(button)
	var icon: Control = Icone.new(&"play", 40.0)
	button.add_child(icon)
	await wait_frames(2)
	assert_eq(icon.cor_atual(), button.get_theme_color("font_color"), "em repouso, o papel")
	_finger(screen, button.get_global_rect().get_center(), true)
	await wait_frames(1)
	assert_eq(icon.cor_atual(), button.get_theme_color("font_pressed_color"), "apertado")
	_finger(screen, button.get_global_rect().get_center(), false)
	button.disabled = true
	await wait_frames(1)
	assert_eq(icon.cor_atual(), button.get_theme_color("font_disabled_color"), "desabilitado")

func test_outside_a_button_the_icon_has_its_own_colour() -> void:
	var Icone := _script(ICONE)
	if Icone == null:
		return
	var icon: Control = Icone.new(&"falante", 40.0)
	icon.cor = Color("#8e1b2c")
	add_child_autofree(icon)
	assert_eq(icon.cor_atual(), Color("#8e1b2c"))

# --- Botão de linha ---

## Um botão de linha largo, como o das telas, já desenhado.
func _row(screen: SubViewport, title: String, height: float, variation: StringName,
		icon := &"", support := "", chevron := false) -> Button:
	var Botao := _script(BOTAO)
	if Botao == null:
		return null
	var button: Button = Botao.new(title, height, variation)
	button.theme = THEME
	button.icone = icon
	button.apoio = support
	button.seta = chevron
	button.position = Vector2(48, 400)
	button.size = Vector2(624, height)
	screen.add_child(button)
	return button

func _parts(button: Button, type: String) -> Array:
	return button.find_children("*", type, true, false).filter(
		func(n: Node): return not n.is_queued_for_deletion() and (n as Control).visible)

func _icons(button: Button) -> Array:
	var Icone := _script(ICONE)
	return _parts(button, "Control").filter(func(n: Control): return n.get_script() == Icone)

func test_the_row_button_title_size_follows_the_height() -> void:
	var screen := _phone()
	var tall := _row(screen, "Continuar", 120.0, &"BotaoPrincipal")
	var short := _row(screen, "Ajustes", 96.0, &"BotaoSecundario")
	if tall == null:
		return
	await wait_frames(2)
	assert_eq(tall.get_theme_font_size("font_size"), 40)
	assert_eq(short.get_theme_font_size("font_size"), 32)
	assert_eq(tall.size, Vector2(624, 120), "a margem própria não aumenta o botão")
	assert_eq(short.size, Vector2(624, 96))
	assert_eq(tall.text, "Continuar", "o título é o texto do botão")

func test_the_row_button_lays_icon_title_and_chevron_side_by_side() -> void:
	var screen := _phone()
	var button := _row(screen, "Diário de memórias", 96.0, &"BotaoSecundario", &"sair", "", true)
	if button == null:
		return
	await wait_frames(2)
	var icons := _icons(button)
	assert_eq(icons.size(), 2, "ícone e seta")
	if icons.size() != 2:
		return
	var sb := button.get_theme_stylebox("normal")
	var icon: Control = icons[0]
	var chevron: Control = icons[1]
	assert_eq(chevron.glifo, &"chevron")
	assert_eq(icon.size, Vector2(36, 36), "ícone de 36 no botão de 96")
	assert_eq(icon.position.x, 28.0, "folga lateral de 28")
	assert_eq(sb.get_margin(SIDE_LEFT), 28.0 + 36.0 + 16.0, "o título vem depois do ícone e do vão")
	assert_eq(chevron.size, Vector2(36, 36))
	assert_eq(chevron.position.x + chevron.size.x, 624.0 - 28.0, "seta encostada à direita")
	assert_eq(button.alignment, HORIZONTAL_ALIGNMENT_LEFT)

func test_the_centred_row_button_keeps_icon_and_title_together_in_the_middle() -> void:
	var screen := _phone()
	var Botao := _script(BOTAO)
	if Botao == null:
		return
	var button: Button = Botao.new("Começar a ouvir", 120.0, &"BotaoPrincipal")
	button.theme = THEME
	button.icone = &"play"
	button.centralizado = true
	button.size = Vector2(624, 120)
	screen.add_child(button)
	await wait_frames(2)
	var icon: Control = _icons(button)[0]
	assert_eq(icon.size, Vector2(40, 40), "ícone de 40 no botão de 120")
	var words := button.get_theme_font("font").get_string_size(button.text,
		HORIZONTAL_ALIGNMENT_LEFT, -1, button.get_theme_font_size("font_size")).x
	var group_start := icon.position.x
	var group_end := group_start + icon.size.x + 16.0 + words
	assert_almost_eq((group_start + group_end) * 0.5, 312.0, 2.0, "o par fica no meio")

func test_the_support_line_sits_under_the_title_and_follows_the_state() -> void:
	var screen := _phone()
	var button := _row(screen, "Continuar", 120.0, &"BotaoPrincipal", &"play",
		"1.3 O Cancelamento")
	if button == null:
		return
	await wait_frames(2)
	var labels := _parts(button, "Label")
	assert_eq(labels.size(), 1, "uma linha de apoio")
	if labels.size() != 1:
		return
	var line: Label = labels[0]
	assert_eq(line.text, "1.3 O Cancelamento")
	assert_eq(line.mouse_filter, Control.MOUSE_FILTER_IGNORE)
	assert_eq(line.theme_type_variation, &"ApoioSobreTinta")
	assert_eq(line.get_theme_font_size("font_size"), 32)
	assert_almost_eq(line.modulate.a, 0.92, 0.001)
	assert_true(Rect2(Vector2.ZERO, button.size).encloses(line.get_rect()),
		"a linha %s cabe no botão" % line.get_rect())
	var sb := button.get_theme_stylebox("normal")
	var title_bottom := button.size.y - sb.get_margin(SIDE_BOTTOM)
	assert_almost_eq(line.position.y, title_bottom, 1.0, "logo abaixo do título")
	assert_eq(line.position.x, sb.get_margin(SIDE_LEFT), "alinhada com o título")
	assert_eq(line.get_theme_color("font_color"), button.get_theme_color("font_color"))

	var at := button.get_global_rect().get_center()
	_finger(screen, at, true)
	await wait_frames(2)
	assert_eq(line.get_theme_color("font_color"), button.get_theme_color("font_pressed_color"))
	assert_almost_eq(line.position.y, title_bottom + 4.0, 1.0, "desce junto com o título")
	_finger(screen, at, false)
	button.disabled = true
	await wait_frames(2)
	assert_eq(line.get_theme_color("font_color"), button.get_theme_color("font_disabled_color"),
		"sobre o papel apagado a linha não pode continuar em papel")

func test_without_a_support_line_there_is_no_empty_label() -> void:
	var screen := _phone()
	var button := _row(screen, "Ajustes", 96.0, &"BotaoSecundario", &"", "", true)
	if button == null:
		return
	await wait_frames(2)
	assert_eq(_parts(button, "Label"), [])

# --- Folha inferior ---

## Uma folha com um título e, no rodapé, dois botões.
func _sheet(screen: SubViewport, guard := false) -> Control:
	var Folha := _script(FOLHA)
	if Folha == null:
		return null
	var sheet: Control = Folha.new()
	sheet.guarda_toque = guard
	var title := Label.new()
	title.theme_type_variation = &"TituloFolha"
	title.text = "Sair do jogo?"
	sheet.corpo.add_child(title)
	for text in ["Ficar", "Sair"]:
		var button := Button.new()
		button.name = text
		button.text = text
		sheet.rodape.add_child(button)
	screen.add_child(sheet)
	return sheet

func _button_of(sheet: Control, text: String) -> Button:
	return sheet.rodape.get_node(text)

func test_the_sheet_sits_at_the_bottom_on_short_and_tall_screens() -> void:
	for height in [1280, 1600]:
		var screen := _phone(height)
		var sheet := _sheet(screen)
		if sheet == null:
			return
		await wait_frames(4)
		var rect: Rect2 = sheet.painel.get_global_rect()
		assert_eq(rect.end.y, float(height), "%d: encostada embaixo" % height)
		assert_eq(rect.position.x, 0.0, "%d: começa na borda" % height)
		assert_eq(rect.size.x, 720.0, "%d: 720 de largura" % height)
		assert_lt(rect.size.y, 480.0, "%d: a altura é a do conteúdo: %s" % [height, rect])
		assert_eq(sheet.painel.theme_type_variation, &"Folha")
		# 48 livres para o gesto de baixo, mais a folga de 32.
		var out := _button_of(sheet, "Sair").get_global_rect()
		assert_eq(out.end.y, height - 80.0, "%d: o último botão acima da barra de gestos" % height)
		assert_eq(out.position.x, 48.0, "%d: 48 nas laterais" % height)
		assert_eq(out.size.x, 624.0)

func test_the_sheet_grows_with_the_bottom_inset_of_the_device() -> void:
	var screen := _phone()
	var sheet := _sheet(screen)
	if sheet == null:
		return
	await wait_frames(3)
	sheet.recuos_tela = Vector2(48, 24)
	sheet.ajustar()
	await wait_frames(3)
	assert_eq(_button_of(sheet, "Sair").get_global_rect().end.y, 1280.0 - 80.0 - 24.0)

func test_on_a_computer_there_are_no_insets() -> void:
	var Folha := _script(FOLHA)
	if Folha == null:
		return
	assert_eq(Folha.recuos(Vector2(720, 1280)), Vector2.ZERO)

func test_a_real_tap_on_the_veil_does_not_reach_the_button_behind() -> void:
	var screen := _phone()
	var behind := Button.new()
	behind.text = "Continuar"
	behind.position = Vector2(48, 100)
	behind.size = Vector2(624, 120)
	screen.add_child(behind)
	watch_signals(behind)
	_tap(screen, behind.get_global_rect().get_center())
	assert_signal_emit_count(behind, "pressed", 1, "pré-condição: sem folha o toque chega")
	var sheet := _sheet(screen)
	if sheet == null:
		return
	await wait_frames(3)
	_tap(screen, behind.get_global_rect().get_center())
	assert_signal_emit_count(behind, "pressed", 1, "com a folha, o véu segura o toque")
	assert_eq(sheet.veu.mouse_filter, Control.MOUSE_FILTER_STOP)
	assert_true(sheet.is_visible_in_tree(), "tocar o véu não fecha")

func test_the_veil_is_the_void_with_the_asked_alpha() -> void:
	var Folha := _script(FOLHA)
	if Folha == null:
		return
	var sheet: Control = Folha.new(0.85, 12)
	add_child_autofree(sheet)
	assert_eq(sheet.veu.color, Color(Color("#1b1821"), 0.85))
	assert_eq(sheet.vao, 12)

func test_keyboard_focus_does_not_leave_the_sheet() -> void:
	var screen := _phone()
	var behind := Button.new()
	behind.text = "Continuar"
	behind.position = Vector2(48, 100)
	behind.size = Vector2(624, 120)
	screen.add_child(behind)
	var sheet := _sheet(screen)
	if sheet == null:
		return
	await wait_frames(3)
	_button_of(sheet, "Ficar").grab_focus()
	for action in [&"ui_down", &"ui_down", &"ui_down", &"ui_up", &"ui_up", &"ui_left", &"ui_right",
			&"ui_focus_next", &"ui_focus_next", &"ui_focus_prev"]:
		_action(screen, action)
		var focused := screen.gui_get_focus_owner()
		assert_true(focused != null and sheet.is_ancestor_of(focused),
			"%s: foco em %s" % [action, focused])
	_button_of(sheet, "Ficar").grab_focus()
	_action(screen, &"ui_down")
	assert_true(_button_of(sheet, "Sair").has_focus(), "baixo vai para o próximo")
	_action(screen, &"ui_down")
	assert_true(_button_of(sheet, "Ficar").has_focus(), "e dá a volta")
	# Sem foco nenhum (ou com o foco atrás), a primeira seta volta para a folha.
	behind.grab_focus()
	_action(screen, &"ui_down")
	assert_true(sheet.is_ancestor_of(screen.gui_get_focus_owner()))

func test_tall_content_scrolls_and_the_footer_stays_on_screen() -> void:
	var screen := _phone()
	var sheet := _sheet(screen)
	if sheet == null:
		return
	for i in 30:
		var line := Label.new()
		line.text = "Linha %d de um texto comprido" % i
		sheet.corpo.add_child(line)
	await wait_frames(4)
	var rect: Rect2 = sheet.painel.get_global_rect()
	assert_eq(rect.size.y, 1280.0 - 48.0, "no máximo a tela menos 48")
	assert_eq(rect.end.y, 1280.0)
	var bar: VScrollBar = sheet.rolagem.get_v_scroll_bar()
	assert_gt(bar.max_value, sheet.rolagem.size.y, "o corpo rola")
	var out := _button_of(sheet, "Sair").get_global_rect()
	assert_eq(out.end.y, 1200.0, "o rodapé fica onde estava")
	assert_gte(out.position.y, sheet.rolagem.get_global_rect().end.y, "fora da área que rola")
	assert_eq(sheet.rolagem.get_children(true).filter(
		func(n: Node): return n.get_script() == load("res://scripts/PadScroll.gd")).size(), 1,
		"PageDown e analógico rolam")

func test_without_transition_effects_the_sheet_is_born_in_place() -> void:
	var screen := _phone()
	var sheet := _sheet(screen)
	if sheet == null:
		return
	await wait_frames(1)
	assert_eq(sheet.painel.get_global_rect().end.y, 1280.0)

func test_with_transition_effects_the_sheet_slides_in() -> void:
	CueSettings.vision_effects_enabled = true
	var screen := _phone()
	var sheet := _sheet(screen)
	if sheet == null:
		return
	await wait_frames(2)
	assert_gt(sheet.painel.get_global_rect().end.y, 1281.0, "ainda subindo")
	await wait_seconds(0.4)
	assert_eq(sheet.painel.get_global_rect().end.y, 1280.0)

func test_the_guard_ignores_the_first_taps_and_then_accepts() -> void:
	var screen := _phone()
	var sheet := _sheet(screen, true)
	if sheet == null:
		return
	await wait_frames(2)
	var out := _button_of(sheet, "Sair")
	watch_signals(out)
	_tap(screen, out.get_global_rect().get_center())
	assert_signal_not_emitted(out, "pressed", "o toque duplo que abriu a folha não sai do jogo")
	await wait_seconds(0.5)
	_tap(screen, out.get_global_rect().get_center())
	assert_signal_emitted(out, "pressed")

func test_without_the_guard_a_tap_counts_at_once() -> void:
	var screen := _phone()
	var sheet := _sheet(screen)
	if sheet == null:
		return
	await wait_frames(2)
	var out := _button_of(sheet, "Sair")
	watch_signals(out)
	_tap(screen, out.get_global_rect().get_center())
	assert_signal_emitted(out, "pressed")

func test_swapping_the_content_for_a_question_keeps_the_sheet_still() -> void:
	var screen := _phone()
	var sheet := _sheet(screen)
	if sheet == null:
		return
	await wait_frames(3)
	var before: Rect2 = sheet.painel.get_global_rect()
	var question := VBoxContainer.new()
	var yes := Button.new()
	yes.text = "Recomeçar"
	question.add_child(yes)
	sheet.mostrar_no_lugar(question)
	await wait_frames(3)
	assert_eq(sheet.painel.get_global_rect(), before, "não encolhe nem pula")
	assert_false(_button_of(sheet, "Sair").is_visible_in_tree(), "o menu sai")
	assert_true(yes.is_visible_in_tree())
	yes.grab_focus()
	_action(screen, &"ui_down")
	assert_true(yes.has_focus(), "o foco fica na pergunta")
	sheet.voltar_ao_conteudo()
	await wait_frames(3)
	assert_true(_button_of(sheet, "Sair").is_visible_in_tree())
	assert_eq(sheet.painel.get_global_rect(), before)

# --- Chave com trilho ---

const CHAVE := "res://scripts/ChaveTrilho.gd"

## Uma chave larga, como a da Pausa, já na tela.
func _switch(screen: SubViewport, label: String, on := false) -> Button:
	var Chave := _script(CHAVE)
	if Chave == null:
		return null
	var card: Button = Chave.new(label)
	card.theme = THEME
	card.position = Vector2(48, 400)
	card.size = Vector2(624, 120)
	card.set_pressed_no_signal(on)
	screen.add_child(card)
	return card

func _track_light(card: Button) -> float:
	return (card.trilho.get_theme_stylebox("panel") as StyleBoxFlat).bg_color.get_luminance()

## A palavra, o trilho, o pino e o check de um estado.
func _assert_switch_shows(card: Button, on: bool, when: String) -> void:
	assert_eq(card.estado_lbl.text, "Ligada" if on else "Desligada", when)
	assert_eq([card.pino_ligada.visible, card.pino_desligada.visible], [on, not on], when)
	if on:
		assert_lt(_track_light(card), 0.1, "%s: ligada, o trilho é escuro" % when)
		assert_eq(card.pino_ligada.position, Vector2(59, 4), "%s: pino à direita" % when)
	else:
		assert_gt(_track_light(card), 0.7, "%s: desligada, o trilho é claro" % when)
		assert_eq(card.pino_desligada.position, Vector2(5, 4), "%s: pino à esquerda" % when)
	assert_eq(card.marca.is_visible_in_tree(), on, "%s: o check só na ligada" % when)

func test_a_real_tap_anywhere_on_the_card_flips_the_switch() -> void:
	var screen := _phone()
	var card := _switch(screen, "Voz do narrador")
	if card == null:
		return
	await wait_frames(4)
	assert_true(card.toggle_mode)
	assert_eq(card.size, Vector2(624, 120), "o cartão inteiro, de 624 por 120")
	assert_eq(card.text, "", "o nome mora num rótulo filho")
	assert_eq(card.rotulo_lbl.text, "Voz do narrador")
	assert_eq(card.trilho.size, Vector2(112, 56))
	assert_eq(card.pino_ligada.size, Vector2(48, 48))
	assert_eq(card.pino_desligada.size, Vector2(48, 48))
	for node: Control in card.find_children("*", "Control", true, false):
		assert_eq(node.mouse_filter, Control.MOUSE_FILTER_IGNORE, "%s não pega toque" % node)
	var rect := card.get_global_rect()
	watch_signals(card)
	var points := [rect.get_center(), card.rotulo_lbl.get_global_rect().get_center(),
		card.estado_lbl.get_global_rect().get_center(),
		card.trilho.get_global_rect().get_center(), rect.position + Vector2(6, 6),
		rect.end - Vector2(6, 6)]
	for i in points.size():
		var before := card.button_pressed
		_tap(screen, points[i])
		assert_eq(card.button_pressed, not before, "toque em %s" % points[i])
	assert_signal_emit_count(card, "toggled", points.size())

func test_the_word_and_the_track_follow_the_state() -> void:
	var screen := _phone()
	var card := _switch(screen, "Pistas nos controles")
	if card == null:
		return
	await wait_frames(3)
	_assert_switch_shows(card, false, "ao nascer")
	card.button_pressed = true
	await wait_frames(2)
	_assert_switch_shows(card, true, "ligada")
	# A Pausa sincroniza a chave sem sinal quando outra tela muda o ajuste.
	watch_signals(card)
	card.set_pressed_no_signal(false)
	await wait_frames(2)
	_assert_switch_shows(card, false, "sem sinal, desligada")
	card.set_pressed_no_signal(true)
	await wait_frames(2)
	_assert_switch_shows(card, true, "sem sinal, ligada")
	assert_signal_not_emitted(card, "toggled")

func test_a_switch_born_on_shows_it() -> void:
	var screen := _phone()
	var card := _switch(screen, "Voz do narrador", true)
	if card == null:
		return
	await wait_frames(3)
	_assert_switch_shows(card, true, "nasceu ligada")

func test_a_short_label_keeps_the_card_at_120_with_the_words_centred() -> void:
	var screen := _phone()
	var card := _switch(screen, "Voz do narrador")
	if card == null:
		return
	await wait_frames(4)
	assert_eq(card.size.y, 120.0)
	assert_eq(card.rotulo_lbl.get_line_count(), 1)
	assert_eq(card.rotulo_lbl.get_theme_font_size("font_size"), 32)
	assert_eq(card.estado_lbl.get_theme_font_size("font_size"), 26)
	var rect := card.get_global_rect()
	var name_rect: Rect2 = card.rotulo_lbl.get_global_rect()
	var word_rect: Rect2 = card.estado_lbl.get_global_rect()
	assert_eq(name_rect.position.x, rect.position.x + 31.0, "contorno de 3 e folga de 28")
	assert_eq(name_rect.size.x, 442.0, "largura útil do rótulo")
	assert_gte(word_rect.position.y, name_rect.end.y - 1.0, "o estado vem embaixo do nome")
	assert_almost_eq((name_rect.position.y + word_rect.end.y) * 0.5, rect.get_center().y, 1.5)
	var track: Rect2 = card.trilho.get_global_rect()
	assert_eq(track.end.x, rect.end.x - 23.0, "contorno de 3 e folga de 20")
	assert_almost_eq(track.get_center().y, rect.get_center().y, 1.0)

func test_a_long_label_wraps_in_two_lines_without_reaching_the_track() -> void:
	var screen := _phone()
	var card := _switch(screen, "Pistas nos controles durante a caminhada")
	if card == null:
		return
	await wait_frames(5)
	assert_eq(card.rotulo_lbl.get_line_count(), 2, "quebra em duas linhas")
	var rect := card.get_global_rect()
	var name_rect: Rect2 = card.rotulo_lbl.get_global_rect()
	var word_rect: Rect2 = card.estado_lbl.get_global_rect()
	assert_lte(name_rect.end.x, card.trilho.get_global_rect().position.x - 16.0 + 0.5,
		"não passa do trilho")
	assert_gt(card.size.y, 120.0, "o cartão cresce")
	assert_lt(card.size.y, 190.0, "só o que as duas linhas pedem: %s" % card.size)
	assert_true(rect.encloses(name_rect) and rect.encloses(word_rect),
		"tudo dentro do cartão: %s %s %s" % [rect, name_rect, word_rect])
	# E volta a 120 quando o nome volta a caber.
	card.rotulo = "Voz do narrador"
	await wait_frames(5)
	assert_eq(card.size.y, 120.0)

# --- Nome de peça ---

func test_only_the_spaces_inside_parentheses_become_unbreakable() -> void:
	var Texto := _script(TEXTO)
	if Texto == null:
		return
	assert_eq(Texto.sem_quebra("See, the Conquering Hero Comes (Judas Macabeu)"),
		"See, the Conquering Hero Comes (Judas Macabeu)")
	assert_eq(Texto.sem_quebra("Aria (da capo) e (fim de tudo)"),
		"Aria (da capo) e (fim de tudo)")
	assert_eq(Texto.sem_quebra("Ode à Alegria"), "Ode à Alegria")
	assert_eq(Texto.sem_quebra("Sem fechar (um dois"), "Sem fechar (um dois")

## O texto do motor tem de respeitar o espaço que não quebra, senão a regra não vale nada.
func test_a_wrapped_name_never_breaks_inside_the_parentheses() -> void:
	var Texto := _script(TEXTO)
	if Texto == null:
		return
	var name := "Minueto (um dois três quatro)"
	for width in [300, 340, 380, 420]:
		var paragraph := TextParagraph.new()
		paragraph.add_string(Texto.sem_quebra(name), THEME.get_font("font", "Label"), 32)
		paragraph.width = width
		var shown: String = Texto.sem_quebra(name)
		for i in paragraph.get_line_count():
			var span := paragraph.get_line_range(i)
			var line: String = shown.substr(span.x, span.y - span.x)
			assert_eq(line.count("("), line.count(")"),
				"em %d px a linha \"%s\" partiu o parêntese" % [width, line])
