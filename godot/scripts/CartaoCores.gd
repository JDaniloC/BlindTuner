extends Button
## O cartão "Cores das notas" dos Ajustes: o nome da paleta ativa, as sete notas sem sustenido
## na cor de cada uma e a seta. O botão é o cartão inteiro. Sem class_name (usar por preload).

const UiIcon := preload("res://scripts/UiIcon.gd")

const NOME := "Cores das notas"
const PERSONALIZADO := "Personalizado"
const ALTURA := 120.0
const NOTAS: Array[String] = ["Dó", "Ré", "Mi", "Fá", "Sol", "Lá", "Si"]
const AMOSTRA := Vector2(14, 36)
const MOLDURA := 2.0
const TINTA := Color("#1a120c")
const MARGENS := {"margin_left": 31, "margin_top": 15, "margin_right": 23, "margin_bottom": 15}
const AFUNDA := 4.0

var paleta_lbl: Label
var amostras: Array[ColorRect] = []

var _miolo: MarginContainer

func _init() -> void:
	theme_type_variation = &"CartaoAjuste"
	custom_minimum_size = Vector2(0, ALTURA)

	_miolo = MarginContainer.new()
	_miolo.set_anchors_preset(Control.PRESET_FULL_RECT)
	for lado: String in MARGENS:
		_miolo.add_theme_constant_override(lado, MARGENS[lado])
	add_child(_miolo)
	var linha := HBoxContainer.new()
	linha.add_theme_constant_override("separation", 16)
	_miolo.add_child(linha)

	var nomes := VBoxContainer.new()
	nomes.add_theme_constant_override("separation", 0)
	nomes.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	nomes.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	linha.add_child(nomes)
	# Sem quebra de linha: o miolo não está num contêiner, e um texto que quebra, medido
	# antes de haver largura, o deixaria alto para sempre.
	var titulo := Label.new()
	titulo.text = NOME
	nomes.add_child(titulo)
	paleta_lbl = Label.new()
	paleta_lbl.theme_type_variation = &"Legenda"
	nomes.add_child(paleta_lbl)

	var fileira := HBoxContainer.new()
	fileira.add_theme_constant_override("separation", 4)
	fileira.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	linha.add_child(fileira)
	for nota in NOTAS:
		var moldura := ColorRect.new()
		moldura.color = TINTA
		moldura.custom_minimum_size = AMOSTRA
		fileira.add_child(moldura)
		var cor := ColorRect.new()
		cor.set_anchors_preset(Control.PRESET_FULL_RECT)
		cor.offset_left = MOLDURA
		cor.offset_top = MOLDURA
		cor.offset_right = -MOLDURA
		cor.offset_bottom = -MOLDURA
		moldura.add_child(cor)
		amostras.append(cor)

	var seta := UiIcon.new(&"chevron", 36.0)
	seta.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	linha.add_child(seta)

	for node: Control in find_children("*", "Control", true, false):
		node.mouse_filter = Control.MOUSE_FILTER_IGNORE

func _ready() -> void:
	draw.connect(_afundar)
	ColorSchemeSettings.scheme_changed.connect(func(_id: String): atualizar())
	atualizar()

## O nome da paleta ativa, como a fala o diz.
func paleta() -> String:
	if ColorSchemeSettings.scheme_id == ColorSchemeSettings.CUSTOM_ID:
		return PERSONALIZADO
	return ColorSchemes.display_name(ColorSchemeSettings.scheme_id)

func atualizar() -> void:
	paleta_lbl.text = paleta()
	var chaves := NoteMapping.NOTES.keys()
	for i in NOTAS.size():
		var chave: String = chaves.filter(
			func(k: String): return NoteMapping.label_for(k) == NOTAS[i])[0]
		amostras[i].color = NoteMapping.color_for(chave)

## Apertado, o que está no cartão desce com ele.
func _afundar() -> void:
	var apertado := get_draw_mode() == DRAW_PRESSED or get_draw_mode() == DRAW_HOVER_PRESSED
	_miolo.position.y = AFUNDA if apertado else 0.0
