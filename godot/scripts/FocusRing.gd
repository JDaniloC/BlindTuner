extends StyleBox
## Anel de foco em duas cores: âmbar por fora do contorno e um filete de tinta
## por fora do âmbar, para aparecer sobre papel e sobre escuro. StyleBoxFlat tem
## uma cor de borda só, por isso o desenho é próprio.

## Quanto o anel passa do controle (as duas camadas). Uma rolagem precisa reservar isto.
const OUTSET := 8

@export var ring_color := Color("#ffd27a")
@export var ring_px := 6
@export var filet_color := Color("#1a120c")
@export var filet_px := 2
@export var radius := 16
## Segmentos por canto: um anel redondo grande pede mais que o padrão.
@export var corner_detail := 8

var _layer := StyleBoxFlat.new()

## De dentro para fora. A varredura de contraste lê daqui.
func ring_layers() -> Array:
	return [{"color": ring_color, "px": ring_px}, {"color": filet_color, "px": filet_px}]

func _draw(canvas_item: RID, rect: Rect2) -> void:
	_layer.draw_center = false
	_layer.corner_detail = corner_detail
	var grow := 0
	for layer in ring_layers():
		grow += layer.px
		_layer.border_color = layer.color
		_layer.set_border_width_all(layer.px)
		_layer.set_corner_radius_all(radius + grow)
		_layer.draw(canvas_item, rect.grow(grow))
