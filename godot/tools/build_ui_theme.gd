extends SceneTree
## Gera res://assets/ui/blindtuner_theme.tres, o tema único do projeto (tinta
## sobre papel), apontado por gui/theme/custom no project.godot.
## Rodar: godot --headless --path godot --script res://tools/build_ui_theme.gd
##
## Cores e medidas são as do plano de menu e HUD (2026-12-09). Cada peça tem
## corpo e contorno de cor oposta, e os estados mudam o corpo inteiro: apertado
## escurece o papel, perde a sombra e desce 4 px; ligado inverte papel e tinta.
## Os tipos terminados em "Partida" são o HUD de jogo, que guarda o tamanho e as
## margens de antes até a etapa 4 redesenhar a partida.
## Os "Noturno" são o papel dos Atos II e III, em que a barra e a faixa da nota
## escurecem junto com a visão do Arthur.

const OUT := "res://assets/ui/blindtuner_theme.tres"
const FocusRing := preload("res://scripts/FocusRing.gd")
const ARROW := "res://assets/ui/flat/UI_Flat_IconArrow01a.png"

const PAPER := Color("#f5efe4")
const PAPER_PRESSED := Color("#e6dbc8")
## O papel com o mouse em cima, a meio caminho do apertado: só os discos de papel com contorno de papel
## (Voltar e Pausa de dia) o usam, porque neles o contorno mais grosso do hover não se vê.
const PAPER_HOVER := Color("#ede5d6")
const INK := Color("#1a120c")
const INK_2 := Color("#4e3d30")
const INK_PRESSED := Color("#3a2c22")
const WINE := Color("#8e1b2c")
const WINE_PRESSED := Color("#6f1522")
const STAFF := Color("#d8cfc0")
const AMBER := Color("#ffd27a")
## O âmbar apertado do Começar da faixa escura (letra de tinta a 10:1).
const AMBER_PRESSED := Color("#e6b85c")
const NIGHT := Color("#241c16")
const NIGHT_PRESSED := Color("#3a2d23")
const OFF_BG := Color("#eae4d9")
const OFF_TEXT := Color("#5e5145")
const OFF_BORDER := Color("#7a6c5e")
const OFF_NIGHT_BG := Color("#2e2620")
const OFF_NIGHT_TEXT := Color("#a89884")
## Texto secundário no papel noturno, e o vinho do aviso de erro, que ali não se leria.
const INK_2_NIGHT := Color("#cfc4b2")
const WARN_NIGHT := Color("#ffb3a6")
## O escuro dos menus cheios (Diário, Ajustes, Cores e Créditos), o texto secundário nele e o
## trilho da barra de rolagem (papel a 18%, já composto: a régua de contraste pede corpo opaco).
const VOID := Color("#1b1821")
const PAPER_80 := Color("#c9c4bd")
const TRACK_DARK := Color("#423f44")

const RADIUS := 16
const OUTLINE := 3
const SINK := 4
## Os discos do Voltar e da Pausa (ver _round_button). ROUND_LINE é a altura da linha da palavra
## de 26 px: as margens de cima e de baixo mais ela somam o diâmetro. `*_PALAVRA_EM` é onde a
## palavra começa, contado do topo do disco. Com a palavra perto do centro e a seta acima dela,
## a tinta mais próxima da borda curva fica a 14 px ou mais dela, que é o padding que o dono
## pediu. No Voltar de 108 a palavra a 40 do topo (a linha de 36 no meio exato do disco) é o ponto em
## que a letra mais perto da borda mais se afasta dela: 14,9 solto e 14,7 apertado, pelos contornos
## das letras (a 44 eram 14,7 e 13,8, e apertado reprovava). Cada 2 px a menos de diâmetro tira
## cerca de 1 px de folga. A letra não encolhe para dar folga: se faltar, o disco cresce.
const ROUND_LINE := 36
const VOLTAR_DIAMETRO := 108
const VOLTAR_PALAVRA_EM := 40
## A Pausa cresceu de 96 para 110: dentro de 96 a tinta só chega a 10,4 px da borda de dia e a 7,4 à
## noite, e 110 é o menor disco que dá 14 nos dois (108 dá 13,4 à noite). As barras ficam acima da
## palavra (GameHUD.PAUSE_BARS), que sobe para a linha do centro e começa a 34 do topo. A face que se
## lê à noite é a de dentro do anel de papel de 3 px.
const PAUSA_DIAMETRO := 110
const PAUSA_PALAVRA_EM := 34
## Margem de conteúdo dos botões de menu: com a letra, dá o alvo de 96 px (120 no
## principal) sem cada tela ter de pedir altura. A partida tem margens próprias.
const PAD := Vector2(24, 26)
const PAD_PRINCIPAL := Vector2(24, 33)
const PAD_PARTIDA := Vector2(8, 8)
const PAD_OUVIR := Vector2(24, 24)
## A pílula de partitura é uma cápsula inteira de 112 de altura: o raio é a metade.
const PILL_RADIUS := 56
const LISTEN_RADIUS := 24
const LISTEN_GLYPH_ROOM := 50.0  # o alto-falante de 38 e o vão de 12 (ReplayButton)
## O seletor da faixa da Prática Livre: com a margem vertical de 24 a altura mínima cai abaixo
## de 96 (o tipo padrão dá 97), e o custom_minimum_size de 96 manda.
const PAD_OPCAO_PRATICA := Vector2(20, 24)
## Em cima e embaixo dos segmentos, das abas e do cartão fechado: os 96 saem da altura mínima
## que a tela pede.
const PAD_SEGMENT := 24.0
## Onde o texto do cartão fechado começa: a folga, o cadeado de 40 e o vão.
const FOLGA_CADEADO := 24.0 + 40.0 + 16.0

var _theme := Theme.new()
var _forte := FontVariation.new()  # sem base_font: a fonte embutida do Godot
var _comum := FontVariation.new()
var _anel := FocusRing.new()

func _init() -> void:
	_forte.variation_embolden = 0.5
	_theme.default_font_size = 32
	_build_buttons()
	_build_labels()
	_build_panels()
	_build_popup()
	_build_ranges()

	var err := ResourceSaver.save(_theme, OUT)
	if err != OK:
		push_error("theme save falhou: %d" % err)
		quit(1)
		return
	print("THEME_BUILD_OK")
	quit(0)

func _box(bg: Color, border: Color, width: int, radius: int, pad: Vector2,
		shadow: bool, sink: int = 0) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(width)
	sb.set_corner_radius_all(radius)
	sb.content_margin_left = pad.x
	sb.content_margin_right = pad.x
	sb.content_margin_top = pad.y + sink
	sb.content_margin_bottom = pad.y - sink
	if shadow:
		sb.shadow_color = Color(INK, 0.4)
		sb.shadow_size = 1
		sb.shadow_offset = Vector2(0, 4)
	return sb

# --- Botões ------------------------------------------------------------------

## Cores de uma peça no repouso e apertada. `toggle`: apertado é o estado ligado,
## que fica na tela, então não afunda.
func _paper(extra: Dictionary = {}) -> Dictionary:
	var p := {
		"body": PAPER, "ink": INK, "border": INK,
		"pressed_body": PAPER_PRESSED, "pressed_ink": INK, "pressed_border": INK,
		"off_body": OFF_BG, "off_ink": OFF_TEXT, "off_border": OFF_BORDER,
		"pad": PAD, "width": OUTLINE, "radius": RADIUS, "toggle": false,
		"size": 32, "font": _forte, "base": "Button",
	}
	p.merge(extra, true)
	return p

## Os estados com caixa própria: "hover_pressed" é a mesma caixa de "pressed", e quem
## ajusta margens nos dois somaria duas vezes.
const OWN_BOXES := ["normal", "hover", "pressed", "disabled"]

func _button(type: String, p: Dictionary) -> void:
	if type != p.base and type != "OptionButton":
		_theme.set_type_variation(type, p.base)
	var pressed: StyleBoxFlat
	if p.toggle:
		pressed = _box(p.pressed_body, p.pressed_border, p.width, p.radius, p.pad, true)
	else:
		pressed = _box(p.pressed_body, p.pressed_border, p.width, p.radius, p.pad, false, SINK)
	_theme.set_stylebox("normal", type, _box(p.body, p.border, p.width, p.radius, p.pad, true))
	# Hover é só de mouse: o InputDeviceTracker o solta depois de um toque. O contorno engrossa 1 px, e
	# quem tem o contorno da cor do corpo troca também o corpo (hover_body) para o hover se ver.
	_theme.set_stylebox("hover", type,
		_box(p.get("hover_body", p.body), p.border, p.width + 1, p.radius, p.pad, true))
	_theme.set_stylebox("pressed", type, pressed)
	_theme.set_stylebox("hover_pressed", type, pressed)
	_theme.set_stylebox("disabled", type,
		_box(p.off_body, p.off_border, p.width, p.radius, p.pad, false))
	_theme.set_stylebox("focus", type, _anel)

	_theme.set_color("font_color", type, p.ink)
	_theme.set_color("font_hover_color", type, p.ink)
	_theme.set_color("font_focus_color", type, p.ink)
	_theme.set_color("font_pressed_color", type, p.pressed_ink)
	_theme.set_color("font_hover_pressed_color", type, p.pressed_ink)
	_theme.set_color("font_disabled_color", type, p.off_ink)
	for item in ["icon_normal_color", "icon_hover_color", "icon_pressed_color",
			"icon_hover_pressed_color", "icon_focus_color"]:
		_theme.set_color(item, type, Color.WHITE)
	_theme.set_color("icon_disabled_color", type, Color(1, 1, 1, 0.8))
	_theme.set_font("font", type, p.font)
	_theme.set_font_size("font_size", type, p.size)

func _build_buttons() -> void:
	var danger := {"ink": WINE, "border": WINE, "pressed_ink": WINE, "pressed_border": WINE}
	var on := {"toggle": true, "pressed_body": INK, "pressed_ink": PAPER}
	var match_hud := {"pad": PAD_PARTIDA, "size": 16, "font": _comum}

	_button("Button", _paper())
	_button("BotaoSecundario", _paper())
	var principal := {
		"body": INK, "ink": PAPER, "pressed_body": INK_PRESSED, "pressed_ink": PAPER,
		"width": 4, "pad": PAD_PRINCIPAL, "size": 40,
	}
	_button("BotaoPrincipal", _paper(principal))
	# O Começar da faixa escura da Prática Livre: o principal com o corpo âmbar e a letra e o
	# contorno de tinta. O corpo de tinta é quase a cor do fundo do cenário (1,02:1) e a dos
	# segmentos desligados ao lado (1,06:1): o botão sumia, e o que sobrava parecia mais um
	# segmento desligado. O âmbar o separa deles (12:1) e o par âmbar e tinta (13:1) dá o limite do
	# botão sobre qualquer fundo, que a faixa não controla (o escuro do mapa, e a parede clara do
	# quarto na borda de baixo): contra o escuro vale o âmbar e contra o claro, a tinta (a raiz de
	# 13 é 3,6:1, o piso de componente é 3:1). Contorno de tinta e não de papel: papel e âmbar são
	# claros, e sobre a parede clara nenhum dos dois chega a 3:1. O anel de foco é âmbar por fora
	# do contorno, que o separa do corpo. O principal das telas claras não muda.
	_button("BotaoPrincipalNoturno", _paper(principal.merged({
		"body": AMBER, "ink": INK, "pressed_body": AMBER_PRESSED, "pressed_ink": INK,
		"off_body": OFF_NIGHT_BG, "off_ink": OFF_NIGHT_TEXT, "off_border": OFF_NIGHT_TEXT,
	}, true)))
	_button("BotaoPerigo", _paper(danger))
	_button("BotaoPerigoArmado", _paper({
		"body": WINE, "ink": PAPER, "border": WINE,
		"pressed_body": WINE_PRESSED, "pressed_ink": PAPER, "pressed_border": WINE_PRESSED,
	}))
	_button("BotaoRedondo", _paper({"radius": 48, "pad": Vector2(26, 26)}))
	var night := {
		"body": NIGHT, "ink": PAPER, "border": PAPER,
		"pressed_body": NIGHT_PRESSED, "pressed_ink": PAPER, "pressed_border": PAPER,
		"off_body": OFF_NIGHT_BG, "off_ink": OFF_NIGHT_TEXT, "off_border": OFF_NIGHT_TEXT,
	}
	_button("BotaoNoturno", _paper(night))
	_button("Chave", _paper(on))
	# A chave dos menus é um cartão que não inverte: ligada tem a mesma caixa de desligada, e
	# quem diz o estado são a palavra e o trilho. As margens ficam com o ChaveTrilho.
	_button("ChaveTrilho", _paper({"toggle": true, "pressed_body": PAPER, "pad": Vector2.ZERO}))
	# O segmento ativo é cheio de tinta. A aba ativa é de papel, e a outra deixa ver o escuro.
	_button("Segmento", _paper({
		"toggle": true, "pressed_body": INK, "pressed_ink": PAPER, "radius": 12,
		"pad": Vector2(12, PAD_SEGMENT),
	}))
	_button("Aba", _paper({
		"toggle": true, "body": VOID, "ink": PAPER, "border": PAPER,
		"pressed_body": PAPER, "pressed_ink": INK, "pressed_border": PAPER,
		"off_body": OFF_NIGHT_BG, "off_ink": OFF_NIGHT_TEXT, "off_border": OFF_NIGHT_TEXT,
		"pad": Vector2(12, PAD_SEGMENT),
	}))
	# Os cartões do Diário: os filhos cuidam das margens. O fechado é o escuro apagado, com o
	# tracejado desenhado por cima de um contorno da cor do corpo (CartaoFechado.gd).
	_button("CartaoMemoria", _paper({"pad": Vector2.ZERO}))
	_button("CartaoProximo", _paper({"pad": Vector2.ZERO, "width": OUTLINE + 1}))
	_button("CartaoFechado", _paper({
		"body": OFF_NIGHT_BG, "ink": INK_2_NIGHT, "border": OFF_NIGHT_BG,
		"pressed_body": NIGHT_PRESSED, "pressed_ink": INK_2_NIGHT, "pressed_border": NIGHT_PRESSED,
		"off_body": OFF_NIGHT_BG, "off_ink": OFF_NIGHT_TEXT, "off_border": OFF_NIGHT_BG,
		"pad": Vector2(FOLGA_CADEADO, PAD_SEGMENT),
	}))
	# À direita do texto do cartão fechado fica só a folga, sem o lugar do cadeado.
	for state in OWN_BOXES:
		(_theme.get_stylebox(state, "CartaoFechado") as StyleBoxFlat).content_margin_right = 24
	# O cartão tocável dos Ajustes (as cores das notas): os filhos cuidam das margens.
	_button("CartaoAjuste", _paper({"pad": Vector2.ZERO}))
	# O Voltar redondo: a palavra perto do meio, a seta desenhada acima dela (BotaoVoltar.gd). Só
	# existe sobre o escuro dos menus: lá o contorno de tinta some (1,06 para 1 contra #1b1821) e o
	# disco leria menos do que o alvo de toque. Por isso o contorno é de papel e lê o diâmetro
	# inteiro; seta e palavra em tinta nos cinco estados.
	_round_button("BotaoVoltar", _paper({
		"border": PAPER, "pressed_border": PAPER_PRESSED, "hover_body": PAPER_HOVER,
	}), VOLTAR_DIAMETRO, VOLTAR_PALAVRA_EM)
	var partida := _paper(match_hud)
	_button("BotaoPartida", partida)
	partida.merge(on, true)
	_button("ChavePartida", partida)
	var noturno := _paper(night)
	noturno.merge(match_hud, true)
	_button("BotaoNoturnoPartida", noturno)
	# No escuro, ligado é o papel claro.
	noturno.merge({"toggle": true, "pressed_body": PAPER, "pressed_ink": NIGHT}, true)
	_button("ChaveNoturnaPartida", noturno)
	_listen_button("BotaoOuvir", _paper())
	_listen_button("BotaoOuvirNoturno", _paper(night))
	# De dia a Pausa é um disco de papel sobre o escuro do topo: o contorno de tinta tinha 1,02 para 1
	# contra o fundo e o disco lia 90 px. O contorno de papel lê o diâmetro inteiro.
	_pause_button("BotaoPausa", _paper({
		"border": PAPER, "pressed_border": PAPER_PRESSED, "hover_body": PAPER_HOVER,
	}), INK)
	_pause_button("BotaoPausaNoturno", _paper({
		"body": NIGHT, "ink": INK_2_NIGHT, "border": PAPER,
		"pressed_body": NIGHT_PRESSED, "pressed_ink": INK_2_NIGHT, "pressed_border": PAPER,
		"off_body": OFF_NIGHT_BG, "off_ink": OFF_NIGHT_TEXT, "off_border": OFF_NIGHT_TEXT,
	}), PAPER)

	# A seta é o ícone do pacote; a margem a afasta do contorno.
	_button("OptionButton", _paper({"pad": Vector2(20, PAD.y), "base": "Button"}))
	_theme.set_icon("arrow", "OptionButton", load(ARROW))
	_theme.set_constant("arrow_margin", "OptionButton", 12)
	_button("OpcaoPratica", _paper({"base": "OptionButton", "pad": PAD_OPCAO_PRATICA}))

## O "Ouvir de novo": faixa de raio 24, com a caixa de 96 exatos (com a margem de menu
## passaria a 97). O alto-falante é desenhado antes das palavras e pede o lugar dele na
## margem esquerda. O anel de foco acompanha o canto.
func _listen_button(type: String, p: Dictionary) -> void:
	p.merge({"radius": LISTEN_RADIUS, "pad": PAD_OUVIR}, true)
	_button(type, p)
	for state in OWN_BOXES:
		var sb: StyleBoxFlat = _theme.get_stylebox(state, type)
		sb.content_margin_left += LISTEN_GLYPH_ROOM
		sb.corner_detail = 12
	var ring := FocusRing.new()
	ring.radius = LISTEN_RADIUS
	_theme.set_stylebox("focus", type, ring)

## A Pausa redonda: as barras são desenhadas em código na metade de cima (na cor "glyph_color")
## e a palavra fica embaixo.
func _pause_button(type: String, p: Dictionary, glyph: Color) -> void:
	_round_button(type, p, PAUSA_DIAMETRO, PAUSA_PALAVRA_EM)
	_theme.set_color("glyph_color", type, glyph)

## Um círculo de `diametro` com a palavra de 26 começando a `palavra_em` do topo, pelas margens:
## a de cima mais a de baixo mais a linha (ROUND_LINE) dão o diâmetro exato, então o botão não
## cresce com o texto. Apertado, a palavra desce sem o botão mudar de tamanho.
func _round_button(type: String, p: Dictionary, diametro: int, palavra_em: int) -> void:
	var meio := (diametro - ROUND_LINE) * 0.5  # a palavra no meio exato do círculo
	var raio := int(diametro * 0.5)
	p.merge({"radius": raio, "size": 26, "pad": Vector2(OUTLINE, meio)}, true)
	_button(type, p)
	var drop := palavra_em - meio
	for state in OWN_BOXES:
		var sb: StyleBoxFlat = _theme.get_stylebox(state, type)
		sb.content_margin_top += drop
		sb.content_margin_bottom -= drop
		sb.corner_detail = 16
	var ring := FocusRing.new()
	ring.radius = raio
	ring.corner_detail = 16
	_theme.set_stylebox("focus", type, ring)

# --- Texto -------------------------------------------------------------------

func _label(type: String, size: int, color: Color = INK, font: Font = null) -> void:
	if type != "Label":
		_theme.set_type_variation(type, "Label")
	_theme.set_color("font_color", type, color)
	_theme.set_font("font", type, font if font != null else _forte)
	_theme.set_font_size("font_size", type, size)

func _build_labels() -> void:
	_label("Label", 32)
	_label("Display", 80)
	_label("Titulo", 56)
	_label("TituloFolha", 48)
	_label("TituloCartao", 40)
	_label("Fala", 40)
	_label("Apoio", 32, INK_2)
	_label("Legenda", 26, INK_2, _comum)
	_label("LegendaForte", 26, INK_2)
	# O porquê da pausa automática, dentro da faixa dele.
	_label("AvisoForte", 26)
	# O estado de cada critério da Vitória; quem não o cumpriu lê em vinho.
	_label("EstadoFeito", 26)
	_label("EstadoFalhou", 26, WINE)
	# A linha de capítulo do Bilhete: maiúsculas em negrito, um pouco espaçadas.
	var spaced := _forte.duplicate() as FontVariation
	spaced.spacing_glyph = 1
	_label("Sobrelinha", 26, INK_2, spaced)
	# A linha de apoio dentro de um botão de menu, na tinta do corpo dele.
	_label("ApoioBotao", 32, INK, _comum)
	_label("ApoioSobreTinta", 32, PAPER, _comum)
	_label("TextoPartida", 16, INK, _comum)
	_label("TextoNoturnoPartida", 16, PAPER, _comum)
	_label("NotaPartida", 24, INK, _comum)
	_label("LegendaPartida", 18, INK, _comum)
	_label("TooltipLabel", 26)
	_label("PilulaForte", 26)
	# Direto sobre o escuro dos menus cheios.
	_label("TituloPapel", 56, PAPER)
	_label("RotuloPapel", 32, PAPER)
	_label("RotuloPapel80", 32, PAPER_80)
	_label("LegendaPapel80", 26, PAPER_80, _comum)
	_label("LegendaPapel", 26, PAPER)
	# O texto secundário dentro dos cartões de papel.
	_label("ApoioCartao", 32, INK_2, _comum)

# --- Painéis -----------------------------------------------------------------

func _panel(type: String, sb: StyleBoxFlat, base: String = "") -> void:
	if base != "":
		_theme.set_type_variation(type, base)
	_theme.set_stylebox("panel", type, sb)

func _build_panels() -> void:
	var pad := Vector2(16, 16)
	for type in ["PanelContainer", "Panel", "PopupPanel", "TooltipPanel"]:
		_panel(type, _box(PAPER, INK, OUTLINE, RADIUS, pad, true))
	# Fundo de tela cheia: papel até a borda.
	_panel("Tela", _box(PAPER, PAPER, 0, 0, pad, false), "PanelContainer")
	_panel("TelaEscura", _box(VOID, VOID, 0, 0, Vector2.ZERO, false), "PanelContainer")
	# Os cartões parados dos Ajustes (volume e controle), com o que se toca dentro.
	_panel("CartaoPapel", _box(PAPER, INK, OUTLINE, 16, Vector2(20, 14), true), "PanelContainer")
	# O selo redondo do número de cada lembrança; âmbar na próxima.
	for seal: Array in [["SeloNumero", PAPER], ["SeloProximo", AMBER]]:
		var box := _box(seal[1], INK, OUTLINE, 44, Vector2.ZERO, false)
		box.corner_detail = 16
		_panel(seal[0], box, "PanelContainer")
	_panel("Folha", _sheet_box(), "PanelContainer")
	# A dica do farol no Bilhete e o fio de pauta que separa a peça da frase.
	_panel("CaixaFarol", _box(PAPER_PRESSED, INK, 2, RADIUS, Vector2(18, 14), false),
		"PanelContainer")
	_panel("Fio", _box(STAFF, STAFF, 0, 0, Vector2.ZERO, false), "Panel")
	_panel("FaixaAviso", _box(PAPER_PRESSED, INK, 2, 12, Vector2(16, 10), false), "PanelContainer")
	_build_victory_page()
	_panel("Cartao", _box(PAPER, INK, OUTLINE, RADIUS, Vector2(16, 12), true), "PanelContainer")
	_panel("CartaoApagado", _box(OFF_BG, OFF_BORDER, OUTLINE, RADIUS, Vector2(16, 12), false),
		"PanelContainer")
	# A pílula de partitura da partida (464x112): a margem de conteúdo é só o contorno, o
	# miolo se posiciona sozinho. A borda muda de cor no aviso de erro.
	for pill: Array in [["Pilula", PAPER, INK], ["PilulaNoturna", NIGHT, PAPER],
			["PilulaErro", PAPER, WINE], ["PilulaErroNoturna", NIGHT, WARN_NIGHT]]:
		var box := _box(pill[1], pill[2], OUTLINE, PILL_RADIUS, Vector2(OUTLINE, OUTLINE), true)
		box.corner_detail = 16
		_panel(pill[0], box, "PanelContainer")
	# O selo do estado: OUÇA é contorno, SUA VEZ é cheio.
	_panel("Selo", _box(PAPER, INK, 2, 8, Vector2.ZERO, false), "PanelContainer")
	_panel("SeloNoturno", _box(NIGHT, PAPER, 2, 8, Vector2.ZERO, false), "PanelContainer")
	_panel("SeloVez", _box(INK, INK, 0, 8, Vector2.ZERO, false), "PanelContainer")
	_panel("SeloVezNoturno", _box(PAPER, PAPER, 0, 8, Vector2.ZERO, false), "PanelContainer")
	_panel("PainelNoturno", _box(NIGHT, PAPER, OUTLINE, RADIUS, pad, true), "PanelContainer")
	# O trilho e o pino da chave dos menus: ligada, trilho cheio de tinta e pino de papel.
	for piece: Array in [["TrilhoChave", PAPER, INK, OUTLINE, 28],
			["TrilhoChaveLigado", INK, INK, OUTLINE, 28], ["PinoChave", INK, INK, 0, 24],
			["PinoChaveLigado", PAPER, PAPER, 0, 24]]:
		var box := _box(piece[1], piece[2], piece[3], piece[4], Vector2.ZERO, false)
		box.corner_detail = 16
		_panel(piece[0], box, "Panel")

	_theme.set_stylebox("panel", "ScrollContainer", StyleBoxEmpty.new())
	_theme.set_stylebox("focus", "ScrollContainer", StyleBoxEmpty.new())

## A Vitória: a folha de página, o rodapé fixo dela, a linha de cada critério (só o fio em
## cima) e a caixa da frase que fecha a cena.
func _build_victory_page() -> void:
	var page := _box(PAPER, INK, 0, 32, Vector2.ZERO, false)
	page.border_width_top = OUTLINE
	page.content_margin_top = OUTLINE
	page.corner_radius_bottom_left = 0
	page.corner_radius_bottom_right = 0
	_panel("FolhaPagina", page, "PanelContainer")
	var footer := _box(PAPER, INK, 0, 0, Vector2.ZERO, false)
	footer.border_width_top = OUTLINE
	footer.shadow_color = Color(INK, 0.18)
	footer.shadow_size = 1
	footer.shadow_offset = Vector2(0, -6)
	_panel("RodapeFolha", footer, "PanelContainer")
	var row := _box(PAPER, STAFF, 0, 0, Vector2(0, 14), false)
	row.border_width_top = 2
	_panel("LinhaCriterio", row, "PanelContainer")
	_panel("CaixaFala", _box(PAPER_PRESSED, INK, 2, RADIUS, Vector2(20, 16), false),
		"PanelContainer")

## A folha que sobe nos menus: encostada embaixo, com contorno e sombra só em cima. A
## folga de baixo são os 48 livres para o gesto do Android; o recuo medido no aparelho quem
## soma é o FolhaInferior.
func _sheet_box() -> StyleBoxFlat:
	var sb := _box(PAPER, INK, 0, 32, Vector2(48, 28), false)
	sb.border_width_top = OUTLINE
	sb.corner_radius_bottom_left = 0
	sb.corner_radius_bottom_right = 0
	sb.content_margin_bottom = 48
	sb.shadow_color = Color(INK, 0.35)
	sb.shadow_size = 1
	sb.shadow_offset = Vector2(0, -6)
	return sb

# --- Lista do OptionButton ---------------------------------------------------

## Aros concêntricos [fração do raio, cor], de dentro para fora. Os ícones do
## tema padrão são claros e sumiriam no papel.
func _disc(side: int, rings: Array) -> GradientTexture2D:
	var offsets := PackedFloat32Array()
	var colors := PackedColorArray()
	var start := 0.0
	for ring in rings:
		offsets.append_array([start, ring[0] - 0.01])
		colors.append_array([ring[1], ring[1]])
		start = ring[0]
	offsets.append(1.0)
	colors.append(Color(rings[-1][1], 0.0))
	var gradient := Gradient.new()
	gradient.offsets = offsets
	gradient.colors = colors
	var tex := GradientTexture2D.new()
	tex.gradient = gradient
	tex.width = side
	tex.height = side
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(1.0, 0.5)
	return tex

func _build_popup() -> void:
	_theme.set_stylebox("panel", "PopupMenu",
		_box(PAPER, INK, OUTLINE, RADIUS, Vector2(8, 8), true))
	_theme.set_stylebox("hover", "PopupMenu", _box(INK, INK, 0, 8, Vector2.ZERO, false))
	_theme.set_color("font_color", "PopupMenu", INK)
	_theme.set_color("font_hover_color", "PopupMenu", PAPER)
	_theme.set_color("font_disabled_color", "PopupMenu", OFF_TEXT)
	_theme.set_color("font_separator_color", "PopupMenu", INK_2)
	_theme.set_color("font_accelerator_color", "PopupMenu", INK_2)
	_theme.set_font("font", "PopupMenu", _forte)
	_theme.set_font_size("font_size", "PopupMenu", 32)
	# A linha da lista é a letra mais o vão: 96 px de alvo.
	_theme.set_constant("v_separation", "PopupMenu", 52)
	# Halo de papel por fora: o mesmo ícone serve na linha invertida.
	var on := _disc(32, [[0.34, INK], [0.56, PAPER], [0.8, INK], [0.96, PAPER]])
	var off := _disc(32, [[0.56, PAPER], [0.8, INK], [0.96, PAPER]])
	for suffix in ["", "_disabled"]:
		for prefix in ["", "radio_"]:
			_theme.set_icon(prefix + "checked" + suffix, "PopupMenu", on)
			_theme.set_icon(prefix + "unchecked" + suffix, "PopupMenu", off)

# --- Deslizante e barra de rolagem -------------------------------------------

func _build_ranges() -> void:
	var grabbers := {
		"grabber": _disc(56, [[0.7, PAPER], [0.96, INK]]),
		"grabber_highlight": _disc(56, [[0.7, AMBER], [0.96, INK]]),
		"grabber_disabled": _disc(56, [[0.7, OFF_BG], [0.96, OFF_BORDER]]),
	}
	for type in ["HSlider", "VSlider"]:
		var pad := Vector2(0, 8) if type == "HSlider" else Vector2(8, 0)
		_theme.set_stylebox("slider", type, _box(PAPER_PRESSED, INK, OUTLINE, 8, pad, false))
		var filled := _box(INK, INK, 0, 8, pad, false)
		_theme.set_stylebox("grabber_area", type, filled)
		_theme.set_stylebox("grabber_area_highlight", type, filled)
		for icon in grabbers:
			_theme.set_icon(icon, type, grabbers[icon])
	_dark_scroll_bar()
	for type in ["VScrollBar", "HScrollBar"]:
		var vertical: bool = type == "VScrollBar"
		var track := _box(STAFF, STAFF, 0, 8, Vector2(8, 0) if vertical else Vector2(0, 8), false)
		_theme.set_stylebox("scroll", type, track)
		_theme.set_stylebox("scroll_focus", type, track)
		# A margem ao longo do eixo é o comprimento mínimo do pegador.
		var pad := Vector2(8, 24) if vertical else Vector2(24, 8)
		_theme.set_stylebox("grabber", type, _box(INK, INK, 0, 8, pad, false))
		_theme.set_stylebox("grabber_highlight", type, _box(INK_2, INK_2, 0, 8, pad, false))
		_theme.set_stylebox("grabber_pressed", type, _box(INK_PRESSED, INK_PRESSED, 0, 8, pad, false))

## A barra das listas sobre o escuro: 12 px, pegador de papel num trilho discreto.
func _dark_scroll_bar() -> void:
	_theme.set_type_variation("BarraEscura", "VScrollBar")
	var track := _box(TRACK_DARK, TRACK_DARK, 0, 6, Vector2(6, 0), false)
	_theme.set_stylebox("scroll", "BarraEscura", track)
	_theme.set_stylebox("scroll_focus", "BarraEscura", track)
	var pad := Vector2(6, 24)
	_theme.set_stylebox("grabber", "BarraEscura", _box(PAPER, PAPER, 0, 6, pad, false))
	_theme.set_stylebox("grabber_highlight", "BarraEscura", _box(PAPER, PAPER, 0, 6, pad, false))
	_theme.set_stylebox("grabber_pressed", "BarraEscura",
		_box(PAPER_PRESSED, PAPER_PRESSED, 0, 6, pad, false))
