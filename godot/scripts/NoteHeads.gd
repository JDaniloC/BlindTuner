extends Control
## As cabeças de nota da pílula, uma por nota da melodia: a feita é cheia, a da vez leva um
## aro, a que falta é vazada. Desenhadas em código: a fonte do motor não traz essas figuras.

const MAX_STEP := 18.0
## Do centro da primeira cabeça à borda: onde o aro da vez cabe.
const EDGE := 13.0
const RING_RADIUS := 12.0
const RING_WIDTH := 2.5
const HOLLOW_WIDTH := 2.4
const DONE_RADII := Vector2(7.0, 5.3)
const NOW_RADII := Vector2(8.5, 6.4)
const TODO_RADII := Vector2(6.4, 4.8)
const TILT := deg_to_rad(-22.0)
const POINTS := 24

var total := 0
## Índice da nota da vez; -1 antes da primeira.
var current := -1
var ink := Color.BLACK
var paper := Color.WHITE

func _ready() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE

func show_heads(notes: int, now: int) -> void:
	total = notes
	current = now
	queue_redraw()

func set_colors(ink_color: Color, paper_color: Color) -> void:
	ink = ink_color
	paper = paper_color
	queue_redraw()

## Distância entre os centros: 18, ou o que couber na largura.
func step() -> float:
	if total <= 1:
		return MAX_STEP
	return minf(MAX_STEP, (size.x - 2.0 * EDGE) / float(total - 1))

func drawn_width() -> float:
	return 0.0 if total == 0 else 2.0 * EDGE + step() * float(total - 1)

func _draw() -> void:
	var distance := step()
	for i in range(total):
		var center := Vector2(EDGE + float(i) * distance, size.y * 0.5)
		if i == current:
			draw_arc(center, RING_RADIUS, 0.0, TAU, 40, ink, RING_WIDTH, true)
			_head(center, NOW_RADII, ink, 1.0)
		elif i < current:
			_head(center, DONE_RADII, ink, 1.0)
		else:
			_head(center, TODO_RADII, paper, HOLLOW_WIDTH)

## Elipse inclinada, como a cabeça de uma nota; o contorno em tinta também suaviza a borda.
func _head(center: Vector2, radii: Vector2, fill: Color, outline: float) -> void:
	var points := PackedVector2Array()
	for k in range(POINTS):
		var angle := TAU * float(k) / float(POINTS)
		points.append(center + Vector2(cos(angle) * radii.x, sin(angle) * radii.y).rotated(TILT))
	draw_colored_polygon(points, fill)
	points.append(points[0])
	draw_polyline(points, ink, outline, true)
