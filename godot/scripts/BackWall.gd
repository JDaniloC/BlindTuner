extends RefCounted
## Parede do fundo: um plano alto na aresta da casa que dá para a sala, com lambri,
## topo e, onde houver, janela ou porta. Nunca tapa ninguém, porque a casa do fundo é
## a mais alta da sua coluna na tela. Sem `class_name`, como PipelineAssets.

const HEIGHT := 84
const WAINSCOT := 26.0
const CAP := Vector2(8, 4)

## Desenha em `node` (no centro da casa). `side`: "y" para a fileira y == 0 (face virada
## para baixo e à esquerda) e "x" para a coluna x == 0 (para baixo e à direita).
static func draw(node: Node2D, side: String, colors: Array, opening: String) -> void:
	var a := Vector2(-32, 0) if side == "y" else Vector2(0, 16)
	var b := Vector2(0, 16) if side == "y" else Vector2(32, 0)
	var back := Vector2(CAP.x, -CAP.y) if side == "y" else Vector2(-CAP.x, -CAP.y)
	var shade := 0.0 if side == "y" else 0.2
	var wall: Color = colors[0].darkened(shade)
	var wood: Color = colors[1].darkened(shade)

	_quad(node, a, b, 0.0, 1.0, 0.0, HEIGHT, wall)
	for stripe in [0.25, 0.75]:
		_quad(node, a, b, stripe - 0.04, stripe + 0.04, WAINSCOT, HEIGHT - 6.0, wall.darkened(0.07))
	_quad(node, a, b, 0.0, 1.0, 0.0, WAINSCOT, wood)
	_quad(node, a, b, 0.0, 1.0, WAINSCOT, WAINSCOT + 3.0, wood.lightened(0.22))
	_quad(node, a, b, 0.0, 1.0, 0.0, 4.0, wood.darkened(0.35))
	_quad(node, a, b, 0.0, 1.0, HEIGHT - 6.0, HEIGHT - 3.0, wall.lightened(0.18))

	if opening == "janela":
		var frame := colors[1].lightened(0.3) as Color
		_quad(node, a, b, 0.14, 0.86, 34.0, 72.0, frame.darkened(shade))
		_quad(node, a, b, 0.22, 0.78, 38.0, 68.0, Color("#F2C879").darkened(shade))
		_quad(node, a, b, 0.48, 0.52, 38.0, 68.0, frame.darkened(shade + 0.1))
		_quad(node, a, b, 0.22, 0.78, 52.0, 55.0, frame.darkened(shade + 0.1))
	elif opening == "porta":
		_quad(node, a, b, 0.08, 0.92, 0.0, 70.0, wood.darkened(0.45))
		_quad(node, a, b, 0.16, 0.84, 0.0, 66.0, wood.lightened(0.1))
		_quad(node, a, b, 0.24, 0.76, 36.0, 60.0, wood.darkened(0.12))
		_quad(node, a, b, 0.24, 0.76, 6.0, 28.0, wood.darkened(0.12))
		_quad(node, a, b, 0.70, 0.78, 30.0, 34.0, Color("#E8C15A"))

	var top := Vector2(0, -HEIGHT)
	_face(node, [a + top, b + top, b + top + back, a + top + back], colors[1].darkened(0.25))

## Faixa da face entre as frações `u0`..`u1` da aresta e as alturas `h0`..`h1`.
static func _quad(node: Node2D, a: Vector2, b: Vector2, u0: float, u1: float,
		h0: float, h1: float, color: Color) -> void:
	_face(node, [a.lerp(b, u0) - Vector2(0, h0), a.lerp(b, u1) - Vector2(0, h0),
		a.lerp(b, u1) - Vector2(0, h1), a.lerp(b, u0) - Vector2(0, h1)], color)

static func _face(node: Node2D, points: Array, color: Color) -> void:
	var face := Polygon2D.new()
	face.polygon = PackedVector2Array(points)
	face.color = color
	node.add_child(face)
