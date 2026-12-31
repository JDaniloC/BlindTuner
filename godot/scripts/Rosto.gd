extends Control
## O busto de quem está na conversa: o retrato, ou um vulto com a inicial enquanto a arte
## não chega. O tamanho é o Palco quem dá.

const Fala := preload("res://scripts/Fala.gd")

const VULTO := Color("#5a5266")
const LETRA := Color("#f5efe4")

var quem := ""
var expressao := ""
var textura: Texture2D = null
## A arte olha para a esquerda (ou de frente): quem fica à esquerda na tela é espelhado.
var espelhado := false

func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST

func mostrar(nome: String, qual: String) -> void:
	quem = nome
	expressao = qual
	textura = Fala.retrato(nome, qual)
	queue_redraw()

## O desenho ampliado em passos de meio (2x, 2,5x, 3x…), o mais perto de `largura` cuja
## figura não passe de `altura_max` (o vazio acima da cabeça não conta).
func medida(largura: float, altura_max: float) -> Vector2:
	if textura == null:
		return Vector2.ONE * minf(largura * 0.9, altura_max)
	var arte := textura.get_size()
	var figura := arte.y - textura.get_image().get_used_rect().position.y
	var vezes := maxf(1.0, snappedf(largura / arte.x, 0.5))
	while vezes > 1.0 and figura * vezes > altura_max:
		vezes -= 0.5
	return arte * vezes

## Onde a figura desenhada fica dentro do retrato, que tem margem vazia em volta.
func figura() -> Rect2:
	if textura == null:
		return Rect2(Vector2.ZERO, size)
	var usado := Rect2(textura.get_image().get_used_rect())
	if espelhado:
		usado.position.x = textura.get_width() - usado.end.x
	var escala := size / textura.get_size()
	return Rect2(usado.position * escala, usado.size * escala)

func _draw() -> void:
	if textura != null:
		if espelhado:
			draw_set_transform(Vector2(size.x, 0), 0.0, Vector2(-1, 1))
		draw_texture_rect(textura, Rect2(Vector2.ZERO, size), false)
		return
	var ombros := StyleBoxFlat.new()
	ombros.bg_color = VULTO
	ombros.corner_radius_top_left = int(size.x * 0.34)
	ombros.corner_radius_top_right = int(size.x * 0.34)
	draw_style_box(ombros, Rect2(size.x * 0.1, size.y * 0.56, size.x * 0.8, size.y * 0.44))
	draw_circle(Vector2(size.x / 2.0, size.y * 0.34), size.x * 0.22, VULTO)
	var fonte := get_theme_default_font()
	var inicial := quem.right(quem.length() - quem.rfind(" ") - 1).left(1)
	var corpo := int(size.x * 0.24)
	draw_string(fonte, Vector2(0, size.y * 0.34 + corpo * 0.36), inicial,
		HORIZONTAL_ALIGNMENT_CENTER, size.x, corpo, LETRA)
