extends Control
## Modal narrativo exibido antes do início de uma fase na campanha.
## Apresenta o contexto poético da tarefa cotidiana, o farol sonoro a ser seguido
## e permite ao jogador respirar e se orientar antes da primeira nota.
## Se a cena tem falas "antes" (Roteiro.gd), elas vêm depois do bilhete e só então
## `started` é emitido.

signal started
signal pause_requested ## pausa pedida durante as falas

const DIALOGUE_SCENE := preload("res://scenes/DialogueModal.tscn")

const UI_THEME := preload("res://assets/ui/blindtuner_theme.tres")
const PORTRAIT_SCENE := preload("res://scenes/CharacterPortrait.tscn")
## Folga, em unidades da tela de 720, para o dedo tremer num toque sem virar arrasto.
const TAP_SLOP := 24
## O toque que abriu o bilhete, ou a segunda batida dele, não começa a cena.
const TAP_GUARD_MS: int = preload("res://scripts/DialogueModal.gd").TAP_GUARD_MS

var _scroll: ScrollContainer
var _shown_at_ms: int = 0
var _pressed_at := Vector2.INF  ## onde o dedo encostou; INF quando o toque não vale
var _pressed_scroll: int = 0
var _list_stopped_at := -1  ## quadro de física em que a rolagem parou
var _chapter_tag_lbl: Label
var _title_lbl: Label
var _song_lbl: Label
var _portrait: Control
var _story_lbl: Label
var _beacon_lbl: Label
var _beacon_thumb: TextureRect
var _config_lbl: Label
var _start_btn: Button
var _is_closing: bool = false
var _level_data: Resource = null
var _card: Array[Control] = []
## Falas abertas depois do bilhete; null enquanto o bilhete está na tela.
var dialogue: Control = null

func _ready() -> void:
	theme = UI_THEME
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP

	# Fundo escurecido semi-transparente
	var dim := ColorRect.new()
	dim.color = Color(0.04, 0.05, 0.08, 0.88)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(dim)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	_card = [dim, center]

	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(672, 1184)
	# O cartão ocupa a tela quase toda: com PASS o toque sobre ele chega à raiz.
	panel.mouse_filter = Control.MOUSE_FILTER_PASS
	center.add_child(panel)

	var margin := MarginContainer.new()
	for s in ["margin_left", "margin_top", "margin_right", "margin_bottom"]:
		margin.add_theme_constant_override(s, 24)
	panel.add_child(margin)

	# O bilhete rola; o botão de começar fica fora da rolagem, sempre à vista.
	var layout := VBoxContainer.new()
	layout.add_theme_constant_override("separation", 12)
	margin.add_child(layout)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.mouse_filter = Control.MOUSE_FILTER_PASS
	scroll.scroll_deadzone = TAP_SLOP
	scroll.scroll_ended.connect(func(): _list_stopped_at = Engine.get_physics_frames())
	layout.add_child(scroll)
	_scroll = scroll

	var col := VBoxContainer.new()
	col.alignment = BoxContainer.ALIGNMENT_CENTER
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.size_flags_vertical = Control.SIZE_EXPAND_FILL
	col.add_theme_constant_override("separation", 12)
	scroll.add_child(col)

	# Tag do Capítulo
	_chapter_tag_lbl = Label.new()
	_chapter_tag_lbl.text = "CAPÍTULO 1 • MEMÓRIA"
	_chapter_tag_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_chapter_tag_lbl.theme_type_variation = &"Apoio"
	col.add_child(_chapter_tag_lbl)

	# Título do Nível
	_title_lbl = Label.new()
	_title_lbl.text = "A Canção de Ninar"
	_title_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title_lbl.theme_type_variation = &"TituloFolha"
	_title_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	col.add_child(_title_lbl)

	# Peça Musical em Domínio Público
	_song_lbl = Label.new()
	_song_lbl.text = ""
	_song_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_song_lbl.theme_type_variation = &"Apoio"
	_song_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	col.add_child(_song_lbl)

	# Retrato do Personagem ouvindo atentamente
	var portrait_box := CenterContainer.new()
	col.add_child(portrait_box)
	_portrait = PORTRAIT_SCENE.instantiate()
	# Painéis param o toque por padrão: com PASS o arrasto sobre eles chega à rolagem.
	_portrait.mouse_filter = Control.MOUSE_FILTER_PASS
	portrait_box.add_child(_portrait)
	if _portrait.has_method("set_listening"):
		_portrait.set_listening(true)

	# Texto da História / Tarefa
	_story_lbl = Label.new()
	_story_lbl.text = ""
	_story_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_story_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_story_lbl.theme_type_variation = &"Fala"
	col.add_child(_story_lbl)

	# Caixa de Destaque do Farol Sonoro
	var beacon_panel := PanelContainer.new()
	beacon_panel.theme_type_variation = &"Cartao"
	beacon_panel.mouse_filter = Control.MOUSE_FILTER_PASS
	col.add_child(beacon_panel)

	var beacon_margin := MarginContainer.new()
	for s in ["margin_left", "margin_top", "margin_right", "margin_bottom"]:
		beacon_margin.add_theme_constant_override(s, 10)
	beacon_panel.add_child(beacon_margin)

	var beacon_hbox := HBoxContainer.new()
	beacon_hbox.add_theme_constant_override("separation", 10)
	beacon_margin.add_child(beacon_hbox)

	_beacon_thumb = TextureRect.new()
	_beacon_thumb.custom_minimum_size = Vector2(36, 36)
	_beacon_thumb.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_beacon_thumb.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	beacon_hbox.add_child(_beacon_thumb)

	_beacon_lbl = Label.new()
	_beacon_lbl.text = "👂 Farol Sonoro: Siga o som no ambiente."
	_beacon_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_beacon_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_beacon_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	beacon_hbox.add_child(_beacon_lbl)

	# Resumo de Pistas & Modo
	_config_lbl = Label.new()
	_config_lbl.text = ""
	_config_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_config_lbl.theme_type_variation = &"Legenda"
	_config_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	col.add_child(_config_lbl)

	# Botão de Início
	_start_btn = Button.new()
	_start_btn.theme_type_variation = &"BotaoPrincipal"
	_start_btn.text = "Começar a Ouvir"
	_start_btn.pressed.connect(_on_start_pressed)
	layout.add_child(_start_btn)
	_start_btn.grab_focus()

	# Dica de tecla rápida
	var hint_lbl := Label.new()
	hint_lbl.text = "(Toque em qualquer lugar ou aperte Espaço / Enter)"
	hint_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint_lbl.theme_type_variation = &"Legenda"
	hint_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	layout.add_child(hint_lbl)

	_shown_at_ms = Time.get_ticks_msec()
	if _level_data != null:
		_apply_data(_level_data)

## Preenche os campos do modal com as informações do LevelData fornecido.
func setup(level_data: Resource) -> void:
	_level_data = level_data
	if is_inside_tree() and _title_lbl != null:
		_apply_data(_level_data)

func _apply_data(data: Resource) -> void:
	var ch: int = int(data.get("chapter"))
	var num: int = int(data.get("level_number"))
	_chapter_tag_lbl.text = "CAPÍTULO %d • MEMÓRIA %d.%d" % [ch, ch, num]
	_title_lbl.text = str(data.get("title"))
	_story_lbl.text = str(data.get("story_intro"))

	var song_name: String = str(data.get("song_title"))
	var comp_name: String = str(data.get("composer"))
	if not song_name.is_empty():
		_song_lbl.text = "🎵 %s  •  %s" % [song_name, comp_name]
		_song_lbl.visible = true
	else:
		_song_lbl.text = ""
		_song_lbl.visible = false

	var hint: String = str(data.get("beacon_hint"))
	if hint.is_empty():
		hint = "Siga o som guia no espaço para alcançar o objetivo."
	_beacon_lbl.text = "👂 Farol Sonoro: %s" % hint

	var cue_lvl: int = int(data.get("default_cue_level"))
	var cue_desc := "Pistas: Claras (Tudo ativo)"
	match cue_lvl:
		1: cue_desc = "Pistas: Lembrança Fluida (Sem nomes)"
		2: cue_desc = "Pistas: Memória Cromática (Somente cor)"
		3: cue_desc = "Pistas: Escuta Plena (Só som)"

	var mode_val: int = int(data.get("default_input_mode"))
	var mode_desc := "Modo: Joystick"
	match mode_val:
		1: mode_desc = "Modo: Piano Virtual"
		2: mode_desc = "Modo: Scroll de Afinação"

	_config_lbl.text = "%s  •  %s" % [cue_desc, mode_desc]

	var b_id: String = str(data.get("beacon_sound_id"))
	if _beacon_thumb != null:
		var tex := _beacon_texture_for(b_id)
		_beacon_thumb.texture = tex
		_beacon_thumb.visible = tex != null

	var song_speech := (" Música: %s de %s." % [song_name, comp_name]) if not song_name.is_empty() else ""
	var speech_text := "Memória %d.%d: %s.%s %s. %s. Toque na tela ou pressione Espaço para começar a ouvir." % [
		ch, num, _title_lbl.text, song_speech, _story_lbl.text, _beacon_lbl.text
	]
	AccessibleAnnouncer.announce("focus", speech_text)

func _beacon_texture_for(beacon_id: String) -> Texture2D:
	return preload("res://scripts/BeaconArt.gd").texture_for(beacon_id)

func _unhandled_input(event: InputEvent) -> void:
	# Com as falas abertas o teclado é delas, e Esc passa adiante para a pausa.
	if _is_closing or dialogue != null:
		return
	if event.is_action_pressed("ui_accept") or event.is_action_pressed("ui_select") or event.is_action_pressed("ui_cancel"):
		_on_start_pressed()
		get_viewport().set_input_as_handled()

## Vale ao levantar o dedo perto de onde encostou, sem o bilhete ter rolado: quem arrasta
## está lendo. O gesto de voltar também começa com um toque, que o sistema cancela
## (is_released() é falso nesse caso).
func _gui_input(event: InputEvent) -> void:
	if _is_closing or not (event is InputEventMouseButton) or event.button_index != MOUSE_BUTTON_LEFT:
		return
	if event.pressed:
		# O toque que parou o embalo da rolagem também não conta.
		var counts := Time.get_ticks_msec() - _shown_at_ms >= TAP_GUARD_MS \
				and _list_stopped_at != Engine.get_physics_frames()
		_pressed_at = event.global_position if counts else Vector2.INF
		_pressed_scroll = _scroll.scroll_vertical
	elif event.is_released():
		var tapped: bool = event.global_position.distance_to(_pressed_at) <= TAP_SLOP \
				and _scroll.scroll_vertical == _pressed_scroll
		_pressed_at = Vector2.INF
		if tapped:
			_on_start_pressed()
			accept_event()

func _on_start_pressed() -> void:
	if _is_closing or dialogue != null:
		return
	var lines: Array = []
	if _level_data != null and _level_data.get("dialogue_before") != null:
		lines = _level_data.get("dialogue_before")
	if lines.is_empty():
		_begin()
		return
	# O bilhete sai da frente: atrás das falas fica a cena.
	for node in _card:
		node.visible = false
	dialogue = DIALOGUE_SCENE.instantiate()
	dialogue.setup(lines)
	dialogue.finished.connect(_begin)
	dialogue.pause_requested.connect(func(): pause_requested.emit())
	add_child(dialogue)

## Fecha a abertura: é aqui que a cena começa.
func _begin() -> void:
	if _is_closing:
		return
	_is_closing = true
	started.emit()
	var tw := create_tween()
	tw.tween_property(self, "modulate:a", 0.0, 0.22)
	# As falas são filhas do bilhete e ainda seguram o toque repetido: só sai depois delas.
	if dialogue != null:
		tw.tween_interval(dialogue.TAP_GUARD_MS / 1000.0 - 0.22)
	tw.finished.connect(queue_free)
