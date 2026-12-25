extends Control
## Ícone dos menus, desenhado em código numa caixa de 48x48: os traços são os das maquetes.
## Dentro de um Button acompanha a cor da letra do estado e redesenha com ele; fora, usa
## `cor`. Nunca pega toque. Sem class_name (usar por preload).

const SpeakerGlyph := preload("res://scripts/SpeakerGlyph.gd")

const GLIFOS: Array[StringName] = [&"play", &"chevron", &"chevron_baixo", &"voltar", &"estrela",
	&"estrela_vazia", &"check", &"cadeado", &"falante", &"sair", &"recomecar", &"tela",
	&"menos", &"mais", &"piano", &"violino", &"violoncelo", &"flauta", &"violao"]

## Estado de desenho do botão -> item de tema da cor da letra.
const COR_DA_LETRA := {
	"normal": "font_color", "hover": "font_hover_color", "pressed": "font_pressed_color",
	"hover_pressed": "font_hover_pressed_color", "focus": "font_focus_color",
	"disabled": "font_disabled_color",
}

var glifo: StringName = &"play":
	set(value):
		glifo = value
		queue_redraw()
## Cor fora de um botão.
var cor := Color("#1a120c"):
	set(value):
		cor = value
		queue_redraw()

## Cor por baixo do desenho, fora de um botão: é com ela que os instrumentos têm teclas e furos.
var fundo := Color("#f5efe4")

var _botao: BaseButton

func _init(nome: StringName = &"play", lado := 48.0) -> void:
	glifo = nome
	custom_minimum_size = Vector2(lado, lado)
	size = custom_minimum_size
	mouse_filter = Control.MOUSE_FILTER_IGNORE

func _notification(what: int) -> void:
	if what == NOTIFICATION_ENTER_TREE:
		var node := get_parent()
		while node != null and not node is BaseButton:
			node = node.get_parent()
		_botao = node
		if _botao != null:
			_botao.draw.connect(queue_redraw)
	elif what == NOTIFICATION_EXIT_TREE and _botao != null:
		_botao.draw.disconnect(queue_redraw)
		_botao = null

## O nome do estado em que o botão está sendo desenhado.
static func estado_de(botao: BaseButton) -> String:
	match botao.get_draw_mode():
		BaseButton.DRAW_DISABLED:
			return "disabled"
		BaseButton.DRAW_PRESSED:
			return "pressed"
		BaseButton.DRAW_HOVER_PRESSED:
			return "hover_pressed"
		BaseButton.DRAW_HOVER:
			return "hover"
	return "focus" if botao.has_focus() else "normal"

static func cor_do_botao(botao: BaseButton, estado: String) -> Color:
	return botao.get_theme_color(COR_DA_LETRA[estado])

func cor_no_estado(estado: String) -> Color:
	return cor if _botao == null else cor_do_botao(_botao, estado)

func cor_atual() -> Color:
	return cor if _botao == null else cor_do_botao(_botao, estado_de(_botao))

## O corpo do botão no estado de agora (o do foco é só o anel: por baixo está o normal).
func fundo_atual() -> Color:
	if _botao == null:
		return fundo
	var estado := estado_de(_botao)
	var caixa := _botao.get_theme_stylebox("normal" if estado == "focus" else estado) as StyleBoxFlat
	return fundo if caixa == null else caixa.bg_color

func _draw() -> void:
	var tinta := cor_atual()
	if glifo == &"falante":
		SpeakerGlyph.draw(self, Rect2(Vector2.ZERO, size), tinta)
		return
	draw_set_transform(Vector2.ZERO, 0.0, size / 48.0)
	match glifo:
		&"play":
			var triangle := PackedVector2Array([Vector2(14, 8), Vector2(40, 24), Vector2(14, 40)])
			draw_colored_polygon(triangle, tinta)
			_traco([triangle[0], triangle[1], triangle[2], triangle[0]], 1.0, tinta)
		&"chevron":
			_traco([Vector2(17, 9), Vector2(32, 24), Vector2(17, 39)], 5.0, tinta)
		&"chevron_baixo":
			_traco([Vector2(9, 17), Vector2(24, 32), Vector2(39, 17)], 5.0, tinta)
		&"voltar":
			_traco([Vector2(30, 9), Vector2(15, 24), Vector2(30, 39)], 5.0, tinta)
		&"check":
			_traco([Vector2(9, 25), Vector2(19, 35), Vector2(39, 14)], 5.5, tinta)
		&"estrela":
			var star := _estrela()
			draw_colored_polygon(star, tinta)
			_traco(_fechado(star), 3.0, tinta)
		&"estrela_vazia":
			_traco(_fechado(_estrela()), 3.0, tinta)
		&"cadeado":
			draw_colored_polygon(_retangulo(Rect2(9, 21, 30, 22), 4.0), tinta)
			draw_arc(Vector2(24, 15), 9.0, PI, TAU, 24, tinta, 4.5, true)
			_traco([Vector2(15, 15), Vector2(15, 21)], 4.5, tinta)
			_traco([Vector2(33, 15), Vector2(33, 21)], 4.5, tinta)
		&"sair":
			_traco([Vector2(20, 8), Vector2(9, 8), Vector2(9, 40), Vector2(20, 40)], 4.5, tinta)
			_traco([Vector2(19, 24), Vector2(41, 24)], 4.5, tinta)
			_traco([Vector2(33, 15), Vector2(42, 24), Vector2(33, 33)], 4.5, tinta)
		&"recomecar":
			draw_arc(Vector2(24, 24), 14.0, 0.0, deg_to_rad(315.0), 32, tinta, 4.5, true)
			draw_circle(Vector2(38, 24), 2.25, tinta, true, -1.0, true)
			_traco([Vector2(36, 6), Vector2(36, 16), Vector2(26, 16)], 4.5, tinta)
		&"menos":
			_traco([Vector2(9, 24), Vector2(39, 24)], 6.0, tinta)
		&"mais":
			_traco([Vector2(9, 24), Vector2(39, 24)], 6.0, tinta)
			_traco([Vector2(24, 9), Vector2(24, 39)], 6.0, tinta)
		&"tela":
			_traco(_fechado(_retangulo(Rect2(12, 5, 22, 38), 4.0)), 4.0, tinta)
			_traco([Vector2(26, 24), Vector2(44, 24)], 4.0, tinta)
			_traco([Vector2(38, 18), Vector2(44, 24), Vector2(38, 30)], 4.0, tinta)
		&"piano":
			draw_rect(Rect2(3, 9, 42, 31), tinta)
			for i in 5:
				draw_rect(Rect2(6.2 + i * 7.3, 17, 5.9, 20), fundo_atual())
			for x: float in [12.2, 19.5, 34.1]:
				draw_rect(Rect2(x - 2.4, 17, 4.8, 12), tinta)
		&"violino":
			# Deitado, com o arco ao lado (nunca por cima: riscado parece "desligado").
			_girar(45.0, 0.98)
			_instrumento_de_arco(tinta)
			draw_set_transform(Vector2.ZERO, 0.0, size / 48.0)
			_traco([Vector2(25, 46), Vector2(46, 25)], 2.8, tinta)
			_traco([Vector2(26.5, 47.5), Vector2(23.5, 44.5)], 3.4, tinta)
		&"violoncelo":
			# Em pé, com o espigão e o arco em pé ao lado.
			draw_set_transform(Vector2(-0.07 * size.x, 0.0), 0.0, size / 48.0)
			_instrumento_de_arco(tinta)
			_traco([Vector2(24, 43), Vector2(24, 48)], 2.6, tinta)
			_traco([Vector2(43, 8), Vector2(43, 44)], 2.6, tinta)
			draw_rect(Rect2(41, 40, 4, 5), tinta)
		&"violao":
			_girar(-38.0, 1.04)
			draw_rect(Rect2(22, 3, 4, 19), tinta)
			draw_rect(Rect2(20, 0, 8, 8), tinta)
			draw_circle(Vector2(24, 23), 9.0, tinta, true, -1.0, true)
			draw_circle(Vector2(24, 35), 12.5, tinta, true, -1.0, true)
			draw_circle(Vector2(24, 28.5), 4.6, fundo_atual(), true, -1.0, true)
			draw_rect(Rect2(18.5, 39, 11, 2.6), fundo_atual())
		&"flauta":
			_girar(-30.0, 1.0)
			_traco([Vector2(2, 24), Vector2(46, 24)], 9.0, tinta)
			draw_circle(Vector2(8, 24), 2.6, fundo_atual(), true, -1.0, true)
			for i in 5:
				draw_circle(Vector2(19 + i * 5.6, 24), 1.8, fundo_atual(), true, -1.0, true)

## Gira o desenho em torno do meio da caixa de 48.
func _girar(graus: float, escala: float) -> void:
	var meio := Vector2(24, 24)
	draw_set_transform_matrix(Transform2D(0.0, size / 48.0, 0.0, Vector2.ZERO)
		* Transform2D(deg_to_rad(graus), Vector2.ONE * escala, 0.0, meio)
		* Transform2D(0.0, -meio))

## Violino e violoncelo: voluta, cravelhas, braço, o corpo acinturado, os dois efes e o cavalete.
func _instrumento_de_arco(tinta: Color) -> void:
	draw_rect(Rect2(22, 3, 4, 14), tinta)
	draw_circle(Vector2(24, 3.5), 3.0, tinta, true, -1.0, true)
	draw_rect(Rect2(17.5, 6, 13, 2.2), tinta)
	draw_rect(Rect2(17.5, 10.5, 13, 2.2), tinta)
	# Meio corpo, do ombro à base; o outro lado é o espelho.
	var direita: Array[Vector2] = [Vector2(30, 16.5), Vector2(33.5, 19), Vector2(34, 23),
		Vector2(31, 26.5), Vector2(31, 29.5), Vector2(35.5, 32.5), Vector2(36.5, 38), Vector2(33, 43)]
	var corpo := PackedVector2Array([Vector2(24, 15)])
	corpo.append_array(PackedVector2Array(direita))
	corpo.append(Vector2(24, 44.5))
	for i in range(direita.size() - 1, -1, -1):
		corpo.append(Vector2(48 - direita[i].x, direita[i].y))
	draw_colored_polygon(corpo, tinta)
	var vazio := fundo_atual()
	draw_line(Vector2(19, 31), Vector2(19, 38), vazio, 1.4, true)
	draw_line(Vector2(29, 31), Vector2(29, 38), vazio, 1.4, true)
	draw_line(Vector2(21.5, 34.5), Vector2(26.5, 34.5), vazio, 1.6, true)

## Linha quebrada de pontas e cantos redondos.
func _traco(pontos: Variant, largura: float, tinta: Color) -> void:
	var line := PackedVector2Array(pontos)
	draw_polyline(line, tinta, largura, true)
	for point in line:
		draw_circle(point, largura * 0.5, tinta, true, -1.0, true)

static func _fechado(pontos: PackedVector2Array) -> PackedVector2Array:
	var out := pontos.duplicate()
	out.append(pontos[0])
	return out

## Cinco pontas: raio 22 por fora, 9,5 por dentro, centro em (24, 25).
static func _estrela() -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in 10:
		var radius := 22.0 if i % 2 == 0 else 9.5
		out.append(Vector2(24, 25) + Vector2.from_angle(deg_to_rad(-90.0 + i * 36.0)) * radius)
	return out

static func _retangulo(rect: Rect2, raio: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	# Os quatro cantos, no sentido do relógio a partir do de cima à direita.
	for corner: Array in [[Vector2(rect.end.x - raio, rect.position.y + raio), -90.0],
			[rect.end - Vector2(raio, raio), 0.0],
			[Vector2(rect.position.x + raio, rect.end.y - raio), 90.0],
			[rect.position + Vector2(raio, raio), 180.0]]:
		for k in 5:
			var angle := deg_to_rad(float(corner[1]) + k * 22.5)
			out.append(corner[0] + Vector2.from_angle(angle) * raio)
	return out
