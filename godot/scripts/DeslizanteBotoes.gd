extends VBoxContainer
## Um valor de 0 a 100%: o nome e o número em cima; embaixo, menos, o trilho e mais. Os botões
## andam 10% e o arrasto 5%. Os sinais dos botões são desenhados, porque a fonte não os
## garante. Quem o usa liga-se em `deslizante.value_changed`. Sem class_name (usar por preload).

const UiIcon := preload("res://scripts/UiIcon.gd")
const LADO := 96.0
const SINAL := 40.0
const PASSO_BOTAO := 0.10
const PASSO_TRILHO := 0.05

var nome := ""
var rotulo_lbl: Label
var valor_lbl: Label
var deslizante: HSlider
var menos: Button
var mais: Button

func _init(rotulo := "") -> void:
	nome = rotulo
	add_theme_constant_override("separation", 10)

	var cabecalho := HBoxContainer.new()
	add_child(cabecalho)
	rotulo_lbl = Label.new()
	rotulo_lbl.text = rotulo
	rotulo_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cabecalho.add_child(rotulo_lbl)
	valor_lbl = Label.new()
	valor_lbl.theme_type_variation = &"ApoioCartao"
	cabecalho.add_child(valor_lbl)

	var linha := HBoxContainer.new()
	linha.add_theme_constant_override("separation", 16)
	add_child(linha)
	menos = _botao(&"menos", "Diminuir %s" % rotulo, -PASSO_BOTAO)
	linha.add_child(menos)
	deslizante = HSlider.new()
	deslizante.min_value = 0.0
	deslizante.max_value = 1.0
	deslizante.step = PASSO_TRILHO
	deslizante.custom_minimum_size = Vector2(0, LADO)
	deslizante.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	deslizante.accessibility_name = rotulo
	deslizante.value_changed.connect(_escrever)
	deslizante.focus_entered.connect(func():
		AccessibleAnnouncer.announce("focus", "%s: %s. Use esquerda e direita." % [nome, valor_lbl.text])
	)
	linha.add_child(deslizante)
	mais = _botao(&"mais", "Aumentar %s" % rotulo, PASSO_BOTAO)
	linha.add_child(mais)
	_escrever(deslizante.value)

## Fora da tela o trilho não avisa que mudou.
func _ready() -> void:
	_escrever(deslizante.value)

func _botao(glifo: StringName, fala: String, passo: float) -> Button:
	var botao := Button.new()
	botao.custom_minimum_size = Vector2(LADO, LADO)
	botao.accessibility_name = fala
	var sinal := UiIcon.new(glifo, SINAL)
	sinal.position = Vector2.ONE * (LADO - SINAL) / 2.0
	botao.add_child(sinal)
	botao.pressed.connect(_andar.bind(passo))
	botao.focus_entered.connect(func():
		AccessibleAnnouncer.announce("focus", "%s. Botão. %s" % [fala, valor_lbl.text])
	)
	return botao

func _andar(passo: float) -> void:
	var antes := deslizante.value
	deslizante.value = snappedf(antes + passo, PASSO_TRILHO)
	var som := "boundary" if is_equal_approx(antes, deslizante.value) else "focus"
	AccessibleAnnouncer.announce(som, "%s: %s" % [nome, valor_lbl.text])

func _escrever(valor: float) -> void:
	valor_lbl.text = "%d%%" % roundi(valor * 100.0)
