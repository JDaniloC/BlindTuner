extends Control
## Os Ajustes, em seções: Som, Ver, Tocar, Laboratório, Sobre e Progresso, numa lista que rola. Cada mudança
## é gravada na hora. Aberta pela Pausa (`em_partida`), não mostra o que mexeria na cena em
## andamento. Apagar o progresso pede confirmação numa folha.

signal closed

const UI_THEME := preload("res://assets/ui/blindtuner_theme.tres")
const MolduraEscura := preload("res://scripts/MolduraEscura.gd")
const ListaArrastavel := preload("res://scripts/ListaArrastavel.gd")
const DeslizanteBotoes := preload("res://scripts/DeslizanteBotoes.gd")
const Segmentado := preload("res://scripts/Segmentado.gd")
const InputModes := preload("res://scripts/InputModeSettings.gd")
const ChaveTrilho := preload("res://scripts/ChaveTrilho.gd")
const CartaoCores := preload("res://scripts/CartaoCores.gd")
const BotaoLinha := preload("res://scripts/BotaoLinha.gd")
const FolhaInferior := preload("res://scripts/FolhaInferior.gd")
const FocoPreso := preload("res://scripts/FocoPreso.gd")
const Laboratorio := preload("res://scripts/Laboratorio.gd")
const COLOR_SCREEN_SCENE := preload("res://scenes/ColorSchemeScreen.tscn")
const CREDITS_SCENE := preload("res://scenes/CreditsScreen.tscn")

const TITULO := "Ajustes"
const CONTROLES: Array = InputModes.NAMES
const CONTROLES_FALADOS: Array = InputModes.SPOKEN
const APAGAR := "Apagar progresso…"
const PERGUNTA := "Apagar todo o progresso? Não dá para desfazer."

## Ligado pela Pausa antes de a tela entrar na árvore.
var em_partida := false

var _scroll: ListaArrastavel
var _volume: DeslizanteBotoes
var _master_slider: HSlider
var _narrator_toggle: ChaveTrilho
var _cues_toggle: ChaveTrilho
var _colors_btn: CartaoCores
var _vision_toggle: ChaveTrilho
var _mode_seg: Segmentado
var _vibration_toggle: ChaveTrilho
var _lab_seg: Segmentado
var _abrir_tudo_toggle: ChaveTrilho
var _credits_btn: BotaoLinha
var _reset_btn: BotaoLinha
var _close_btn: Button
var _sub_modal: Control = null
## A pergunta de apagar o progresso, com os dois botões dela.
var _sheet: FolhaInferior = null
var _cancel_btn: BotaoLinha
var _confirm_btn: BotaoLinha

func _ready() -> void:
	add_to_group(SceneManager.BACK_GROUP)
	theme = UI_THEME
	set_anchors_preset(Control.PRESET_FULL_RECT)

	var moldura := MolduraEscura.montar(self, TITULO)
	_close_btn = moldura.voltar
	_close_btn.pressed.connect(func(): closed.emit())
	_scroll = moldura.lista

	_montar_som()
	_montar_ver()
	_montar_tocar()
	_montar_laboratorio()
	_montar_sobre()
	_montar_progresso()

	var foco := FocoPreso.new()
	foco.livre = func() -> bool: return _sheet == null and _sub_modal == null
	add_child(foco)
	_apresentar.call_deferred()

## Um passo de cada vez: a folha, a tela por cima, os Ajustes.
func handle_go_back() -> void:
	if _sheet != null:
		_cancelar_apagar()
	elif _sub_modal != null:
		_sub_modal.handle_go_back()
	else:
		closed.emit()

func _apresentar() -> void:
	_scroll.focar_sem_rolar(_master_slider)
	AccessibleAnnouncer.announce("focus", "%s. %s, %s." % [TITULO, _volume.nome, _volume.valor_lbl.text])

# --- Seções ------------------------------------------------------------------

func _montar_som() -> void:
	_secao("Som")
	var cartao := _cartao_parado()
	cartao.custom_minimum_size.y = 120
	var folga := MarginContainer.new()
	for lado in ["margin_left", "margin_right"]:
		folga.add_theme_constant_override(lado, 8)
	cartao.add_child(folga)
	_volume = DeslizanteBotoes.new("Volume geral")
	folga.add_child(_volume)
	_master_slider = _volume.deslizante
	_master_slider.value = db_to_linear(AudioServer.get_bus_volume_db(0))
	_master_slider.value_changed.connect(_on_master_volume_changed)

	_narrator_toggle = _chave("Voz do narrador", AccessibleAnnouncer.is_tts_enabled(),
		AccessibleAnnouncer.set_tts_enabled)

func _montar_ver() -> void:
	_secao("Ver")
	_cues_toggle = _chave("Pistas nos controles", ColorSchemeSettings.shows_control_cues(),
		_on_cues_toggled, "as")

	_colors_btn = CartaoCores.new()
	_colors_btn.pressed.connect(_on_colors_pressed)
	_colors_btn.focus_entered.connect(func():
		AccessibleAnnouncer.announce("focus", "%s. Paleta %s. Botão." % [CartaoCores.NOME,
			_colors_btn.paleta()])
	)
	_scroll.conteudo.add_child(_colors_btn)

	_vision_toggle = _chave("Efeitos de transição", CueSettings.vision_effects_enabled,
		_on_vision_effects_toggled, "os")

func _montar_tocar() -> void:
	_secao("Tocar")
	var cartao := _cartao_parado()
	var coluna := VBoxContainer.new()
	coluna.add_theme_constant_override("separation", 10)
	cartao.add_child(coluna)
	var nome := Label.new()
	nome.text = "Controle"
	coluna.add_child(nome)
	_mode_seg = Segmentado.new(CONTROLES)
	_mode_seg.selecionar(InputModeSettings.mode)
	_mode_seg.escolhido.connect(_on_mode_selected)
	for i in CONTROLES.size():
		_mode_seg.botoes[i].focus_entered.connect(_falar_controle.bind(i, "focus"))
	coluna.add_child(_mode_seg)

	_vibration_toggle = _chave("Vibração", SaveManager.get_preference("vibration", true) != false,
		func(ligada: bool): SaveManager.set_preference("vibration", ligada))

## O que está em teste: o dono compara no aparelho e decide. Não mexe no cenário em andamento.
func _montar_laboratorio() -> void:
	var secao := _secao("Laboratório")
	var cartao := _cartao_parado()
	var coluna := VBoxContainer.new()
	coluna.add_theme_constant_override("separation", 10)
	cartao.add_child(coluna)
	var nome := Label.new()
	nome.text = "Notas de ação nos cadernos"
	coluna.add_child(nome)
	_lab_seg = Segmentado.new(Laboratorio.NOMES)
	_lab_seg.selecionar(Laboratorio.MODOS.find(Laboratorio.modo()))
	_lab_seg.escolhido.connect(_on_lab_selected)
	for i in Laboratorio.NOMES.size():
		_lab_seg.botoes[i].focus_entered.connect(_falar_lab.bind(i, "focus"))
	coluna.add_child(_lab_seg)
	var legenda := Label.new()
	legenda.text = Laboratorio.LEGENDA
	legenda.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	coluna.add_child(legenda)
	_abrir_tudo_toggle = _chave("Abrir todas as cenas", Laboratorio.tudo_aberto(),
			func(ligada: bool): SaveManager.set_preference(Laboratorio.TUDO_ABERTO, ligada))
	secao.visible = not em_partida
	cartao.visible = not em_partida
	_abrir_tudo_toggle.visible = not em_partida

func _montar_sobre() -> void:
	_secao("Sobre")
	_credits_btn = BotaoLinha.new("Créditos", 96.0)
	_credits_btn.seta = true
	_credits_btn.pressed.connect(_on_credits_pressed)
	_credits_btn.focus_entered.connect(func():
		AccessibleAnnouncer.announce("focus", "Créditos. Botão.")
	)
	_scroll.conteudo.add_child(_credits_btn)

func _montar_progresso() -> void:
	var secao := _secao("Progresso")
	_reset_btn = BotaoLinha.new(APAGAR, 96.0, &"BotaoPerigo")
	_reset_btn.pressed.connect(_on_reset_pressed)
	_reset_btn.focus_entered.connect(func():
		AccessibleAnnouncer.announce("focus", "Apagar progresso. Botão. Pede confirmação.")
	)
	_scroll.conteudo.add_child(_reset_btn)
	# A licença das gravações (CC BY) pede o crédito à vista (assets/som/CREDITOS.md).
	var credito := Label.new()
	credito.theme_type_variation = &"LegendaPapel80"
	credito.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	credito.text = "Piano: Salamander Grand Piano, de Alexander Holm (CC BY 3.0). Violoncelo: Philharmonia Orchestra (CC BY-SA 3.0). Violino: Philharmonia Orchestra (CC BY-SA 4.0). Flauta e violão: Philharmonia Orchestra (CC BY-SA 3.0)."
	_scroll.conteudo.add_child(credito)
	# Apagar no meio da partida trocaria a cena em andamento.
	secao.visible = not em_partida
	_reset_btn.visible = not em_partida

func _secao(nome: String) -> Control:
	var folga := MarginContainer.new()
	folga.add_theme_constant_override("margin_top", 8)
	var titulo := Label.new()
	titulo.text = nome
	titulo.theme_type_variation = &"RotuloPapel80"
	folga.add_child(titulo)
	_scroll.conteudo.add_child(folga)
	return folga

func _cartao_parado() -> PanelContainer:
	var cartao := PanelContainer.new()
	cartao.theme_type_variation = &"CartaoPapel"
	_scroll.conteudo.add_child(cartao)
	return cartao

## Chave com trilho: fala o que é e o estado, e entrega a mudança a `gravar`.
func _chave(rotulo: String, ligada: bool, gravar: Callable, concorda := "a") -> ChaveTrilho:
	var chave := ChaveTrilho.new(rotulo, concorda)
	chave.set_pressed_no_signal(ligada)
	chave.toggled.connect(func(agora: bool):
		gravar.call(agora)
		AccessibleAnnouncer.announce("toggle_on" if agora else "toggle_off", _fala(chave))
	)
	chave.focus_entered.connect(func():
		AccessibleAnnouncer.announce("focus", "%s Pressione A ou Espaço para alterar." % _fala(chave))
	)
	_scroll.conteudo.add_child(chave)
	return chave

func _fala(chave: ChaveTrilho) -> String:
	return "%s, %s." % [chave.rotulo, "ligada" if chave.button_pressed else "desligada"]

# --- Mudanças ----------------------------------------------------------------

func _on_master_volume_changed(val: float) -> void:
	AudioManager.set_master_volume(val)
	SaveManager.set_preference("master_volume", val)

func _on_vision_effects_toggled(enabled: bool) -> void:
	CueSettings.set_vision_effects_enabled(enabled)
	SaveManager.set_preference("vision_effects", enabled)

func _on_cues_toggled(enabled: bool) -> void:
	ColorSchemeSettings.set_control_cues(enabled)
	ColorSchemeSettings.save_to_disk()

func _on_mode_selected(idx: int) -> void:
	InputModeSettings.escolher(idx)
	_falar_controle(idx, "confirm")

func _falar_controle(indice: int, som: String) -> void:
	AccessibleAnnouncer.announce(som, "%s, %d de %d%s." % [CONTROLES_FALADOS[indice], indice + 1,
		CONTROLES.size(), ", selecionado" if _mode_seg.selecionado == indice else ""])

func _on_lab_selected(idx: int) -> void:
	Laboratorio.definir(Laboratorio.MODOS[idx])
	AccessibleAnnouncer.announce("confirm", Laboratorio.FALAS[idx])

func _falar_lab(indice: int, som: String) -> void:
	AccessibleAnnouncer.announce(som, "%s, %d de %d%s." % [Laboratorio.NOMES[indice], indice + 1,
		Laboratorio.NOMES.size(), ", selecionado" if _lab_seg.selecionado == indice else ""])

func _on_colors_pressed() -> void:
	_abrir(COLOR_SCREEN_SCENE, _colors_btn, func():
		_colors_btn.atualizar()
		# "Restaurar", nas Cores, religa as pistas.
		_cues_toggle.set_pressed_no_signal(ColorSchemeSettings.shows_control_cues())
		_cues_toggle.atualizar()
	)

func _on_credits_pressed() -> void:
	_abrir(CREDITS_SCENE, _credits_btn)

## Uma tela por cima dos Ajustes. Ao fechar, o foco volta ao botão que a abriu.
func _abrir(cena: PackedScene, botao: Button, ao_fechar := Callable()) -> void:
	if _sub_modal != null:
		return
	var tela = cena.instantiate()
	_sub_modal = tela
	add_child(tela)
	tela.closed.connect(func():
		_sub_modal.queue_free()
		_sub_modal = null
		if ao_fechar.is_valid():
			ao_fechar.call()
		botao.grab_focus()
	)

# --- Apagar o progresso ------------------------------------------------------

func _on_reset_pressed() -> void:
	if _sheet != null:
		return
	_sheet = FolhaInferior.new(0.85, 16)
	# O segundo toque de um toque duplo não apaga.
	_sheet.guarda_toque = true
	var pergunta := Label.new()
	pergunta.text = PERGUNTA
	pergunta.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	pergunta.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_sheet.corpo.add_child(pergunta)
	_cancel_btn = BotaoLinha.new("Cancelar", 120.0, &"BotaoPrincipal")
	_cancel_btn.centralizado = true
	_cancel_btn.pressed.connect(_cancelar_apagar)
	_sheet.rodape.add_child(_cancel_btn)
	_confirm_btn = BotaoLinha.new("Apagar", 96.0, &"BotaoPerigo")
	_confirm_btn.centralizado = true
	_confirm_btn.pressed.connect(_apagar)
	_sheet.rodape.add_child(_confirm_btn)
	add_child(_sheet)
	_cancel_btn.grab_focus()
	AccessibleAnnouncer.announce("boundary", "%s Foco em Cancelar." % PERGUNTA)

func _cancelar_apagar() -> void:
	_fechar_folha()
	AccessibleAnnouncer.announce("cancel", "Cancelado.")

func _apagar() -> void:
	SaveManager.reset_progress()
	# A cena em que o jogador estava pode ter voltado a ficar trancada.
	LevelManager.current_level = LevelCatalog.get_first_level()
	_fechar_folha()
	AccessibleAnnouncer.announce("confirm", "Progresso apagado.")

## Antes de anunciar: o foco volta ao botão, e a fala dele é coberta pela do resultado.
func _fechar_folha() -> void:
	if _sheet == null:
		return
	_sheet.queue_free()
	_sheet = null
	_reset_btn.grab_focus()
