extends Control
## A prévia do editor de cor: uma fatia de 45 graus da roda, na cor escolhida, com contorno de
## tinta, apontando para cima. Sem class_name (usar por preload).

const ABERTURA := 45.0
const ESPESSURA := 4.0
## O raio de dentro da roda, em fração do de fora.
const MIOLO := 0.35
const PASSOS := 16

var color := Color.WHITE:
	set(value):
		color = value
		queue_redraw()
var contorno := Color(0.12, 0.10, 0.09)

func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	resized.connect(queue_redraw)

func _draw() -> void:
	var meia := deg_to_rad(ABERTURA / 2.0)
	# De altura a fatia ocupa do topo do arco de fora às pontas do de dentro.
	var altura_por_raio := 1.0 - MIOLO * cos(meia)
	var raio := minf((size.y - 2.0 * ESPESSURA) / altura_por_raio,
		(size.x - 2.0 * ESPESSURA) / (2.0 * sin(meia)))
	if raio <= 0.0:
		return
	var centro := Vector2(size.x / 2.0, (size.y - raio * altura_por_raio) / 2.0 + raio)
	var volta := PackedVector2Array()
	for i in PASSOS + 1:
		volta.append(centro + Vector2.from_angle(-PI / 2.0 - meia + 2.0 * meia * i / PASSOS) * raio)
	for i in PASSOS + 1:
		volta.append(centro + Vector2.from_angle(-PI / 2.0 + meia - 2.0 * meia * i / PASSOS)
			* raio * MIOLO)
	draw_colored_polygon(volta, color)
	volta.append(volta[0])
	draw_polyline(volta, contorno, ESPESSURA, true)
