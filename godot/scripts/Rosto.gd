extends Control
## O rosto de quem fala: o retrato, ou um provisório com a inicial enquanto a arte não chega.

const Fala := preload("res://scripts/Fala.gd")

const LADO := 192.0
const FUNDO := Color("#f5efe4")
const TINTA := Color("#241c16")
const MOLDURA := 4.0

var quem := ""
var expressao := ""
var textura: Texture2D = null

func _init() -> void:
	custom_minimum_size = Vector2.ONE * LADO
	size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	size_flags_vertical = Control.SIZE_SHRINK_CENTER
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST

func mostrar(nome: String, qual: String) -> void:
	quem = nome
	expressao = qual
	textura = Fala.retrato(nome, qual)
	queue_redraw()

func _draw() -> void:
	var area := Rect2(Vector2.ZERO, size)
	draw_rect(area, FUNDO)
	if textura != null:
		draw_texture_rect(textura, area.grow(-MOLDURA), false)
	else:
		var fonte := get_theme_default_font()
		var letra := quem.right(quem.length() - quem.rfind(" ") - 1).left(1)
		draw_string(fonte, Vector2(0, size.y / 2 + 36), letra, HORIZONTAL_ALIGNMENT_CENTER, size.x, 100, TINTA)
	draw_rect(area, TINTA, false, MOLDURA)
