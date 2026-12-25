extends Button
## A linha "Instrumento: <nome>, Trocar": o que está valendo, num cartão que é um botão só. Abre a
## folha da escolha; quem a põe na tela liga o `pressed`. Sem class_name (usar por preload).

const UiIcon := preload("res://scripts/UiIcon.gd")
const Instrumentos := preload("res://scripts/Instrumentos.gd")

const DESENHO := 64.0
const AFUNDA := 4.0
## A forma compacta, para a faixa sem altura: o desenho menor com "Trocar" embaixo.
const LARGURA_COMPACTA := 112.0
const DESENHO_COMPACTO := 48.0

var instrumento := ""
## Na forma compacta o nome sai da vista; segue dito no foco (`accessibility_name`).
var compacta := false:
	set(value):
		compacta = value
		_arrumar()

var _miolo: MarginContainer
var _fila: BoxContainer
var _desenho: UiIcon
var _nomes: VBoxContainer
var _trocar: Label
var _seta: UiIcon
var _nome: Label

func _init(altura := 96.0) -> void:
	theme_type_variation = &"CartaoAjuste"
	custom_minimum_size.y = altura

	_miolo = MarginContainer.new()
	_miolo.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_miolo)
	_fila = BoxContainer.new()
	_fila.alignment = BoxContainer.ALIGNMENT_CENTER
	_miolo.add_child(_fila)

	_desenho = UiIcon.new(&"piano", DESENHO)
	_desenho.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_desenho.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_fila.add_child(_desenho)
	_nomes = VBoxContainer.new()
	_nomes.add_theme_constant_override("separation", -6)
	_nomes.alignment = BoxContainer.ALIGNMENT_CENTER
	_nomes.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_fila.add_child(_nomes)
	_nomes.add_child(_texto("Instrumento", &"LegendaForte"))
	_nome = _texto("", &"TituloCartao")
	_nomes.add_child(_nome)
	_trocar = _texto("Trocar", &"Label")
	_trocar.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_fila.add_child(_trocar)
	_seta = UiIcon.new(&"chevron", 36.0)
	_seta.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_fila.add_child(_seta)
	_arrumar()

	for no: Control in find_children("*", "Control", true, false):
		no.mouse_filter = Control.MOUSE_FILTER_IGNORE

## A linha inteira, ou o botão compacto.
func _arrumar() -> void:
	custom_minimum_size.x = LARGURA_COMPACTA if compacta else 0.0
	for lado in ["margin_left", "margin_right"]:
		_miolo.add_theme_constant_override(lado, 0 if compacta else 20)
	_fila.vertical = compacta
	_fila.add_theme_constant_override("separation", -2 if compacta else 20)
	_desenho.custom_minimum_size = Vector2.ONE * (DESENHO_COMPACTO if compacta else DESENHO)
	_nomes.visible = not compacta
	_seta.visible = not compacta
	_trocar.theme_type_variation = &"LegendaForte" if compacta else &"Label"

func _ready() -> void:
	draw.connect(func():
		_miolo.position.y = AFUNDA if get_draw_mode() in [DRAW_PRESSED, DRAW_HOVER_PRESSED] else 0.0)
	focus_entered.connect(func():
		# Toque e mouse dão foco escondido: quem abre a folha é dito por ela.
		if has_focus(true):
			AccessibleAnnouncer.announce("focus", fala())
	)

## Põe na linha o instrumento `id`.
func mostrar(id: String) -> void:
	instrumento = id
	_desenho.glifo = Instrumentos.GLIFOS[id]
	_nome.text = Instrumentos.NOMES[id]
	accessibility_name = fala()

func fala() -> String:
	return "Instrumento: %s. Trocar. Botão." % Instrumentos.NOMES[instrumento]

func _texto(texto: String, variacao: StringName) -> Label:
	var label := Label.new()
	label.text = texto
	label.theme_type_variation = variacao
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	return label
