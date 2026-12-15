extends GutTest

const THEME_PATH := "res://assets/ui/blindtuner_theme.tres"
const ColorDistance := preload("res://scripts/ColorDistance.gd")

# Tokens do plano de menu e HUD (tinta sobre papel).
const PAPER := Color("#f5efe4")
const PAPER_PRESSED := Color("#e6dbc8")
const INK := Color("#1a120c")
const AMBER := Color("#ffd27a")
const AMBER_PRESSED := Color("#e6b85c")
# O escuro do Diário, dos Ajustes, das Cores e dos Créditos, e o texto secundário nele.
const VOID := Color("#1b1821")
const PAPER_80 := Color("#c9c4bd")

const ESCALA := [26, 32, 40, 48, 56, 80]
## Estado desenhado -> cor de texto que o Godot usa nele.
const ESTADOS := {
	"normal": "font_color",
	"hover": "font_hover_color",
	"pressed": "font_pressed_color",
	"hover_pressed": "font_hover_pressed_color",
	"disabled": "font_disabled_color",
}
## Piso por estado, dos pares do plano: 7:1 no repouso, 6,54:1 no vinho sobre
## papel apertado e 5,30:1 no desabilitado noturno.
const PISO := {"normal": 7.0, "hover": 7.0, "pressed": 6.5, "hover_pressed": 6.5, "disabled": 5.0}
const BOTOES := ["Button", "OptionButton", "BotaoPrincipal", "BotaoSecundario", "BotaoPerigo",
	"BotaoPerigoArmado", "BotaoRedondo", "BotaoNoturno", "Chave", "ChaveTrilho",
	"BotaoPartida", "ChavePartida", "OpcaoPratica", "BotaoNoturnoPartida", "ChaveNoturnaPartida",
	"BotaoPausa", "BotaoPausaNoturno",
	"BotaoOuvir", "BotaoOuvirNoturno",
	"BotaoVoltar", "Segmento", "Aba", "BotaoPrincipalNoturno",
	"CartaoMemoria", "CartaoProximo", "CartaoFechado", "CartaoAjuste"]
const PAINEIS := ["PanelContainer", "Panel", "PopupPanel", "PopupMenu", "TooltipPanel"]
## Os botões redondos: [diâmetro, onde a palavra começa, contado do topo do disco].
const DIAMETROS_REDONDOS := {
	"BotaoVoltar": [108, 40], "BotaoPausa": [110, 34], "BotaoPausaNoturno": [110, 34],
}

var t: Theme

func before_all() -> void:
	t = load(THEME_PATH)

## Item do tema como o Godot resolve: a variação primeiro, depois o tipo base.
func _cor(item: String, tipo: String) -> Color:
	var atual := tipo
	while atual != "":
		if t.has_color(item, atual):
			return t.get_color(item, atual)
		atual = t.get_type_variation_base(atual)
	return t.get_color(item, "Button")

func _flat(item: String, tipo: String) -> StyleBoxFlat:
	assert_true(t.has_stylebox(item, tipo), "%s/%s definido no tema" % [tipo, item])
	var sb := t.get_stylebox(item, tipo) as StyleBoxFlat
	assert_not_null(sb, "%s/%s deve ser StyleBoxFlat" % [tipo, item])
	return sb if sb != null else StyleBoxFlat.new()

func test_theme_resource_loads():
	assert_not_null(t, "theme deve carregar")
	assert_true(t is Theme, "deve ser um Theme")

func test_the_project_uses_it_as_its_only_theme():
	assert_eq(ProjectSettings.get_setting("gui/theme/custom"), THEME_PATH)
	assert_not_null(ThemeDB.get_project_theme(), "o Godot carregou o tema do projeto")
	if ThemeDB.get_project_theme() != null:
		assert_eq(ThemeDB.get_project_theme().resource_path, THEME_PATH)

## Sem tema próprio e sem override: nada pode cair no tema escuro padrão.
func test_no_bare_control_falls_back_to_the_engine_theme():
	var tema := ThemeDB.get_project_theme()
	assert_not_null(tema)
	if tema == null:
		return
	var casos := [
		[Button.new(), "Button", ["normal", "hover", "pressed", "hover_pressed", "disabled", "focus"]],
		[OptionButton.new(), "OptionButton", ["normal", "hover", "pressed", "disabled", "focus"]],
		[PanelContainer.new(), "PanelContainer", ["panel"]],
		[Panel.new(), "Panel", ["panel"]],
		[HSlider.new(), "HSlider", ["slider", "grabber_area", "grabber_area_highlight"]],
		[VScrollBar.new(), "VScrollBar", ["scroll", "grabber", "grabber_highlight", "grabber_pressed"]],
		[HScrollBar.new(), "HScrollBar", ["scroll", "grabber", "grabber_highlight", "grabber_pressed"]],
		[ScrollContainer.new(), "ScrollContainer", ["panel"]],
	]
	for caso in casos:
		var c: Control = caso[0]
		add_child_autofree(c)
		for item in caso[2]:
			assert_eq(c.get_theme_stylebox(item), tema.get_stylebox(item, caso[1]),
				"%s/%s veio do tema padrão" % [caso[1], item])
	var lbl := Label.new()
	add_child_autofree(lbl)
	assert_eq(lbl.get_theme_color("font_color"), INK)
	var opt := OptionButton.new()
	add_child_autofree(opt)
	assert_eq(opt.get_popup().get_theme_stylebox("panel"), tema.get_stylebox("panel", "PopupMenu"))

func test_every_button_state_is_a_flat_box_and_readable():
	for tipo in BOTOES:
		for estado in ESTADOS:
			var sb := _flat(estado, tipo)
			var tinta := _cor(ESTADOS[estado], tipo)
			assert_eq(tinta.a, 1.0, "%s/%s: texto translúcido" % [tipo, ESTADOS[estado]])
			var razao := ColorDistance.contrast_ratio(tinta, sb.bg_color)
			assert_gte(razao, float(PISO[estado]), "%s/%s: texto a %.2f:1" % [tipo, estado, razao])

## Cada peça tem corpo e contorno, para aparecer sobre qualquer fundo.
func test_bodies_have_an_outline():
	for tipo in BOTOES:
		var sb := _flat("normal", tipo)
		assert_gte(sb.border_width_left, 3, "%s: contorno de 3 px" % tipo)
		assert_eq(sb.bg_color.a, 1.0, "%s: corpo opaco" % tipo)

func test_pressed_sinks_and_loses_the_shadow():
	for tipo in ["Button", "OptionButton", "BotaoPrincipal", "BotaoPerigo", "BotaoPartida"]:
		var solto := _flat("normal", tipo)
		var apertado := _flat("pressed", tipo)
		assert_ne(apertado.bg_color, solto.bg_color, "%s: apertado precisa mudar o corpo" % tipo)
		assert_gt(solto.shadow_size, 0, "%s: repouso com sombra" % tipo)
		assert_eq(apertado.shadow_size, 0, "%s: apertado sem sombra" % tipo)
		assert_eq(apertado.content_margin_top - solto.content_margin_top, 4.0,
			"%s: o conteúdo desce 4 px" % tipo)
		assert_eq(apertado.get_minimum_size(), solto.get_minimum_size(),
			"%s: apertar não pode mudar o tamanho" % tipo)

## Ligado é o negativo do desligado, e não uma faixa de poucos pixels.
func test_toggled_is_the_inverse_of_off():
	for tipo in ["Chave", "ChavePartida", "ChaveNoturnaPartida"]:
		var solto := _flat("normal", tipo)
		var ligado := _flat("pressed", tipo)
		assert_gte(ColorDistance.contrast_ratio(solto.bg_color, ligado.bg_color), 7.0,
			"%s: ligado precisa inverter o corpo" % tipo)
		assert_gte(ColorDistance.contrast_ratio(_cor("font_color", tipo), _cor("font_pressed_color", tipo)), 7.0,
			"%s: ligado precisa inverter a tinta" % tipo)
	for par in [["Button", "BotaoPrincipal"], ["BotaoPerigo", "BotaoPerigoArmado"]]:
		assert_gte(ColorDistance.contrast_ratio(
			_flat("normal", par[0]).bg_color, _flat("normal", par[1]).bg_color), 6.5,
			"%s e %s precisam se distinguir pelo corpo" % par)

## A chave com trilho é um cartão que não inverte: quem diz o estado são a palavra e o
## trilho, cheio de tinta quando ligada e de papel quando desligada.
func test_the_switch_with_a_track_keeps_the_card_and_swaps_the_track():
	var off := _flat("normal", "ChaveTrilho")
	assert_eq(t.get_type_variation_base("ChaveTrilho"), &"Button")
	assert_eq(off.bg_color, PAPER)
	assert_eq(off.border_color, INK)
	assert_eq(off.corner_radius_top_left, 16)
	for estado in ["pressed", "hover_pressed"]:
		var on := _flat(estado, "ChaveTrilho")
		assert_eq(on.bg_color, PAPER, "%s: o cartão não inverte" % estado)
		assert_gt(on.shadow_size, 0, "%s: ligada não fica afundada" % estado)
		assert_eq(on.content_margin_top, off.content_margin_top, estado)
	for item in ["font_color", "font_pressed_color", "font_hover_pressed_color"]:
		assert_eq(_cor(item, "ChaveTrilho"), INK, item)
	for par in [["TrilhoChave", PAPER, 3, 28], ["TrilhoChaveLigado", INK, 3, 28],
			["PinoChave", INK, 0, 24], ["PinoChaveLigado", PAPER, 0, 24]]:
		var box := _flat("panel", par[0])
		assert_eq(t.get_type_variation_base(par[0]), &"Panel", par[0])
		assert_eq(box.bg_color, par[1], par[0])
		assert_eq(box.border_width_left, par[2], par[0])
		assert_eq(box.corner_radius_top_left, par[3], par[0])
		if par[2] > 0:
			assert_eq(box.border_color, INK, par[0])

func test_disabled_looks_different_from_resting():
	for tipo in ["Button", "OptionButton"]:
		var solto := _flat("normal", tipo)
		var morto := _flat("disabled", tipo)
		assert_ne(morto.bg_color, solto.bg_color)
		assert_ne(morto.border_color, solto.border_color)
		assert_eq(morto.shadow_size, 0)

## Anel âmbar com filete de tinta: aparece no papel e no escuro.
func test_focus_ring_has_two_contrasting_layers():
	for tipo in BOTOES:
		assert_true(t.has_stylebox("focus", tipo), "%s/focus definido" % tipo)
		var anel := t.get_stylebox("focus", tipo)
		assert_true(anel.has_method("ring_layers"), "%s/focus precisa ser o anel de duas cores" % tipo)
		if not anel.has_method("ring_layers"):
			continue
		var camadas: Array = anel.ring_layers()
		assert_eq(camadas.size(), 2)
		assert_gte(int(camadas[0].px), 6, "%s: anel fino" % tipo)
		assert_gte(int(camadas[1].px), 2, "%s: filete fino" % tipo)
		assert_gte(ColorDistance.contrast_ratio(camadas[0].color, camadas[1].color), 7.0,
			"%s: as duas cores do anel precisam contrastar entre si" % tipo)

## As margens próprias do Ouvir e da Pausa valem uma vez só: apertar desce as palavras
## 4 px, sem empurrá-las para o lado.
func test_pressing_the_listen_and_pause_buttons_only_sinks_the_words():
	for tipo in ["BotaoOuvir", "BotaoOuvirNoturno", "BotaoPausa", "BotaoPausaNoturno",
			"BotaoVoltar"]:
		var solto := _flat("normal", tipo)
		for estado in ["pressed", "hover_pressed"]:
			var apertado := _flat(estado, tipo)
			var onde := "%s/%s" % [tipo, estado]
			assert_eq(apertado.content_margin_left, solto.content_margin_left, onde)
			assert_eq(apertado.content_margin_top - solto.content_margin_top, 4.0, onde)
			assert_eq(apertado.get_minimum_size(), solto.get_minimum_size(), onde)

## Os botões redondos: o anel de foco acompanha o círculo, de dia e de noite, e o raio é metade
## do diâmetro de cada um (ver DIAMETROS_REDONDOS).
func test_the_focus_ring_of_the_round_pause_button_is_round():
	for tipo in ["BotaoPausa", "BotaoPausaNoturno", "BotaoVoltar"]:
		var anel := t.get_stylebox("focus", tipo)
		assert_eq(anel.get("radius"), _flat("normal", tipo).corner_radius_top_left, tipo)
		assert_eq(anel.get("radius"), DIAMETROS_REDONDOS[tipo][0] / 2, tipo)
		assert_eq(anel.get("corner_detail"), 16, tipo)

func test_panels_are_paper_boxes():
	for tipo in PAINEIS:
		var sb := _flat("panel", tipo)
		assert_eq(sb.bg_color, PAPER, "%s é papel" % tipo)
		assert_gte(sb.border_width_left, 3, "%s com contorno" % tipo)
	for tipo in ["Tela", "Folha", "Cartao", "CartaoApagado", "Pilula", "PilulaNoturna", "PilulaErro",
			"PilulaErroNoturna", "Selo", "SeloNoturno", "SeloVez", "SeloVezNoturno", "PainelNoturno"]:
		_flat("panel", tipo)
		assert_eq(t.get_type_variation_base(tipo), &"PanelContainer", tipo)

## A folha que sobe nos menus: contorno só em cima, cantos de 32, sombra para cima e as
## folgas do desenho. Embaixo são os 48 livres para o gesto: o recuo medido no aparelho quem
## soma é o FolhaInferior.
func test_the_bottom_sheet_box():
	var sb := _flat("panel", "Folha")
	assert_eq(sb.bg_color, PAPER)
	assert_eq([sb.border_width_left, sb.border_width_top, sb.border_width_right,
		sb.border_width_bottom], [0, 3, 0, 0])
	assert_eq(sb.border_color, INK)
	assert_eq([sb.corner_radius_top_left, sb.corner_radius_top_right,
		sb.corner_radius_bottom_right, sb.corner_radius_bottom_left], [32, 32, 0, 0])
	assert_gt(sb.shadow_size, 0)
	assert_lt(sb.shadow_offset.y, 0.0, "a sombra sobe")
	assert_eq([sb.content_margin_left, sb.content_margin_top, sb.content_margin_right,
		sb.content_margin_bottom], [48.0, 28.0, 48.0, 48.0])

## A linha de apoio dos botões de menu: 32 regular, na tinta do corpo em que se apoia.
func test_the_support_line_variations():
	for par in [["ApoioBotao", "BotaoSecundario"], ["ApoioSobreTinta", "BotaoPrincipal"]]:
		assert_eq(t.get_type_variation_base(par[0]), &"Label", par[0])
		assert_eq(t.get_font_size("font_size", par[0]), 32, par[0])
		assert_eq(_cor("font_color", par[0]), _cor("font_color", par[1]), par[0])
		var fonte := t.get_font("font", par[0]) as FontVariation
		assert_not_null(fonte, "%s/font" % par[0])
		if fonte != null:
			assert_eq(fonte.variation_embolden, 0.0, "%s: regular" % par[0])
		assert_gte(ColorDistance.contrast_ratio(_cor("font_color", par[0]),
			_flat("normal", par[1]).bg_color), 7.0, par[0])

## A sobrelinha e as pistas dos menus: a legenda de 26, em negrito.
func test_the_strong_caption():
	assert_eq(t.get_type_variation_base("LegendaForte"), &"Label")
	assert_eq(t.get_font_size("font_size", "LegendaForte"), 26)
	assert_eq(_cor("font_color", "LegendaForte"), _cor("font_color", "Legenda"))
	var fonte := t.get_font("font", "LegendaForte") as FontVariation
	assert_not_null(fonte)
	if fonte != null:
		assert_gt(fonte.variation_embolden, 0.0)
	assert_gte(ColorDistance.contrast_ratio(_cor("font_color", "LegendaForte"), PAPER), 7.0)

## As peças do Bilhete: a sobrelinha espaçada, a caixa do farol e o fio.
func test_the_story_note_pieces():
	assert_eq(t.get_type_variation_base("Sobrelinha"), &"Label")
	assert_eq(t.get_font_size("font_size", "Sobrelinha"), 26)
	assert_eq(_cor("font_color", "Sobrelinha"), _cor("font_color", "Legenda"))
	var fonte := t.get_font("font", "Sobrelinha") as FontVariation
	assert_not_null(fonte)
	if fonte != null:
		assert_gt(fonte.variation_embolden, 0.0)
		assert_eq(fonte.spacing_glyph, 1)
	var box := _flat("panel", "CaixaFarol")
	assert_eq(t.get_type_variation_base("CaixaFarol"), &"PanelContainer")
	assert_eq(box.bg_color, PAPER_PRESSED)
	assert_eq(box.border_width_left, 2)
	assert_eq(box.border_color, INK)
	assert_eq(box.corner_radius_top_left, 16)
	assert_eq([box.content_margin_left, box.content_margin_top], [18.0, 14.0])
	assert_eq(t.get_type_variation_base("Fio"), &"Panel")
	assert_eq(_flat("panel", "Fio").bg_color, Color("#d8cfc0"))

## A faixa da pausa automática: papel apertado, contorno fino e letra forte de 26.
func test_the_pieces_of_the_victory_page():
	var theme: Theme = load("res://assets/ui/blindtuner_theme.tres")
	for type in ["FolhaPagina", "RodapeFolha", "LinhaCriterio", "CaixaFala"]:
		assert_eq(theme.get_type_variation_base(type), &"PanelContainer", type)
	var sheet: StyleBoxFlat = theme.get_stylebox("panel", "FolhaPagina")
	assert_eq([sheet.corner_radius_top_left, sheet.corner_radius_bottom_left, sheet.border_width_top],
		[32, 0, 3])
	var row: StyleBoxFlat = theme.get_stylebox("panel", "LinhaCriterio")
	assert_eq([row.border_width_top, row.border_width_bottom, row.content_margin_top], [2, 0, 14.0])
	assert_eq(row.border_color, Color("#d8cfc0"))
	assert_eq(row.bg_color, Color("#f5efe4"), "o papel da própria folha")
	for label: Array in [["EstadoFeito", Color("#1a120c")], ["EstadoFalhou", Color("#8e1b2c")]]:
		assert_eq(theme.get_type_variation_base(label[0]), &"Label")
		assert_eq(theme.get_font_size("font_size", label[0]), 26)
		assert_eq(theme.get_color("font_color", label[0]), label[1])

func test_the_banner_of_the_automatic_pause():
	var box := _flat("panel", "FaixaAviso")
	assert_eq(t.get_type_variation_base("FaixaAviso"), &"PanelContainer")
	assert_eq(box.bg_color, PAPER_PRESSED)
	assert_eq([box.border_width_left, box.corner_radius_top_left], [2, 12])
	assert_eq(box.border_color, INK)
	assert_eq([box.content_margin_left, box.content_margin_top], [16.0, 10.0])
	assert_eq(t.get_type_variation_base("AvisoForte"), &"Label")
	assert_eq(t.get_font_size("font_size", "AvisoForte"), 26)
	assert_eq(_cor("font_color", "AvisoForte"), INK)
	var font := t.get_font("font", "AvisoForte") as FontVariation
	assert_not_null(font)
	if font != null:
		assert_gt(font.variation_embolden, 0.0)

func test_popup_list_is_readable_on_paper():
	var hover := _flat("hover", "PopupMenu")
	assert_gte(ColorDistance.contrast_ratio(t.get_color("font_hover_color", "PopupMenu"), hover.bg_color), 7.0)
	assert_gte(ColorDistance.contrast_ratio(t.get_color("font_color", "PopupMenu"), PAPER), 7.0)
	assert_gte(ColorDistance.contrast_ratio(hover.bg_color, PAPER), 7.0, "item sob o dedo invertido")
	# Os ícones padrão são claros e sumiriam no papel.
	for nome in ["radio_checked", "radio_unchecked", "checked", "unchecked"]:
		assert_true(t.has_icon(nome, "PopupMenu"), "PopupMenu/%s" % nome)

func test_sliders_and_scroll_bars_are_16_px_thick():
	for tipo in ["HSlider", "VSlider"]:
		var lado := 1 if tipo == "HSlider" else 0
		assert_gte(_flat("slider", tipo).get_minimum_size()[lado], 16.0, "%s/slider" % tipo)
		_flat("grabber_area", tipo)
		_flat("grabber_area_highlight", tipo)
		for icone in ["grabber", "grabber_highlight", "grabber_disabled"]:
			assert_true(t.has_icon(icone, tipo), "%s/%s" % [tipo, icone])
			if t.has_icon(icone, tipo):
				assert_gte(t.get_icon(icone, tipo).get_width(), 56, "%s/%s pequeno" % [tipo, icone])
	for tipo in ["VScrollBar", "HScrollBar"]:
		var lado := 0 if tipo == "VScrollBar" else 1
		assert_gte(_flat("scroll", tipo).get_minimum_size()[lado], 16.0, "%s/scroll" % tipo)
		for item in ["scroll_focus", "grabber", "grabber_highlight", "grabber_pressed"]:
			_flat(item, tipo)

func test_optionbutton_keeps_the_arrow():
	assert_true(t.has_icon("arrow", "OptionButton"), "OptionButton/arrow")

func test_text_color_is_the_ink_token():
	for ty in ["Button", "OptionButton", "Label"]:
		assert_true(t.has_color("font_color", ty), "%s/font_color definido" % ty)
		assert_eq(t.get_color("font_color", ty), INK, "%s/font_color" % ty)

## Os cinco estados vêm do tema: os que faltassem cairiam na tinta quase branca
## do tema padrão. Quem mede na UI real é test_ui_contrast_sweep.gd.
func test_theme_defines_every_button_text_state_not_just_the_resting_one():
	for item in ["font_color", "font_hover_color", "font_pressed_color",
			"font_hover_pressed_color", "font_focus_color", "font_disabled_color"]:
		assert_true(t.has_color(item, "Button"), "Button/%s precisa vir do tema" % item)

func test_type_scale_has_six_sizes():
	assert_eq(t.default_font_size, 32)
	var vistos := 0
	for tipo in t.get_font_size_type_list():
		# "...Partida" é o HUD de jogo, que só muda de desenho na etapa 4 do plano.
		if tipo.ends_with("Partida"):
			continue
		assert_true(t.get_font_size("font_size", tipo) in ESCALA,
			"%s usa %d, fora da escala" % [tipo, t.get_font_size("font_size", tipo)])
		vistos += 1
	assert_gte(vistos, 10, "poucos tipos com tamanho")
	for par in [["Titulo", 56], ["TituloFolha", 48], ["TituloCartao", 40], ["Display", 80],
			["Fala", 40], ["Legenda", 26], ["BotaoPrincipal", 40], ["Button", 32], ["Label", 32]]:
		assert_eq(t.get_font_size("font_size", par[0]), par[1], par[0])

func test_body_text_is_bold_enough():
	for tipo in ["Button", "Label", "OptionButton", "PopupMenu"]:
		var fonte := t.get_font("font", tipo) as FontVariation
		assert_not_null(fonte, "%s/font é a variação forte" % tipo)
		if fonte != null:
			assert_gt(fonte.variation_embolden, 0.0)

func test_gamehud_has_theme_applied():
	var h = preload("res://scenes/GameHUD.tscn").instantiate()
	add_child_autofree(h)
	assert_eq(h.theme, load(THEME_PATH), "GameHUD.theme deve ser o blindtuner_theme")

func test_notepanel_has_theme_applied():
	var p = preload("res://scenes/NotePanel.tscn").instantiate()
	add_child_autofree(p)
	assert_eq(p.theme, load(THEME_PATH), "NotePanel.theme deve ser o blindtuner_theme")

# O fundo do joystick é procedural (disco + anel) em $Slices, atrás das fatias.
func test_joystick_has_procedural_backdrop():
	var j = preload("res://scenes/DirectionJoystick.tscn").instantiate()
	add_child_autofree(j)
	assert_null(j.get_node_or_null("Frame"), "Frame removido")
	assert_not_null(j._backdrop_disc, "backdrop disc não-nulo")
	assert_true(j._backdrop_disc is Polygon2D, "disc é Polygon2D")
	assert_not_null(j._backdrop_ring, "backdrop ring não-nulo")
	assert_true(j._backdrop_ring is Line2D, "ring é Line2D")
	var slices = j.get_node("Slices")
	assert_eq(slices.get_child(0), j._backdrop_disc, "disc desenha primeiro (índice 0)")
	assert_eq(slices.get_child(1), j._backdrop_ring, "ring índice 1")
	assert_eq(j._slice_polygons.size(), 8, "_slice_polygons só as 8 fatias de movimento (backdrop fora)")

## A cadeia de tipos do Godot leva uma entrada de "Button" para OptionButton,
## CheckButton e CheckBox. É por isso que a correção coube no tema em vez de num
## override por nó -- verificado, não presumido.
func test_button_colors_reach_the_button_subclasses():
	for cena in [OptionButton.new(), CheckButton.new(), CheckBox.new()]:
		var ctrl: Control = cena
		ctrl.theme = t
		add_child_autofree(ctrl)
		for item in ["font_hover_color", "font_pressed_color", "font_focus_color", "font_disabled_color"]:
			assert_eq(ctrl.get_theme_color(item), t.get_color(item, "Button"),
				"%s não herdou Button/%s" % [ctrl.get_class(), item])

func test_gamehud_layout_uses_containers():
	var h = preload("res://scenes/GameHUD.tscn").instantiate()
	add_child_autofree(h)
	assert_eq(h.anchor_right, 1.0, "GameHUD root anchor_right=1.0 (preenche viewport)")
	assert_eq(h.anchor_bottom, 1.0, "GameHUD root anchor_bottom=1.0 (preenche viewport)")
	assert_true(h._stats_panel.get_parent() is CenterContainer,
		"_stats_panel deve estar sob CenterContainer")
	# A faixa da Prática Livre são duas linhas num VBox, sem cartão por trás.
	assert_true(h._top_panel is VBoxContainer)
	assert_eq(h._row1.get_parent(), h._top_panel)
	assert_eq(h._row2.get_parent(), h._top_panel)
	assert_true(h._preset_opt.get_parent() is HBoxContainer,
		"_preset_opt deve estar sob HBoxContainer")
	assert_eq(h._preset_opt.get_parent(), h._row1)
	assert_eq(h._start_btn.get_parent(), h._row2)

## A pílula é uma cápsula de 112: o raio é metade da altura, e a margem de conteúdo é só o contorno.
func test_the_pill_styles_are_56_radius_capsules_with_a_3_px_margin():
	for tipo in ["Pilula", "PilulaNoturna", "PilulaErro", "PilulaErroNoturna"]:
		var sb := _flat("panel", tipo)
		assert_eq(sb.corner_radius_top_left, 56, tipo)
		assert_eq(sb.corner_radius_top_right, 56, tipo)
		assert_eq(sb.corner_radius_bottom_left, 56, tipo)
		assert_eq(sb.corner_radius_bottom_right, 56, tipo)
		assert_eq(sb.border_width_left, 3, tipo)
		assert_eq(sb.corner_detail, 16, tipo)
		for margin in [sb.content_margin_left, sb.content_margin_top, sb.content_margin_right,
				sb.content_margin_bottom]:
			assert_eq(margin, 3.0, tipo)

## O seletor da faixa da Prática: o OptionButton padrão mede 97 de altura, e com a margem
## vertical de 24 a variação cai abaixo de 96 -- quem manda é o custom_minimum_size.
func test_opcao_pratica_is_exactly_96_tall():
	assert_eq(t.get_type_variation_base("OpcaoPratica"), &"OptionButton")
	assert_eq(t.get_type_variation_base("OpcaoPartida"), &"", "o seletor de 16 px saiu")
	var opt := OptionButton.new()
	opt.theme = t
	opt.theme_type_variation = &"OpcaoPratica"
	opt.custom_minimum_size.y = 96.0
	for item in ["Curto", "Médio", "Longo"]:
		opt.add_item(item)
	add_child_autofree(opt)
	assert_eq(opt.get_combined_minimum_size().y, 96.0)
	assert_eq(opt.get_theme_font_size("font_size"), 32)
	assert_eq(_flat("normal", "OpcaoPratica").content_margin_left, 20.0)
	assert_eq(_flat("normal", "OpcaoPratica").content_margin_top, 24.0)
	assert_eq(opt.get_theme_constant("arrow_margin"), 12, "a seta a 12 do contorno, herdada do tipo base")
	var padrao := OptionButton.new()
	padrao.theme = t
	padrao.add_item("Curto")
	add_child_autofree(padrao)
	assert_gt(padrao.get_combined_minimum_size().y, 96.0, "pré-condição: o tipo padrão passa de 96")

func test_gamehud_stats_overlay_does_not_block_input():
	var h = preload("res://scenes/GameHUD.tscn").instantiate()
	add_child_autofree(h)
	var center = h._stats_panel.get_parent()
	assert_eq(center.mouse_filter, Control.MOUSE_FILTER_IGNORE,
		"overlay full-rect dos stats não pode capturar input (bloqueava botões/joystick)")

## O fundo escuro chapado e os textos que ficam direto nele, sem cartão.
func test_the_dark_screen_and_its_texts():
	var screen := _flat("panel", "TelaEscura")
	assert_eq(t.get_type_variation_base("TelaEscura"), &"PanelContainer")
	assert_eq(screen.bg_color, VOID)
	assert_eq([screen.border_width_left, screen.corner_radius_top_left, screen.shadow_size], [0, 0, 0])
	for label: Array in [["TituloPapel", 56, PAPER], ["RotuloPapel", 32, PAPER],
			["RotuloPapel80", 32, PAPER_80], ["LegendaPapel80", 26, PAPER_80]]:
		assert_eq(t.get_type_variation_base(label[0]), &"Label", label[0])
		assert_eq(t.get_font_size("font_size", label[0]), label[1], label[0])
		assert_eq(_cor("font_color", label[0]), label[2], label[0])
		assert_gte(ColorDistance.contrast_ratio(_cor("font_color", label[0]), VOID), 7.0, label[0])
	# A barra das listas sobre o escuro: trilho discreto e opaco, pegador de papel, 12 px.
	assert_eq(t.get_type_variation_base("BarraEscura"), &"VScrollBar")
	assert_eq(_flat("scroll", "BarraEscura").get_minimum_size().x, 12.0)
	var grabber := _flat("grabber", "BarraEscura")
	assert_eq(grabber.bg_color, PAPER)
	assert_gte(ColorDistance.contrast_ratio(grabber.bg_color, _flat("scroll", "BarraEscura").bg_color), 3.0)

## A aba ativa é de papel; a outra mostra o escuro, contornada de papel. O segmento ativo é
## de tinta com letra de papel. Nenhum afunda: apertado é o estado que fica na tela.
func test_tabs_and_segments():
	for par: Array in [["Aba", "normal", VOID, PAPER, PAPER], ["Aba", "pressed", PAPER, PAPER, INK],
			["Segmento", "normal", PAPER, INK, INK], ["Segmento", "pressed", INK, INK, PAPER]]:
		var box := _flat(par[1], par[0])
		var where := "%s/%s" % [par[0], par[1]]
		assert_eq(box.bg_color, par[2], where)
		assert_eq(box.border_color, par[3], where)
		assert_eq(box.border_width_left, 3, where)
		assert_eq(_cor("font_color" if par[1] == "normal" else "font_pressed_color", par[0]), par[4],
			where)
		assert_eq(box.content_margin_top, _flat("normal", par[0]).content_margin_top, where)
	for type in ["Aba", "Segmento"]:
		assert_eq(t.get_font_size("font_size", type), 32, type)
	assert_eq(_flat("normal", "Segmento").corner_radius_top_left, 12)
	assert_eq(_flat("normal", "Aba").corner_radius_top_left, 16)

## O Começar da faixa escura da Prática: o BotaoPrincipal com o corpo âmbar e o contorno de tinta.
## O corpo de tinta do principal é quase a cor do fundo do cenário (1,02:1) e também a dos segmentos
## desligados (1,06:1): o Começar parecia mais um deles. O âmbar com letra de tinta o destaca e,
## com o contorno de tinta, o par âmbar e tinta (13:1) dá o limite do botão sobre qualquer fundo:
## o âmbar sobre o escuro, a tinta sobre o claro. Só a cor muda: o tamanho, as margens, o raio e a
## sombra são os do principal, que nas telas claras fica como sempre foi.
func test_the_principal_button_on_the_dark_strip_is_amber_with_an_ink_outline():
	assert_eq(t.get_type_variation_base("BotaoPrincipalNoturno"), t.get_type_variation_base("BotaoPrincipal"))
	for estado in ["normal", "hover", "pressed", "hover_pressed"]:
		var claro := _flat(estado, "BotaoPrincipal")
		var escuro := _flat(estado, "BotaoPrincipalNoturno")
		var onde := "BotaoPrincipalNoturno/%s" % estado
		var apertado: bool = estado.ends_with("pressed")
		assert_eq(escuro.bg_color, AMBER_PRESSED if apertado else AMBER, onde + ": corpo âmbar")
		assert_eq(escuro.border_color, INK, onde + ": contorno de tinta")
		assert_gte(escuro.border_width_left, claro.border_width_left, onde + ": contorno de 4 px ou mais")
		assert_eq(escuro.get_minimum_size(), claro.get_minimum_size(), onde + ": o mesmo tamanho")
		assert_eq(escuro.shadow_size, claro.shadow_size, onde)
		assert_eq(escuro.corner_radius_top_left, claro.corner_radius_top_left, onde)
		assert_eq(escuro.content_margin_top, claro.content_margin_top, onde)
	for item in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color"]:
		assert_eq(_cor(item, "BotaoPrincipalNoturno"), INK, item + ": letra de tinta sobre o âmbar")
	assert_eq(t.get_font_size("font_size", "BotaoPrincipalNoturno"), t.get_font_size("font_size", "BotaoPrincipal"))
	# O desabilitado é o do escuro (o do papel de dia ficaria claro demais sobre a faixa).
	var morto := _flat("disabled", "BotaoPrincipalNoturno")
	assert_eq(morto.bg_color, _flat("disabled", "BotaoNoturno").bg_color, "desabilitado escuro")
	assert_eq(morto.border_color, _flat("disabled", "BotaoNoturno").border_color)
	# As telas claras não mudam: contorno e corpo de tinta, 4 px.
	var comum := _flat("normal", "BotaoPrincipal")
	assert_eq(comum.border_color, INK)
	assert_eq(comum.bg_color, INK)
	assert_eq(comum.border_width_left, 4)

## O texto secundário dentro dos cartões: 32 regular na tinta secundária.
func test_the_support_text_of_the_cards():
	assert_eq(t.get_type_variation_base("ApoioCartao"), &"Label")
	assert_eq(t.get_font_size("font_size", "ApoioCartao"), 32)
	assert_eq(_cor("font_color", "ApoioCartao"), Color("#4e3d30"))
	var font := t.get_font("font", "ApoioCartao") as FontVariation
	assert_not_null(font)
	if font != null:
		assert_eq(font.variation_embolden, 0.0)

## O Voltar é um círculo de papel de 108, com a palavra em tinta embaixo da seta, nos cinco
## estados (a tinta secundária era a maquete, mas a folga que o dono pediu pede o traço firme).
func test_the_round_back_button_box():
	var box := _flat("normal", "BotaoVoltar")
	assert_eq([box.corner_radius_top_left, box.border_width_left], [54, 3])
	assert_eq([box.content_margin_top, box.content_margin_bottom], [40.0, 32.0])
	assert_eq(t.get_font_size("font_size", "BotaoVoltar"), 26)
	for item in ["font_color", "font_hover_color", "font_focus_color", "font_pressed_color",
			"font_hover_pressed_color"]:
		assert_eq(_cor(item, "BotaoVoltar"), INK, item)

## O contorno de tinta de um disco sobre o escuro some (1,06 para 1 contra o fundo dos menus),
## e o disco leria menos do que o alvo de toque. Os redondos têm contorno de papel, que lê
## o diâmetro inteiro sobre o escuro. O Voltar e a Pausa de dia são de papel (o do repouso e o do
## apertado); a Pausa noturna já tinha o anel de papel nos quatro estados e fica como estava.
func test_the_round_buttons_outline_is_paper_and_reads_against_the_dark_backgrounds():
	var fundos := [VOID, Color("#1c140f"), Color.BLACK]
	var de_dia := [["normal", PAPER], ["hover", PAPER], ["pressed", PAPER_PRESSED],
		["hover_pressed", PAPER_PRESSED]]
	var de_noite := [["normal", PAPER], ["hover", PAPER], ["pressed", PAPER], ["hover_pressed", PAPER]]
	for tipo: String in ["BotaoVoltar", "BotaoPausa", "BotaoPausaNoturno"]:
		for par: Array in (de_noite if tipo == "BotaoPausaNoturno" else de_dia):
			var box := _flat(par[0], tipo)
			var onde := "%s/%s" % [tipo, par[0]]
			assert_eq(box.border_color, par[1], onde)
			for fundo: Color in fundos:
				assert_gte(ColorDistance.contrast_ratio(box.border_color, fundo), 3.0,
					"%s sobre %s" % [onde, fundo.to_html()])

## O mouse em cima de um redondo muda o desenho. O hover engrossa o contorno em 1 px, e num disco de
## papel com contorno de papel isso não se vê: de dia o corpo escurece um pouco, entre o papel e o
## apertado (que ainda afunda 4 px). À noite o anel de papel mais grosso já aparece sobre o corpo escuro.
func test_the_round_buttons_show_a_mouse_hover():
	for tipo: String in ["BotaoVoltar", "BotaoPausa", "BotaoPausaNoturno"]:
		var solto := _flat("normal", tipo)
		var hover := _flat("hover", tipo)
		var apertado := _flat("pressed", tipo)
		var anel_se_ve := hover.border_width_left > solto.border_width_left and hover.border_color != hover.bg_color
		assert_true(hover.bg_color != solto.bg_color or anel_se_ve, "%s: o hover se vê" % tipo)
		assert_ne(hover.bg_color, apertado.bg_color, "%s: o hover não é o apertado" % tipo)
		if tipo != "BotaoPausaNoturno":
			assert_lt(hover.bg_color.get_luminance(), solto.bg_color.get_luminance(), "%s: hover escurece" % tipo)
			assert_gt(hover.bg_color.get_luminance(), apertado.bg_color.get_luminance(),
				"%s: e escurece menos que o apertado" % tipo)
			assert_eq(hover.border_color, solto.border_color, "%s: o contorno de papel continua" % tipo)

## A Pausa de dia é um disco de papel inteiro (corpo e contorno da mesma cor, tinta por cima); a
## noturna é o corpo escuro com o anel de papel e a tinta clara. Os dois com a tinta no piso de
## 7:1 do plano contra o corpo, nos estados soltos.
func test_the_pause_disc_is_paper_by_day_and_a_ringed_dark_body_by_night():
	var dia := _flat("normal", "BotaoPausa")
	assert_eq([dia.bg_color, dia.border_color, dia.border_width_left], [PAPER, PAPER, 3])
	assert_eq(_cor("font_color", "BotaoPausa"), INK)
	assert_eq(t.get_color("glyph_color", "BotaoPausa"), INK)
	var noite := _flat("normal", "BotaoPausaNoturno")
	assert_lt(noite.bg_color.get_luminance(), 0.2, "corpo escuro")
	assert_eq([noite.border_color, noite.border_width_left], [PAPER, 3])
	assert_gt(_cor("font_color", "BotaoPausaNoturno").get_luminance(), 0.6, "tinta clara")
	assert_eq(t.get_color("glyph_color", "BotaoPausaNoturno"), PAPER, "as barras no anel de papel")
	for tipo in ["BotaoPausa", "BotaoPausaNoturno"]:
		assert_gte(ColorDistance.contrast_ratio(_cor("font_color", tipo), _flat("normal", tipo).bg_color), 7.0, tipo)
		assert_gte(ColorDistance.contrast_ratio(t.get_color("glyph_color", tipo), _flat("normal", tipo).bg_color),
			7.0, "%s: as barras" % tipo)

## As margens de cima e de baixo mais a linha de 26 px somam o diâmetro: o botão não cresce
## nem encolhe com o texto, e a palavra fica a `palavra_em` do topo do disco.
func test_the_round_buttons_margins_plus_the_line_make_the_diameter():
	for tipo: String in DIAMETROS_REDONDOS:
		var diametro: int = DIAMETROS_REDONDOS[tipo][0]
		var palavra_em: int = DIAMETROS_REDONDOS[tipo][1]
		var linha := t.get_font("font", tipo).get_height(t.get_font_size("font_size", tipo))
		assert_eq(linha, 36.0, "%s: a linha de 26 px" % tipo)
		for estado in ["normal", "hover", "pressed", "hover_pressed"]:
			var box := _flat(estado, tipo)
			var afunda := 4.0 if estado.contains("pressed") else 0.0
			var onde := "%s/%s" % [tipo, estado]
			assert_eq(box.content_margin_top, palavra_em + afunda, onde)
			assert_eq(box.content_margin_top + box.content_margin_bottom + linha, float(diametro), onde)
			assert_eq(box.corner_radius_top_left, diametro / 2, "%s: o raio é metade" % onde)

## Os cartões do Diário: papel contornado (mais grosso no próximo) e, fechado, o escuro
## apagado, com o contorno tracejado que o cartão desenha por código.
func test_the_cards_of_the_diary():
	for par in [["CartaoMemoria", 3], ["CartaoProximo", 4]]:
		var box := _flat("normal", par[0])
		assert_eq(box.bg_color, PAPER, par[0])
		assert_eq([box.border_width_left, box.corner_radius_top_left], [par[1], 16], par[0])
		assert_eq(box.border_color, INK, par[0])
	var closed := _flat("normal", "CartaoFechado")
	assert_eq(closed.bg_color, Color("#2e2620"))
	assert_eq(closed.border_color, closed.bg_color, "o tracejado é desenhado por cima")
	assert_eq(_cor("font_color", "CartaoFechado"), Color("#cfc4b2"))
	for par in [["SeloNumero", PAPER], ["SeloProximo", Color("#ffd27a")]]:
		var seal := _flat("panel", par[0])
		assert_eq(t.get_type_variation_base(par[0]), &"PanelContainer", par[0])
		assert_eq(seal.bg_color, par[1], par[0])
		assert_eq([seal.border_width_left, seal.corner_radius_top_left], [3, 44], par[0])
		assert_eq(seal.border_color, INK, par[0])
	assert_eq(t.get_font_size("font_size", "LegendaPapel"), 26)
	assert_eq(_cor("font_color", "LegendaPapel"), PAPER)

func test_the_cards_of_the_settings():
	var still := _flat("panel", "CartaoPapel")
	assert_eq(t.get_type_variation_base("CartaoPapel"), &"PanelContainer")
	assert_eq(still.bg_color, PAPER)
	assert_eq([still.border_width_left, still.corner_radius_top_left], [3, 16])
	var card := _flat("normal", "CartaoAjuste")
	assert_eq(card.bg_color, PAPER)
	assert_eq([card.border_width_left, card.corner_radius_top_left], [3, 16])
