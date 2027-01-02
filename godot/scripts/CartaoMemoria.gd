extends Button
## Cartão aberto do Diário: o botão inteiro, com o selo do número, o título, a peça, as três
## estrelas e as notas. O próximo a afinar tem contorno mais grosso, selo âmbar e a etiqueta
## "PRÓXIMA". A altura cresce com o texto. Sem class_name (usar por preload).

const UiIcon := preload("res://scripts/UiIcon.gd")
const TextoPeca := preload("res://scripts/TextoPeca.gd")

const ALTURA := 168.0
const LARGURA := 624.0
const SELO := 88.0
const COLUNA := 480.0
const VAO := 16.0
const ESTRELA := 32.0
const ETIQUETA := Vector2(140, 36)
## Onde a etiqueta fica: a 24 da direita, metade para fora de cima.
const ETIQUETA_EM := Vector2(624 - 24 - 140, -18)
## Do canto do cartão ao que ele mostra: o contorno e a folga do desenho.
const MARGENS := {"margin_left": 19, "margin_top": 15, "margin_right": 19, "margin_bottom": 17}
const AFUNDA := 4.0

var selo: PanelContainer
var numero_lbl: Label
var titulo_lbl: Label
var peca_lbl: Label
var notas_lbl: Label
var estrelas: Array[Control] = []
## Só no próximo a afinar.
var etiqueta: PanelContainer

var _miolo: MarginContainer
var _coluna: VBoxContainer

static func quantas_notas(notas: int) -> String:
	return "1 nota" if notas == 1 else "%d notas" % notas

func _init(numero := "", titulo := "", peca := "", notas := 0, ganhas := 0, proximo := false) -> void:
	theme_type_variation = &"CartaoProximo" if proximo else &"CartaoMemoria"
	custom_minimum_size = Vector2(0, ALTURA)

	_miolo = MarginContainer.new()
	_miolo.set_anchors_preset(Control.PRESET_FULL_RECT)
	for lado: String in MARGENS:
		_miolo.add_theme_constant_override(lado, MARGENS[lado])
	add_child(_miolo)
	var linha := HBoxContainer.new()
	linha.add_theme_constant_override("separation", int(VAO))
	_miolo.add_child(linha)

	selo = PanelContainer.new()
	selo.theme_type_variation = &"SeloProximo" if proximo else &"SeloNumero"
	selo.custom_minimum_size = Vector2(SELO, SELO)
	selo.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	linha.add_child(selo)
	numero_lbl = _texto(selo, numero, &"TituloCartao")
	numero_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	numero_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	# "C1.1" e "C1.17" não cabem no selo no tamanho de "1.1".
	if numero.length() > 3:
		numero_lbl.add_theme_font_size_override("font_size", 32 if numero.length() == 4 else 26)

	var coluna := VBoxContainer.new()
	coluna.add_theme_constant_override("separation", 0)
	coluna.custom_minimum_size = Vector2(COLUNA, 0)
	coluna.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	linha.add_child(coluna)
	_coluna = coluna
	titulo_lbl = _texto(coluna, titulo, &"TituloCartao")
	titulo_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	peca_lbl = _texto(coluna, TextoPeca.sem_quebra(peca), &"ApoioCartao")
	peca_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	peca_lbl.max_lines_visible = 2
	peca_lbl.visible = not peca.is_empty()

	var respiro := Control.new()
	respiro.custom_minimum_size = Vector2(0, 6)
	coluna.add_child(respiro)
	var rodape := HBoxContainer.new()
	rodape.add_theme_constant_override("separation", 6)
	coluna.add_child(rodape)
	for i in 3:
		var estrela := UiIcon.new(&"estrela" if i < ganhas else &"estrela_vazia", ESTRELA)
		estrela.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		rodape.add_child(estrela)
		estrelas.append(estrela)
	notas_lbl = _texto(rodape, quantas_notas(notas), &"ApoioCartao")
	notas_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	notas_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT

	if proximo:
		etiqueta = PanelContainer.new()
		etiqueta.theme_type_variation = &"SeloVez"
		etiqueta.position = ETIQUETA_EM
		etiqueta.size = ETIQUETA
		add_child(etiqueta)
		var palavra := _texto(etiqueta, "PRÓXIMA", &"LegendaPapel")
		palavra.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		palavra.vertical_alignment = VERTICAL_ALIGNMENT_CENTER

	# Nada dentro do cartão pega o toque: o botão é ele inteiro.
	for node: Control in find_children("*", "Control", true, false):
		node.mouse_filter = Control.MOUSE_FILTER_IGNORE

## O cartão de uma parte: mais estreito, encostado à direita, debaixo da linha da música.
func estreitar(largura: float) -> void:
	custom_minimum_size.x = largura
	size_flags_horizontal = Control.SIZE_SHRINK_END
	_coluna.custom_minimum_size.x = COLUNA - (LARGURA - largura)
	if etiqueta != null:
		etiqueta.position.x = largura - 24.0 - ETIQUETA.x

func _ready() -> void:
	# O Button não mede os filhos: a altura acompanha o que eles pedem.
	_miolo.minimum_size_changed.connect(_medir)
	draw.connect(_afundar)
	_medir()

func _medir() -> void:
	var pede := maxf(ALTURA, _miolo.get_combined_minimum_size().y)
	if not is_equal_approx(custom_minimum_size.y, pede):
		custom_minimum_size.y = pede

## Apertado, o que está no cartão desce com ele.
func _afundar() -> void:
	var apertado := get_draw_mode() == DRAW_PRESSED or get_draw_mode() == DRAW_HOVER_PRESSED
	var desce := AFUNDA if apertado else 0.0
	_miolo.position.y = desce
	if etiqueta != null:
		etiqueta.position.y = ETIQUETA_EM.y + desce

func _texto(pai: Control, texto: String, variacao: StringName) -> Label:
	var label := Label.new()
	label.text = texto
	label.theme_type_variation = variacao
	pai.add_child(label)
	return label
