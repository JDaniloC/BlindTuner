extends Control
## A folha da escolha de instrumento: cinco linhas grandes, cada uma com o desenho e o nome, e o
## atual marcado. Tocar numa linha escolhe (a preferência é gravada na hora) e toca uma amostra;
## "Pronto" ou o Voltar fecham. Quem abre diz qual é o atual e ouve `escolhido`. Sem class_name
## (usar por preload).

signal escolhido(id: String)
signal fechada

const UI_THEME := preload("res://assets/ui/blindtuner_theme.tres")
const FolhaInferior := preload("res://scripts/FolhaInferior.gd")
const BotaoLinha := preload("res://scripts/BotaoLinha.gd")
const UiIcon := preload("res://scripts/UiIcon.gd")
const Instrumentos := preload("res://scripts/Instrumentos.gd")

const TITULO := "Escolha o instrumento"
const APOIO := "Toque para ouvir e escolher"
const ALTURA_DA_LINHA := 112.0
const DESENHO := 72.0
## A amostra: um Sol, curto.
const AMOSTRA := "G4"
const DURACAO_DA_AMOSTRA := 1.2
## Com o narrador ligado a amostra espera o nome ser dito, para a fala não cobrir a nota.
const ESPERA_DA_FALA := 1.1
const AFUNDA := 4.0

var atual: String
## id -> o botão da linha, na ordem de Instrumentos.ORDEM.
var linhas: Dictionary = {}
var pronto: Button

var _folha: FolhaInferior
var _marcas: Dictionary = {}
var _espera: Timer
var _da_vez := ""

func _init(instrumento_atual := Instrumentos.PADRAO) -> void:
	atual = instrumento_atual

func _ready() -> void:
	add_to_group(SceneManager.BACK_GROUP)
	theme = UI_THEME
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP

	_folha = FolhaInferior.new()
	_folha.corpo.add_child(_texto(TITULO, &"TituloFolha"))
	_folha.corpo.add_child(_texto(APOIO, &"Apoio"))
	for id in Instrumentos.ORDEM:
		_folha.corpo.add_child(_linha(id))
	pronto = BotaoLinha.new("Pronto", ALTURA_DA_LINHA, &"BotaoPrincipal")
	pronto.centralizado = true
	pronto.pressed.connect(fechar)
	pronto.focus_entered.connect(func():
		AccessibleAnnouncer.announce("focus", "Pronto. Fecha a escolha de instrumento. Botão.")
	)
	_folha.rodape.add_child(pronto)
	add_child(_folha)
	_marcar()

	_espera = Timer.new()
	_espera.one_shot = true
	_espera.wait_time = ESPERA_DA_FALA
	_espera.timeout.connect(_tocar_amostra)
	add_child(_espera)
	_abrir.call_deferred()

## Teclado e controle começam no atual; a voz diz o que se abriu e onde se está.
func _abrir() -> void:
	linhas[atual].grab_focus()
	AccessibleAnnouncer.announce("confirm", "%s. %s. Foco em %s, escolhido."
		% [TITULO, APOIO, Instrumentos.NOMES[atual]])

## `falar`: quem fecha para abrir outra coisa por cima (a Pausa) deixa a fala para ela.
func fechar(falar := true) -> void:
	if is_queued_for_deletion():
		return
	if falar:
		AccessibleAnnouncer.announce("confirm", "Instrumento: %s." % Instrumentos.NOMES[atual])
	hide()
	queue_free()
	fechada.emit()

func handle_go_back() -> void:
	fechar()

func _unhandled_input(event: InputEvent) -> void:
	# Esc, P, Start e o B do controle: um passo para trás.
	if event.is_action_pressed("pause") or FolhaInferior.pede_voltar(event):
		get_viewport().set_input_as_handled()
		handle_go_back()

func _escolher(id: String) -> void:
	atual = id
	Instrumentos.escolher(id)
	_marcar()
	escolhido.emit(id)
	AccessibleAnnouncer.announce("confirm", "%s, escolhido." % Instrumentos.NOMES[id])
	_da_vez = id
	if AccessibleAnnouncer.is_tts_enabled():
		_espera.start()
	else:
		_espera.stop()
		_tocar_amostra()

## O instrumento de quem abriu (o piano dos menus) volta logo depois: o som da amostra já nasceu
## com o dele.
func _tocar_amostra() -> void:
	var antes := AudioManager.get_instrument()
	AudioManager.set_instrument(_da_vez)
	AudioManager.play_note(AMOSTRA, DURACAO_DA_AMOSTRA)
	AudioManager.set_instrument(antes)

func _marcar() -> void:
	for id: String in linhas:
		linhas[id].theme_type_variation = &"CartaoProximo" if id == atual else &"CartaoAjuste"
		_marcas[id].visible = id == atual

## A linha é o botão inteiro; o que está nela não pega toque e desce junto quando apertada.
func _linha(id: String) -> Button:
	var botao := Button.new()
	botao.custom_minimum_size.y = ALTURA_DA_LINHA
	botao.accessibility_name = Instrumentos.NOMES[id]
	var miolo := MarginContainer.new()
	miolo.set_anchors_preset(Control.PRESET_FULL_RECT)
	miolo.add_theme_constant_override("margin_left", 24)
	miolo.add_theme_constant_override("margin_right", 24)
	botao.add_child(miolo)
	var fila := HBoxContainer.new()
	fila.add_theme_constant_override("separation", 24)
	miolo.add_child(fila)
	fila.add_child(_desenho(Instrumentos.GLIFOS[id], DESENHO))
	var nome := _texto(Instrumentos.NOMES[id], &"TituloCartao", false)
	nome.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	fila.add_child(nome)
	var marca := HBoxContainer.new()
	marca.add_theme_constant_override("separation", 12)
	marca.add_child(_texto("Escolhido", &"Label", false))
	marca.add_child(_desenho(&"check", 48.0))
	fila.add_child(marca)
	_marcas[id] = marca
	for no: Control in botao.find_children("*", "Control", true, false):
		no.mouse_filter = Control.MOUSE_FILTER_IGNORE

	botao.draw.connect(func():
		miolo.position.y = AFUNDA if botao.get_draw_mode() in [BaseButton.DRAW_PRESSED,
			BaseButton.DRAW_HOVER_PRESSED] else 0.0)
	botao.focus_entered.connect(func():
		AccessibleAnnouncer.announce("focus", "%s. Botão %d de %d%s." % [Instrumentos.NOMES[id],
			Instrumentos.ORDEM.find(id) + 1, Instrumentos.ORDEM.size(),
			", escolhido" if id == atual else ""])
	)
	botao.pressed.connect(_escolher.bind(id))
	linhas[id] = botao
	return botao

func _desenho(glifo: StringName, lado: float) -> Control:
	var icone := UiIcon.new(glifo, lado)
	icone.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return icone

## `no_corpo`: título e apoio, que quebram e se centralizam na folha.
func _texto(texto: String, variacao: StringName, no_corpo := true) -> Label:
	var label := Label.new()
	label.text = texto
	label.theme_type_variation = variacao
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	if no_corpo:
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return label
