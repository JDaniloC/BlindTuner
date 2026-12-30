extends Control
## O aviso antes da melodia: a cena combina com outro controle. Duas respostas grandes; usar
## o sugerido vale só naquela cena. Quem abre segura o jogo até `respondido`. O Voltar não é
## resposta: pede `voltar`, e quem abre faz o mesmo que no bilhete. Sem class_name (usar por
## preload).

signal respondido(usar: bool)
signal voltar

const UI_THEME := preload("res://assets/ui/blindtuner_theme.tres")
const FolhaInferior := preload("res://scripts/FolhaInferior.gd")
const BotaoLinha := preload("res://scripts/BotaoLinha.gd")
const TextoPeca := preload("res://scripts/TextoPeca.gd")

## Como o aviso chama cada controle, na ordem de InputModeSettings.Mode.
const NO := ["na Roda", "no Piano", "no Braço"]
const O := ["a Roda", "o Piano", "o Braço"]
const COM_O := ["com a Roda", "com o Piano", "com o Braço"]
const ALTURA_DO_BOTAO := 120.0

var usar_btn: BotaoLinha
var manter_btn: BotaoLinha
## O controle que a cena pede.
var sugerido: int

var _atual: int
var _folha: FolhaInferior
var _aberto_ms := 0
## Pediu para voltar: a tela está saindo e o aviso não responde mais.
var _saindo := false
## Com a Pausa (ou os Ajustes dela) por cima, o teclado e o Voltar não são do aviso.
var paused := false:
	set(value):
		paused = value
		if _folha != null:
			_folha.set_process_input(not value)

func _init(atual := 0, pedido := 1) -> void:
	_atual = atual
	sugerido = pedido

func frase() -> String:
	return "Para mais imersão, esta cena pode ser jogada %s." % NO[sugerido]

func _ready() -> void:
	add_to_group(SceneManager.BACK_GROUP)
	theme = UI_THEME
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_aberto_ms = Time.get_ticks_msec()

	_folha = FolhaInferior.new()
	# O toque que começou a cena, repetido, não responde por quem não leu.
	_folha.guarda_toque = true
	var texto := Label.new()
	# Na tela o nome do controle não cai sozinho na linha de baixo.
	texto.text = frase().replace(NO[sugerido], NO[sugerido].replace(" ", TextoPeca.NAO_QUEBRA))
	texto.theme_type_variation = &"TituloFolha"
	texto.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	texto.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_folha.corpo.add_child(texto)
	usar_btn = _botao("Usar %s" % O[sugerido], &"BotaoPrincipal", 1, true)
	manter_btn = _botao("Continuar %s" % COM_O[_atual], &"BotaoSecundario", 2, false)
	add_child(_folha)
	_abrir.call_deferred()

func _botao(rotulo: String, variacao: StringName, lugar: int, usar: bool) -> BotaoLinha:
	var botao := BotaoLinha.new(rotulo, ALTURA_DO_BOTAO, variacao)
	botao.centralizado = true
	botao.pressed.connect(responder.bind(usar))
	botao.focus_entered.connect(func():
		AccessibleAnnouncer.announce("focus", "%s. Botão %d de 2." % [botao.text, lugar])
	)
	_folha.rodape.add_child(botao)
	return botao

## Teclado e controle começam no sugerido; a voz diz a frase e as duas respostas.
func _abrir() -> void:
	if paused or is_queued_for_deletion():
		return
	usar_btn.grab_focus()
	AccessibleAnnouncer.announce("confirm", "%s %s, ou %s." % [frase(), usar_btn.text, manter_btn.text])

## De volta da Pausa, que pode ter trocado o controle de quem joga.
func retomar(atual: int) -> void:
	_atual = atual
	manter_btn.text = "Continuar %s" % COM_O[atual]
	_abrir()

func responder(usar: bool) -> void:
	if _saindo or is_queued_for_deletion():
		return
	AccessibleAnnouncer.stop_speech()  # a fala não cobre a melodia que vem agora
	hide()
	queue_free()
	respondido.emit(usar)

## O aviso fica na tela enquanto ela troca, como o bilhete.
func handle_go_back() -> void:
	if _saindo:
		return
	_saindo = true
	AccessibleAnnouncer.stop_speech()
	voltar.emit()

## O Enter repetido de quem começou a cena não responde por quem não ouviu.
func _input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_accept") \
			and Time.get_ticks_msec() - _aberto_ms < int(FolhaInferior.GUARDA_SEC * 1000.0):
		get_viewport().set_input_as_handled()

## Esc e o B voltam; P e Start seguem para a partida, que pausa.
func _unhandled_input(event: InputEvent) -> void:
	if not paused and FolhaInferior.pede_voltar(event):
		get_viewport().set_input_as_handled()
		handle_go_back()
