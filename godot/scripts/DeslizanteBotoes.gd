extends VBoxContainer
## Um valor de 0 a 100%: o nome e o número em cima; embaixo, menos, o trilho e mais. Os botões
## andam 10% e o arrasto 5%. O dedo que sobe ou desce a partir do trilho rola a lista em volta.
## Os sinais dos botões são desenhados, porque a fonte não os garante. Quem o usa liga-se em
## `deslizante.value_changed`. Sem class_name (usar por preload).

const UiIcon := preload("res://scripts/UiIcon.gd")
const ListaArrastavel := preload("res://scripts/ListaArrastavel.gd")
const LADO := 96.0
const SINAL := 40.0
const PASSO_BOTAO := 0.10
const PASSO_TRILHO := 0.05

## O que o dedo que está no trilho quer: ainda não se sabe, mexer no valor ou rolar a lista.
enum Gesto { INDECISO, DE_LADO, ROLAGEM }

var nome := ""
var rotulo_lbl: Label
var valor_lbl: Label
var deslizante: HSlider
var menos: Button
var mais: Button

var _toque_em := Vector2.INF  ## onde o dedo encostou; INF sem dedo no trilho
var _gesto := Gesto.INDECISO
var _lista: ScrollContainer
var _rolagem_no_toque := 0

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
	deslizante.gui_input.connect(_no_trilho)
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

## O trilho da engine leva o valor ao dedo já no aperto, e numa lista o dedo pode estar só
## passando. Aqui o dedo é tratado antes dela (e o `accept_event` a deixa de fora): o valor só
## muda quando o gesto se mostra de lado, ou quando o dedo levanta sem ter saído do lugar.
## Teclado, controle e roda do mouse seguem com o trilho.
func _no_trilho(event: InputEvent) -> void:
	var botao := event as InputEventMouseButton
	var passo := event as InputEventMouseMotion
	if botao != null and botao.button_index == MOUSE_BUTTON_LEFT:
		if botao.pressed:
			_toque_em = botao.global_position
			_gesto = Gesto.INDECISO
			_lista = _lista_em_volta()
			_rolagem_no_toque = _lista.scroll_vertical if _lista != null else 0
		else:
			# O toque que o sistema cancela (gesto de voltar) não é um toque solto.
			if _gesto == Gesto.INDECISO and _toque_em != Vector2.INF and botao.is_released():
				_levar_ate(botao.position.x)
			_toque_em = Vector2.INF
	elif passo != null and _toque_em != Vector2.INF:
		var andou := passo.global_position - _toque_em
		if _gesto == Gesto.INDECISO and maxf(absf(andou.x), absf(andou.y)) > ListaArrastavel.DEADZONE:
			_gesto = Gesto.DE_LADO if absf(andou.x) >= absf(andou.y) else Gesto.ROLAGEM
		if _gesto == Gesto.DE_LADO:
			_levar_ate(passo.position.x)
		elif _gesto == Gesto.ROLAGEM and _lista != null:
			_lista.scroll_vertical = _rolagem_no_toque - int(andou.y)
	else:
		return
	deslizante.accept_event()

## A mesma conta do trilho: o centro do pegador vai até onde o dedo está.
func _levar_ate(x: float) -> void:
	var pegador := float(deslizante.get_theme_icon("grabber").get_width())
	deslizante.ratio = clampf((x - pegador / 2.0) / maxf(1.0, deslizante.size.x - pegador), 0.0, 1.0)

func _lista_em_volta() -> ScrollContainer:
	var no := get_parent()
	while no != null and not no is ScrollContainer:
		no = no.get_parent()
	return no as ScrollContainer

func _escrever(valor: float) -> void:
	valor_lbl.text = "%d%%" % roundi(valor * 100.0)
