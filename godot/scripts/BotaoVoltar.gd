extends Button
## O Voltar redondo dos menus: um círculo de papel no canto de cima, na grade de 48 dos menus, com
## a seta desenhada sobre a palavra. Quem o usa decide para onde ele leva. Sem class_name (usar por
## preload).
##
## A palavra e a seta ficam longe da borda curva (14 px ou mais de tinta até a borda), e é o disco
## que cresce quando falta folga, não a letra que encolhe. O diâmetro, a posição da palavra e o
## contorno de papel estão no gerador do tema (VOLTAR_DIAMETRO em build_ui_theme.gd).

const UiIcon := preload("res://scripts/UiIcon.gd")
## Escalares, para quem monta a tela (MolduraEscura) derivar o título e o primeiro bloco sem
## precisar de uma expressão constante com Vector2.
const LADO := 108.0
const CANTO_X := 48.0
const CANTO_Y := 16.0
const CANTO := Vector2(CANTO_X, CANTO_Y)
const SETA := 34.0
## Onde a seta começa, contado do topo do disco: 28 acima da palavra (que começa a 40 do topo, ver
## VOLTAR_PALAVRA_EM no gerador do tema), com a tinta dela a 6 px da palavra.
const SETA_Y := 12.0
## Quanto o desenho desce no toque (é o SINK do tema): a seta acompanha a palavra.
const AFUNDA := 4.0

var _seta: Control

func _init() -> void:
	text = "Voltar"
	theme_type_variation = &"BotaoVoltar"
	position = CANTO
	custom_minimum_size = Vector2(LADO, LADO)
	size = custom_minimum_size
	_seta = UiIcon.new(&"voltar", SETA)
	_seta.position = Vector2((LADO - SETA) / 2.0, SETA_Y)
	add_child(_seta)

func _ready() -> void:
	# Ao entrar na tela ele é medido ainda com a caixa comum, e um Control não encolhe sozinho.
	reset_size()
	# A palavra desce pela margem do tema; a seta é filha, e só desce se alguém a levar.
	draw.connect(_acompanhar_o_aperto)
	focus_entered.connect(func(): AccessibleAnnouncer.announce("focus", "Voltar. Botão."))

func _acompanhar_o_aperto() -> void:
	var apertado: bool = get_draw_mode() in [DRAW_PRESSED, DRAW_HOVER_PRESSED]
	_seta.position.y = SETA_Y + (AFUNDA if apertado else 0.0)
