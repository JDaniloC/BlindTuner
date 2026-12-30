extends Control
## Sem confiança: o Arthur se senta e a Helena fala com ele. Nunca é um fim de jogo: dá para
## tentar de novo, treinar o trecho e, depois de três vezes, pular. A mesma folha volta quando
## o trecho foi treinado. Sem class_name (usar por preload).

signal tentar_pedido
signal treinar_pedido
signal pular_pedido
signal diario_pedido

const FolhaInferior := preload("res://scripts/FolhaInferior.gd")
const BotaoLinha := preload("res://scripts/BotaoLinha.gd")
const HELENA := preload("res://assets/sprites/pipeline/character/helena_idle_64x320.png")
## A cabeça dela no quadro de frente, ampliada em múltiplo inteiro.
const ROSTO := Rect2(19, 1, 28, 28)
const AMPLIACAO := 4
## Véu leve: o Arthur sentado continua à vista atrás.
const VEU_ALFA := 0.45

var tentar_btn: Button
var treinar_btn: Button
var pular_btn: Button
var diario_btn: Button
var _titulo := ""
var _fala := ""
var _com_pular := false

func _init(titulo := "", fala := "", com_pular := false) -> void:
	_titulo = titulo
	_fala = fala
	_com_pular = com_pular

func _ready() -> void:
	name = "ArthurSentado"
	add_to_group(SceneManager.BACK_GROUP)
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var folha := FolhaInferior.new(VEU_ALFA)
	folha.guarda_toque = true
	add_child(folha)

	var titulo := _texto(folha.corpo, _titulo, &"TituloFolha")
	titulo.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER

	var linha := HBoxContainer.new()
	linha.add_theme_constant_override("separation", 16)
	folha.corpo.add_child(linha)
	var recorte := AtlasTexture.new()
	recorte.atlas = HELENA
	recorte.region = ROSTO
	var rosto := TextureRect.new()
	rosto.texture = recorte
	rosto.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	rosto.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	rosto.custom_minimum_size = ROSTO.size * AMPLIACAO
	rosto.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	rosto.mouse_filter = Control.MOUSE_FILTER_IGNORE
	linha.add_child(rosto)
	_texto(linha, "Helena: “%s”" % _fala, &"Label")

	tentar_btn = _botao(folha.rodape, "Tentar de novo", 120.0, &"BotaoPrincipal", tentar_pedido)
	treinar_btn = _botao(folha.rodape, "Treinar o trecho", 96.0, &"BotaoSecundario", treinar_pedido)
	if _com_pular:
		pular_btn = _botao(folha.rodape, "Pular", 96.0, &"BotaoSecundario", pular_pedido)
	diario_btn = _botao(folha.rodape, "Diário", 96.0, &"BotaoSecundario", diario_pedido)
	_abrir.call_deferred()

## O foco vem antes da fala, para a fala não ser cortada.
func _abrir() -> void:
	tentar_btn.grab_focus()
	var opcoes := "Tentar de novo, treinar o trecho%s ou voltar ao Diário." \
			% (", pular" if _com_pular else "")
	AccessibleAnnouncer.announce("confirm", "%s. Helena: %s %s" % [_titulo, _fala, opcoes])

func _botao(pai: Control, texto: String, altura: float, variacao: StringName,
		pedido: Signal) -> Button:
	var botao := BotaoLinha.new(texto, altura, variacao)
	botao.centralizado = true
	botao.pressed.connect(func(): pedido.emit())
	botao.focus_entered.connect(func(): AccessibleAnnouncer.announce("focus", texto, false))
	pai.add_child(botao)
	return botao

func _texto(pai: Control, texto: String, variacao: StringName) -> Label:
	var label := Label.new()
	label.theme_type_variation = variacao
	label.text = texto
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	pai.add_child(label)
	return label

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("pause") or FolhaInferior.pede_voltar(event):
		get_viewport().set_input_as_handled()
		handle_go_back()

## Voltar leva ao Diário: a derrota já foi contada.
func handle_go_back() -> void:
	diario_pedido.emit()
