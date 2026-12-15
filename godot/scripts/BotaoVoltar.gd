extends Button
## O Voltar redondo dos menus: um círculo de papel no canto de cima, com a seta desenhada
## sobre a palavra. Quem o usa decide para onde ele leva. Sem class_name (usar por preload).

const UiIcon := preload("res://scripts/UiIcon.gd")
const LADO := 96.0
const CANTO := Vector2(16, 16)
const SETA := 34.0
const SETA_Y := 9.0

func _init() -> void:
	text = "Voltar"
	theme_type_variation = &"BotaoVoltar"
	position = CANTO
	custom_minimum_size = Vector2(LADO, LADO)
	size = custom_minimum_size
	var seta := UiIcon.new(&"voltar", SETA)
	seta.position = Vector2((LADO - SETA) / 2.0, SETA_Y)
	add_child(seta)

func _ready() -> void:
	# Ao entrar na tela ele é medido ainda com a caixa comum, e um Control não encolhe sozinho.
	reset_size()
	focus_entered.connect(func(): AccessibleAnnouncer.announce("focus", "Voltar. Botão."))
