extends "res://scripts/TouchButton.gd"
## As cinco marcas da confiança, debaixo do rosto do Arthur: um cartão escuro que fica atrás
## do retrato. O alvo pega o rosto e as marcas, e tocar diz a confiança por extenso.
## Sem class_name (usar por preload).

const Confianca := preload("res://scripts/Confianca.gd")
const HudPalette := preload("res://scripts/HudPalette.gd")
const FocusRing := preload("res://scripts/FocusRing.gd")

## O medalhão ocupa os 96 de cima; as marcas ficam no que sobra do cartão.
const MARCAS_Y := 104.0
const MARCA := Vector2(14, 28)
const VAO := 4.0

var valor := Confianca.MAXIMO

func _init() -> void:
	name = "MedidorDeConfianca"
	# Cartão cheio: o anel de foco e as marcas se leem sobre qualquer cenário.
	var cartao := StyleBoxFlat.new()
	cartao.bg_color = HudPalette.NIGHT
	cartao.border_color = HudPalette.PAPER
	cartao.set_border_width_all(2)
	cartao.set_corner_radius_all(16)
	for estado in ["normal", "hover", "pressed", "hover_pressed", "disabled"]:
		add_theme_stylebox_override(estado, cartao)
	var anel := FocusRing.new()
	anel.radius = 16
	add_theme_stylebox_override("focus", anel)
	pressed.connect(func(): AccessibleAnnouncer.announce("focus", frase()))

func set_valor(novo: int) -> void:
	valor = novo
	tooltip_text = frase()
	queue_redraw()

func frase() -> String:
	return "Confiança do Arthur: %s, %d de %d." % [Confianca.humor(valor), valor, Confianca.MAXIMO]

## Cheia é âmbar; vazia é só o contorno de papel.
func _draw() -> void:
	var largura := Confianca.MAXIMO * MARCA.x + (Confianca.MAXIMO - 1) * VAO
	var canto := Vector2(floorf((size.x - largura) * 0.5), MARCAS_Y)
	for i in range(Confianca.MAXIMO):
		var marca := Rect2(canto + Vector2(i * (MARCA.x + VAO), 0), MARCA)
		if i < valor:
			draw_rect(marca, HudPalette.AMBER)
		else:
			draw_rect(marca.grow(-1.0), HudPalette.SOFT_PAPER, false, 2.0)
