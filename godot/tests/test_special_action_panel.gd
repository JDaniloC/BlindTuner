extends GutTest

const PanelScene := preload("res://scenes/SpecialActionPanel.tscn")
# ColorDistance é RefCounted, não autoload -- precisa de preload pra ser usado.
const ColorDistance := preload("res://scripts/ColorDistance.gd")

func _make() -> Node:
	var p = PanelScene.instantiate()
	add_child_autofree(p)
	return p

## Cor da placa do botão. Ela mora na StyleBoxFlat e NÃO no modulate: modulate
## se propaga pros filhos, e tingir o botão com a cor da nota deixava o ícone
## branco exatamente da cor do próprio fundo -- invisível.
func _bg(btn: Button) -> Color:
	return btn.get_theme_stylebox("normal").bg_color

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

func test_control_cues_on_shows_name_and_color():
	var p = _make()
	assert_eq(p._labels[0].text, NoteMapping.label_for("Gs4"))
	assert_eq(_bg(p._buttons[0]), NoteMapping.color_for("Gs4"))

func test_control_cues_off_is_neutral_and_empty():
	ColorSchemeSettings.set_control_cues(false)
	var p = _make()
	assert_eq(p._labels[0].text, "")
	assert_eq(_bg(p._buttons[0]), p.NEUTRAL_BUTTON)

func test_flipping_the_switch_repaints_without_restarting():
	# Este painel NÃO escutava o interruptor: só se repintava de carona no sinal
	# do nível de pista. Sem a conexão de control_cues_changed, virar a chave não
	# mexeria nas 4 placas até a fase reiniciar -- e nenhum outro teste pega isso.
	var p = _make()
	ColorSchemeSettings.set_control_cues(false)
	assert_eq(_bg(p._buttons[0]), p.NEUTRAL_BUTTON, "a placa tem que ficar neutra na hora")
	assert_eq(p._labels[0].text, "", "o nome tem que sumir na hora")
	ColorSchemeSettings.set_control_cues(true)
	assert_eq(_bg(p._buttons[0]), NoteMapping.color_for("Gs4"), "e voltar na hora")
	assert_eq(p._labels[0].text, NoteMapping.label_for("Gs4"))

func test_the_cue_level_no_longer_touches_the_plates():
	# O nível de PISTA não mexe nas placas: elas continuam coloridas e nomeadas até
	# no "só som" do modo livre se o interruptor estiver ligado. Quem tira nome e
	# cor é a CENA da campanha (set_level_names_allowed / set_level_cues_allowed),
	# como manda a coluna HUD de docs/story.md.
	var p = _make()
	for lvl in range(4):
		CueSettings.set_level(lvl)
		assert_eq(p._labels[0].text, NoteMapping.label_for("Gs4"),
			"nível %d: o nome da placa é material didático, não dificuldade" % lvl)
		assert_eq(_bg(p._buttons[0]), NoteMapping.color_for("Gs4"),
			"nível %d: a cor da placa é material didático, não dificuldade" % lvl)

func test_a_scene_without_names_keeps_the_color_and_centers_the_glyph_alone():
	var p = _make()
	p.set_level_names_allowed(false)
	await wait_frames(2)
	for i in range(p._buttons.size()):
		assert_false(p._labels[i].visible, "placa %d: sem a linha do nome" % i)
		assert_eq(p._labels[i].text, "")
		assert_eq(_bg(p._buttons[i]), NoteMapping.color_for(p._button_notes[i]))
		assert_almost_eq(p._icons[i].position.y + p._icons[i].size.y * 0.5, p._buttons[i].size.y * 0.5, 2.0,
			"placa %d: glifo sozinho fica no centro" % i)

const ActionIconScript := preload("res://scripts/ActionIcon.gd")

func test_each_button_has_action_icon_child():
	var p = _make()
	var expected_actions = ["interagir", "pegar", "correr", "pular"]
	for i in range(p._buttons.size()):
		var btn = p._buttons[i]
		# O ícone é NETO do botão desde que glifo e nome passaram a viver numa
		# VBox que os centra como um grupo -- busca recursiva, não só nos filhos.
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

func test_disarm_restores_plate_color_to_cue_base():
	var p = _make()
	var base = _bg(p._buttons[2])
	p.on_armed_state_changed(true, false)
	p.on_armed_state_changed(false, false)
	assert_eq(_bg(p._buttons[2]), base, "a placa volta ao base após disarm")

func test_armed_brighten_respects_the_neutral_plate():
	# Com o interruptor desligado a cor base é NEUTRAL_BUTTON; armed multiplica
	# em cima dela, e não da cor da nota.
	var p = _make()
	ColorSchemeSettings.set_control_cues(false)
	p.on_armed_state_changed(true, false)
	var expected = Color(p.NEUTRAL_BUTTON.r * p.ARMED_BRIGHTNESS,
		p.NEUTRAL_BUTTON.g * p.ARMED_BRIGHTNESS,
		p.NEUTRAL_BUTTON.b * p.ARMED_BRIGHTNESS, p.NEUTRAL_BUTTON.a)
	assert_eq(_bg(p._buttons[2]), expected)

func test_buttons_repaint_when_scheme_changes():
	var p = _make()
	var antes = _bg(p._buttons[0])
	ColorSchemeSettings.set_scheme("alto_contraste")
	var depois = _bg(p._buttons[0])
	assert_ne(antes, depois, "os botões de ação deveriam seguir o esquema ativo")
	ColorSchemeSettings.reset_to_defaults()

func test_action_icons_have_nonzero_width():
	# Regressão: set_anchors_preset com keep_offsets preservava o rect 0x0 do
	# Control recém-criado, e o ícone desenhava um retângulo de lado zero --
	# invisível, sem erro nem warning.
	var p = _make()
	await wait_frames(2)  # o GridContainer só dimensiona os botões no sort
	for i in range(p._buttons.size()):
		for child in p._buttons[i].find_children("*", "", true, false):
			if child.get_script() == ActionIconScript:
				assert_gt(child.size.x, 0.0, "ícone %d com largura zero não desenha nada" % i)
				assert_gt(child.size.y, 0.0, "ícone %d com altura zero não desenha nada" % i)

func test_button_color_is_in_the_stylebox_not_in_modulate():
	# modulate propaga pros filhos: com a cor da nota no modulate, o ícone
	# branco vira exatamente a cor do fundo do botão.
	var p = _make()
	assert_eq(p._buttons[0].modulate, Color.WHITE, "a cor não pode morar no modulate")
	assert_eq(_bg(p._buttons[0]), NoteMapping.color_for("Gs4"))

func test_icon_tint_contrasts_with_its_own_button():
	var p = _make()
	for i in range(p._buttons.size()):
		var fundo = _bg(p._buttons[i])
		for child in p._buttons[i].find_children("*", "", true, false):
			if child.get_script() == ActionIconScript:
				assert_gt(ColorDistance.contrast_ratio(fundo, child._tint), 3.0,
					"glifo do botão %d se confunde com a própria placa" % i)

## O nome saiu do Button.text para uma Label dentro da VBox que centra glifo e
## nome como um grupo. Isso simplificou o contraste: uma Label tem UM estado de
## cor, enquanto o Button ainda clareava o rótulo no hover/pressed/focus e exigia
## sobrescrever os cinco.
func _piores_contrastes(lbl: Label, fundo: Color) -> Array:
	return [ColorDistance.contrast_ratio(fundo, lbl.get_theme_color("font_color")), "font_color"]

func test_note_name_contrasts_with_its_own_plate():
	# Regressão da rodada 3: a cor da nota saiu do modulate (que tingia o rótulo
	# junto, por acidente) e foi pro bg_color da StyleBoxFlat, que pinta só o
	# FUNDO. O nome ficou no cinza claro do tema padrão do Godot -- e este painel
	# NÃO está sob blindtuner_theme.tres, é irmão do GameHUD na CanvasLayer.
	# Medido no esquema de fábrica: 1,25:1 no Si, 1,36:1 no Lá. Ilegível.
	#
	# O nome aparece sempre que o interruptor de pistas estiver ligado, que é o
	# padrão de fábrica -- ou seja, este é o caso comum, não o caso de borda.
	var p = _make()
	for esquema in ["classico", "pedagogico", "alto_contraste"]:
		ColorSchemeSettings.set_scheme(esquema)
		for i in range(p._buttons.size()):
			assert_ne(p._labels[i].text, "", "pré-condição: o botão %d exibe o nome" % i)
			var res := _piores_contrastes(p._labels[i], _bg(p._buttons[i]))
			assert_gte(res[0], 4.5,
				"%s: o nome do botão %d dá %.2f:1 contra a própria placa em %s (WCAG pede 4,5:1 pra texto)" % [
					esquema, i, res[0], res[1]])

func test_note_name_stays_legible_while_the_action_is_armed():
	# A placa armada é a MESMA cor multiplicada por 1.6 e CLAMPADA, e o corte de
	# luminância pode virar a tinta do rótulo do claro pro escuro no meio do
	# caminho. Aqui a barra é a de elemento gráfico (3:1) e não a de texto
	# (4,5:1): o pior caso medido é o azul #3949AB do Clássico clareado, que dá
	# 3,87:1, e o estado é transitório -- some assim que a ação dispara.
	#
	# Eram 3,70:1 enquanto a conta rodava sem clamp, sobre um azul de canal 1,073
	# que a tela nunca pintou. O número subiu porque passou a ser medido na cor
	# que o olho recebe, não porque alguma cor mudou de propósito.
	var p = _make()
	for esquema in ["classico", "pedagogico", "alto_contraste"]:
		ColorSchemeSettings.set_scheme(esquema)
		p.on_armed_state_changed(true, true)
		for i in [2, 3]:  # correr e pular são as únicas armáveis
			var res := _piores_contrastes(p._labels[i], _bg(p._buttons[i]))
			assert_gte(res[0], 3.0,
				"%s: o nome do botão armado %d dá %.2f:1 em %s" % [esquema, i, res[0], res[1]])
	p.on_armed_state_changed(false, false)

func test_icon_and_label_have_breathing_room_between_them():
	# O nome colava no glifo: o ícone era ancorado na faixa de cima do botão e
	# o nome era o text do Button, que o Godot centra no botão INTEIRO.
	var p = _make()
	await wait_frames(2)
	for i in range(p._buttons.size()):
		var fim_do_glifo = p._icons[i].position.y + p._icons[i].size.y
		var topo_do_nome = p._labels[i].position.y
		assert_gte(topo_do_nome - fim_do_glifo, float(p.ICON_TEXT_GAP) - 0.5,
			"botão %d: glifo e nome sem respiro entre eles" % i)

func test_icon_and_label_are_centered_as_a_group():
	var p = _make()
	await wait_frames(2)
	for i in range(p._buttons.size()):
		var topo = p._icons[i].position.y
		var base = p._labels[i].position.y + p._labels[i].size.y
		var centro_do_grupo = (topo + base) * 0.5
		var centro_do_botao = p._buttons[i].size.y * 0.5
		assert_almost_eq(centro_do_grupo, centro_do_botao, 2.0,
			"botão %d: o par glifo+nome não está centrado" % i)

func test_children_do_not_swallow_the_press():
	# Regressão em potencial: um Control filho com mouse_filter STOP come o
	# clique e o botão inteiro para de responder.
	var p = _make()
	for i in range(p._buttons.size()):
		assert_eq(p._labels[i].mouse_filter, Control.MOUSE_FILTER_IGNORE)
		assert_eq(p._icons[i].mouse_filter, Control.MOUSE_FILTER_IGNORE)
		assert_eq(p._labels[i].get_parent().mouse_filter, Control.MOUSE_FILTER_IGNORE)

## Todo estado em que uma placa pode ser desenhada: os dois lados do interruptor
## de pistas, os 3 esquemas, armado/desarmado e os 2 fundos que o anel pode ter
## embaixo. 4 placas x 2 x 3 x 2 x 2.
const ESTADOS_DE_PLACA := 4 * 2 * 3 * 2 * 2

func test_focus_ring_is_visible_against_the_plate_it_marks():
	# As 4 placas são irmãs do GameHUD na CanvasLayer e não veem
	# blindtuner_theme.tres, então o `focus` delas era o do tema padrão do Godot:
	# uma borda #CCCCCC feita pra skin escura -- 1,28:1 sobre a tecla branca do
	# piano, 1,37:1 sobre o amarelo do Mi, e nenhum teste olhava pra cá (o do tema
	# só confere Button/focus e OptionButton/focus, que nenhuma placa usa).
	#
	# Com emulate_mouse_from_touch, tocar uma placa dá foco a ela e o foco FICA:
	# não é indicador transitório de navegação por teclado, é o "você está aqui"
	# de quem acabou de tocar.
	#
	# Mede contra os dois fundos possíveis embaixo do anel -- o Godot desenha
	# `focus` POR CIMA da stylebox do estado, então numa placa focada e apertada o
	# anel cai sobre o fundo do pressed.
	var p = _make()
	var piores: Array[String] = []
	var medidas := 0
	for pistas in [true, false]:
		ColorSchemeSettings.set_control_cues(pistas)
		for esquema in ["classico", "pedagogico", "alto_contraste"]:
			ColorSchemeSettings.set_scheme(esquema)
			for armado in [false, true]:
				p.on_armed_state_changed(armado, armado)
				for i in range(p._buttons.size()):
					var btn: Button = p._buttons[i]
					var anel := btn.get_theme_stylebox("focus") as StyleBoxFlat
					assert_not_null(anel, "placa %s sem anel de foco próprio" % p._button_notes[i])
					if anel == null:
						continue
					assert_false(anel.draw_center,
						"placa %s: o anel pinta o miolo e tapa glifo e nome" % p._button_notes[i])
					assert_gte(anel.border_width_top, 2,
						"placa %s: borda de %dpx não é anel, é serrilhado" % [
							p._button_notes[i], anel.border_width_top])
					for estado in ["normal", "pressed"]:
						var fundo: Color = btn.get_theme_stylebox(estado).bg_color
						var razao := ColorDistance.contrast_ratio(anel.border_color, fundo)
						medidas += 1
						if razao < ColorDistance.GRAPHIC_MIN:
							piores.append("%s/%s %s armado=%s %s: %.2f:1" % [
								esquema, "pistas" if pistas else "neutro",
								p._button_notes[i], str(armado), estado, razao])
	p.on_armed_state_changed(false, false)
	assert_eq(piores.size(), 0, "anel de foco abaixo de %.1f:1 em: %s" % [
		ColorDistance.GRAPHIC_MIN, ", ".join(piores)])
	# Sem esta linha a varredura aprova de graça se algum laço deixar de iterar --
	# uma lista de esquemas vazia, um _buttons vazio, um `continue` mal posto.
	assert_eq(medidas, ESTADOS_DE_PLACA,
		"a varredura mediu %d fundos, e a placa tem %d estados de desenho" % [medidas, ESTADOS_DE_PLACA])

func test_focus_ring_does_not_cover_the_glyph_or_the_name():
	# O anel é a única coisa desenhada DEPOIS do glifo e do nome, e por cima
	# deles. Duas coisas o mantêm fora do caminho: o miolo transparente e a
	# espessura, que tem que caber na folga até a TINTA -- não até a caixa. O
	# ActionIcon desenha ICON_FRAC do menor lado do próprio rect (o Control ocupa a
	# largura inteira da VBox, o glifo não), e o contorno do nome é desenhado FORA
	# da caixa do texto, por isso entra na conta.
	#
	# Folga medida hoje: 26,6px até o topo do glifo e 21px até a base do nome,
	# contra um anel de 4px.
	var p = _make()
	await wait_frames(2)
	for i in range(p._buttons.size()):
		var btn: Button = p._buttons[i]
		var nota: String = p._button_notes[i]
		var anel := btn.get_theme_stylebox("focus") as StyleBoxFlat
		assert_not_null(anel, "placa %s sem anel de foco próprio" % nota)
		if anel == null:
			continue
		assert_false(anel.draw_center, "placa %s: miolo pintado tapa glifo e nome" % nota)
		var banda := float(maxi(maxi(anel.border_width_left, anel.border_width_right),
			maxi(anel.border_width_top, anel.border_width_bottom)))
		var icone: Control = p._icons[i]
		var lado: float = minf(icone.size.x, icone.size.y) * ActionIconScript.ICON_FRAC
		var gx: float = icone.position.x + (icone.size.x - lado) * 0.5
		var gy: float = icone.position.y + (icone.size.y - lado) * 0.5
		var folga_glifo: float = minf(minf(gx, btn.size.x - (gx + lado)),
			minf(gy, btn.size.y - (gy + lado)))
		assert_gt(folga_glifo, banda,
			"placa %s: anel de %.0fpx sobre um glifo que começa a %.1fpx da borda" % [nota, banda, folga_glifo])
		var lbl: Label = p._labels[i]
		var fonte: Font = lbl.get_theme_font("font")
		var tam: Vector2 = fonte.get_string_size(lbl.text, HORIZONTAL_ALIGNMENT_CENTER, -1,
			lbl.get_theme_font_size("font_size"))
		var contorno := float(lbl.get_theme_constant("outline_size"))
		var esq: float = lbl.position.x + (lbl.size.x - tam.x) * 0.5 - contorno
		var folga_nome: float = minf(minf(esq, btn.size.x - (esq + tam.x + 2.0 * contorno)),
			minf(lbl.position.y - contorno, btn.size.y - (lbl.position.y + lbl.size.y + contorno)))
		assert_gt(folga_nome, banda,
			"placa %s: anel de %.0fpx sobre um nome que começa a %.1fpx da borda" % [nota, banda, folga_nome])

func test_the_armed_plate_never_leaves_the_gamut():
	# A tela pinta qualquer canal acima de 1,0 como 1,0, mas icon_tint_for,
	# text_outline_px_for, pressed_shade_for e contrast_ratio calculam sobre o
	# número. Sem o clamp de armed_shade() o azul #3949AB do Clássico armado ia a
	# (0,358 / 0,458 / 1,073) -- a única superfície do jogo onde a régua e o pixel
	# liam cores diferentes. As 6 combinações embarcadas (3 esquemas x correr e
	# pular) estouravam o gamut, e a mais distante era o #A5EEFE do Alto Contraste,
	# lido a 37,94:1 quando o olho via 17,42:1.
	#
	# Nenhuma decisão de tinta ou de halo virava com o clamp -- é justamente por
	# isso que só um teste de gamut pega a regressão: medir contraste não pega.
	var p = _make()
	var fora: Array[String] = []
	var medidas := 0
	for pistas in [true, false]:
		ColorSchemeSettings.set_control_cues(pistas)
		for esquema in ["classico", "pedagogico", "alto_contraste"]:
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

func test_label_is_hidden_when_the_control_cues_are_off():
	# Escondida, não só vazia: uma Label vazia ainda reserva a altura da linha
	# na VBox e o glifo ficaria alto em vez de centrado sozinho.
	var p = _make()
	ColorSchemeSettings.set_control_cues(false)
	for lbl in p._labels:
		assert_false(lbl.visible)
