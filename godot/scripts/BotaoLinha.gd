extends Button
## Botão de linha dos menus: ícone desenhado à esquerda, título, linha de apoio opcional
## embaixo dele e seta encostada à direita. O título é o `text` do botão e o apoio é uma
## Label filha, para as varreduras medirem os dois. Usa as variações BotaoPrincipal,
## BotaoSecundario e BotaoPerigo. Sem class_name (usar por preload).

const UiIcon := preload("res://scripts/UiIcon.gd")

## A partir desta altura o título e o ícone crescem.
const ALTO := 120.0
const FOLGA := 28.0
const VAO := 16.0
const SETA := 36.0
const AFUNDA := 4.0
const APOIO_OPACIDADE := 0.92
## Os estados que têm caixa: as margens de cada uma são refeitas para este botão.
const CAIXAS := ["normal", "hover", "pressed", "hover_pressed", "disabled"]

var icone: StringName = &"":
	set(value):
		icone = value
		_montar()
var apoio := "":
	set(value):
		apoio = value
		_montar()
var seta := false:
	set(value):
		seta = value
		_montar()
## Ícone e título juntos no meio, em vez de alinhados à esquerda.
var centralizado := false:
	set(value):
		centralizado = value
		_montar()

var _icone: Control
var _seta: Control
var _linha: Label
var _topo := 0.0  # onde o título começa, em repouso e na altura pedida
var _montando := false

func _init(titulo := "", altura := 96.0, variacao: StringName = &"BotaoSecundario") -> void:
	text = titulo
	custom_minimum_size = Vector2(0, altura)
	theme_type_variation = variacao

func _ready() -> void:
	draw.connect(_acompanhar)
	var antes := maxf(get_minimum_size().y, custom_minimum_size.y)
	_montar()
	# Com as margens do tema o botão entra 1 px mais alto, e o Control não encolhe sozinho.
	if is_equal_approx(size.y, antes):
		size.y = custom_minimum_size.y

func _notification(what: int) -> void:
	# Trocar de variação (um perigo que arma) refaz as caixas.
	if what == NOTIFICATION_THEME_CHANGED:
		_montar()

## A linha de apoio troca de cor com o estado do botão: a régua de contraste pergunta aqui.
func contrast_ink_for(node: Node, estado: String) -> Variant:
	return UiIcon.cor_do_botao(self, estado) if node == _linha else null

func _montar() -> void:
	if not is_node_ready() or _montando:
		return
	_montando = true
	var alto := custom_minimum_size.y >= ALTO
	var tamanho := 40 if alto else 32
	add_theme_font_size_override("font_size", tamanho)
	alignment = HORIZONTAL_ALIGNMENT_CENTER if centralizado else HORIZONTAL_ALIGNMENT_LEFT
	_icone = _peca(_icone, icone, 40.0 if alto else 36.0)
	_seta = _peca(_seta, &"chevron" if seta else &"", SETA)
	_montar_apoio()

	var letra := _altura_da_letra(tamanho)
	var embaixo := _linha.get_combined_minimum_size().y if _linha != null else 0.0
	_topo = maxf(AFUNDA, floorf((custom_minimum_size.y - letra - embaixo) / 2.0))
	var esquerda := FOLGA + (_icone.size.x + VAO if _icone != null else 0.0)
	var direita := FOLGA + (SETA + VAO if _seta != null else 0.0)
	for estado: String in CAIXAS:
		remove_theme_stylebox_override(estado)
		var caixa := get_theme_stylebox(estado).duplicate() as StyleBox
		var afunda := AFUNDA if estado.ends_with("pressed") else 0.0
		caixa.content_margin_left = esquerda
		caixa.content_margin_right = direita
		caixa.content_margin_top = _topo + afunda
		caixa.content_margin_bottom = maxf(0.0, custom_minimum_size.y - _topo - letra - afunda)
		add_theme_stylebox_override(estado, caixa)
	_montando = false
	queue_redraw()

## A altura da linha do título como o Button a calcula (maior que get_height da fonte).
func _altura_da_letra(tamanho: int) -> float:
	var line := TextLine.new()
	line.add_string(text, get_theme_font("font"), tamanho)
	return ceilf(line.get_size().y)

func _peca(atual: Control, glifo: StringName, lado: float) -> Control:
	if glifo == &"":
		if atual != null:
			atual.queue_free()
		return null
	if atual == null:
		atual = UiIcon.new(glifo, lado)
		add_child(atual)
	atual.glifo = glifo
	atual.custom_minimum_size = Vector2(lado, lado)
	atual.size = Vector2(lado, lado)
	return atual

func _montar_apoio() -> void:
	if apoio == "":
		if _linha != null:
			_linha.queue_free()
			_linha = null
		return
	if _linha == null:
		_linha = Label.new()
		_linha.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_linha.modulate.a = APOIO_OPACIDADE
		add_child(_linha)
	# Os principais têm corpo de tinta (o da faixa escura também): a linha deles é a de papel.
	_linha.theme_type_variation = &"ApoioSobreTinta" \
		if theme_type_variation in [&"BotaoPrincipal", &"BotaoPrincipalNoturno"] else &"ApoioBotao"
	_linha.text = apoio

## A cada desenho do botão: as peças acompanham o tamanho, o afundar e a cor do estado.
func _acompanhar() -> void:
	var estado := UiIcon.estado_de(self)
	var afunda := AFUNDA if estado.ends_with("pressed") else 0.0
	var caixa := get_theme_stylebox("normal")
	var esquerda := caixa.get_margin(SIDE_LEFT)
	var livre := size.x - esquerda - caixa.get_margin(SIDE_RIGHT)
	var tamanho := get_theme_font_size("font_size")
	var letra := _altura_da_letra(tamanho)
	if _icone != null:
		var x := FOLGA
		if centralizado:
			var palavras := get_theme_font("font").get_string_size(text,
				HORIZONTAL_ALIGNMENT_LEFT, -1, tamanho).x
			x = floorf(esquerda + (livre - palavras) / 2.0 - VAO - _icone.size.x)
		_icone.position = Vector2(x, floorf((size.y - _icone.size.y) / 2.0) + afunda)
	if _seta != null:
		_seta.position = Vector2(size.x - FOLGA - SETA, floorf((size.y - SETA) / 2.0) + afunda)
	if _linha != null:
		# O Button centra o título na área das margens: com altura de sobra, ele desce metade.
		var titulo := _topo + floorf((size.y - custom_minimum_size.y) / 2.0)
		_linha.position = Vector2(esquerda, titulo + letra + afunda)
		_linha.size = Vector2(livre, _linha.get_combined_minimum_size().y)
		var tinta := UiIcon.cor_do_botao(self, estado)
		if _linha.get_theme_color("font_color") != tinta:
			_linha.add_theme_color_override("font_color", tinta)
