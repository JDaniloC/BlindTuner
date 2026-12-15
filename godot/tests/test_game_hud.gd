extends GutTest
## O que sobra no GameHUD: a Pausa redonda, a faixa de escolhas da Prática Livre e o painel
## de resultado. O que se lê durante a vez mora na pílula (test_note_panel.gd).

const HudScene := preload("res://scenes/GameHUD.tscn")
const THEME := preload("res://assets/ui/blindtuner_theme.tres")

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

## Um dedo que desce ou sobe; sem soltar, o botão fica apertado.
func _finger(viewport: Viewport, at: Vector2, down: bool) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
	event.pressed = down
	event.position = at
	event.global_position = at
	viewport.push_input(event)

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

func test_start_button_emits_selection():
	var h = _hud()
	watch_signals(h)
	h._preset_opt.select(1)   # "medio"
	h._cue_opt.select(2)      # nível 2
	h._mode_opt.select(1)     # Piano Virtual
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

func test_mode_dropdown_has_three_options():
	# Um item por valor de InputModeSettings.Mode: o índice do dropdown é
	# emitido cru como input_mode em start_requested. Sobrar item aqui
	# mandaria um modo inexistente para o Playground.
	var h = _hud()
	assert_eq(h._mode_opt.item_count, 3)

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
	assert_eq(na_faixa, [h._preset_opt, h._cue_opt, h._mode_opt, h._start_btn])
	assert_eq(h._top_panel.find_children("*", "Label", true, false), [])
	for text: String in _texts(h, "Button"):
		assert_false(text in ["Cores", "Pistas nos controles"], text)

func test_the_practice_choices_fit_their_band():
	var screen := _phone()
	var h = HudScene.instantiate()
	screen.add_child(h)
	var band := Rect2(16, 128, 688, 112)
	h.place(Rect2(16, 16, 96, 96), band)
	await wait_frames(2)
	assert_eq(h._top_panel.get_global_rect(), band)
	assert_lte(h._row1.get_combined_minimum_size().x, h._row1.size.x)

# --- A Pausa redonda ------------------------------------------------------------

## O disco é de 110, não de 96: a folga da tinta até a borda (ver mais abaixo) não cabe em 96.
## O alvo de toque continua acima de 96.
func test_pause_is_a_110_circle_that_takes_a_real_tap():
	var screen := _phone()
	var h = HudScene.instantiate()
	screen.add_child(h)
	await wait_frames(2)
	assert_eq(h._pause_btn.get_global_rect(), Rect2(16, 16, 110, 110))
	assert_gte(minf(h._pause_btn.size.x, h._pause_btn.size.y), 96.0, "o alvo de toque não encolhe")
	assert_eq(h._pause_btn.text, "Pausa")
	var box := h._pause_btn.get_theme_stylebox("normal") as StyleBoxFlat
	assert_eq(box.corner_radius_top_left, 55, "o raio é metade do lado")
	watch_signals(h)
	_tap(screen, h._pause_btn.get_global_rect().get_center())
	assert_signal_emit_count(h, "pause_requested", 1)

## Nem o estado apertado nem o papel noturno alargam o botão além do disco.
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
			assert_lte(sb.get_minimum_size().y + 36.0, 110.0, "%s: não passa de 110 de alto" % state)
		assert_eq(h._pause_btn.get_combined_minimum_size().y, 110.0, "noite %s" % night)
		assert_lte(h._pause_btn.get_combined_minimum_size().x, 110.0, "noite %s" % night)

# --- O desenho dentro do disco da Pausa ------------------------------------------

## As barras ficam no eixo do disco, com o vão do meio no centro, e afundam com a palavra: o
## desenho inteiro desce o mesmo tanto que a margem do tema empurra a palavra, de dia e de noite.
func test_the_pause_bars_sit_on_the_axis_and_sink_with_the_word():
	var screen := _phone()
	var h = HudScene.instantiate()
	screen.add_child(h)
	await wait_frames(2)
	var disco: Rect2 = h.PAUSE_RECT
	assert_eq(disco, Rect2(16, 16, 110, 110))
	var barras: Array[Rect2] = h.PAUSE_BARS
	assert_eq(barras.size(), 2)
	assert_eq([barras[0].size, barras[1].size], [Vector2(6, 18), Vector2(6, 18)])
	assert_eq(barras[0].position.y, barras[1].position.y, "na mesma altura")
	assert_eq(barras[1].position.x - barras[0].end.x, 6.0, "o vão entre as barras")
	assert_eq((barras[0].position.x + barras[1].end.x) / 2.0, disco.size.x / 2.0, "no eixo do disco")
	for tipo in [&"BotaoPausa", &"BotaoPausaNoturno"]:
		var solto := THEME.get_stylebox("normal", tipo).get_margin(SIDE_TOP)
		var apertado := THEME.get_stylebox("pressed", tipo).get_margin(SIDE_TOP)
		assert_eq(apertado - solto, h.PRESSED_SINK, "%s: a palavra afunda o que as barras afundam" % tipo)
	var soltas: Array[Rect2] = h._pause_bar_rects()
	assert_eq(soltas, barras, "solto, as barras estão onde a constante diz")
	_finger(screen, h._pause_btn.get_global_rect().get_center(), true)
	await wait_frames(3)
	assert_true(h._pause_btn.get_draw_mode() in [BaseButton.DRAW_PRESSED, BaseButton.DRAW_HOVER_PRESSED],
		"o toque apertou o botão")
	var apertadas: Array[Rect2] = h._pause_bar_rects()
	for i in range(2):
		assert_eq(apertadas[i].position - soltas[i].position, Vector2(0, h.PRESSED_SINK), "barra %d desce junto" % i)
		assert_eq(apertadas[i].size, soltas[i].size)
	_finger(screen, h._pause_btn.get_global_rect().get_center(), false)
	await wait_frames(3)
	var de_volta: Array[Rect2] = h._pause_bar_rects()
	assert_eq(de_volta, barras, "solto, tudo volta")

## O pedido do dono: "o texto tá muito próximo das bordas". Nenhum traço de tinta (cada letra de
## "Pausa", cada barra) chega a menos de 14 px da borda que o olho lê do disco: de dia, a borda de
## papel; de noite, a face de dentro do anel de papel (o corpo é escuro, e o anel é o que se vê).
## Com os retângulos reais (margens do tema, barras desenhadas) e a fonte real: quem aumentar a letra,
## encolher o disco ou descer a palavra reprova.
const FOLGA_DA_TINTA := 14.0
## Apertado, de noite, o dedo cobre o botão e o desenho afunda 4 px de propósito (o aperto do plano);
## a régua de pixel mede 13,5 contra o anel. Fica entre os 12 e os 14 do plano, e a justificativa é essa:
## o estado dura o toque, e o repouso (que é o que se lê) tem 14,4.
const FOLGA_APERTADO_NOITE := 13.0
## Os contornos das letras, sem a grade de pixel nem o hinting da fonte, medem até 0,7 px a menos que
## a régua de pixel da tela real (a mesma constante do teste do Voltar).
const DESCONTO_DOS_CONTORNOS := 0.7

## Quanto a tinta mais perto da borda está dela num disco de `lado` px cuja borda visível está `anel` px
## para dentro do contorno de fora. A linha de `texto` começa a `topo_da_linha` do topo e fica centrada;
## `barras` são os retângulos das barras no mesmo referencial do disco.
func _folga_da_tinta(lado: float, anel: float, topo_da_linha: float, fonte: Font, tamanho: int,
		texto: String, barras: Array) -> float:
	var centro := Vector2(lado, lado) / 2.0
	var raio := lado / 2.0 - anel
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
			pior = minf(pior, raio - ponto.distance_to(centro))
		caneta += glifo.advance * glifo.get("repeat", 1)
	for barra: Rect2 in barras:
		for canto: Vector2 in [barra.position, Vector2(barra.end.x, barra.position.y),
				Vector2(barra.position.x, barra.end.y), barra.end]:
			pior = minf(pior, raio - canto.distance_to(centro))
	return pior

## A folga do botão de verdade, no estado de agora (solto ou com o dedo em cima).
func _folga_real(h: Node, apertado: bool) -> float:
	var botao: Button = h._pause_btn
	var lado := botao.size.x
	var caixa := botao.get_theme_stylebox("pressed" if apertado else "normal") as StyleBoxFlat
	var fonte := botao.get_theme_font("font")
	var tamanho := botao.get_theme_font_size("font_size")
	# O Button centra a linha dentro das margens do estilo.
	var topo := caixa.get_margin(SIDE_TOP) + (lado - caixa.get_minimum_size().y - fonte.get_height(tamanho)) / 2.0
	# Corpo e contorno da mesma cor (o papel de dia): a borda é a de fora. Anel de outra cor (a noite):
	# a borda que se lê é a face de dentro dele.
	var anel := float(caixa.border_width_left) if caixa.border_color != caixa.bg_color else 0.0
	return _folga_da_tinta(lado, anel, topo, fonte, tamanho, botao.text, h._pause_bar_rects())

func test_the_ink_of_the_pause_keeps_14_px_from_its_edge():
	var screen := _phone()
	var h = HudScene.instantiate()
	screen.add_child(h)
	await wait_frames(2)
	var botao: Button = h._pause_btn
	assert_gte(botao.get_theme_font_size("font_size"), 26, "a letra não encolhe para dar folga")
	for noite in [false, true]:
		h.set_night(noite)
		await wait_frames(2)
		for estado in ["solto", "apertado"]:
			if estado == "apertado":
				_finger(screen, botao.get_global_rect().get_center(), true)
				await wait_frames(3)
			var folga := _folga_real(h, estado == "apertado")
			var piso := FOLGA_APERTADO_NOITE if (noite and estado == "apertado") else FOLGA_DA_TINTA
			assert_gte(folga + DESCONTO_DOS_CONTORNOS, piso,
				"%s, %s: a tinta chega a %.1f px da borda" % ["noite" if noite else "dia", estado, folga])
		_finger(screen, botao.get_global_rect().get_center(), false)
		await wait_frames(3)

## A régua pega o que ela existe para pegar: letra maior, disco menor, palavra mais baixa, e o
## desenho de antes (disco de 96, barras de 22 e palavra a 40) passam a menos de 14 px.
func test_the_pause_ink_ruler_fails_for_a_bigger_font_a_smaller_disc_or_the_old_drawing():
	var fonte: Font = THEME.get_font("font", "BotaoPausaNoturno")
	var barras_110: Array = [Rect2(46, 19, 6, 18), Rect2(58, 19, 6, 18)]
	var certo := _folga_da_tinta(110.0, 3.0, 34.0, fonte, 26, "Pausa", barras_110)
	assert_gte(certo + DESCONTO_DOS_CONTORNOS, FOLGA_DA_TINTA, "o desenho de hoje passa: %.1f" % certo)
	var letra_maior := _folga_da_tinta(110.0, 3.0, 34.0, fonte, 30, "Pausa", barras_110)
	assert_lt(letra_maior + DESCONTO_DOS_CONTORNOS, FOLGA_DA_TINTA, "letra de 30: %.1f" % letra_maior)
	var disco_menor := _folga_da_tinta(104.0, 3.0, 31.0, fonte, 26, "Pausa",
		[Rect2(43, 16, 6, 18), Rect2(55, 16, 6, 18)])
	assert_lt(disco_menor + DESCONTO_DOS_CONTORNOS, FOLGA_DA_TINTA, "disco de 104: %.1f" % disco_menor)
	var palavra_baixa := _folga_da_tinta(110.0, 3.0, 42.0, fonte, 26, "Pausa", barras_110)
	assert_lt(palavra_baixa + DESCONTO_DOS_CONTORNOS, FOLGA_DA_TINTA, "palavra 8 px abaixo: %.1f" % palavra_baixa)
	var antes := _folga_da_tinta(96.0, 3.0, 40.0, fonte, 26, "Pausa", [Rect2(39, 18, 6, 22), Rect2(51, 18, 6, 22)])
	assert_lt(antes + DESCONTO_DOS_CONTORNOS, FOLGA_DA_TINTA, "o disco de 96 de antes: %.1f" % antes)
