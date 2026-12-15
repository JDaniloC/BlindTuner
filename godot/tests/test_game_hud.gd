extends GutTest
## O que sobra no GameHUD: a Pausa redonda, a faixa de escolhas da Prática Livre e o painel
## de resultado. O que se lê durante a vez mora na pílula (test_note_panel.gd).

const HudScene := preload("res://scenes/GameHUD.tscn")
const BotaoLinha := preload("res://scripts/BotaoLinha.gd")
const Modes := preload("res://scripts/InputModeSettings.gd")
const SettingsScript := preload("res://scripts/SettingsScreen.gd")
const ColorDistance := preload("res://scripts/ColorDistance.gd")

## A faixa da Prática: duas linhas de 96 com 8 de vão.
const BAND := Rect2(16, 136, 688, 200)

var _mode_before := 0

func before_each():
	_mode_before = InputModeSettings.mode
	InputModeSettings.set_mode(Modes.Mode.JOYSTICK)

func after_each():
	InputModeSettings.set_mode(_mode_before)

func _hud() -> Node:
	var h = HudScene.instantiate()
	add_child_autofree(h)
	return h

## Tela de projeto: a janela raiz em headless não tem esse tamanho.
func _phone() -> SubViewport:
	var screen := SubViewport.new()
	screen.size = Vector2i(720, 1280)
	add_child_autofree(screen)
	return screen

func _tap(viewport: Viewport, at: Vector2) -> void:
	for pressed in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.position = at
		event.global_position = at
		event.pressed = pressed
		viewport.push_input(event)

## A HUD numa tela de projeto, com a faixa no lugar e o layout já resolvido.
func _laid_out() -> Node:
	var screen := _phone()
	var h = HudScene.instantiate()
	screen.add_child(h)
	h.place(Rect2(16, 16, 96, 96), BAND)
	await wait_frames(2)
	return h

func _texts(h: Node, kind: String) -> Array:
	var out: Array = []
	for node in h.find_children("*", kind, true, false):
		if node.is_visible_in_tree() and node.text != "":
			out.append(node.text)
	return out

func test_preset_dropdown_filled_from_presets():
	var h = _hud()
	assert_eq(h._preset_opt.item_count, SequencePresets.ALL.size())

func test_cue_dropdown_has_four_levels():
	var h = _hud()
	assert_eq(h._cue_opt.item_count, 4)

## Começar manda o controle que está na tela: o jeito de trocá-lo é o segmento, não o Começar.
func test_start_sends_the_control_on_screen():
	var h = _hud()
	watch_signals(h)
	h._preset_opt.select(1)   # "medio"
	h._cue_opt.select(2)      # nível 2
	h._mode_seg.botoes[1].button_pressed = true  # Piano
	h._on_start_pressed()
	assert_signal_emitted_with_parameters(h, "start_requested", ["medio", 2, 1])

func test_show_stats_reveals_panel_and_text():
	var h = _hud()
	h.show_stats({ "first_try_hits": 4, "total_trips": 2, "elapsed_sec": 12.5 })
	assert_true(h._stats_panel.visible)
	assert_string_contains(h._stats_label.text, "4")
	assert_string_contains(h._stats_label.text, "2")
	assert_string_contains(h._stats_label.text, "12.5")

func test_restart_button_emits():
	var h = _hud()
	watch_signals(h)
	h._on_restart_pressed()
	assert_signal_emitted(h, "restart_requested")

func test_start_button_default_selection_emits_first_preset():
	var h = _hud()
	watch_signals(h)
	h._on_start_pressed()  # sem select() — usa defaults (índice 0 auto-selecionado)
	assert_signal_emitted_with_parameters(h, "start_requested",
		[SequencePresets.ALL[0].id, 0, 0])

func test_hide_stats_conceals_panel():
	var h = _hud()
	h.show_stats({ "first_try_hits": 1, "total_trips": 0, "elapsed_sec": 1.0 })
	h.hide_stats()
	assert_false(h._stats_panel.visible)

## Um botão por valor de InputModeSettings.Mode: o índice do segmento é emitido cru como
## input_mode. Sobrar botão aqui mandaria um modo inexistente para o Playground.
func test_the_control_choice_is_three_big_segments():
	var h = await _laid_out()
	assert_eq(h._mode_seg.botoes.size(), 3)
	var names: Array = []
	for b: Button in h._mode_seg.botoes:
		names.append(b.text)
		var size := b.get_global_rect().size
		assert_gte(size.x, 96.0, b.text)
		assert_gte(size.y, 96.0, b.text)
		assert_gte(b.get_theme_font_size("font_size"), 26, b.text)
	assert_eq(names, ["Roda", "Piano", "Braço"])
	assert_eq(names, Modes.NAMES, "o mesmo vocabulário dos Ajustes")
	# Na faixa escura o ligado é o papel claro (Aba): o de tinta dos Ajustes sumiria no fundo.
	for b: Button in h._mode_seg.botoes:
		assert_eq(b.theme_type_variation, &"Aba", b.text)
		assert_ne(b.get_theme_stylebox("pressed").bg_color, b.get_theme_stylebox("normal").bg_color,
			"o ligado se distingue do desligado: " + b.text)
		assert_eq(b.get_theme_stylebox("pressed").bg_color, Color("#f5efe4"), "ligado é papel: " + b.text)
	assert_null(h.get("_mode_opt"), "o seletor de lista saiu")

## O que o segmento marca ao abrir é o controle guardado, não o primeiro.
func test_the_strip_opens_on_the_saved_control():
	for mode in [Modes.Mode.PIANO, Modes.Mode.PITCH_SCROLL, Modes.Mode.JOYSTICK]:
		InputModeSettings.set_mode(mode)
		var h = _hud()
		assert_eq(h._mode_seg.selecionado, mode)
		for i in 3:
			assert_eq(h._mode_seg.botoes[i].button_pressed, i == mode, "modo %d, botão %d" % [mode, i])

## Tocar num segmento avisa o jogo na hora: não começa nada.
func test_choosing_a_control_tells_the_game_at_once():
	var h = _hud()
	watch_signals(h)
	h._mode_seg.botoes[2].button_pressed = true
	assert_signal_emit_count(h, "control_chosen", 1)
	assert_signal_emitted_with_parameters(h, "control_chosen", [2])
	assert_signal_not_emitted(h, "start_requested")
	h._mode_seg.botoes[2].button_pressed = true  # o que já está marcado não diz nada
	assert_signal_emit_count(h, "control_chosen", 1)

## Quem muda o controle fora da faixa (os Ajustes) a acompanha, sem laço de volta.
func test_the_strip_follows_the_mode_changed_elsewhere():
	var h = _hud()
	watch_signals(h)
	InputModeSettings.set_mode(Modes.Mode.PIANO)
	assert_eq(h._mode_seg.selecionado, 1)
	assert_true(h._mode_seg.botoes[1].button_pressed)
	InputModeSettings.set_mode(Modes.Mode.JOYSTICK)
	assert_eq(h._mode_seg.selecionado, 0)
	assert_signal_not_emitted(h, "control_chosen")

func test_the_control_change_is_spoken():
	var h = _hud()
	AccessibleAnnouncer._last_announced_text = ""
	h._mode_seg.botoes[1].button_pressed = true
	var said: String = AccessibleAnnouncer._last_announced_text
	assert_string_contains(said, Modes.SPOKEN[1])
	assert_string_contains(said, "2 de 3")
	assert_string_contains(said, "selecionado")
	# Foco de teclado: o nome falado e a posição; e o Começar diz o que faz.
	h._mode_seg.botoes[0].grab_focus()
	assert_eq(AccessibleAnnouncer._last_announced_text, "Roda de oito direções, 1 de 3.")
	h._start_btn.grab_focus()
	assert_eq(AccessibleAnnouncer._last_announced_text, "Começar a sequência. Botão.")

# --- A barra antiga acabou ------------------------------------------------------

## Na campanha só fica a Pausa: título, fase, contagem, Cores e Pistas saíram da barra
## (a pílula mostra os três primeiros; os dois últimos já estão na Pausa).
func test_the_campaign_has_no_bar():
	var h = _hud()
	h.set_campaign_mode()
	assert_false(h._top_panel.is_visible_in_tree())
	assert_eq(_texts(h, "Button"), ["Pausa"])
	assert_eq(_texts(h, "Label"), [])

func test_free_practice_keeps_only_the_choices():
	var h = _hud()
	h.set_sandbox_mode()
	assert_true(h._top_panel.is_visible_in_tree())
	var na_faixa: Array = h._top_panel.find_children("*", "Button", true, false)
	assert_eq(na_faixa, [h._preset_opt, h._cue_opt] + h._mode_seg.botoes + [h._start_btn])
	assert_eq(h._top_panel.find_children("*", "Label", true, false), [])
	for text: String in _texts(h, "Button"):
		assert_false(text in ["Cores", "Pistas nos controles"], text)

## A faixa é a banda de 688x200 sem cartão por trás: duas linhas, cada peça com o seu contorno.
func test_the_practice_choices_fit_their_band():
	var h = await _laid_out()
	assert_eq(h._top_panel.get_global_rect(), BAND)
	assert_true(h._top_panel is VBoxContainer)
	for row: HBoxContainer in [h._row1, h._row2]:
		assert_lte(row.get_combined_minimum_size().x, row.size.x, "a linha cabe em 688")
		assert_eq(row.size.y, 96.0)
	assert_eq(h._row1.get_global_rect(), Rect2(16, 136, 688, 96))
	assert_eq(h._row2.get_global_rect(), Rect2(16, 240, 688, 96), "vão de 8 entre as linhas")

## Cada peça da faixa é alvo de 96 com letra de pelo menos 26, nas duas linhas.
func test_every_piece_of_the_strip_is_a_96_target_with_26_px_text():
	var h = await _laid_out()
	h.set_sandbox_mode()
	assert_eq(h._row1.get_children(), [h._preset_opt, h._cue_opt])
	assert_eq(h._row2.get_children(), [h._mode_seg, h._start_btn])
	var pieces: Array = [h._preset_opt, h._cue_opt] + h._mode_seg.botoes + [h._start_btn]
	for i in pieces.size():
		var b: Button = pieces[i]
		var r := b.get_global_rect()
		assert_gte(r.size.x, 96.0, b.text)
		assert_gte(r.size.y, 96.0, b.text)
		assert_gte(b.get_theme_font_size("font_size"), 26, b.text)
		assert_false(b.theme_type_variation in [&"OpcaoPartida", &"BotaoPartida"], b.text)
		for j in range(i + 1, pieces.size()):
			assert_false(r.intersects(pieces[j].get_global_rect()), "%s cruza %s" % [b.text, pieces[j].text])
	assert_eq(h._preset_opt.size.x + 16.0 + h._cue_opt.size.x, 688.0, "Caminho e Pista dividem a linha 1")
	assert_gt(h._cue_opt.size.x, h._preset_opt.size.x, "a Pista é a maior")
	assert_eq(h._mode_seg.size.x + 16.0 + h._start_btn.size.x, 688.0, "o controle e o Começar, a linha 2")

func test_start_is_the_play_line_button_of_96():
	var h = await _laid_out()
	assert_true(h._start_btn is BotaoLinha)
	assert_eq(h._start_btn.text, "Começar")
	assert_eq(h._start_btn.icone, &"play")
	assert_eq(h._start_btn.theme_type_variation, &"BotaoPrincipalNoturno")
	assert_null(h._start_btn.icon, "o ícone é o glifo desenhado, não o PNG de 17x16")
	assert_eq(h._start_btn.size.y, 96.0)
	assert_gte(h._start_btn.size.x, 200.0)
	assert_false(h.get_script().get_script_constant_map().has("PLAY_ICON"))

## Os fundos que o jogo pinta atrás da faixa: a faixa não tem cartão, então o que está sob o
## Começar é a cor de fundo do mapa em que a Prática joga (e o preto do apagão). Todos os mapas,
## porque a Prática pode jogar em qualquer um.
func _strip_backdrops() -> Array[Color]:
	var out: Array[Color] = [Color.BLACK, AmbientAtmosphere2D._backdrop_color_for("")]
	for map in MapPresets.ALL:
		var color: Color = AmbientAtmosphere2D._backdrop_color_for(map.id)
		if not color in out:
			out.append(color)
	return out

## A ação principal da tela precisa ter forma na faixa escura. O corpo dela é de tinta, quase a
## cor do fundo, então quem desenha o limite do botão é o contorno: WCAG 1.4.11 pede 3:1 contra o
## que está em volta. Com o contorno de tinta o Começar era só um triângulo e uma palavra, e os
## segmentos desligados (escuro com contorno claro) pareciam mais botões do que ele.
func test_start_has_an_outline_the_dark_strip_does_not_swallow():
	var h = _hud()
	var fundos := _strip_backdrops()
	assert_gte(fundos.size(), 4, "os fundos de mapa diferentes, mais o preto: a medida não é vácua")
	for estado in ["normal", "hover", "pressed", "hover_pressed", "disabled"]:
		var box := h._start_btn.get_theme_stylebox(estado) as StyleBoxFlat
		assert_not_null(box, estado)
		if box == null:
			continue
		assert_gte(box.border_width_left, 3, "%s: contorno de pelo menos 3 px" % estado)
		for fundo in fundos:
			var razao := ColorDistance.contrast_ratio(box.border_color, fundo)
			assert_gte(razao, 3.0, "%s: contorno #%s sobre o fundo #%s a %.2f:1" % [
				estado, box.border_color.to_html(false), fundo.to_html(false), razao])

## Ganhar contorno não custa o alvo nem a leitura: continua com 96 de lado ou mais, letra de
## pelo menos 26 e texto alto contra o corpo, em repouso e apertado.
func test_start_keeps_its_96_target_and_26_px_text_with_the_outline():
	var h = await _laid_out()
	var b: Button = h._start_btn
	var r := b.get_global_rect()
	assert_gte(r.size.x, 96.0, "largura do alvo")
	assert_gte(r.size.y, 96.0, "altura do alvo")
	assert_gte(b.get_theme_font_size("font_size"), 26)
	for par in [["normal", "font_color"], ["hover", "font_hover_color"],
			["pressed", "font_pressed_color"], ["hover_pressed", "font_hover_pressed_color"]]:
		var corpo := (b.get_theme_stylebox(par[0]) as StyleBoxFlat).bg_color
		var razao := ColorDistance.contrast_ratio(b.get_theme_color(par[1]), corpo)
		assert_gte(razao, 7.0, "%s: texto a %.2f:1 do corpo" % [par[0], razao])
	for estado in ["normal", "pressed"]:
		assert_lte(b.get_theme_stylebox(estado).get_minimum_size().y, 96.0,
			"%s: o contorno e as margens cabem nos 96" % estado)

## Os nomes de cada segmento saem do mesmo lugar dos Ajustes.
func test_the_strip_and_the_settings_say_the_controls_the_same_way():
	assert_eq(Modes.NAMES, ["Roda", "Piano", "Braço"])
	assert_eq(Modes.SPOKEN, ["Roda de oito direções", "Piano", "Braço"])
	assert_eq(SettingsScript.CONTROLES, Modes.NAMES)
	assert_eq(SettingsScript.CONTROLES_FALADOS, Modes.SPOKEN)

# --- A Pausa redonda ------------------------------------------------------------

func test_pause_is_a_96_circle_that_takes_a_real_tap():
	var screen := _phone()
	var h = HudScene.instantiate()
	screen.add_child(h)
	await wait_frames(2)
	assert_eq(h._pause_btn.get_global_rect(), Rect2(16, 16, 96, 96))
	assert_eq(h._pause_btn.text, "Pausa")
	var box := h._pause_btn.get_theme_stylebox("normal") as StyleBoxFlat
	assert_eq(box.corner_radius_top_left, 48)
	watch_signals(h)
	_tap(screen, h._pause_btn.get_global_rect().get_center())
	assert_signal_emit_count(h, "pause_requested", 1)

## Nem o estado apertado nem o papel noturno alargam o botão além do alvo.
func test_pause_darkens_without_growing():
	var h = _hud()
	for night in [false, true]:
		h.set_night(night)
		var body := (h._pause_btn.get_theme_stylebox("normal") as StyleBoxFlat).bg_color
		if night:
			assert_lt(body.get_luminance(), 0.2)
		else:
			assert_gt(body.get_luminance(), 0.8)
		for state in ["normal", "hover", "pressed", "hover_pressed", "disabled"]:
			var sb: StyleBox = h._pause_btn.get_theme_stylebox(state)
			assert_lte(sb.get_minimum_size().y + 36.0, 96.0, "%s: não passa de 96 de alto" % state)
		assert_eq(h._pause_btn.get_combined_minimum_size().y, 96.0, "noite %s" % night)
		assert_lte(h._pause_btn.get_combined_minimum_size().x, 96.0, "noite %s" % night)
