extends GutTest
## Peças comuns dos menus: ícones desenhados, botão de linha, folha inferior e o nome de
## peça que não se parte no parêntese.

const ICONE := "res://scripts/UiIcon.gd"
const BOTAO := "res://scripts/BotaoLinha.gd"
const FOLHA := "res://scripts/FolhaInferior.gd"
const TEXTO := "res://scripts/TextoPeca.gd"
const LISTA := "res://scripts/ListaArrastavel.gd"
const VOLTAR := "res://scripts/BotaoVoltar.gd"
const SEGMENTO := "res://scripts/Segmentado.gd"
const DESLIZANTE := "res://scripts/DeslizanteBotoes.gd"
const THEME := preload("res://assets/ui/blindtuner_theme.tres")

const GLIFOS := [&"play", &"chevron", &"voltar", &"estrela", &"estrela_vazia", &"check",
	&"cadeado", &"falante", &"sair", &"recomecar", &"tela", &"menos", &"mais"]

var _effects_before: bool
var _max_fps_before: int

func before_each() -> void:
	_max_fps_before = Engine.max_fps
	_effects_before = CueSettings.vision_effects_enabled
	CueSettings.vision_effects_enabled = false

func after_each() -> void:
	Engine.max_fps = _max_fps_before
	Input.emulate_touch_from_mouse = false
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

## O principal da faixa escura tem corpo âmbar (o das telas claras é de tinta): a linha de apoio
## dele é a de tinta, a mesma dos botões de corpo claro.
func test_the_support_line_of_the_night_principal_button_is_the_dark_one() -> void:
	var screen := _phone()
	var button := _row(screen, "Começar", 96.0, &"BotaoPrincipalNoturno", &"play", "Com o controle escolhido")
	if button == null:
		return
	await wait_frames(2)
	var labels := _parts(button, "Label")
	assert_eq(labels.size(), 1, "uma linha de apoio")
	if labels.size() == 1:
		assert_eq((labels[0] as Label).theme_type_variation, &"ApoioBotao")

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
		# 48 livres para o gesto de baixo.
		var out := _button_of(sheet, "Sair").get_global_rect()
		assert_eq(out.end.y, height - 48.0, "%d: o último botão acima da barra de gestos" % height)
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
	assert_eq(_button_of(sheet, "Sair").get_global_rect().end.y, 1280.0 - 48.0 - 24.0)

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
	assert_eq(out.end.y, 1232.0, "o rodapé fica onde estava")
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

# --- Voltar redondo ---

func test_the_round_back_button_is_a_108_circle_with_the_arrow_over_the_word() -> void:
	var screen := _phone()
	var Voltar := _script(VOLTAR)
	if Voltar == null:
		return
	var button: Button = Voltar.new()
	screen.add_child(button)
	await wait_frames(2)
	assert_eq(button.get_global_rect(), Rect2(48, 16, 108, 108))
	assert_eq(button.text, "Voltar")
	assert_eq(button.theme_type_variation, &"BotaoVoltar")
	var box := button.get_theme_stylebox("normal") as StyleBoxFlat
	assert_eq([box.corner_radius_top_left, box.border_width_left], [54, 3], "um círculo contornado")
	assert_eq(button.get_theme_font_size("font_size"), 26)
	var icons := _icons(button)
	assert_eq(icons.size(), 1)
	if icons.size() != 1:
		return
	assert_eq(icons[0].glifo, &"voltar")
	assert_eq(icons[0].get_rect(), Rect2(37, 12, 34, 34), "a seta de 34 em cima da palavra")
	assert_lte(icons[0].get_rect().end.y - 7.0, box.get_margin(SIDE_TOP),
		"o traço da seta não encosta na palavra")
	button.grab_focus()
	assert_eq(AccessibleAnnouncer._last_announced_text, "Voltar. Botão.")

## O desenho inteiro afunda 4 px no toque: a palavra (pela margem do tema) e a seta (que é filha
## e antes ficava parada). Solto, tudo volta.
func test_pressing_the_round_back_button_sinks_the_arrow_with_the_word() -> void:
	var screen := _phone()
	var Voltar := _script(VOLTAR)
	if Voltar == null:
		return
	var button: Button = Voltar.new()
	screen.add_child(button)
	await wait_frames(2)
	var icons := _icons(button)
	assert_eq(icons.size(), 1)
	if icons.size() != 1:
		return
	var seta: Control = icons[0]
	var solta_em: float = seta.position.y
	var solta := button.get_theme_stylebox("normal").get_margin(SIDE_TOP)
	_finger(screen, button.get_global_rect().get_center(), true)
	await wait_frames(3)
	assert_true(button.get_draw_mode() in [BaseButton.DRAW_PRESSED, BaseButton.DRAW_HOVER_PRESSED],
		"o toque apertou o botão")
	var apertada := button.get_theme_stylebox("pressed").get_margin(SIDE_TOP)
	assert_eq(apertada - solta, 4.0, "a palavra desce 4")
	assert_eq(seta.position.y - solta_em, 4.0, "a seta desce 4 junto")
	assert_eq(seta.position.x, 37.0, "e não anda para o lado")
	_finger(screen, button.get_global_rect().get_center(), false)
	await wait_frames(3)
	assert_eq(seta.position.y, solta_em, "solto, a seta volta")

## O Voltar fica na grade de 48 dos menus (abas, seções e papel dos cartões), e as margens do
## tema mais a linha da palavra somam o diâmetro que o botão diz: o círculo não cresce com o texto.
func test_the_round_back_button_is_on_the_48_grid_and_as_wide_as_the_theme_says() -> void:
	var screen := _phone()
	var Voltar := _script(VOLTAR)
	if Voltar == null:
		return
	assert_eq(Voltar.CANTO, Vector2(48, 16), "na grade de 48, no topo")
	assert_eq(Voltar.LADO, 108.0)
	var button: Button = Voltar.new()
	screen.add_child(button)
	await wait_frames(2)
	assert_eq(button.size, Vector2(Voltar.LADO, Voltar.LADO), "nem o texto o faz crescer")
	assert_gte(button.size.x, 96.0, "o alvo de toque é o disco todo")
	var box := button.get_theme_stylebox("normal") as StyleBoxFlat
	var linha := button.get_theme_font("font").get_height(button.get_theme_font_size("font_size"))
	assert_eq(box.get_margin(SIDE_TOP) + box.get_margin(SIDE_BOTTOM) + linha, Voltar.LADO)
	assert_eq(float(box.corner_radius_top_left), Voltar.LADO / 2.0, "o raio é metade do lado")

## A folga de 14 px é medida pelos contornos das letras, sem desconto nenhum: sem a grade de pixel
## nem o hinting da fonte eles medem um pouco a menos que a régua de pixel da tela real, então o
## piso daqui é o mais duro dos dois. Quem passa aqui passa lá.
const FOLGA_DA_TINTA := 14.0
## O traço da seta "voltar" do UiIcon, na grade de 48 dele, e a largura do traço.
const TRACO_DA_SETA := [Vector2(30, 9), Vector2(15, 24), Vector2(30, 39)]
const LARGURA_DO_TRACO := 5.0
const GRADE_DO_ICONE := 48.0

## Quanto a tinta mais perto da borda está dela, num disco de `lado` px: o contorno de cada letra
## de `texto` (a linha começa a `topo_da_linha` do topo e fica centrada) e o traço da seta, que
## ocupa a caixa `seta`. É a distância do ponto de tinta à borda do círculo, a menor de todas.
func _folga_da_tinta(lado: float, topo_da_linha: float, fonte: Font, tamanho: int, texto: String,
		seta: Rect2) -> float:
	var centro := Vector2(lado, lado) / 2.0
	var linha := TextLine.new()
	linha.add_string(texto, fonte, tamanho)
	var esquerda := (lado - linha.get_line_width()) / 2.0
	var base := topo_da_linha + linha.get_line_ascent()
	var servidor := TextServerManager.get_primary_interface()
	var pior := INF
	var caneta := 0.0
	for glifo: Dictionary in servidor.shaped_text_get_glyphs(linha.get_rid()):
		var contorno: PackedVector3Array = servidor.font_get_glyph_contours(
			glifo.font_rid, glifo.font_size, glifo.index).get("points", PackedVector3Array())
		for p in contorno:
			var ponto := Vector2(esquerda + caneta + glifo.offset.x + p.x, base + glifo.offset.y + p.y)
			pior = minf(pior, lado / 2.0 - ponto.distance_to(centro))
		caneta += glifo.advance * glifo.get("repeat", 1)
	var escala := seta.size.x / GRADE_DO_ICONE
	# Uma ponta de traço quadrada avança meia largura vezes raiz de 2 além do vértice.
	var alcance := LARGURA_DO_TRACO / 2.0 * escala * sqrt(2.0)
	for vertice: Vector2 in TRACO_DA_SETA:
		var ponto := seta.position + vertice * escala
		pior = minf(pior, lado / 2.0 - ponto.distance_to(centro) - alcance)
	return pior

## O pedido do dono: "o texto tá muito próximo das bordas". Nenhum traço de tinta (cada letra, a
## seta) chega a menos de 14 px da borda curva do disco, solto ou apertado. Com os retângulos reais
## (margens do tema, caixa da seta) e a fonte real: quem aumentar a letra ou encolher o disco reprova.
func test_the_ink_of_the_round_back_button_keeps_14_px_from_its_edge() -> void:
	var screen := _phone()
	var Voltar := _script(VOLTAR)
	if Voltar == null:
		return
	var button: Button = Voltar.new()
	screen.add_child(button)
	await wait_frames(2)
	var icons := _icons(button)
	assert_eq(icons.size(), 1)
	if icons.size() != 1:
		return
	var seta: Control = icons[0]
	var fonte := button.get_theme_font("font")
	var tamanho := button.get_theme_font_size("font_size")
	assert_gte(tamanho, 26, "a letra não encolhe para dar folga")
	var lado: float = Voltar.LADO
	for estado in ["solto", "apertado"]:
		if estado == "apertado":
			_finger(screen, button.get_global_rect().get_center(), true)
			await wait_frames(3)
		var caixa := button.get_theme_stylebox("pressed" if estado == "apertado" else "normal")
		# O Button centra a linha dentro das margens do estilo.
		var topo := caixa.get_margin(SIDE_TOP) + (lado - caixa.get_minimum_size().y - fonte.get_height(tamanho)) / 2.0
		var folga := _folga_da_tinta(lado, topo, fonte, tamanho, button.text, seta.get_rect())
		assert_gte(folga, FOLGA_DA_TINTA, "%s: a tinta chega a %.1f px da borda" % [estado, folga])
	_finger(screen, button.get_global_rect().get_center(), false)

## A régua pega o defeito que ela existe para pegar: uma letra maior ou um disco menor com a
## mesma disposição já passam a menos de 14 px.
func test_the_ink_ruler_fails_for_a_bigger_font_or_a_smaller_disc() -> void:
	var fonte: Font = THEME.get_font("font", "BotaoVoltar")
	var seta_108 := Rect2(37, 12, 34, 34)
	var certo := _folga_da_tinta(108.0, 40.0, fonte, 26, "Voltar", seta_108)
	assert_gte(certo, FOLGA_DA_TINTA, "o desenho de hoje passa: %.1f" % certo)
	var letra_maior := _folga_da_tinta(108.0, 40.0, fonte, 30, "Voltar", seta_108)
	assert_lt(letra_maior, FOLGA_DA_TINTA, "letra de 30: %.1f" % letra_maior)
	var disco_menor := _folga_da_tinta(104.0, 36.0, fonte, 26, "Voltar", Rect2(35, 8, 34, 34))
	assert_lt(disco_menor, FOLGA_DA_TINTA, "disco de 104: %.1f" % disco_menor)
	var palavra_baixa := _folga_da_tinta(108.0, 48.0, fonte, 26, "Voltar", seta_108)
	assert_lt(palavra_baixa, FOLGA_DA_TINTA, "palavra 8 px abaixo: %.1f" % palavra_baixa)
	var antes_apertado := _folga_da_tinta(108.0, 48.0, fonte, 26, "Voltar", Rect2(37, 20, 34, 34))
	assert_lt(antes_apertado, FOLGA_DA_TINTA, "a palavra a 44 de antes, apertada: %.1f" % antes_apertado)

# --- Segmentado ---

func _segments(screen: SubViewport, items: Array, columns := 0, width := 600.0,
		gap := 8) -> Control:
	var Segmentado := _script(SEGMENTO)
	if Segmentado == null:
		return null
	var group: Control = Segmentado.new(items, columns, &"Segmento", gap)
	group.theme = THEME
	group.position = Vector2(48, 400)
	group.size.x = width
	screen.add_child(group)
	return group

func _on_buttons(group: Control) -> Array:
	return group.botoes.map(func(b: Button): return b.button_pressed)

func test_a_segmented_control_keeps_one_on_and_answers_a_real_tap() -> void:
	var screen := _phone()
	var group := _segments(screen, ["Roda", "Piano", "Braço"])
	if group == null:
		return
	await wait_frames(3)
	assert_eq(group.botoes.map(func(b: Button): return b.text), ["Roda", "Piano", "Braço"])
	for button: Button in group.botoes:
		assert_gte(button.size.y, 96.0, button.text)
		assert_gte(button.size.x, 96.0, button.text)
		assert_eq(button.theme_type_variation, &"Segmento")
		assert_eq(button.get_theme_font_size("font_size"), 32)
	assert_eq(_on_buttons(group), [true, false, false], "nasce no primeiro")
	watch_signals(group)
	_tap(screen, group.botoes[1].get_global_rect().get_center())
	assert_eq(_on_buttons(group), [false, true, false])
	assert_eq(group.selecionado, 1)
	assert_signal_emitted_with_parameters(group, "escolhido", [1])
	_tap(screen, group.botoes[1].get_global_rect().get_center())
	assert_eq(_on_buttons(group), [false, true, false], "tocar no ativo não o desliga")
	assert_signal_emit_count(group, "escolhido", 1)
	group.selecionar(2)
	assert_eq(_on_buttons(group), [false, false, true])
	assert_eq(group.selecionado, 2)
	assert_signal_emit_count(group, "escolhido", 1, "marcar por código não é escolha de quem joga")

func test_a_segmented_control_can_be_a_grid_of_two_by_two() -> void:
	var screen := _phone()
	var group := _segments(screen, ["Clássico", "Pedagógico", "Alto Contraste", "Personalizado"],
		2, 624.0, 16)
	if group == null:
		return
	await wait_frames(3)
	var rects: Array = group.botoes.map(func(b: Button): return b.get_global_rect())
	assert_eq(rects, [Rect2(48, 400, 304, 96), Rect2(368, 400, 304, 96),
		Rect2(48, 512, 304, 96), Rect2(368, 512, 304, 96)])

# --- Deslizante com menos e mais ---

func _slider(screen: SubViewport, value: float) -> Control:
	var Deslizante := _script(DESLIZANTE)
	if Deslizante == null:
		return null
	var control: Control = Deslizante.new("Volume geral")
	control.theme = THEME
	control.position = Vector2(48, 400)
	control.size.x = 568.0
	control.deslizante.value = value
	screen.add_child(control)
	return control

func test_the_slider_has_minus_and_plus_and_writes_the_value() -> void:
	var screen := _phone()
	var control := _slider(screen, 0.8)
	if control == null:
		return
	await wait_frames(3)
	var slider: HSlider = control.deslizante
	assert_eq(control.menos.size, Vector2(96, 96))
	assert_eq(control.mais.size, Vector2(96, 96))
	assert_eq(slider.size.y, 96.0)
	assert_eq([slider.min_value, slider.max_value, slider.step], [0.0, 1.0, 0.05])
	assert_eq(control.valor_lbl.text, "80%")
	assert_eq(control.rotulo_lbl.text, "Volume geral")
	for pair: Array in [[control.menos, &"menos"], [control.mais, &"mais"]]:
		assert_eq(pair[0].text, "", "o sinal é desenhado, não é letra de fonte")
		assert_eq(_icons(pair[0]).map(func(i): return i.glifo), [pair[1]])
	assert_eq(control.menos.accessibility_name, "Diminuir Volume geral")
	assert_eq(control.mais.accessibility_name, "Aumentar Volume geral")
	watch_signals(slider)
	_tap(screen, control.mais.get_global_rect().get_center())
	assert_almost_eq(slider.value, 0.9, 0.001, "o botão anda 10%")
	assert_eq(control.valor_lbl.text, "90%")
	assert_signal_emitted(slider, "value_changed")
	assert_eq(AccessibleAnnouncer._last_announced_text, "Volume geral: 90%")
	for i in 3:
		_tap(screen, control.mais.get_global_rect().get_center())
	assert_eq(slider.value, 1.0, "não passa de 100%")
	assert_eq(control.valor_lbl.text, "100%")
	for i in 12:
		_tap(screen, control.menos.get_global_rect().get_center())
	assert_eq(slider.value, 0.0, "não passa de 0%")
	assert_eq(control.valor_lbl.text, "0%")
	slider.value = 0.55
	assert_eq(control.valor_lbl.text, "55%", "o arrasto anda de 5 em 5")

# --- Lista arrastável ---

## Uma lista de 600 de altura com botões e uma chave, mais compridos que ela.
func _list(screen: SubViewport, buttons := 8) -> ScrollContainer:
	var Lista := _script(LISTA)
	if Lista == null:
		return null
	var list: ScrollContainer = Lista.new()
	list.theme = THEME
	list.position = Vector2(40, 100)
	list.size = Vector2(664, 600)
	var switch: Button = load(CHAVE).new("Voz do narrador")
	list.conteudo.add_child(switch)
	screen.add_child(list)
	# Depois de entrar na tela: o que chega mais tarde também se deixa arrastar.
	for i in buttons:
		var button := Button.new()
		button.name = "Botao%d" % i
		button.text = "Botão %d" % i
		button.custom_minimum_size = Vector2(0, 120)
		list.conteudo.add_child(button)
	return list

func _drag(screen: Viewport, from: Vector2, to: Vector2) -> void:
	_finger(screen, from, true)
	for i in range(1, 9):
		var motion := InputEventMouseMotion.new()
		motion.button_mask = MOUSE_BUTTON_MASK_LEFT
		motion.position = from.lerp(to, i / 8.0)
		motion.global_position = motion.position
		motion.relative = (to - from) / 8.0
		screen.push_input(motion)
	_finger(screen, to, false)

func test_the_list_keeps_624_of_content_with_room_for_the_focus_ring() -> void:
	var screen := _phone()
	var list := _list(screen)
	if list == null:
		return
	await wait_frames(3)
	var content: Rect2 = list.conteudo.get_global_rect()
	assert_eq([content.position.x, content.size.x], [48.0, 624.0])
	assert_eq(content.position.y, 108.0, "o anel do primeiro item não é cortado")
	var bar := list.get_v_scroll_bar()
	assert_true(bar.visible, "há o que rolar")
	assert_eq([bar.get_global_rect().position.x, bar.size.x], [692.0, 12.0])
	assert_true(list.follow_focus)
	assert_eq(list.scroll_deadzone, 24)
	assert_eq(list.horizontal_scroll_mode, ScrollContainer.SCROLL_MODE_DISABLED)
	for node: Button in list.conteudo.find_children("*", "Button", true, false):
		assert_eq(node.mouse_filter, Control.MOUSE_FILTER_PASS, "%s deixa o arrasto passar" % node)

func test_dragging_over_a_button_or_a_switch_scrolls_and_does_nothing() -> void:
	Input.emulate_touch_from_mouse = true
	var screen := _phone()
	var list := _list(screen)
	if list == null:
		return
	await wait_frames(3)
	var switch: Button = list.conteudo.get_child(0)
	var button: Button = list.conteudo.get_child(2)
	watch_signals(switch)
	watch_signals(button)
	for target: Button in [switch, button]:
		list.scroll_vertical = 0
		await wait_frames(2)
		var from := target.get_global_rect().get_center()
		_drag(screen, from, from + Vector2(0, -200))
		assert_gt(list.scroll_vertical, 100, "arrastar sobre %s rola" % target)
	assert_signal_not_emitted(button, "pressed")
	assert_signal_not_emitted(switch, "toggled")
	assert_false(switch.button_pressed)

func test_a_tap_on_the_list_without_dragging_acts() -> void:
	Input.emulate_touch_from_mouse = true
	var screen := _phone()
	var list := _list(screen)
	if list == null:
		return
	await wait_frames(3)
	var switch: Button = list.conteudo.get_child(0)
	var button: Button = list.conteudo.get_child(2)
	watch_signals(button)
	_tap(screen, button.get_global_rect().get_center())
	assert_signal_emit_count(button, "pressed", 1)
	_tap(screen, switch.get_global_rect().get_center())
	assert_true(switch.button_pressed)

func test_the_tap_that_only_stops_the_gliding_list_does_nothing() -> void:
	# Sem tela os quadros saem em menos de 1 ms e o embalo acaba antes de se olhar.
	Engine.max_fps = 60
	Input.emulate_touch_from_mouse = true
	var screen := _phone()
	var list := _list(screen, 60)
	if list == null:
		return
	await wait_frames(3)
	var at := list.get_global_rect().get_center()
	await get_tree().process_frame
	_finger(screen, at, true)
	for i in 4:
		at.y -= 40
		var motion := InputEventMouseMotion.new()
		motion.button_mask = MOUSE_BUTTON_MASK_LEFT
		motion.position = at
		motion.global_position = at
		motion.relative = Vector2(0, -40)
		screen.push_input(motion)
		await get_tree().process_frame
	_finger(screen, at, false)
	var released := list.scroll_vertical
	for i in 4:
		await get_tree().process_frame
	assert_gt(list.scroll_vertical, released, "a lista segue no embalo")
	var view := list.get_global_rect()
	var seen: Array = list.conteudo.get_children().filter(
		func(b: Control): return b is Button and view.encloses(b.get_global_rect()))
	var button: Button = seen[1]
	watch_signals(button)
	watch_signals(list.conteudo.get_child(0))
	_tap(screen, button.get_global_rect().get_center())
	assert_signal_not_emitted(button, "pressed", "o toque só para a lista")
	var stopped := list.scroll_vertical
	for i in 4:
		await get_tree().process_frame
	assert_eq(list.scroll_vertical, stopped, "a lista parou")
	_tap(screen, button.get_global_rect().get_center())
	assert_signal_emit_count(button, "pressed", 1, "parada, o toque aciona")

func test_keyboard_focus_brings_the_whole_item_of_the_list_into_view() -> void:
	var screen := _phone()
	var list := _list(screen, 0)
	if list == null:
		return
	# Itens com o botão em cima e texto embaixo dele.
	for i in 6:
		var item := VBoxContainer.new()
		var button := Button.new()
		button.text = "Item %d" % i
		button.custom_minimum_size = Vector2(0, 96)
		item.add_child(button)
		var below := Control.new()
		below.custom_minimum_size = Vector2(0, 160)
		item.add_child(below)
		list.conteudo.add_child(item)
	await wait_frames(3)
	list.conteudo.get_child(0).grab_focus()
	for i in range(1, 7):
		_action(screen, &"ui_down")
		await wait_frames(2)
		var item: Control = list.conteudo.get_child(i)
		assert_true(item.get_child(0).has_focus(), "baixo vai ao item %d" % i)
		assert_true(list.get_global_rect().encloses(item.get_global_rect().grow(8.0)),
			"item %d inteiro, com o anel: %s em %s" % [i, item.get_global_rect(),
				list.get_global_rect()])

func test_focusing_without_scrolling_leaves_the_list_at_the_top() -> void:
	var screen := _phone()
	var list := _list(screen)
	if list == null:
		return
	await wait_frames(3)
	var last: Button = list.conteudo.get_child(list.conteudo.get_child_count() - 1)
	list.focar_sem_rolar(last)
	await wait_frames(2)
	assert_true(last.has_focus())
	assert_eq(list.scroll_vertical, 0)
	assert_true(list.follow_focus, "volta a acompanhar o foco")
