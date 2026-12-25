extends Control
## A Pausa: uma folha com seis itens de largura inteira sobre a partida parada. As
## confirmações trocam o conteúdo da própria folha, e os Ajustes abrem por cima dela.

signal resume_requested
signal restart_requested
signal level_select_requested

const UI_THEME := preload("res://assets/ui/blindtuner_theme.tres")
const FolhaInferior := preload("res://scripts/FolhaInferior.gd")
const BotaoLinha := preload("res://scripts/BotaoLinha.gd")
const ChaveTrilho := preload("res://scripts/ChaveTrilho.gd")
const UiIcon := preload("res://scripts/UiIcon.gd")
const SETTINGS_SCENE := preload("res://scenes/SettingsScreen.tscn")

const VEU_ALFA := 0.85
const TITULO := "Um instante de silêncio"
const AVISO := "Pausado: o jogo saiu da tela."

## Onde a pausa pegou ("1.3 O Cancelamento · nota 5 de 14"), dito pela partida antes de a
## folha entrar na tela.
var subtitulo := ""
## Segundos no mostrador parado de uma cena com relógio; 0 nas outras. A abertura os diz.
var relogio := 0
## A pausa veio de o jogo ter saído da tela, e não de um toque: a folha diz por quê.
var automatica := false
## Pausa depois da cena concluída (falas de fechamento): sair não desfaz nada.
var progress_saved: bool = false

var _folha: FolhaInferior
var _subtitulo_lbl: Label
var _aviso: PanelContainer
var _resume_btn: BotaoLinha
var _restart_btn: BotaoLinha
var _cues_toggle: ChaveTrilho
var _talkback_toggle: ChaveTrilho
var _settings_btn: BotaoLinha
var _menu_btn: BotaoLinha
var _sub_modal: Control = null
var _previous_focus: Control = null
var _confirm_dialog: VBoxContainer = null

func _ready() -> void:
	add_to_group(SceneManager.BACK_GROUP)
	process_mode = Node.PROCESS_MODE_ALWAYS
	theme = UI_THEME
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	# Antes de a folha entrar: ela solta o foco que ficou atrás do véu.
	_previous_focus = get_viewport().gui_get_focus_owner()

	_folha = FolhaInferior.new(VEU_ALFA, 16)
	_montar_cabecalho()
	_montar_botoes()
	add_child(_folha)

	_setup_focus_trap()
	call_deferred("_focus_initial")

func _montar_cabecalho() -> void:
	var cabecalho := VBoxContainer.new()
	cabecalho.add_theme_constant_override("separation", 4)
	_folha.corpo.add_child(cabecalho)
	cabecalho.add_child(_texto(TITULO, &"TituloFolha"))
	_subtitulo_lbl = _texto(subtitulo, &"Apoio")
	_subtitulo_lbl.visible = subtitulo != ""
	cabecalho.add_child(_subtitulo_lbl)

	_aviso = PanelContainer.new()
	_aviso.theme_type_variation = &"FaixaAviso"
	_aviso.visible = automatica
	_folha.corpo.add_child(_aviso)
	var linha := HBoxContainer.new()
	linha.add_theme_constant_override("separation", 12)
	_aviso.add_child(linha)
	var icone := UiIcon.new(&"tela", 36.0)
	icone.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	linha.add_child(icone)
	var motivo := _texto(AVISO, &"AvisoForte")
	motivo.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	linha.add_child(motivo)

## A ordem é a da cadeia de foco, e a fala conta os seis nela.
func _montar_botoes() -> void:
	_resume_btn = BotaoLinha.new("Voltar a tocar", 120.0, &"BotaoPrincipal")
	_resume_btn.icone = &"play"
	_resume_btn.centralizado = true
	_resume_btn.pressed.connect(_on_resume_pressed)
	_entrar(_resume_btn, func(): return "Voltar a tocar. Volta à melodia e à caminhada.")

	_restart_btn = BotaoLinha.new("Recomeçar", 96.0, &"BotaoPerigo")
	_restart_btn.icone = &"recomecar"
	_restart_btn.pressed.connect(_on_restart_pressed)
	_entrar(_restart_btn, func(): return "Recomeçar a memória do primeiro passo. Pede confirmação.")

	_cues_toggle = ChaveTrilho.new("Pistas nos controles", "as")
	_cues_toggle.set_pressed_no_signal(ColorSchemeSettings.shows_control_cues())
	_cues_toggle.toggled.connect(_on_cues_toggled)
	# A tela de Cores abre por cima, e o "Restaurar" dela religa as pistas.
	ColorSchemeSettings.control_cues_changed.connect(_on_control_cues_changed)
	_entrar(_cues_toggle, func(): return "%s Pressione A ou Espaço para alterar." % _fala(_cues_toggle))

	_talkback_toggle = ChaveTrilho.new("Voz do narrador")
	_talkback_toggle.set_pressed_no_signal(AccessibleAnnouncer.is_tts_enabled())
	_talkback_toggle.toggled.connect(_on_talkback_toggled)
	_entrar(_talkback_toggle, func(): return "%s Pressione A ou Espaço para alterar." % _fala(_talkback_toggle))

	_settings_btn = BotaoLinha.new("Ajustes e cores", 96.0, &"BotaoSecundario")
	_settings_btn.seta = true
	_settings_btn.pressed.connect(_on_settings_pressed)
	_entrar(_settings_btn, func(): return "Ajustes e cores. Abre os ajustes e as cores das notas.")

	_menu_btn = BotaoLinha.new("Sair para o diário", 96.0, &"BotaoPerigo")
	_menu_btn.icone = &"sair"
	_menu_btn.pressed.connect(_on_menu_pressed)
	_entrar(_menu_btn, func(): return "Sair para o diário. %s" % ("Esta memória já está guardada."
		if progress_saved else "O progresso desta tentativa será desfeito."))

## Põe o item na folha e diz, quando ele ganha o foco, o que é e o lugar dele.
func _entrar(botao: Button, fala: Callable) -> void:
	var lugar := _folha.corpo.find_children("*", "Button", true, false).size() + 1
	botao.focus_entered.connect(func():
		AccessibleAnnouncer.announce("focus", "%s Botão %d de 6." % [fala.call(), lugar])
	)
	_folha.corpo.add_child(botao)

func _fala(chave: ChaveTrilho) -> String:
	return "%s, %s." % [chave.rotulo, "ligada" if chave.button_pressed else "desligada"]

func _texto(texto: String, variacao: StringName) -> Label:
	var lbl := Label.new()
	lbl.theme_type_variation = variacao
	lbl.text = texto
	lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return lbl

func _itens() -> Array[Button]:
	return [_resume_btn, _restart_btn, _cues_toggle, _talkback_toggle, _settings_btn, _menu_btn]

## Cima e baixo dão a volta nos seis itens.
func _setup_focus_trap() -> void:
	var itens := _itens()
	for i in itens.size():
		itens[i].focus_neighbor_top = itens[(i - 1 + itens.size()) % itens.size()].get_path()
		itens[i].focus_neighbor_bottom = itens[(i + 1) % itens.size()].get_path()

func _focus_initial() -> void:
	if _resume_btn != null and is_instance_valid(_resume_btn):
		_resume_btn.grab_focus()
	var abertura := "%s. Jogo pausado." % TITULO
	if automatica:
		abertura = "%s %s." % [AVISO, TITULO]
	if relogio > 0:
		abertura = "%s Relógio parado em %s." % [abertura, tempo_falado(relogio)]
	AccessibleAnnouncer.announce("pause", "%s Foco em Voltar a tocar." % abertura)

## "31 segundos", "1 minuto e 10 segundos": o "0:31" do mostrador a voz lê mal.
static func tempo_falado(segundos: int) -> String:
	var minutos := segundos / 60
	var resto := segundos % 60
	var partes: Array[String] = []
	if minutos > 0:
		partes.append("%d %s" % [minutos, "minuto" if minutos == 1 else "minutos"])
	if resto > 0 or minutos == 0:
		partes.append("%d %s" % [resto, "segundo" if resto == 1 else "segundos"])
	return " e ".join(partes)

func _on_cues_toggled(enabled: bool) -> void:
	ColorSchemeSettings.set_control_cues(enabled)
	ColorSchemeSettings.save_to_disk()
	AccessibleAnnouncer.announce("toggle_on" if enabled else "toggle_off", _fala(_cues_toggle))

## Sem sinal: refletir a preferência não é o jogador tocando na chave.
func _on_control_cues_changed(enabled: bool) -> void:
	_cues_toggle.set_pressed_no_signal(enabled)
	_cues_toggle.atualizar()

func _on_talkback_toggled(enabled: bool) -> void:
	AccessibleAnnouncer.set_tts_enabled(enabled)
	AccessibleAnnouncer.announce("toggle_on" if enabled else "toggle_off", _fala(_talkback_toggle))

func _unhandled_input(event: InputEvent) -> void:
	# Esc, P, Start e o B do controle: um passo para trás.
	if event.is_action_pressed("pause") or FolhaInferior.pede_voltar(event):
		get_viewport().set_input_as_handled()
		handle_go_back()

## Voltar um passo: confirmação, depois a tela por cima, depois o jogo.
func handle_go_back() -> void:
	if _confirm_dialog != null and is_instance_valid(_confirm_dialog):
		_close_confirm_dialog()
	elif _sub_modal != null and is_instance_valid(_sub_modal):
		_voltar_nos_ajustes()
	else:
		_on_resume_pressed()

## O Voltar vale para a tela mais de cima dos Ajustes: o editor, as cores ou eles mesmos.
## A ordem do grupo é a da árvore, como no SceneManager.
func _voltar_nos_ajustes() -> void:
	var abertas := get_tree().get_nodes_in_group(SceneManager.BACK_GROUP).filter(
		func(n: CanvasItem):
			return (n == _sub_modal or _sub_modal.is_ancestor_of(n)) \
				and n.is_visible_in_tree() and not n.is_queued_for_deletion())
	if not abertas.is_empty():
		abertas.back().handle_go_back()

func _on_resume_pressed() -> void:
	_restore_previous_focus()
	resume_requested.emit()

func _on_restart_pressed() -> void:
	_show_confirmation(
		"Deseja recomeçar esta lembrança do primeiro passo?",
		"Recomeçar",
		func():
			_restore_previous_focus()
			restart_requested.emit()
	)

func _on_menu_pressed() -> void:
	var aviso := "Deseja fechar esta página por enquanto? Os passos desta tentativa serão desfeitos."
	if progress_saved:
		aviso = "Esta memória já está guardada. Deseja fechar a página?"
	_show_confirmation(
		aviso,
		"Sair",
		func():
			_restore_previous_focus()
			level_select_requested.emit()
	)

## A pergunta toma o lugar do menu, dentro da mesma folha, que não muda de altura. O segundo
## toque de um toque duplo não confirma.
func _show_confirmation(message: String, confirm_text: String, on_confirm: Callable) -> void:
	_drop_confirmation()

	_confirm_dialog = VBoxContainer.new()
	_confirm_dialog.alignment = BoxContainer.ALIGNMENT_CENTER
	_confirm_dialog.add_theme_constant_override("separation", 16)

	var lbl := _texto(message, &"")
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_confirm_dialog.add_child(lbl)

	var cancel_btn := BotaoLinha.new("Continuar tocando", 120.0, &"BotaoPrincipal")
	cancel_btn.name = "CancelBtn"
	cancel_btn.centralizado = true
	cancel_btn.pressed.connect(_close_confirm_dialog)
	_confirm_dialog.add_child(cancel_btn)

	var confirm_btn := BotaoLinha.new(confirm_text, 96.0, &"BotaoPerigo")
	confirm_btn.name = "ConfirmBtn"
	confirm_btn.centralizado = true
	confirm_btn.pressed.connect(func():
		_drop_confirmation()
		on_confirm.call()
	)
	_confirm_dialog.add_child(confirm_btn)
	_folha.mostrar_no_lugar(_confirm_dialog, true)

	# Foco preso: cima, baixo e Tab trocam de resposta; os lados não saem do lugar.
	for pair: Array in [[cancel_btn, confirm_btn], [confirm_btn, cancel_btn]]:
		var from: Button = pair[0]
		var other: NodePath = from.get_path_to(pair[1])
		from.focus_neighbor_top = other
		from.focus_neighbor_bottom = other
		from.focus_next = other
		from.focus_previous = other
		from.focus_neighbor_left = from.get_path_to(from)
		from.focus_neighbor_right = from.get_path_to(from)

	# Foco padrão no Continuar, por segurança.
	cancel_btn.grab_focus()
	AccessibleAnnouncer.announce("focus", "%s Foco em %s." % [message, cancel_btn.text])

func _close_confirm_dialog() -> void:
	_drop_confirmation()
	if _resume_btn != null and is_instance_valid(_resume_btn):
		_resume_btn.grab_focus()
	AccessibleAnnouncer.announce("cancel", "Cancelado. De volta ao menu de pausa.")

## Devolve o menu sem falar nada: quem confirmou não cancelou.
func _drop_confirmation() -> void:
	if _confirm_dialog != null and is_instance_valid(_confirm_dialog):
		_folha.voltar_ao_conteudo()
	_confirm_dialog = null

func _on_settings_pressed() -> void:
	if _sub_modal != null:
		return
	var tela = SETTINGS_SCENE.instantiate()
	_sub_modal = tela
	# No meio da partida o controle se troca (vale na hora), mas o progresso não se apaga:
	# isso mexeria na cena em andamento.
	tela.em_partida = true
	tela.closed.connect(_close_sub_modal)
	add_child(tela)
	# A folha sai de baixo: escondida, ela não disputa o foco com os Ajustes.
	_folha.visible = false
	tela._master_slider.grab_focus()
	AccessibleAnnouncer.announce("confirm", "Ajustes e cores abertos.")

func _close_sub_modal() -> void:
	if _sub_modal != null and is_instance_valid(_sub_modal):
		_sub_modal.hide()
		_sub_modal.queue_free()
	_sub_modal = null
	_folha.visible = true
	_on_control_cues_changed(ColorSchemeSettings.shows_control_cues())
	_talkback_toggle.set_pressed_no_signal(AccessibleAnnouncer.is_tts_enabled())
	_talkback_toggle.atualizar()
	_settings_btn.grab_focus()
	AccessibleAnnouncer.announce("cancel", "Ajustes fechados. Foco em Ajustes e cores.")

func _restore_previous_focus() -> void:
	if _previous_focus != null and is_instance_valid(_previous_focus) and _previous_focus.is_inside_tree():
		_previous_focus.grab_focus()
