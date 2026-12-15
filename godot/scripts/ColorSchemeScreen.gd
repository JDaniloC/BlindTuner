extends Control
## Tela de configuração da paleta: escolhe o esquema e, no "personalizado",
## abre o modal de edição por nota. Alvos grandes e lista vertical -- picker
## miúdo é hostil pra baixa visão, que é o público do jogo.
##
## Monta a UI em código, como GameHUD.gd já faz, em vez de depender de caminhos
## de nó dentro do .tscn.

signal closed

const UI_THEME := preload("res://assets/ui/blindtuner_theme.tres")
const FocusRing := preload("res://scripts/FocusRing.gd")
const ModalScript := preload("res://scripts/NoteColorModal.gd")

const SWATCH_MIN := Vector2(56, 56)  # acima do mínimo de 44pt recomendado
const SWATCH_BORDER := Color(0.12, 0.10, 0.09)
const SWATCH_BORDER_PX := 3
const CUSTOM_LABEL := "Personalizado"

class Row:
	var swatch: ColorRect
	var label: Label
	var button: Button

var _rows: Array[Row] = []
var _scheme_opt: OptionButton
var _note_list: GridContainer
var _reset_btn: Button
var _close_btn: Button
var _modal: Control
var _confirm_panel: PanelContainer
var _confirm_yes: Button
var _confirm_no: Button

func _ready() -> void:
	add_to_group(SceneManager.BACK_GROUP)
	theme = UI_THEME
	set_anchors_preset(Control.PRESET_FULL_RECT)

	# Fundo opaco: a tela cobre o jogo, e um fundo translúcido deixaria o
	# cenário competir com os swatches -- justamente o que não pode acontecer
	# numa tela cujo assunto é discriminar cor.
	var bg := PanelContainer.new()
	bg.theme_type_variation = &"Tela"
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)

	var margin := MarginContainer.new()
	for lado in ["margin_left", "margin_top", "margin_right", "margin_bottom"]:
		margin.add_theme_constant_override(lado, 16)
	bg.add_child(margin)

	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 16)
	margin.add_child(col)

	var titulo := Label.new()
	titulo.text = "Cores das notas"
	titulo.theme_type_variation = &"Titulo"
	col.add_child(titulo)

	_scheme_opt = OptionButton.new()
	for id in ColorSchemes.SCHEME_IDS:
		_scheme_opt.add_item(ColorSchemes.display_name(id))
	_scheme_opt.add_item(CUSTOM_LABEL)
	_scheme_opt.item_selected.connect(_on_scheme_selected)
	col.add_child(_scheme_opt)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	# A folga do anel sai pelos lados da coluna: a lista alinha com o título e o rodapé.
	var bleed := MarginContainer.new()
	bleed.size_flags_vertical = Control.SIZE_EXPAND_FILL
	for side in ["margin_left", "margin_right"]:
		bleed.add_theme_constant_override(side, -FocusRing.OUTSET)
	col.add_child(bleed)
	bleed.add_child(scroll)

	# O anel de foco é desenhado 8 px por fora do controle, e a rolagem corta o que passa.
	var room := MarginContainer.new()
	room.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for side in ["margin_left", "margin_top", "margin_right", "margin_bottom"]:
		room.add_theme_constant_override(side, FocusRing.OUTSET)
	scroll.add_child(room)

	# Duas colunas: as doze cores à vista de uma vez, para comparar.
	_note_list = GridContainer.new()
	_note_list.columns = 2
	_note_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_note_list.add_theme_constant_override("h_separation", 24)
	_note_list.add_theme_constant_override("v_separation", 16)
	room.add_child(_note_list)

	# Confirmação antes de restaurar: o botão fica colado no "Fechar" e apagava
	# as 12 cores personalizadas na hora, gravando em disco, sem volta. Trabalho
	# manual de acessibilidade não pode sumir por um toque errado.
	_confirm_panel = PanelContainer.new()
	_confirm_panel.visible = false
	col.add_child(_confirm_panel)
	var ccol := VBoxContainer.new()
	ccol.add_theme_constant_override("separation", 8)
	_confirm_panel.add_child(ccol)
	var caviso := Label.new()
	# O aviso lista tudo o que reset_to_defaults() zera. Quando a preferência de
	# pintura do piano entrou no mesmo reset, calar sobre ela passou a ser mentir
	# por omissão numa confirmação que existe justamente para não haver surpresa.
	caviso.text = "Isso apaga as suas 12 cores personalizadas, religa a pintura das teclas do piano e volta tudo ao padrão. Continuar?"
	caviso.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	ccol.add_child(caviso)
	var cbtns := HBoxContainer.new()
	cbtns.add_theme_constant_override("separation", 16)
	ccol.add_child(cbtns)
	_confirm_yes = Button.new()
	_confirm_yes.text = "Restaurar"
	_confirm_yes.pressed.connect(_on_reset_confirmed)
	cbtns.add_child(_confirm_yes)
	_confirm_no = Button.new()
	_confirm_no.text = "Cancelar"
	_confirm_no.pressed.connect(_on_reset_cancelled)
	cbtns.add_child(_confirm_no)

	_reset_btn = Button.new()
	_reset_btn.text = "Restaurar tudo ao padrão"
	_reset_btn.pressed.connect(_on_reset_pressed)
	col.add_child(_reset_btn)

	_close_btn = Button.new()
	_close_btn.text = "Fechar"
	_close_btn.pressed.connect(_on_close_pressed)
	col.add_child(_close_btn)

	_build_rows()

	_modal = ModalScript.new()
	_modal.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_modal)
	# Sem isto, confirmar uma cor no modal não atualizava o swatch da lista até
	# alguma outra coisa disparar _refresh().
	_modal.color_confirmed.connect(_on_modal_color_confirmed)

	ColorSchemeSettings.scheme_changed.connect(_on_scheme_changed)
	_sync_selector()
	_refresh()

func _build_rows() -> void:
	var keys := NoteMapping.NOTES.keys()
	for i in range(keys.size()):
		var row := Row.new()
		var line := HBoxContainer.new()
		line.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		line.add_theme_constant_override("separation", 12)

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
		line.add_child(moldura)

		row.swatch = ColorRect.new()
		row.swatch.custom_minimum_size = SWATCH_MIN
		moldura.add_child(row.swatch)

		row.label = Label.new()
		row.label.text = NoteMapping.label_for(keys[i])
		row.label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		line.add_child(row.label)

		# Sem override de cor aqui. Este botão nasce DESABILITADO (a tela abre num
		# esquema fixo) e por isso foi o primeiro a expor que o tema só definia
		# `font_color` -- o remendo de então era um font_disabled_color só dele.
		# A cor dos seis estados agora vem de blindtuner_theme.tres e vale pra
		# todo Button, OptionButton e CheckButton do jogo.
		row.button = Button.new()
		row.button.text = "Editar"
		row.button.pressed.connect(_on_edit_pressed.bind(i))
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
		row.button.disabled = not editavel

func _sync_selector() -> void:
	if ColorSchemeSettings.scheme_id == ColorSchemeSettings.CUSTOM_ID:
		_scheme_opt.select(ColorSchemes.SCHEME_IDS.size())
	else:
		_scheme_opt.select(ColorSchemes.SCHEME_IDS.find(ColorSchemeSettings.scheme_id))

func _on_scheme_changed(_id: String) -> void:
	_refresh()

func _on_scheme_selected(index: int) -> void:
	if index < ColorSchemes.SCHEME_IDS.size():
		ColorSchemeSettings.set_scheme(ColorSchemes.SCHEME_IDS[index])
	else:
		ColorSchemeSettings.set_scheme(ColorSchemeSettings.CUSTOM_ID)
	ColorSchemeSettings.save_to_disk()

## Só abre a confirmação -- quem restaura de fato é _on_reset_confirmed.
func _on_reset_pressed() -> void:
	_confirm_panel.visible = true

func _on_reset_confirmed() -> void:
	_confirm_panel.visible = false
	ColorSchemeSettings.reset_to_defaults()
	ColorSchemeSettings.save_to_disk()
	_sync_selector()

func _on_reset_cancelled() -> void:
	_confirm_panel.visible = false

func _on_edit_pressed(chromatic_index: int) -> void:
	# Fecha a confirmação de reset antes de abrir o modal: ela ficava aberta por
	# trás e reaparecia quando o jogador confirmasse a cor, com o botão
	# "Restaurar" à mostra -- que se lê como confirmação da cor recém escolhida,
	# e apaga as 12 personalizadas.
	_confirm_panel.visible = false
	_modal.open_for(chromatic_index)

func _on_modal_color_confirmed(_index: int, _color: Color) -> void:
	_refresh()

func _on_close_pressed() -> void:
	closed.emit()
	queue_free()

## Um passo de cada vez: a edição de uma cor, a confirmação, a tela. O Voltar do Android já
## cai no editor (ele está no grupo); o Esc e o B chegam por quem abriu esta tela.
func handle_go_back() -> void:
	if _modal.visible:
		_modal.handle_go_back()
	elif _confirm_panel.visible:
		_on_reset_cancelled()
	else:
		_on_close_pressed()
