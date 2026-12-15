extends PanelContainer
## O eco da fatia: durante o arrasto, repete acima da roda o que a fatia sob o polegar
## mostra, porque o dedo a cobre. Com nomes, o chip da cor com a seta e o nome; só com cor
## (Ato II), o chip com a seta; sem cor nem nome, não aparece. Não recebe toque.

const HudPalette := preload("res://scripts/HudPalette.gd")
const ColorDistance := preload("res://scripts/ColorDistance.gd")
const ActionIconScript := preload("res://scripts/ActionIcon.gd")

const CHIP_SIDE := 34.0
const ARROW_SIDE := 22.0
const PADDING := 14
const GAP := 10

var _chip: Panel
var _arrow: Control
var _name: Label
var _chip_box := StyleBoxFlat.new()
var _night := false

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", GAP)
	add_child(row)

	_chip = Panel.new()
	_chip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_chip.custom_minimum_size = Vector2.ONE * CHIP_SIDE
	_chip.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_chip_box.set_border_width_all(3)
	_chip_box.set_corner_radius_all(5)
	_chip.add_theme_stylebox_override("panel", _chip_box)
	row.add_child(_chip)

	_arrow = ActionIconScript.new()
	_arrow.frac = 1.0
	_chip.add_child(_arrow)
	_arrow.position = Vector2.ONE * (CHIP_SIDE - ARROW_SIDE) * 0.5
	_arrow.size = Vector2.ONE * ARROW_SIDE

	_name = Label.new()
	_name.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_name.theme_type_variation = &"TituloCartao"
	_name.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(_name)
	_paint()
	visible = false

## `note_key` "" é nenhuma fatia sob o dedo. `with_color` e `with_name`: o que a fatia mostra.
func show_slice(note_key: String, with_color: bool, with_name: bool) -> void:
	if note_key == "" or not with_color:
		visible = false
		return
	var color: Color = NoteMapping.color_for(note_key)
	_chip_box.bg_color = color
	_arrow.set_note(note_key)
	_arrow.set_tint(ColorDistance.icon_tint_for(color))
	_name.text = NoteMapping.label_for(note_key) if with_name else ""
	_name.visible = with_name
	visible = true

## Atos II e III: escurece junto com o resto do HUD.
func set_night(night: bool) -> void:
	_night = night
	_paint()

func _paint() -> void:
	var ink: Color = HudPalette.PAPER if _night else HudPalette.INK
	var box := StyleBoxFlat.new()
	box.bg_color = HudPalette.NIGHT if _night else HudPalette.PAPER
	box.border_color = ink
	box.set_border_width_all(3)
	box.set_corner_radius_all(28)
	box.corner_detail = 16
	box.content_margin_left = PADDING
	box.content_margin_right = PADDING
	# Sem isto as margens seriam a borda, e o nome de 40 passaria dos 56 de altura.
	box.content_margin_top = 0
	box.content_margin_bottom = 0
	if not _night:
		box.shadow_color = Color(HudPalette.INK, 0.4)
		box.shadow_size = 1
		box.shadow_offset = Vector2(0, 4)
	add_theme_stylebox_override("panel", box)
	_chip_box.border_color = ink
	_name.add_theme_color_override("font_color", ink)
