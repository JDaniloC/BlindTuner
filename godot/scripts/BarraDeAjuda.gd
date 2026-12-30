extends Control
## A fileira da ajuda, acima dos controles: ouvir a frase, a dica da Helena e o passo. Cada
## botão tem lugar fixo, para o dedo achá-lo sem olhar. Sem class_name (usar por preload).

const TouchButton := preload("res://scripts/TouchButton.gd")

const VAO := 12.0
## A margem curta dos botões: duas linhas de 32 cabem na fileira, também ao lado do braço.
const MARGEM := Vector2(6, 4)
## O passo é o mais largo: é o que confirma.
const PESOS := [1.0, 1.0, 1.4]
const OUVIR := "Ouvir a\nfrase"
const PARAR := "Parar"

var frase_btn: Button
var dica_btn: Button
var passo_btn: Button

func _init() -> void:
	name = "BarraDeAjuda"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	frase_btn = _botao(OUVIR, &"BotaoSecundario")
	dica_btn = _botao("Dica da\nHelena", &"BotaoSecundario")
	passo_btn = _botao("Dar o\npasso", &"BotaoPrincipalNoturno")
	dica_btn.visible = false
	passo_btn.visible = false
	resized.connect(_arrumar)

func _botao(texto: String, variacao: StringName) -> Button:
	var botao: Button = TouchButton.new()
	botao.text = texto
	botao.theme_type_variation = variacao
	botao.add_theme_font_size_override("font_size", 32)
	botao.add_theme_constant_override("line_spacing", -2)
	add_child(botao)
	return botao

func _arrumar() -> void:
	var livre := size.x - VAO * (PESOS.size() - 1)
	var total := 0.0
	for peso: float in PESOS:
		total += peso
	var x := 0.0
	var botoes := [frase_btn, dica_btn, passo_btn]
	for i in botoes.size():
		var botao: Button = botoes[i]
		botao.position = Vector2(x, 0)
		botao.size = Vector2(floorf(livre * PESOS[i] / total), size.y)
		x += botao.size.x + VAO

func _ready() -> void:
	for botao: Button in [frase_btn, dica_btn, passo_btn]:
		_enxugar(botao)

## À noite o papel dos dois de apoio escurece; o passo é âmbar nos dois.
func set_night(night: bool) -> void:
	for botao: Button in [frase_btn, dica_btn]:
		botao.theme_type_variation = &"BotaoNoturno" if night else &"BotaoSecundario"
		if is_node_ready():
			_enxugar(botao)

## As caixas do tema, com a margem curta: duas linhas cabem nos 104 da fileira.
func _enxugar(botao: Button) -> void:
	for estado in ["normal", "hover", "pressed", "hover_pressed", "disabled"]:
		botao.remove_theme_stylebox_override(estado)
		var caixa := botao.get_theme_stylebox(estado).duplicate() as StyleBox
		# O afundar do apertado é a diferença entre a margem de cima e a de baixo.
		var afunda := (caixa.content_margin_top - caixa.content_margin_bottom) * 0.5
		caixa.content_margin_left = MARGEM.x
		caixa.content_margin_right = MARGEM.x
		caixa.content_margin_top = MARGEM.y + afunda
		caixa.content_margin_bottom = MARGEM.y - afunda
		botao.add_theme_stylebox_override(estado, caixa)

## `na_vez`: é a vez do jogador. A dica e o passo só existem no teste.
func mostrar(na_vez: bool, testando: bool, tem_dica: bool, ouvindo: bool) -> void:
	frase_btn.text = PARAR if ouvindo else OUVIR
	frase_btn.disabled = not na_vez
	dica_btn.visible = testando and tem_dica
	dica_btn.disabled = ouvindo
	passo_btn.visible = testando
	passo_btn.disabled = ouvindo
