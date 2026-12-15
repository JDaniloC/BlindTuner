extends Control
## Tela de configuração da paleta: escolhe o esquema em segmentos e, no "personalizado",
## abre o editor de cada nota. Alvos grandes e lista vertical -- picker miúdo é hostil pra
## baixa visão, que é o público do jogo.
##
## Monta a UI em código, como GameHUD.gd já faz, em vez de depender de caminhos
## de nó dentro do .tscn.

signal closed

const UI_THEME := preload("res://assets/ui/blindtuner_theme.tres")
const MolduraEscura := preload("res://scripts/MolduraEscura.gd")
const ListaArrastavel := preload("res://scripts/ListaArrastavel.gd")
const Segmentado := preload("res://scripts/Segmentado.gd")
const BotaoLinha := preload("res://scripts/BotaoLinha.gd")
const FolhaInferior := preload("res://scripts/FolhaInferior.gd")
const FocoPreso := preload("res://scripts/FocoPreso.gd")
const FocusRing := preload("res://scripts/FocusRing.gd")
const ModalScript := preload("res://scripts/NoteColorModal.gd")

const SWATCH_MIN := Vector2(56, 56)  # acima do mínimo de 44pt recomendado
const SWATCH_BORDER := Color(0.12, 0.10, 0.09)
const SWATCH_BORDER_PX := 3
const CUSTOM_LABEL := "Personalizado"
const TITULO := "Cores das notas"
## O aviso lista tudo o que reset_to_defaults() zera. Quando a preferência de pintura do
## piano entrou no mesmo reset, calar sobre ela passou a ser mentir por omissão numa
## confirmação que existe justamente para não haver surpresa.
const PERGUNTA := "Isso apaga as suas 12 cores personalizadas, religa a pintura das teclas do piano e volta tudo ao padrão. Continuar?"
## Os segmentos 2x2 ficam a 16 da base do Voltar.
const PALETAS_EM := Rect2(48, MolduraEscura.PRIMEIRO_BLOCO_EM, 624, 208)
## Onde a lista começa: 16 abaixo dos segmentos.
const CONTEUDO_EM := PALETAS_EM.end.y + MolduraEscura.VAO
## O "Restaurar" fica fixo, a 24 da borda de baixo.
const RODAPE := 96.0
const FOLGA_DO_RODAPE := 24.0

class Row:
	var swatch: ColorRect
	var label: Label
	var button: Button

var _rows: Array[Row] = []
var _scheme_seg: Segmentado
var _scroll: ListaArrastavel
var _note_list: VBoxContainer
var _reset_btn: BotaoLinha
var _close_btn: Button
var _modal: Control
## A folha de confirmação, só enquanto está aberta.
var _confirm_panel: FolhaInferior = null
var _confirm_yes: BotaoLinha
var _confirm_no: BotaoLinha
## A linha de quem o editor foi aberto: o foco volta a ela.
var _editando := -1

func _ready() -> void:
	add_to_group(SceneManager.BACK_GROUP)
	theme = UI_THEME
	set_anchors_preset(Control.PRESET_FULL_RECT)

	var moldura := MolduraEscura.montar(self, TITULO, CONTEUDO_EM)
	_close_btn = moldura.voltar
	_close_btn.pressed.connect(_on_close_pressed)
	_scroll = moldura.lista
	_scroll.offset_bottom = -(FOLGA_DO_RODAPE + RODAPE + FocusRing.OUTSET)
	_note_list = _scroll.conteudo
	_montar_paletas(moldura.coluna)
	_build_rows()

	_reset_btn = BotaoLinha.new("Restaurar tudo ao padrão", RODAPE, &"BotaoPerigo")
	_reset_btn.centralizado = true
	_reset_btn.anchor_top = 1.0
	_reset_btn.anchor_bottom = 1.0
	_reset_btn.offset_left = 48
	_reset_btn.offset_right = 672
	_reset_btn.offset_top = -(FOLGA_DO_RODAPE + RODAPE)
	_reset_btn.offset_bottom = -FOLGA_DO_RODAPE
	_reset_btn.pressed.connect(_on_reset_pressed)
	_reset_btn.focus_entered.connect(func():
		AccessibleAnnouncer.announce("focus", "Restaurar tudo ao padrão. Botão. Pede confirmação.")
	)
	moldura.coluna.add_child(_reset_btn)

	_modal = ModalScript.new()
	_modal.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_modal)
	# Sem isto, confirmar uma cor no modal não atualizava o swatch da lista até
	# alguma outra coisa disparar _refresh().
	_modal.color_confirmed.connect(_on_modal_color_confirmed)
	_modal.visibility_changed.connect(_on_editor_visibility_changed)

	var foco := FocoPreso.new()
	foco.livre = func() -> bool: return _confirm_panel == null and not _modal.visible
	add_child(foco)

	ColorSchemeSettings.scheme_changed.connect(_on_scheme_changed)
	_sync_selector()
	_refresh()
	_apresentar.call_deferred()

func _apresentar() -> void:
	var escolhido: Button = _scheme_seg.botoes[_scheme_seg.selecionado]
	escolhido.grab_focus()
	AccessibleAnnouncer.announce("focus", "%s. Paleta %s, selecionada." % [TITULO, escolhido.text])

func _montar_paletas(coluna: Control) -> void:
	var nomes: Array = ColorSchemes.SCHEME_IDS.map(ColorSchemes.display_name)
	nomes.append(CUSTOM_LABEL)
	# "Aba" é o segmento que se lê sobre o escuro: o escolhido é de papel.
	_scheme_seg = Segmentado.new(nomes, 2, &"Aba", 16)
	_scheme_seg.position = PALETAS_EM.position
	_scheme_seg.size = PALETAS_EM.size
	coluna.add_child(_scheme_seg)
	# Antes da lista: é a ordem do Tab.
	coluna.move_child(_scheme_seg, _scroll.get_index())
	_scheme_seg.escolhido.connect(_on_scheme_selected)
	for i in nomes.size():
		_scheme_seg.botoes[i].focus_entered.connect(func():
			AccessibleAnnouncer.announce("focus", "%s, %d de %d%s." % [nomes[i], i + 1, nomes.size(),
				", selecionada" if _scheme_seg.selecionado == i else ""])
		)

func _build_rows() -> void:
	var keys := NoteMapping.NOTES.keys()
	for i in range(keys.size()):
		var row := Row.new()
		var line := HBoxContainer.new()
		line.add_theme_constant_override("separation", 16)
		var cartao := PanelContainer.new()
		cartao.theme_type_variation = &"CartaoPapel"
		cartao.custom_minimum_size = Vector2(0, 96)
		cartao.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		line.add_child(cartao)
		var dentro := HBoxContainer.new()
		dentro.add_theme_constant_override("separation", 16)
		cartao.add_child(dentro)

		# Moldura escura em volta do swatch: sem ela, as cores claras da paleta
		# (o Si do Pedagógico é #FFADFB, o Lá# do Alto Contraste é #A5EEFE)
		# ficam com ~1.6:1 contra um fundo claro e a borda do quadrado somem --
		# o jogador não consegue nem ver onde a cor começa e termina.
		var moldura := PanelContainer.new()
		var borda := StyleBoxFlat.new()
		borda.bg_color = SWATCH_BORDER
		for lado in ["content_margin_left", "content_margin_top", "content_margin_right", "content_margin_bottom"]:
			borda.set(lado, SWATCH_BORDER_PX)
		moldura.add_theme_stylebox_override("panel", borda)
		moldura.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		dentro.add_child(moldura)

		row.swatch = ColorRect.new()
		row.swatch.custom_minimum_size = SWATCH_MIN
		moldura.add_child(row.swatch)

		row.label = Label.new()
		row.label.text = NoteMapping.label_for(keys[i])
		row.label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		dentro.add_child(row.label)

		var editar := BotaoLinha.new("Editar", 96.0, &"BotaoSecundario")
		editar.custom_minimum_size.x = 160
		editar.centralizado = true
		editar.accessibility_name = "Editar a cor de %s" % row.label.text
		editar.pressed.connect(_on_edit_pressed.bind(i))
		editar.focus_entered.connect(func():
			AccessibleAnnouncer.announce("focus", "%s. Botão." % editar.accessibility_name)
		)
		row.button = editar
		line.add_child(row.button)

		_note_list.add_child(line)
		_rows.append(row)

func _refresh() -> void:
	var keys := NoteMapping.NOTES.keys()
	for i in range(_rows.size()):
		_rows[i].swatch.color = NoteMapping.color_for(keys[i])
	# Só faz sentido editar cor no esquema personalizado.
	var editavel := ColorSchemeSettings.scheme_id == ColorSchemeSettings.CUSTOM_ID
	for row in _rows:
		row.button.visible = editavel

func _sync_selector() -> void:
	if ColorSchemeSettings.scheme_id == ColorSchemeSettings.CUSTOM_ID:
		_scheme_seg.selecionar(ColorSchemes.SCHEME_IDS.size())
	else:
		_scheme_seg.selecionar(ColorSchemes.SCHEME_IDS.find(ColorSchemeSettings.scheme_id))

func _on_scheme_changed(_id: String) -> void:
	_sync_selector()
	_refresh()

func _on_scheme_selected(index: int) -> void:
	if index < ColorSchemes.SCHEME_IDS.size():
		ColorSchemeSettings.set_scheme(ColorSchemes.SCHEME_IDS[index])
	else:
		ColorSchemeSettings.set_scheme(ColorSchemeSettings.CUSTOM_ID)
	ColorSchemeSettings.save_to_disk()
	AccessibleAnnouncer.announce("confirm", "Paleta %s, selecionada." % _scheme_seg.botoes[index].text)

## Só abre a confirmação -- quem restaura de fato é _on_reset_confirmed.
func _on_reset_pressed() -> void:
	if _confirm_panel != null:
		return
	_confirm_panel = FolhaInferior.new(0.85, 16)
	# O segundo toque de um toque duplo não restaura.
	_confirm_panel.guarda_toque = true
	var aviso := Label.new()
	aviso.text = PERGUNTA
	aviso.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	aviso.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_confirm_panel.corpo.add_child(aviso)
	_confirm_no = BotaoLinha.new("Cancelar", 120.0, &"BotaoPrincipal")
	_confirm_no.centralizado = true
	_confirm_no.pressed.connect(_on_reset_cancelled)
	_confirm_panel.rodape.add_child(_confirm_no)
	_confirm_yes = BotaoLinha.new("Restaurar", 96.0, &"BotaoPerigo")
	_confirm_yes.centralizado = true
	_confirm_yes.pressed.connect(_on_reset_confirmed)
	_confirm_panel.rodape.add_child(_confirm_yes)
	add_child(_confirm_panel)
	_confirm_no.grab_focus()
	AccessibleAnnouncer.announce("boundary", "%s Foco em Cancelar." % PERGUNTA)

func _on_reset_confirmed() -> void:
	_fechar_confirmacao()
	ColorSchemeSettings.reset_to_defaults()
	ColorSchemeSettings.save_to_disk()
	_sync_selector()
	_refresh()
	AccessibleAnnouncer.announce("confirm", "Cores restauradas ao padrão.")

func _on_reset_cancelled() -> void:
	_fechar_confirmacao()
	AccessibleAnnouncer.announce("cancel", "Cancelado.")

func _fechar_confirmacao() -> void:
	if _confirm_panel == null:
		return
	_confirm_panel.queue_free()
	_confirm_panel = null
	_reset_btn.grab_focus()

func _on_edit_pressed(chromatic_index: int) -> void:
	# Fecha a confirmação de reset antes de abrir o modal: ela ficava aberta por
	# trás e reaparecia quando o jogador confirmasse a cor, com o botão
	# "Restaurar" à mostra -- que se lê como confirmação da cor recém escolhida,
	# e apaga as 12 personalizadas.
	_fechar_confirmacao()
	_editando = chromatic_index
	_modal.open_for(chromatic_index)

func _on_modal_color_confirmed(_index: int, _color: Color) -> void:
	_refresh()

func _on_editor_visibility_changed() -> void:
	if _modal.visible or _editando < 0:
		return
	var botao := _rows[_editando].button
	_editando = -1
	if botao.is_visible_in_tree():
		botao.grab_focus()

func _on_close_pressed() -> void:
	closed.emit()
	queue_free()

## Um passo de cada vez: a edição de uma cor, a confirmação, a tela. O Voltar do Android já
## cai no editor (ele está no grupo); o Esc e o B chegam por quem abriu esta tela.
func handle_go_back() -> void:
	if _modal.visible:
		_modal.handle_go_back()
	elif _confirm_panel != null:
		_on_reset_cancelled()
	else:
		_on_close_pressed()
